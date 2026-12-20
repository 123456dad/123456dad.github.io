# 附录A · 逻辑设计基础

> 来源：Patterson & Hennessy 附录A《逻辑设计基础》，印刷页 402–459（PDF 索引 424–481）；主题：从布尔代数与门电路出发，讲清组合逻辑块、Verilog 建模、ALU 构造与超前进位加法器，为理解全书数据通路打底。本片段覆盖印刷页 402–430。

## 0. 本章速览

- 数字电路只认高/低两个电压，对应逻辑 1/0；信号为 1 称"有效 asserted"，为 0 称"无效 deasserted"。
- 逻辑分两大类：**组合逻辑 combinational logic** 的输出只由当前输入决定；**时序逻辑 sequential logic** 的输出还取决于存储的状态。
- 同一逻辑函数可用真值表、布尔方程、门电路三种等价方式描述；化简的两大武器是布尔代数/德摩根定律和**无关项 don't care**。
- 译码器、多选择器、PLA、ROM 是标准积木，可按位"阶梯状"重复连接成 64 位宽的数据通路。
- Verilog 用 `assign`（连续赋值）和 `always` 块描述组合逻辑；敏感列表不全或赋值分支不全会综合出意外锁存器，是最常见的坑。
- ALU 用与/或/加法器加多级多选择器搭成；行波进位加法器太慢，超前进位用生成/传播信号并行预测进位，把延迟从线性降到对数级。

## 1. 数字抽象、真值表与布尔代数

### 1.1 从电压到逻辑值

现代数字元件只在两个电压水平上运行：高电压代表逻辑 1（真），低电压代表逻辑 0（假），中间过渡值一律视为数字量处理。因此讨论时不关心电压的具体数值，只谈"真/假""1/0"，称 1 为**有效 asserted**、0 为**无效 deasserted**，二者互补。

按逻辑块是否包含存储器分类：

| 类别 | 是否含存储 | 输出取决于 |
|------|-----------|-----------|
| 组合逻辑 combinational logic | 不含 | 仅当前输入 |
| 时序逻辑 sequential logic | 含 | 当前输入 + 存储的状态 |

> 📌 说明：本附录先聚焦组合逻辑，时序逻辑留到存储元件与有限状态机 FSM（finite state machine）部分展开。

### 1.2 真值表 truth table

组合逻辑块不含存储器，所以把**每个可能输入组合对应的输出**列全，就完整定义了该电路。n 个输入有 2ⁿ 个表项。

经典例题：三输入 A、B、C，三输出 D、E、F。定义 D = "有输入为真即真"，E = "恰好两个输入为真"，F = "三个都为真才真"。

```text
输入           输出
A  B  C  |  D  E  F
0  0  0  |  0  0  0
0  0  1  |  1  0  0
0  1  0  |  1  0  0
0  1  1  |  1  1  0
1  0  0  |  1  0  0
1  0  1  |  1  1  0
1  1  0  |  1  1  0
1  1  1  |  1  0  1
```

> 📌 说明：真值表能完整描述任意组合逻辑函数，但表项随输入数指数增长，难读。只想强调"输出为 1 的少数情况"时，可只列非零行的**简化真值表**。

### 1.3 布尔代数 Boolean algebra

布尔代数用方程描述逻辑函数，所有变量只取 0 或 1，三种基本运算：

或 OR：$A+B$ 任一为 1 则为 1（逻辑和）。

与 AND：$A\cdot B$ 两个都为 1 才为 1（逻辑积）。

非 NOT：$\overline{A}$ 输入 0 出 1，输入 1 出 0（取反）。

常用定律（X' 表示 X 取反）：

恒等律：$A+0=A$，$A\cdot1=A$。

0/1 律：$A+1=1$，$A\cdot0=0$。

互补律：$A+\overline{A}=1$，$A\cdot\overline{A}=0$。

交换律：$A+B=B+A$，$A\cdot B=B\cdot A$。

结合律：$A+(B+C)=(A+B)+C$，$A\cdot(B\cdot C)=(A\cdot B)\cdot C$。

分配律：$A\cdot(B+C)=A\cdot B+A\cdot C$，$A+(B\cdot C)=(A+B)\cdot(A+C)$。

德摩根：$\overline{A+B}=\overline{A}\cdot\overline{B}$，$\overline{A\cdot B}=\overline{A}+\overline{B}$。

> ⚠️ 德摩根定律是化简和门电路转换的核心："和的取反 = 取反后相乘，积的取反 = 取反后相加"。

把例题写成方程：D = A + B + C，F = A·B·C。E 稍复杂，两种等价写法：

$$E=(A\cdot B+A\cdot C+B\cdot C)\cdot(\overline{A}+\overline{B}+\overline{C})\qquad \text{“至少两个为真”且“非三个全真”}$$

$$E=A\cdot B\cdot\overline{C}+A\cdot\overline{B}\cdot C+\overline{A}\cdot B\cdot C\qquad \text{“恰好两个为真”的乘积项之和}$$

对应的 Verilog（赋值语句描述组合逻辑，A.4 详述）：

```verilog
assign E = (A & (B ^ C)) | (B & C & ~A);
assign D = A | B | C;
assign F = A & B & C;
```

## 2. 门 gate 电路

### 2.1 基本门

逻辑块由实现基本逻辑功能的门构成：与门实现"与"、或门实现"或"、非门（反相器）实现"非"。与门、或门都可有多个输入；非门只有一个输入。

![与门、或门、非门的标准符号（原书图 A-2-1）](images/appA-01-gates.png)

```text
与门 AND： 两个（或多个）输入 -> 一个输出，全 1 才出 1
或门 OR：  两个（或多个）输入 -> 一个输出，有 1 即出 1
非门 NOT： 单个输入 -> 一个输出，取反
```

实际画图时通常不单独画反相器，而是在门的输入或输出端加一个小圆圈"**气泡 bubble**"，表示该线逻辑值取反。例如函数 Ā + B̄ 可画成"或与门"，把非号直接做成输入气泡。

### 2.2 万能门

- **或非门 NOR** = 或门输出取反；**与非门 NAND** = 与门输出取反。
- NAND 与 NOR 都是**万能门 universal gate**：任何逻辑函数都能只用其中一种门构造出来。

> 📌 说明：与、或、非三种门即可实现任意逻辑函数；用布尔代数（尤其德摩根定律）可把函数改写成只用 NAND 或只用 NOR 的形式。

## 3. 基本组合逻辑块

### 3.1 译码器 decoder

译码器有 n 个输入和 2ⁿ 个输出，每种输入组合恰好对应一个输出为 1。它把 n 位输入"翻译"成 2ⁿ 路独热信号。3 输入即 3-8 译码器：

```text
I2 I1 I0 | Out7 Out6 Out5 Out4 Out3 Out2 Out1 Out0
0  0  0  |  0    0    0    0    0    0    0    1
0  0  1  |  0    0    0    0    0    0    1    0
0  1  0  |  0    0    0    0    0    1    0    0
0  1  1  |  0    0    0    0    1    0    0    0
1  0  0  |  0    0    0    1    0    0    0    0
1  0  1  |  0    0    1    0    0    0    0    0
1  1  0  |  0    1    0    0    0    0    0    0
1  1  1  |  1    0    0    0    0    0    0    0
```

**编码器 encoder** 功能相反：2ⁿ 个输入、n 个输出，把独热信号编码回二进制。

### 3.2 多选择器 multiplexor (mux)

多选择器（selector 更贴切，因为输出是"从输入中挑一个"）有两个数据输入 A、B，一个**选择信号 control value** S，一个输出 C：S 为 1 选 A，为 0 选 B。逻辑方程：

$C=(A\cdot S)+(B\cdot\overline{S})$

n 个数据输入需要 ⌈log₂n⌉ 个选择信号。一个 n 选 1 多选择器由三部分构成：

1. 产生 n 个信号的译码器，每个信号对应一个输入；
2. n 个与门组成的阵列，每个与门把一路输入与译码器对应信号相与；
3. 一个大或门，把 n 路结果合并。

> ⚠️ 在 Verilog 中可用 `if` 表示多选择器，更大的用 `case` 更方便，但必须注意组合逻辑综合规则（见 7.2）：分支要写全、敏感列表要列全。

## 4. 两级逻辑、PLA 与 ROM

### 4.1 析取范式与合取范式

任何逻辑函数都能用与、或、非实现，且可规范成只有两级门电路（输入的非可用反相器产生）。

- **析取范式 sum of products (SOP)**：乘积项（与）的逻辑和（或）。
- **合取范式 product of sums (POS)**：和项（或）的逻辑积（与）。

> 📌 说明：SOP 像"把为真的情况逐个列出再相加"，POS 则"先各自放宽再相乘约束"。二者都由德摩根定律互相转换。

从真值表构造 SOP 的方法：输出为 1 的每个表项生成一个**乘积项/小项 minterm**，由全部输入（为 1 取原变量、为 0 取反变量）相与而成；把所有小项相加即得函数。例题中 D 在 001、010、100、111 四行输出为 1：

$001\rightarrow\overline{A}\cdot\overline{B}\cdot C$

$010\rightarrow\overline{A}\cdot B\cdot\overline{C}$

$100\rightarrow A\cdot\overline{B}\cdot\overline{C}$

$111\rightarrow A\cdot B\cdot C$

$$D=\overline{A}\cdot\overline{B}\cdot C+\overline{A}\cdot B\cdot\overline{C}+A\cdot\overline{B}\cdot\overline{C}+A\cdot B\cdot C$$

> ⚠️ 只有输出为真的表项才生成对应乘积项；为 0 的行不参与。

### 4.2 可编程逻辑阵列 PLA

**可编程逻辑阵列 PLA (Programmable Logic Array)** 是实现 SOP 的常用结构化逻辑：一级"与平面"生成乘积项，二级"或平面"把乘积项相加。

![例题逻辑函数的 PLA 实现（原书图 A-3-4）](images/appA-02-pla.png)

```text
输入（含原变量与反变量）
        |
    [ 与平面 ]  -> 乘积项（小项）
        |
    [ 或平面 ]  -> 各输出 = 若干乘积项之和
```

- 与平面每个交叉点表示某输入（或其反）是否进入该乘积项；或平面交叉点表示某乘积项是否进入该输出。
- PLA 大小 = 与平面规模（输入数 × 乘积项数）+ 或平面规模（输出数 × 乘积项数）。
- PLA 只生成需要的乘积项，属**部分译码**，比完全译码省面积。

> 📌 说明：PLA 内容在制造时确定；结构类似但可在设计时用电子方式编程的是 PAL。设计中通常不画全部门电路，只在乘积项线与输入/输出线交点打点表示连接。

### 4.3 只读存储器 ROM

**只读存储器 ROM (Read-Only Memory)** 是另一种结构化逻辑，存储内容在制造时固定，因此也叫**只读存储器**；还有一次性可编程的 PROM 和可擦除的 EPROM。

- ROM 有 m 条地址线（2ᵐ 个可寻址单元，称"高度"）和 n 位输出（称"宽度"），总位数 = 高度 × 宽度。
- 把真值表输入部分按地址排序作为 ROM 地址，输出部分作为该地址的内容，即可用 ROM 直接实现任意逻辑函数。
- ROM 是**完全译码**的，包含每个可能输入组合；PLA 只部分译码。输入增多时 ROM 单元数指数增长，而 PLA 的乘积项增长慢得多，故 PLA 对多数函数更有效。

> ⚠️ 取舍：ROM 的优势是只要输入输出数量匹配就能实现任意函数，函数改变时只需改内容；但对多数实际函数，PLA 面积效率更高。现代逻辑综合把函数转成门电路集合自动布局布线；简单函数用门电路虽空间利用率低，但开销更小。定制/半定制设计常用现场可编程设备（见 A.12）。

## 5. 无关项与逻辑单元阵列

### 5.1 无关项 don't care

实现组合逻辑时，有些输入组合根本不会出现，或其输出不影响结果，此时对应值记为 X，称**无关项**。分两类：

- **输出无关项**：某些输入组合下输出是什么都无所谓，在真值表输出列记 X；
- **输入无关项**：输出与某输入无关，在输入列记 X。

无关项让逻辑优化大幅简化，因此识别它们至关重要。

例题：三输入 A、B、C，D = A 或 C 为真（与 B 无关），E = A 或 B 为真（与 C 无关），F = 仅一个输入为真时为真，但当 D、E 同时为真时 F 为无关项。

```text
完整真值表（7 个乘积项）：
A  B  C  | D  E  F
0  0  0  | 0  0  0
0  0  1  | 1  0  1
0  1  0  | 0  1  1
0  1  1  | 1  1  0
1  0  0  | 1  1  1
1  0  1  | 1  1  0
1  1  0  | 1  1  X
1  1  1  | 1  1  X

加入输入无关项后（只需 4 个小项）：
A  B  C  | D  E  F
0  0  0  | 0  0  0
0  0  1  | 1  0  1
0  1  0  | 0  1  1
0  1  1  | 1  1  X
1  X  X  | 1  1  X
```

> 📌 说明：化简后 PLA 只需 4 个小项（1 个双输入与门 + 3 个或门）即可实现；原始真值表要 7 个小项、4 个与门。卡诺图 Karnaugh map 是手工化简的有效工具，但大型函数靠 EDA 工具自动优化，其核心就是利用无关项。

### 5.2 逻辑单元阵列与总线

许多组合操作要处理整个 64 位数据字，因此常构造**逻辑单元阵列**：把 1 位逻辑单元简单重复，通过给整个集合指定同一操作实现。

**总线 bus** 是数据线的集合（如 64 位）。RISC-V 中写入寄存器的结果来自两个源之一，需用多选择器在两条 64 位总线间选择：

```text
64 位 2 选 1 多选择器 = 64 个 1 位多选择器阶梯状排列
   每个单元输入 A_i、B_i，共享同一个 Select 信号
   输出 C_i，拼成 64 位 C
```

> ⚠️ 画宽总线时务必注明位宽：默认总线为 64 位，否则明确标出；当某逻辑单元的输入/输出是总线时，意味着该单元要按输入线宽度重复多次。阵列中若某些单元的输入来自前面单元的输出，单元之间就不再是独立的，必须明确更宽阵列如何生成。

## 6. Verilog 硬件描述语言基础

### 6.1 两种语言与两种目的

**硬件描述语言 HDL (hardware description language)** 用于描述硬件，目的有二：提供硬件抽象描述以便模拟与测试；通过逻辑综合工具编译成实际硬件实现。主流两种：

- **Verilog**：基于 C 语言，工业界使用更广；
- **VHDL**：基于 Ada 语言。

Verilog 可描述数字系统的行为与结构：

- **行为规范 behavioral specification**：从功能上描述系统操作（做什么）；
- **结构规范 structural specification**：描述系统的层次组织（怎么连，由门/开关逐级搭）。

**硬件综合工具 hardware synthesis tool** 能从行为描述生成门级网表，多数 CAD 系统还提供 ALU、多选择器、寄存器堆、存储器等标准部件库。

> ⚠️ 写 HDL 时要清楚最终综合结果：库模块和逻辑综合虽能自动给出结果，但必须根据综合结果与期望输出校核规范；简单设计尤其要明确自己要的是组合逻辑还是时序逻辑。

### 6.2 数据类型与常量

Verilog 两种基本数据类型：

- **wire**：定义一个组合信号，值随时间变化；
- **reg（寄存器）**：存储一个数值，值可随时间变化，实现时未必总是寄存器，通常对应触发器。

```verilog
reg  [63:0] X;              // 64 位寄存器
wire [63:0] X;              // 64 位组合信号
reg  [63:0] registerfile[0:31]; // 32×64 位寄存器堆，类似 RISC-V 寄存器堆
                                // 用 registerfile[regnum] 访问单个元素
```

reg 与 wire 的取值：

```text
0  逻辑假
1  逻辑真
X  未知（寄存器、未连接线的初值）
Z  三态门高阻态
```

常量写法：十进制、二进制、八进制、十六进制均可，常在数值前加位数以精确指定宽度。

```text
4'b0100  4 位二进制常量，等于 4'd4
-8'h4    值为 -4 的 8 位常量（补码表示）
{32{2'b01}}        把 2'b01 重复 32 次，拼成 64 位 0101…01
{A[31:16], B[15:0]} 由 A 高 16 位与 B 低 16 位拼成 32 位
[X{bitfield}]       把 bitfield 重复 X 次后连接
```

运算符与 C 类似：算术 `+ - * /`、逻辑 `& | ~`、比较 `== != > < <= >=`、移位 `<< >>`、条件 `? :`。Verilog 特有**归约（缩位）运算符**：对操作数所有位逐位运算得一位结果，如 `&A` 返回 A 所有位与的结果，`^A` 返回所有位异或结果。

### 6.3 程序结构

Verilog 程序由一组 **module** 构成，模块可小到逻辑门集合、大到完整系统。模块指定输入/输出端口、描述模块内连接，还可声明附加变量。模块主体包括：

- `initial`：初始化 reg 变量；
- 连续赋值（assign）：仅用于定义组合逻辑；
- `always`：定义时序逻辑或组合逻辑；
- 其他模块实例：用于定义模块的实现。

## 7. Verilog 组合逻辑建模与陷阱

### 7.1 连续赋值与 always 块

`assign` 连续赋值类似组合逻辑函数：输出是连续赋的值，输入一变输出立即反映；`wire` 只能用连续赋值。半加器示例：

```verilog
module halfadder (A, B, Sum, Carry);
    input A, B;          // two 1-bit inputs
    output Sum, Carry;   // two 1-bit outputs
    assign Sum = A ^ B;  // Sum is A xor B
    assign Carry = A & B; // Carry is A and B
endmodule
```

复杂结构用 `assign` 会冗长，可用 `always` 块配合 `if-then-else`、`case`、`for`、`repeat` 等控制结构。`always` 后跟**敏感列表 sensitive list**（写在 `@(...)` 内）：列表中任一信号变化就重新求值；省略列表则不断重算。

```text
always @(list of signals that cause reevaluation) begin
    Verilog statements including assignments and other control statements
end
```

只有 `reg` 变量能在 `always` 块中用**过程赋值**赋值（区别于连续赋值），两种赋值形式：

- **阻塞赋值 blocking assignment** `=`：计算右侧、赋给左侧，赋值在下一条语句执行**之前**完成（类似 C），会阻塞后续语句；
- **非阻塞赋值 nonblocking assignment** `<=`：always 块内所有语句右侧**同时**计算、块末一起更新左侧，不阻塞。

> ⚠️ 非阻塞赋值的右边取"旧值"：例如 `C=1; A<=B; B<=C;` 执行后 A 取旧的 B、B 取旧的 C=1，而非顺序覆盖。

### 7.2 组合逻辑三准则

用 `always` 块描述组合逻辑时，reg 必须确保不被综合成锁存器。要遵循三条准则：

1. 所有组合逻辑放在连续赋值或 `always` 块中；
2. 所有作为输入的信号都列入 `always` 块的敏感列表；
3. 通过 `always` 块的每条通路都给输出赋值，且每条路径赋值的位集合完全相同。

> ⚠️ 第三条最易忽视：分支写不全（如 `case` 无 `default`、`if` 无 `else`）会让综合工具推断出锁存器来"记住"旧值，得到意外且更慢、开销更大的电路。

### 7.3 典型代码

4 选 1 多选择器（case 类似 C 的 switch，但只执行选中分支，不贯穿到下一条）：

```verilog
module Mult4to1 (In1, In2, In3, In4, Sel, Out);
    input [63:0] In1, In2, In3, In4; // four 64-bit inputs
    input [1:0] Sel;                 // selector signal
    output reg [63:0] Out;           // 64-bit output
    always @(In1, In2, In3, In4, Sel)
    case (Sel) // a 4-to-1 multiplexer
        0: Out <= In1;
        1: Out <= In2;
        2: Out <= In3;
        default: Out <= In4;
    endcase
endmodule
```

RISC-V ALU 的行为描述（`Zero` 用连续赋值，`always` 块用 case）：

```verilog
module RISCVALU (ALUctl, A, B, ALUOut, Zero);
    input [3:0] ALUctl;
    input [63:0] A, B;
    output reg [63:0] ALUOut;
    output Zero;
    assign Zero = (ALUOut==0); // Zero is true if ALUOut is 0; goes anywhere
    always @(ALUctl, A, B) begin // reevaluate if these change
        case (ALUctl)
            0:  ALUOut <= A & B;
            1:  ALUOut <= A | B;
            2:  ALUOut <= A + B;
            6:  ALUOut <= A - B;
            7:  ALUOut <= A < B ? 1 : 0;
            12: ALUOut <= ~(A | B); // result is nor
            default: ALUOut <= 0;   // default to 0, should not happen
        endcase
    end
endmodule
```

## 8. 从 1 位到 64 位的 ALU

### 8.1 算术逻辑单元 ALU

**算术逻辑单元 ALU (Arithmetic Logic Unit)** 是计算机的主要运算部件，执行加、减等算术运算和与、或等逻辑运算。RISC-V 寄存器 64 位宽，ALU 也需 64 位；做法是先用与门、或门、反相器、多选择器构造 1 位 ALU，再把 64 个 1 位 ALU 连接起来。

### 8.2 1 位逻辑单元与全加器

1 位逻辑单元：a、b 分别送入与门和或门，结果进一个 2 选 1 多选择器，由操作信号 Operation 选择输出 a&b 还是 a|b。控制线（灰色）与数据线区分，并按 ALU 功能重命名。

加法需要三个输入（a、b、进位输入 CarryIn）和两个输出（和 Sum、进位输出 CarryOut）：

- **全加器 full adder**：3 输入、2 输出；
- **半加器 half adder**：只有 a、b 两个输入。

1 位加法器真值表：

```text
a  b  CarryIn | CarryOut  Sum | 注释
0  0  0       | 0        0    | 0+0+0 = 00₂
0  0  1       | 0        1    | 0+0+1 = 01₂
0  1  0       | 0        1    | 0+1+0 = 01₂
0  1  1       | 1        0    | 0+1+1 = 10₂
1  0  0       | 0        1    | 1+0+0 = 01₂
1  0  1       | 1        0    | 1+0+1 = 10₂
1  1  0       | 1        0    | 1+1+0 = 10₂
1  1  1       | 1        1    | 1+1+1 = 11₂
```

进位输出为 1 的四种情况：

$$\begin{aligned}
\text{CarryOut}&=b\cdot\text{CarryIn}+a\cdot\text{CarryIn}+a\cdot b+a\cdot b\cdot\text{CarryIn}\\
&=(b\cdot\text{CarryIn})+(a\cdot\text{CarryIn})+(a\cdot b)
\end{aligned}$$

其中 $a\cdot b\cdot\text{CarryIn}$ 已被 $a\cdot b$ 包含，可省。

和 Sum：仅当一个输入为 1 或三个输入都为 1 时置位：

$$\text{Sum}=(\overline{a}\cdot\overline{b}\cdot\text{CarryIn})+(\overline{a}\cdot b\cdot\overline{\text{CarryIn}})+(a\cdot\overline{b}\cdot\overline{\text{CarryIn}})+(a\cdot b\cdot\text{CarryIn})$$

硬件实现：CarryOut 用三个与门分别实现三个括号项，再送或门相加；Sum 用类似结构（4 个与门加异或思想）实现。

### 8.3 64 位行波进位加法器

把 1 位 ALU 的 CarryOut 接到相邻高位的 CarryIn，最低位 CarryIn 接 0，即构成 64 位 ALU。这种把 1 位加法器直接串接的结构称**行波进位加法器 ripple carry adder**：

![64 个 1 位 ALU 构成的 64 位行波进位加法器（原书图 A-5-7）](images/appA-03-alu64.png)

```text
CarryIn(最低位) = 0
ALU0:  a0 b0, CarryIn0=0        -> Result0,  CarryOut0
ALU1:  a1 b1, CarryIn1=CarryOut0 -> Result1,  CarryOut1
ALU2:  a2 b2, CarryIn2=CarryOut1 -> Result2,  CarryOut2
  ...  每一位 CarryIn 都来自低一位的 CarryOut ...
ALU63: a63 b63, CarryIn63=CarryOut62 -> Result63, CarryOut63
```

> ⚠️ 进位像涟漪一样从最低位逐级传到最高位，最高位的和必须等前面所有位顺序求值完，64 位时延迟过长，无法满足严格时序。A.6 用超前进位解决。

## 9. 面向 RISC-V 的 ALU 完善

### 9.1 减法与取反：复用加法器

**减法 = 加上操作数的负数**。二进制补码求负的快捷方法是"每位取反再加 1"：

$a-b=a+(-b)=a+(\overline{b}+1)=a+\overline{b}+1$

实现只需在 b 进入加法器前加一个 2 选 1 多选择器，由 Binvert 控制在 b 与 b' 间选择；同时把最低位 CarryIn 设为 1。当 Binvert 为 1、最低位进位为 1 时，加法器算出的正是 a - b。

**或非 NOR**：(a + b)' = a'·b'（德摩根），只需要在 a 输入侧再加一个由 Ainvert 控制的多选择器产生 a'，就能复用硬件实现 NOR，无需单独门电路。

### 9.2 小于置位 slt

RISC-V 的 `slt` 指令：若 rs1 < rs2 则结果最低位置 1，否则置 0，其余高位全 0。判断依据：

$a-b<0\iff a<b$

a - b 为负时其符号位（最高位）为 1，正好对应"小于"应为 1。做法：

- 在三输入多选择器上为 slt 增加一个输入 Less（来自比较结果）；
- 高 63 位的 Less 接 0（这些位恒为 0）；
- 最高位用专门的 1 位 ALU，其加法器输出经溢出检测产生 Set 信号，送回最低位作为比较结果。

> ⚠️ slt 需要的是"减法结果的符号"，而普通 1 位 ALU 最高位的输出是加法/逻辑结果，因此必须给最高位单独设计带 Set 输出的 ALU。

### 9.3 相等分支 beq 与零检测

相等分支 beq 判断两寄存器是否相等，最简方法是算 a - b 再看结果是否为 0：

$(a-b=0)\implies a=b$

把所有输出位"或"起来再取反即得 Zero 信号：

$\text{Zero}=\overline{(\text{Result}_{63}+\text{Result}_{62}+\cdots+\text{Result}_1+\text{Result}_0)}$

### 9.4 控制线与完整 ALU

每次做减法时 CarryIn 与 Binvert 都置 1，加法/逻辑运算时都置 0，于是把二者合并成一条控制线 **Bnegate**。最终 ALU 用 1 位 Ainvert、1 位 Bnegate、2 位 Operation 共 4 条控制线，可完成加、减、与、或、异或、小于置位、或非：

```text
ALU 控制线 (Ainvert Bnegate Operation) | 功能
0000  | 与
0001  | 或
0010  | 加
0110  | 减
0111  | 小于比较置位
1100  | 或非
```

> 📌 说明：ALU 常用统一符号表示：输入 a、b、ALU operation、CarryIn，输出 Result、Zero、Overflow、CarryOut、Set。这个符号也用于表示加法器，书写时按上下文区分。

### 9.5 用 Verilog 定义 RISC-V ALU 控制

用行为描述定义 ALU 控制（func code 译码成 4 位 ALU 控制线），一个简单的组合控制逻辑：

```verilog
module ALUControl (ALUOp, FuncCode, ALUCtl);
    input [1:0] ALUOp;
    input [5:0] FuncCode;
    output reg [3:0] ALUCtl;
    always case (FuncCode)
        32: ALUCtl<=2;  // add
        34: ALUCtl<=6;  // subtract
        36: ALUCtl<=0;  // and
        37: ALUCtl<=1;  // or
        39: ALUCtl<=12; // nor
        42: ALUCtl<=7;  // slt
        default: ALUCtl<=15; // should not happen
    endcase
endmodule
```

> ⚠️ 这个 ALU 做两个 64 位数的加法，最高有效位的和必须等 64 个 1 位加法器顺序求值，太慢。时序严格的硬件必须加速进位，即下一节的超前进位。

## 10. 快速加法：超前进位

### 10.1 为什么行波进位慢

CarryIn 输入取决于相邻低位加法器的 CarryOut，跟踪依赖链会发现：最高有效位的和必须等最低位到最高位的所有 1 位加法器**顺序**求值完。这种顺序链式反应太慢。

> ⚠️ 与软件不同，硬件无论输入何时改变都会**并行执行**所有门。加速的关键是让高阶进位不必等低位逐级算完，而是并行预测。多种预测方案的最坏延迟是位数的 log₂ 函数——预测信号经过的门更少、更快，代价是需要更多门来产生正确的进位。

### 10.2 "无限"硬件的两级进位

任何等式都可用两级逻辑表示。外部输入只有两个操作数和最低位进位输入，理论上可仅用两级逻辑算出其余所有位的进位。第 2 位进位：

$$\begin{aligned}
c_2&=(b_1\cdot c_1)+(a_1\cdot c_1)+(a_1\cdot b_1)\\
c_1&=(b_0\cdot c_0)+(a_0\cdot c_0)+(a_0\cdot b_0)
\end{aligned}$$

把 c1 代入 c2 后展开成 7 项，位数再高会爆炸式增长，硬件开销不可接受。

### 10.3 生成与传播：第一级抽象

**超前进位加法器 carry-lookahead adder** 依赖抽象层次。把进位方程重写、提取两个公共因子：

$$\begin{aligned}
c_{i+1}&=b_i\cdot c_i+a_i\cdot c_i+a_i\cdot b_i\\
&=(a_i\cdot b_i)+(a_i+b_i)\cdot c_i\\
&=g_i+p_i\cdot c_i
\end{aligned}$$

生成 generate：$g_i=a_i\cdot b_i$（本位自己产生进位，与 $c_i$ 无关）。

传播 propagate：$p_i=a_i+b_i$（把低位进位传播到高位）。

含义：若 g_i = 1，无论进位输入为何都产生进位输出；若 g_i = 0 且 p_i = 1，则把进位输入直接传出去。只要 g_i 为 1，或 p_i 与 CarryIn_i 同时为 1，则 c(i+1) 为 1。这就像多米诺骨牌：相邻骨牌间无间隙时，推倒一块会让远处所有块依次倒下。

4 位超前进位方程：

$$\begin{aligned}
c_1&=g_0+(p_0\cdot c_0)\\
c_2&=g_1+(p_1\cdot g_0)+(p_1\cdot p_0\cdot c_0)\\
c_3&=g_2+(p_2\cdot g_1)+(p_2\cdot p_1\cdot g_0)+(p_2\cdot p_1\cdot p_0\cdot c_0)\\
c_4&=g_3+(p_3\cdot g_2)+(p_3\cdot p_2\cdot g_1)+(p_3\cdot p_2\cdot p_1\cdot g_0)+(p_3\cdot p_2\cdot p_1\cdot p_0\cdot c_0)
\end{aligned}$$

> 📌 说明：可用"水管与阀门"类比：g_i 是产生水的阀门，p_i 是让上游水流过的阀门，c_i 是管道是否满。即使这样简化，方程仍随位数变长（16 位已经很长），需要更高层次抽象。

### 10.4 第二级抽象：组间超前进位

把一个 4 位加法器连同其超前进位逻辑视为单个构建块，再用同样机制把 4 个这样的块连成 16 位加法器。为在更高层次做超前进位，传播和生成信号也需在组级重新定义：

超级传播（组内每一位都传播进位）：

$$\begin{aligned}
P_0&=p_3\cdot p_2\cdot p_1\cdot p_0 & P_1&=p_7\cdot p_6\cdot p_5\cdot p_4\\
P_2&=p_{11}\cdot p_{10}\cdot p_9\cdot p_8 & P_3&=p_{15}\cdot p_{14}\cdot p_{13}\cdot p_{12}
\end{aligned}$$

超级生成（关注每组最高位是否有进位）：

$$\begin{aligned}
G_0&=g_3+(p_3\cdot g_2)+(p_3\cdot p_2\cdot g_1)+(p_3\cdot p_2\cdot p_1\cdot g_0)\\
G_1&=g_7+(p_7\cdot g_6)+(p_7\cdot p_6\cdot g_5)+(p_7\cdot p_6\cdot p_5\cdot g_4)\\
G_2&=g_{11}+(p_{11}\cdot g_{10})+(p_{11}\cdot p_{10}\cdot g_9)+(p_{11}\cdot p_{10}\cdot p_9\cdot g_8)\\
G_3&=g_{15}+(p_{15}\cdot g_{14})+(p_{15}\cdot p_{14}\cdot g_{13})+(p_{15}\cdot p_{14}\cdot p_{13}\cdot g_{12})
\end{aligned}$$

16 位加法器每个 4 位组的进位方程，与 4 位加法器每一位的形式完全对应：

$$\begin{aligned}
C_1&=G_0+(P_0\cdot c_0)\\
C_2&=G_1+(P_1\cdot G_0)+(P_1\cdot P_0\cdot c_0)\\
C_3&=G_2+(P_2\cdot G_1)+(P_2\cdot P_1\cdot G_0)+(P_2\cdot P_1\cdot P_0\cdot c_0)\\
C_4&=G_3+(P_3\cdot G_2)+(P_3\cdot P_2\cdot G_1)+(P_3\cdot P_2\cdot P_1\cdot G_0)+(P_3\cdot P_2\cdot P_1\cdot P_0\cdot c_0)
\end{aligned}$$

```text
16 位加法器 = 4 个 4 位超前进位 ALU 块 + 1 个超前进位单元
  ALU0 (a0..a3,  b0..b3)  -> 输出 p0 g0，得到 C1
  ALU1 (a4..a7,  b4..b7)  -> 输出 p1 g1，得到 C2
  ALU2 (a8..a11, b8..b11) -> 输出 p2 g2，得到 C3
  ALU3 (a12..a15,b12..b15)-> 输出 p3 g3，得到 C4
  各块的 CarryIn 来自超前进位单元，而不是来自前一个 4 位 ALU 的 CarryOut
```

> ⚠️ 关键区别：超前进位结构中，各组的进位由超前进位单元**并行**给出，不再逐块传递 CarryOut。延迟降为对数级，代价是门电路数量增加——这正是"用更多硬件换更快速度"的典型取舍。

## 11. 超前进位的数值实例、延迟分析与移位器（A.6 收尾）

超前进位加法器（carry-lookahead adder）的核心是把**进位生成** carry generate（$g_i=a_i\cdot b_i$，本位必产生进位）与**进位传播** carry propagate（$p_i=a_i+b_i$，本位把低位进位传上去）两层抽象出来，再由它们直接写出任意一位的进位，从而避免行波进位加法器（ripple-carry adder）一位一位等待的串行链。

以两个 16 位数为例（位序 15→0），先按 4 位一组算出每组的 $P$ 和 $G$：

$P_3=1\cdot1\cdot1\cdot1=1$，$P_2=1\cdot1\cdot1\cdot1=1$，$P_1=1\cdot1\cdot1\cdot1=1$，$P_0=1\cdot0\cdot1\cdot1=0$。

$$\begin{aligned}
G_0&=g_3+p_3\cdot g_2+p_3\cdot p_2\cdot g_1+p_3\cdot p_2\cdot p_1\cdot g_0=0\\
G_1&=g_7+p_7\cdot g_6+p_7\cdot p_6\cdot g_5+p_7\cdot p_6\cdot p_5\cdot g_4=1\\
G_2&=g_{11}+p_{11}\cdot g_{10}+p_{11}\cdot p_{10}\cdot g_9+p_{11}\cdot p_{10}\cdot p_9\cdot g_8=0\\
G_3&=g_{15}+p_{15}\cdot g_{14}+p_{15}\cdot p_{14}\cdot g_{13}+p_{15}\cdot p_{14}\cdot p_{13}\cdot g_{12}=0
\end{aligned}$$

最终进位：

$$\text{CarryOut}_{15}\ (C_4)=G_3+P_3\cdot G_2+P_3\cdot P_2\cdot G_1+P_3\cdot P_2\cdot P_1\cdot G_0+P_3\cdot P_2\cdot P_1\cdot P_0\cdot c_0=1$$

> ⚠️ 易错点：教材里 $p_i$ 用**或** $a_i+b_i$ 定义（不是异或）。超前进位里"传播"只需"至少有一个 1"即可把进位传下去，异或仅用于求和位。

**为什么快**：所有门在时钟周期开始时同时计算，门输出一旦稳定结果就不再变化。按"每级门延迟相同"估算：行波进位 16 位需 16×2=32 个门延迟；超前进位路径为 $g_i/p_i$（1 级）→ 组内 $G$（2 级）→ 最终 $C_4$（1 级），共约 5 个门延迟，**约快 6 倍**。

> 📌 说明：A.6.4 小结还点出两个常被忽略的细节。① 求和用异或：$x\oplus y=1$ 当且仅当 $x=1,y=0$，故 $\text{Sum}=a\oplus b\oplus \text{CarryIn}$；现代 CMOS 中异或比两级与/或更高效，符号写作 $\oplus$。② 桶形移位器（barrel shifter）能在不超过两次 64 位加法的时间内把数据左移/右移 1~63 位，通常放在 ALU 外部由额外多路器选择，因为核内 ALU 只支持移 1 位。

## 12. 时钟：同步系统的节拍（A.7）

时钟（clock）是周期固定的不停翻转信号：频率是周期的倒数，高电平占空比叫占空比。本附录只用**边沿触发**（edge-triggered）的同步逻辑——只有上升沿或下降沿有效，所有状态更新都发生在有效边沿；这样比电平敏感更容易理解。

时钟边沿兼作采样信号：输入到状态单元（state element，存储一位的元件）的数据在边沿被采样并存入。同步系统（synchronous system）的主要约束是：**有效边沿到来时，写入状态单元的信号必须有效且稳定**——所谓有效即信号不再变化，并且在新值写入前不会再翻转。组合逻辑没有反馈，输入稳定则输出终将稳定；因此时钟周期必须长到让组合逻辑的所有信号在下一个边沿前稳定，否则会出现竞争。

> ⚠️ 关键：周期下限来自"组合逻辑延迟 + 建立时间"。寄存器堆（register file）允许在半个周期内完成读写，正是靠"状态只在边沿改变"腾出时间，用来减少流水线寄存器（pipeline register）开销。

> 📌 说明：边沿触发允许同一状态单元既作某组合逻辑的输入又作其输出，只要周期足够长就不会因竞争导致数据不确定；但"让少数状态单元在相反边沿更新"虽有用却极易出错，必须格外小心。

## 13. 存储元件：从锁存器到 D 触发器（A.8.1）

所有存储元件都满足：输出 = 输入与内部存储值的函数，且都有时钟输入、受时序控制。最基础的是用交叉耦合 NOR（或非）门构成的 S-R 锁存器：S、R 都无效时保持，S 有效置 1、R 有效置 0；S 与 R 同时有效再同时失效会使输出振荡或进入**亚稳态**（metastability）。

**锁存器 latch 与触发器 flip-flop 的区别**是本节核心：

- 电平敏感的 D 锁存器（D latch）：时钟 C 有效期间"透明"，Q 随 D 变化；C 无效后锁存，D 必须在此之前稳定。
- 边沿触发的 D 触发器（D flip-flop）：状态只在时钟边沿改变。用两个 D 锁存器主（master）/从（slave）串联实现下降沿触发——C 高时主级打开接收 D，C 变低时主级关闭、从级打开锁存主级输出。

![主从 D 触发器电路与工作波形（原书图 A-8-4、A-8-5）](images/appA-04-dff.png)

由于触发器"不透明"、输出只在边沿变化，设计里用它而非锁存器作为基本单元。

**建立时间与保持时间**（时序的两个硬约束）：

- 建立时间 $t_{setup}$：时钟边沿**之前**输入必须保持稳定的最短时间。
- 保持时间 $t_{hold}$：时钟边沿**之后**输入必须继续保持稳定的最短时间。

```text
D:        ────[   稳定窗口   ]────
                  ↑        ↑
              t_setup   t_hold
C:        ────↑──────────────    (上升沿采样)
             时钟边沿
```

上升沿 D 触发器的 Verilog 描述（C 为时钟、D 为数据）：

```verilog
module DFF(clock, D, Q, Qbar);
    input clock, D;
    output reg Q;
    output Qbar;
    assign Qbar = ~Q;
    always @(posedge clock)
        Q <= D;
endmodule
```

> ⚠️ 时序建模铁律：时序逻辑用 `always @(posedge clock)`（或 `negedge`）+ **非阻塞赋值 `<=`**，保证同一时刻各触发器同时采样旧值；组合逻辑才用 `=` 阻塞赋值。建立/保持时间不满足，触发器输出将不可预测（保持时间常为 0 或极小，通常不必担心）。

## 14. 寄存器堆 register file（A.8.2）

寄存器堆是一组可按编号读写的寄存器，是数据通路的关键结构。读写端口各带译码器：

- **读端口**：每个读端口用 $n$ 选 1 多路器实现，读寄存器号作选择信号；读不改变任何状态，是纯组合逻辑，故只需给寄存器号。每个多路器宽度 = 寄存器位宽（如 64 位）。
- **写端口**：用 $n$-to-$2^n$ 译码器产生"写哪一个寄存器"的信号，与写使能相与后接到各寄存器的时钟端 C；写操作需要三个输入——寄存器号、写数据、写控制（隐含时钟）。只有被选中寄存器的 C 有效，其余保持。

RISC-V 寄存器堆有两个读端口、一个写端口（5 位寄存器号、64 位数据）。

> ⚠️ 同一周期读写同一寄存器：因为写发生在时钟边沿，读期间该寄存器仍保持上一周期写入的值，所以读端口返回的是**较早周期写入的旧值**。若想读到"本周期正在写的值"，必须外加旁路/前推（bypass/forwarding）逻辑——这是流水线数据相关的基础。

## 15. 用 Verilog 描述时序逻辑（A.8.3）

时钟不是 Verilog 预定义对象，需先用延迟语句生成：

```verilog
reg clock;
always #1 clock = ~clock;   // 每 1 个时间单位翻转，周期 2
```

边沿触发靠 `always` 的敏感列表加 `posedge`/`negedge` 描述；RISC-V 寄存器堆的行为级模型如下（读用连续赋值，写用时钟沿触发）：

```verilog
module registerfile (Read1, Read2, WriteReg, WriteData, RegWrite,
                     Data1, Data2, clock);
    input [5:0] Read1, Read2, WriteReg; // 读/写寄存器号
    input [63:0] WriteData;             // 待写数据
    input RegWrite;                     // 写使能
    input clock;                        // 写触发时钟
    output [63:0] Data1, Data2;         // 读出的寄存器值
    reg [63:0] RF [31:0];               // 32 个寄存器，每个 64 位
    assign Data1 = RF[Read1];
    assign Data2 = RF[Read2];
    always begin
        @(posedge clock) if (RegWrite) RF[WriteReg] <= WriteData;
    end
endmodule
```

> 📌 说明：为何读端口用连续赋值 `assign`、写端口用 `always`？因为读是组合逻辑事件（地址一变立刻反映），写是时序逻辑事件（必须等时钟沿）。教材原注释写"32 bits long"是沿袭旧版 MIPS 的笔误，实际 `reg [63:0]` 为 64 位。

## 16. SRAM：静态随机存取存储器（A.9.1）

寄存器堆适合小规模存储；容量一大就要用 SRAM（static random access memory，静态随机存取存储器）或 DRAM（dynamic random access memory，动态随机存取存储器）。SRAM 访问时间固定、与地址无关，通常只有一个读写端口。

**组织方式**：用"高度（可寻址单元数）× 宽度（每单元位数）"描述，如 4M×8 需 22 根地址线（4M=$2^{22}$）、8 根数据线。最快 SRAM 常用"窄"配置 ×1、×4。

**读写流程**：

- 读：片选 chip select 与输出使能 output enable 有效后，被地址选中的数据才驱动到引脚；访问时间 = 从使能/地址有效到数据出现在总线上的时间。快速 CMOS SRAM 约 2~4 ns，大容量约 8~20 ns，低功耗型慢 5~10 倍。
- 写：给出数据、地址，写使能 write enable 与片选同时有效时数据写入指定单元。地址和数据都有建立/保持时间；写使能有效脉冲须有最小宽度，写操作时间由建立时间、保持时间、写使能脉宽共同决定。

**大容量结构**：不用巨大译码器+巨大多路器，而做成**矩形阵列 + 二级译码**。例如 4M×8 用 4K×1024 的块：12 位地址经 12-to-4096 译码选中一行（字线 word line），再用多路器在 1024 列（位线 bit line）中选一列。理解二级译码是理解 DRAM 的前提。

![4×2 SRAM 的基本结构：译码器与存储单元阵列（原书图 A-9-3）](images/appA-05-sram.png)

**三态缓冲器 tri-state buffer**：两个输入（数据、输出使能），三种输出——有效、无效、高阻态 Z。多个三态输出可共享总线（任一时刻最多一个使能，否则总线竞争），比集中式大多路器更省面积；嵌入式三态缓冲器的 D 锁存器即可构成 SRAM 单元。

**同步 SRAM（synchronous SRAM, SSRAM）**：地址与控制在时钟沿寄存，支持**突发传输 burst**——给出起始地址和长度后，连续地址上的多字无需再送地址即可流水输出，靠片内突发计数器实现，大幅提高块传输速率，是cache与主存的首选。

## 17. DRAM 与同步存储器（A.9.2）

DRAM 用**单管 + 电容**存储一位：字线选中导通管，把电容接到位线。写入即给电容充电（1）或放电（0）；读出前先把位线预充到高低电压中点，电荷使位线电压微小偏移，由传感放大器（sense amplifier）检测，随后还要把电荷写回（读是破坏性的）。

> ⚠️ DRAM vs SRAM 的本质取舍：电容电荷会泄漏，必须周期性**刷新 refresh**（约占 1%~2% 时间，典型每几十毫秒全片刷一遍），故称"动态"；但每位仅 1 个晶体管（SRAM 需 4~6 个），密度高、便宜，是主存首选；SRAM 无需刷新、快，是 cache 首选。

**二级译码与 RAS/CAS**：行地址选中一整行并锁存到行锁存器，列地址再从列锁存器中选位；地址线复用，用行地址选通 RAS（row address strobe）和列地址选通 CAS（column address strobe）区分。刷新即"把一行读入列锁存器再原值写回"，一次刷新整行。4M×1 DRAM = 2048×2048 阵列，11 位行地址，2048 个位锁存器。

**同步 DRAM（SDRAM）**：地址由时钟同步锁存、按序突发访问一行内各位，避免重复送地址，成为基于 cache 系统的事实标准。**DDR**（double data rate，双倍数据速率）利用时钟上升沿和下降沿都传数据，使带宽翻倍。

## 18. 错误检测与纠正（A.9.3）

大容量存储器会发生位翻转，需校验码。两个层次：

- **奇偶校验 parity**：加 1 位使"1"的个数为奇（奇校验）或偶（偶校验），读出时重算比对。它只能检测**奇数个位**错误，检测不出偶数个位错误（如 2 位同时翻转奇偶性不变），也不能定位/纠正错误。1 位奇偶校验是"距离为 2"的码。
- **纠错码 ECC（error correcting code）**：能检测并纠正。能力由**汉明距离 Hamming distance**（两码字不同位数）决定：距离 2 可检 1 错；距离 3 可纠 1 错、检 2 错；距离 4 可纠 1 错同时检 2 错（SEC/SECDED）。汉明码（Hamming code，R. Hamming 提出）校验位随数据位增长很慢：64 位数据约需 7 位校验，128 位约需 8 位。

> ⚠️ 关键认识：ECC 把校验位和数据位同等对待——校验位自身出错也按同样方式处理，因此纠错逻辑必须同时覆盖数据位与校验位。

## 19. 有限状态机 FSM：模型与表示（A.10）

时序逻辑不能用真值表描述，改用**有限状态机**（finite state machine, FSM）。三要素：

- 状态集：内部存储所有可能取值，$n$ 位存储 → $2^n$ 个状态。
- 次态函数（next-state function）：组合逻辑，给定输入与当前状态 → 下一状态。
- 输出函数（output function）：组合逻辑，给定当前状态（和输入）→ 输出。

实现上：状态寄存器（state register）保存当前状态，组合逻辑计算次态与输出；可用 PLA 由状态表/输出表自动生成，也可用 CAD 工具从图形/文本描述综合。给状态分配二进制码叫**状态分配**（state assignment），如两状态分配 NSgreen=0、EWgreen=1（只需 1 位）：

$$\text{NextState}=(\text{CurrentState}\cdot\text{EWcar})+(\text{CurrentState}\cdot\overline{\text{NScar}})$$

输出：$\text{NSlite}=\overline{\text{CurrentState}}$，$\text{EWlite}=\text{CurrentState}$。

> 📌 说明：FSM 有三种等价表示——状态图（节点=状态，弧标输入条件）、状态表（当前状态+输入 → 次态）、次态方程。CAD 流程通常是"先画图/写表，再自动生成优化电路"。

## 20. Moore 与 Mealy：交通灯控制器实例（A.10）

两类 FSM 的区别是本节重点：

- **摩尔机 Moore machine**：输出只依赖当前状态。
- **米利机 Mealy machine**：输出依赖当前状态**和**输入。

两者功能等价、可相互转换。教材采用摩尔机——输出变化更快、状态更少时米利机更省状态（第 5 章用米利机实现控制，状态数更少），但摩尔机更简单。

交通灯例子：十字路口南北 NS、东西 EW 两灯，周期 ≤30 s（时钟 0.033 Hz）。输出两信号 NSlite、EWlite（1 绿 0 红）；输入 NScar、EWcar（探测器下有车）；要求即使两向都有车也不能死锁。

![2 状态交通灯控制器的状态图（原书图 A-10-2）](images/appA-06-fsm.png)

次态表（教材两状态简化版）：

| 当前状态 | NScar | EWcar | 下一状态 |
|---|---|---|---|
| NSgreen | 0 | 0 | NSgreen |
| NSgreen | 0 | 1 | NSgreen |
| NSgreen | 1 | 0 | NSgreen |
| NSgreen | 1 | 1 | EWgreen |
| EWgreen | 0 | 0 | EWgreen |
| EWgreen | 0 | 1 | EWgreen |
| EWgreen | 1 | 0 | EWgreen |
| EWgreen | 1 | 1 | NSgreen |

输出表：NSgreen → NSlite=1, EWlite=0；EWgreen → NSlite=0, EWlite=1。对应 Verilog（输出只由 state 决定，状态在 posedge 更新）：

```verilog
module Trafficlite (EWCar, NScar, EWlite, NSlite, clock);
    input EWCar, NScar, clock;
    output EWlite, NSlite;
    reg state;
    initial state = 0;                 // 置初态
    // 输出仅取决于状态变量
    assign NSlite = ~state;            // state=0 时 NS 绿灯
    assign EWlite =  state;            // state=1 时 EW 绿灯
    always @(posedge clock)            // 所有状态更新发生在时钟上升沿
        case (state)
            0: state = EWCar;          // 仅有 EW 车才切换
            1: state = ~NScar;         // 仅有 NS 车才切换
        endcase
endmodule
```

> ⚠️ 易错点：本例状态更新用了阻塞赋值 `=`，而规范时序建模应优先用非阻塞 `<=`；多状态、多触发器时混用阻塞赋值易引入竞争与仿真/综合不一致。

## 21. 定时方法：建立/保持、传播延迟与时钟扭曲（A.11.1）

边沿触发的正确性前提是"时钟同时到达、周期足够长"。周期下限由三个延迟决定：

$T_\text{clock}\ge t_\text{prop}+t_\text{combinational}+t_\text{setup}$

- $t_{prop}$：触发器传播延迟，也叫 clock-to-Q，信号从输入传播到输出的时间。
- $t_{combinational}$：两个触发器之间组合逻辑的最长延迟。
- $t_{setup}$：时钟沿前输入必须稳定的时间。

```text
FF1.Q --[t_prop]--> 组合逻辑 --[t_combinational]--> FF2.D --[t_setup]--> 下一个时钟沿
```

约束：$T_\text{clock}\ge t_\text{prop}+t_\text{combinational}+t_\text{setup}$（若计入时钟扭曲再加 $t_\text{skew}$）。

> ⚠️ 这里默认已满足保持时间（现代设计中几乎不是问题）。 clock skew（时钟扭曲）才是隐藏杀手：两个状态元件看到时钟沿的绝对时间差，由走线延迟不同造成。扭曲过大时前级信号会在后级时钟沿前就变化，引发错误；考虑最坏扭斜后约束变为 $T \ge t_{prop}+t_{combinational}+t_{setup}+t_{skew}$。

**边沿触发的两个缺点**：需要额外逻辑电路（面积开销），且有时更慢。替代方案是**电平敏感时钟控制**配双向时钟 φ1/φ2（非重叠两相时钟）：任一时刻最多一相为高，交替打开 φ1 与 φ2 上的锁存器，靠"非重叠时段"避免竞争，效果与边沿触发等价但电路更省，代价是设计稍复杂。

## 22. 异步输入与同步器（A.11.2）

单/双相时钟能消除内部竞争，但 I/O 设备可能自带时钟，其信号对本地时钟是**异步输入**。直接送触发器会出问题：若输入在时钟沿附近翻转，违反建立/保持时间，触发器输出既非 0 也非 1，而处于**亚稳态 metastability**（中等电平、可能很久才逃逸），不同后续逻辑可能把它看成不同的值 → **同步失败 synchronization failure**。

> ⚠️ 亚稳态概率随时间指数下降，但永远不会降到 0——"等待很久就绝对安全"是错觉。工程做法是用**两级 D 触发器同步器**：第一级即使进入亚稳态，也在第二个时钟沿前自行收敛，第二级再采样时信号已稳定。前提是时钟周期大于潜在亚稳态周期。

```text
异步输入 ──►[D FF]──►[D FF]──► 同步输出
              │        │
              └─时钟────┘  (两级串联，逐级寄存)
```

## 23. 现场可编程设备 FPD（A.12）

定制/半定制芯片之外，可用**现场可编程设备**（field-programmable device, FPD）灵活实现逻辑，适合不想流片的用户。谱系：

- **可编程逻辑设备 PLD**（programmable logic device）：含组合逻辑，可带寄存器。简单 PLD（SPLD）即 PLA 或 PAL；复杂 PLD（CPLD）是多个带互连的 PLA。PAL 的与阵列可编程、或阵列固定；PLA 两者都可编程。
- **现场可编程门阵列 FPGA**（field programmable gate array）：二维单元阵列 + 行/列通道全局互连。每个单元是门+触发器的小**查找表 LUT**（look-up table，本质是小型可编程 RAM），可编程实现任意功能；互连也可编程——这正是 FPGA 的主要挑战（多数面积用于互连而非逻辑）。现代 FPGA 含数十万门，甚至集成 64 位 RISC-V 核。
- **配置技术**：反熔丝（antifuse）一次性永久连接；基于 SRAM 的配置上电加载、可反复重配，但易失、需外存、略增面积。FPGA 同样依赖 CAD 工具从 Verilog 综合。

## 24. 练习、自我检测与拓展阅读（A.13 / A.14）

原书 A.13 小结强调：本附录是逻辑设计基础，消化后应深入第 4、5 章（它们大量使用这里的概念）。拓展阅读推荐：Ciletti《Advanced Digital Design with the Verilog HDL》、Katz《Modern Logic Design》(2nd ed.)、Wakerly《Digital Design: Principles and Practices》(3rd ed.)。

练习 A.1–A.44 覆盖各节并强化易错点，可归为几类：

- **组合逻辑基础**（A.1–A.17）：德摩根定律真值表证明、异或/与非/或非实现任意逻辑、多路器、PLA、开关网络、"与-或"与"或-与"范式互换。
- **Verilog 建模**（A.18–A.21）：读 `FUNC1`（由 S 选择 I0/I1 的二选一）与 `FUNCT2`（带同步复位的加减计数器）代码说功能；写 D 锁存器、2-4 译码器、累加器（带 Load/Clk/Rst）。
- **算术单元**（A.22–A.32）：移位加法乘法器、无符号除法器、ALU 符号比较（注意 $1001_2$ 与 $0110_2$ 的错误判据）、超前进位推广公式、行波与超前进位速度比较、**进位保留加法 carry-save addition**（用多级全加器树把 $C'$ 与 $S'$ 分开，最后再相加，加速多操作数相加/乘法）。
- **时序与存储**（A.33–A.37）：4/16 位进位保留加法器时序、D 锁存器与 D 触发器建立/保持时间波形差异、改画 2 位寄存器堆、交通灯"电子眼"状态机（含黄灯与定时器逻辑）。

自我检测答案要点：A.2 两式相等；A.3 为 $C_0$；A.4 全相同/$A=0,B=1$；A.5 为 2；A.6 为 1；A.8 为 $c_0$；A.10 为 $b_0$；A.11 为 1。

## 小结与易错点

本附录从布尔代数与门电路出发，讲清了组合逻辑（译码器、多路器、加法器、PLA）与时序逻辑（时钟、触发器/锁存器、寄存器堆、SRAM/DRAM、有限状态机）两大体系，并给出用 Verilog 建模的完整方法与时序约束（建立/保持时间、传播延迟、时钟扭曲），最终落到 FPGA 等可编程实现。核心思想只有一个：**用寄存器在时钟边沿保存状态，用组合逻辑在周期内算出下一个状态，并让周期足够长、时序足够干净**。

1. 超前进位用"生成 g、传播 p"直接算进位，$p_i=a_i+b_i$ 是或不是异或；16 位 CLA 约比行波快 6 倍。
2. 求和用异或 $\text{Sum}=a\oplus b\oplus c_i$；桶形移位器通常置于 ALU 外。
3. 同步系统铁律：有效时钟沿时写入状态单元的信号必须稳定——由此推出 $T\ge t_{prop}+t_{comb}+t_{setup}$。
4. 建立时间是沿前稳定要求，保持时间是沿后稳定要求；违例则输出不可预测。
5. 锁存器电平敏感、触发器边沿触发；本设计一律用边沿触发的 D 触发器。
6. D 触发器用主/从两个 D 锁存器实现；Verilog 用 `always @(posedge clock)` + 非阻塞 `<=`。
7. 寄存器堆读端口是多路器（组合）、写端口是译码器（时序）；同一周期读写同一寄存器读到的是**旧值**。
8. 时序逻辑必须用非阻塞 `<=`，组合逻辑用阻塞 `=`；混用会导致仿真与综合不一致。
9. SRAM 固定访问时间、无需刷新、快，适合 cache；二级译码（字线/位线）与三态缓冲器是其大容量关键。
10. DRAM 单管电容存储、读后需写回、必须周期刷新；RAS/CAS 复用地址线；密度高、便宜，适合主存。
11. SDRAM 按时钟突发传输，DDR 上下沿都传数据使带宽翻倍。
12. 奇偶校验只能检奇数位错、不能纠错；ECC/汉明码靠汉明距离决定检错纠错能力（距离 3 纠 1 检 2）。
13. ECC 把校验位与数据位一视同仁，校验位自身出错也要能处理。
14. FSM 由状态集、次态函数、输出函数构成；$n$ 位状态 → $2^n$ 个状态，可用状态图/状态表/次态方程三种方式表示。
15. Moore 输出只依赖状态、状态多但简单；Mealy 输出依赖状态+输入、状态少但输出随输入变——两者等价可互换。
16. 时钟扭曲（clock skew）会吃掉周期裕量，约束须加上 $t_{skew}$；双向非重叠时钟可替代边沿触发以省电路。
17. 异步输入必须先经两级触发器同步器，否则亚稳态会导致同步失败；亚稳态概率只会趋近于零而不会等于零。
18. FPGA 用 LUT + 可编程互连实现任意逻辑，配置有反熔丝（一次性）与 SRAM（可重配、易失）两类，都依赖 CAD 综合。
19. 进位保留加法把进位链拆开、多操作数先并行相加再一次合并，是高速乘法器的常用技巧。
20. 本附录的知识是第 4、5 章数据通路与控制器设计的基础——尤其状态机、寄存器堆时序与 Verilog 时序建模。


---

**上一章**：[第6章 · 并行处理器：从客户端到云](06.%20并行处理器：从客户端到云.md) ｜ **返回**：[目录](index.md)
