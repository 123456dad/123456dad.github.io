"""05 章验证脚本：激活值账 / Ulysses All2All 转置 / 通信量 / GQA 约束。

纯 Python 标准库（Python 3.13），固定随机种子，无第三方依赖。
用法：python 大模型并行训练笔记/code/sp_check.py
"""
import math
import random


def matmul(A, B):
    Bt = list(zip(*B))
    return [[sum(a * b for a, b in zip(row, col)) for col in Bt] for row in A]


def T(A):
    return [list(r) for r in zip(*A)]


def softmax(xs):
    m = max(xs)
    e = [math.exp(x - m) for x in xs]
    s = sum(e)
    return [v / s for v in e]




# ---------------------------------------------------------------- 1. 激活值账
def activation_accounting():
    print("1 激活值公式核对（每层，fp16=2B；b=1, h=8192, a=64）")
    # 系数以 (bsh, bas^2) 为基：纯 TP = (10+24/t, 5/t)，TP+SP = (34/t, 5/t)
    for t in (1, 2, 4, 8):
        tp = (10 + 24 / t, 5 / t)
        sp = (34 / t, 5 / t)
        if t == 1:
            assert abs(tp[0] - 34) < 1e-12 and abs(tp[1] - 5) < 1e-12
            print(f"   t=1: TP = {tp[0]:.3f}*bsh + {tp[1]:.3f}*bas^2  "
                  f"== 原式 34bsh + 5bas^2")
        if t == 8:
            print(f"   t=8: TP = {tp[0]:.3f}*bsh + {tp[1]:.3f}*bas^2 ; "
                  f"SP = {sp[0]:.3f}*bsh + {sp[1]:.3f}*bas^2")
    mlp_tp = 5 + 16 / 8
    mlp_sp = 21 / 8
    print(f"   MLP 层: TP 5bsh+16bsh/t = {mlp_tp:.3f}*bsh (t=8)；"
          f"SP 21bsh/t = {mlp_sp:.3f}*bsh；比值 {mlp_tp / mlp_sp:.2f}x")

    b, h, a = 1, 8192, 64
    print("   单层单卡激活量（GiB，2^30）：")
    print("   s        TP      SP     TP/SP")
    for s in (512, 1024, 2048, 4096, 8192, 16384):
        lin = b * s * h
        quad = b * a * s * s
        t = 8
        tp_elems = (10 + 24 / t) * lin + (5 / t) * quad
        sp_elems = (34 / t) * lin + (5 / t) * quad
        gb = 2 / (2 ** 30)
        print(f"   {s:5d}  {tp_elems * gb:6.2f}  {sp_elems * gb:6.2f}  "
              f"{tp_elems / sp_elems:5.2f}x")
    print("   注：SP 只把 10bsh 那一项除以 t；5bas^2/t 这一项纯 TP 已被 head 切分，"
          "SP 不再改它。s 越大，二次项占比越高，SP 的相对收益越小。")


# ---------------------------------------------------------------- 2. Ulysses
def attn_ref(X, Wq, Wk, Wv, H, Dh):
    """单卡因果注意力：X (N,d) -> 每头 softmax(QK^T/sqrt(Dh))V，返回 (N,H,Dh)。"""
    N, d = len(X), len(X[0])
    Q, K, V = (matmul(X, W) for W in (Wq, Wk, Wv))
    out = [[[0.0] * Dh for _ in range(H)] for _ in range(N)]
    for hh in range(H):
        lo, hi = hh * Dh, (hh + 1) * Dh
        for i in range(N):
            q = Q[i][lo:hi]
            scores = [sum(q[k] * K[j][lo + k] for k in range(Dh)) / math.sqrt(Dh)
                      for j in range(i + 1)]
            p = softmax(scores)
            for k in range(Dh):
                out[i][hh][k] = sum(p[j] * V[j][lo + k] for j in range(i + 1))
    return out


def ulysses_attention(X, Wq, Wk, Wv, Wo, P, H, Dh):
    """Q、K、V 分别做 all2all -> 每卡算自己 head 的完整序列 -> 回程 all2all。"""
    N, d = len(X), len(X[0])
    shard = N // P
    per = H // P
    # 参考
    full = attn_ref(X, Wq, Wk, Wv, H, Dh)
    flat = [[v for blk in row for v in blk] for row in full]
    ref_y = matmul(flat, Wo)

    def proj_split(W):
        arr = []
        for r in range(P):
            Xr = X[r * shard:(r + 1) * shard]
            Y = matmul(Xr, W)                     # (N/P, d)
            arr.append([[Y[i][hh * Dh:(hh + 1) * Dh] for hh in range(H)]
                        for i in range(shard)])   # (N/P, H, Dh)
        return arr

    def a2a(arr):
        out = []
        for r in range(P):
            mat = [[None] * per for _ in range(N)]
            for src in range(P):
                for i in range(shard):
                    for j in range(per):
                        hh = r * per + j
                        mat[src * shard + i][j] = arr[src][i][hh]
            out.append(mat)
        return out

    Qr, Kr, Vr = a2a(proj_split(Wq)), a2a(proj_split(Wk)), a2a(proj_split(Wv))
    # 每卡只算自己的 per 个 head，但序列是完整的 N
    local = []
    for r in range(P):
        ys = [[[0.0] * Dh for _ in range(per)] for _ in range(N)]
        for j in range(per):
            for i in range(N):
                q = Qr[r][i][j]
                scores = [sum(q[k] * Kr[r][jj][j][k] for k in range(Dh))
                          / math.sqrt(Dh) for jj in range(i + 1)]
                p = softmax(scores)
                for k in range(Dh):
                    ys[i][j][k] = sum(p[jj] * Vr[r][jj][j][k]
                                      for jj in range(i + 1))
        local.append(ys)
    # 回程 all2all：head 分片 -> seq 分片
    back = []
    for r in range(P):
        mat = [[None] * H for _ in range(shard)]
        for src in range(P):
            for i in range(shard):
                for j in range(per):
                    mat[i][src * per + j] = local[src][r * shard + i][j]
        back.append(mat)
    Y = []
    for r in range(P):
        flat_r = [[v for blk in row for v in blk] for row in back[r]]
        Y.extend(matmul(flat_r, Wo))
    diff = max(abs(a - b) for ra, rb in zip(ref_y, Y)
               for a, b in zip(ra, rb))
    shapes = (f"({shard},{H},{Dh}) -> ({N},{per},{Dh}) -> ({shard},{H},{Dh})")
    return diff, shapes


def ulysses_demo():
    print("\n2 Ulysses All2All 转置实测（因果注意力，N=8, H=4, Dh=2）")
    random.seed(11)
    N, H, Dh = 8, 4, 2
    d = H * Dh
    X = [[random.uniform(-1, 1) for _ in range(d)] for _ in range(N)]
    Wq, Wk, Wv, Wo = ([[random.uniform(-0.3, 0.3) for _ in range(d)]
                       for _ in range(d)] for _ in range(4))
    for P in (2, 4):
        diff, shapes = ulysses_attention(X, Wq, Wk, Wv, Wo, P, H, Dh)
        print(f"   P={P}: 形状 {shapes}")
        print(f"        与单卡全注意力 max|diff| = {diff:.3e}")
    # GQA 约束
    print("   GQA 约束（不做 KV repeat / 做 repeat 后两种口径）：")
    print("   heads  kv_heads  P_max(不 repeat)  P_max(repeat kv->heads)")
    for heads, kv in ((32, 8), (32, 32), (64, 8), (64, 64), (8, 1)):
        ok = []
        for P in (1, 2, 4, 8, 16, 32, 64):
            if P <= heads and heads % P == 0 and P <= kv and kv % P == 0:
                ok.append(P)
        print(f"   {heads:4d}   {kv:6d}        {max(ok):4d}                "
              f"{heads:4d}")
    print("   例：heads=32, kv_heads=8 时，不 repeat 最多 P=8；"
          "P=16 会让 kv/rank=0.5，必须先把 KV repeat 到 32（Attention 计算量×4）。")


# ---------------------------------------------------------------- 3. 通信量
def comm_accounting():
    print("\n3 每层每卡通信量（N=32768, d=8192, fp16；Nd = 0.500 GiB）")
    N, d = 32768, 8192
    Nd_bytes = N * d * 2
    gib = 2 ** 30
    print("   P   Megatron-TP+SP 前向   Ulysses 前向   Megatron 全(前+反)  "
          "Ulysses 全(前+反)")
    for P in (1, 2, 4, 8):
        mega_fwd = 4 * Nd_bytes
        uly_fwd = 4 * Nd_bytes / P
        print(f"   {P:<3d}   {mega_fwd / gib:8.2f} GiB      {uly_fwd / gib:8.2f} GiB"
              f"       {2 * mega_fwd / gib:8.2f} GiB        "
              f"{2 * uly_fwd / gib:8.2f} GiB")
    print("   算法：Megatron 前向 = 2 AG + 2 RS，每个消息 Nd -> 4Nd；反向同 -> 8Nd。")
    print("   Ulysses 前向：QKV All2All 3Nd/P + O All2All Nd/P = 4Nd/P；"
          "反向同 -> 8Nd/P。")
    print("   注意 QKV 那一次 All2All 的消息是 3Nd/P，不是 Nd/P；"
          "四项相加才是 8Nd/P。")


# ---------------------------------------------------------------- 4. AG+RS
def agrs_demo():
    print("\n4 AllReduce 拆成 ReduceScatter + AllGather（M=12, P=4）")
    P, M = 4, 12
    chunk = M // P
    vals = [[float(r * 100 + i) for i in range(M)] for r in range(P)]
    ref = [sum(vals[r][i] for r in range(P)) for i in range(M)]
    # RS: 每卡把 M 分成 P 块，对第 k 块求和后留在卡 k
    rs = []
    for k in range(P):
        rs.append([sum(vals[r][k * chunk + j] for r in range(P))
                   for j in range(chunk)])
    # AG: 每卡把 P 块拼起来
    ag = [[x for blk in rs for x in blk] for _ in range(P)]
    diff = max(abs(ag[r][i] - ref[i]) for r in range(P) for i in range(M))
    print(f"   结果与 AllReduce 逐元素一致：max|diff| = {diff:.3e}")
    print(f"   每卡发送量：RS {M * (P - 1) / P:.0f} + AG {M * (P - 1) / P:.0f}"
          f" = {2 * M * (P - 1) / P:.0f} 元素；ring AllReduce 同为 "
          f"2M(P-1)/P = {2 * M * (P - 1) / P:.0f} 元素。")


if __name__ == "__main__":
    activation_accounting()
    ulysses_demo()
    comm_accounting()
    agrs_demo()
