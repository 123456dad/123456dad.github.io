# CUDA 与 GPU 架构笔记

一套按"硬件 → 编译/执行 → 编程模型 → 性能优化"顺序整理的 CUDA 学习笔记。目标是**先把芯片长什么样讲清楚，再讲清代码怎么变成机器指令、怎么被派到执行单元上，最后讲为什么慢**——因为 CUDA 的绝大多数性能问题，根子都在 SM 的结构和存储层级上。

---

## 目录

| # | 文件 | 主题 | 一句话结论 |
|---|---|---|---|
| 0 | [架构基础](0.%20架构基础.md) | 十代架构 + 编程模型 | 硬件是 SIMD、编程是标量，中间那道缝由 SIMT 填；每代升级都在加宽流水线的某一段 |
| 1 | [CUDA 编译流程](1.%20CUDA编译流程.md) | nvcc 工具链、PTX/cubin/fatbin、运行时选镜像 | nvcc 只是驱动器：一份 `.cu` 拆成 host（gcc）与 device（cicc→ptxas）两条路，最后作为 `.nv_fatbin` 段塞回同一个 ELF；`-arch=sm_86` 会同时产 cubin 与 PTX |
| 2 | [CUDA 的执行模型](2.%20CUDA的执行模型.md) | kernel 从 host 下发到 SM 子核的微架构路径 | 提交（pushbuffer）→ 前端取命令 → GigaThread 按 CTA 派给 SM → SM 按资源收 CTA、切 warp 绑到 4 个 processing block → 每 block 的 scheduler 每周期从 eligible warp 里选 1 个发射 |

> 后续计划：存储层级与合并访存、共享内存与 bank 冲突、占用率与延迟隐藏、Tensor Core 与 MMA 编程、多卡与 NCCL、性能分析（Nsight Compute）与 roofline。

---

## 怎么读

**"我只想搞懂 CUDA 里那些名词"** → 第 0 篇的 §3（SIMT）与 §4（Grid/Block/Thread/Stream），再把 §4.5 那张对照表背下来。

**"我想弄明白 nvcc 到底干了什么、为什么程序第一次启动慢"** → 第 1 篇 §0 速览 + 图 1-1，再看 §3（`-arch` / `-gencode`）与 §4（懒加载、选镜像）。

**"我想知道一行 `kernel<<<>>>` 到 GPU 里发生了什么"** → 第 2 篇 §0 速览 + 图 2-1，然后按 §2–§5 逐段读；只记结论就看文末「常见误解」表。

**"我要写第一个 kernel"** → 第 0 篇 §4.2–4.4，然后直接上手；`blockDim` 取 32 的倍数基本不会错，且至少 128 线程（4 warp）才铺得满 SM 的 4 个子核（第 2 篇 §4.2）。

**"我写的 kernel 很慢"** → 先看第 0 篇 §3.5（延迟隐藏的两种手段）和 §3.6（分支发散），再用第 2 篇 §5（scheduler 每周期选谁、stall 从哪来）判断是 occupancy 不够还是 ILP / 访存的问题。

**"为什么要关心 H100 和 B200 的区别"** → 第 0 篇 §13——FP32/INT32 从"两套核"变"一套核"、Tensor Core 的累加器从寄存器搬到 TMEM，这两件事都会直接改变 kernel 的写法。

---

## 关于第 0 篇

- 骨架来自知乎长文[《五万字长文，一部 GPU/CUDA 发展编年史》](https://zhuanlan.zhihu.com/p/1935992034864371054)（原连载到 Hopper）。
- **Blackwell / Blackwell Ultra 两节为补写**，数据取自 NVIDIA 官方架构说明与第三方拆解；原文该处只写了 "Coming soon"。
- 原文若干数据有误，正文中用 ⚠️ 标出并给了订正（Ampere 的 SM 数、L2 大小、80 GB 版带宽；Hopper 的 CUDA core 区间来源；"FP16 单精度"的术语等）。
- 图 160 张：绝大部分来自原文（已下载到 `images/`，按语义重命名，如 `fermi-sm.jpg`、`hopper-h100-sm.jpg`），Blackwell 三张图（双 die / SM / NVL72）为自绘，源文件在 `images/_src/`（`render_blackwell.py` 可直接重渲）。
- `images/_manifest.json` 记录每张原图在知乎的地址与所属小节，需要重抓或核对出处时查它。

---

## 关于第 1、2 篇

- 入口参考知乎两篇编译流程长文（[p/1982125148166460745](https://zhuanlan.zhihu.com/p/1982125148166460745)、[p/690717002](https://zhuanlan.zhihu.com/p/690717002)），但**图全部重画、数值全部重测/重查**：
  - 第 1 篇的每个文件名、字节数、`ptxas -v` 统计、PTX / SASS / fatbin 十六进制、`--dryrun` 命令流，都是在本机 WSL Ubuntu 24.04 + **nvcc 12.8.93** + gcc 13.3.0、`-arch=sm_86`（RTX 3060 Laptop，CC 8.6）上真实编译得到，复现命令在篇末 §7。
  - 第 2 篇的执行模型以官方文档与白皮书为准：CUDA Programming Guide（Programming Model / Warps and SIMT / Hardware Multithreading / Lazy Loading）、Fermi 白皮书（GigaThread Engine、两级调度）、Volta GV100 白皮书（4 个 processing block、独立线程调度）、Ampere GA100 白皮书（Sys Pipe、launch / grid init / execution 三阶段）、Ampere GA10x（GA102）白皮书（SM 分区与双 FP32 datapath）、Nsight Compute Profiling Guide（Warp State / stall 原因）、Jia et al. 的 Volta 微基准论文（arXiv:1804.06826）。本机 sm_86 的硬件上限用 `cuDeviceGetAttribute` 实测（30 SM、1536 线程/SM、100 KB 共享内存等）。
  - 「pushbuffer / doorbell」这类驱动-硬件接口的细节，官方公开文档不逐代给出，正文用 ⚠️ 标了口径边界，不要当寄存器手册背。
- **图 1-1、1-2、2-1 ～ 2-5 共 7 张全为自绘 draw.io 图**（`images/fig*.png`）：
  - 源文件：`images/_src/drawio/*.drawio`（可在 draw.io / diagrams.net 直接打开编辑）；
  - 生成脚本：`images/_src/build_cuda_drawio.py` + `mx_lib.py`（Python 写 mxGraph XML → 用 draw.io 的 viewer 在无头 Chrome 里渲染成 2x PNG，可整体重渲：`python build_cuda_drawio.py [图名…]`）。
- 本机实测的边界：WSL 里有 nvcc 12.8 与 RTX 3060 Laptop，所以第 1 篇的 `./simple_add` 是真跑过的；第 2 篇的微架构数据（延迟、调度、子核映射）来自官方文档与已发表论文，**不是**在这张卡上重测的。
