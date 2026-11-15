# RDMA杂谈 · 复习版笔记

知乎专栏 [RDMA杂谈](https://zhuanlan.zhihu.com/c_1231181516811390976)（作者 [Savir](https://www.zhihu.com/people/saviour-li)）的**精简复习整理**。

> 按**知识点**重新归类：把专栏中属于同一主题的文章合并成一个文件，语言精简、面向复习，每篇附「**一页速览**」表格与「**易混淆点自查**」清单。
> 原逐篇笔记见 [../RDMA杂谈笔记/](../rdma/index.md)。

---

## 文件总览

| 文件 | 覆盖知识点 | 对应原文 |
|---|---|---|
| [01. RDMA基础概念](01.%20RDMA基础概念.md) | RDMA 是什么、与传统以太网通信对比、基本元素、操作类型、服务类型 | 1、2、3、4、5 |
| [02. 内存与地址管理（MR与MW）](02.%20内存与地址管理（MR与MW）.md) | 内存地址基础知识、Memory Region、Memory Window、用户态 MR Buffer | 21、6、14、25 |
| [03. 核心资源对象（PD-AH-QP-CQ-SRQ）](03.%20核心资源对象（PD-AH-QP-CQ-SRQ）.md) | Protection Domain、Address Handle、Queue Pair、Completion Queue、Shared Receive Queue、Queue Buffer | 7、8、9、10、11、24 |
| [04. Verbs接口与软硬交互](04.%20Verbs接口与软硬交互.md) | Verbs 接口、用户态与内核态交互、Pyverbs | 12、13、20 |
| [05. QP建链（Socket与CM）](05.%20QP建链（Socket与CM）.md) | 基于 Socket API 建链、基于 CM API 建链 | 22、23 |
| [06. RoCE与iWARP协议栈](06.%20RoCE与iWARP协议栈.md) | RoCE & Soft-RoCE、DDP、RDMAP、MPA、iWARP & Soft-iWARP | 15、16、17、18、19 |

---

## 使用建议

1. **先看每篇的「0. 一页速览」**建立全局框架，再逐节精读。
2. **结尾的「易混淆点自查」**用于考前快速回忆，逐条自问自答。
3. 需要原文细节（实验步骤、抓包截图说明）时，回到 [../RDMA杂谈笔记/](../rdma/index.md) 对应单篇。
