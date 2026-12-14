"""07 章验证脚本：容量/丢 token、aux loss 梯度、ep/ep_dp 组、All2All 与 allgather。

纯 Python 标准库（Python 3.13），固定随机种子，无第三方依赖。
用法：python 大模型并行训练笔记/code/ep_check.py
"""
import math
import random


def softmax(xs):
    m = max(xs)
    e = [math.exp(x - m) for x in xs]
    s = sum(e)
    return [v / s for v in e]


def topk(xs, k):
    return sorted(range(len(xs)), key=lambda i: xs[i], reverse=True)[:k]


# ---------------------------------------------------------------- 1. 容量与丢弃
def capacity_demo():
    print("1 容量与丢 token（E=8, S=4096, drop_policy=probs）")
    random.seed(3)
    E, S = 8, 4096
    for kind in ("uniform", "skewed(expert0 +1.5)"):
        logits = []
        for _ in range(S):
            row = [random.gauss(0, 1) for _ in range(E)]
            if kind.startswith("skewed"):
                row[0] += 1.5
            logits.append(row)
        probs = [softmax(r) for r in logits]
        for k in (1, 2):
            for cf in (1.0, 1.25, 1.5):
                cap = math.ceil(S * k / E * cf)
                picks = [topk(p, k) for p in probs]
                loads = [0] * E
                for pk in picks:
                    for e in pk:
                        loads[e] += 1
                # 每个 expert 保留概率最高的 cap 个 token
                kept = set()
                for e in range(E):
                    cand = [(probs[i][e], i) for i in range(S) if e in picks[i]]
                    cand.sort(reverse=True)
                    for _, i in cand[:cap]:
                        kept.add((i, e))
                tokens_kept = sum(1 for i in range(S)
                                  if any((i, e) in kept for e in picks[i]))
                dropped = S - tokens_kept
                ovf = sum(max(0, loads[e] - cap) for e in range(E))
                used = len(kept)
                pad = E * cap - used
                print(f"   {kind:24s} k={k} cf={cf:.2f} cap={cap:4d} "
                      f"maxload={max(loads):4d} ovf={ovf:4d} "
                      f"dropT={dropped:4d}({dropped / S * 100:5.1f}%) "
                      f"pad={pad:5d}({pad / (E * cap) * 100:4.1f}%)")
    print("   注：Megatron get_capacity = ceil(S*k/E*cf)；GShard 另带 min_capacity 下限。")


# ---------------------------------------------------------------- 2. aux loss
def auxloss_demo():
    print("\n2 aux loss 的梯度路径（E=4, S=8, top-1）")
    random.seed(5)
    E, S = 4, 8
    logits = [[random.gauss(0, 1) for _ in range(E)] for _ in range(S)]
    probs = [softmax(r) for r in logits]
    assign = [topk(p, 1)[0] for p in probs]
    c = [0] * E
    m = [0.0] * E
    for i, e in enumerate(assign):
        c[e] += 1
        m[e] += probs[i][e]
    for e in range(E):
        if c[e]:
            m[e] /= c[e]

    def loss_full(rows):
        ps = [softmax(r) for r in rows]
        cc, mm = [0] * E, [0.0] * E
        for i, e in enumerate(assign):
            cc[e] += 1
            mm[e] += ps[i][e]
        for e in range(E):
            if cc[e]:
                mm[e] /= cc[e]
        return sum(cc[e] / S * mm[e] for e in range(E)) / E

    L = loss_full(logits)
    # 退化版：只留 c_e/S（不可导，数值梯度恒 0）
    L_bad = sum(c[e] / S for e in range(E)) / E
    h = 1e-5
    full_grad, bad_grad = [], []
    for i in range(S):
        gr, gb = [], []
        for e in range(E):
            lp = [row[:] for row in logits]
            lm = [row[:] for row in logits]
            lp[i][e] += h
            lm[i][e] -= h
            gr.append((loss_full(lp) - loss_full(lm)) / (2 * h))
            gb.append(0.0)              # c_e 由 argmax 决定，扰动不改变它
        full_grad.append(gr)
        bad_grad.append(gb)
    # 解析梯度：L = 1/(E*S) * sum_i p[i, assign[i]]
    ana = [[0.0] * E for _ in range(S)]
    for i in range(S):
        ei = assign[i]
        for e in range(E):
            ana[i][e] = (probs[i][e] * ((1.0 if e == ei else 0.0) - probs[i][ei])
                         / (E * S))
    diff = max(abs(full_grad[i][e] - ana[i][e])
               for i in range(S) for e in range(E))
    maxg = max(abs(v) for row in full_grad for v in row)
    print(f"   路由: {assign}, 各 expert 计数 c={c}, m={[round(v, 4) for v in m]}")
    print(f"   L_aux = {L:.6f}；c_e/S 常数项 = {L_bad:.6f}")
    print(f"   含 m_e 的数值梯度 max|g| = {maxg:.6e}；"
          f"仅 c_e/S 的梯度 max|g| = 0.0")
    print(f"   数值梯度 vs 解析 (p_ik*(1[k=e_i]-p_i,e_i))/(E*S): "
          f"max|diff| = {diff:.2e}")
    print("   结论：乘以可导的 m_e 后 L=(1/(E*S))Σ_i p[i, assign_i]，"
          "梯度只流经被选中专家的概率；c_e 本身不可导。")


# ---------------------------------------------------------------- 3. 组构造
def groups_demo():
    print("\n3 组构造：TP=2, EP=4, EDP=2（16 卡，legacy 非 folding, ETP=TP）")
    TP, EP, EDP = 2, 4, 2
    world = TP * EP * EDP

    def rank(tp, ep, edp):
        return tp + TP * (ep + EP * edp)

    def decode(r):
        tp = r % TP
        ep = (r // TP) % EP
        edp = r // (TP * EP)
        return tp, ep, edp

    def group(r, vary):
        t, e, d = decode(r)
        out = []
        for a in range(TP):
            for b in range(EP):
                for c in range(EDP):
                    if (vary == "tp" and (b, c) != (e, d)) or \
                       (vary == "ep" and (a, c) != (t, d)) or \
                       (vary == "edp" and (a, b) != (t, e)) or \
                       (vary == "dense" and a != t):
                        continue
                    out.append(rank(a, b, c))
        return sorted(out)

    print(f"   rank0: tp={decode(0)}; 总卡数 {world}")
    print(f"   tp_group     = {group(0, 'tp')}")
    print(f"   ep_group     = {group(0, 'ep')}")
    print(f"   ep_dp_group  = {group(0, 'edp')}")
    print(f"   dense_dp_grp = {group(0, 'dense')}")
    print(f"   副本数：非 MoE（dense DP）={len(group(0, 'dense'))}，"
          f"专家副本（EDP）={len(group(0, 'edp'))}，"
          f"EP 组={len(group(0, 'ep'))}")
    # 每个 dense replica 的 batch id = ep + EP*edp；TP 组内共享同一个 batch
    same = all((decode(r)[1] + EP * decode(r)[2]) ==
               (decode(rank(decode(r)[0], decode(r)[1], decode(r)[2]))[1]
                + EP * decode(rank(decode(r)[0], decode(r)[1], decode(r)[2]))[2])
               for r in range(world))
    print(f"   batch_id(rank) = ep + EP*edp；TP 组内两卡 batch 相同：{same}")
    # 梯度核对：g[e][b] 为专家 e 在 batch b 上的梯度贡献（3 维向量）
    random.seed(9)
    g = [[[random.gauss(0, 1) for _ in range(3)] for _ in range(8)]
         for _ in range(4)]

    def vadd(a, b):
        return [x + y for x, y in zip(a, b)]

    zero = [0.0, 0.0, 0.0]
    def vsum(vs):
        out = zero[:]
        for v in vs:
            out = vadd(out, v)
        return out

    def vmaxdiff(a, b):
        return max(abs(x - y) for x, y in zip(a, b))

    def local_grad(ep, edp):
        # 本 rank 经 ep_group 的 All2All 看到该 edp 组 4 个 batch 的 token
        bs = [ep2 + EP * edp for ep2 in range(EP)]
        return vsum([g[ep][b] for b in bs])

    for e in (0, 1):
        correct = vsum([g[e][b] for b in range(8)])
        edp_sum = vsum([local_grad(e, d) for d in range(EDP)])
        ep_sum = vsum([local_grad(e2, 0) for e2 in range(EP)])
        tp2_sum = vadd(local_grad(e, 0), local_grad(e, 0))  # 假设 ETP=1 两 TP 卡同数据
        print(f"   expert e{e}: ep_dp_group 求和 vs 正确 max|diff| = "
              f"{vmaxdiff(edp_sum, correct):.2e}")
        print(f"              在 ep_group 内求和 vs 正确 max|diff| = "
              f"{vmaxdiff(ep_sum, correct):.3f}（混入了 e0..e3 四个专家）")
        print(f"              若把 TP 组两张卡当 DP 副本相加：与 2×本地值 "
              f"max|diff| = {vmaxdiff(tp2_sum, [2 * x for x in local_grad(e, 0)]):.1e}"
              f"（精确 2 倍）")
    print("   口径：dense DP=8=EP*EDP，专家副本数=EDP=2；"
          "每个 expert 权重被 ETP*EP=8 张卡按分片持有。")


# ---------------------------------------------------------------- 4. dispatcher
def dispatcher_demo():
    print("\n4 All2All dispatch vs allgather dispatch（P=4, T=3 token/卡, d=2）")
    P, T, d = 4, 3, 2
    random.seed(13)
    tokens = [[[random.uniform(-1, 1) for _ in range(d)] for _ in range(T)]
              for _ in range(P)]
    target = [[random.randrange(P) for _ in range(T)] for _ in range(P)]

    def expert(x, e):
        return [round(v * (e + 1), 6) for v in x]

    # (a) All2All：token 去目标卡，算完送回
    recv = [[[] for _ in range(T)] for _ in range(P)]
    for src in range(P):
        for i in range(T):
            recv[target[src][i]][i].append(tokens[src][i])
    out_a = [[0.0] * d for _ in range(P * T)]
    for r in range(P):
        for src in range(P):
            for i in range(T):
                if target[src][i] == r:
                    out_a[src * T + i] = expert(tokens[src][i], r)
    # (b) allgather：每卡拿到所有 token，只算路由到本卡的 token
    all_tokens = [(src * T + i, tokens[src][i]) for src in range(P)
                  for i in range(T)]
    out_b = [[0.0] * d for _ in range(P * T)]
    for r in range(P):
        for idx, x in all_tokens:
            src, i = divmod(idx, T)
            if target[src][i] == r:
                out_b[idx] = expert(x, r)
    diff = max(abs(a - b) for ra, rb in zip(out_a, out_b)
               for a, b in zip(ra, rb))
    print(f"   两种 dispatcher 输出一致：max|diff| = {diff:.1e}")
    print("   P   All2All 前向每卡发送(token 数)   allgather 前向每卡接收  比值")
    for p in (2, 4, 8):
        a2a = 2 * (p - 1) / p * T * d
        ag = 2 * (p - 1) * T * d
        print(f"   {p:<3d}        {a2a:8.1f}                  {ag:9.1f}"
              f"         {ag / a2a:.0f}x")
    print("   口径：All2All dispatch+combine = 2*(P-1)/P*T*d；"
          "allgather 每卡收全量再发回 = 2*(P-1)*T*d，约 P 倍。")


if __name__ == "__main__":
    capacity_demo()
    auxloss_demo()
    groups_demo()
    dispatcher_demo()
