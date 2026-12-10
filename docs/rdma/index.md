# RDMA杂谈 · 阅读笔记

知乎专栏 [RDMA杂谈](https://zhuanlan.zhihu.com/c_1231181516811390976) 全文整理，作者 [Savir](https://www.zhihu.com/people/saviour-li)，共 26 篇。

> 撰写本专栏的目的是分享自己工作和学习过程中对RDMA技术的感悟。相信很多人跟我一样在阅读学院派的技术书籍或者文章时会感到枯燥甚至头疼，所以本专栏致力于由浅入深，从标准协议、软件、硬件等多个角度，用不那么刻板的语言和方式来讲解RDMA，让大家了解这项技术。

---

## 目录


- [0. 《RDMA杂谈》专栏索引](0.%20《RDMA杂谈》专栏索引.md)
- [1. RDMA概述](1.%20RDMA概述.md)
- [2. 比较基于传统以太网与RDMA技术的通信](2.%20比较基于传统以太网与RDMA技术的通信.md)
- [3. RDMA基本元素](3.%20RDMA基本元素.md)
- [4. RDMA操作类型](4.%20RDMA操作类型.md)
- [5. RDMA基本服务类型](5.%20RDMA基本服务类型.md)
- [6. RDMA之Memory Region](6.%20RDMA之Memory%20Region.md)
- [7. RDMA之Protection Domain](7.%20RDMA之Protection%20Domain.md)
- [8. RDMA之Address Handle](8.%20RDMA之Address%20Handle.md)
- [9. RDMA之Queue Pair](9.%20RDMA之Queue%20Pair.md)
- [10. RDMA之Completion Queue](10.%20RDMA之Completion%20Queue.md)
- [11. RDMA之Shared Receive Queue](11.%20RDMA之Shared%20Receive%20Queue.md)
- [12. RDMA之Verbs](12.%20RDMA之Verbs.md)
- [13. RDMA之用户态与内核态交互](13.%20RDMA之用户态与内核态交互.md)
- [14. RDMA之Memory Window](14.%20RDMA之Memory%20Window.md)
- [15. RDMA之RoCE & Soft-RoCE](15.%20RDMA之RoCE%20&%20Soft-RoCE.md)
- [16. RDMA之DDP(Direct Data Placement)](16.%20RDMA之DDP%28Direct%20Data%20Placement%29.md)
- [17. RDMA之RDMAP(Remote Direct Memory Access Protocol)](17.%20RDMA之RDMAP%28Remote%20Direct%20Memory%20Access%20Protocol%29.md)
- [18. RDMA之MPA(Marker PDU Aligned framing)](18.%20RDMA之MPA%28Marker%20PDU%20Aligned%20framing%29.md)
- [19. RDMA之iWARP & Soft-iWARP](19.%20RDMA之iWARP%20&%20Soft-iWARP.md)
- [20. RDMA之Pyverbs(Python Verbs)](20.%20RDMA之Pyverbs%28Python%20Verbs%29.md)
- [21. RDMA之内存地址基础知识](21.%20RDMA之内存地址基础知识.md)
- [22. RDMA之基于Socket API的QP间建链](22.%20RDMA之基于Socket%20API的QP间建链.md)
- [23. RDMA之基于CM API的QP间建链](23.%20RDMA之基于CM%20API的QP间建链.md)
- [24. RDMA之Queue Buffer](24.%20RDMA之Queue%20Buffer.md)
- [25. RDMA之用户态MR Buffer](25.%20RDMA之用户态MR%20Buffer.md)

---

另有合并版：[《RDMA杂谈》全文笔记.md](RDMA杂谈（全文笔记）.md)
