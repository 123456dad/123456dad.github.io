# DeepSeek 逐代模型技术笔记

> 源材料：DeepSeek 官方 arXiv 技术报告 15 篇（本地 PDF 在 `../大模型技术报告/DeepSeek/`）。
> 本目录按"一代模型一篇"整理，共 **15 篇**、约 **3161 行**。每篇的结构统一为：速览表 → 关键技术逐节拆解 → 论文原图引用 → 结果数据 → 局限 → 小结与易错点。
> 所有图片均从 PDF 原位渲染裁出（`images/`），未使用二次绘制；论文没有给出示意图的地方用 ASCII 结构图或表格重述。

## 目录

| # | 模型 | 报告 | 核心贡献 | 行数 |
|---|---|---|---|---|
| 01 | [DeepSeek LLM](01.%20DeepSeek%20LLM：从零训练%2067B.md) | 2024-01 | 从零训 67B；`M_opt ∝ C^0.5243`、`D_opt ∝ C^0.4757`；数据质量改变 scaling 指数 | 132 |
| 02 | [DeepSeek-Coder](02.%20DeepSeek-Coder.md) | 2024-01 | 仓库级依赖解析 + 改良拓扑排序；FIM 的 PSM/SPM 消融（最终 50% PSM） | 132 |
| 03 | [DeepSeekMath](03.%20DeepSeekMath.md) | 2024-02 | fastText 自举式数学语料挖掘（120B token）；**GRPO 诞生**；统一 RL 范式 | 141 |
| 04 | [DeepSeek-VL](04.%20DeepSeek-VL.md) | 2024-03 | SigLIP-L + SAM-B 双编码器；连接器容量瓶颈；语言:多模态 = 7:3 | 82 |
| 05 | [DeepSeek-V2](05.%20DeepSeek-V2.md) | 2024-05 | **MLA**（低秩 KV 压缩 + 解耦 RoPE）；DeepSeekMoE 三重均衡；训练省 42.5% | 209 |
| 06 | [DeepSeek-Coder-V2](06.%20DeepSeek-Coder-V2.md) | 2024-06 | 从 V2 续训 6T；86 → 338 种语言；128K；编译器/测试反馈做 RL | 74 |
| 07 | [DeepSeek-Prover-V1.5](07.%20DeepSeek-Prover-V1.5.md) | 2024-08 | Lean 4 验证作 0/1 奖励；GRPO + RLPAF；RMaxTS；truncate-and-resume | 105 |
| 08 | [DeepSeek-VL2](08.%20DeepSeek-VL2.md) | 2024-12 | **Dynamic Tiling**（`m·n ≤ 9`）；单塔 SigLIP-SO400M-384；2×2 pixel shuffle | 106 |
| 09 | [DeepSeek-V3](09.%20DeepSeek-V3.md) | 2024-12 | 671B/37B；Sigmoid 路由 + **auxiliary-loss-free**；MTP；FP8；DualPipe；2.788M GPU 时 | 195 |
| 10 | [DeepSeek-R1](10.%20DeepSeek-R1.md) | 2025-01 | R1-Zero 纯规则奖励 RL；`R = R_acc + R_format`；aha moment；五阶段流水线 | 139 |
| 11 | [DeepSeek-OCR](11.%20DeepSeek-OCR.md) | 2025-10 | 光学上下文压缩；DeepEncoder；10× 压缩约 97% 解码精度 | 117 |
| 12 | [DeepSeek-V3.2](12.%20DeepSeek-V3.2.md) | 2025-12 | **DSA**（lightning indexer + top-k）；规模化 GRPO 的四根稳定栓 | 124 |
| 13 | [DeepSeek-OCR 2](13.%20DeepSeek-OCR%202.md) | 2026-01 | DeepEncoder V2；causal flow query 做视觉因果流；阅读顺序 ED 0.085→0.057 | 123 |
| 14 | [DeepSeek-V4](14.%20DeepSeek-V4.md) | 2026-04 | **CSA/HCA 混合注意力 + mHC + Muon**；1M 上下文，KV 仅 V3.2 的 10% | 731 |
| 15 | [DeepSeek-V4.1-Flash](15.%20DeepSeek-V4.1-Flash.md) | 2026-09 | **CED + CSA2 跨层复用 + FP4 KV**；890 bytes/token；prefill 8B / decode 16B | 751 |

## 主线：一条"让每个 token 更便宜地看到更多 token"的演进

```text
2024-01  DeepSeek LLM      67B dense，把 scaling law 自己重算一遍
2024-01  Coder            仓库级上下文 + FIM
2024-02  Math             GRPO（后来几乎所有 DeepSeek 模型都在用）
2024-03  VL               双编码器，多模态起点
2024-05  V2   ★           MLA + DeepSeekMoE —— 成本拐点，236B/21B
2024-06  Coder-V2         从 V2 续训，338 种语言 / 128K
2024-08  Prover-V1.5      Lean 4 验证器当奖励
2024-12  VL2              Dynamic Tiling，多模态也上 MLA + MoE
2024-12  V3   ★           671B/37B，FP8 + DualPipe + 无辅助损失均衡
2025-01  R1   ★           纯规则奖励 RL，把推理"逼"出来
2025-10  OCR              上下文压成图像 token（另一条压缩路线）
2025-12  V3.2 ★           DSA：主注意力 O(L²) → O(L·k)
2026-01  OCR 2            视觉因果流，编码器学会"按阅读顺序"排序
2026-04  V4   ★           CSA/HCA 压序列 + mHC 稳残差 + Muon；1M 上下文
2026-09  V4.1-Flash ★     CED 压层数 + CSA2 跨层复用 + FP4 KV
```

三个技术族贯穿始终，各自独立演化：

| 技术族 | 起点 | 演化路径 |
|---|---|---|
| **注意力 / KV** | V2 的 MLA（压 entry 大小） | → V3.2 的 DSA（压每 query 看的条数）→ V4 的 CSA/HCA（压序列长度）→ V4.1 的 CSA2（压层数）+ FP4（压每字节） |
| **MoE** | V2 的 DeepSeekMoE（2 shared + 160 routed） | → V3 的 1 + 256 / Sigmoid / 无辅助损失 → V4 的 1 + 256 或 384 / √Softplus / Hash routing 前几层 |
| **RL 后训练** | V3 之后 Math 的 GRPO | → R1 的纯规则奖励 → V3.2 的四根稳定栓 → V4 的专家分训 + OPD → V4.1 的标量推理力度 |

## 关键概念索引

按"想查某个机制在哪一篇"排列。

| 概念 | 首次出现 | 后续演进 |
|---|---|---|
| Scaling law（`M_opt`、`D_opt`） | [01](01.%20DeepSeek%20LLM：从零训练%2067B.md) | — |
| FIM（PSM / SPM） | [02](02.%20DeepSeek-Coder.md) | 06（仅 Lite 版做 FIM） |
| GRPO | [03](03.%20DeepSeekMath.md) | 07、10、12、14、15 |
| 统一 RL 范式（SFT/RFT/DPO/PPO/GRPO） | [03](03.%20DeepSeekMath.md) | — |
| **MLA** | [05](05.%20DeepSeek-V2.md) | 08、09、14（V4 改为 shared KV MQA + 分组输出投影） |
| DeepSeekMoE 三重均衡 | [05](05.%20DeepSeek-V2.md) | 09（改为无辅助损失）、14（√Softplus + Hash routing） |
| YaRN 长上下文扩展 | [05](05.%20DeepSeek-V2.md) | 09 |
| Dynamic Tiling | [08](08.%20DeepSeek-VL2.md) | — |
| MTP | [09](09.%20DeepSeek-V3.md) | 14（不变）、15（改为 DSpark） |
| FP8 混合精度训练 | [09](09.%20DeepSeek-V3.md) | 14（QAT 上 FP4）、15（FP4 main KV） |
| DualPipe | [09](09.%20DeepSeek-V3.md) | 14（为 mHC 改造 1F1B） |
| 纯规则奖励 RL / aha moment | [10](10.%20DeepSeek-R1.md) | 12（规模化稳定化） |
| 光学上下文压缩 | [11](11.%20DeepSeek-OCR.md) | 13（DeepEncoder V2） |
| **DSA**（lightning indexer + top-k） | [12](12.%20DeepSeek-V3.2.md) | 14（CSA 里的 indexer）、15（分层索引器） |
| Causal flow query | [13](13.%20DeepSeek-OCR%202.md) | — |
| **mHC**（双随机矩阵约束） | [14](14.%20DeepSeek-V4.md) | 15（Single-Pass mHC + Mega-mHC kernel） |
| **CSA / HCA** | [14](14.%20DeepSeek-V4.md) | 15（CSA2 去重叠 + 跨层复用） |
| Muon 优化器 | [14](14.%20DeepSeek-V4.md) | 15（head-wise Muon + Sinkhorn 平衡更新） |
| Anticipatory Routing / SwiGLU Clamping | [14](14.%20DeepSeek-V4.md) | 15（继续用） |
| OPD（on-policy distillation） | [14](14.%20DeepSeek-V4.md) | 15（合并多教师 → 不动算法） |
| **CED**（Causal Encoder-Decoder） | [15](15.%20DeepSeek-V4.1-Flash.md) | — |
| SWA Bounded Replay | [15](15.%20DeepSeek-V4.1-Flash.md) | — |
| Engram / DSpark | [15](15.%20DeepSeek-V4.1-Flash.md) | — |
| 标量推理力度 $b$（1–100） | [15](15.%20DeepSeek-V4.1-Flash.md) | — |

## 本目录结构

```text
DeepSeek笔记/
├── README.md              本文件
├── 01. … 15. *.md         15 篇模型笔记
├── images/                从论文 PDF 原位渲染裁出的图（45 张），命名 <model>-figN-<语义>.png
├── _raw/                  每篇报告的抽取产物
│   └── <slug>/
│       ├── text.md        逐页全文（<<<PAGE n>>> 分隔）
│       ├── captions.txt   图注索引（p<页> + 图号 + 图注首行）
│       └── figs/          自动抽取的图形块（p<页>_<序号>.png）
└── _tools/
    └── _extract.py         PDF → text.md / captions.txt / figs/*.png
```

### 复现抽取

```bash
python _tools/_extract.py "../大模型技术报告/DeepSeek/DeepSeek-V4.pdf" DeepSeek-V4
```

`_extract.py` 的三件事：

1. 逐页取文本，写入 `text.md`；
2. 用 `page.get_image_info()` + `page.get_drawings()` 收集图像与矢量块，**按矩形间隙聚类合并**（同一张图常被拆成多个子元素），再过滤过小/过扁/整页背景块；
3. 用 2× 矩阵渲染每个簇区域到 `figs/`。

> ⚠️ 自动抽取**会漏图**。典型情况：V3 的专家负载图（Figure 9）没能自动抽成独立簇，需要按页手工渲染指定矩形区域。做法见 `14. DeepSeek-V4.md` 里引用的图源，以及第 09 篇的补图说明。

## 怎么读

- **想看整体脉络**：按 01 → 15 顺序读，每篇的"速览"足够抓住增量。
- **只关心某一代**：直接进对应篇，`0. 本篇速览` + `小结与易错点` 两头读。
- **只关心某个机制**（比如 MLA 到底怎么省 KV）：走上面"关键概念索引"，从首次出现的篇进去，再顺着"后续演进"列往下读。
- **V4 / V4.1 篇幅明显更长**（731 / 751 行），因为这两篇的架构组件多且互相耦合（注意力、残差、优化器、系统基础设施都要讲），并且带完整的数据表。
