# 《cppreference · 语言核心》笔记

> 来源：cppreference「C++ language」下「Basic concepts」「Expressions」「Preprocessor」「Keywords」「Declarations」「Initialization」「Functions」「Statements」八组在线页面，抓取日期 2026-12-06，页面状态 **C++26**（含已回溯应用的 Defect Report）。原文是**规则条文**，几乎不给例子；本笔记按章重排、逐条补例子、并在 g++ 13.3 上实测验证。
>
> 本目录共 **23 章**（00–22）、正文 **13945 行**（连同本索引共 **14344 行**）。所有结论标注三类来源：`(C++11)` 这类是标准版本标注；标「延伸」的是我补的实践说明；标「实测」的已在 **g++ 13.3 / Ubuntu 24.04 / x86-64 / `-std=c++20`** 上编译或运行验证过。

## 目录

| # | 章 | 覆盖页面 | 行数 |
|---|---|---|---|
| 00 | [基础概念总览](00.%20基础概念总览.md) | Basic concepts（整组入口） | 491 |
| 01 | [字符集、编码与注释](01.%20字符集、编码与注释.md) | Character sets and encodings、Comments、Punctuation、ASCII | 831 |
| 02 | [名字与标识符](02.%20名字与标识符.md) | Names and identifiers | 567 |
| 03 | [类型](03.%20类型.md) | Type、Fundamental types、Elaborated type specifier | 1010 |
| 04 | [对象与对齐](04.%20对象与对齐.md) | Objects、Object representation、Alignment | 824 |
| 05 | [生命周期与临时对象](05.%20生命周期与临时对象.md) | Object lifetime、Temporary object、Storage reuse | 731 |
| 06 | [存储期、链接与 ODR](06.%20存储期、链接与%20ODR.md) | Storage duration and linkage、Definitions and ODR、One Definition Rule | 770 |
| 07 | [作用域与名字查找](07.%20作用域与名字查找.md) | Scope、Name lookup、Qualified / Unqualified lookup、ADL | 626 |
| 08 | [翻译阶段、main 与模块](08.%20翻译阶段、main%20与模块.md) | Phases of translation、The `main` function、Modules | 599 |
| 09 | [UB、as-if 与契约](09.%20UB、as-if%20与契约.md) | The as-if rule、Undefined behavior、Contracts | 646 |
| 10 | [内存模型与数据竞争](10.%20内存模型与数据竞争.md) | Memory model、Multi-threaded executions and data races、`memory_order` | 1234 |
| 11 | [表达式与值类别](11.%20表达式与值类别.md) | Expressions、Value categories、Evaluation order | 369 |
| 12 | [运算符（一）：算术、逻辑、比较与位运算](12.%20运算符（一）：算术、逻辑、比较与位运算.md) | Operator precedence、Arithmetic / Logical / Comparison / Bitwise operators | 457 |
| 13 | [运算符（二）：赋值、访问、调用与条件](13.%20运算符（二）：赋值、访问、调用与条件.md) | Assignment、Increment、Member access、Subscript、Call、Comma、Conditional | 552 |
| 14 | [类型转换](14.%20类型转换.md) | Implicit conversions、Explicit conversions、四个 `*_cast`、User-defined conversion | 417 |
| 15 | [new、delete 与字面量](15.%20new、delete%20与字面量.md) | `new` / `delete` expression、Literals | 477 |
| 16 | [常量表达式](16.%20常量表达式.md) | Constant expressions、`constexpr` / `consteval` / `constinit`、`if constexpr` | 430 |
| 17 | [预处理](17.%20预处理.md) | Preprocessor（`#define` / `#include` / `#if` / `#pragma` / 预定义宏） | 624 |
| 18 | [关键字](18.%20关键字.md) | Keywords、Alternative representations、保留标识符 | 327 |
| 19 | [声明](19.%20声明.md) | Declarations、Specifiers、Declarators | 479 |
| 20 | [初始化](20.%20初始化.md) | Initialization（零/常量/默认/值/直接/拷贝/列表/聚合/引用） | 437 |
| 21 | [函数](21.%20函数.md) | Functions、Default arguments、Overload resolution、Lambda | 542 |
| 22 | [语句](22.%20语句.md) | Statements（`if` / `switch` / 循环 / 跳转 / `try`） | 505 |

## 两组内容的分工

这份目录里的 23 章分两部分，性质不同：

| | 00–10（Basic concepts） | 11–22（语言核心） |
|---|---|---|
| 讲什么 | **地基**：字符、名字、类型、对象、生命周期、链接、查找、UB、内存模型 | **语法与操作**：表达式、运算符、转换、字面量、常量求值、预处理、关键字、声明、初始化、函数、语句 |
| 回答问题 | "这个东西**是什么**、**存不存在**、**能定义几次**" | "这段代码**怎么写**、**按什么顺序算**、**算出来的类型是什么**" |
| 读法 | 背判据、记反例 | 记优先级与转换等级、记语法形式 |
| 例子特征 | 大量 `sizeof` / `decltype` / 地址 / 汇编 | 大量重载决议、初始化形式、控制流 |

**两组共用同一条"实体生命线"**：11–22 讲的是"怎么写"，但每一条规则最终都落回 00–10 的定义上。比如 `decltype((x))` 得 `int&`（11 章），根子是"`x` 是 lvalue"（11 章 §2）；而"lvalue 有身份"这件事的物理含义是"它指称一个对象"（04 章）。

## 这一组页面为什么值得单独整理

- **它是整部 C++ 的"地基 + 操作手册"**。后面的 classes、templates、exceptions 全都假设你已经接受这些定义与语法。跳过它去读别的，会在"为什么这里不能这样写"上反复卡住。
- **它横跨编译期与运行期**。字符集、名字、类型、查找、重载决议是编译期；对象、生命周期、内存模型、求值顺序是运行期。混在一起读会觉得像一堆不相干的定义，按"一条实体的生命线"串起来才顺。
- **它的规则几乎都是判定性的**（"是不是""允不允许"），不是操作性的（"怎么做"）。正确读法是**背判据、记反例**，不是记流程。
- **原文几乎不给例子**。这是整理成笔记的主要动机：cppreference 一句 "A memory location is either an object of scalar type that is not a bit-field or a maximal sequence of adjacent bit-fields all having nonzero width"（C++26 改为"对象表示所占存储"的措辞）背后，藏着"同一 struct 内相邻位域并发写可能构成数据竞争、被零宽位域分隔后则不会"这种能直接坑到人的结论——**只有自己写代码跑一遍才知道**。

## 全书骨架

一条实体从源码走到运行期，先穿过 00–10 的"存在规则"，再用 11–22 的"写法规则"操作它：

```text
源文件
└─ 08 翻译阶段：字符 → 预处理记号 → 记号 → 翻译单元
    ├─ 17 预处理：宏怎么展开、条件编译怎么选、头文件怎么搜
    └─ 01 字符集/编码：一个字符到底占几个字节、注释在哪一步被删
        └─ 02 名字：标识符怎么拼、哪些是关键字（18）、哪些保留给实现
            └─ 03 类型：这个名字被声明成什么类型（19 声明）
                └─ 04 对象：运行期那块存储长什么样、怎么对齐、有什么子对象
                    ├─ 05 生命周期：它什么时候开始存在、临时对象活多久
                    │   └─ 20 初始化：诞生时怎么给初值
                    ├─ 06 存储期/链接/ODR：能活多久、能被哪几个 TU 看见、能定义几次
                    └─ 07 作用域/查找：这个名字在源码的哪个位置可见、找到的是哪一个
                        ├─ 11–14 表达式：怎么算、结果是什么值类别、怎么转类型
                        │   └─ 15 字面量：常量本身是什么类型
                        │       └─ 16 常量表达式：能不能挪到编译期算
                        ├─ 21 函数：怎么调用、多个候选怎么选
                        └─ 22 语句：怎么控制流程
                            └─ 09 UB/as-if：违反上面任何一条的后果，以及编译器能改写多少
                                └─ 10 内存模型：多个线程同时碰它时，还剩哪些保证
```

## 要点速览

### 第 00 章 · 基础概念总览

- 五个最容易混的词必须一次分清：**entity**（实体）、**name**（名字）、**declaration**（声明）、**definition**（定义）、**object**（对象）。**§1 收录了 `entity`/`name`/`declaration`/`definition`/`variable`/`object`/`value`/`value category`/`reference`/`type` 的 N4950 英文原文 + 中文直译 + 条款号**，并标出 C++26 草案改写过的地方；初学建议先通读 §1。
- **声明引入名字，定义给实体以内容**；不是所有声明都是定义（06 章列了 18 种反例）。
- **作用域是编译期的可见范围，生命周期是运行期的存在区间，存储期是存储的最小时长**。三者互不蕴含：函数内的 `static` 变量作用域是块，存储期却是整个程序。
- 全组页面里最常被引用、也最常被引用错的三条：**ODR**（06）、**名字查找**（07）、**UB 与 as-if**（09）。读懂这三条，C++ 的"怪现象"能消掉一大半。

### 第 01 章 · 字符集、编码与注释

- 四套字符集要分开：**源字符集**、**执行字符集**、**基本源字符集**（96 个）、**基本执行字符集**。`'a'` 的值不保证是 97——只有在 ASCII 兼容的执行字符集上才是。
- **code unit 是编码的最小单位**，`char` / `char8_t` / `char16_t` / `char32_t` 各有自己的 code unit 宽度。`u8"中"` 是 **3 个 code unit**，`u"中"` 是 1 个。
- 注释在**翻译阶段 3** 被替换成一个空格，所以 `int/**/x;` 等价 `int x;`，而 `//` 后面的 `\` 会**把下一行也吞进注释**（实测：`#define ABC 1//2134` 里 `ABC` 就是 1）。
- 替代表示（`<:` `:>` `<%` `%>`）是**记号级**的等价物——行为相同但拼写不同（如字符串化结果不同）；三字符组已在 C++17 移除。
- `\u` 通用字符名在标识符里**有额外限制**：不能表示基本源字符集里的字符（`\u0041` 不能当 `A` 用）。
- **§6 从零讲 Unicode**：`U+0000`–`U+10FFFF` 码位空间（含代理区 `D800`–`DFFF` 不用）、UTF-8/16/32 码元宽度、代理对、BOM、超长编码（overlong）禁止、码位 ≠ 字素簇（`é` 可以是 1 或 2 个码位，家庭 emoji 是 7 个码位）；**§7 是 C++ 侧实测**：翻译字符集、UCN、`char8_t`（C++20 新类型，C++17 的 `u8` 字面量还是 `const char`）。

### 第 02 章 · 名字与标识符

- 首字符集合与后续字符集合**不同**：首字符是 `A-Z a-z _` 或 `XID_Start`，后续加 `0-9` 与 `XID_Continue`。
- 三条硬约束：**大小写敏感**、**每个字符都有效**（不截断）、**必须符合 Unicode NFC**。
- 保留（reserved）三种形式：全局命名空间里以 `_` 开头、任何位置含 `__`、以 `_` 加大写字母开头。用了是 **IFNDR**（不要求诊断）。
- `final` `override`（C++11）、`import` `module`（C++20）、`pre` `post`（C++26）**不是关键字**，是"有特殊含义的标识符"，在特定上下文外可作普通名字。
- **`identifier` 与 `name` 不是同义词**：`operator+`、`operator bool` 是 name 但不是 identifier；`MyTemplate<int>` 是 template-id，C++23 起不再算 name。
- 类内使用非静态成员名会被隐式变换为 `this->成员`（或 `(*this).成员`），但**作为成员访问运算符右操作数的成员名不做这种变换**（`d.x` 中的 `x` 不变换）。

### 第 03 章 · 类型

- 类型分 **fundamental**（内置）与 **compound**（组合）。`void` 是 fundamental，但**不是 object type**，也不是 compound。
- 五个横切集合彼此**正交**：object type / scalar type / implicit-lifetime type / trivially copyable / standard-layout。`POD = standard-layout ∧ trivial`，C++20 已弃用。
- **引用类型不带 cv**：`is_const_v<const int&> == 0`；**数组的 cv 会传播**：`is_const_v<const int[3]> == 1`。
- `signed char` / `unsigned char` 是 **narrow character type**，但**不是 character type**（`char`、`wchar_t`、`char8_t`、`char16_t`、`char32_t` 才是）。
- **static type 是编译期的声明类型，dynamic type 是运行期的实际类型**；只有多态对象两者才可能不同。
- **incomplete type 不能 `sizeof`、不能定义对象、不能取成员**，但可以声明指针/引用、可以作函数返回类型。

### 第 04 章 · 对象与对齐

- 对象 = **存储 + 类型 + 生命周期 + 值**。"非静态数据成员不是对象"说的是**被声明的"成员"实体**（C++23 `[basic.pre]` 中 `class member` 与 `object` 并列；C++26 单列 `non-static data member`），对象内部对应的**成员子对象仍是对象**。这两句话说的不是同一件事。
- **object representation**（字节序列）与 **value representation**（决定值的那些位）不同；中间的 padding bits **可以随便改而值不变**。实测：改掉 `struct { char; float; }` 的填充字节，`memcmp` 报不等，但成员值一模一样——**所以别用 `memcmp` 比较结构体**。
- 空基类优化（EBO，Itanium ABI / g++ 实测）让空基类子对象不占额外字节；`[[no_unique_address]]` 把类似优化推广到非静态数据成员。实测 `A_EBO=4` vs `A_NOEBO=8`。标准只规定实现**可以**让空子对象同址/共享存储，并非要求所有 ABI 都按同一布局。
- **地址**：`&x` 得到的是"字节地址"；`std::addressof` 绕过重载的 `operator&`。
- **对齐**：`alignof` 是类型要求，`alignas` 是人为提高。对齐超过 `alignof(std::max_align_t)` 的类型是 **over-aligned**；`new` 直接支持到 `__STDCPP_DEFAULT_NEW_ALIGNMENT__`，超过该阈值（称为 **new-extended alignment**）时才调用 `operator new(size_t, align_val_t)` 重载。`malloc` 两个阈值都不保证。
- **严格别名**：允许的访问类型是 `[basic.lval]/11` 的清单——与对象类型相似的类型、对应的有符号/无符号类型、以及 `char`/`unsigned char`/`std::byte`；C 语言的"含成员的聚合/union"条目不在 C++ 清单里。

### 第 05 章 · 生命周期与临时对象

- **生命周期是运行时属性**，从构造完成到析构**开始**。析构函数体执行期间，对象已经"不在生命周期内"了。
- **临时对象在完整表达式末尾销毁**，多个临时对象**逆序**销毁。
- **生命周期延长只发生在"引用直接绑定到临时对象（或其限定子对象）"时**：`const T& r = T{};`、`const T& r = T{}.m;`（非引用成员）延长；`passThrough(T{})`（传参）不延长，`const T& r = f().get();`（`get()` 返回引用）通常也不延长。
- 实测：返回临时对象的引用会悬垂——`const T& makeBad() { return T("bad"); }` 调用后 `printf` 直接 **Segmentation fault (exit=139)**。
- **storage reuse**：同一块存储可以反复承载不同对象，但只有"原对象**transparently replaceable**"时旧指针/引用才自动指向新对象。
- 提供存储（providing storage）只认 `unsigned char[]` / `std::byte[]`；**`char[]` 不行**。
- C++17 起有 **guaranteed copy elision**：`T x = T{};` / `return T{};` 里的拷贝**保证**被省略。

### 第 06 章 · 存储期、链接与 ODR

- 四种存储期：**static / thread / automatic / dynamic**。`thread_local` 是**每线程一份**，不是每次调用一份。
- **`static` 有五种互不相干的用法**：块内变量（存储期）、命名空间变量/函数（内部链接）、类静态成员（属于类、名字有链接）、成员函数（无 `this`）、匿名 union 的成员约束。
- 块内 `static` 变量是 **no linkage**，不是 internal linkage——这是最常见的口径错误。
- 命名空间作用域的 `const int n = 5;` **默认内部链接**（除非 `extern` 或 `inline`）。
- **ODR 有两条**：单翻译单元内"一个实体只能有一个定义"，全程序内"每个 odr-used 的 inline 实体/模板只能有一个定义"。后者**不做诊断**（IFNDR）。
- 实测：两处 `int shared` 定义 → 链接报 `multiple definition`；两处 `inline int shared = 1;` → 链接通过、是**同一个对象**；两处 `static int shared` → 两个**独立对象**。
- 实测：两处 `inline int shared` 但**初始值不同** → GCC **零诊断**，链接运行"正常"，实际是 IFNDR。

### 第 07 章 · 作用域与名字查找

- **非限定查找是"先到先得"**：找到名字就停，**不会**把外层作用域的同名候选一起拿来重载。
- 类定义里的查找**只看使用点之前**（实测 `int a[i]` 里 `i` 尚未声明 → 错误）；但**成员函数体、默认实参、默认成员初始化器、异常规格**看整个类范围。
- 多基类查找会把**所有基类的 lookup set 合并**再判歧义。静态成员、嵌套类型、枚举器在多份非虚基类里出现**不歧义**；非静态成员**歧义**。
- **injected class name**：类模板内部 `C` 就是 `C<T>`。
- **限定调用 `b.B::foo()` 是静态派发**，不走虚函数。实测输出 `B::foo`。
- **ADL** 只对**函数名**生效、只看**关联命名空间**。实测：`g(32)` 里 `f(t)` 调的是 `f(char)` 而不是 `f(int)`——因为 `int` 没有关联命名空间，ADL 不贡献候选，非 ADL 只看到定义点的 `f(char)`。
- 模板**两阶段查找**：非依赖名字在第一阶段（定义点）绑定，依赖名字在第二阶段（实例化点）绑定。依赖基类的成员必须写 `this->` 或 `Base<T>::`。

### 第 08 章 · 翻译阶段、main 与模块

- **当前 C++26（CWG 3094）是八个翻译阶段**（C++20/23 N4950 原版为九个）。关键顺序：**阶段 2 的行拼接在阶段 3 的注释识别之前**——所以 `// ... \` 会把下一行吞进注释；BOM 在阶段 2 删除，UCN 在阶段 3 识别（C++23 起）。
- **maximal munch**（最长匹配）是阶段 3 把字符拆成预处理 token 的规则；`<::` 等特例也在这一步生效。
- 相邻字符串字面量在**阶段 5** 确定共同 encoding-prefix 并拼接（C++23 N4950 原版是阶段 5 定前缀、阶段 6 拼接）；`""` 与 `u8""` 拼接的结果类型有专门规则。
- **模板实例化在主流实现里没有独立的"实例化单元"**，它发生在需要该类型的翻译单元里。
- `main` 标准要求允许两种形式（`int()` 与 `int(int, char**)`），实现可另加第三种（实现定义）；`int main()` 与带两参数形式是两种独立类型，不存在"无参数形式等价于 argc==0/1"。
- **`argv[argc]` 保证是 `nullptr`**（实测 `argv[argc] == nullptr ? 1` → 1）。
- `main` 不写 `return` 等价 `return 0`；但 `main` **不能**声明为 `inline`/`static`/`constexpr`，**不能被表达式命名**（不能调用、不能取地址、不能用于 `typeid`/`decltype`），也不能重载/是协程/挂到具名模块。
- **模块（C++20）**：`module`/`import` 是特殊含义标识符，`export` 是关键字；`export module M;` / `import M;`。GCC 13.3 实验性可用（`-fmodules-ts`，产物 `gcm.cache/M.gcm`），启用后 `__cpp_modules` 为 `201810L`，但仍属实验性。

### 第 09 章 · UB、as-if 与契约

- **行为的六档**：ill-formed（必须诊断）、IFNDR（不必诊断）、implementation-defined（必须文档化）、unspecified（不必文档化）、erroneous（C++26，被鼓励诊断）、undefined（无任何限制）。
- **as-if 规则**给编译器"任何改写"的权力，边界是 `[intro.abstract]` 定义的可观察行为：标准列三项，cppreference 另加 `FENV_ACCESS ON` 时的浮点环境一项，并非"只有五项/四项"。
- **编译器的核心假设是"UB 不发生"**。所以 `x + 1 > x` 被编成 `return 1`（实测汇编 `mov $0x1,%eax`）。
- 实测：越界循环在 `-O0` 返回 **0**、在 `-O2` 返回 **1**。同一源码、同一输入、两个结果——"能跑 ≠ 正确"最硬的证据。
- 实测：把 `bool` 的字节改成 10，`-O2` 下函数返回 **11**（`mov $0xb,%eax`），既不是 0 也不是 1。
- **UBSan 抓不到已被优化掉的 UB**；`-pedantic-errors` 是必要的（`sizeof(void)` 在默认配置下只给 warning）。
- **契约（C++26）**：`pre` / `post`（有特殊含义标识符）与 `contract_assert`（关键字），四种评估语义（`ignore` / `observe` / `enforce` / `quick-enforce`）；契约不属于函数类型/签名。GCC 13.3 **不支持**（只到 `-std=c++23`）。

### 第 10 章 · 内存模型与数据竞争

- **memory location 只有两种**：非位域的标量类型对象，或**同一 struct 中相邻非零宽位域的最大序列**（被零宽位域、非位域或嵌套 struct 隔开就不属同一序列）。相邻两个普通成员是两个 location；满足条件的相邻两个位域才是一个。
- 实测：两个线程写同一结构体的不同位域，TSan 报 `Write of size 1` 竞争；换成两个相邻 `unsigned char` 成员就**一次都不报**。
- **数据竞争五条件**：可能并发 + 一处写 + 同一 location + 至少一方非原子 + 无 happens-before。缺一不可。
- **数据竞争 = UB**，不是"读到旧值"。实测 4 线程各 50 万次 `++plain`，三次运行得 1979826 / 1980551 / 1966707——**每次少的量都不同**。
- **两个线程都写同一个 `atomic` 不是竞争**，因为有所有线程认同的**修改序**。
- 序关系是**单向包含**：`sequenced-before` ⊂ `happens-before`；跨线程的 happens-before 靠 `synchronizes-with` 撑起来——release 操作与读到其值（或其所引领 release sequence 中任一值，含 RMW）的 acquire 操作同步。
- **实测 Dekker（store-load 重排）**：relaxed 版 500 万轮出现 **709～3770** 次 `r1==r2==0`；seq_cst 版**始终 0**。耗时 0.130 s vs 1.058 s（**8.1 倍**）。第一次实验 0/200000 是**假阴性**——每轮新建线程，`thread` 构造与 `join` 自带的 happens-before 把窗口夹死了。
- **本机指令实测**：`relaxed`/`release` store = `mov`；**`seq_cst` store = `xchg`**；三种 load 全是 `mov`；三种 RMW 全是 `lock xadd`。
- **`volatile` 不是同步**：实测 4 线程各 30 万次，`volatile` 只得到 1151126（期望 1200000）。它真正的作用是"每次访问都真发生、不合并不删除"（实测 5 次写保留 5 条 `mov`，普通变量折叠成 1 条）。
- **`atomic<T>` 要求 T 可平凡复制**（`atomic<std::string>` 编译失败）；大于平台原子宽度时退化成内部锁，要 `-latomic`；**`atomic_flag` 是唯一保证 lock-free 的**。

### 第 11 章 · 表达式与值类别

- 表达式结果的属性有两条：**类型**（编译期定）与**值类别**（也是编译期定）。值类别不描述"值是多少"，描述"**身份**与**可移动性**"。
- 三个值类别：**lvalue**（有身份、不可移）、**xvalue**（有身份、可移）、**prvalue**（无身份、可移）。合并名：glvalue = lvalue + xvalue，rvalue = prvalue + xvalue。
- 判定唯一可靠办法是 `decltype((e))`：`T&` → lvalue，`T&&` → xvalue，`T` → prvalue。注意**双括号**。
- `decltype(e)` 对**无括号 id-expression 与成员访问**取声明类型；`decltype(auto)` 用的正是 `decltype` 规则（不是另一套推导），所以 `decltype(auto) x = (x)` 与 `decltype(auto) y = x` 可能差一个引用。
- **`S{}.m` 是 xvalue**（对象 prvalue、成员非静态数据成员）；`s.m` 是 lvalue。**字符串字面量是 lvalue**，其他字面量是 prvalue。
- **三档关系**：sequenced-before（同一线程内的先后关系；同一表达式内并非任意两项都有序）/ indeterminately sequenced（有先后但谁先 unspecified、不交叠）/ unsequenced（可交错）。第二档合法，第三档涉及同一内存的冲突读写就是 **UB**。
- C++17 起函数实参是 **indeterminately sequenced**，`f(i++, i++)` **不再是 UB**，但仍未指定。实测 g++ 从右往左，`printf("%d %d %d", i++, i++, i++)` 打出 **`2 1 0`**。
- **`a[i] = i++` 在 C++17 前是 UB，C++17 起良定义**（赋值规定右操作数先于左操作数）；C++17 起 `v[i++] = v[i++] + 1` 也同理有定义。
- **实测**：`printf("%d %d", a = 3, b)` 的 `b` 打出旧值 0——同一实参表里别混副作用与对它的读取。

### 第 12 章 · 运算符（一）

- **优先级 17 级**（C++20），一元、条件、赋值三类按优先级表从右向左结合，其余左结合。优先级决定括号位置，**从不决定求值顺序**。
- 三条历史包袱：**`<<` 低于 `+`**（`1 << 2 + 3 == 32`）、**`&` 低于 `==`**、**`,` 最低**。位运算与比较混用一律加括号。
- **整型提升先于算术转换**。`char`/`short`/`bool` → `int`（值域装得下时）。`sizeof(c + 1) == 4`。
- **`unsigned short + int` 得 `int`**，判据是**值域包含**，不是符号。
- **有符号与无符号混合**：若无符号类型转换秩不低于有符号类型，则有符号操作数转成无符号；若更宽的有符号类型能表示无符号的全部值，则反过来转成有符号。`1u > -1` 为 **false**（`-1` 转成无符号大数）。
- **无符号溢出回绕（定义良好）**，**有符号溢出 UB**。`-INT_MIN`、`INT_MIN / -1`、`abs(INT_MIN)` 全是 UB。
- **整数除法向零截断**（C++98 起口径；CWG 614 作为 DR 回溯），余数符号**随被除数**：`-7 % 2 == -1`；恒等式 `(a/b)*b + a%b == a`。
- **整数除零 UB**；浮点除零在标准语言层面同样是 UB，`±inf`/`nan` 只是 IEC 559 实现的典型结果。
- **移位量为负或 ≥ 结果位宽是 UB**；实测 `1u << 32 == 0`（x86 取低 5 位），不可依赖。`1 << 31` 自 CWG 1457（DR，回溯 C++98）起良定义；C++20 起负数左移也良定义，负数右移在 C++20 起定义为向负无穷取整（此前实现定义）。
- 比较结果是 **`bool`**（`sizeof == 1`），不是 `int`。**关系运算符不能连写**：`1 < x < 3` 恒真。
- **`<=>` 返回三种 ordering**（都 1 字节）：整数 → `strong`，浮点 → `partial`（NaN 不可比）。`a < b` ≡ `(a <=> b) < 0`。
- **短路**：`&&`/`||` 保证左操作数先求值并按其结果决定是否求值右操作数；`&`/`|` 两边都求。顺序保证并非 `&&`/`||` 独有（`?:`、逗号等也有各自规则），空指针检查通常用 `p && ...`。

### 第 13 章 · 运算符（二）

- **内建赋值返回左操作数（lvalue）**，故 `(a=b)=c` 合法；重载的 `operator=` 返回类型由声明决定（惯例返回左值引用）。赋值**右结合**，`a=b=c` 是 `a=(b=c)`。
- **`a op= b` 只对 `a` 求值一次**——这是它相对 `a = a op b` 的唯一实质差别，也是 `v[i++] += 1` 安全的根据。
- **赋值 ≠ 初始化**：`T x = y;` 走构造，`x = y;` 走 `operator=`。
- **`++x` 是 lvalue，`x++` 是 prvalue**；`(++x)=1` 合法，`(x++)=1` 不合法，`(x++)++` 编译失败。
- **重载后置 `++` 通常要保存旧值，因而多一次拷贝/构造**（返回类型由重载决定，并不强制必须拷贝）；循环里**默认写前置**。
- **`operator->` 递归**直到拿到裸指针：实测 `Outer::operator->` → `Mid::operator->` → 成员。
- **`.*` 不可重载，`->*` 可以**；成员指针表示/大小是实现定义（常实现为偏移/槽号），类型绑定到所属类。
- **内建 `a[b]` ≡ `*(a+b)`**，故 `2[arr]` 合法；`operator[]` 可由类重载成任意返回类型，标准库容器通常提供 const/非 const 两版（库约定而非语言强制），C++23 起可多参数（`m[1,2]` 的逗号是**参数分隔符**）。
- **保证顺序的二元运算符不止逗号**：内建逗号左先右后取右值；`&&`/`||` 短路求值；`?:` 只求值选中的分支。**重载 `operator,` 失去顺序保证**，**重载 `&&`/`||` 失去短路与顺序**（实测两个操作数都求值）。
- 条件运算符类型规则（`[expr.cond]`）：同类型同值类别的 glvalue → 原样；两臂均为 glvalue 但值类别/类型不同、或混合类别 → 通常 prvalue；类类型按转换/继承关系合并；一臂 `void` → `void`；一臂 `throw` → 另一臂的值类别；一臂空指针、另一臂指针/空指针常量 → 指针；都不适用则 ill-formed。
- **混入 prvalue 后标量结果通常无 cv**（实测 `true ? const int : int` 的 `is_const == 0`）；但同值类别的 glvalue 分支保留 cv 合并结果，`throw` 分支保留另一臂的类别/cv。

### 第 14 章 · 类型转换

- **隐式转换序列 = 标准转换 + 最多一个用户定义转换 + 标准转换**。两个用户定义串不起来（`A → int → C` 不行）。
- **标准转换序列**按 `[conv.general]/1` 分四段：① 左值到右值/数组到指针/函数到指针；② 提升与数值/指针/成员指针/布尔转换；③ 函数指针转换；④ 限定转换。另有临时物化转换（`[conv.rval]`）。
- **数组退化三个例外**：`sizeof`、`&`、引用绑定（含 `auto&`）。实测 `sizeof(arr)=12` 而 `sizeof(+arr)=8`。
- **浮点转整数截断向零，越界是 UB**（不是饱和）。
- **派生到基的指针转换会调整地址**。多继承下偏移不为 0（实测 `D* → B2*` 偏移 **16 字节**）。
- **四个 cast 各管一段**：`static` 管"相关类型"，`dynamic` 管"多态"，`const` 管"cv"，`reinterpret` 管"位"。
- **`static_cast` 拒绝兄弟基类转换**（实测 `invalid static_cast`），且**向下转换不验证**。
- **`dynamic_cast` 需要多态类**；指针版失败给 `nullptr`，引用版失败抛 `std::bad_cast`。
- **`const_cast` 只改 cv**，对真 `const` 对象写是 UB（实测写 `*wipe = 7` 后读回仍是 7，编译器常量折叠）。
- **`reinterpret_cast` 有多项保证**：指针↔足够大的整数、对象指针↔不同对象指针（对齐足够时往返）、函数指针↔不同函数指针（值不变）、空指针值映射为空指针值等；函数指针↔对象指针只是 conditionally-supported。类型双关优先用 `std::bit_cast`。
- **C 风格 cast 按固定顺序尝试** `const_cast` → `static_cast` → `static_cast`+`const_cast` → `reinterpret_cast` → `reinterpret_cast`+`const_cast`，取第一个能解释的；因此可能静默落到 `reinterpret_cast`，不推荐。
- **`{}` 禁止窄化**：`int x{3.9}` 编译失败，`int x = 3.9` 通过。窄化按 `[dcl.init.list]/7` 的清单判定（含指针/成员指针→`bool`），仅当常量表达式能无损表示等例外才允许。
- **`explicit operator bool` 只在语境转换生效**：`if (e)` 可以，`bool b = e;` 不行。

### 第 15 章 · new、delete 与字面量

- **`new` 是表达式**，按"分配 → 构造 → 返回"三步走；构造抛异常时**自动释放已分配的存储**。
- **`new int` 默认初始化（不写初值），`new int()` 值初始化为 0**。实测读前者得到垃圾值；C++26 起读未初始化标量的具体后果按 indeterminate/erroneous 区分。
- **数组 `new` 的实现可附加未指定开销**。实测 g++/Itanium ABI 下 `NonTrivial[10]` 的 `q-8` 读到 **10**、`Trivial[10]` 没有该 cookie——这是 ABI 约定，不是标准保证。
- **`delete` 先析构后释放**；**`delete nullptr` 是合法空操作**，但是否调用释放函数由实现决定（unspecified）。
- **`delete` 与 `delete[]` 不匹配是 UB**，且常常"看起来正常"，等下一次 `new` 才炸。
- **`delete` 基类指针必须有虚析构**。实测无虚析构时派生类析构完全没被调用。
- **placement new 不分配**，因此**不能 `delete`**，必须显式 `p->~T()`。
- **`__STDCPP_DEFAULT_NEW_ALIGNMENT__ == 16`**；over-aligned 靠 C++17 的 `align_val_t` 重载保证。
- **overcommit 会让大 `new` "成功"**。要测 `bad_alloc` 必须 `ulimit -v`。
- **整数字面量按进制/前缀从候选类型表选类型，不是"自动升级"**：十进制只用有符号候选，十六进制等还允许无符号候选；都不匹配才可能用扩展整型，若仍无表示则 ill-formed（如 `0x100000000` 在 LP64 是 `long`，在 LLP64 是 `long long`）。
- **前导 `0` 是八进制**：`010` 是 8，`08` 编译失败，**没有任何警告**。
- **`sizeof(1.0L)` 在 Linux 是 16，在 Windows 是 8**；十六进制浮点 `0x1.8p1` 的指数是二进制的。
- **`sizeof('a')` 在 C++ 是 1（`char`），在 C 是 `sizeof(int)`**；多字符字面量是 conditionally-supported，类型 `int`，值实现定义。
- **相同字符串字面量的地址可能相同也可能不同**（实测 g++ 合并）；**不能改字符串字面量内容**（只读段）。
- **UDL 必须在命名空间作用域定义**，后缀必须以 `_` 开头。

### 第 16 章 · 常量表达式

- **常量表达式的判据是"求值过程合法"**，不是"写了 `constexpr`"。核心禁令：**无 UB、不读不确定值、不碰运行期状态**。
- **`constexpr` 是"可以在编译期"，不是"必须在编译期"**；`consteval` 是"必须在"；`constinit` 是"必须常量初始化但可写"。
- **`const` ≠ `constexpr`**：`const int y = f();` 是 `const` 但不是常量表达式，不能当数组维度。
- **C++11 的 `constexpr` 只能一句 `return`**；C++14 起允许局部变量、循环、多 `return`。
- **`if constexpr` 只在模板实体实例化时使被丢弃分支不被实例化**；非模板上下文中两分支仍做语法/语义检查。
- **`constexpr` 虚函数从 C++20 起可用**。
- **编译期求值有硬上限**：递归深度默认 **512**、操作数约 **3355 万**。实测 `depth(511)` 通过、`depth(512)` 报 `constexpr evaluation depth exceeds maximum of 512`。
- **常量表达式禁止**：`reinterpret_cast`、`volatile` 读写、`goto`、`asm`、未捕获的 `throw` 等；`dynamic_cast`/`typeid` 是条件禁止（仅当作用于动态类型为 constexpr-unknown 的多态 glvalue 时）。
- **`is_constant_evaluated()` 不要求必须写在 `if` 条件里**：可存入 bool 或在任何 manifestly constant-evaluated 表达式语境中判断；C++23 的 `if consteval` 更直观（实测 `-std=c++23` 下 `__cpp_if_consteval == 202106`，`-std=c++20` 下未定义）。
- **`constexpr` 容器只能作中间值**：编译期分配的内存必须在同一次常量求值内释放。

### 第 17 章 · 预处理

- **预处理是独立一遍文本变换**（阶段 4），在语法分析之前。**只认记号，不认类型/作用域/重载**。
- **C++26 共 16 个带名字的 `#` 指令**：`#define` `#undef` `#include` `#embed` `#if` `#ifdef` `#ifndef` `#elif` `#elifdef` `#elifndef` `#else` `#endif` `#line` `#error` `#warning` `#pragma`（`#embed` 是 C++26，`#elifdef`/`#elifndef`/`#warning` 是 C++23；C++26 翻译阶段为八个）。
- **宏是记号替换，不是函数调用**。`SQ(1+2)` 得 **5**；双重括号后得 9。
- **多重求值是宏的固有缺陷**：实测 `SQ(i++)` 让 `i` 加两次，`MAX(x++, y)` 让 `x++` 出现两次。
- **`#` 阻止参数展开**（`STR(__LINE__)` 得 `"__LINE__"`），**`##` 直接拼记号**。要"先展开再操作"必须两层宏（`XSTR` 套 `STR`）。
- **宏不能递归**，靠"涂蓝"机制保证终止。
- **多语句宏用 `do{}while(0)`** 包住，否则在 `if/else` 里断链。
- **`__VA_ARGS__` 至少一个实参**；`##__VA_ARGS__` 是 GNU 扩展，标准方案是 C++20 的 `__VA_OPT__`。
- **`#include <...>` 走实现定义的 header search，`#include "..."` 先走实现定义的 source file search，失败则回退 header search**；"先搜当前目录"只是常见实现行为，不是标准规定。`#pragma once` 不是标准，include guard 才是。
- **`#if` 里剩余标识符替换为 0（`true`/`false` 例外，保留为布尔字面量）**，所以 `#if FOO` 与 `#if defined(FOO)` 不等价（`#if FOO + 1` 恒真）。**永远写 `defined`**。
- **`#if` 里不能用 `sizeof`/cast/浮点/函数调用**；`#if 1/0` 是编译错误。
- **`__func__` 不是宏**，是函数内的 `static const char[]`。
- **`__DATE__`/`__TIME__` 破坏可复现构建**。
- **判特性看 `__cpp_xxx` 宏，不看编译器版本号**。实测 gcc 13 的 `__cpp_modules` **未定义**。
- **宏只剩四个正当用途**：条件编译、`#`/`##`、include guard、需要 `__FILE__`/`__LINE__` 的日志/断言。

### 第 18 章 · 关键字

- **C++26 关键字表共 93 项**：82 个普通关键字（C++98 63 + C++11 10 + C++20 8 + C++26 1）加 11 个替代表示；另有 4 个 TM TS 关键字不计入。C++23 则为 92 项。
- **11 个替代记号是关键字不是宏**：`and and_eq bitand bitor compl not not_eq or or_eq xor xor_eq`，**不能作标识符**。
- **`final` / `override` 不是关键字**，是"有特殊含义的标识符"（实测 `int final = 1;` 合法）。所以 `override` 拼错不会报"未知关键字"，而是悄悄失去语义。
- **`import` / `module` 是有特殊含义的标识符**（C++20），不是关键字；只在模块声明等特定上下文有语义（`int module = 1;` 合法）。`pre`/`post`（C++26）同理。
- **`auto` 是含义被根本改变的关键字之一**：C++98 是存储类（且只能用于局部变量），C++11 起是类型占位符。实测同一行 `auto int x = 5;` 在 C++98 通过、C++20 报 `two or more data types`。`export`/`throw` 等也改过含义，并非唯一。
- **`export` 三起三落**：C++98 模板导出 → C++11 弃用 → C++20 复用为模块导出。
- **`throw` 的"动态异常规格"已从 C++17 移除**；**`register` 从 C++17 起不再是存储类说明符**（关键字保留但未使用）。
- **`char8_t` 是独立类型**，不是 `unsigned char` 的别名（实测 `is_same` 为 0）。
- **保留标识符三层**：全局命名空间 `_` 开头 / 任何位置 `__` 或 `_`+大写、标准库专用名。违反保留规则是 **IFNDR**（ill-formed, no diagnostic required），不是 UB；编译器通常不报错。
- **同一关键字有多种角色**：`static`（五义）、`const`（四义）、`inline`（函数/变量/命名空间）、`using`（声明/别名/基类引入）、`template`（声明/消歧/模板模板参数）。

### 第 19 章 · 声明

- **声明 = 说明符序列 + 声明符列表 + `;`**。多个声明符**共享说明符**，但 `*`/`&`/`[]`/`()` 属于各自的**声明符**。
- **`int* p, q;` 里 `q` 是 `int`**。建议一行一个声明。
- **说明符顺序自由**：`static const int`、`const static int`、`constexpr static int` 全部等价（实测）。
- **`constexpr` 用于对象声明时隐含 `const`**（用于函数等不隐含）；`constinit` 不隐含 `const`。
- **非法组合**：`extern static` 报 `static specifier conflicts with extern`。
- **`typedef` 不能模板化，`using` 别名可以**。
- **后缀 `[]`/`()` 比前缀 `*`/`&` 结合更紧**：`int* p2[3]` 是数组（24 字节）、`int (*p3)[3]` 是指针（8 字节）。
- **声明符按 `ptr-declarator`/`noptr-declarator` 递归文法解析**；"由内向外/螺旋"只是阅读技巧，不是标准规则。工程上**用 `using` 拆层**更好。
- **成员指针不是普通地址**，标准只规定它标识成员，表示与大小实现定义（常实现为偏移/槽号），必须配合对象用。
- **most vexing parse**：`Widget w(Timer());` 是**函数声明**。gcc 给 `-Wvexing-parse` 并建议换花括号。
- **结构化绑定（C++17）**：`auto [a,b]` 先拷贝/移动初始化一个隐藏对象，`a`/`b` 是该对象成员的别名；`auto& [a,b]` 则绑定原对象（实测改前者不影响原对象）。

### 第 20 章 · 初始化

- **初始化与赋值是两个动作**：`T x = v;` 在声明里是**初始化**（走构造函数），`x = v;` 是**赋值**（走 `operator=`）。`=` 符号两处含义不同。
- **`int x();` 是函数声明**，不是变量。花括号 `int x{};` 彻底消除歧义。
- **七种语义按上下文依次套用**：静态/线程存储期先判断能否**常量初始化**（能则不再零初始化，C++17 起两者互斥）→ 否则**零初始化** → 再按语法走默认/值/直接/拷贝/列表。
- **`T x;` 有三种行为**：局部标量默认初始化（不写值），局部类调默认构造，静态存储期先零初始化（若未常量初始化）。
- **读未初始化标量**：C++26 前通常 UB；C++26 区分 indeterminate/erroneous 值（普通块变量为 erroneous behavior，带 `[[indeterminate]]` 等为 UB）。实测 `-ftrivial-auto-var-init=pattern` 用 `0xFE` 字节填充（`int` 变成 `-16843010`），`=zero` 填 0；这是实现加固选项，不改变语言层面的"未初始化"语义。
- **`{}` 的两条特殊规则**：① 若存在**可行的** `initializer_list` 构造函数则优先（实测 `vector<int> v{3,5}` 是 **2 个元素**，`v(3,5)` 是 3 个 5）；② **禁止窄化**。
- **聚合初始化剩余成员"值初始化"**（补 0，不是不确定）。
- **聚合体条件（C++20）**：无用户声明或继承的构造函数、无私有/保护非静态数据成员、无虚函数、无虚基类。
- **C++14 起聚合可有默认成员初始化器**；**C++20 起有指定初始化器**（必须按声明顺序，跳过的成员值初始化）。
- **花括号省略（brace elision）在 C++98 的 `= {…}` 聚合初始化中就允许**；C++11 的列表初始化最初因措辞只允许 copy-list 形式，CWG 1270 修正后 `T x{…}` 也统一允许（GCC 按 DR 回溯，C++11 模式也接受单括号）。
- **`std::array` 的 `{{1,2,3}}`** 在 C++11 必需，C++14 起单括号也行。
- **静态初始化顺序问题**：不同 TU 的动态初始化顺序**未指定**。解法：常量初始化 / `constinit` / 函数内静态变量 / 合并 TU。

### 第 21 章 · 函数

- **函数类型由返回类型 + 参数类型决定**，参数名不参与；`noexcept` 是 C++17 起函数类型的一部分且不参与重载；成员函数的 cv/ref 限定既属于类型也可参与重载，返回类型不能用来重载。
- **数组参数退化成指针**：实测调用方 `sizeof == 40`、函数内 **8**、引用版 40。
- **默认实参三条规则**：同一作用域同一参数只定义一次、从右往左连续、**不能引用同一参数表的其他参数**（实测报 `may not appear in this context`）；后续声明可为别的参数追加默认实参。
- **`auto` 返回类型按模板推导剥引用与 cv**；要保留引用用 `decltype(auto)`，其规则是 `decltype`（括号/无括号表达式决定 `T&`/`T&&`/`T`），不是"括号决定一切"。
- **RVO 强制（C++17）、NRVO 非强制**。
- **重载决议三步**：候选 → 可行 → 最佳。排序看**每个实参的转换序列等级**：**精确匹配 > 提升 > 转换**。
- 实测 `f('a')` 选 `f(int)`（`char→int` 是提升，`char→double` 是转换）；`f(3.14f)` 选 `f(double)`。
- **`nullptr` 撞多个指针重载会歧义**（实测 `ambiguous`）。
- **名字隐藏 ≠ 重载**：派生类同名函数**隐藏基类全部同名重载**（实测 `D d; d.f(1)` 编译失败），要 `using B::f;`。
- **非模板优先于模板**；**更特化的模板优先**；SFINAE 剔除失败候选。
- **lambda 是编译器生成的类**：按值捕获通常体现为非静态数据成员（引用捕获是否占成员由实现决定，init-capture/`this` 另有规则）。实测 `[a,b]` → `sizeof 8`、`[&a,&b]` → 16。
- **`operator()` 默认 `const`**，改捕获副本要 `mutable`；**按值复制 lambda 会复制状态**。
- **`[=]` 不捕获全局变量**（实测直接读到 100）。
- **无捕获 lambda 可转函数指针**；`std::function` 用类型擦除，代价 **32 字节 + 一次间接调用**。
- **`main` 返回值隐含 `return 0`**，不能 `inline`/`static`/`constexpr`，不能重载。

### 第 22 章 · 语句

- **语句是执行单元，没有值**；表达式是求值单元。
- **语句分类（`[stmt.pre]`）**：标签语句、表达式语句（空语句 `;` 是其特例）、复合语句、选择语句、迭代语句、C++26 扩展语句（`template for`）、跳转语句、C++26 断言语句（`contract_assert`）、声明语句、`try` 块；属性是语句前缀，不是独立类别。
- **`if (x);` 是最常见的笔误**：空语句被 `if` 拿走，后面那条语句**无条件执行**。
- **dangling else**：`else` 配**最近的未配对 `if`**，与缩进无关（实测 `a=1,b=0` 打印"else 属于内层 if"）。
- **`if` / `switch` 的初始化语句（C++17）**：变量作用域限于整个语句（含 `else`）。
- **`switch` 的 `case` 标签必须是转换成条件调整后类型的常量表达式**，转换后的值不能重复，`default` 至多一个。
- **`switch` 漏 `break` 会贯穿**（实测 `classify(1)` 返回 200）。C++17 起用 `[[fallthrough]]` 声明意图。
- **`switch` 里声明变量要用 `{}` 包住**，否则可能报"crosses initialization"。
- **`break` 只跳最内层**；**`switch` 里的 `break` 只结束 `switch`**，不结束外层循环。
- **range-for 的临时对象寿命延长**（靠 `auto&& __range`），`for (int v : makeVec())` 安全。
- **C++23 前 `for (auto x : f().member)` 可能悬垂**——中间临时对象不被延长。
- **`goto` 不能跳过带初始化的变量声明**（实测 `crosses initialization of 'int bad'`），但可跳过**真空初始化**（vacuous initialization，如无初始化器的标量 `int bad;`）；也不能进出 `try` 块。正当用途是跳出多层循环。
- **`return local;` 隐式移动**，**别手写 `std::move`**（会阻止 NRVO，更慢）。
- **`catch` 按书写顺序匹配**，派生类异常要在基类**之前**，`catch (...)` 放最后。按值捕获会**切片**，永远用 `const T&`。

## 怎么读

1. **第一次读，按 00 → 03 → 04 → 05 → 06 的顺序**。这是"一条实体"的顺序：先知道类型是什么，再知道对象怎么存在、活多久、能被谁看见。01、02、17、18 可以当查阅章，遇到"这个字符/这个名字/这个宏/这个词到底合不合法"再回头。
2. **07 与 03 要连着读**。类型决定"能做什么"，查找决定"这个名字指的是哪个实体"——`int a[i]` 那种"看上去该编译过"的代码，错的往往是查找不是类型。
3. **09 与 10 是"后果章"**。前八章讲规则，这两章讲违反规则的后果（UB）和多个线程同时违反时的后果（数据竞争）。**读完前八章再读它们。**
4. **11–16 是"表达式链"，要从头顺着读**：11 讲值类别（一切的基础）→ 12/13 讲运算符 → 14 讲转换 → 15 讲字面量与 `new` → 16 讲常量求值。11 章的值类别概念在后面五章反复出现，跳过它就处处卡。
5. **19 → 20 → 21 → 22 是"声明—初始化—调用—控制流"的生长顺序**。19 讲"怎么引入一个名字"，20 讲"引入时怎么给初值"，21 讲"引入后怎么调用它"，22 讲"调用之外怎么控制流程"。
6. **17 与 18 是"横向查阅章"**，独立于主线，随时可跳。
7. **每章的「小结与易错点」都是断言式编号列表**，可以当自测题：遮住正文，看编号能不能自己说出理由。
8. **所有标「实测」的结论都给了完整代码 + 真实输出**。想复现就照抄——注意 TSan 在 WSL 里要 `setarch $(uname -m) -R` 关 ASLR，大 `atomic` 要加 `-latomic`，测 `new` 失败要 `ulimit -v`。
9. **GCC 13.3 的能力边界**：最高 `-std=c++23`，没有 contracts，不支持 `-std=c++26`，`is_implicit_lifetime` 未提供，`atomic_flag::is_lock_free` 未提供，`__is_trivially_copyable` 对 deleted 拷贝构造的判断与标准字面要求不符，`store` 传 `memory_order_acquire` 只 warning（加 `-Werror` 才报错），`__cpp_modules` 仅在 `-fmodules-ts` 下定义为 `201810L`。这些都在对应章节标了。

## 与旧笔记的关系

- 目录里原有的单篇 `标识符.md`（2026-10-21，461 行）已**全部并入第 02 章**。合并后旧文件移到 `../.workbuddy/archive/cppreference-标识符-2026-10-21.md`，**以 02 章为准**。
- 18 章（关键字）与 02 章（名字与标识符）**有重叠但不重复**：02 讲"什么能当名字、什么保留给实现"，18 讲"哪些词被语言占用、它们怎么分类、哪些改过含义"。两章对照读效果最好。
- 本目录与工作区其他书的笔记**同一套约定**：一章一文件、`NN. 章名.md`、固定章内结构（速览 → 分节 → 小结与易错点 → 页脚导航）、关键坑用 `> ⚠️`、补充说明用 `> 📌`、示意图一律 ASCII/表格重述、全库统一 LF。

## 出处与工艺说明

- 全部内容来自 cppreference 在线页面（抓取日期 2026-12-06，页面状态 C++26），不是某一版 PDF。因此**没有"原书页码"概念**，章内引用一律用"cppreference 页面名"。
- cppreference 原文例子极少，本笔记的代码**全部是自写**，并在 g++ 13.3 上编译运行验证；输出为真实终端结果，未做美化。
- 每章末尾的「缺陷报告（DR）」小节（00–10 有）列的是**已回溯应用到 C++98/11/14/17 的** CWG 议题。11–22 多数按"现行规则 + 历史演变"写，演变直接写在对应小节里（如 `auto` 的含义变迁、`export` 的三起三落）。
- 全库统一 **LF** 换行。

---

**目录完成** ｜ 从 [第00章 · 基础概念总览](00.%20基础概念总览.md) 开始
