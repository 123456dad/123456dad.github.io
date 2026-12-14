"""第 2 章验证脚本：序列 ABC / 推导式作用域 / 解包 / match-case / 切片 /
数组与 memoryview / deque 的实测（纯标准库，CPython 3.13.14）。

用法：python 流畅的Python笔记/code/ch02_probe.py
输出：同目录 ch02_probe.out.txt（本脚本不含随机状态，结果可复现）
"""
import array
import bisect
import dis
import platform
import sys
import tempfile
import timeit
from collections import abc, deque


def sec(title):
    print()
    print(f"=== {title} ===")


# ---------------------------------------------------------------- 1. 序列 ABC
def probe_abc():
    sec("1. 序列 ABC 注册与 match/case 的序列支持")
    kinds = [list, tuple, str, bytes, bytearray, range, memoryview,
             array.array, deque, frozenset, set]
    print(f"{'type':<14}{'Sequence':<10}{'MutableSequence':<16}{'__reversed__'}")
    for t in kinds:
        print(f"{t.__name__:<14}{str(issubclass(t, abc.Sequence)):<10}"
              f"{str(issubclass(t, abc.MutableSequence)):<16}{hasattr(t, '__reversed__')}")

    def match_seq(v):
        match v:
            case [*x]:
                return ("sequence", x)
            case _:
                return "no match"

    values = ["abc", b"abc", bytearray(b"abc"), [1, 2], (1, 2), range(3),
              memoryview(b"ab"), array.array("B", [1, 2]), deque([1, 2]),
              {1, 2}, frozenset([1, 2])]
    print("match [*x] 结果：")
    for v in values:
        print(f"  {type(v).__name__:<10} -> {match_seq(v)}")
    print(f"tuple 没有 __reversed__? {hasattr((), '__reversed__')}；"
          f"reversed((1,2,3)) -> {list(reversed((1, 2, 3)))}")


# ---------------------------------------------------------------- 2. 推导式
def probe_comprehension():
    sec("2. 推导式作用域、walrus 泄漏与耗时")
    x = "ABC"
    codes = [ord(x) for x in x]
    print(f"推导式后 x={x!r}（未被污染），codes={codes}")
    out = [last := ord(c) for c in x]
    print(f"out = [last := ord(c) for c in x] -> out={out}, last={last}")
    print("  注：外层 last 被整条赋值语句覆盖为 list；walrus 确实在求值期间泄漏了 67")

    setup = "symbols='$¢£¥€¤'*100"
    n = 50000
    tc = min(timeit.repeat("[ord(s) for s in symbols if ord(s) > 127]",
                           setup=setup, number=n, repeat=3))
    tm = min(timeit.repeat("list(filter(lambda c: c > 127, map(ord, symbols)))",
                           setup=setup, number=n, repeat=3))
    print(f"timeit（{n} 次，min of 3）：listcomp={tc:.3f}s  "
          f"filter+map={tm:.3f}s  map/comp={tm / tc:.2f}x")


# ---------------------------------------------------------------- 3. 元组
def probe_tuple():
    sec("3. 元组的记录/不可变列表两用、浅不可变与大小")
    a = (10, "alpha", [1, 2])
    b = (10, "alpha", [1, 2])
    print(f"a == b -> {a == b}")
    b[-1].append(99)
    print(f"b[-1].append(99) 后 a == b -> {a == b}, b={b}")

    def hashable(o):
        try:
            hash(o)
        except TypeError:
            return False
        return True

    print(f"hashable((10,'alpha',(1,2)))={hashable((10, 'alpha', (1, 2)))}  "
          f"hashable((10,'alpha',[1,2]))={hashable((10, 'alpha', [1, 2]))}")
    for n in (0, 1, 5, 10, 100):
        print(f"  n={n:<3} sys.getsizeof(tuple)={sys.getsizeof(tuple(range(n))):<5}"
              f" list={sys.getsizeof(list(range(n))):<5}")

    a, b, *rest = range(5)
    print(f"a,b,*rest = range(5) -> a={a}, b={b}, rest={rest}")
    *head, b, c, d = range(5)
    print(f"*head,b,c,d = range(5) -> head={head}, b={b}, c={c}, d={d}")
    print(f"fun(*[1,2],3,*range(4,7)) -> "
          f"{fun_unpack(*[1, 2], 3, *range(4, 7))}")

    metro_areas = [
        ("Tokyo", "JP", 36.933, (35.689722, 139.691667)),
        ("Delhi NCR", "IN", 21.935, (28.613889, 77.208889)),
        ("Mexico City", "MX", 20.142, (19.433333, -99.133333)),
        ("New York-Newark", "US", 20.104, (40.808611, -74.020386)),
        ("São Paulo", "BR", 19.649, (-23.547778, -46.635833)),
    ]
    res = [name for name, _, _, (lat, lon) in metro_areas if lon <= 0]
    print(f"嵌套解包 + if lon<=0 -> {res}")


def fun_unpack(a, b, c, d, *rest):
    return a, b, c, d, rest


# ---------------------------------------------------------------- 4. match/case
def probe_match():
    sec("4. match/case 序列模式、类型自匹配与卫语句")
    def classify(v):
        match v:
            case [name, _, _, (lat, lon) as coord] if lon <= 0:
                return ("metro", name, coord)
            case [str(s), *rest]:
                return ("str-first", s, rest)
            case _:
                return "no match"

    print(classify(("Tokyo", "JP", 36.933, (35.689722, 139.691667))))
    print(classify(("Mexico City", "MX", 20.142, (19.433333, -99.133333))))
    print(classify(["hi", 1, 2]))
    print("classify('hello') ->", classify("hello"))
    print(f"hasattr(float, '__match_args__') = {hasattr(float, '__match_args__')}")
    for v in (1.5, "x", True, 3):
        match v:
            case float(f):
                r = ("float", f)
            case int(i):
                r = ("int", i)
            case _:
                r = ("other", v)
        print(f"  self-match {v!r} -> {r}")
    match (1, 2, 3, 4):
        case [first, *mid, last]:
            print(f"  [first, *mid, last] -> {first}, {mid}, {last} (mid 类型 {type(mid).__name__})")
    match ("Mexico City", "MX", 20.142, (19.433333, -99.133333)):
        case [str(name), *_, (float(lat), float(lon))]:
            print(f"  [str(name), *_, (float(lat), float(lon))] -> {name}, {lat}, {lon}")


# ---------------------------------------------------------------- 5. 切片
def probe_slice():
    sec("5. 切片对象、切片赋值与报错信息")
    l = [10, 20, 30, 40, 50, 60]
    print(f"l[:2]={l[:2]}  l[2:]={l[2:]}  l[:3]={l[:3]}  l[3:]={l[3:]}")
    s = "bicycle"
    print(f"s[::3]={s[::3]!r}  s[::-1]={s[::-1]!r}  s[::-2]={s[::-2]!r}")

    seen = []

    class ProbeSeq:
        def __getitem__(self, k):
            seen.append((type(k).__name__, k))
            return None

    q = ProbeSeq()
    q[1:5:2]
    q[1, 2]
    print(f"传给 __getitem__ 的键: {seen}")

    l = list(range(10))
    l[2:5] = [20, 30]
    print(f"l[2:5]=[20,30] -> {l}")
    del l[5:7]
    print(f"del l[5:7]      -> {l}")
    l[3::2] = [11, 22]
    print(f"l[3::2]=[11,22] -> {l}")
    try:
        l[2:5] = 100
    except TypeError as e:
        print(f"l[2:5]=100      -> TypeError: {e}")
    l[2:5] = [100]
    print(f"l[2:5]=[100]    -> {l}")
    try:
        l[1, 2]
    except TypeError as e:
        print(f"l[1, 2]         -> TypeError: {e}")
    try:
        l[::2] = [1]
    except ValueError as e:
        print(f"l[::2]=[1]      -> ValueError: {e}")
    print(f"type(...)={type(...)} repr(...)={...!r} type(...).__name__={type(...).__name__}")


# ---------------------------------------------------------------- 6. + * +=
def probe_augmented():
    sec("6. + / * / += / *= 与元组 += 谜题")
    board = [["_"] * 3 for _ in range(3)]
    board[1][2] = "X"
    print(f"listcomp 棋盘: {board}")
    weird = [["_"] * 3] * 3
    weird[1][2] = "O"
    print(f"* 乘出的棋盘: {weird}")

    l = [1, 2, 3]
    i0 = id(l)
    l *= 2
    print(f"list *= 2 后 id 不变? {i0 == id(l)} -> {l}")
    t = (1, 2, 3)
    i1 = id(t)
    t *= 2
    print(f"tuple *= 2 后 id 改变? {i1 != id(t)} -> {t}")

    t = (1, 2, [30, 40])
    try:
        t[2] += [50, 60]
    except TypeError as e:
        print(f"元组谜题: TypeError: {e}")
    print(f"  异常之后 t = {t}（列表已被修改）")
    ops = [ins.opname for ins in dis.get_instructions("s[a] += b")]
    print(f"3.13 bytecode ops: {ops}")


# ---------------------------------------------------------------- 7. 排序
def probe_sort():
    sec("7. sorted / list.sort 与稳定排序")
    fruits = ["grape", "raspberry", "apple", "banana"]
    print(f"fruits                = {fruits}")
    print(f"sorted(fruits)        = {sorted(fruits)}")
    print(f"sorted(key=len)       = {sorted(fruits, key=len)}")
    print(f"sorted(key=len, rev)  = {sorted(fruits, key=len, reverse=True)}")
    print(f"sorted(reverse=True)  = {sorted(fruits, reverse=True)}")
    ret = fruits.sort()
    print(f"fruits.sort() 返回 {ret!r}; fruits = {fruits}")


# ---------------------------------------------------------------- 8. array/mv
def probe_array_memoryview():
    sec("8. array.array 内存/文件与 memoryview")
    n = 100000
    vals = [float(i) for i in range(n)]
    a = array.array("d", vals)
    list_bytes = sys.getsizeof(vals) + sum(sys.getsizeof(v) for v in vals)
    print(f"n={n} 个 float：list(指针+float 对象)≈{list_bytes} B；"
          f"array('d') sys.getsizeof={sys.getsizeof(a)} B（itemsize={a.itemsize}）")
    print(f"array 有没有 sort: {hasattr(array.array('i'), 'sort')}")
    b = array.array("i", [9, 20, 1, 4, 100, 45])
    b = array.array(b.typecode, sorted(b))
    bisect.insort(b, 30)
    print(f"sorted 重建 + bisect.insort(30) -> {b}")

    with tempfile.TemporaryDirectory() as td:
        path = td + "/nums.bin"
        with open(path, "wb") as fp:
            array.array("d", vals[:10000]).tofile(fp)
        import os
        size = os.path.getsize(path)
        back = array.array("d")
        with open(path, "rb") as fp:
            back.fromfile(fp, 10000)
    print(f"10000 个 double tofile/fromfile：文件 {size} B，"
          f"往返相等={back == array.array('d', vals[:10000])}")

    octets = array.array("B", range(6))
    m1 = memoryview(octets)
    m2 = m1.cast("B", [2, 3])
    m3 = m1.cast("B", [3, 2])
    print(f"m1.tolist()={m1.tolist()}  m2.tolist()={m2.tolist()}  m3.tolist()={m3.tolist()}")
    m2[1, 1] = 22
    m3[1, 1] = 33
    print(f"m2[1,1]=22; m3[1,1]=33 后 octets={octets}")
    print(f"多维视图: len(m2)={len(m2)} (shape={m2.shape}), m2.nbytes={m2.nbytes}")

    if sys.byteorder == "little":
        numbers = array.array("h", [-2, -1, 0, 1, 2])
        memv_oct = memoryview(numbers).cast("B")
        print(f"小端 array('h',[-2,-1,0,1,2]) -> bytes={memv_oct.tolist()}")
        memv_oct[5] = 4
        print(f"memv_oct[5]=4 后 numbers={numbers}")
    try:
        memoryview(b"abc")[0] = 65
    except TypeError as e:
        print(f"只读 memoryview 写入 -> TypeError: {e}")


# ---------------------------------------------------------------- 9. deque
def probe_deque():
    sec("9. deque(maxlen=10) 逐步骤实测")
    dq = deque(range(10), maxlen=10)
    print(f"0 初始           {dq}")
    dq.rotate(3)
    print(f"1 rotate(3)      {dq}")
    dq.rotate(-4)
    print(f"2 rotate(-4)     {dq}")
    dq.appendleft(-1)
    print(f"3 appendleft(-1) {dq}")
    dq.extend([11, 22, 33])
    print(f"4 extend([11,22,33])         {dq}  len={len(dq)}")
    dq.extendleft([10, 20, 30, 40])
    print(f"5 extendleft([10,20,30,40])  {dq}  len={len(dq)}")
    print(f"maxlen 只读属性: {dq.maxlen}")


if __name__ == "__main__":
    print(f"Python: {sys.version}")
    print(f"Platform: {platform.platform()}")
    probe_abc()
    probe_comprehension()
    probe_tuple()
    probe_match()
    probe_slice()
    probe_augmented()
    probe_sort()
    probe_array_memoryview()
    probe_deque()
