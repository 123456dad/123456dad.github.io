"""06 章验证脚本：负载均衡 / TE 环形调度 / 注意力等价性 / 通信量 / 并行组布局。

纯 Python 标准库（Python 3.13），固定随机种子，无第三方依赖。
用法：python 大模型并行训练笔记/code/cp_check.py
"""
import math
import random


# ---------------------------------------------------------------- 1. 负载均衡
def chunk_work(chunk):
    """因果注意力下，第 chunk 个 Q 块要看的 KV 块数（从 0 开始编号）。"""
    return chunk + 1


def naive_assignment(cp):
    """朴素均分：把 2*cp 块按顺序每 rank 分 2 块。"""
    return [[2 * r, 2 * r + 1] for r in range(cp)]


def zigzag_assignment(cp):
    """2*cp 交错切：rank r 拿 r 和 2*cp-1-r。"""
    return [[r, 2 * cp - 1 - r] for r in range(cp)]


def load_balance():
    print("1 朴素均分 vs 2*cp 交错切（因果块工作量 = 块号 + 1）")
    print("   cp=4 的逐卡明细（总块数 2*cp=8）：")
    naive = naive_assignment(4)
    zig = zigzag_assignment(4)
    print("   rank  朴素持有   朴素工作量   zigzag 持有   zigzag 工作量")
    for r in range(4):
        nw = sum(chunk_work(c) for c in naive[r])
        zw = sum(chunk_work(c) for c in zig[r])
        print(f"   {r:>4}  {str(naive[r]):>9}   {nw:>9}   {str(zig[r]):>11}   {zw:>12}")
    for cp in (2, 4, 8, 16):
        nw = [sum(chunk_work(c) for c in row) for row in naive_assignment(cp)]
        zw = [sum(chunk_work(c) for c in row) for row in zigzag_assignment(cp)]
        print(f"   cp={cp:<2}: 朴素 max/min={max(nw) / min(nw):6.2f} "
              f"(公式 (4cp-1)/3 = {(4 * cp - 1) / 3:.2f}) ; "
              f"zigzag max/min={max(zw) / min(zw):.2f} 每卡={zw[0]}(=2cp+1)")
    # zigzag 配对和恒为 2cp+1
    for cp in (2, 4, 8):
        sums = {r + 1 + (2 * cp - r) for r in range(cp)}
        print(f"   cp={cp}: 配对工作量集合 = {sorted(sums)} (应为单元素 2cp+1={2 * cp + 1})")
    print("   结论：'5 倍' 只是 cp=4 的特例；一般朴素均分比值 = (4cp-1)/3，"
          "cp 越大越夸张。")


# ---------------------------------------------------------------- 2. TE 调度
def te_branch(cp, rank, i):
    """TE v1.1 FlashAttnUnpaddedFuncWithCP 前向的每轮分支（causal=True）。

    返回 (q_chunks, kv_chunks, causal_kernel)：
      q_chunks / kv_chunks 为本 rank 视角的全局块号列表（已按 KV 轮转定位）。
    """
    src = (rank - i) % cp
    first_local, second_local = rank, 2 * cp - 1 - rank
    src_first, src_second = src, 2 * cp - 1 - src
    if i == 0:
        return [first_local, second_local], [first_local, second_local], True
    if i <= rank:
        return [first_local, second_local], [src_first], False
    return [second_local], [src_first, src_second], False


def te_schedule():
    print("\n2 TE v1.1 环形调度核对（causal=True，cp 步）")
    cp = 4
    print(f"   cp={cp}, rank=1 的逐轮分支（对照 TE v1.1 attention.py 的 i==0 / i<=rank / else）：")
    print("   step  KV来源rank  Q块号      KV块号     causal  计算量(以 C*C 计)")
    for i in range(cp):
        src = (1 - i) % cp
        qs, kvs, causal = te_branch(cp, 1, i)
        # step 0 是长度 2C 的因果注意力：2C*(2C+1)/2 = 2C^2 + C
        area = "2C^2+C" if causal else f"{len(qs)}C*{len(kvs)}C=2C^2"
        print(f"   {i:>4}  {src:>10}  {str(qs):<10}  {str(kvs):<10}  {str(causal):<6}  {area}")

    print("   每个 rank 的逐轮槽位工作量（按全局因果真值统计，含 step0 对角项）：")
    for cp2 in (2, 4, 8):
        totals = []
        per_step_equal = True
        for r in range(cp2):
            tot = 0
            areas = []
            for i in range(cp2):
                qs, kvs, causal = te_branch(cp2, r, i)
                # 1) 块级评估面积：step0 为 2C^2+C，其余 2C^2；用 C=1 打印系数
                if causal:
                    areas.append("2+C")
                    tot += 2  # 忽略线性项 C 的块面积
                else:
                    assert len(qs) * len(kvs) == 2
                    areas.append(f"{len(qs)}x{len(kvs)}")
                    tot += len(qs) * len(kvs)
                # 2) 检查实际参与计算的 (q,kv) 块对都满足全局因果
                if causal:
                    assert qs[0] < qs[1]
                    pairs = [(qs[0], qs[0]), (qs[1], qs[0]), (qs[1], qs[1])]
                else:
                    pairs = [(q, kv) for q in qs for kv in kvs]
                for q, kv in pairs:
                    assert kv <= q, (cp2, r, i, q, kv)
            totals.append(tot)
            if cp2 == 4:
                print(f"     cp=4 rank {r}: 各步={areas} 块面积合计={tot}C^2（应为 2cp=8）")
        # 3) 覆盖性：每个 Q 块恰好看到所有应看的 KV 块一次
        for r in range(cp2):
            a, b = r, 2 * cp2 - 1 - r
            seen = {a: [], b: []}
            for i in range(cp2):
                qs, kvs, causal = te_branch(cp2, r, i)
                if causal:
                    # 本地 2C 因果：A 行只看 A；B 行看 A 和 B
                    seen[a].extend([a])
                    seen[b].extend([a, b])
                else:
                    for q in qs:
                        seen[q].extend(kvs)
            for q, kvs in seen.items():
                assert sorted(kvs) == list(range(q + 1)), (cp2, r, q, kvs)
        print(f"   cp={cp2}: 每卡块面积合计={totals}（全相等={len(set(totals)) == 1}）"
              f"；覆盖性检查通过（每个 Q 块恰好覆盖 0..q 一次）")
    print("   注：step0 核函数算 2C^2+C 个元素，其余每步 2C^2；"
          "按块面积每步都是 2C^2，逐轮均衡。")


# ---------------------------------------------------------------- 3. 数值等价
def causal_attention(Q, K, V):
    S, D = len(Q), len(Q[0])
    out = [[0.0] * D for _ in range(S)]
    for i in range(S):
        js = range(i + 1)
        scores = [sum(Q[i][d] * K[j][d] for d in range(D)) / math.sqrt(D) for j in js]
        m = max(scores)
        e = [math.exp(s - m) for s in scores]
        z = sum(e)
        for d in range(D):
            out[i][d] = sum(e[t] / z * V[j][d] for t, j in enumerate(js))
    return out


class OnlineState:
    """online softmax：每个 query 行维护 (m, l, acc)。"""

    def __init__(self, rows, D):
        self.m = [-math.inf] * rows
        self.l = [0.0] * rows
        self.acc = [[0.0] * D for _ in range(rows)]

    def update(self, Qb, Kb, Vb, causal):
        D = len(Qb[0])
        for i in range(len(Qb)):
            js = range(i + 1) if causal else range(len(Kb))
            scores = [sum(Qb[i][d] * Kb[j][d] for d in range(D)) / math.sqrt(D) for j in js]
            if not scores:
                continue
            mx = max(scores)
            e = [math.exp(s - mx) for s in scores]
            m_new = max(self.m[i], mx)
            scale = math.exp(self.m[i] - m_new) if self.m[i] != -math.inf else 0.0
            self.l[i] = self.l[i] * scale + sum(e) * math.exp(mx - m_new)
            for d in range(D):
                self.acc[i][d] = self.acc[i][d] * scale + sum(
                    e[t] * Vb[j][d] for t, j in enumerate(js)) * math.exp(mx - m_new)
            self.m[i] = m_new

    def finish(self):
        return [[a / l for a in row] for row, l in zip(self.acc, self.l)]


def ring_forward(Q, K, V, cp, C):
    """按 TE v1.1 的调度模拟 Ring CP 注意力（2cp 块、zigzag 分配）。"""
    S, D = len(Q), len(Q[0])
    assert S == 2 * cp * C
    chunks = lambda X, c: X[c * C:(c + 1) * C]
    out = [None] * S
    for r in range(cp):
        a, b = r, 2 * cp - 1 - r
        states = {a: OnlineState(C, D), b: OnlineState(C, D)}
        for i in range(cp):
            qs, kvs, causal = te_branch(cp, r, i)
            if causal:
                # 本地两块拼成 [A, B] 做因果注意力：
                # A 行看 A(因果)；B 行看 A(全部) 再看 B(因果)
                states[a].update(chunks(Q, a), chunks(K, a), chunks(V, a), causal=True)
                states[b].update(chunks(Q, b), chunks(K, a), chunks(V, a), causal=False)
                states[b].update(chunks(Q, b), chunks(K, b), chunks(V, b), causal=True)
            else:
                for cq in qs:
                    for ck in kvs:
                        states[cq].update(chunks(Q, cq), chunks(K, ck), chunks(V, ck), causal=False)
        out[a * C:a * C + C] = states[a].finish()
        out[b * C:b * C + C] = states[b].finish()
    return out


def numerical_check():
    print("\n3 Ring CP 数值等价性（随机 Q/K/V，因果注意力，对照单卡全注意力）")
    random.seed(7)
    for cp, C in ((2, 1), (2, 2), (4, 1), (4, 2)):
        S, D = 2 * cp * C, 3
        Q = [[random.uniform(-1, 1) for _ in range(D)] for _ in range(S)]
        K = [[random.uniform(-1, 1) for _ in range(D)] for _ in range(S)]
        V = [[random.uniform(-1, 1) for _ in range(D)] for _ in range(S)]
        ref = causal_attention(Q, K, V)
        got = ring_forward(Q, K, V, cp, C)
        diff = max(abs(a - b) for ra, rb in zip(ref, got) for a, b in zip(ra, rb))
        print(f"   cp={cp}, 块长 C={C}, S={S}: max|ring - full| = {diff:.3e}")
        assert diff < 1e-12


# ---------------------------------------------------------------- 4. 通信量
def communication():
    print("\n4 Ring CP 每卡每层单向发送量（b=1, s=32768, head_dim=128, bf16=2B; 1 GiB=2^30）")
    b, s, dh, bytes_per = 1, 32768, 128, 2
    print("   公式：(cp-1)/cp * 2(K,V) * b*s*h_kv * 2 bytes，h_kv = n_kv_heads * head_dim")
    for name, n_kv in (("MHA  64 头", 64), ("GQA  8 头", 8), ("MQA  1 头", 1)):
        h_kv = n_kv * dh
        vals = []
        for cp in (2, 4, 8, 16):
            gb = (cp - 1) / cp * 2 * b * s * h_kv * bytes_per / (2 ** 30)
            vals.append(f"cp={cp}:{gb:.4f}")
        print(f"   {name} (h_kv={h_kv:>5}): " + "  ".join(vals))
    h_kv = 8 * dh
    print("   同一 h_kv=1024 下 cp 的趋势：")
    base = 2 * b * s * h_kv * bytes_per / (2 ** 30)
    for cp in (2, 4, 8, 16):
        frac = (cp - 1) / cp
        print(f"     cp={cp:<2}: 系数 (cp-1)/cp={frac:.4f}, 单卡={frac * base:.4f} GiB, "
              f"组内合计={cp * frac * base:.4f} GiB")
    print("   注：单卡随 cp 单调上升并趋近整份 KV 大小（不会下降）；"
          "GQA 靠缩小 h_kv 同比例省通信。")


# ---------------------------------------------------------------- 5. 并行组
def make_groups(sizes, order):
    total = 1
    for a in order:
        total *= sizes[a]
    strides = {}
    acc = 1
    for a in order:
        strides[a] = acc
        acc *= sizes[a]

    def coords(rank):
        return {a: (rank // strides[a]) % sizes[a] for a in order}

    groups = {}
    for a in order:
        table = {}
        for r in range(total):
            c = coords(r)
            key = tuple((b, c[b]) for b in order if b != a)
            table.setdefault(key, []).append(r)
        groups[a] = sorted(sorted(v) for v in table.values())
    return groups, coords


def group_layout():
    print("\n5 并行组布局核对（16 卡：tp=2, cp=2, ep=1, dp=2, pp=2）")
    sizes = {"tp": 2, "cp": 2, "ep": 1, "dp": 2, "pp": 2}
    for label, order in (("Megatron 默认 tp-cp-ep-dp-pp", "tp-cp-ep-dp-pp"),
                         ("Llama 3 报告图 TP-CP-PP-DP", "tp-cp-pp-dp")):
        groups, coords = make_groups(sizes, order.split("-"))
        print(f"   {label}:")
        for a in order.split("-"):
            g0 = next(g for g in groups[a] if 0 in g)
            print(f"     {a.upper():<2} 含 g0 的组: {g0}")
        print(f"     g0 坐标: {coords(0)}；g2 坐标: {coords(2)}")
    print("   结论：两种顺序下 TP/CP 组都相同（g0-g1 / g0-g2）；"
          "DP 与 PP 组互换（g0-g4 是 DP 还是 PP 取决于 order）。")


def divisibility():
    print("\n6 序列长度约束（seq % (2*cp) == 0，对照 Megatron arguments.py 断言）")
    for seq, cp in ((131072, 16), (8192, 4), (8000, 4), (8190, 4), (32768, 8)):
        print(f"   seq={seq:<7} cp={cp:<2} 2*cp={2 * cp:<2} "
              f"余数={seq % (2 * cp)} -> {'OK' if seq % (2 * cp) == 0 else 'FAIL(需 padding)'}")


if __name__ == "__main__":
    load_balance()
    te_schedule()
    numerical_check()
    communication()
    group_layout()
    divisibility()
