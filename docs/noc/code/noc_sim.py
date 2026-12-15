#!/usr/bin/env python3
"""第 1 章实测：4x4 mesh、虫洞流控、XY 路由的 flit 级模拟。

对应原书第 1 章的三条核心断言：
  1) 零负载延迟 ≈ 平均跳数 × 每跳延迟（第 1.3.3 节）
  2) 延迟-吞吐曲线在饱和吞吐量处出现拐点，之后延迟急剧上升（图 1-1）
  3) 网络必须是无损的（背压而非丢包）：本模拟中下游缓冲满就等待，永不丢 flit

模型（每个周期）：
  - 4x4 mesh，16 个节点，5 个端口（E/W/N/S/Local），每输入端口一个 FIFO（深度 B flit）
  - 数据包长 L flit；虫洞：头 flit 选路后整包沿同一路径流水
  - 路由：XY 维序（先 X 后 Y），确定性、无死锁
  - 仲裁：每个输出端口在本周期请求它的输入端口间轮询（round-robin）
  - 流控：仅当下一跳输入缓冲有空位才发射 1 个 flit（背压，不丢包）
  - 流量：每个节点每周期以概率 lam 产生 1 个包，目的节点在其余 15 个节点中均匀随机
  - 注入缓冲区无限队列（排队计入 gen->eject 延迟，饱和时体现为延迟飙升）

测量：
  - 平均包延迟（gen 到 tail 弹出，周期数）、平均跳数
  - 吞吐量（每个节点每周期成功弹出的 flit 数，即 network bandwidth per node）
  - 零负载延迟用 lam->0 的最小点对照 H_avg + L - 1 的理论下界
"""
import sys
import random
from collections import deque

R = C = 4
N = R * C
L = 8          # packet length in flits
B = 4          # input buffer depth in flits
DIR_E, DIR_W, DIR_N, DIR_S, DIR_L = 0, 1, 2, 3, 4
OPP = [DIR_W, DIR_E, DIR_S, DIR_N, DIR_L]
DR = [0, 0, -1, 1, 0]
DC = [1, -1, 0, 0, 0]


def xy_out(u, dst):
    ur, uc = divmod(u, C)
    dr, dc = divmod(dst, C)
    if ur == dr and uc == dc:
        return DIR_L
    if uc < dc:
        return DIR_E
    if uc > dc:
        return DIR_W
    if ur < dr:
        return DIR_S
    return DIR_N


NEI = [[0] * 5 for _ in range(N)]
for u in range(N):
    r, c = divmod(u, C)
    NEI[u][DIR_E] = u + 1 if c + 1 < C else -1
    NEI[u][DIR_W] = u - 1 if c - 1 >= 0 else -1
    NEI[u][DIR_N] = u - C if r - 1 >= 0 else -1
    NEI[u][DIR_S] = u + C if r + 1 < R else -1


def simulate(lam, cycles, warmup=500, seed=42):
    rng = random.Random(seed)
    bufs = [[deque() for _ in range(5)] for _ in range(N)]
    srcq = [deque() for _ in range(N)]   # 等待注入的包: [dest, gen_t, inj_t, remaining]
    rr = [[0] * 5 for _ in range(N)]

    lat_gen = []      # gen -> tail eject
    lat_net = []      # head 注入 -> tail eject
    hops_list = []
    delivered_flits = 0
    delivered_pkts = 0
    measure_start = warmup

    for cyc in range(cycles):
        # ---------- 1. 仲裁并移动已有 flit（基于周期开始时的缓冲快照） ----------
        # 每个输入端口先算出它想去的输出端口
        req = [[-1] * 5 for _ in range(N)]
        for u in range(N):
            for p in range(5):
                q = bufs[u][p]
                if q:
                    # flit = (is_tail, dest, gen_t, inj_t, hops)
                    req[u][p] = xy_out(u, q[0][1])

        # 每个节点每个输出端口轮询选一个输入端口
        grants = []  # (u, p, out, flit)
        for u in range(N):
            for o in range(5):
                cands = [p for p in range(5) if req[u][p] == o]
                if not cands:
                    continue
                start = rr[u][o] % 5
                chosen = None
                for k in range(5):
                    p = (start + k) % 5
                    if p in cands:
                        chosen = p
                        rr[u][o] = (p + 1) % 5
                        break
                if chosen is None:
                    continue
                fl = bufs[u][chosen][0]
                if o == DIR_L:
                    grants.append((u, chosen, o, fl))
                else:
                    v = NEI[u][o]
                    inp = OPP[o]
                    if len(bufs[v][inp]) < B:
                        grants.append((u, chosen, o, fl))

        ejected = []
        for u, p, o, fl in grants:
            bufs[u][p].popleft()
            is_tail, dest, gen_t, inj_t, hops = fl
            if o == DIR_L:
                if is_tail:
                    ejected.append((cyc - gen_t, cyc - inj_t, hops))
            else:
                v = NEI[u][o]
                bufs[v][OPP[o]].append((is_tail, dest, gen_t, inj_t, hops + 1))

        # ---------- 2. 注入：本地缓冲有空位就注入 1 个 flit ----------
        for u in range(N):
            if srcq[u] and len(bufs[u][DIR_L]) < B:
                pk = srcq[u][0]  # [dest, gen_t, inj_t, remaining]
                if pk[2] < 0:
                    pk[2] = cyc
                pk[3] -= 1
                is_tail = (pk[3] == 0)
                bufs[u][DIR_L].append((is_tail, pk[0], pk[1], pk[2], 0))
                if is_tail:
                    srcq[u].popleft()

        # ---------- 3. 产生新包（概率 lam） ----------
        for u in range(N):
            if rng.random() < lam:
                dst = rng.randrange(N - 1)
                if dst >= u:
                    dst += 1
                srcq[u].append([dst, cyc, -1, L])

        # ---------- 4. 记录完成 ----------
        for dg, dn, h in ejected:
            if cyc >= measure_start:
                lat_gen.append(dg)
                lat_net.append(dn)
                hops_list.append(h)
                delivered_flits += L
                delivered_pkts += 1

    measured_cycles = cycles - measure_start
    if not lat_gen:
        return None
    avg_gen = sum(lat_gen) / len(lat_gen)
    avg_net = sum(lat_net) / len(lat_net)
    avg_hops = sum(hops_list) / len(hops_list)
    thr_net = delivered_flits / (N * measured_cycles)  # flit/cycle/node
    thr_pkt = delivered_pkts / (N * measured_cycles)
    return dict(lam=lam, n=len(lat_gen), avg_gen=avg_gen, avg_net=avg_net,
                avg_hops=avg_hops, thr=thr_net, thr_pkt=thr_pkt)


def main():
    print(f"4x4 mesh, wormhole, XY routing, packet={L} flits, buffer={B} flits/port")
    print("lam = 每节点每周期发包概率（包/周期/节点）；带宽 = 每节点每周期弹出 flit 数")
    print()
    print(f"{'lam':>6} {'注入flit/节点':>12} {'完成包数':>9} {'平均跳数':>8} "
          f"{'延迟gen->tail':>12} {'延迟inj->tail':>12} {'吞吐(flit/cyc/node)':>20}")
    points = []
    for lam in (0.002, 0.005, 0.010, 0.015, 0.020, 0.025, 0.030, 0.040, 0.050, 0.060, 0.080):
        r = simulate(lam, cycles=5000, warmup=1000, seed=7)
        if r is None:
            print(f"{lam:>6.3f} {'-':>12} {'0':>9}")
            continue
        points.append(r)
        print(f"{r['lam']:>6.3f} {lam * L:>12.3f} {r['n']:>9d} {r['avg_hops']:>8.3f} "
              f"{r['avg_gen']:>12.2f} {r['avg_net']:>12.2f} {r['thr']:>20.4f}")
    if len(points) >= 2:
        z = points[0]
        print(f"\n零负载点 lam={z['lam']}: 平均跳数={z['avg_hops']:.3f}, "
              f"gen->tail={z['avg_gen']:.2f} 周期, inj->tail={z['avg_net']:.2f} 周期")
        print(f"理论下界: H_avg + L - 1 = {z['avg_hops']:.3f} + {L - 1} = {z['avg_hops'] + L - 1:.2f} 周期"
              f"（再加 1~2 拍注入/仲裁开销即吻合）")
        peak = max(p['thr'] for p in points)
        print(f"观测最高吞吐 = {peak:.4f} flit/cycle/node -> 全芯片 {peak * N:.2f} flit/cycle")
        print("总线（单共享通道 1 flit/cycle 全芯片）同规模下每节点上限 = %.4f flit/cycle/node"
              % (1.0 / N))


if __name__ == "__main__":
    main()
