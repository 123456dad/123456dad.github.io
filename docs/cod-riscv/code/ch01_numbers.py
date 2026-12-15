#!/usr/bin/env python3
"""第 1 章所有数值例题与表格的复算校验。

对应原书（RISC-V 版）第 1 章印刷页 1-37：
  - p.23-24 性能定义与例题（2 GHz / 10 s -> 6 s）
  - p.26-27 CPI 与指令分布例题（序列 1 vs 序列 2）
  - p.27-28 编译器升级自我检测（0.6x 指令数 * 1.1x CPI）
  - p.29-30 相对功耗例题（0.85 / 0.85 / 0.85 -> 0.85^4）
  - p.32-33 十进制前缀 vs 二进制前缀偏差表
  - p.35-37 MIPS 自我检测（A 4000 MIPS 但 B 更快）
  - p.36 Amdahl 陷阱（80% 占比，求 5 倍加速为何无解）

输出全部保留中间量，便于与正文逐行核对。
"""
from math import prod


def line(title):
    print("\n" + "=" * 68)
    print(title)
    print("=" * 68)


line("1. 性能与执行时间成反比")
t_a, t_b = 10.0, 15.0
print(f"A=10s, B=15s: Perf_A/Perf_B = {t_b}/{t_a} = {t_b / t_a:.4f}x")
print(f"B 比 A 慢: 1 - {t_a}/{t_b:.4f} = {1 - t_a / t_b:.4f}（约 1/3）")

line("2. 例题：A(2GHz, 10s) 改到 B 需 6s，周期数 1.2 倍")
f_a = 2e9
t_a = 10.0
cycles_a = t_a * f_a
cycles_b = 1.2 * cycles_a
f_b = cycles_b / 6.0
print(f"cycles_A = 10 s * 2e9 Hz = {cycles_a:.3e}")
print(f"cycles_B = 1.2 * cycles_A = {cycles_b:.3e}")
print(f"f_B = cycles_B / 6 s = {f_b:.3e} Hz = {f_b / 1e9:.1f} GHz")
print(f"f_B / f_A = {f_b / f_a:.2f}x")

line("3. 例题：相同 ISA，同一程序（指令数 I 相同）比较 A/B")
t_cycle_a, cpi_a = 250e-12, 2.0
t_cycle_b, cpi_b = 500e-12, 1.2
time_a_per_i = cpi_a * t_cycle_a
time_b_per_i = cpi_b * t_cycle_b
print(f"T_A / I = 2.0 * 250ps = {time_a_per_i * 1e12:.1f} ps")
print(f"T_B / I = 1.2 * 500ps = {time_b_per_i * 1e12:.1f} ps")
print(f"Perf_A / Perf_B = {time_b_per_i / time_a_per_i:.4f}x")

line("4. 例题：指令分布（CPI 1/2/3）序列 1 vs 序列 2")
seq1 = {1: 2, 2: 1, 3: 2}   # 指令数 by CPI
seq2 = {1: 4, 2: 1, 3: 1}
for name, seq in (("序列1", seq1), ("序列2", seq2)):
    n = sum(seq.values())
    cyc = sum(cpi * cnt for cpi, cnt in seq.items())
    print(f"{name}: 指令数={n}, 总周期={cyc}, CPI={cyc / n:.3f}")
print("结论：序列2 指令更多(6>5)，但周期更少(9<10) -> 更快")

line("5. 自我检测：编译器升级（指令数 0.6x，CPI 1.1x，原 15s）")
base = 15.0
new_time = base * 0.6 * 1.1
print(f"新时间 = 15 * 0.6 * 1.1 = {new_time:.2f} s")

line("6. 例题：相对功耗（电容 0.85x，电压 0.85x，频率 0.85x）")
ratio = 0.85 * (0.85 ** 2) * 0.85
print(f"P_new/P_old = 0.85 * 0.85^2 * 0.85 = 0.85^4 = {ratio:.4f}")
print(f"电压单独贡献: 0.85^2 = {0.85 ** 2:.4f}；总功耗约为原来的 {ratio * 100:.1f}%")
print(f"原书口径: 频率 1000x、功耗仅 30x。若按 P∝C·V²·f 且只算 V，则 (V_new/V_old)^2 = 30/1000 = {30/1000:.4f}"
      f" -> V 约降到 { (30/1000)**0.5:.3f}（5V -> {5*(30/1000)**0.5:.2f}V）")
print(f"但若取书上'5V -> 1V'，电压平方项为 1/25，再乘以 1000 倍频率 => 功耗应为 {1000/25:.0f}x；")
print("书上说约 30x 是把电容随工艺缩小等也算进去的粗略口径，不能严格按 5V->1V 反推。")

line("7. 十进制前缀 vs 二进制前缀的偏差")
for i, unit in enumerate(["KB", "MB", "GB", "TB", "PB", "EB", "ZB", "YB"], start=1):
    dec = 10 ** (3 * i)
    bina = 2 ** (10 * i)
    print(f"{unit:2s}: 10^{3*i:<2d} = {dec:>24,d} | 2^{10*i:<2d} = {bina:>24,d} | 偏差 = {(bina / dec - 1) * 100:5.2f}%")

line("8. MIPS 与执行速度自我检测")
instr_a, freq_a, cpi_a = 100e8, 4e9, 1.0
instr_b, freq_b, cpi_b = 80e8, 4e9, 1.1
mips_a = freq_a / (cpi_a * 1e6)
mips_b = freq_b / (cpi_b * 1e6)
time_a = instr_a * cpi_a / freq_a
time_b = instr_b * cpi_b / freq_b
print(f"MIPS_A = {mips_a:.1f} MIPS, MIPS_B = {mips_b:.1f} MIPS -> A 的 MIPS 更高")
print(f"CPU 时间_A = {time_a:.2f} s, CPU 时间_B = {time_b:.2f} s -> B 更快")
print(f"B 的指令数少 {100 * (1 - instr_b / instr_a):.0f}%，CPI 高 {100 * (cpi_b / cpi_a - 1):.0f}%")

line("9. Amdahl 陷阱：100s 程序有 80s 可优化，想加速 5 倍（20s）")
t_old, frac, target = 100.0, 0.8, 5.0
opt, rest = t_old * frac, t_old * (1 - frac)
max_speedup = t_old / rest
print(f"可优化部分 = {opt:.0f} s，不可优化部分 = {rest:.0f} s")
print(f"即使可优化部分降到 0，最短时间 = {rest:.0f} s -> 最大加速比 = {max_speedup:.1f}x")
remain_for_opt = t_old / target - rest
print(f"目标总时间 = {t_old / target:.0f} s，减去不可优化部分 {rest:.0f} s 后，可优化部分需为 {remain_for_opt:.0f} s")
print("于是要求 80/n = 0 -> 无解；只要目标时间 <= 不可优化部分，方程就无解")

line("10. 基准测试：几何平均与参考机选择")
# 两台被测机 A/B 在 3 个程序上的执行时间；ref 变换后 A vs B 的几何平均比值不变
tA = [100.0, 200.0, 50.0]
tB = [80.0, 210.0, 45.0]
for name, ref in (("ref1", [120.0, 150.0, 80.0]), ("ref2", [180.0, 300.0, 60.0])):
    rA = [r / t for r, t in zip(ref, tA)]
    rB = [r / t for r, t in zip(ref, tB)]
    gm = lambda xs: prod(xs) ** (1 / len(xs))
    print(f"{name}: A 的 SPEC 几何平均={gm(rA):.4f}, B 的={gm(rB):.4f}, "
          f"A/B 相对性能={gm(rA)/gm(rB):.4f} (理论=geom(tB/tA)={gm([b/a for a,b in zip(tA,tB)]):.4f})")
print(f"用算术平均: A={sum(tA)/3:.2f}s, B={sum(tB)/3:.2f}s -> 看不出比例关系；")
print("几何平均对'每个程序速度比'取对数平均，所以参考机常数因子在 A/B 比较中约掉。")
