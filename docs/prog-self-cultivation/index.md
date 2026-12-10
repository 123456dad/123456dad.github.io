# 《程序员的自我修养——链接、装载与库》学习笔记（第 1–11 章 · x86-64 版）

> 原著：俞甲子、石文、潘爱民 著，电子工业出版社。
> 本目录是按章整理的复习笔记，每章一个 Markdown 文件（另附 `00. 一页纸复习.md` 与这本总索引）。笔记为**重新组织后的提炼**（非逐句翻译），关键代码/命令/工具输出均完整转写，可直接阅读；关键"坑"以 `> ⚠️` 标出，章末附「小结与易错点」供自测。

## 关于这版笔记的位宽

原书成书于 2008 年，全书示例、结构体、重定位类型、机器码都是 **i386 / ELF32 / PE32**。这版笔记已**整体改造为 x86-64**：所有示例输出、地址、结构体尺寸、重定位类型都换成实测值，实测环境为

| 项 | 版本 |
|---|---|
| 系统 | Ubuntu 24.04（WSL2） / Windows 11 |
| 编译器 | gcc 13.3.0、MSVC 19.44（VS 2022 17.14，x64） |
| binutils | 2.42 |
| glibc | 2.39 |

处理原则：

- **正文主体 = x86-64 实测**，每个数字都来自真实命令输出，不凭记忆填写；
- **原书的 32 位讲法保留为对照**，用 `> 📌 64 位对照：` 引用块集中说明"原书是什么、现在是什么、为什么变"；
- **现代工具链的默认行为变化单独标注**，包括：默认 PIE、默认可执行文件带 `-z now`（共享库仍是懒绑定，见第 7 章）、`-fno-common`（未初始化全局变量不再进 COMMON）、`.note.gnu.property`/`endbr64`（CET）、`GNU_RELRO`、`.init_array` 取代 `.ctors`、glibc 2.34 起 `libdl` 并入 libc。

所以看到 `R_386_*`、`Elf32_*`、`0x08048000` 这类字样时，它们都在讲"历史上是这样"，当前该怎么写紧随其后。

## 目录

| 笔记 | 章 | 主题 | 对应原书页 |
|---|---|---|---|
| [00. 一页纸复习](00.%20一页纸复习.md) | — | **复习用**：9 个 Linux 章各一张"过程/结构"图 + 3–5 条判据，末尾附命令速查表与 13 条易错点（不含第 5、9 章的 PE 内容） | — |
| [01. 温故而知新](01.%20温故而知新.md) | 第 1 章 | 计算机系统基础复习：硬件结构、SMP/多核、软件层次与接口、操作系统、分段/分页、线程 | 第 3–36 页 |
| [02. 编译和链接](02.%20编译和链接.md) | 第 2 章 | 从 `hello.c` 到 `a.out` 的四步（预编译/编译/汇编/链接）、编译器内部各阶段、静态链接 | 第 37–54 页 |
| [03. 目标文件里有什么](03.%20目标文件里有什么.md) | 第 3 章 | ELF 目标文件格式、`SimpleSection.o` 实战剖析、文件头与段表、符号与符号修饰、extern "C"、弱符号、调试信息 | 第 55–96 页 |
| [04. 静态链接](04.%20静态链接.md) | 第 4 章 | 空间与地址分配、符号解析与重定位、COMMON 块、C++ 重复代码消除与全局构造析构、ABI、静态库按需抽取、链接控制脚本、BFD 库 | 第 97–132 页 |
| [05. Windows PE-COFF](05.%20Windows%20PE-COFF.md) | 第 5 章 | Windows 的 PE/COFF：与 ELF 的同源关系、COFF 目标文件结构（映像头/段表/段属性）、`.drectve` 与 `.debug$S`、COFF 符号表、PE 头（DOS 头、`IMAGE_NT_HEADERS`、Optional Header、数据目录） | 第 133–146 页 |
| [06. 可执行文件的装载与进程](06.%20可执行文件的装载与进程.md) | 第 6 章 | 进程虚拟地址空间、覆盖装入与页映射、从 OS 角度看装载（建映射 + 页错误）、链接视图 vs 执行视图（Segment/VMA）、堆与栈、段地址对齐、栈初始化、Linux 装载 ELF 与 Windows PE 装载 | 第 149–177 页 |
| [07. 动态链接](07.%20动态链接.md) | 第 7 章 | **§7.0 前置速查（重定位 S/A/P 公式与常见类型、编译期假设、链接期选项三张表）**、动态链接动机与例子、地址无关代码 PIC（四类引用 + `static`/本模块全局/模块外三分）、**copy relocation（外部变量被抄进 `.bss` 的原因与代价）**、GOT/PLT 与延迟绑定、`.interp`/`.dynamic`/`.dynsym`/重定位表/auxv、动态链接器三步（自举、装载共享对象、重定位初始化）、dlopen 系列显式运行时链接、**§7.8 编译/链接/装载三期选项速查（PIC·PIE·`-z now`·`-Bsymbolic` 家族·copy relocation·`--as-needed`·`LD_*` 环境变量）** | 第 179–228 页 |
| [08. Linux 共享库的组织](08.%20Linux%20共享库的组织.md) | 第 8 章 | ABI 兼容与版本命名、SO-NAME 与 `NEEDED`、符号版本（版本脚本 / `.symver` / `.gnu.version*`）、系统路径与 `ld.so.cache`、六层查找顺序、`LD_LIBRARY_PATH`/`LD_PRELOAD`/`LD_DEBUG`、共享库创建/安装/`strip`、构造析构函数、`GROUP` 共享库脚本 | 第 229–248 页 |
| [09. Windows 下的动态链接](09.%20Windows%20下的动态链接.md) | 第 9 章 | DLL 与 EXE 的关系（只差 `IMAGE_FILE_DLL` 一位）、基地址与 RVA、共享数据段、`dllexport`/`.def`/隐式与显式链接、导出表三数组（EAT/名字表/序号表）、导入表（描述符 + INT + IAT）、导出重定向、`dllimport` 与跳转桩、重定基址与 `.reloc`、序号、导入绑定、C++ 与 DLL 的 ABI 噩梦、DLL HELL 与 manifest/SxS | 第 249–279 页 |
| [10. 内存](10.%20内存.md) | 第 10 章 | 虚拟地址空间与三段骗局、分段与分页、x86-64 四级页表、内存管理三层次、`/proc/self/maps` 实测布局、栈帧与红区、System V AMD64 调用惯例与返回值（sret）、栈溢出、`brk`/`mmap` 两条来路、`MMAP_THRESHOLD` 动态变化、chunk 头与 tcache/bins、`malloc` 上限、NT 堆对照、first-fit/位图/对象池/分离存储四种算法 | 第 283–316 页 |
| [11. 运行库](11.%20运行库.md) | 第 11 章 | `main` 不是入口：`_start` 全解码与 `__libc_start_main` 七参数、glibc 五个启动文件、glibc 2.34 删除 `__libc_csu_init`、`.init_array` 取代 `.ctors`、`_GLOBAL__sub_I_` 与 `__cxa_atexit`、构造析构顺序与优先级、`errno` 宏与 `strtok` 竞态、TLS 四种模型、`FILE`/`BUFSIZ`/三种缓冲与 `stdbuf`、glibc 不做 CRLF 转换、glibc ↔ MSVC CRT/UCRT 逐项对照 | 第 317–381 页 |

## 各章要点速览

**第 1 章 · 温故而知新** —— 全书的背景铺垫。沿"硬件 → 操作系统 → 多任务 → 内存管理 → 线程"一条脉络，讲清 CPU/内存/I-O 三大部件、总线与北桥南桥、CPU 频率受限后转向 SMP 与多核；软件体系是"层 + 接口"（应用程序 → 运行库 → 系统调用 → 内核 → 硬件）；操作系统负责管理硬件、不让 CPU 打盹、驱动设备；内存用**虚拟地址 + 分段/分页**由 MMU 转换、页错误按需调页；线程是执行流最小单元，线程安全依赖原子操作与锁，但编译器优化/CPU 乱序仍需 `volatile`、barrier 兜底。

**第 2 章 · 编译和链接** —— 拆开 `gcc` 一条命令背后的四步：**预编译**（`-E`，展开宏、处理 `#include`）→ **编译**（`-S`，生成汇编）→ **汇编**（`-c`，生成目标文件 `.o`）→ **链接**（`ld`，拼装成可执行文件）。编译器内部经历**词法分析 → 语法分析 → 语义分析 → 中间语言生成 → 目标代码生成与优化**。链接器需处理符号解析与重定位——这也是"目标文件/模块""静态库""运行时库"等概念的由来。

**第 3 章 · 目标文件里有什么** —— 目标文件与可执行文件同格式（Windows: PE/COFF，Linux: ELF，均源自 COFF）。ELF 按属性把内容切成节（`section`，俗称段）：`.text` / `.data` / `.bss` / `.rodata`。以 `SimpleSection.o` 为样本，用 `objdump -h/-s/-d`、`readelf -h/-S/-s` 逐项剖析文件头、段表（`Elf64_Shdr`，64 字节/项）、重定位表（RELA，24 字节/项）、字符串表、符号表（`Elf64_Sym`，24 字节/项）；讲清**符号**作为链接接口的三种类型与特殊符号、**符号修饰（name mangling）** 与 `extern "C"`、**弱符号/强符号**的链接规则，以及调试信息（DWARF/stabs）的作用与剥离。x86-64 下多出 `.note.gnu.property`（CET 属性）与 `endbr64` 指令，`sh_flags` 从 4 字节扩到 8 字节。

**第 4 章 · 静态链接** —— 全章只回答一个问题：多个 `.o` 怎么拼成一个可执行文件。**第一步空间与地址分配**：不做"按序叠加"而做**相似段合并**，一步定下所有段的 VMA，符号地址 = 段首址 + 段内偏移，随之全部确定。**第二步符号解析与重定位**：编译器把未知地址占位成 `0`（绝对寻址）或留空（`call` 相对寻址），链接器按重定位表逐条修正——`R_X86_64_32`（零扩展）/`R_X86_64_32S`（符号扩展）用 `S+A`，`R_X86_64_PC32`/`R_X86_64_PLT32` 用 `S+A-P`（x86-64 的 RELA 把加数显式写在 `r_addend` 里，`call` 的加数是 −4）。未初始化全局变量在 `.o` 里曾是 `SHN_COMMON` 弱符号、靠 COMMON 块"取最大"裁决，但 **GCC 10 起默认 `-fno-common`**，直接进 `.bss` 并成为强符号；C++ 的模板/内联/vtable 靠 **Link Once（`.gnu.linkonce.*`）/ COMDAT** 消除重复，全局对象靠 `.init_array`/`.fini_array`（旧称 `.init`/`.fini`）在 `main` 前后构造析构，而 ABI 不兼容至今分成 MSVC 与 Itanium 两大阵营。静态库 `.a` 只是 `ar` 打包的 `.o` 集合，链接器**按成员抽取**（所以库要写在引用者之后）；再往后可以用 `-e`、`ld -T script.lds`（`SECTIONS` + `.` + `/DISCARD/`）彻底接管链接；binutils 能通吃几十种格式，靠的是 **BFD** 这一层抽象。

**第 5 章 · Windows PE/COFF** —— 与前四章的 ELF 线并行的一条支线：两者同为 **COFF 的子孙**（COFF 出自 DEC VAX/VMS，NT 团队来自 DEC），一支演化为 System V 的 ELF，一支被微软扩展成 PE。要点有三：**目标文件仍是 COFF、可执行文件才是 PE**（PE32+ 只把地址类字段扩到 64 位，不添结构）；COFF 的骨架是 `IMAGE_FILE_HEADER` + `IMAGE_SECTION_HEADER[]` + 段 + 符号表，其中 `Characteristics` 一个字段同时承担了 ELF 里 `sh_type` 与 `sh_flags` 的职责（`.bss` 靠"文件大小 0、虚拟大小非 0"表示，没有 NOBITS 类型）；COFF 独有 **`.drectve`**（编译器塞给链接器的命令行参数，如 `/DEFAULTLIB:"LIBCMT"`，即"目标文件自带链接选项"）与 **`.debug$S`**（含源文件绝对路径与编译器版本、可丢弃）。再往上是 PE：为兼容 DOS 而背上的 **MZ 头 + DOS Stub**（`e_lfanew` 为 0 是 DOS 程序、非 0 是 PE 且值即 PE 头偏移，`Signature` = `PE\0\0`），`IMAGE_OPTIONAL_HEADER` 里的入口 RVA、`ImageBase`、段/文件对齐、栈堆 Reserve/Commit，以及 16 项 **数据目录**（导出/导入/资源/重定位/TLS…）——那是第 9 章 Windows 动态链接的主战场。

**第 6 章 · 可执行文件的装载与进程** —— 从"文件"跨到"进程"。**程序是静态菜谱，进程是炒菜过程**；进程的本质是拥有独立虚拟地址空间，大小由 CPU 位数决定（32 位理论 4GB，Linux 切 1GB 内核 + 3GB 用户；**x86-64 实际只有 47 位有效、用户态 128TB**，实测 `GlobalMemoryStatusEx` 报出的 `TotalVirtual` 正是 `0x800000000000` = 128TB）。装载方式从"全装入"演进：**覆盖装入**靠程序员按调用树手工换入换出（时间换空间），**页映射**靠 MMU + 缺页中断按页调入，是今天的做法。操作系统装载只干三件事：建虚拟空间、读 ELF 头建"虚拟空间↔文件"的映射、把 PC 指向入口——**指令和数据一条都没进内存**，第一次取指触发**页错误**才按需调入。为了让零散 Section 不各占一页，ELF 引入**执行视图**：权限相同的 Section 合并成 Segment，一个 Segment 一个 VMA；原书的 32 位静态程序是 **2 个 `LOAD`**（`R E` 装代码 + `.rodata`，`RW` 装数据与 BSS），x86-64 上**即便用 `-static -no-pie` 重现也是 4 个**（R / R E / R / RW）——多出"装 ELF 头与 notes 的 R 段"和"独立的 `.rodata` R 段"，另加 `GNU_RELRO`；`p_memsz > p_filesz` 的差额填 0 就是 BSS，所以 BSS 不必单独成段，它在 `maps` 里表现为一段 inode 为 0 的匿名 VMA（堆是否紧接其后取决于 ASLR）。进程虚存最终是一组 VMA：代码、数据（有映像文件）、堆（匿名向上）、栈（匿名向下）；为了让接壤段满足 `p_vaddr % p_align == p_offset % p_align`，系统让接壤处的物理页被映射两次、虚拟地址不再页对齐——这是本章最绕的一处，x86-64 下依然成立。

**第 7 章 · 动态链接** —— 全书最核心的一章。**动态链接 = 把链接从"装载前"推迟到"运行时"**，动机是静态链接的内存/磁盘浪费与更新困难，代价是慢 1%~5%（多一次间接寻址 + 启动时做一次链接）。共享对象编译时不知道自己会落在哪个地址，于是有两条路：**装载时重定位**（简单快，但改指令导致代码段无法跨进程共享）与**地址无关代码 PIC**（把需要改的地址挪进数据段 GOT，代码段可共享）。PIC 把地址引用分四类，x86-64 上的解法比 i386 干净得多：模块内调用（`call rel32`）、模块内数据（`mov sym(%rip),%eax` **一条搞定**，不再需要 `get_pc_thunk`）、模块间数据（`mov b@GOTPCREL(%rip),%rax` + 一次解引用）、模块间调用（`call foo@PLT`，桩在 `.plt.sec`）；数据段本身做不到地址无关（`static int *p = &a`），靠 `R_X86_64_RELATIVE` 基址重置解决。性能优化靠 **PLT 延迟绑定**——但要注意时代差：**现代 GCC 只给"默认可执行文件"追加 `-z now`**（`gcc -dumpspecs` 里 `%{static|shared|r:;!no-pie:-pie -z now}`），所以默认的可执行文件是立即绑定、`.got.plt` 直接并入 `.got`；而 `-shared` 编出来的库和 `-no-pie` 的可执行文件**仍是懒绑定**。要复现原书讲的 PLT 惰性桩，用 `-Wl,-z,lazy` 或 `-no-pie`。支撑结构一串：`.interp`（`/lib64/ld-linux-x86-64.so.2`）、`.dynamic`（16 字节/项，"文件头"）、`.dynsym`/`.dynstr`/`.gnu.hash`、`.rela.dyn`（修数据）/`.rela.plt`（修函数）、进程栈上的 **auxv**（每项 16 字节，`AT_PHDR`/`AT_PHNUM`/`AT_ENTRY`）。动态链接器自身是"鸡生蛋"：先靠**自举代码**给自己重定位，再广度优先装载依赖、合并全局符号表、处理**全局符号介入**（先到先得）、重定位、跑各模块 `.init_array`，最后交权给入口。最后是 `dlopen`/`dlsym`/`dlerror`/`dlclose` 四件套（glibc 2.34 起已并入 libc，`-ldl` 是空壳）——它让程序在运行时自己装卸模块，是插件系统的底层。

**第 8 章 · Linux 共享库的组织** —— 第 7 章讲"怎么链"，本章讲"怎么管"。系统里有成百上千个 `.so`、每个都在升级，靠四层机制把"版本装错"挡在装载之前：**文件名**（`libfoo.so.1.2.3`，给人看）→ **SO-NAME**（`libfoo.so.1`，链接器与装载器看，决定"能不能装"）→ **符号版本**（`VERS_1.2`，单个符号粒度，决定"能不能正确链接"）→ **路径/缓存/环境变量**（决定"找不找得到"）。ABI 兼容只有四种破坏方式（行为变、函数删、结构布局变、签名变），其中**签名变最阴**——C 没有重载、符号名不变，装载器认为兼容，实测把 `compute(int)` 改成 `compute(int,int)` 后老程序照样启动、退出码 0、结果变成 `-1070243694`。`-Wl,-soname` 是必需项：有它 `NEEDED` 记 `libfoo.so.1`，升级只改软链；没它 `NEEDED` 退化成"命令行上的那个字符串"（`-lbar` → `libbar.so`，写路径 → `./libbar.so.2.1.0`），改名即死，而 `ldconfig -n` 也只给有 SONAME 的库建链。SO-NAME 只管主版本，挡不住**次版本号交会问题**，补丁是**符号版本**：版本脚本（`global:` + `local: *` + 继承）或 `.symver` 给符号打 `VERS_1.x` 标签，可执行文件在 `.gnu.version_r` 里记"要哪个版本"，不满足直接 `version 'VERS_1.2' not found` 而非跑到一半崩；同一个 `.so` 里 `myprint@@VERS_1.2` 与 `myprint@VERS_1.1` 可以并存，glibc 就是这么干的（43 个 `GLIBC_*` 节点、`memcpy@GLIBC_2.2.5` 与 `memcpy@@GLIBC_2.14` 同在，libstdc++ 用 34 个 `GLIBCXX_*` 节点装下 C++11 前后两套 `string` ABI）。查找过程是**配置 → 缓存 → 默认目录**三层：`ld.so.conf`（现代是一行 `include /etc/ld.so.conf.d/*.conf`）+ `ldconfig` 生成 `/etc/ld.so.cache`（实测 `glibc-ld.so.cache1.1` 格式：48 字节头 + 24 字节/项 + 字符串表，328 项），**装了库不跑 `ldconfig` 等于没装**。完整顺序实测是六层：`DT_RPATH`（无 `RUNPATH` 时）→ `LD_LIBRARY_PATH` → `DT_RUNPATH` → 缓存 → 内置目录 → 失败，每层还会先探 `glibc-hwcaps/x86-64-v3` 子目录（原书没有这一层）；原书把 `LD_LIBRARY_PATH` 排第一只在"目标用 RUNPATH"时成立。三个环境变量各管一段：`LD_LIBRARY_PATH` 改运行期路径（**原书说它相当于 `-L` 是错的**，实测链接期只认 `LIBRARY_PATH` 和 `-L`）、`LD_PRELOAD` 靠"全局符号介入先到先得"覆盖任意符号（实测把 `puts` 换成自己的）、`LD_DEBUG` 是听诊器（`libs`/`files`/`bindings`/`versions`/`reloc`/`symbols`/`statistics`/`scopes`/`unused`）。创建共享库的最小配方是 `gcc -shared -fPIC -Wl,-soname,... -Wl,-z,defs`，**`-z defs` 能把"库里有未定义符号"从运行期提前到链接期**（不加照样编得出来，运行时才 `symbol lookup error`）；`strip` 只剥 `.symtab`/`.debug_*`、`.dynsym` 必须留（实测 337704 → 175504 → 137208），现代做法是 `objcopy --only-keep-debug` + `--add-gnu-debuglink` 分离调试信息；`__attribute__((constructor/destructor))` 进 `.init_array`/`.fini_array`，**构造按优先级升序、析构降序**（实测 `ctor(101)` → `ctor(200)` → main → `dtor(200)` → `dtor(101)`），`dlopen` 返回前构造已跑、`dlclose` 返回前析构已跑。最后，"共享库脚本"不是比喻——**`/usr/lib/x86_64-linux-gnu/libc.so` 本身就是 283 字节的文本**：`GROUP ( libc.so.6 libc_nonshared.a AS_NEEDED ( ld-linux-x86-64.so.2 ) )`，这就是 `-lc` 能自动在静态/动态之间切换的原因。

**第 9 章 · Windows 下的动态链接** —— 同样的问题，PE 给了一套完全不同的答案。**DLL 与 EXE 是同一种文件**，只差文件头 `Characteristics` 的 `0x2000`（`IMAGE_FILE_DLL`）一位，实测 `Mini.exe = 0x0022`、`Math.dll = 0x2022`；DLL **默认不导出任何符号**（与 ELF 相反），必须 `__declspec(dllexport)` 或 `.def`。**ELF 靠"代码地址无关"、PE 靠"装不上就搬家"**：PE 的代码段里到处是绝对地址（`call qword ptr [0x140002070h]`，那个常量是硬编码的），所以每个模块必须有一个"说好的地址"——`ImageBase`。撞车时装载器把整个模块平移到别处，把所有绝对地址加上同一个差值，依据就是 `.reloc` 里那张表（按 4 KB 页分块，块头 `SizeOfBlock = 8 + 2×项数`，x64 只有 `DIR64` 一种类型）。**不带 `.reloc` 的 DLL 撞车就死**：实测两个 `/FIXED`、都写 `BASE=0x180000000` 的 DLL，第一个占住，第二个 `LoadLibrary` 失败、`GetLastError() = 487`（`ERROR_INVALID_ADDRESS`）。符号这边，导出是**三张表**（EAT 按序号排的 RVA 数组 / 名字表按字母序供二分 / 序号表把名字映射回 EAT 下标，序号 = 下标 + `Base`），导入是**三件套**（`IMAGE_IMPORT_DESCRIPTOR` 数组 → INT 存名字与 hint → IAT 装载时被改写成真实地址），**IAT 就是 GOT 但没有 PLT**，调用点一条 `call [IAT]` 直达；`__declspec(dllimport)` 的作用就是让编译器少走那条"链接器现场合成的 `jmp` 桩"（实测 `call [0x140002070h]` vs `call 0x1400010A5` + `jmp [0x140002070h]`），而且它还是**正确性选项**——不加的话 `&func` 拿到的是桩的地址。**导出重定向（Forwarding）今天仍在服役**：EAT 里的 RVA 落在导出目录自身范围内就是"这里放的是一串 `DLL.函数` 字符串"，实测本机 `KERNEL32.dll` 有 **211 个**转发项，`HeapAlloc (forwarded to NTDLL.RtlAllocateHeap)` 与书里 2008 年的例子一字不差。**时代差集中在三处**：① x64 基地址是 `0x140000000`/`0x180000000`（不是 `0x400000`/`0x10000000`）；② ASLR 默认打开，`DllCharacteristics` 恒含 `DYNAMIC_BASE`，实测 exe 跑在 `0x7FF6FE3C0000` 而非 ImageBase，且随机偏移是**每次开机摇一次**——于是原书"手工排布基址减少 Rebase"和"绑定导入"两条优化**同时失效**（`editbin /BIND` 仍可用，但绑定的地址必然对不上，还得改坏签名）；③ **x64 没有名字修饰**，`__stdcall` 被忽略，`_Add@16` 不存在，原书那个 `.def` 改名例子会 `LNK2001`，而现代导入库里**一行桩代码都没有**（每个符号一条 33 字节短导入记录，桩由链接器合成）。C++ 那章的三条铁律今天仍然逐条有效（别跨 CRT 释放、别暴露 `sizeof`、别用 STL/异常/虚析构），因为根因是**对象布局与堆跨模块共享**；DLL HELL 的对策则整体迁移到 **app-local 部署 + manifest 强名字 + API Set**（`api-ms-win-crt-*.dll` 磁盘上根本不存在，由 `apisetschema.dll` 解析），而 DLL 搜索顺序已被 `SetDefaultDllDirectories`/`AddDllDirectory` 重写（实测开启后当前目录不再被搜索，`err=126`）。

**第 10 章 · 内存** —— 把"文件视角"翻到"运行时视角"。核心是**三层骗局叠加**：CPU 看的是 MMU 翻译后的物理地址（四级页表 `CR3→PML4→PDPT→PD→PT`，48 位地址按 `9+9+9+9+12` 切，47 位有效，用户空间上界 `0x7fff_ffff_ffff`，实测 `maps` 最高地址 `0x7ffe837f3000`）；内核给进程看的是 `/proc/pid/maps` 里那串 VMA（实测 22 个映射区间）；`malloc` 又在 VMA 之上造了第四层（arena/chunk/bins/tcache）。所以原书图 10-1 那张"`0x08048000` 代码段 / `0x40000000` 共享库 / `0xbfffffff` 栈顶"的图**结构对、坐标全错**：默认 PIE 让代码段落在 `0x55..`（实测 `0x5add0f1d5000`，每次运行都变），共享库也进了 mmap 区（`0x7b61a1000000`），栈在 `0x7ffe..` 向下长，堆首是 BSS 末的页对齐处与 PIE 映像之间隔着 16 MB 随机空隙。栈这一半讲帧布局与调用惯例：64 位下第一个参数在 `rbp+16`（原书 `ebp+8`，多一个 8 字节返回地址槽宽、参数槽也是 8 字节），前 6 个整数参数走 `rdi rsi rdx rcx r8 r9`、第 7 个才入栈（实测 `push $8` 在前 `push $7` 在后），`-O2` 下 `rbp` 被省成通用寄存器（回溯靠 `.eh_frame`），多出 **128 字节红区**让叶子函数可以 `mov %rdi,-0x28(%rsp)` 而不调 `rsp`——**内核必须 `-mno-red-zone`**，因为中断不遵守这个约定；`cdecl`/`stdcall`/`fastcall` 那套名字修饰在 x86-64 上**全部消失**（实测 `__attribute__((stdcall))` 只换来一条 warning，符号就是 `bar`），只剩 System V（Linux，`rdi..`，有红区无影子空间）与 Microsoft x64（Windows，`rcx..`，32 字节影子空间无红区）；返回值以 **16 字节**为界，超过就走 sret——**调用方开空间、地址当隐藏参数塞进 `rdi`**（实测 `sizeof=24` 与 `sizeof=128` 都是 `lea -0xb0(%rbp),%rax; mov %rax,%rdi`），于是第一个真实参数挪到 `rsi`。堆这一半讲 `brk`（主 arena，实测一次推 132 KB）与 `mmap`（> 阈值，实测 `1052672` = 1 MB + 4 KB）两条来路，以及**`MMAP_THRESHOLD` 会动态上调**这个原书没有的坑：`free` 一个 mmap 块会把阈值抬到该块大小（上限 32 MB），实测"刚 `free` 过 1 MB、再要 512 KB"走的是 `brk` 而不是 `mmap`（判据是 `mallinfo2().hblkhd`）；chunk 头 16 字节、`malloc(0x100)` 的 `size = 0x111`（272 字节，可用 264），`free` 后 tcache 把 `fd`/`key` 写进用户区前 16 字节——**UAF 读到的不是原数据**。"最多能 malloc 多大"没有固定答案（实测默认 overcommit 下 24.21 GB，`ulimit -v` 1 GB 时 1.00 GB），原书那句 2.9 GB / 1.9 GB 是 i386 的产物。最后把 NT 堆与 glibc 并排对照（`VirtualAlloc`↔`mmap`、`HEAP`↔arena、**`Lookaside`↔`tcache`**、`LFH`↔bins 分级），并手写了 first-fit（实测 `free(a)` 与 `free(b)` 合并成 1152 字节）与 2 位/块的位图分配器（`11`=头/`10`=体/`00`=空闲）。

**第 11 章 · 运行库** —— 本章原书是"一半 Linux、一半 VC6/VC2005 时代的 MSVC CRT"，这版按**"同一个问题、两套答案"**重写：每节先给 glibc 2.39 实测，再用 `> 📌 MSVC 对照` 摆出 Windows 侧。主线是"**`main` 是被调用的**"：入口是 `_start`（`readelf` 实测 `0x1040`，`main` 在 `0x1129`），13 条指令里 `pop %rsi` 捡起内核摆在栈顶的 `argc`、`mov %rsp,%rdx` 拿到 `argv`、`and $-16,%rsp` 对齐、`mov %rdx,%r9` 传 `rtld_fini`，最后 `call __libc_start_main` 再 `hlt`；启动文件从原书的"三件套"变成**五个**（`Scrt1.o` 1656 / `crt1.o` 1792 / `crti.o` 1192 / `crtn.o` 760 字节，加 GCC 的 `crtbeginS.o`/`crtendS.o`），PIE 与非 PIE 只差选哪个 `_start`。**最大的时代差是 `xor %ecx,%ecx` / `xor %r8d,%r8d`**：原书那里是 `mov $__libc_csu_init,%rcx`，而 **glibc 2.34 删掉了 `__libc_csu_init`/`__libc_csu_fini`**（实测拦截 `__libc_start_main` 时 `init`/`fini` 都是 `(nil)`，`nm -D libc.so.6 | grep -c csu` = 0），照原书 hook 必然失败。构造函数这一半：**`.ctors`/`.dtors` 已消失**（`__CTOR_LIST__`、`__do_global_ctors_aux` 出现次数全为 0），只剩 `.init_array`——一段纯指针数组（`ginit` 实测 16 字节 = `frame_dummy` + `_GLOBAL__sub_I_Hw`），后者构造对象并向 `__cxa_atexit` 注册析构（第三个参数 `__dso_handle` 是 `dlclose` 能正确析构的关键）；顺序实测 `M() A() B() main() atexit函数 ~B() ~A() ~M()`——**构造 = 链接顺序 + 单元内定义顺序，析构严格逆序，`atexit` 后进先出所以最先跑**；优先级只有 101–65535 可用（0–100 是实现保留），且只在同一个 `.init_array` 内有效。线程这一半：`errno` 是宏 `(*__errno_location())`、每线程一份（实测两个线程相差 8 MB），`strtok` 的静态状态会**串台**——实测线程 A 切 `"a,b,c"` 的第二次调用返回了线程 B 的 `"3"`，这就是"不崩不报错、结果悄悄错"的典型；TLS 四种模型在 `.o` 阶段就靠重定位类型分开了（`local-exec`=`TPOFF32`、`initial-exec`=`GOTTPOFF`、`global-dynamic`=`TLSGD`、`local-dynamic`=`TLSLD`），**`local-exec` 在 `.so` 里编不出来**（实测 `ld: relocation R_X86_64_TPOFF32 ... can not be used when making a shared object`），`initial-exec` 的坑是动态装载时静态 TLS 块可能不够，默认的 `global-dynamic` 每次访问都要 `call __tls_get_addr`——"TLS 零开销"是错觉，只有被链接器松弛成 `local-exec` 的可执行文件才是 `%fs:偏移` 一条指令。最后是 stdio：`sizeof(FILE)=216`、`BUFSIZ=8192` 但首次 `fread` 只发一次 `read(3, ..., 4096)`（`st_blksize`），三种缓冲模式下 5 次 `printf` 的 `write` 次数实测 1/5/5/1，`stdbuf` 靠 `LD_PRELOAD libstdbuf.so` 在 `main` 之前 `setvbuf`（取值只有 `0`/`L`/字节数）；而**glibc 根本不做 `\r\n`→`\n` 转换**（实测字节原样 `0x0d 0x0a`）——那是 MSVC 文本模式的行为。收尾是一张 glibc ↔ MSVC UCRT 的逐项对照表（入口、构造表、`errno`、TLS 关键字、线程创建、换行、`BUFSIZ`、`wchar_t` 宽度、`long` 宽度、`_s` 函数……），以及"`/MT` 与 `/MD` 不能混、写 DLL 必须 `/MD`"这条 Windows 铁律为什么在 Linux 上**天生不存在**（`libc.so.6` 全系统唯一一份）。

## 使用建议

1. **复习先看 [00. 一页纸复习](00.%20一页纸复习.md)**：9 张图串起"源码 → 文件 → 进程 → 运行"的全过程，配少数命令行；考前/面试/换项目时用它定位，再点回对应章补细节；
2. 精读前先看每章 `## 0. 本章速览` 建框架，再按 `## N.` 分节读；
3. 代码块（`c` / `asm` / `bash` / `text`）中的命令与输出可对照原书或上手实验验证；
4. 遇到 `> 📌 64 位对照：` 引用块不要跳过——那里写着"原书用的是什么、现在变成了什么"，正是读旧书最容易踩空的地方；第 11 章另有 `> 📌 MSVC 对照：`，讲的是同一个机制在 Windows 侧的对应物（原书那一半内容）；
5. 读完整章后回看章末「小结与易错点」逐条自测，标记没记牢的点。

## 可复现的实验

笔记里的实测数据都可以自己跑出来，相关脚本留在工作区根目录：

| 文件 | 作用 |
|---|---|
| `../elf_dynlab.sh` | 一键跑完动态链接的 12 段观察实验（自动建 `~/dynelf`），覆盖 `.interp`/`.dynamic`/GOT 槽改写/懒绑定/COPY 重定位/`LD_DEBUG`/`dlopen` |
| `../elf_dynlab.out.txt` | 上面脚本在某次运行时的完整输出（436 行），可对照笔记里的数字 |
| `../elf_symbol_priority.sh` | 共享库符号优先级实验（自动建 `~/sympri`）：同名符号先到先得、`LD_PRELOAD` 覆盖、`maps` 里的 5 段权限、`DT_RPATH` vs `DT_RUNPATH` 的继承差异、`NEEDED` 带路径的后果 |
| `../elf_symbol_priority.out.txt` | 上面脚本的完整输出（239 行） |
| `../elf_plt_got.sh` | 第 7 章 §7.4 的 GOT/PLT 全套实验（自动建 `~/pltlab2`）：五个节的地图、`.plt.got` 的 `__cxa_finalize`、CET 开关对 `.plt.sec` 的影响、`-z now`/`-z lazy`/`-no-pie`/`-shared` 四种构建的 FLAGS 对照、**2×2 绑定粒度矩阵**（主程序 vs 库）、`LD_BIND_NOW`、`dlopen` 三种情况、往 GOT 槽写字的 RELRO 测试、`-fno-plt` |
| `../elf_plt_got.out.txt` | 上面脚本的完整输出（505 行、13 个小节），§7.4 里的每个地址与数值都能在这里找到 |
| `../elf_noplt_lab.sh` | **第 7 章 §7.4.6 配套实验**（自动建 `~/nopltlab`，8 个小节）：`-fno-plt` 前后的 `size` 与七个节区尺寸（`text 1343→1184`、`.plt`/`.plt.sec`/`.rela.plt` 整节消失、`.rela.dyn 0x30→0x60`）、`JUMP_SLOT→GLOB_DAT`、同一函数"取地址"与"直接调用"两条路径互不影响、`-no-pie` 下 `&fn` 取到 PLT 桩地址而 PIE 下取到真身、`__attribute__((noplt))` 作用于全 TU 三处调用点、跨 TU 混用时普通调用点的桩退进 `.plt.got` 复用 `GLOB_DAT` 槽 |
| `../elf_noplt_lab.out.txt` | 上面脚本的完整输出（166 行、8 个小节） |
| `../elf_so_org.sh` | 第 8 章全套实验（自动建 `~/ch8lab`）：SONAME/`NEEDED`/`ldconfig -n`、`.symver` 双版本、`.gnu.version*` 三张表、六层查找顺序、`LD_PRELOAD` 拦截 `puts`、构造析构顺序、`GROUP` 脚本、`strip` 比例、`$ORIGIN`、`--export-dynamic`、版本脚本与 `-fvisibility=hidden` 的四个对照 |
| `../elf_so_org.out.txt` | 上面脚本的完整输出（661 行、48 个小节），笔记里的每个数字都能在里面找到 |
| `../pe_dll_lab.sh` | **第 9 章（PE 侧）全套实验**（自动建 `~/ch9lab`，直接在 Git Bash 里跑，不需要 WSL）：`cl /LD` 四件套、导出表三列、`.drectve` 原始字节、`.def` 的序号/NONAME/改名、导入库 6 个成员与 33 字节短导入记录、`dllimport` 与桩的差别、导入表的 IAT/INT、纯转发 DLL 与 `KERNEL32` 的 211 个转发项、ImageBase 与 `DllCharacteristics` 位解码、18 条 `DIR64`、ASLR 实测基址、`/FIXED` 撞车（err=487）、`editbin /REBASE`、延迟载入、显式链接、x86/x64 名字修饰、`SetDefaultDllDirectories`、`editbin /BIND` |
| `../pe_dll_lab.out.txt` | 上面脚本的完整输出（443 行、18 个小节），第 9 章里每个地址/数值都能在这里找到 |
| `../elf_mem_lab.sh` | **第 10 章全套实验**（自动建 `~/memlab`）：`/proc/self/maps` 全文与 22 个映射区间、与原书图 10-1 的逐项对照、`-O0`/`-O2` 栈帧与红区/`-mno-red-zone` 三份反汇编、未初始化变量的三种填充、`ulimit -s` 与爆栈深度（带 `sigaltstack` 的 SIGSEGV 处理器）、第 7/8 参数入栈与 `ms_abi`、`f8/f16/f24/f128` 返回值、`brk`/`mmap` 的 `strace`、`MMAP_THRESHOLD` 动态变化（`mallinfo2().hblkhd` 判别）、chunk 头与 tcache、`malloc` 上限探测、手写 first-fit 与位图分配器、两次运行的 ASLR 对照 |
| `../elf_mem_lab.out.txt` | 上面脚本的完整输出（458 行、13 个小节），第 10 章里每个地址与数值都能在这里找到 |
| `../elf_crt_lab.sh` | **第 11 章全套实验**（自动建 `~/crtlab`）：五个启动文件的大小、`Scrt1.o` 与已链接 `_start` 的两份反汇编、拦截 `__libc_start_main`（`init`/`fini`=NULL）、glibc 2.34 的 `csu` 符号计数、自写 `_start` 与 `-e main` 崩溃（139）、`.init_array` 指针内容与 `_GLOBAL__sub_I_`、`ctor` 优先级 101/102、跨单元构造析构与 `atexit` 顺序、TLS 四种模型的重定位与 `__tls_get_addr`、`errno` 双地址与 `strtok` 串台（`pthread_barrier` 强制交错）、`fread`→`read(3,...,4096)`、三种缓冲模式与 `stdbuf`、CRLF 原样返回 |
| `../elf_crt_lab.out.txt` | 上面脚本的完整输出（359 行、13 个小节），第 11 章里每条反汇编、每个重定位类型都能在这里找到 |
| `../elf_symbol_scope_lab.sh` | **第 7 章 §7.3.7 配套实验**（自动建 `~/symscope`）：`-fPIE`/`-fPIC`/`-fno-pie` 三种编译选项的宏与重定位对照、同一份 `.o` 分别链成 PIE/ET_EXEC/.so 的四组成败、`-fPIE` 编 `static` 变量后链 `.so` 成功（证明拒绝的是"符号归属"不是"位置无关"）、`-Bsymbolic` 把 `.got.plt` 从 0x20 缩到 0x18（那一槽根本没创建）、两个 `.so` 同名函数的三种链接顺序、`LD_DEBUG=bindings` 的绑定记录、`dlopen` + `RTLD_LOCAL` 各自取各自的符号 |
| `../elf_symbol_scope_lab.out.txt` | 上面脚本的完整输出（197 行、10 个小节），§7.3.7 与「PIE/PIC 的分界」里每个数字都能在这里找到 |
| `../elf_dynopt_lab.sh` | **第 7 章 §7.8 全套实验**（自动建 `~/dynopt`，13 个小节）：三种 `-f` 选项的宏/重定位/`.text`/四组链接成败、`-fpic` 与 `-fPIC` 产物 md5 相同、五种链接方式的 `Type`+`FLAGS_1`+`PT_INTERP`、`-z now` 让 `.got` 从 `0x28+0x30` 合成 `0x58`（重定位条数不变）与 `GOT[1]/GOT[2]` 的 `0`/非 `0`、`-z relro`/`norelro` 的 `GNU_RELRO` 段、**`-Bsymbolic` vs `-Bsymbolic-functions` 的 `.got.plt`/`JUMP_SLOT`/`GLOB_DAT` 三方对比与抢占后的 `101·100 / 999·777 / 778·777`**、`-fno-semantic-interposition` 把 `fn` 内联、`-fvisibility=hidden` 与 `-rdynamic`、`--as-needed` 的 `DT_NEEDED` 2 条 vs 3 条、`--hash-style` 三种、`-z defs` 报错、`-z nocopyreloc` 的 `COPY→GLOB_DAT`、`LD_DEBUG`/`LD_TRACE_LOADED_OBJECTS` |
| `../elf_dynopt_lab.out.txt` | 上面脚本的完整输出（167 行、13 个小节），§7.8 里每张对照表的数字都能在这里找到 |
| `../elf_audit7.sh` | **第 7 章整体复核脚本**（自动建 `~/audit7`，7 个小节）：`/proc/self/maps` 里各模块的 VMA 数、libc 映射 2.02 MB、heap 与可执行文件之间的**随机空档**（多次运行 43 MB / 493 MB / 1021 MB 都出现过）、只 `-shared` 不带 `-fPIC` 的**成败分界**（有全局符号就失败，纯计算函数能过）、`COPY` 落在 `.bss` 且初值从库的 `.data` 抄、`GNU_RELRO` 末尾 `%4096 == 0`、`dlopen` **自动装载 `DT_NEEDED`** 且报错报的是依赖的名字、`dlopen("裸名字")` 用**调用者的 RUNPATH** 且 `LD_LIBRARY_PATH` 优先、同一份 `-fPIC` 的 `.o` 链成 `.so`/PIE/EXEC 分别是 `mov GOT`/`lea`/`mov $imm` |
| `../elf_audit7.out.txt` | 上面脚本的完整输出（192 行、7 个小节），笔记里这些"需要佐证"的说法都能在这里对上 |
| `../elf_reloc_timing.sh` | **第 7 章 §7.0.2 配套实验**（自动建 `~/rltype`，8 个小节）：同一个 `R_X86_64_64` 在 `.o` / `-no-pie` / `-fPIC -pie` / `-fPIC -shared` 四种产物里的四种命运——`.o` 留 `gv+0`、非 PIE **一条都不留**且 `p` 已是绝对地址 `0x404010`、PIE **降级成无名无姓的 `RELATIVE`**（addend 是偏移 `0x4010`）且 `GOTPCRELX` 放松成 `lea`、`.so` **原样保留**；外加跨模块 `PC32` 链 `.so` 报错、链非 PIE 可执行时 **COPY 搬家后 `PC32` 又能算**；末尾两节专门回答"明明说走 GOT，为什么看不到 GOT 重定位"——四种产物的**完整**重定位表（`-shared` 其实有 `GLOB_DAT gv`，来自 `get()` 的槽），以及加一句 `printf` 后 `JUMP_SLOT` 才出现的对照 |
| `../elf_reloc_timing.out.txt` | 上面脚本的完整输出（153 行、8 个小节） |
| `../elf_s_lookup.sh` | **第 7 章 §7.0.1 配套实验**（自动建 `~/slook`，6 个小节）：跨模块符号 `gv` 从 `UND` 到 `S = l_addr + st_value` 的全过程——`liba.so` 里 `gv` 的 `st_value=0x4008` 与 `.data` 初值、`host` 的 `.dynsym` 里 `gv` 是 `UND`、三条重定位（`GLOB_DAT`/`64`/`JUMP_SLOT`）与 `.got` 文件态占位、运行时 `dladdr` 现场验证 `0x750d566ec000 + 0x4008 = 0x750d566f0008`、`LD_DEBUG=bindings` 的查找日志、`host2` 抢占后库内 `read_gv()` 也读到主程序那份 |
| `../elf_s_lookup.out.txt` | 上面脚本的完整输出（58 行、6 个小节） |
| `../elf_access_matrix.sh` | **第 7 章 §7.0.3 / §7.8.2 配套实验**（自动建 `~/accmat`）：六种访问（模块内外变量 × 模块内外函数 × static/全局）× 三种编译选项的重定位矩阵。关键结论：`-fno-pie` 与 `-fPIE` 的 `.o` **md5 相同**（`.text=0x55`、5 条重定位）；`-fPIC` 只把**模块内全局变量**换成 `REX_GOTPCRELX`（`.text=0x5b`）；**static 函数连重定位都没有**（同节 `call rel32` 汇编器自算） |
| `../elf_access_matrix.out.txt` | 上面脚本的完整输出 |
| `../elf_defaults.sh` | **第 7 章 §7.0.3「默认基线」配套实验**（自动建 `~/defopt`，7 个小节）：不加任何选项时 gcc 到底给了什么——`-O0`（`__OPTIMIZE__` 未定义，`-O` 与 `-O1` 的开关逐行相同）、`-fPIE`（`__PIC__=2`/`__PIE__=2`）、链接 `-pie -z now -z relro`（spec 原文 `%{static\|shared\|r:;!no-pie:-pie -z now}`）；`-Q --help=common` 里 `-fPIC [enabled]` 的**误读陷阱**；默认/`-fPIE`/`-fno-pie` 三种 `.o` **md5 相同**，而 `(int)&gv` 这种写法会让 `-fno-pie` 发 `R_X86_64_32`、`-fPIE` 只能 `lea`（md5 立刻不同）；`-fPIC` 的 `.o` 链成 PIE 后 GOT 槽被放松成 `lea`；以及 `-o`（输出文件名）与 `-O`（优化级别）的区别 |
| `../elf_defaults.out.txt` | 上面脚本的完整输出（92 行、7 个小节） |

WSL 中执行：

```bash
cd /mnt/d/My_Desktop/书 && bash elf_dynlab.sh
cd /mnt/d/My_Desktop/书 && bash elf_symbol_priority.sh
cd /mnt/d/My_Desktop/书 && bash elf_plt_got.sh > elf_plt_got.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_noplt_lab.sh > elf_noplt_lab.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_so_org.sh > elf_so_org.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_mem_lab.sh > elf_mem_lab.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_crt_lab.sh > elf_crt_lab.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_symbol_scope_lab.sh > elf_symbol_scope_lab.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_dynopt_lab.sh > elf_dynopt_lab.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_audit7.sh > elf_audit7.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_reloc_timing.sh > elf_reloc_timing.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_s_lookup.sh > elf_s_lookup.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_access_matrix.sh > elf_access_matrix.out.txt 2>&1
cd /mnt/d/My_Desktop/书 && bash elf_defaults.sh > elf_defaults.out.txt 2>&1
```

第 9 章在 **Windows 侧**跑（用 MSVC 的 `cl`/`link`/`dumpbin`/`editbin`，脚本自己拼 `INCLUDE`/`LIB`，不需要 vcvars）：

```bash
cd /d/My_Desktop/书 && bash pe_dll_lab.sh > pe_dll_lab.out.txt 2>&1
```

> ⚠️ 脚本里对 `cl` 的每一条调用都套了 `iconv -f CP936 -t UTF-8`——MSVC 的中文输出是 GBK，不转码会在 UTF-8 日志里变成乱码；如果你把 `pe_dll_lab.out.txt` 用别的工具再处理，注意别二次转码。

> ⚠️ `elf_so_org.sh` 里有一段会临时写 `/etc/ld.so.conf.d/ch8lab.conf` 并跑 `ldconfig`（用来演示"装了库但不进缓存就找不到"），同一段末尾会删掉它并重建缓存。不是 root 时跳过那一段即可。

> ⚠️ 第 10、11 章的脚本依赖 `strace`（`elf_mem_lab.sh` 看 `brk`/`mmap`，`elf_crt_lab.sh` 数 `read` 次数），Ubuntu 24.04 默认没装：`apt-get install -y strace`。另外这两个脚本**必须在 WSL 内部重定向**（`bash x.sh > x.out.txt 2>&1`）——从 Windows 侧 `>` 会让 stdout 走块缓冲、stderr 无缓冲，日志里 stderr 会全挤到文件头。
>
> 第 10 章里有几项结果**依赖机器状态**：`malloc` 上限（取决于物理内存与 `vm.overcommit_memory`）、爆栈深度（取决于 `ulimit -s` 与栈帧大小）、`MMAP_THRESHOLD` 的动态变化（取决于前面是否 `free` 过大块）。脚本里都用子 shell 或显式 `mallopt` 固定了前提，但换机器跑出来的绝对值会不同——**记结论，不记数字**。

第 6 章那组"装载"实验不用脚本，三条命令就能复盘（在一个空目录里）：

```bash
printf '#include <stdlib.h>\nint main(){while(1){sleep(1000);}}\n' > SectionMapping.c
gcc -static -no-pie SectionMapping.c -o SectionMapping.elf
readelf -hW SectionMapping.elf | grep -E "Type|Number of"   # EXEC / 10 程序头 / 28 个 Section
readelf -lW SectionMapping.elf                              # 4 个 LOAD + GNU_RELRO
./SectionMapping.elf & cat /proc/$!/maps                    # RELRO 把 RW 段切成 r--p + rw-p，BSS 尾巴是匿名页
setarch x86_64 -R ./SectionMapping.elf & cat /proc/$!/maps  # 关掉 ASLR：BSS 尾巴被标成 [heap]
```

## 说明

本书 PDF 为扫描版，文本层仅有水印、无法提取，故笔记采用**逐页视觉阅读**原著图像后重新撰写。遇原文与代码细节存疑处，请以原书为准。所有 x86-64 实测数据均在上述环境现场采集，换机器/换编译器版本时地址会变，但结构与结论不变。
