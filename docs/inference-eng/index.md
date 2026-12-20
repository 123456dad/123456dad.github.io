# 《Inference Engineering》笔记

Philip Kiely 著，Baseten Books（2026 年第一版），259 页。全书面向的是一句朴素的话：

> **把生成式 AI 模型跑得更快、更便宜、更可靠。**

这套笔记按原书章节拆成 8 篇，每篇一个 `.md`。所有"实测数字"都沿用原书，必要的算术核对在文中给出。

---

## 为什么写这套笔记

原书的骨架并不复杂——**运行时 / 基础设施 / 工具链**三层，加上一个"先定义好"的前置条件。但它把大量**具体数字**散落在各章：H100 的 ops:byte 是 295、一张高清图约 1000 个 visual token、blue-green 要双倍卡、跨一个时区 5 ms……

**这些数字单看都好记，放在一起才构成判断力。** 混着记，配置就会配错，而且错得很安静——比如给一个带宽受限的 decode 任务换更快的卡，或者给一个纯 embedding 服务上 PD 分离，都不会报错，只会白花钱。

所以这套笔记每篇都做三件事：**先把概念放回它该在的层级，再给一条可手算的判据，最后落到"什么时候它有用、什么时候它没用"。**

贯穿全书的三个反复出现的判断，值得先记住：

| 判断 | 出现的地方 |
|---|---|
| **约束越多，性能越好** | PD 分离（把引擎约束成只做一件事）、编译型引擎（绑定硬件换速度） |
| **流量越大，能用的技术越多** | 并行、KV 感知路由、动态分离，都要"大量 GPU 服务同一模型"才成立 |
| **贵的东西保原精度，便宜的才压** | 视频量化的首尾层/前几步、图像的 guidance、KV 量化的 softmax |

---

## 目录

| # | 文件 | 对应章节 | 主题 | 一句话结论 |
|---|---|---|---|---|
| 00 | [00. 推理的三层栈](00.%20推理的三层栈.md) | Chapter 0 | 全景 | 运行时治单实例、基础设施治规模、工具链治抽象；**三者错位就是浪费** |
| 01 | [01. 前置条件：先定义"好"](01.%20前置条件：先定义“好”.md) | Chapter 1 | 指标 | **先说清"快"是哪个指标，再优化**；TTFT 与 TPS 治的是两拨人 |
| 02 | [02. 模型与瓶颈判据](02.%20模型与瓶颈判据.md) | Chapter 2 | 架构与 roofline | **prefill 算力受限、decode 带宽受限**；用 ops:byte 判断该算还是该搬 |
| 03 | [03. 硬件：算力、带宽与拓扑](03.%20硬件：算力、带宽与拓扑.md) | Chapter 3 | GPU 与网络 | **显存定装得下，带宽定 decode 快不快，互连定能不能跨卡** |
| 04 | [04. 软件栈：从 CUDA 到 Dynamo](04.%20软件栈：从%20CUDA%20到%20Dynamo.md) | Chapter 4 | 软件层 | **别在错的层优化**；三引擎选型 + benchmark 的四个失真源 |
| 05 | [05. 五大技术：量化、投机、缓存、并行、分离](05.%20五大技术：量化、投机、缓存、并行、分离.md) | Chapter 5 | 技术核心 | 五技术各治一个瓶颈；**只有量化有质量风险**，且会互相打架 |
| 06 | [06. 多模态：LLM 之外的五条路](06.%20多模态：LLM%20之外的五条路.md) | Chapter 6 | 六种模态 | **换模态先换指标**；图像/视频是算力受限，和 LLM 正好相反 |
| 07 | [07. 生产：从容器到客户端](07.%20生产：从容器到客户端.md) | Chapter 7 | 基础设施 | **再快的单实例也会被流量压垮**；瓶颈换成编排、供给、路由、成本 |

两篇附录（A 术语表、B 推荐阅读）的内容已就地融入各篇与下面的速查表。

---

## 按目的选阅读路径

### 路径一：只想把这周的服务调快一点（≈ 3 小时）

```text
01（定义指标）→ 02（判瓶颈）→ 05（上技术）→ 04 §benchmark（验证）
```

要点：**先别改配置**，先用 01 的分位指标和 02 的 ops:byte 判定"到底卡在哪"。绝大多数"慢"都是**被判错了病**。

### 路径二：要选卡、要算显存账（≈ 2 小时）

```text
03（硬件表）→ 05 §4（显存账算例）→ 05 §6（并行选型）→ 06 §8（跨模态对照）
```

要点：03 结尾的**各卡 ops:byte 速查表**是全套笔记里最实用的一张表；05 的 DeepSeek-V3 显存账演示了"**装得下 ≠ 能服务**"。

### 路径三：要上线、要接流量（≈ 3 小时）

```text
07（全篇）→ 01 §分位（定 SLA）→ 06 §4/§5（若含语音）
```

要点：07 的三条最容易漏的：**冷启动四段要分开优化**、**扩容后要让队列看见新副本**、**多阶段管道必须在同一集群**。

### 路径四：要做图像/视频生成（≈ 2 小时）

```text
06 §6–§7 → 02 §roofline（理解为什么是算力受限）→ 03（Blackwell 那几行）
```

要点：图像/视频的"延迟-吞吐滑杆"是**步数**而不是 batch；视频干脆**没有 batch**。

### 路径五：通读（≈ 一天）

按 00 → 07 顺序。每篇的「## 0. 本章速览」可以当摘要先扫一遍，再回头读细节。

---

## 一页术语表

### 三层与总体

| 术语 | 一句话 |
|---|---|
| **Runtime** | 单实例上一个模型怎么跑快（引擎、kernel、batch） |
| **Infrastructure** | 跨集群、跨区域、跨云怎么扩（容器、autoscaling、路由、采购） |
| **Tooling** | 站在哪一层做优化（CUDA / PyTorch / 引擎 / 编排）；**抽象层级有甜点** |
| **AI-native application** | 核心体验依赖生成式模型的产品；**推理选择是应用约束的下游** |

### 指标

| 术语 | 一句话 |
|---|---|
| **TTFT** | Time To First Token，**决定"感觉快不快"** |
| **TPS / ITL** | Tokens Per Second / Inter-Token Latency，**决定"读起来顺不顺"** |
| **Perceived TPS** | 用户实际感知的 TPS，已扣除网络与调度抖动 |
| **P50 / P90 / P99** | 分位延迟；**P99 才是"用户会不会骂人"** |
| **TTFB（TTS）** | 语音版 TTFT；**80～100 TPS 即实时，再高无益** |
| **RTF（ASR）** | Real-Time Factor = 音频时长 ÷ 处理时长，越大越快（优化后可达 1000×） |
| **RTF（ASR 反面）** | 注意：业界也有人用"处理时长 ÷ 音频时长"，读论文时要看定义 |

### 瓶颈判据

| 术语 | 一句话 |
|---|---|
| **Roofline** | 用"算力上限"与"带宽上限"两条线夹出性能天花板 |
| **算术强度（AI）** | 每搬一字节能算多少次运算 |
| **ops:byte** | GPU 自身的"算力 ÷ 带宽"比值；**AI > ops:byte → 算力受限，反之带宽受限** |
| **Compute-bound** | 算力受限：**LLM prefill**、图像/视频生成 |
| **Memory-bound** | 带宽受限：**LLM decode** |
| **Chunked prefill** | 把长输入切块，让 prefill 与 decode 交错，避免一条长序列霸占资源 |

### 生成范式

| 术语 | 一句话 |
|---|---|
| **Autoregressive** | 逐 token 生成；分 **prefill**（处理输入）与 **decode**（生成输出）两相 |
| **Iterative denoising** | 从噪声逐步精修；**步数就是延迟** |
| **CLM** | Causal Language Model，decode-only transformer |
| **MoE** | 混合专家；**总参数大、每 token 激活的参数小**（显存按总量算，算力按激活算） |
| **Activation function** | 线性层之间的非线性函数，防止多层塌缩成一个 matmul |

### 五大技术

| 术语 | 一句话 |
|---|---|
| **Quantization** | 降精度；收益来自**搬得更少**和/或**算得更快**；**唯一有质量风险的技术** |
| **Dynamic range vs granularity** | 动态范围靠**指数位**；粒度指"多少个值共用一个 scale" |
| **MXFP8 / MXFP4** | microscaling 格式，**每 32 个值一个 scale** |
| **NVFP4** | **每 16 个值一个 scale + 一个 32-bit 全局 scale** |
| **Weights-only quantization** | 只压权重，KV/attention 保原精度；**最保守、质量最好、收益最小** |
| **Speculative decoding** | 小模型草稿 + 大模型验证；**只降 ITL，不降 TTFT** |
| **Acceptance rate（α）** | 草稿被接受的比例；**比草稿长度 γ 更决定加速比** |
| **Medusa / EAGLE** | 两种免独立草稿模型的投机实现；EAGLE 在 VLM 上也适用 |
| **Prefix caching** | 复用相同前缀的 KV；**断在第一个不重复 token** |
| **KV cache** | 已生成 token 的 K/V，**decode 时反复读它，是带宽瓶颈的根源** |
| **PagedAttention** | 把 KV 按页管理（vLLM 的起点），消除显存碎片 |
| **TP（Tensor Parallelism）** | 层内切矩阵；**每层 all-reduce，不能跨节点** |
| **EP（Expert Parallelism）** | MoE 专家分散；**只传 token，可跨节点** |
| **PP（Pipeline Parallelism）** | 按层分段；**只做多节点兜底，有步进延迟** |
| **CP（Context Parallelism）** | **复制权重、切 attention 上下文**（ring attention）；视频模型的主力 |
| **Disaggregation（PD 分离）** | prefill 与 decode 分到不同引擎；记法 **xPyD** |
| **Chunked / Continuous / In-flight batching** | 见下"生产"节 |

### 多模态

| 术语 | 一句话 |
|---|---|
| **VLM** | 图像/视频 + 文本进、文本出；= 视觉编码器 + LLM |
| **Visual token** | 图像 patch 编码后的 token；**一张高清图 ≈ 1000 个** |
| **Omni model** | 多模态进、多模态出；**领域内往往不如专项小模型** |
| **Embedding** | 变长输入 → 定长向量；**跨模型不可比** |
| **Matryoshka** | 同一模型可截出更短向量而少丢信息 |
| **BERT-style** | encoder-only，<1B；**LLM-style** ≤8B，能力更强 |
| **ASR** | 音频 → 文本（Whisper，最大 1.55B，enc-dec） |
| **VAD** | 语音活动检测，**给流式 ASR/TTS 切块** |
| **Diarization** | 说话人分离；**靠的是经典 ML 管道，至少慢 2 倍** |
| **TTS** | 文本 → 语音；现代 TTS 是**微调过的 LLM** + 音频解码器 |
| **Speech-to-speech** | 音频进音频出；**目前级联仍是正解** |
| **Classifier-free guidance** | 每步跑 2 次（有/无条件）；guidance=0 时有条件那次可省 |
| **VAE** | latent ↔ 像素空间的编解码器；视频里解码占 3～5% |
| **SageAttention** | 8-bit attention kernel，面向视频生成的高质量低精度 attention |

### 生产

| 术语 | 一句话 |
|---|---|
| **Cold start** | 从 0 到第一个成功响应；四段：**采购 / 镜像 / 权重 / 引擎** |
| **Autoscaling** | 按 utilization（滞后）与 traffic（可预判）调副本数 |
| **Concurrency target** | 每副本并发目标；**必须等于副本侧的 batch size** |
| **Continuous / in-flight batching** | token 级换入换出，槽位一空即补 |
| **Router vs Load balancer** | **"该去哪"vs"能去哪"**；前者可用 KV/LoRA 信息 |
| **Scale to zero** | 无流量缩到 0；**前提是冷启动快 + 队列健壮** |
| **Bin packing（多云）** | 把跨云异构算力池当成**一个可调度资源** |
| **Control plane / Workload plane** | 决策层 / 干活层；**故障域隔离** |
| **Active-active / Active-passive** | 同时服务 / 热备切流 |
| **Canary deployment** | 小比例流量试新部署，逐步放大 |
| **TCO** | 总拥有成本；**GPU 账单 + 工程时间** |
| **WebSocket / gRPC** | 双向流；**前者适合无 schema 的音频，后者带 schema 校验、稍慢** |

---

## 公式与判据速查

### 1. 判瓶颈

$$\text{GPU 的 ops:byte}=\frac{\text{峰值算力 (FLOPS)}}{\text{显存带宽 (B/s)}},\quad \text{算法的算术强度 AI}=\frac{\text{总运算次数}}{\text{总搬运字节数}}$$

$\text{AI}>\text{ops:byte}\ \to$ 算力受限（该提升 FLOPs / 降精度 / 融合 kernel）；$\text{AI}<\text{ops:byte}\ \to$ 带宽受限（该减少搬运 / 量化 / 缓存复用）。

**H100 FP16**：`989 TFLOPS ÷ 3.35 TB/s ≈ 295`
**标准 attention**（N=4096, d=128, FP16）：`AI ≈ 62 < 295` → **带宽受限**

### 2. ops:byte 速查（FP8 dense）

| GPU | FP8 dense | 带宽 | 显存 | **ops:byte** |
|---|---|---|---|---|
| H100 | 1,979 TFLOPS | 3.35 TB/s | 80 GB | **591** |
| H200 | 1,979 | 4.8 | 141 GB | **412** |
| B200 | ~5 P | 8.0 | 192 GB | **625** |
| B300 | ~5 P | 8.0 | 288 GB | **625** |
| L4 | 242 | 0.3 | 24 GB | **807** |
| L40 | 362 | 0.864 | 48 GB | **419** |

> 用法：拿你要跑的 kernel 的 AI 去比。**AI 明显小于表里的数 → 别指望换更快的卡能救你，该减搬运。**
>
> 两个反直觉读法：**B 卡带宽翻倍但算力也翻倍，ops:byte 几乎没变（591 → 625）**——所以换 B200 不会让带宽受限的 decode 自动变好，它给的是"同样受限下更大的绝对带宽"。**L4 的 ops:byte 最高**，但那只是因为它算力/带宽的比例高，不代表它快。

### 3. KV cache 每 token

$$\text{KV/token}=2\times n_{\text{layers}}\times n_{\text{kv\_heads}}\times d_{\text{head}}\times\text{每数值字节数}$$

其中系数 $2$ 是 K 和 V 各一份，FP16 时每数值字节数为 $2$。

这是**从架构推出来**的算式，不是原书给的表。它的用处是：看到一个陌生模型的 config，能在一分钟内估出"1 万 token 上下文要吃掉多少显存"。

例：Llama-3-70B，$n_{\text{layers}}=80$，$n_{\text{kv\_heads}}=8$（GQA），$d_{\text{head}}=128$，FP16：

$$2\times 80\times 8\times 128\times 2=327{,}680\ \text{字节}\approx 320\ \text{KiB/token}$$

$32\text{K}$ 上下文的单条请求：$320\ \text{KiB}\times 32{,}768\approx 10\ \text{GB}$。

> ⚠️ **GQA / MLA 会大幅改变这个数**。Llama-3-70B 用 GQA（8 个 KV 头而非 64 个），DeepSeek-V3 用 MLA（把 KV 压成低秩潜变量），所以两者的 KV 都远小于"按注意力头数直算"的结果。**65B 的老式 MHA 模型（64 个 KV 头）每 token 要 2.5 MB**——是 GQA 版的 8 倍。

### 4. 显存账

$$\begin{aligned}
\text{模型权重}&=\text{参数量}\times\text{每参数字节数}\quad(\text{FP8}\ \approx 1\ \text{GB/B 参数}) \\
\text{KV cache}&=\text{KV/token}\times\text{总 token 数}\quad(\text{并发数}\times\text{上下文长度}) \\
\text{总需求}&=\text{权重}+\text{KV}+\text{激活}+\text{框架开销}\ \to\ \text{向上取整到可用的实例规格}
\end{aligned}$$

**原书给的两个必记数字**：

- **FP8 下 1 B 参数 ≈ 1 GB VRAM**；671 B 的 DeepSeek-V3.1 **单张 B200（192 GB）直接 OOM**。
- **KV 通常吃掉"权重之后剩余显存"的 80% 以上**——所以"刚好装下权重"等于"没法服务"。

原书的算例（4×B200 = 720 GB）：装下 671 GB 权重后**几乎没剩**，因此**八卡整节点**才是服务 DeepSeek 这类模型的起点。

> 📌 **KV cache 分配的百分比是"权重之后剩余"的百分比，不是总显存的。** B200 用 100 GB 放权重和 buffer，剩下的 80% 就只按那 92 GB 算，不是按 192 GB 算。

### 5. 投机解码加速比

$$\begin{aligned}
\mathbb{E}[\text{每轮产出}]&=\sum_{i=1}^{\gamma}\alpha^{i}+\alpha^{\gamma} \\
\mathbb{E}[\text{每轮成本}]&=1+\gamma\cdot c \\
\text{加速比}&=\frac{\mathbb{E}[\text{每轮产出}]}{\mathbb{E}[\text{每轮成本}]}
\end{aligned}$$

其中 $\mathbb{E}[\text{每轮产出}]$ 是 $\gamma$ 个草稿中期望接受的个数加上主模型的 $1$ 个补充；$\mathbb{E}[\text{每轮成本}]$ 是主模型 $1$ 次前向加上 $\gamma$ 个草稿（$c$ 为草稿相对成本）。

| γ | α | 加速比（c=0.05） |
|---|---|---|
| 4 | 0.8 | **2.31×** |
| 8 | 0.8 | **2.50×** |
| 8 | 0.9 | **3.09×** |

> 读法：**α 从 0.8 提到 0.9，收益大于 γ 从 4 加到 8。** 先想办法提高接受率。
>
> ⚠️ 这是本笔记的**简化模型**（各位置接受率独立同分布）。原书只给三个定性要素——草稿成本、草稿长度、接受率——以及"接受率前段高、越往后越不可靠"的观察。表里的数**只用于比较趋势，不能当预测值**。

### 6. 模态的 token 量

$$\begin{aligned}
1\ \text{张高清图}&\approx 1{,}000\ \text{visual token} \\
1\ \text{秒电影级视频}&=24\ \text{帧}\ \to\ \approx 24{,}000\ \text{token} \\
4\ \text{秒}&\approx 96{,}000\ \text{token}\approx 10\ \text{万}\quad(\text{实际必须下采样})
\end{aligned}$$

### 7. 图像生成的前向次数

$$\begin{aligned}
\text{一次生成}&=\text{步数}\times 2\quad(\text{有/无 guidance 各一次}) \\
50\ \text{步}&=100\ \text{次前向} \\
\text{后 20 步关 guidance}&=30\times 2+20\times 1=80\ \text{次}
\end{aligned}$$

省 $20\%$，质量通常无感。

### 8. 生产的关键数字

| 判据 | 数字 |
|---|---|
| TLS 握手占 300 ms SLA | **≈ 10%**（约 30 ms） |
| 每跨一个时区 | **≈ 5 ms**（纽约→旧金山单向 15 ms） |
| 集群内 vs 跨集群传消息 | 10 ms vs 50 ms；**5 步 × 40 ms = 1 s SLA 的 20%** |
| GPU 故障率 | **1 次 / 50,000 GPU-hours**（Llama 3 实测） |
| 一个 8 卡节点跑一年 | **70,000 GPU-hours** → **必然遭遇故障** |
| 冷启动四段 | GPU 采购 / 镜像加载 / 权重加载 / 引擎启动 |
| 音频解码器动态批超时 | **15 ms** |
| ASR 实时目标 | **200 ms** 单块往返 |
| TTS 实时门槛 | **80～100 TPS** |
| Diarization 开销 | **≈ 转写的 2 倍** |
| 视频 attention 占比 | **70～80%** |
| 视频缓存复用提速 | **30～40%** |
| Embedding 量化验收 | **cosine ≥ 0.99** |

---

## 五个最容易踩的坑

1. **把 TTFT 当成唯一指标**。TTFT 好、TPS 差，用户会觉得"开头秒回然后卡顿得很烦"。
2. **以为精度减半就性能翻倍**。实际约 **30～50%**，因为 kernel 效率、非权重部分、访存模式都不跟着减。
3. **显存账只算权重**。4×B200 能"装下" DeepSeek-V3，但剩下的 49 GB 不够 KV → **装得下 ≠ 能服务**。
4. **在多阶段管道上跨集群部署**。10 ms 与 50 ms 的差，5 步就是 1 秒 SLA 的 20%，而且一分钱没花在算力上。
5. **用 blue-green 做推理发布**。它要求双倍 GPU；推理场景用 **canary**，靠 autoscaling 让旧部署缩容腾卡。

---

## 主要来源

- **原书**：Philip Kiely, *Inference Engineering*, Baseten Books, 2026（259 页）
- 书中引用的关键论文（原书附录 B，按主题）：
  - **架构**：Attention is All You Need (Vaswani, 2017)、DiT (Peebles & Xie, 2022)、DDPM (Ho, 2020)、FlashAttention 1/2/3、BERT (Devlin, 2019)
  - **推理优化**：PagedAttention (Kwon, 2023)、Speculative Decoding (Leviathan, 2022)、Medusa、EAGLE 1/2/3、Lookahead Decoding、GPTQ、AWQ、LLM.int8()、SmoothQuant、SageAttention、Ring Attention (Lin, 2023)、TeaCache、CacheBlend、"Beyond the Buzz: A Pragmatic Take on Inference Disaggregation" (Mitra, 2025)
  - **GPU 基础设施**：NVIDIA H100 / Blackwell 架构白皮书、NVLink/NVSwitch、InfiniBand、Grace Hopper、*Programming Massively Parallel Processors*、SemiAnalysis
  - **评测**：MMLU、HumanEval、SWE-Bench、MTEB、ARC-AGI、Humanity's Last Exam、GSM8K
- **作者推荐的下一本书**（附录 B）：
  - Chip Huyen, *AI Engineering*（O'Reilly, 2025）— AI 工程全貌
  - Sebastian Raschka, *Build a Large Language Model (From Scratch)*（Manning, 2024）— LLM 架构细节
  - Chris Fregly, *AI Systems Performance Engineering*（O'Reilly, 2025）— 性能工程

---

## 说明

- 笔记中的地址、尺寸、耗时全部沿用原书数据；凡本笔记自行核算的，直接给出算式。
- 原书成书于 2025 年末，硬件与软件迭代极快：**具体型号与版本号会过时，但判据（ops:byte、四段冷启动、三个 PD 门槛）不会**。读的时候优先记判据。
- 书末第 7.6 节是 Baseten 的产品介绍，本笔记未收录其营销内容，只保留了从全书提炼出的工程原则。
- 引用原书图表的重画版为 ASCII 或表格，未使用原始位图。
