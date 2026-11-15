#!/usr/bin/env bash
# 第 9 章 · Windows 下的动态链接 —— 全套实测脚本（PE / DLL 侧）
#
# 环境：MSVC 14.44 (cl 19.44.35214) / Windows SDK 10.0.26100 / x86-64
# 跑法：Git Bash 里
#     cd /d/My_Desktop/书 && bash pe_dll_lab.sh > pe_dll_lab.out.txt 2>&1
# 说明：本机没有 vcvars 可用的 cmd 通道，所以直接把 MSVC/SDK 的 INCLUDE、LIB 手工拼成环境变量，
#       然后绝对路径调用 cl/link/lib/dumpbin/editbin。cl 的中文输出是 GBK，统一用 iconv 转 UTF-8。
set -u

MSVC="D:/visual studio/VC/Tools/MSVC/14.44.35207"
SDK="C:/Program Files (x86)/Windows Kits/10"
KITS="$SDK"

export INCLUDE="D:\\visual studio\\VC\\Tools\\MSVC\\14.44.35207\\include;C:\\Program Files (x86)\\Windows Kits\\10\\Include\\10.0.26100.0\\ucrt;C:\\Program Files (x86)\\Windows Kits\\10\\Include\\10.0.26100.0\\um;C:\\Program Files (x86)\\Windows Kits\\10\\Include\\10.0.26100.0\\shared;C:\\Program Files (x86)\\Windows Kits\\10\\Include\\10.0.26100.0\\winrt"
export LIB="D:\\visual studio\\VC\\Tools\\MSVC\\14.44.35207\\lib\\x64;C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\10.0.26100.0\\ucrt\\x64;C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\10.0.26100.0\\um\\x64"
export INCLUDE32="$INCLUDE"
export LIB32="D:\\visual studio\\VC\\Tools\\MSVC\\14.44.35207\\lib\\x86;C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\10.0.26100.0\\ucrt\\x86;C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\10.0.26100.0\\um\\x86"

CL="$MSVC/bin/Hostx64/x64/cl.exe"
CL32="$MSVC/bin/Hostx86/x86/cl.exe"
LINK="$MSVC/bin/Hostx64/x64/link.exe"
LIBTOOL="$MSVC/bin/Hostx64/x64/lib.exe"
DUMPBIN="$MSVC/bin/Hostx64/x64/dumpbin.exe"
DUMPBIN32="$MSVC/bin/Hostx86/x86/dumpbin.exe"
EDITBIN="$MSVC/bin/Hostx64/x64/editbin.exe"

D="$HOME/ch9lab"
rm -rf "$D"; mkdir -p "$D"; cd "$D"

hdr() { echo; echo "=================================================================="; echo "## $*"; echo "=================================================================="; }
# 统一把子进程输出（cl 的中文是 GBK）转成 UTF-8
run() { echo "\$ $*"; "$@" 2>&1 | iconv -f CP936 -t UTF-8; }
q()   { "$@" 2>&1 | iconv -f CP936 -t UTF-8; }
line() { echo "------------------------------------------------------------------"; }

# ================================================================ 1
hdr "1. 一个开关的差别：/c 出 EXE、/LD 出 DLL"
cat > Math.c <<'EOF'
__declspec(dllexport) double Add(double a, double b) { return a + b; }
__declspec(dllexport) double Sub(double a, double b) { return a - b; }
__declspec(dllexport) double Mul(double a, double b) { return a * b; }
EOF
run "$CL" /nologo /c /O2 Math.c
echo "--- /c 只产目标文件："
ls -l Math.obj | awk '{print "    ",$5,$9}'
echo "--- /LD 一次产出四件套："
run "$CL" /nologo /LD /O2 Math.c
ls -l Math.dll Math.lib Math.exp Math.obj 2>/dev/null | awk '{print "    ",$5,$9}'
printf '#include <stdio.h>
int main(void){puts("hi");return 0;}
' > Mini.c
run "$CL" /nologo /O2 /MD Mini.c
echo "--- 同样是 PE 映像，EXE 与 DLL 在文件头里只差 Characteristics 的 0x2000 位（IMAGE_FILE_DLL）："
for f in Mini.exe Math.dll; do
  printf "    %-9s " "$f"
  "$DUMPBIN" /headers $f | grep -E "^ +[0-9A-F]+ characteristics" | awk '{print $1}'
done
echo "    0x0022 = EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE"
echo "    0x2022 = 0x2000 IMAGE_FILE_DLL | 0x0020 LARGE_ADDRESS_AWARE | 0x0002 EXECUTABLE_IMAGE"

# ================================================================ 2
hdr "2. 导出表：dumpbin /exports 的 ordinal / hint / RVA 三列"
run "$DUMPBIN" /exports Math.dll | sed -n '/Section contains/,/Summary/p'
echo "--- 导出目录 RVA 记在 DataDirectory[0]："
"$DUMPBIN" /headers Math.dll | grep -E "RVA \[size\] of Export Directory" | sed 's/^/    /'
echo "--- 它落在哪个节里（现代链接器并进 .rdata，不再有独立的 .edata 节）："
"$DUMPBIN" /headers Math.dll | sed -n '/SECTION HEADER/,/Summary/p' | grep -E "^ +\.[a-z]" | sed 's/^/    /'
"$DUMPBIN" /headers Math.dll | grep -c "\.edata" | sed 's/^/    .edata 节个数: /'
echo "    导出目录的 RVA（0x16F70）就落在 .rdata 的地址区间内"

# ================================================================ 3
hdr "3. __declspec(dllexport) 的落地形式：目标文件里的 .drectve 段"
run "$DUMPBIN" /directives Math.obj | sed -n '/Linker Directives/,/Summary/p'
echo "--- 该段的原始字节（链接器就是照着这串 ASCII 干活的）："
run "$DUMPBIN" /section:.drectve /rawdata Math.obj | sed -n '/RAW DATA/,+3p' | cut -c1-80

# ================================================================ 4
hdr "4. 用 .def 控制导出：改名、指定序号、NONAME、别名"
echo "--- 先造一个不带 dllexport 的源，这样 .def 是唯一的导出声明："
cat > MathNoDec.c <<'EOF'
double Add(double a, double b) { return a + b; }
double Sub(double a, double b) { return a - b; }
double Mul(double a, double b) { return a * b; }
double Div(double a, double b) { return a / b; }
EOF
cat > Math.def <<'EOF'
LIBRARY   Math
EXPORTS
    Add
    Sub   @2
    Mul   @3
    Div   @4 NONAME
    Times = Mul
EOF
run "$CL" /nologo /O2 /c MathNoDec.c
echo "--- 注意：cl 不认 /DEF:（那是 vc6 时代的 cl 选项，现在会被静默忽略），必须交给 link"
echo "    另外 .def 里的 LIBRARY Math 与输出文件名不同名时，link 会报 LNK4070 —— 它不影响结果："
run "$LINK" /nologo /DLL /DEF:Math.def /OUT:Math_def.dll MathNoDec.obj
run "$DUMPBIN" /exports Math_def.dll | sed -n '/ordinal hint/,+8p'
echo "    序号 2/3 是 .def 指定的；Div 只有序号 4 没有名字（NONAME）；"
echo "    Times=Mul 让两个名字共享同一个 RVA；Add 自动拿了 5，说明没指定的序号是往后顺延分配的"
echo
echo "--- 32 位时代的写法搬到 x64 上会怎样（.def 里写 Add=_Add@16）："
cat > Math32.def <<'EOF'
LIBRARY   Math
EXPORTS
    Add=_Add@16
    Sub
EOF
run "$LINK" /nologo /DLL /DEF:Math32.def /OUT:M32.dll MathNoDec.obj

# ================================================================ 5
hdr "5. 导入库解剖：现代 Math.lib 里没有一行桩代码"
echo "--- 成员清单：6 个成员，名字全都叫 Math.dll（/list 只打成员名）"
run "$LIBTOOL" /nologo /list Math.lib
echo "--- 前两个是链接器索引，后面每个导出符号一个 33 字节的短导入记录："
"$DUMPBIN" /all Math.lib | grep -E "Archive member name at|^  SizeOfData|^  DLL name|^  Symbol name|^  Hint|^  Type " | sed 's/^/    /'
echo "--- 短导入记录（0x21 字节）的字段含义就在这里；链接器靠它现场合成跳转桩"
echo
echo "--- __imp_ 符号确实存在（谁要取函数地址，就取它）："
grep -a -o -E "__imp_(Add|Sub|Mul|Div)" Math.lib | sort | uniq -c | sed 's/^/    /'
echo
echo "--- 导出表里记录的 hint（提示值），链接器写进导入表，装载器先试 hint 再二分："
"$DUMPBIN" /exports Math.dll | sed -n '/ordinal hint/,+6p' | sed 's/^/    /'

# ================================================================ 6
hdr "6. 调用导入函数的两种代码形态：__declspec(dllimport) 的差别"
cat > TestWith.c <<'EOF'
#include <stdio.h>
__declspec(dllimport) double Sub(double a, double b);
int main(void) { printf("Result = %f\n", Sub(3.0, 2.0)); return 0; }
EOF
cat > TestWithout.c <<'EOF'
#include <stdio.h>
double Sub(double a, double b);        /* 没有 dllimport */
int main(void) { printf("Result = %f\n", Sub(3.0, 2.0)); return 0; }
EOF
run "$CL" /nologo /O2 /MD /c TestWith.c
run "$CL" /nologo /O2 /MD /c TestWithout.c
run "$LINK" /nologo /OUT:TestWith.exe TestWith.obj Math.lib
run "$LINK" /nologo /OUT:TestWithout.exe TestWithout.obj Math.lib
IAT=$("$DUMPBIN" /imports TestWith.exe | awk '/Math.dll/{f=1} f&&/Import Address Table/{print $1; exit}')
echo "--- Math.dll 的 IAT 起始地址 = 0x$IAT"
echo "--- 有 dllimport：一条间接 call，直接打在 IAT 槽上"
"$DUMPBIN" /disasm:nobytes TestWith.exe | grep -iE "call +qword ptr \[.*${IAT}.*h\]" | sed 's/^/    /'
echo "--- 没有 dllimport：先 call 到链接器合成的桩，桩再 jmp 同一个 IAT 槽"
THUNK=$("$DUMPBIN" /disasm:nobytes TestWithout.exe | grep -iE "jmp +qword ptr \[.*${IAT}h\]" | awk '{print $1}' | sed 's/:$//')
echo "    桩地址 = $THUNK，桩体只有一条 jmp："
"$DUMPBIN" /disasm:nobytes TestWithout.exe | grep -A1 "^  ${THUNK}" | sed 's/^/    /'
echo "    而调用点是普通的 call（不再经过 IAT）："
"$DUMPBIN" /disasm:nobytes TestWithout.exe | grep -iE "call +${THUNK}$" | sed 's/^/    /'
echo "--- 两条路都跑得通，结果一致："
run ./TestWith.exe
run ./TestWithout.exe

# ================================================================ 7
hdr "7. 导入表：dumpbin /imports 的完整读法（IAT + INT 两份副本）"
"$DUMPBIN" /imports TestWith.exe | sed -n '/^    Math\.dll/,/^    KERNEL32/p' | sed '$d' | sed 's/^/    /'
echo "--- 上面一块里：Import Address Table / Import Name Table 是同一张数组的两份"
echo "    装载器把解析结果写进 IAT；INT 原样保留，供再次绑定/调试对照用"
echo "--- 依赖的全部 DLL："
"$DUMPBIN" /imports TestWith.exe | grep -E "^ +\S+\.dll" | sed 's/^/    /'
echo "--- api-ms-win-crt-* 在磁盘上根本不存在（Win10 起由 apisetschema 解析）："
ls "$KITS/../../../../Windows/System32" >/dev/null 2>&1
ls /c/Windows/System32 2>/dev/null | grep -c "^api-ms-win-crt" | sed 's/^/    System32 下 api-ms-win-crt-* 文件数: /'
ls -l /c/Windows/System32/ucrtbase.dll /c/Windows/System32/apisetschema.dll 2>/dev/null | awk '{print "    ",$5,$9}'
echo "--- /dependents 是同一份信息的简化版："
run "$DUMPBIN" /dependents TestWith.exe | grep -E "^ +\S+\.dll" | sed 's/^/    /'

# ================================================================ 8
hdr "8. 导出转发（Export Forwarding）"
echo "--- 自建一个纯转发 DLL：自己没有代码，只有一张 .rdata"
cat > Fwd.def <<'EOF'
LIBRARY   Fwd
EXPORTS
    Add = Math.Add
EOF
run "$LINK" /nologo /DLL /NOENTRY /MACHINE:X64 /DEF:Fwd.def /OUT:Fwd.dll
run "$DUMPBIN" /exports Fwd.dll | sed -n '/ordinal hint/,+3p'
echo "--- 转发项的 RVA 列是空的，真正的信息是那串 ASCII \"Math.Add\"："
run "$DUMPBIN" /headers Fwd.dll | sed -n '/SECTION HEADER/,/Summary/p' | grep -E "^ +\.[a-z]" | sed 's/^/    /'
echo "--- 调用验证："
cat > TestFwd.c <<'EOF'
#include <stdio.h>
__declspec(dllimport) double Add(double, double);
int main(void) { printf("via forwarder: %f\n", Add(40.0, 2.0)); return 0; }
EOF
run "$CL" /nologo /O2 /MD TestFwd.c /link Fwd.lib
run ./TestFwd.exe
line
echo "--- 现实中的转发器：KERNEL32.dll 里仍有 211 个转发项，书里那个例子今天还成立"
"$DUMPBIN" /exports "C:/Windows/System32/KERNEL32.dll" 2>/dev/null | grep -c "forwarded to" | sed 's/^/    转发项总数: /'
"$DUMPBIN" /exports "C:/Windows/System32/KERNEL32.dll" 2>/dev/null | grep -iE "HeapAlloc |AcquireSRWLockExclusive |AddDllDirectory " | sed 's/^/    /'

# ================================================================ 9
hdr "9. 文件头里的基地址与 DllCharacteristics"
for f in TestWith.exe Math.dll; do
  echo "--- $f"
  "$DUMPBIN" /headers $f | grep -E "image base" | sed 's/^/    /'
  "$DUMPBIN" /headers $f | grep -E "^ +[0-9A-F]+ DLL characteristics" | sed 's/^/    /'
  "$DUMPBIN" /headers $f | sed -n '/DLL characteristics/,+5p' | grep -E "^ +[A-Z]" | sed 's/^/      /'
done
echo "--- 手工拆位（dumpbin 不会把每一位都写出来）："
echo "    EXE 0x8160 = 0x8000 TERMINAL_SERVER_AWARE | 0x0100 NX_COMPAT | 0x0040 DYNAMIC_BASE | 0x0020 HIGH_ENTROPY_VA"
echo "    DLL 0x0160 =                            0x0100 NX_COMPAT | 0x0040 DYNAMIC_BASE | 0x0020 HIGH_ENTROPY_VA"
echo "--- 也就是说：默认就带 ASLR（DYNAMIC_BASE），ImageBase 只是\"想要的地址\""

# ================================================================ 10
hdr "10. 重定位表：一堆 DIR64 项，按 4 KB 页面分块"
run "$DUMPBIN" /relocations TestWith.exe | sed -n '/BASE RELOCATIONS/,+6p'
echo "--- 块头算法核对：SizeOfBlock = 8 + 2 × 项数"
"$DUMPBIN" /relocations TestWith.exe | sed -n '/BASE RELOCATIONS/,+1p' | sed 's/^/    /'
echo "    （0x2C = 8 + 18×2，正好 18 条 DIR64）"
"$DUMPBIN" /relocations TestWith.exe | grep -c "DIR64" | sed 's/^/    DIR64 项数: /'
echo "--- x64 只有一种重定位类型（DIR64，基址 + 差值），不像 x86 有 HIGHLOW"

# ================================================================ 11
hdr "11. 运行时基址：ASLR 之后，ImageBase 只是建议"
cat > Base.c <<'EOF'
#include <stdio.h>
#include <windows.h>
__declspec(dllimport) double Sub(double, double);
int main(void) {
    HMODULE exe = GetModuleHandleA(NULL);
    HMODULE dll = GetModuleHandleA("Math.dll");
    printf("exe base = %p   (ImageBase 0x140000000)\n", (void *)exe);
    printf("dll base = %p   (ImageBase 0x180000000)\n", (void *)dll);
    printf("Sub slot = %p  -> %f\n", (void *)GetProcAddress(dll, "Sub"), Sub(5.0, 2.0));
    return 0;
}
EOF
run "$CL" /nologo /O2 /MD Base.c Math.lib
echo "--- 默认（DYNAMIC_BASE 置位）："
run ./Base.exe
echo "--- 同一台机器同一次开机内再跑，基址不变（映像的随机偏移是\"每次开机摇一次\"）："
run ./Base.exe
echo "--- 关掉 ASLR：/DYNAMICBASE:NO，exe 精确落在 ImageBase 上"
run "$CL" /nologo /O2 /MD Base.c Math.lib /link /DYNAMICBASE:NO /OUT:BaseFixed.exe
run ./BaseFixed.exe
echo "--- 结论：书里\"EXE 基址 0x400000\"\"DLL 基址 0x10000000\"是 32 位时代的默认值，"
echo "    x64 是 0x140000000 / 0x180000000，而且默认还会被 ASLR 挪走"

# ================================================================ 12
hdr "12. 没有 .reloc 的 DLL 会怎样：/FIXED 撞车实验"
cat > A.c <<'EOF'
__declspec(dllexport) int a1(void) { return 1; }
EOF
cat > B.c <<'EOF'
__declspec(dllexport) int b1(void) { return 2; }
EOF
run "$CL" /nologo /LD /O2 A.c /link /FIXED /BASE:0x180000000 /OUT:A.dll
run "$CL" /nologo /LD /O2 B.c /link /FIXED /BASE:0x180000000 /OUT:B.dll
echo "--- .reloc 节是否存在（0 = 没有，1 = 有）："
for f in A.dll B.dll Math.dll; do printf "    %-10s %s\n" "$f" "$("$DUMPBIN" /headers $f | grep -c '^  \.reloc')"; done
cat > Load2.c <<'EOF'
#include <stdio.h>
#include <windows.h>
int main(void) {
    HMODULE a = LoadLibraryA("A.dll");
    HMODULE b = LoadLibraryA("B.dll");
    printf("A = %p  err=%lu\n", (void *)a, a ? 0UL : GetLastError());
    printf("B = %p  err=%lu\n", (void *)b, b ? 0UL : GetLastError());
    return 0;
}
EOF
run "$CL" /nologo /O2 /MD Load2.c
run ./Load2.exe
echo "    487 = ERROR_INVALID_ADDRESS：B 想要 0x180000000，被 A 占了，又没有重定位表可改"
run "$DUMPBIN" /headers A.dll | grep -E "image base" | sed 's/^/    /'

# ================================================================ 13
hdr "13. editbin /REBASE：事后改基址（书里改默认基址的现代玩法）"
cp Math.dll Rb.dll
echo "--- 改之前："
"$DUMPBIN" /headers Rb.dll | grep "image base" | sed 's/^/    /'
run "$EDITBIN" /nologo /REBASE:BASE=0x20000000 Rb.dll
echo "--- 改之后（.reloc 里的值同步重算，所以还能再被 ASLR 挪）："
"$DUMPBIN" /headers Rb.dll | grep -E "image base" | sed 's/^/    /'

# ================================================================ 14
hdr "14. 延迟载入（Delay Load）"
cat > Dl.c <<'EOF'
#include <stdio.h>
#include <windows.h>
__declspec(dllimport) double Sub(double, double);
static int loaded(void) { return GetModuleHandleA("Math.dll") != NULL; }
int main(void) {
    printf("before first call : Math.dll loaded? %s\n", loaded() ? "yes" : "no");
    double r = Sub(9.0, 4.0);
    printf("after  first call : Math.dll loaded? %s   r=%f\n", loaded() ? "yes" : "no", r);
    return 0;
}
EOF
run "$CL" /nologo /O2 /MD Dl.c Math.lib delayimp.lib /link /DELAYLOAD:Math.dll /OUT:Dl.exe
run ./Dl.exe
echo "--- 代价一：Math.dll 从\"导入表\"挪到了\"延迟导入表\"（DataDirectory[13]）"
"$DUMPBIN" /headers Dl.exe | grep -E "Delay Import Directory" | sed 's/^/    /'
"$DUMPBIN" /imports Dl.exe | grep -n "delay load imports" | sed 's/^/    /'
echo "--- 代价二：KERNEL32 的导入里多出这三个（延迟载入桩要用它们）："
"$DUMPBIN" /imports Dl.exe | grep -E "LoadLibraryExA|GetProcAddress|FreeLibrary" | sed 's/^/    /'
echo "--- 延迟导入表本身："
"$DUMPBIN" /imports Dl.exe | sed -n '/delay load imports/,$p' | sed -n '1,12p' | sed 's/^/    /'

# ================================================================ 15
hdr "15. 显式运行时链接：LoadLibrary / GetProcAddress / FreeLibrary"
cat > Explicit.c <<'EOF'
#include <stdio.h>
#include <windows.h>
typedef double (*PFN)(double, double);
int main(void) {
    HMODULE h = LoadLibraryA("Math.dll");
    if (!h) { printf("LoadLibrary failed: %lu\n", GetLastError()); return 1; }
    PFN f = (PFN)GetProcAddress(h, "Add");
    printf("Add@%p(20,22) = %f\n", (void *)f, f ? f(20.0, 22.0) : 0.0);
    PFN g = (PFN)GetProcAddress(h, "NoSuchFunction");
    printf("NoSuchFunction = %p  err=%lu\n", (void *)g, g ? 0UL : GetLastError());
    FreeLibrary(h);
    printf("after FreeLibrary, GetModuleHandleA = %p\n", (void *)GetModuleHandleA("Math.dll"));
    return 0;
}
EOF
run "$CL" /nologo /O2 /MD Explicit.c
run ./Explicit.exe

# ================================================================ 16
hdr "16. 名字修饰：x64 为什么\"没有 _Add@16\""
cat > Dec.c <<'EOF'
__declspec(dllexport) double Add(double a, double b) { return a + b; }
__declspec(dllexport) double __stdcall AddS(double a, double b) { return a + b; }
__declspec(dllexport) double __cdecl   AddC(double a, double b) { return a + b; }
EOF
echo "--- x64：三种调用约定导出名完全一样，__stdcall/__cdecl 被忽略"
run "$CL" /nologo /LD /O2 Dec.c /Fe:Dec64.dll
"$DUMPBIN" /exports Dec64.dll | sed -n '/ordinal hint/,+5p' | sed 's/^/    /'
echo "--- x86：__stdcall 变成 _AddS@16，参数总字节数钉在名字里"
export LIB="$LIB32"
run "$CL32" /nologo /LD /O2 Dec.c /Fe:Dec32.dll
"$DUMPBIN32" /exports Dec32.dll | sed -n '/ordinal hint/,+5p' | sed 's/^/    /'
export LIB="D:\\visual studio\\VC\\Tools\\MSVC\\14.44.35207\\lib\\x64;C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\10.0.26100.0\\ucrt\\x64;C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\10.0.26100.0\\um\\x64"
line
echo "--- C++ 类导出：重载、构造函数全都进名字里"
cat > Cpp.cpp <<'EOF'
class __declspec(dllexport) Calc {
public:
    double Add(double a, double b) { return a + b; }
    double Add(double a, double b, double c) { return a + b + c; }
};
EOF
run "$CL" /nologo /LD /O2 /EHsc Cpp.cpp /Fe:Cpp64.dll
"$DUMPBIN" /exports Cpp64.dll | sed -n '/ordinal hint/,+6p' | sed 's/^/    /'

# ================================================================ 17
hdr "17. DLL 搜索顺序与三件套安全开关（SetDefaultDllDirectories / AddDllDirectory）"
rm -rf bin work; mkdir -p bin work; cp Math.dll work/
cat > Search.c <<'EOF'
#define _WIN32_WINNT 0x0A00
#include <stdio.h>
#include <windows.h>
static void try_load(const char *tag) {
    HMODULE h = LoadLibraryA("Math.dll");
    printf("%-42s %s (err=%lu)\n", tag, h ? "OK" : "FAIL", h ? 0UL : GetLastError());
    if (h) FreeLibrary(h);
}
int main(void) {
    char cwd[MAX_PATH]; wchar_t wcwd[MAX_PATH];
    GetCurrentDirectoryA(MAX_PATH, cwd);
    printf("cwd = %s\n", cwd);
    try_load("1) default: cwd is searched");
    SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
    try_load("2) after SetDefaultDllDirectories");
    MultiByteToWideChar(CP_ACP, 0, cwd, -1, wcwd, MAX_PATH);
    AddDllDirectory(wcwd);
    try_load("3) after AddDllDirectory(cwd)");
    return 0;
}
EOF
run "$CL" /nologo /O2 /MD Search.c /Fe:bin/Search.exe
echo "--- exe 在 bin/，DLL 在 work/，从 work/ 启动："
cd "$D/work"
run ../bin/Search.exe
cd "$D"
echo "    126 = ERROR_MOD_NOT_FOUND：2) 之后当前目录不再被搜索，这就是现代 Windows 堵 DLL 劫持的办法"

# ================================================================ 18
hdr "18. 绑定导入（editbin /BIND）：还在，但基本失效了"
cp TestWith.exe Bound.exe
run "$EDITBIN" /nologo /BIND Bound.exe
echo "--- 绑定信息写进文件头（每个依赖一个时间戳 + 校验和）："
"$DUMPBIN" /imports Bound.exe | sed -n '/bound import information/,+8p' | sed 's/^/    /'
echo "--- 照样能跑："
run ./Bound.exe
echo "    但 DYNAMIC_BASE 默认开着，模块每次开机被挪到别处，绑定的地址与运行地址对不上，"
echo "    装载器只能丢弃绑定重新解析 —— 这就是\"绑定\"在现代 Windows 上收益极低的原因"

echo
echo "=================================================================="
echo "## 全部实验结束"
echo "=================================================================="
