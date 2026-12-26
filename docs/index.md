---
hide:
  - navigation
  - toc
---

<div class="hero" markdown>

# 书 · 读书笔记

<p>把读过的东西拆开、跑一遍、再写下来。<br>
19 套书／专栏，223 篇，约 400 万字——正文里的地址、结构体尺寸、命令输出都是现场实测的，不是抄图。</p>

</div>

### 计算机系统

<div class="grid cards" markdown>

-   :material-memory:{ .lg .middle } __程序员的自我修养__

    ---

    链接、装载与库 · 全章换 x86-64 实测 · **12** 篇

    [:octicons-arrow-right-24: 阅读](prog-self-cultivation/index.md)

-   :material-cpu-32-bit:{ .lg .middle } __汇编语言__

    ---

    王爽《汇编语言（第4版）》· 8086 主线 + x86-64 实测对照 · **19** 篇

    [:octicons-arrow-right-24: 阅读](asm/index.md)

-   :material-cpu-64-bit:{ .lg .middle } __计算机组成与设计__

    ---

    硬件软件接口 · RISC-V 版 · **7** 篇

    [:octicons-arrow-right-24: 阅读](cod-riscv/index.md)

-   :material-transit-connection-variant:{ .lg .middle } __片上互连网络__

    ---

    拓扑 / 路由 / 流控 / 路由器微架构 · **9** 篇

    [:octicons-arrow-right-24: 阅读](noc/index.md)

-   :material-expansion-card:{ .lg .middle } __CUDA 与 GPU 架构__

    ---

    十代架构 → 编程模型 → 性能优化 · **3** 篇

    [:octicons-arrow-right-24: 阅读](cuda/index.md)

-   :material-rocket-launch:{ .lg .middle } __CUDA 编程基础与实践__

    ---

    樊哲勇 · 14 章 · 内存层次 / 原子函数 / 流 / 统一内存 · **14** 篇

    [:octicons-arrow-right-24: 阅读](cuda-base/index.md)


</div>

### 编程语言

<div class="grid cards" markdown>

-   :material-code-tags:{ .lg .middle } __C++20 高级编程__

    ---

    Professional C++ 第 5 版 · 第 1–11 章 · **14** 篇

    [:octicons-arrow-right-24: 阅读](cpp20/index.md)

-   :material-language-cpp:{ .lg .middle } __C++ 核心概念__

    ---

    类型系统专题 · 推导 / 转换 / 重载 / 组合 / 值类别，标准条款 + gcc 实测 · **7** 篇

    [:octicons-arrow-right-24: 阅读](cpp-core/index.md)

-   :material-language-python:{ .lg .middle } __流畅的 Python__

    ---

    Fluent Python 第 2 版 · **2** 篇

    [:octicons-arrow-right-24: 阅读](fluent-python/index.md)

-   :material-math-integral:{ .lg .middle } __编程原本__

    ---

    Elements of Programming · 代数结构 → 算法 · **3** 篇

    [:octicons-arrow-right-24: 阅读](eop/index.md)

-   :material-book-open-page-variant:{ .lg .middle } __cppreference 速查__

    ---

    标识符与关键字，逐条对着标准核 · **23** 篇

    [:octicons-arrow-right-24: 阅读](cppreference/index.md)


</div>

### 数学

<div class="grid cards" markdown>

-   :material-math-compass:{ .lg .middle } __数学笔记__

    ---

    5 本教材 · 线性代数 / 概率论 / 微积分 / 统计学 / 群论 · 64 张原书插图 · **18** 篇

    [:octicons-arrow-right-24: 阅读](math/index.md)


</div>

### AI 与大模型

<div class="grid cards" markdown>

-   :material-puzzle:{ .lg .middle } __LLM 组件笔记__

    ---

    分词器 / 位置编码 / 注意力 / FFN / MoE / Norm / 残差的算法形式 · **3** 篇

    [:octicons-arrow-right-24: 阅读](llm-components/index.md)

-   :material-brain:{ .lg .middle } __大模型并行训练__

    ---

    DP / TP / PP / SP / CP / EP 到底谁是谁 · **9** 篇

    [:octicons-arrow-right-24: 阅读](llm-parallel/index.md)

-   :material-speedometer:{ .lg .middle } __Inference Engineering__

    ---

    推理的三层栈 · 从瓶颈判据到生产部署 · **8** 篇

    [:octicons-arrow-right-24: 阅读](inference-eng/index.md)

-   :material-magnify-scan:{ .lg .middle } __DeepSeek 逐代模型笔记__

    ---

    15 篇官方报告逐篇拆解 · LLM → V4.1-Flash · **15** 篇

    [:octicons-arrow-right-24: 阅读](deepseek/index.md)

-   :material-file-pdf-box:{ .lg .middle } __大模型技术报告索引__

    ---

    国产 52 + 海外 16 · 官方 arXiv 报告篇目/页数/演进 · **68** 篇

    [:octicons-arrow-right-24: 阅读](llm-reports/index.md)


</div>

### 高性能网络

<div class="grid cards" markdown>

-   :material-lan-connect:{ .lg .middle } __RDMA 杂谈__

    ---

    知乎专栏全文整理 · 从协议到 verbs · **27** 篇

    [:octicons-arrow-right-24: 阅读](rdma/index.md)

-   :material-lightning-bolt:{ .lg .middle } __RDMA 复习版__

    ---

    按主题重排的六篇速通 · **6** 篇

    [:octicons-arrow-right-24: 阅读](rdma-review/index.md)


</div>


## 这些笔记怎么来的

不是摘抄和翻译，是**重写**。每套笔记都经过同一套流程：

1. **按章拆**——一章一篇，不按"知识点"随机切，保持原书的论证链；
2. **跑一遍**——书上给的代码、命令、工具输出，能复现的就真跑一遍，把结果换进去；
3. **标出时代差**——旧书里的 i386、VC6、`__libc_csu_init`、`0x08048000` 哪里已经变了，用 `📌` 引用块单独说明"原书是什么、现在是什么、为什么变";
4. **收口**——章末统一给「小结与易错点」，用来自测。

所以读到 `R_386_*`、`Elf32_*`、`%ebp` 这类字样时，它们都在讲"历史上是这样"，当前写法紧随其后。

## 阅读建议

<div class="grid cards" markdown>

-   :material-magnify:{ .lg .middle } __先搜后读__

    ---

    右上角的搜索支持中文分词，`GOT`、`PLT`、`soname`、`Zero` 这类词直接搜，能跨所有笔记命中。

-   :material-lightbulb-on-outline:{ .lg .middle } __看「速览」建框架__

    ---

    每篇开头都有「本章速览」或「速览」小节，先看它，再进正文精读，最后回看章末的易错点。

-   :material-console:{ .lg .middle } __自己跑一遍__

    ---

    《程序员的自我修养》那套的实验脚本在本站根目录可直接下载（`elf_dynlab.sh`、`elf_so_org.sh`、`elf_mem_lab.sh` 等），在 WSL 里 `bash` 就能复现笔记里的每个数字。

</div>

## 关于更新

笔记还在写——书架上没读完的还有《自己动手构建编程语言》《机器学习方法》《RISC-V 组成原理》等。新章节写完后重新跑一次同步脚本，站点会自动重新生成。
