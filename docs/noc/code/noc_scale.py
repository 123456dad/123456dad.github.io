#!/usr/bin/env python3
"""第 1 章扩展计算：总线 / 扁平交叉开关 / 层级交叉开关 / 2D mesh 的扩展性账本。

把 §1.1.3 的定性演进（总线 -> 交叉开关 -> 层级 -> NoC）摊成数字：
  N=4,8,16,64,100 时各自的交叉点/端口/跳数/对分带宽。
口径：
  - 总线：全网共享 1 个通道，单节点公平份额 = 1/N（以单链路带宽为 1）。
  - 扁平交叉开关：N 节点互连需 N^2 个交叉点（若另加 1 个内存端口则 (N+1)^2）。
  - 层级交叉开关：每 4 核一簇；簇内 5x5（4 核+1 上行端口），簇间 (N/4)x(N/4)？
    这里同时给出「纯簇内 4x4 + 全局 (N/4)x(N/4)」与「书里 Rock 的 8x 说法」对照。
  - 2D mesh（n x n, N=n^2）：无向链路数 2n(n-1)，对分割断 n 条链路，
    均匀随机流量平均跳数由枚举得到（不含 src==dst）。
"""
from itertools import product


def avg_hops_mesh(n):
    nodes = list(product(range(n), range(n)))
    total = 0
    cnt = 0
    for a in nodes:
        for b in nodes:
            if a == b:
                continue
            total += abs(a[0] - b[0]) + abs(a[1] - b[1])
            cnt += 1
    return total / cnt


print("=" * 78)
print("A. 2D mesh（n x n 网格，N=n^2）：精确枚举的平均跳数（均匀随机，不含自身）")
print("=" * 78)
print(f"{'N':>4} {'n':>3} {'平均跳数':>10} {'链路数(无向)':>12} {'对分链路(无向)':>14} {'节点端口数':>10}")
for n in (2, 3, 4, 8, 10):
    N = n * n
    links = 2 * n * (n - 1)
    bisect = n                       # 沿中线横切，只切断 n 条无向链路（双向各 1 flit/cycle -> 2n 单向容量）
    print(f"{N:>4} {n:>3} {avg_hops_mesh(n):>10.4f} {links:>12} {bisect:>14} {5:>10}")

print("\n注：2D mesh 的对分切一刀只切 n 条（不是 2n）；下表用 n 口径。")
print()
print("=" * 78)
print("B. 四种互连随 N 的扩展（带宽按单链路=1 flit/cycle）")
print("=" * 78)
print(f"{'N':>4} | {'总线/节点':>10} | {'扁平交叉点':>12} | {'对分带宽(mesh)':>14} | {'mesh平均跳数':>12}")
for N in (4, 8, 16, 64, 100):
    n = int(round(N ** 0.5))
    bus_per_node = 1.0 / N
    xbar_pts = N * N
    mesh_bisect = n if n * n == N else None
    hops = avg_hops_mesh(n) if n * n == N else None
    bs = f"{mesh_bisect}" if mesh_bisect else "-"
    hs = f"{hops:.2f}" if hops else "-"
    print(f"{N:>4} | {bus_per_node:>10.4f} | {xbar_pts:>12} | {bs:>14} | {hs:>12}")

print("\n总线口径：单通道 1 flit/cycle 由 N 节点公平分享 -> 每节点 1/N，且 N 越大仲裁延迟越大。")
print("mesh 口径：总链路数 O(N)、对分带宽 O(sqrt(N))、平均跳数 O(sqrt(N))。")

print("\n" + "=" * 78)
print("C. Sun's Rock 16 核：扁平 17x17 vs 层级交叉开关（原书称面积 >= 小 8 倍）")
print("=" * 78)
flat = 17 * 17
print(f"扁平 17x17 交叉点 = {flat}（16 核 + 1 个端口）")
for desc, pts in [
    ("4 簇，每簇 4 核用 4x4，另有全局 5x5", 4 * 16 + 25),
    ("4 簇，每簇 5x5（4核+1上联），无额外全局", 4 * 25),
    ("4 簇，每簇 4x4 + 全局 4x4", 4 * 16 + 16),
    ("4 簇，每簇 5x5 + 全局 5x5", 4 * 25 + 25),
]:
    print(f"{desc:38s}: 交叉点 {pts:>3}, 扁平/层级 = {flat / pts:.2f}x")
print("结论：纯交叉点计数只能解释 2.3x~4.6x，原书的 8x 是包含连线/多路器/仲裁的整体面积口径，")
print("      笔记保留原值并标明口径差异。")

print("\n" + "=" * 78)
print("D. 零负载延迟的简单估算（每跳延迟 t_hop 归一化为 1）")
print("=" * 78)
for n in (4, 8, 16, 32):
    h = avg_hops_mesh(int(n ** 0.5)) if n ** 0.5 == int(n ** 0.5) else None
    if h:
        print(f"mesh {int(n**0.5)}x{int(n**0.5)} (N={n:>2}): 平均跳数={h:.3f} -> 零负载延迟≈{h:.3f} t_hop（不含注入/串行化）")
