import math, random

def matmul(A, B):
    Bt = list(zip(*B))
    return [[sum(a * b for a, b in zip(row, col)) for col in Bt] for row in A]

def T(A):
    return [list(r) for r in zip(*A)]

def add(A, B):
    return [[a + b for a, b in zip(ra, rb)] for ra, rb in zip(A, B)]

def maxdiff(A, B):
    return max(abs(a - b) for ra, rb in zip(A, B) for a, b in zip(ra, rb))

def gelu(x):
    return 0.5 * x * (1.0 + math.erf(x / math.sqrt(2.0)))

def mat_gelu(A):
    return [[gelu(v) for v in row] for row in A]

def cols(M, lo, hi):
    return [row[lo:hi] for row in M]

def softmax_rows(S):
    out = []
    for row in S:
        m = max(row)
        e = [math.exp(v - m) for v in row]
        s = sum(e)
        out.append([v / s for v in e])
    return out

random.seed(7)
bs, h, hff, tp = 8, 8, 32, 2
X = [[random.uniform(-1, 1) for _ in range(h)] for _ in range(bs)]
A = [[random.uniform(-0.3, 0.3) for _ in range(hff)] for _ in range(h)]
B = [[random.uniform(-0.3, 0.3) for _ in range(h)] for _ in range(hff)]

# ---------- 1. MLP ----------
Y_ref = matmul(mat_gelu(matmul(X, A)), B)

parts = []
for r in range(tp):
    Ar = cols(A, r * hff // tp, (r + 1) * hff // tp)   # 列切: (h, 4h/tp)
    Br = B[r * hff // tp:(r + 1) * hff // tp]          # 行切: (4h/tp, h)
    Hr = mat_gelu(matmul(X, Ar))                       # 本地 GELU
    parts.append(matmul(Hr, Br))                       # 部分和
Y_tp = add(parts[0], parts[1])
print("1a col-A + row-B (Megatron f/g): max|diff| =", maxdiff(Y_ref, Y_tp))

# 反例：行切 A，且把 GELU 放在归约之前
parts_w = []
for r in range(tp):
    Xr = cols(X, r * h // tp, (r + 1) * h // tp)       # (bs, h/tp)
    Ar = A[r * h // tp:(r + 1) * h // tp]              # (h/tp, 4h)
    parts_w.append(mat_gelu(matmul(Xr, Ar)))
H_wrong = add(parts_w[0], parts_w[1])
print("1b row-A, GELU(partial) then sum: max|diff| =",
      maxdiff(Y_ref, matmul(H_wrong, B)))
H_ok = mat_gelu(add(matmul(cols(X, 0, h // tp), A[0:h // tp]),
                    matmul(cols(X, h // tp, h), A[h // tp:h])))
print("   control: sum first, then GELU: max|diff| =",
      maxdiff(Y_ref, matmul(H_ok, B)))

# ---------- 2. Attention ----------
heads, hd = 4, 2
Wq = [[random.uniform(-0.3, 0.3) for _ in range(h)] for _ in range(h)]
Wk = [[random.uniform(-0.3, 0.3) for _ in range(h)] for _ in range(h)]
Wv = [[random.uniform(-0.3, 0.3) for _ in range(h)] for _ in range(h)]
Wo = [[random.uniform(-0.3, 0.3) for _ in range(h)] for _ in range(h)]

def attn_heads(X, ids):
    blocks = []
    for i in ids:
        lo, hi = i * hd, (i + 1) * hd
        Q, K, V = (matmul(X, cols(W, lo, hi)) for W in (Wq, Wk, Wv))
        S = [[s / math.sqrt(hd) for s in row] for row in matmul(Q, T(K))]
        blocks.append(matmul(softmax_rows(S), V))      # (bs, hd)
    return [[blk[r][c] for blk in blocks for c in range(hd)]
            for r in range(len(X))]

C_full = attn_heads(X, range(heads))
Y_attn_ref = matmul(C_full, Wo)
Y_attn_tp = None
for r in range(tp):
    ids = range(r * (heads // tp), (r + 1) * (heads // tp))
    Cr = attn_heads(X, ids)                            # (bs, h/tp)
    partial = matmul(Cr, Wo[r * h // tp:(r + 1) * h // tp])
    Y_attn_tp = partial if Y_attn_tp is None else add(Y_attn_tp, partial)
print("2 head-split attention: max|diff| =", maxdiff(Y_attn_ref, Y_attn_tp))
for hh, t in [(40, 8), (32, 8), (40, 16), (3, 2)]:
    print(f"   heads={hh:2d} tp={t:2d}: divisible={hh % t == 0}, heads/rank={hh / t}")

# ---------- 3. Communication accounting ----------
class Comm:
    def __init__(self):
        self.calls = self.elems = 0
    def allreduce(self, M):
        self.calls += 1
        self.elems += len(M) * len(M[0])

comm = Comm()
# 前向：MLP 的 g（输出 h）+ Attention 的 g（输出 h）各 1 次
comm.allreduce(Y_tp)
comm.allreduce(Y_attn_tp)
fwd = (comm.calls, comm.elems)
# 反向：MLP 的 f（dX，h）+ Attention 的 f（dX，h）各 1 次
comm.allreduce([[0.0] * h for _ in range(bs)])
comm.allreduce([[0.0] * h for _ in range(bs)])
print(f"3 per-layer AllReduce: fwd={fwd[0]}/{fwd[1]} elems, "
      f"total={comm.calls} calls/{comm.elems} elems "
      f"(=4*bs*h={4 * bs * h}); ring cost 2N -> {2 * comm.elems} "
      f"(=8*bs*h={8 * bs * h})")

# ---------- 4. Vocab-parallel cross entropy ----------
V = 64
logits = [[random.uniform(-2, 2) for _ in range(V)] for _ in range(bs)]
targets = [random.randrange(V) for _ in range(bs)]

def ce_full(L, y):
    tot = 0.0
    for row, t in zip(L, y):
        m = max(row)
        lse = m + math.log(sum(math.exp(v - m) for v in row))
        tot += lse - row[t]
    return tot / len(y)

ref_ce = ce_full(logits, targets)
shards = [cols(logits, r * V // tp, (r + 1) * V // tp) for r in range(tp)]
gmax = [max(max(sh[b]) for sh in shards) for b in range(bs)]
local_sum = [[sum(math.exp(v - gmax[b]) for v in sh[b]) for b in range(bs)]
             for sh in shards]
gsum = [sum(local_sum[r][b] for r in range(tp)) for b in range(bs)]
tgt_parts = []
for r, sh in enumerate(shards):
    lo, hi = r * V // tp, (r + 1) * V // tp
    tgt_parts.append([sh[b][targets[b] - lo] - gmax[b]
                      if lo <= targets[b] < hi else 0.0 for b in range(bs)])
tgt = [sum(tgt_parts[r][b] for r in range(tp)) for b in range(bs)]
tp_ce = sum(math.log(gsum[b]) - tgt[b] for b in range(bs)) / bs
print(f"4 vocab-parallel CE: full={ref_ce:.12f} tp={tp_ce:.12f} "
      f"max|diff|={abs(ref_ce - tp_ce):.3e}")
print(f"   allreduced elems: 3 x bs = {3 * bs}; "
      f"naive logits allgather = bs*V = {bs * V}; "
      f"ratio = {bs * V / (3 * bs):.1f}x")

shift = 1000.0
L_shift = [[v + shift for v in row] for row in logits]
print(f"   +{shift:.0f} shift: CE delta = "
      f"{abs(ce_full(L_shift, targets) - ref_ce):.3e}")
try:
    for row, t in zip(L_shift, targets):
        math.log(sum(math.exp(v) for v in row)) - row[t]
    print("   naive exp without max: no overflow")
except OverflowError:
    print("   naive exp without max: OverflowError "
          "(stable path does allreduce(MAX) first)")
