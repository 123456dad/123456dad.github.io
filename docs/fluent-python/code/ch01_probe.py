#!/usr/bin/env python3
"""《流畅的 Python》第 1 章实测脚本（纯标准库，Python 3.13 下运行）。

逐条验证本章的断言：
  1. FrenchDeck：只实现 __len__ + __getitem__ 能"白得"哪些能力、哪些能力仍拿不到
  2. 旧式序列协议（只有 __getitem__）：for / iter / in / reversed / random.choice
  3. 特殊方法的派发顺序：__contains__ > __iter__ > __getitem__；__bool__ > __len__
  4. __len__ 的返回值约束（类型 / 负值 / 溢出）
  5. __repr__ 与 __str__ 的兜底方向
  6. 运算符重载：反向运算符、子类优先、NotImplemented、增量赋值、__eq__ 与 __hash__
  7. len() 走的内置快速路径与实测耗时
  8. collections.abc 的结构化识别与"能 for 但不被认作 Iterable"
"""

from __future__ import annotations

import collections
import collections.abc as abc
import math
import operator
import random
import sys
import timeit
from collections import namedtuple


def section(title: str) -> None:
    print()
    print(f"=== {title} ===")


# ---------------------------------------------------------------------------
# 1. FrenchDeck
# ---------------------------------------------------------------------------
Card = namedtuple("Card", ["rank", "suit"])


class FrenchDeck:
    ranks = [str(n) for n in range(2, 11)] + list("JQKA")
    suits = "spades diamonds clubs hearts".split()

    def __init__(self):
        self._cards = [Card(rank, suit) for suit in self.suits for rank in self.ranks]

    def __len__(self):
        return len(self._cards)

    def __getitem__(self, position):
        return self._cards[position]


class ShufflableDeck(FrenchDeck):
    """补上唯一一行 __setitem__，random.shuffle 就能工作。"""

    def __setitem__(self, position, value):
        self._cards[position] = value


suit_values = dict(spades=3, hearts=2, diamonds=1, clubs=0)


def spades_high(card: Card) -> int:
    return FrenchDeck.ranks.index(card.rank) * len(suit_values) + suit_values[card.suit]


def probe_french_deck() -> None:
    section("1. FrenchDeck：两个特殊方法换来的能力")
    deck = FrenchDeck()
    print("len(deck)          =", len(deck))
    print("deck[0]            =", deck[0])
    print("deck[-1]           =", deck[-1])
    print("deck[:3]           =", deck[:3])
    print("deck[12::13]       =", deck[12::13])
    print("type(deck[1:3])    =", type(deck[1:3]).__name__, "(切片返回 list，不是 FrenchDeck)")
    print("reversed first     =", next(iter(reversed(deck))))
    print("reversed last      =", list(reversed(deck))[-1])
    print("Q-h in deck        =", Card("Q", "hearts") in deck)
    print("Q-be in deck       =", Card("Q", "bearts") in deck)
    print("random.choice(seed=0) =", random.Random(0).choice(deck))
    ordered = sorted(deck, key=spades_high)
    print("sorted first / last= ", ordered[0], "/", ordered[-1])
    print("has __iter__?      =", hasattr(deck, "__iter__"))
    print("has __contains__?  =", hasattr(deck, "__contains__"))
    print("has __reversed__?  =", hasattr(deck, "__reversed__"))

    try:
        deck[100]
    except Exception as e:
        print("deck[100]          ->", type(e).__name__ + ":", e)

    # sorted 不给 key 也不会报错：Card 是 tuple，按 (rank, suit) 字典序比较（'10' < '2'）
    print("sorted(deck)[0]    =", sorted(deck)[0], "(字典序，不是牌面大小)")

    # 加一行 __setitem__ 之后，random.shuffle 直接可用
    sdeck = ShufflableDeck()
    before = sdeck[0]
    random.Random(7).shuffle(sdeck)
    print("shuffle 前/后第 0 张:", before, "/", sdeck[0], "| len:", len(sdeck))

    # abc 的结构化识别
    print("isinstance(deck, abc.Sized)     =", isinstance(deck, abc.Sized))
    print("isinstance(deck, abc.Iterable)  =", isinstance(deck, abc.Iterable))
    print("isinstance(deck, abc.Container) =", isinstance(deck, abc.Container))
    print("isinstance(deck, abc.Sequence)  =", isinstance(deck, abc.Sequence))


# ---------------------------------------------------------------------------
# 2. 旧式序列协议：只有 __getitem__
# ---------------------------------------------------------------------------
class OnlyGetItem:
    """只有 __getitem__，没有 __len__ / __iter__ / __contains__。"""

    def __init__(self, n=3):
        self.n = n

    def __getitem__(self, i):
        if not isinstance(i, int):
            raise TypeError(f"indices must be integers, got {type(i).__name__}")
        if i < 0:
            i += self.n
        if i < 0 or i >= self.n:
            raise IndexError("OnlyGetItem index out of range")
        return i * 10


class KeyErrorOnStop:
    def __getitem__(self, i):
        if i >= 2:
            raise KeyError(i)  # 不是 IndexError
        return i


def probe_sequence_protocol() -> None:
    section("2. 只有 __getitem__ 的类：for/iter/in 靠旧式序列协议")
    o = OnlyGetItem(3)
    print("list(o)            =", list(o))
    print("for 循环           =", [x for x in o])
    print("iter(o) 类型       =", type(iter(o)).__name__)
    print("isinstance(o, abc.Iterable) =", isinstance(o, abc.Iterable), "(ABC 只认 __iter__)")
    print("10 in o            =", 10 in o)
    print("99 in o            =", 99 in o)
    print("has __iter__?      =", hasattr(o, "__iter__"))

    try:
        reversed(o)
    except Exception as e:
        print("reversed(o)        ->", type(e).__name__ + ":", e)

    # 补上 __len__ 之后 reversed 可用（reversed 回退需要 __len__ + __getitem__）
    class WithLen(OnlyGetItem):
        def __len__(self):
            return self.n

    print("WithLen reversed   =", list(reversed(WithLen(3))))

    try:
        random.Random(0).choice(o)
    except Exception as e:
        print("choice(o)          ->", type(e).__name__ + ":", e)

    # 迭代协议只把 IndexError 当"停"，其他异常照常抛出
    try:
        list(KeyErrorOnStop())
    except Exception as e:
        print("__getitem__ 抛 KeyError ->", type(e).__name__ + ":", e)

    # 用 __getitem__ 实现的迭代器不是"可迭代对象本身"
    it = iter(o)
    print("iter(o) is o      =", it is o)


# ---------------------------------------------------------------------------
# 3. 成员判断的派发顺序
# ---------------------------------------------------------------------------
def make_membership_class(has_contains: bool, has_iter: bool):
    log: list[str] = []

    class Probe:
        def __getitem__(self, i):
            log.append("__getitem__")
            if i >= 2:
                raise IndexError(i)
            return i

    if has_iter:

        def __iter__(self):
            log.append("__iter__")
            return iter((0, 1))

        Probe.__iter__ = __iter__
    if has_contains:

        def __contains__(self, x):
            log.append("__contains__")
            return True

        Probe.__contains__ = __contains__
    return Probe, log


def probe_dispatch() -> None:
    section("3. in 的派发顺序：__contains__ > __iter__ > __getitem__")
    for hc, hi in [(True, True), (False, True), (False, False)]:
        cls, log = make_membership_class(hc, hi)
        obj = cls()
        result = 1 in obj
        print(f"__contains__={str(hc):5s} __iter__={str(hi):5s} -> result={result!s:5s} 调用序列={log}")

    # 显式返回 False 的 __contains__ 也不会回落到 __iter__/__getitem__
    cls, log = make_membership_class(True, True)
    cls.__contains__ = lambda self, x: False
    print("__contains__ 返回 False ->", 1 in cls(), "| 日志:", log)


# ---------------------------------------------------------------------------
# 4. bool / len 的规则与 __len__ 返回值约束
# ---------------------------------------------------------------------------
class DefaultTruthy:
    pass


class LenOnly:
    def __init__(self, n):
        self.n = n

    def __len__(self):
        return self.n


class BoolAndLen:
    def __init__(self, b, n):
        self.b, self.n = b, n

    def __bool__(self):
        return self.b

    def __len__(self):
        return self.n


def probe_bool_len() -> None:
    section("4. 真值判定与 __len__ 的返回值约束")
    print("默认实例 bool     =", bool(DefaultTruthy()))
    print("LenOnly(0) bool   =", bool(LenOnly(0)), "| LenOnly(3) bool =", bool(LenOnly(3)))
    print("BoolAndLen(False, 3) bool =", bool(BoolAndLen(False, 3)), "(__bool__ 优先于 __len__)")
    print("BoolAndLen(True, 0)  bool =", bool(BoolAndLen(True, 0)))
    print("hasattr object __bool__ =", hasattr(object(), "__bool__"))

    class BadBool:
        def __bool__(self):
            return 1  # int，不是 bool

    try:
        bool(BadBool())
    except Exception as e:
        print("__bool__ 返回 int  ->", type(e).__name__ + ":", e)

    for desc, val in [
        ("-1", -1),
        ("2**63", 2**63),
        ("'3'", "3"),
        ("1.0", 1.0),
        ("True", True),
    ]:

        class WeirdLen:
            def __len__(self, _v=val):
                return _v

        try:
            print(f"__len__ 返回 {desc:5s}   -> len = {len(WeirdLen())}")
        except Exception as e:
            print(f"__len__ 返回 {desc:5s}   -> {type(e).__name__}: {e}")

    class IndexableLen:
        def __index__(self):
            return 4

    class HasIndexLen:
        def __len__(self):
            return IndexableLen()

    print("__len__ 返回带 __index__ 的对象 -> len =", len(HasIndexLen()))
    print("sys.maxsize =", sys.maxsize)

    try:
        len(42)
    except Exception as e:
        print("len(42)            ->", type(e).__name__ + ":", e)


# ---------------------------------------------------------------------------
# 5. repr / str
# ---------------------------------------------------------------------------
class OnlyRepr:
    def __repr__(self):
        return "OnlyRepr()"


class OnlyStr:
    def __str__(self):
        return "OnlyStr!"


class Both:
    def __repr__(self):
        return "Both(repr)"

    def __str__(self):
        return "Both(str)"


class WithFormat:
    def __str__(self):
        return "WithFormat(str)"

    def __format__(self, spec):
        return f"WithFormat(format:{spec})"


def probe_repr_str() -> None:
    section("5. __repr__ 与 __str__ 的兜底方向")
    r, s, b, fm = OnlyRepr(), OnlyStr(), Both(), WithFormat()
    print("仅有 __repr__ : repr =", repr(r), "| str =", str(r), "| f-str =", f"{r}", "| !r =", f"{r!r}")
    import re

    print("仅有 __str__  : str =", str(s), "| repr =", re.sub(r"0x[0-9a-f]+", "0x...", repr(s)))
    print("两者都有      : repr =", repr(b), "| str =", str(b), "| f-str =", f"{b}", "| !r =", f"{b!r}")
    print("自定义 __format__: format(fm, '>8') =", format(fm, ">8"), "| f'{fm}' =", f"{fm}")

    class BadRepr:
        def __repr__(self):
            return 123  # 不是 str

    try:
        repr(BadRepr())
    except Exception as e:
        print("__repr__ 返回 int ->", type(e).__name__ + ":", e)


# ---------------------------------------------------------------------------
# 6. 运算符重载
# ---------------------------------------------------------------------------
class Vector:
    def __init__(self, x=0, y=0):
        self.x, self.y = x, y

    def __repr__(self):
        return f"Vector({self.x!r}, {self.y!r})"

    def __abs__(self):
        return math.hypot(self.x, self.y)

    def __bool__(self):
        return bool(abs(self))

    def __add__(self, other):
        return Vector(self.x + other.x, self.y + other.y)

    def __mul__(self, scalar):
        return Vector(self.x * scalar, self.y * scalar)

    def __rmul__(self, scalar):
        return Vector(self.x * scalar, self.y * scalar)


class SafeVector(Vector):
    def __add__(self, other):
        if not isinstance(other, Vector):
            return NotImplemented
        return Vector(self.x + other.x, self.y + other.y)


class A:
    def __add__(self, other):
        return "A.__add__"

    def __radd__(self, other):
        return "A.__radd__"


class B(A):
    def __add__(self, other):
        return "B.__add__"

    def __radd__(self, other):
        return "B.__radd__"


class A2:
    def __add__(self, other):
        return NotImplemented

    def __radd__(self, other):
        return "A2.__radd__"


class InplaceList:
    pass


def probe_operators() -> None:
    section("6. 运算符重载：反向、子类优先、NotImplemented、增量赋值")
    v1, v2 = Vector(2, 4), Vector(2, 1)
    v = Vector(3, 4)
    print("v1 + v2        =", v1 + v2, "| v1 未变:", v1, "| 新对象:", (v1 + v2) is not v1)
    print("abs(v)         =", abs(v))
    print("v * 3          =", v * 3)
    print("3 * v          =", 3 * v, "(经 __rmul__)")
    print("bool(Vector()) =", bool(Vector()), "| bool(v) =", bool(v))
    print("v == Vector(3, 4) ->", v == Vector(3, 4), "(未定义 __eq__，按身份比较)")

    try:
        v + 1
    except Exception as e:
        print("Vector(3,4) + 1 ->", type(e).__name__ + ":", e)

    sv = SafeVector(1, 2)
    try:
        sv + 1
    except Exception as e:
        print("__add__ 返回 NotImplemented 后 ->", type(e).__name__ + ":", e)

    print("A() + B()      =", A() + B(), "(右操作数是子类，先调子类的 __radd__)")
    print("B() + A()      =", B() + A())
    print("A() + A()      =", A() + A())
    print("1 + A2()       =", 1 + A2(), "(右操作数提供 __radd__ 时可用)")
    try:
        A2() + 1
    except Exception as e:
        print("A2() + 1       ->", type(e).__name__ + ":", e, "(同类不回退 __radd__)")

    # 增量赋值
    a = [1, 2]
    aid = id(a)
    a += [3]
    print("list += : id 不变 =", id(a) == aid, "| a =", a)
    t = (1, 2)
    tid = id(t)
    t += (3,)
    print("tuple +=: id 不变 =", id(t) == tid, "| t =", t)

    class NoIadd:
        def __init__(self, v):
            self.v = v

        def __add__(self, o):
            return NoIadd(self.v + o.v)

    x, y = NoIadd(1), NoIadd(2)
    xid = id(x)
    x += y
    print("无 __iadd__ 时 x += y：x 绑定到新对象 =", id(x) != xid, "| x.v =", x.v)

    class WithIadd(NoIadd):
        def __iadd__(self, o):
            self.v += o.v
            return self

    p, q = WithIadd(1), WithIadd(2)
    pid = id(p)
    p += q
    print("有 __iadd__ 时 p += q：id 不变 =", id(p) == pid, "| p.v =", p.v)

    # __eq__ 与 __hash__、!= 的回退
    class EqOnly:
        def __init__(self, v):
            self.v = v

        def __eq__(self, o):
            return isinstance(o, EqOnly) and self.v == o.v

    print("定义 __eq__ 后 EqOnly.__hash__ =", EqOnly.__hash__)
    try:
        hash(EqOnly(1))
    except Exception as e:
        print("hash(EqOnly(1)) ->", type(e).__name__ + ":", e)
    print("EqOnly(1) != EqOnly(2) ->", EqOnly(1) != EqOnly(2), "(object.__ne__ 取反 __eq__)")

    class EqHash:
        __hash__ = object.__hash__

        def __eq__(self, o):
            return True

    e1, e2 = EqHash(), EqHash()
    print("显式 __hash__ 后 EqHash 可哈希:", isinstance(hash(e1), int), "| 相等实例哈希不同 =", hash(e1) != hash(e2))


# ---------------------------------------------------------------------------
# 7. len() 的路径与耗时
# ---------------------------------------------------------------------------
def probe_len_cost() -> None:
    section("7. len() 的调用路径与耗时（timeit，best of 5）")
    print("type(len)          =", type(len).__name__)
    print("type(list.__len__) =", type(list.__len__).__name__)
    print("type([].__len__)   =", type([].__len__).__name__)
    print("len is operator.length_hint?", len is operator.length_hint)

    L = list(range(1000))
    T = tuple(range(1000))
    S = "x" * 1000
    D = {i: i for i in range(100)}

    class C:
        def __len__(self):
            return 10

    c = C()

    def bench(expr: str, ns: dict) -> float:
        number = 1_000_000
        t = min(timeit.repeat(expr, globals=ns, number=number, repeat=5))
        return t / number * 1e9

    rows = [
        ("len(L)", {"L": L}),
        ("L.__len__()", {"L": L}),
        ("len(T)", {"T": T}),
        ("T.__len__()", {"T": T}),
        ("len(S)", {"S": S}),
        ("S.__len__()", {"S": S}),
        ("len(D)", {"D": D}),
        ("D.__len__()", {"D": D}),
        ("len(c)", {"c": c}),
        ("c.__len__()", {"c": c}),
    ]
    print(f"{'表达式':14s} {'ns/次':>8s}")
    for expr, ns in rows:
        print(f"{expr:14s} {bench(expr, ns):8.1f}")

    print("operator.length_hint(c) =", operator.length_hint(c))
    print("operator.length_hint(iter(L)) =", operator.length_hint(iter(L)))
    print("operator.length_hint(iter(o)) =", operator.length_hint(iter(OnlyGetItem(3))))


def main() -> None:
    print("Python:", sys.version.replace("\n", " "))
    print("Platform:", sys.platform)
    probe_french_deck()
    probe_sequence_protocol()
    probe_dispatch()
    probe_bool_len()
    probe_repr_str()
    probe_operators()
    probe_len_cost()


if __name__ == "__main__":
    main()
