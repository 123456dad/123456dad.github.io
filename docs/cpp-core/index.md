# 《C++ 核心概念》专题笔记

> 这组笔记**不按书的章节**组织，而按「C++ 类型系统」的几条核心机制各写一篇：类型怎么被推导出来、怎么被转换、怎么参与匹配、类型怎么被写出来、表达式属于哪种类别。
> 与 `C++20高级编程笔记/`（按 Marc Gregoire《C++20 高级编程（第 5 版）》逐章整理）并列，但它不依附于任何一本书：每篇都以**标准条款 + cppreference + WG21 提案**为权威依据，关键断言在 `g++ 13.3`（WSL Ubuntu 24.04）下**实测**后把真实输出/编译错误原文写进笔记。
> 当前进度：**01–05 共 5 篇 + 本索引，约 3280 行**（2026-11 起）。

---

## 目录

| 文件 | 核心问题 | 主要内容 |
|---|---|---|
| [01. 类型推导 auto 与 decltype](01.%20类型推导%20auto%20与%20decltype.md) | 一个变量/表达式的类型是谁、怎么算出来的？ | 模板实参推导的 P/A 引擎（三条退化、引用折叠、转发引用、非推导语境）、`auto` 的规则（cv/引用/数组/函数丢弃、花括号列表两条特殊规则）、`decltype(entity)` vs `decltype(expression)`、`decltype(auto)` 陷阱、返回类型推导、CTAD 与推导指引、C++20 缩写模板与约束 `auto`、C++17 `auto` 非类型模板参数、C++23 `auto(x)` |
| [02. 类型转换 隐式转换与四个 cast](02.%20类型转换%20隐式转换与四个%20cast.md) | 值什么时候、以什么代价被换掉？哪些转换是安全的、哪些是 UB？ | 标准转换全清单（左值到右值、数组/函数退化、整型/浮点提升、整型/浮点转换、指针、布尔、限定转换）、通常算术转换与五个经典坑、窄化与列表初始化、用户定义转换与 `explicit`（含 `explicit(bool)` C++20）、四个具名 cast 的权利与 UB 条件、C 风格 cast 的真相、`std::bit_cast` |
| [03. 重载决议 类型匹配的算法](03.%20重载决议%20类型匹配的算法.md) | `f(a, b)` 到底选哪个 `f`？ | 三步流水线（候选 → 可行 → 最佳）、隐式转换序列排名（Exact/Promotion/Conversion、真子序列、引用绑定矩阵、派生到基类、用户定义转换）、平局规则（非模板优先、模板偏序、约束偏序、列表初始化、默认参数、`noexcept`）、模板 + 重载（SFINAE）、C++20 重写候选与 P2468R2 |
| [04. 类型组合 声明符 cv 与排布规则](04.%20类型组合%20声明符%20cv%20与排布规则.md) | `const int*`、`int* const`、`int (*)(int, int)` 为什么这样排？ | 声明与声明符语法、"声明模仿使用"与读法算法、cv 的顶层/底层与支配规则（含数组 cv、函数类型 cv 被忽略）、函数类型参数调整、引用与引用折叠、成员指针、`typedef`/`using` 分层、`auto` 在声明符里的位置、东 const/西 const 实践 |
| [05. 值类别 lvalue xvalue prvalue](05.%20值类别%20lvalue%20xvalue%20prvalue.md) | 为什么值分五类？判定规则是什么？六十年来改了什么？ | 值类别与类型的关系、五类＝三类 + 两并集、Stroustrup 的两个正交属性与命名理由、完整分类清单、四个特殊类别、`decltype((E))` 即类别、引用绑定与临时量物化/生命期延长、**CPL→C++98→C++11→C++14→C++17→C++20→C++23 变迁史与 DR** |

---

## 五篇之间的关系

```text
05 值类别：每个表达式 = 类型 + 值类别
    │
    ├──> 01 类型推导：类型从哪来
    ├──> 02 类型转换：类型怎么换（代价、排名）
    ├──> 04 类型组合：类型怎么写出来
    │        │
    │        └──> 03 重载决议：拿 01 + 02 的结果做选择
    └──> （引用绑定、decltype、转发引用都依赖它）
```

- **01 与 02 是 03 的两个输入**：01 决定「实参是什么类型」，02 决定「能不能转、转得多好」，03 拿这两样做选择。
- **04 是另一条横线**：它回答「类型的名字怎么写、cv 怎么放」，是 01（推导结果长什么样）与 02（const 转换规则）的书写基础。
- **05 横跨全篇**：值类别决定引用绑定（02/03）、决定 `decltype` 的结果（01）、决定 `T&&` 与转发引用（01/02）。先读 05 再读 01，理解「`decltype((E))` 为什么能反查类别」会顺很多。

---

## 阅读顺序建议

1. **首选顺序**：05 → 01 → 04 → 02 → 03。先建立「表达式 = 类型 + 值类别」，再学「类型怎么推出来」和「怎么写出一个类型」，最后学「转换与选择」。
2. **只想查规则**：每篇开头有「**0. 本篇速览**」（10–12 条可检验结论），结尾有「**小结与易错点**」（20–28 条断言式条目），可直接当速查表。
3. **想验证结论**：每篇末尾的「**权威依据**」列出标准条款链接、cppreference 页面、提案编号与实测环境；`text` 代码块里的输出与报错都是 gcc 13.3 的原文。
4. **与《C++20 高级编程笔记》的对应**：
   - 值类别 → 第 9 章 `2.5`（本篇 05 的「规则清单 + 变迁史」把那边作为参考之一，并补上了 P2266R3 的 C++20/C++23 对照实测）；
   - 模板推导、CTAD、概念与约束 → 第 12 章；
   - 继承层次间的 `static_cast`/`dynamic_cast` → 第 10 章末「五种类型转换」；
   - `explicit` 构造 → 第 8 章。

---

## 权威资料总览

### 标准条款（C++ 工作草案，`https://eel.is/c++draft/<名称>`）

| 条款 | 内容 | 主要出现篇 |
|---|---|---|
| `[basic.lval]` | 值类别定义与分类 | 05 |
| `[expr.type]` | 表达式类型永不是引用 | 05 |
| `[conv]` / `[conv.prom]` / `[conv.integral]` / `[conv.qual]` / `[conv.ptr]` / `[conv.rval]` | 标准转换、提升、限定转换、指针转换、临时量物化 | 02、05 |
| `[over.match.general]` / `[over.match.best]` / `[over.ics.rank]` | 重载决议流水线、平局规则、转换序列排名 | 03 |
| `[dcl.decl]` / `[dcl.type.cv]` / `[dcl.fct]` / `[dcl.array]` / `[dcl.ref]` / `[dcl.typedef]` | 声明符语法、cv、函数类型、数组、引用、别名 | 04 |
| `[dcl.type.auto.deduct]` / `[dcl.type.decltype]` / `[dcl.type.class.deduct]` / `[temp.deduct.call]` | `auto`/`decltype`/CTAD/模板推导 | 01、05 |
| `[dcl.init.list]` / `[dcl.init.ref]` / `[class.temporary]` / `[class.copy.elision]` | 列表初始化窄化、引用绑定、临时量生命期、隐式移动 | 02、05 |

### cppreference 页面

- 值类别：`https://en.cppreference.com/w/cpp/language/value_category`
- `auto`：`https://en.cppreference.com/w/cpp/language/auto`
- `decltype`：`https://en.cppreference.com/w/cpp/language/decltype`
- 隐式转换：`https://en.cppreference.com/w/cpp/language/implicit_conversion`
- 重载决议：`https://en.cppreference.com/w/cpp/language/overload_resolution`
- 声明：`https://en.cppreference.com/w/cpp/language/declarations`
- 各 cast：`static_cast`、`dynamic_cast`、`const_cast`、`reinterpret_cast`（均在 `/w/cpp/language/` 下同名页面）

### 关键提案与论文（`https://wg21.link/<编号>`）

| 编号 | 标题 / 内容 | 关系 |
|---|---|---|
| N1607、N2115 | *Decltype and auto*、*Decltype (revision 6)* | `decltype` 入标准 |
| N1984 | *Deducing the type of variable from its initializer expression* | 现代 `auto` 入标准 |
| N2118 | *Proposed wording for rvalue reference R3* | 右值引用 |
| N3030、N3055 + Stroustrup 2010 | *Rvalue References as "Funny" Lvalues*、*A Taxonomy of Expression Value Categories*、*"New" Value Terminology* | 五类值类别的来历 |
| P0135R1 | *Wording for guaranteed copy elision through simplified value categories* | C++17 重定义 prvalue |
| P0091R3、P0127R2、P1141R2、P0849R8 | CTAD、`auto` 非类型模板参数、受约束 `auto`/缩写模板、`auto(x)` | 类型推导的各次扩展 |
| P0527R1、P1155R3、P1825R0 | 隐式移动扩围（C++20） | 值类别与返回语句 |
| P2266R3 | *Simpler implicit move*（C++23） | 值类别与返回语句 |
| P0476R2、P0892R2 | `std::bit_cast`、`explicit(bool)` | 类型转换 |
| P2468R2 | *The Equality Operator You Are Looking For*（C++23 / C++20 DR） | 重写候选的修复 |

---

## 实测环境与复现

- 编译器：`g++ (Ubuntu 13.3.0-6ubuntu2~24.04.2) 13.3.0`（WSL Ubuntu 24.04，x86-64 LP64），主用 `-std=c++20`，版本对照用 `-std=c++11/14/17/23`。
- 实验源码写在 `C:/Users/Pengruoyu/AppData/Local/Temp/`（WSL 视角 `/mnt/c/Users/Pengruoyu/AppData/Local/Temp/`）下的纯 ASCII 文件名里，避免中文路径在 WSL 侧乱码；每个实验程序输出全英文/ASCII。
- 编译运行方式：

```bash
g++ -std=c++20 -o exp exp.cpp && ./exp
```

- 笔记里的编译错误都是 `g++ -std=c++20 -c <file> -o /dev/null` 的原文（`tr -d '\0'` 去掉 WSL 管道里的 NUL 字节后粘贴）。
- 标注「UB」的演示（如写真正的 const 对象、浮点转整数越界）只说明「这台机器上观察到了什么」，**不构成任何可依赖的保证**。
