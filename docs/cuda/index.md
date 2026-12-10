# CUDA 与 GPU 架构笔记

一套按"硬件 → 编程模型 → 性能优化"顺序整理的 CUDA 学习笔记。目标是**先把芯片长什么样讲清楚，再讲怎么写代码，最后讲为什么慢**——因为 CUDA 的绝大多数性能问题，根子都在 SM 的结构和存储层级上。

---

## 目录

| # | 文件 | 主题 | 一句话结论 |
|---|---|---|---|
| 0 | [架构基础](0.%20架构基础.md) | 十代架构 + 编程模型 | 硬件是 SIMD、编程是标量，中间那道缝由 SIMT 填；每代升级都在加宽流水线的某一段 |

> 后续计划：线程与同步（warp / 占用率 / bank conflict）、存储层级与合并访存、Tensor Core 与 MMA 编程、多卡与 NCCL、性能分析（Nsight Compute）与 roofline。

---

## 怎么读

**"我只想搞懂 CUDA 里那些名词"** → 第 0 篇的 §3（SIMT）与 §4（Grid/Block/Thread/Stream），再把 §4.5 那张对照表背下来。

**"我要写第一个 kernel"** → 第 0 篇 §4.2–4.4，然后直接上手；`blockDim` 取 32 的倍数基本不会错。

**"我写的 kernel 很慢"** → 先看第 0 篇 §3.5（延迟隐藏的两种手段）和 §3.6（分支发散），判断是 occupancy 不够还是访存发散。

**"为什么要关心 H100 和 B200 的区别"** → 第 0 篇 §13——FP32/INT32 从"两套核"变"一套核"、Tensor Core 的累加器从寄存器搬到 TMEM，这两件事都会直接改变 kernel 的写法。

---

## 关于第 0 篇

- 骨架来自知乎长文[《五万字长文，一部 GPU/CUDA 发展编年史》](https://zhuanlan.zhihu.com/p/1935992034864371054)（原连载到 Hopper）。
- **Blackwell / Blackwell Ultra 两节为补写**，数据取自 NVIDIA 官方架构说明与第三方拆解；原文该处只写了 "Coming soon"。
- 原文若干数据有误，正文中用 ⚠️ 标出并给了订正（Ampere 的 SM 数、L2 大小、80 GB 版带宽；Hopper 的 CUDA core 区间来源；"FP16 单精度"的术语等）。
- 图 160 张：绝大部分来自原文（已下载到 `images/`，按语义重命名，如 `fermi-sm.jpg`、`hopper-h100-sm.jpg`），Blackwell 三张图（双 die / SM / NVL72）为自绘，源文件在 `images/_src/`（`render_blackwell.py` 可直接重渲）。
- `images/_manifest.json` 记录每张原图在知乎的地址与所属小节，需要重抓或核对出处时查它。
