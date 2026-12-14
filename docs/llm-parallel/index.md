# 大模型并行训练笔记

一套把 **DP / DDP / ZeRO / FSDP / TP / SP / PP / EP / CP / PCP / DCP** 这十来个缩写理清的笔记。

**写这套笔记的动机**：这些词在论文、博客、招聘 JD 里总是被并列着写，好像它们是同一层级的十个选项。实际上它们不在同一个抽象层——`DDP` 和 `FSDP` 是同一个概念（DP）的两种实现，`SP` 一个词有三个互不相同的含义，`PCP/DCP` 根本不是训练侧的维度，而 `DCP` 还和 `torch.distributed.checkpoint` 重名。混着记，配置就会配错，而且错得很安静。

所以这九篇做的事情是：**先把每个词放回它该在的层级，再给一条可手算的判据，最后落到"该开多大"和"哪里会踩坑"。**

---

## 目录

| # | 文件 | 主题 | 一句话结论 |
|---|---|---|---|
| 01 | [这十个缩写根本不在同一个层级](01.%20这十个缩写根本不在同一个层级.md) | 全景分层 | 五条切分轴（批次 / 宽度 / 深度 / 序列 / 专家）+ 两个"推理子维度" |
| 02 | [DP 家族：DP、DDP、ZeRO 与 FSDP](02.%20DP%20家族：DP、DDP、ZeRO%20与%20FSDP.md) | 数据并行 | 一个概念 + 三种实现；显存账从 16Ψ 到 16Ψ/N，通信从 2NΨ 到 3Ψ |
| 03 | [TP 张量并行](03.%20TP%20张量并行.md) | 层内并行 | 列切 + 行切配对，每层固定 8Φ 通信，**不随卡数下降**，所以只能机内 |
| 04 | [PP 流水线并行](04.%20PP%20流水线并行.md) | 层间并行 | 气泡 = (p−1)/(m+p−1)；**1F1B 的真正贡献是把激活值从 O(m) 压到 O(p)** |
| 05 | [SP 序列并行的三种含义](05.%20SP%20序列并行的三种含义.md) | 术语澄清 | 看 Attention 内部有没有跨卡通信：没有 = Megatron-SP，有 = Ulysses / CP |
| 06 | [CP 上下文并行](06.%20CP%20上下文并行.md) | 长序列训练 | 朴素均分 cp=4 时 5× 不均（一般 `(4cp−1)/3`），必须 2·cp 交错切；zigzag + ring/all-gather/a2a 是正交选择 |
| 07 | [EP 专家并行](07.%20EP%20专家并行.md) | MoE | 前向看 `ep_group`（All2All），反向看 `ep_dp_group`（AllReduce） |
| 08 | [PCP 与 DCP：推理侧的上下文并行](08.%20PCP%20与%20DCP：推理侧的上下文并行.md) | 推理 | PCP 降 TTFT（切 prompt），DCP 降 TPOT（切 KV cache），独立开关 |
| 09 | [组合、选型与踩坑清单](09.%20组合、选型与踩坑清单.md) | 落地 | 先定位瓶颈再选维度；三条硬边界；12 条静默错误 |

---

## 按目的选阅读路径

**"我只想看懂论文里的缩写"** → 读 01，然后按需跳 03 / 06 / 07 的 §1。

**"我要配一个训练任务"** → 09 的决策树 + 三个定量判据 → 回到对应章节看约束条件。

**"我在长序列上撞墙了"** → 05（先确认你开的是哪种 SP）→ 06（CP 的负载均衡与通信量）。

**"我要读 Megatron 源码"** → 01 的分层 → 03 的 f/g 算子 → 06 §4 的组构造、并行组顺序与两条计算流 + NCCL 通信流。

**"推理服务延迟高"** → 08。

---

## 一页术语表

| 缩写 | 切什么 | 通信原语 | 何时用 |
|---|---|---|---|
| DP | batch | AllReduce 2Ψ | 永远先考虑 |
| DDP | batch（实现） | Ring-AllReduce | 单机/跨机都行 |
| FSDP | 参数+梯度+优化器 | AllGather + ReduceScatter ≈3Ψ | 模型状态放不下 |
| TP | 单层权重矩阵 | AllReduce 8Φ ×4（前后向各 2） | 单层装不下，且必须机内 |
| SP | LN/Dropout 的激活值 | 同 TP（AG+RS 替换 AllReduce） | 已用 TP，想再省激活值 |
| PP | 层（stage） | P2P 激活 | 跨机扩规模 |
| CP | token 序列 | KV 环转（P2P）或 All2All | 序列 > 8K |
| EP | MoE 专家 | All2All ×2 | 稀疏模型 |
| PCP | prompt 的 query token | KV 环转 | 推理 TTFT 瓶颈 |
| DCP | KV cache 的序列维 | LSE 合并 | 推理 TPOT / KV 显存瓶颈 |

**常被误认为并行的两个词**：`ZeRO` 是显存优化技术（FSDP 是它的工程形态）、`DCP` 在 PyTorch 语境里通常指 `distributed.checkpoint`（分布式检查点）。

---

## 公式速查

| 量 | 公式 | 出处 |
|---|---|---|
| 模型状态（混合精度 Adam） | 16Ψ = 2Ψ(参数) + 2Ψ(梯度) + 12Ψ(优化器) | 02 |
| TP 每层通信量 | 8Φ，Φ = b·s·h | 03 |
| 一个 block 的激活值 | 34bsh + 5bas² | 05 / 09 |
| PP 气泡占比 | (p−1)/(m+p−1)，interleaved 为 (p−1)/(v·m+p−1) | 04 |
| CP 单卡通信量 | ≈ 2bsh_kv × (cp−1)/cp | 06 |
| MoE 容量 | capacity = max(S/E·k·cf, min_capacity) | 07 |
| 三条硬边界 | TP ≤ 单机卡数；DP % EP == 0；seq % (2·CP) == 0 | 09 |

---

## 图

十张主图都是按本笔记的讲解重绘的（源在 `images/_src/render.py`，纯 Python 生成 SVG → Chrome 无头截图 PNG，改一行重跑即可）。`images/ref/` 下另有 6 张来自知乎 @猛猿 系列的原始配图，用来对照"别人怎么画"，已标注出处，仅供个人学习。

| 图 | 位置 | 画的是什么 |
|---|---|---|
| `01-classification.png` | 01 | 五条切分轴与十个缩写的归属 |
| `02-dp-memory.png` | 02 | DP/DDP/ZeRO-1/2/3 的每卡显存构成对比 |
| `03-tp.png` | 03 | 列切与行切的矩阵示意、f/g 算子 |
| `04-pp.png` | 04 | GPipe 与 1F1B 的时空图、气泡 |
| `05-sp-vs-cp.png` | 05 | 三种 SP 里"每张卡手里有什么"的逐算子对照 |
| `06-cp-ring.png` | 06 | 朴素切分的 5 倍不均（cp=4 特例）vs 2·cp 交错切分；环形轮转 |
| `07-ep.png` | 07 | 两次 All2All 与 `ep_dp_group` 的反向 |
| `08-pcp-dcp.png` | 08 | Prefill 与 Decode 分别卡在哪、PCP/DCP 各切什么 |
| `09-placement.png` | 06 §4.1 / 09 §3 | 16 卡上五维并行组的编号与拓扑摆放 |
| `10-decision.png` | 09 | 选型决策树 |

---

## 主要来源

- **论文**：Megatron-LM (1909.08053)、ZeRO (1910.02054)、GPipe (1811.06965)、PipeDream (1806.03377)、Megatron 虚拟 stage (2104.04473)、Zero Bubble (2401.10241)、SP-激活值 (2205.05198)、SP-长序列 (2105.13120)、DeepSpeed-Ulysses (2309.14509)、Ring Attention (2310.01889)、USP (2405.07719)、FSDP (2304.11277)、GShard (2006.16668)、Switch (2101.03961)、DeepSpeed-MoE (2201.05596)。完整清单见 09 §7。
- **文档**：Megatron-Core（`context_parallel`、`parallel_state`）、DeepSpeed 长序列教程、PyTorch FSDP / distributed.checkpoint、AMD ROCm ATOM 的 PCP & DCP 指南。
- **中文对照**：知乎 @猛猿《图解大模型训练》系列（TP / DP 上下 / PP / MoE / 序列并行 1–4）。这套笔记的概念骨架与它一致，但公式推导、负载均衡的数值、以及 PCP/DCP 的划分做了独立核算与补充。

---

## 说明

- 这套笔记是**概念梳理**，不是代码教程：没有贴完整训练脚本，伪代码只出现在"并行组怎么建"这类必须看顺序的地方。
- `code/` 下有五个纯 Python 验证脚本（无第三方依赖）：`tp_check.py`（03 §7：f/g 等价性、8Φ 通信账、词表并行 CE）、`pp_schedule_sim.py`（04 §7：GPipe / 1F1B 时间线与峰值激活）、`sp_check.py`（05 §7：激活值账、Ulysses All2All 转置、通信量、RS+AG 等价）、`cp_check.py`（06 §7：朴素 vs zigzag 负载、TE v1.1 环形调度与数值等价、Ring 通信量、并行组顺序与 2cp 整除约束；输出 `cp_check.out.txt`）、`ep_check.py`（07 §7：容量/丢 token、aux loss 梯度、ep/ep_dp 组、dispatcher 对比）。
- 数值以 **H100 / 80GB / 混合精度 Adam / NVLink 900GB/s / 8×200Gb IB** 为默认口径；换硬件（尤其 A100 40G、H20、国产卡）结论要重算，但**判据的形式不变**。
- 所有"经验值"（m ≥ 4p、seq ≥ 8K 才开 CP、capacity_factor 1.0~1.25）都来自论文或官方文档，不是拍脑袋；但它们是**起点**，不是结论——最终配比必须在目标集群上 profile。
