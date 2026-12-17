# 《汇编语言（第 4 版）》学习笔记（16 位原书 + 32 位对照 + x86-64 扩展）

> 原著：王爽《汇编语言（第 4 版）》，清华大学出版社（本目录 PDF 为扫描版，共 348 页）。
> 本目录按章整理为 19 篇 Markdown：**第 1–17 章**逐章笔记 + **综合研究**（研究试验 1–5）+ **附注**（附注 1–5）。每篇包含「本章速览 → 原书内容 → 权威核对与 x86-64 对照 → 小结与易错点」，章末页脚可顺序翻页。

## 先说清楚：这本书不是讲 32 位

原书正文的**主线是 16 位 8086 实模式**：`AX/BX/CX/DX` 是 16 位、地址 20 位、段:偏移寻址、`int 21h`、Debug 的 `u/t/p`。32 位（i386 保护模式、`eax/ebx`、平坦 4 GB）只在少数延伸说明中出现。因此本笔记按三层组织：

| 层次 | 内容 | 写法 |
|---|---|---|
| **原书主线** | 16 位 8086、DOS 实模式、MASM 5.x / Debug | 完整保留：寄存器、寻址、栈、中断、端口、BIOS 例程 |
| **32 位对照** | 从 8086 到 i386 的保护模式/平坦模型 | 在相应章节用 `> 📌 32 位对照` / 表格点出差异（如 `eax`、32 位寻址、保护模式中断） |
| **x86-64 扩展（重点）** | 长模式、64 位寄存器与寄存器传参、SysV / Microsoft ABI、ELF64 与系统调用、页表与 non-canonical 地址 | 每章专设「64 位对照」小节，数据来自权威手册 + WSL Ubuntu 24.04 实测 |

> ⚠️ 不要把 16 位教材里的常数直接搬到 64 位：`65536` → `2^64`、`[bp+4]` → 寄存器或 `[rsp+8]`、`ret 4` → 调用者 `add rsp`、`E9 rel16`(3B) → `E9 rel32`(5B)、`div r16` 的 `DX:AX` → `div r64` 的 `RDX:RAX`。

## 目录

| 笔记 | 原书章 | 核心内容 | x86-64 补充要点 |
|---|---|---|---|
| [01. 基础知识](01.%20基础知识.md) | 第 1 章 | 机器语言/汇编语言、存储器、总线、内存地址空间；8086 不是 32 位 | 寻址空间 20 位 → 48 位有效虚拟地址、canonical address、MMIO 与端口 I/O |
| [02. 寄存器](02.%20寄存器.md) | 第 2 章 | 通用寄存器、段寄存器 `CS/DS/SS/ES`、`CS:IP`、`jmp`、Debug | 16 个 64 位 GPR、32 位写零扩展、64 位立即数编码、RIP 与 GDB |
| [03. 寄存器(内存访问)](03.%20寄存器%28内存访问%29.md) | 第 3 章 | 小端存储、`DS:[addr]`、栈、`SS:SP`、`push/pop` | 8 字节栈槽、长模式段基址、FS/GS 与 TLS、16 字节栈对齐、Windows shadow space |
| [04. 第一个程序](04.%20第一个程序.md) | 第 4 章 | 源程序结构、`masm`/`link`、DOS PSP、`int 21h` 4ch、Debug 跟踪 | ELF64/PE32+、`_start`、`syscall write/exit`、PIE/ASLR、`argc/argv/auxv` |
| [05. BX和loop指令](05.%20BX和loop指令.md) | 第 5 章 | `[bx]`、`loop`、`jcxz`、Debug 与 MASM 对 `[0]` 的差异、段前缀、安全空间 | `loop RCX`、`jrcxz`、`base+index*scale+disp`、RIP 相对、`0x200` 不再安全 |
| [06. 包含多个段的程序](06.%20包含多个段的程序.md) | 第 6 章 | 代码中放数据/栈、多段程序、`assume`、段与段寄存器 | `.text/.data/.bss/.rodata`、ELF Section 与 Segment、内核建栈、`_start` 压栈 |
| [07. 更灵活的定位内存地址的方法](07.%20更灵活的定位内存地址的方法.md) | 第 7 章 | `and/or` 大小写转换、`[bx+idata]`、`SI/DI`、`[bx+si]`、`[bx+si+idata]` | 比例因子寻址（scale 1/2/4/8）、`RSP` 不可作 index、`movzx/movsx`、二维数组 |
| [08. 数据处理的两个基本问题](08.%20数据处理的两个基本问题.md) | 第 8 章 | 数据位置（立即/寄存器/内存）、`word/byte ptr`、`div`、`dd`、`dup`、结构数据 | `div r64`、`cqo/idiv`、结构体对齐与偏移实测、Power idea 数据表 |
| [09. 转移指令的原理](09.%20转移指令的原理.md) | 第 9 章 | `offset`、`jmp short/near/far`、`jmp reg`、`jmp [mem]`、`jcxz`、相对位移 | `rel8/rel32`、jump table、PIC/PIE、`cmov`、间接跳转 `jmp qword ptr [mem]` |
| [10. CALL和RET指令](10.%20CALL和RET指令.md) | 第 10 章 | `call/ret/retf` 五种调用、`mul`、参数传递、寄存器冲突、`show_str/divdw/dtoc` | 64 位 `call` 压入 RIP、SysV 与 Microsoft 参数寄存器、`ret` 不弹参数、课程设计 1 |
| [11. 标志寄存器](11.%20标志寄存器.md) | 第 11 章 | `ZF/PF/SF/CF/OF/DF/TF/IF`、`adc/sbb/cmp`、`jcc`、串操作 `rep movs`、`pushf/popf` | `RFLAGS`、`pushfq/popfq`、`rep movsb/movsq`（RSI/RDI/RCX）、DF=0 约定 |
| [12. 内中断](12.%20内中断.md) | 第 12 章 | 内中断来源、IVT、中断过程、`iret`、0 号中断、单步中断、实验 12 | 64 位 IDT、16 字节门描述符、`iretq`、`syscall` 与 IDT 的分工 |
| [13. int指令](13.%20int指令.md) | 第 13 章 | `int n`、中断例程安装、栈帧、BIOS/DOS 例程、`int 10h/21h` | 用户态不可改 IDT、`int 0x80` 兼容入口、`syscall` 参数寄存器与破坏项 |
| [14. 端口](14.%20端口.md) | 第 14 章 | 端口地址空间、`in/out`、CMOS 70h/71h、`shl/shr`、BCD、实验 14 | IOPL/I/O 位图、权限与 `#GP`、MMIO、RTC 访问、用户态实测 `in` 触发 SIGSEGV |
| [15. 外中断](15.%20外中断.md) | 第 15 章 | 可屏蔽/不可屏蔽中断、8259A、键盘扫描码、端口 60h、BIOS `int 9`、键盘缓冲区、实验 15 | APIC/MSI、USB HID、evdev 与内核输入子系统、中断亲和与 IRQ |
| [16. 直接定址表](16.%20直接定址表.md) | 第 16 章 | 数据标号、`seg`、`offset`、十六进制字符表、`sin` 表、入口地址表、`setscreen`、实验 16 | 跳转表/函数指针表 `call [table+rax*8]`、PIE 下的表重定位、CET/IBT 简述 |
| [17. 使用BIOS进行键盘输入和磁盘读写](17.%20使用BIOS进行键盘输入和磁盘读写.md) | 第 17 章 | `int 9` 键盘缓冲区、`int 16h`、`getstr`、`charstack`、`int 13h`、CHS 换算、实验 17、课程设计 2 | UEFI 取代 BIOS、GPT/ESP、evdev、块设备/LBA、`clock_gettime`、`syscall` |
| [18. 综合研究](18.%20综合研究.md) | 综合研究 1–5 | 精简 C 环境、TC 伪寄存器、远指针与内存布局、`c0s.obj` 跳过 `main`、不定数量参数 | `-nostdlib -e`、`_start`/`__libc_start_main`、`mmap`、`va_list` 与寄存器保存区 |
| [19. 附注](19.%20附注.md) | 附注 1–5 | 3 种模式、补码、MASM 对 `jmp` 的缩短、栈传参、`divdw` 公式证明 | 长模式/兼容模式、符号扩展指令、rel8/rel32、SysV/Microsoft 传参、`div r64` 与 128 位除法 |

> 全目录（不含本 README）共 **19 篇、约 7700 行**，每篇首行是 `# 第 N 章 · 标题`，末行是上一章 / 下一章 / 返回目录的导航。

## 怎么读

1. **第一次学**：按 `01 → 17` 顺序读，每章先看 `## 0. 本章速览` 建立框架，再进正节；每章末尾「小结与易错点」逐条自测。
2. **只关心 64 位**：每章搜索 `## 64 位对照`（标题名略有差异，如 `## 7. 64 位对照：…`），连同 `> 📌` 提示一起看；再读 18、19 两篇补齐 ABI / 模式 / 除法细节。
3. **做实验**：第 4–17 章的原书程序需要 DOS 环境（DOSBox、`masm.exe`+`link.exe`、DEBUG）；本目录的 x86-64 对照程序用 WSL Ubuntu 24.04 的 `gcc 13.3.0`、`as 2.42`、`ld 2.42`、`gdb` 实测。
4. **看代码块语言标记**：`asm` 为汇编源码、`c` 为 C、`bash` 为命令、`text` 为机器码/输出/示意图。

## 权威核对来源

原书 16 位部分是教材原文整理；所有「64 位/32 位」细则均对照以下权威资料核对，并用本机实测复核：

| 主题 | 来源 |
|---|---|
| 指令编码、64 位模式、canonical address、GPR 语义、寻址方式 | *Intel 64 and IA-32 Architectures Software Developer's Manual* Vol. 1（Basic Architecture）与 Vol. 2（Instruction Set Reference） |
| 保护模式、长模式、IA-32e IDT/分页、异常、I/O 权限 | *Intel SDM* Vol. 3A（System Programming Guide） |
| AMD64 架构与系统编程补充 | *AMD64 Architecture Programmer's Manual* Vol. 1–2 |
| System V AMD64 ABI（参数寄存器、红区、栈对齐、`va_list`） | *System V Application Binary Interface: AMD64 Architecture Processor Supplement*（x86-64 psABI，2025-03-12 版） |
| Windows x64 调用约定（`RCX/RDX/R8/R9`、shadow space） | Microsoft Learn: *x64 calling convention* / *x64 software conventions* |
| Linux 系统调用号、`syscall` 寄存器与 `rcx/r11` 破坏 | `man 2 syscall`、Linux 内核 `arch/x86/entry/entry_64.S` |
| 端口与 CMOS、RTC、中断/键盘/磁盘传统 BIOS 接口 | Ralf Brown's Interrupt List（BIOS `int 9/10h/13h/16h/19h`）、OSDev Wiki（参考，关键点以 Intel SDM 为准） |
| UEFI 引导、Runtime Services、Block I/O | UEFI Specification 2.10（可下载 PDF）、Linux 内核 `Documentation/arch/x86` |
| ELF64 / PE32+ 结构 | System V ELF 规范、Microsoft PE/COFF Specification |

**实测环境**：WSL2 Ubuntu 24.04 x86-64（Linux 内核 6.x）、gcc 13.3.0、binutils 2.42、glibc 2.39；Windows 侧 MSVC 19.44（仅少量 PE 对照）。

## 本笔记里的 64 位实测点（速查）

| 知识点 | 实测位置（笔记） | 结论 |
|---|---|---|
| 写 32 位寄存器清零高 32 位 | 第 2 章 | `mov eax,0x99aabbcc` → `rax=0x0000000099aabbcc`，高位被清零 |
| `div r64` 的被除数/商/余数 | 第 8 章 | `RDX:RAX / r64` → `RAX` 商、`RDX` 余；`(2^64+5)/10` 得 `q=1844674407370955162, r=1` |
| 结构体在 x86-64 的对齐 | 第 8 章 | DOS `cn/hn/pm/sr/cp` 6 字节记录搬到 x86-64 后 `sizeof=24`（成员偏移 0/3/12/16/20） |
| 非规范地址访问 | 第 3/10 章 | 读 `0x0000800000000000` 触发 `SIGSEGV` |
| SysV 前 6 参数走寄存器 | 第 10 章 | 反汇编 `add 0x8(%rsp),%rax` / `add 0x10(%rsp),%rax` 证明第 7、8 个参数在栈上 |
| `loop` 用 RCX，`jrcxz` | 第 9 章 | 实测 `loop_sum=150 jrcxz_count(5)=5 cmov_max(-3,7)=7` |
| 用户态 `in` 端口权限 | 第 14 章 | 用户态 `in $0x71` 触发 `SIGSEGV`（需 IOPL 或 `ioperm`） |
| PIE vs 非 PIE | 第 4/10 章 | `gcc` 默认 `Type: DYN`（PIE）；`-no-pie` 得 `Type: EXEC` |
| 变参函数寄存器保存区 | 第 18 章 | `va_list` 为 24 字节结构，`al` 传向量寄存器个数 |

## 说明与约定

- 笔记是**重新组织的提炼**，不是原书逐字转录；原书图、表绝大部分改写成表格或 `text` 示意图，并保留原书页码/节号便于回查；
- 11 张关键结构图（图 1.7、2.6、2.7、2.10、3.1、3.9、4.1、8.1、9.3、11.1 与 17.1 节键盘缓冲区）已从原书扫描页裁切，保存在 `images/`，文中在对应位置配图；图片为原书扫描件，仅用于本笔记学习对照；
- 原书对 `jmp` 的"向前/向后转移"按"目标地址已读/未读"区分，本笔记照原书用语并在附注 3 解释清楚；
- 原书个别口误/排印问题在文中以 `> ⚠️` 或 `> 📌` 标注，不擅自改原书数据，只补充口径差异；
- 64 位补充若与 16 位原书冲突，以「原书 16 位怎样讲 → 64 位实际怎样」并列写出，不用现代结论覆盖原书。

---

**返回**：本页（目录）
