#!/usr/bin/env python3
"""解码并复算原书 p.10 图 1-4 的 7 条 RISC-V 机器指令。

原书把 C 函数 swap(size_t v[], size_t k) 编译为 7 条 RV64I 汇编，
再给出 7 行 32 位二进制。本脚本按《RISC-V Unprivileged ISA》的
指令编码字段（opcode / rd / funct3 / rs1 / rs2 / funct7 / imm）
把书上的二进制重新解码，再用解码出的字段反向编码，逐位比对。
"""
import sys

print("Python", sys.version.split()[0])

# 原书 p.10 图 1-4 的 7 行机器码（与笔记 §4.4 转写一致）
BOOK_WORDS = [
    "00000000001101011001001100010011",
    "00000000011001010000001100110011",
    "00000000000000110011001010000011",
    "00000000100000110011001110000011",
    "00000000011100110011000000100011",
    "00000000010100110011010000100011",
    "00000000000000001000000001100111",
]
BOOK_ASM = [
    "slli x6, x11, 3",
    "add  x6, x10, x6",
    "ld   x5, 0(x6)",
    "ld   x7, 8(x6)",
    "sd   x7, 0(x6)",
    "sd   x5, 8(x6)",
    "jalr x0, 0(x1)",
]


def sext(v, bits):
    if v & (1 << (bits - 1)):
        v -= 1 << bits
    return v


def decode(word):
    ins = int(word, 2)
    opcode = ins & 0x7F
    rd = (ins >> 7) & 0x1F
    funct3 = (ins >> 12) & 0x7
    rs1 = (ins >> 15) & 0x1F
    rs2 = (ins >> 20) & 0x1F
    funct7 = (ins >> 25) & 0x7F
    if opcode == 0x13 and funct3 == 0x1:          # OP-IMM, SLLI
        shamt = (ins >> 20) & 0x3F
        return dict(mnemonic="slli", rd=rd, rs1=rs1, imm=shamt, kind="I-shift")
    if opcode == 0x33:                             # OP (R-type)
        mn = {0: "add", 4: "xor", 6: "or", 7: "and"}.get(funct3)
        return dict(mnemonic=mn, rd=rd, rs1=rs1, rs2=rs2, funct7=funct7, kind="R")
    if opcode == 0x03 and funct3 == 0x3:          # LOAD, LD
        imm = sext((ins >> 20) & 0xFFF, 12)
        return dict(mnemonic="ld", rd=rd, rs1=rs1, imm=imm, kind="I")
    if opcode == 0x23 and funct3 == 0x3:          # STORE, SD
        imm = sext((((ins >> 25) & 0x7F) << 5) | ((ins >> 7) & 0x1F), 12)
        return dict(mnemonic="sd", rs1=rs1, rs2=rs2, imm=imm, kind="S")
    if opcode == 0x67 and funct3 == 0x0:          # JALR
        imm = sext((ins >> 20) & 0xFFF, 12)
        return dict(mnemonic="jalr", rd=rd, rs1=rs1, imm=imm, kind="I")
    return dict(mnemonic=f"unknown(opcode=0x{opcode:02x})", kind="?")


def fmt(d):
    m = d["mnemonic"]
    if d["kind"] == "R":
        return f"{m:4s} x{d['rd']}, x{d['rs1']}, x{d['rs2']}"
    if d["kind"] == "I-shift":
        return f"{m:4s} x{d['rd']}, x{d['rs1']}, {d['imm']}"
    if d["kind"] == "I":
        return f"{m:4s} x{d['rd']}, {d['imm']}(x{d['rs1']})"
    if d["kind"] == "S":
        return f"{m:4s} x{d['rs2']}, {d['imm']}(x{d['rs1']})"
    return m


def encode(d):
    m = d["mnemonic"]
    if d["kind"] == "R":
        f3 = {"add": 0, "xor": 4, "or": 6, "and": 7}[m]
        return ((d["funct7"] & 0x7F) << 25) | (d["rs2"] << 20) | (d["rs1"] << 15) | (f3 << 12) | (d["rd"] << 7) | 0x33
    if d["kind"] == "I-shift":
        return ((d["imm"] & 0x3F) << 20) | (d["rs1"] << 15) | (1 << 12) | (d["rd"] << 7) | 0x13
    if d["kind"] == "I" and m == "ld":
        return ((d["imm"] & 0xFFF) << 20) | (d["rs1"] << 15) | (3 << 12) | (d["rd"] << 7) | 0x03
    if d["kind"] == "S":
        imm = d["imm"] & 0xFFF
        return (((imm >> 5) & 0x7F) << 25) | (d["rs2"] << 20) | (d["rs1"] << 15) | (3 << 12) | ((imm & 0x1F) << 7) | 0x23
    if d["kind"] == "I" and m == "jalr":
        return ((d["imm"] & 0xFFF) << 20) | (d["rs1"] << 15) | (0 << 12) | (d["rd"] << 7) | 0x67
    raise ValueError(m)


print("\n--- 逐条解码（字段取值 + 反汇编文本）---")
ok = True
for i, (word, want) in enumerate(zip(BOOK_WORDS, BOOK_ASM), 1):
    d = decode(word)
    got = " ".join(fmt(d).split())
    want_norm = " ".join(want.split())
    back = format(encode(d), "032b")
    match = (got == want_norm) and (back == word)
    ok &= match
    print(f"[{i}] {word}")
    print(f"    fields: opcode=0x{int(word,2)&0x7f:02x} rd=x{d.get('rd')} "
          f"rs1=x{d.get('rs1')}" + (f" rs2=x{d.get('rs2')}" if 'rs2' in d else "")
          + f" imm={d.get('imm')}")
    print(f"    decoded: {got:24s} | 书上: {want_norm:24s} | 回编码一致: {back == word}")

print(f"\n结论: 7/7 条机器码与书上汇编一致且可逆编码 = {ok}")

print("\n--- 指令字段结构（验证为何不是随手编的二进制）---")
print("R 型 [31:25]funct7 [24:20]rs2 [19:15]rs1 [14:12]funct3 [11:7]rd [6:0]opcode")
print("I 型 [31:20]imm[11:0] [19:15]rs1 [14:12]funct3 [11:7]rd [6:0]opcode")
print("S 型 [31:25]imm[11:5] [24:20]rs2 [19:15]rs1 [14:12]funct3 [11:7]imm[4:0] [6:0]opcode")
print("swap 的 7 条正好是 RV64I：slli(缩短下标*8) -> add(基址+偏移) -> 2 ld -> 2 sd -> jalr(返回)")

print("\n--- 与 x86-64 编译器输出的对照（同一 swap，gcc 13.3 -O2 实测）---")
print("x86-64: lea (%rdi,%rsi,8),%rax      ; 地址 = v + k*8")
print("        movdqu (%rax),%xmm0         ; 一次读 16 字节（v[k] 和 v[k+1]）")
print("        shufpd $0x1,%xmm0,%xmm0     ; 交换两个 double 通道")
print("        movups %xmm0,(%rax)         ; 写回 16 字节")
print("        ret                         ; 返回")
print("同一语义: RISC-V 书上是 7 条（2 ld + 2 sd），x86-64 编译器用 SSE 压成 5 条。")
print("这正是'指令数取决于 ISA 与编译器'：跨 ISA 比较指令数/MIPS 不可靠。")
