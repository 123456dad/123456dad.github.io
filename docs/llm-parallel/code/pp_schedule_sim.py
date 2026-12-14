"""Discrete-slot pipeline simulator for GPipe / 1F1B (pure Python).

One chunk's forward (F) or backward (B) costs 1 slot; a physical stage runs
at most one op per slot. Dependencies:
  F(c, mb) needs F(c-1, mb) (c>0) and F(c, mb-1) (same chunk, mb order)
  B(c, mb) needs F(c, mb) and B(c+1, mb) (c<P-1)
Run: python pp_schedule_sim.py
"""


def simulate(p, m, mode="gp", max_slots=100000):
    def seq_for_stage(r):
        if mode == "gp":                        # all F, then all B
            out = [("F", r, mb) for mb in range(m)]
            out += [("B", r, mb) for mb in range(m - 1, -1, -1)]
            return out
        if mode == "1f1b":
            warm = min(m, max(0, p - r - 1))
            out = [("F", r, i) for i in range(warm)]
            for i in range(m - warm):
                out.append(("F", r, warm + i))
                out.append(("B", r, i))
            out += [("B", r, i) for i in range(m - warm, m)]
            return out
        raise ValueError(mode)

    P = p
    seqs = [seq_for_stage(r) for r in range(p)]
    ptr = [0] * p
    done = set()
    live = [0] * p
    peak = [0] * p
    t = 0
    total = sum(len(s) for s in seqs)
    completed = 0
    while completed < total and t < max_slots:
        ready = []
        for r in range(p):
            if ptr[r] >= len(seqs[r]):
                continue
            op, c, mb = seqs[r][ptr[r]]
            if op == "F":
                ok = ((c == 0 or ("F", c - 1, mb) in done) and
                      (mb == 0 or ("F", c, mb - 1) in done))
            else:
                ok = (("F", c, mb) in done and
                      (c == P - 1 or ("B", c + 1, mb) in done))
            if ok:
                ready.append((r, op, c, mb))
        for r, op, c, mb in ready:
            done.add((op, c, mb))
            ptr[r] += 1
            completed += 1
            live[r] += 1 if op == "F" else -1
            peak[r] = max(peak[r], live[r])
        t += 1
    ideal = 2 * m
    return t, t - ideal, (t - ideal) / t, max(peak)


if __name__ == "__main__":
    print("=== GPipe vs 1F1B ===")
    for p, m in [(4, 8), (8, 8), (8, 16), (8, 32), (8, 64), (8, 133)]:
        for mode in ("gp", "1f1b"):
            ms, b, frac, pk = simulate(p, m, mode)
            print(f"p={p} m={m:3d} {mode:5s}: makespan={ms:3d} "
                  f"bubble={b:2d} frac={frac:.4f} peak_act={pk}")

    ok = {"gp": True, "1f1b": True}
    for p in range(2, 9):
        for m in range(2, 40):
            exp = (p - 1) / (m + p - 1)
            for mode in ("gp", "1f1b"):
                if abs(simulate(p, m, mode)[2] - exp) > 1e-12:
                    ok[mode] = False
    print("\nformula (p-1)/(m+p-1) on p=2..8, m=2..39:",
          f"GPipe={ok['gp']}, 1F1B={ok['1f1b']}")

    print("\n=== interleaved formula (analytic check) ===")
    for p, m, v in [(4, 8, 2), (8, 32, 2), (8, 64, 2), (8, 64, 4)]:
        exact = (p - 1) / (v * m + p - 1)
        paper = (p - 1) / (v * m)
        print(f"p={p} m={m:2d} v={v}: exact={exact:.4f} "
              f"paper-approx={paper:.4f} m%p={m % p}")
