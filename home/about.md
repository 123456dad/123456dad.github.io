# 关于本站

这是一份读书笔记的公开版本。书是技术书，笔记是**重写**的，不是摘抄。

## 内容来源

| 栏目 | 出处 |
|---|---|
| 程序员的自我修养 | 俞甲子等《程序员的自我修养——链接、装载与库》，2008 年版，全 11 章，**已整体改写为 x86-64** |
| 计算机组成与设计 | Patterson & Hennessy，RISC-V 版 |
| 汇编语言 | 王爽《汇编语言（第4版）》，16 位 8086 主线，每章附 32/64 位对照与实测 |
| CUDA 编程基础与实践 | 樊哲勇《CUDA 编程基础与实践》，14 章，附 RTX 3060 属性实测 |
| C++20 高级编程 | Marc Gregoire, *Professional C++, 5th Edition*，第 1–11 章 |
| C++ 核心概念 | 专题笔记（不依附单本书）：标准条款 + cppreference + WG21 提案，g++ 13.3 实测 |
| 流畅的 Python | Luciano Ramalho, *Fluent Python, 2nd Edition* |
| 编程原本 | Stepanov & McJones, *Elements of Programming* |
| 数学笔记 | 5 本教材：Axler, *Linear Algebra Done Right*, 4e（定义定理中英对照）；Miller《普林斯顿概率论读本》；Stewart, *Calculus*, 9e；Triola, *Elementary Statistics*, 14e；Carter《群论彩图版》 |
| cppreference 速查 | cppreference.com，抓取后按标准条款重排 |
| 大模型并行训练 | 术语梳理型专题笔记，不依附单本书 |
| RDMA 杂谈 | 知乎专栏「RDMA 杂谈」（作者 Savir）全文整理，共 27 篇 |

## 三条写作原则

**一、能跑就跑。** 书上给的命令、地址、结构体尺寸，能复现的一律现场跑一遍再写进去。所以你会看到 `0x5add0f1d5000` 这种每次运行都变的地址，也会看到"实测 `sizeof(FILE)=216`"这类只在特定版本成立的数字——后者都标了环境。

**二、标出时代差。** 2008 年的《自我修养》讲的是 i386 / VC6，2026 年的工具链已经不这样了：默认 PIE、默认 `-z now`、`-fno-common`、glibc 2.34 删掉 `__libc_csu_init`、`.ctors` 变成 `.init_array`……这些地方都用 `> 📌 64 位对照：` 单独开块说明，正文仍是当前写法。

**三、术语先归位。** 尤其并行训练那套（DP / TP / PP / SP / CP / EP），这些缩写根本不在同一层级，混着记就会配错，而且错得很安静。所以那套笔记是先分层，再给判据。

## 技术栈

MkDocs + Material for MkDocs，GitHub Actions 构建，托管在 GitHub Pages。每一篇都是普通 Markdown，源文件在[仓库](https://github.com/123456dad/123456dad.github.io)里。

## 关于错误

笔记是复习用的，不是权威教材。遇到与原文冲突的地方，**以原书为准**；遇到与实测冲突的地方，欢迎指出——大概率是我这台机器的版本差异，也可能是真错了。
