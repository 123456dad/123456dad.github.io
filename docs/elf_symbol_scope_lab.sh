#!/bin/bash
# elf_symbol_scope_lab.sh — 第 7 章补充实验
#   A. -fPIE / -fPIC 是编译选项，产物是 .o，与最终形态无关
#   B. 同一份 -fPIE 的 .o 链成三种产物：PIE / ET_EXEC / .so
#   C. 同一份 -fPIC 的 .o 链成三种产物：全部成功
#   D. .o 阶段还剩什么：可重定位的绝对地址 vs 已算死的偏移
#   E. -fPIE -pie 与 -fPIE -no-pie 的产物差异
#   F. 失败的原因是「符号归属」，不是「位置无关」
#   G. -Bsymbolic 之后，那一格 GOT 还在吗
#   H. 两个 .so 定义同名函数：谁生效
#   I. LD_DEBUG 看绑定过程
#   J. dlopen 各自取各自的符号

set -u
W=$HOME/symscope
rm -rf "$W"; mkdir -p "$W"; cd "$W"

hr() { echo; echo "==================================================================="; echo "## $*"; echo "==================================================================="; }
one() { printf "  %-38s %s\n" "$1" "$2"; }

hr "0. 环境"
gcc --version | head -1
ld --version | head -1
echo "-- 什么都不给时，编译器默认定义哪个宏 --"
printf "  %-14s " "（默认）"
gcc -dM -E -x c /dev/null | grep -E "__PIE__|__PIC__" | tr '\n' ' '; echo
echo "-- 系统自带可执行文件的类型 --"
readelf -hW /usr/bin/true | awk '/Type/{print "  "$2,$3,$4,$5}'

cat > t.c <<'EOF'
int gv = 100;
__attribute__((noinline)) int fa(int x) { return x + 1; }
int main(int argc, char **argv) { (void)argv; gv += fa(argc); return gv; }
EOF

hr "A. -fPIE / -fPIC 是编译选项，产物是 .o，不是可执行文件"
echo "-- 命令里只有 -c，没有 -pie --"
gcc -O2 -fPIE -c t.c -o t_pie.o   && one "gcc -fPIE -c"     "成功"
gcc -O2 -fPIC -c t.c -o t_pic.o   && one "gcc -fPIC -c"     "成功"
gcc -O2 -fno-pie -c t.c -o t_nopie.o && one "gcc -fno-pie -c" "成功"
echo
echo "-- 三个 .o 的类型完全一样 --"
file t_pie.o t_pic.o t_nopie.o | sed 's/^/  /'
echo
echo "-- 对全局变量 gv 的重定位，三者分道扬镳 --"
for f in t_pie.o t_pic.o t_nopie.o; do
    printf "  %-12s " "$f"
    readelf -rW "$f" | awk '/ gv/ {print $3}' | sort -u | tr '\n' ' '; echo
done
echo
echo "-- 对函数 fa 的调用重定位，三者一模一样，都叫 PLT32 --"
for f in t_pie.o t_pic.o t_nopie.o; do
    printf "  %-12s " "$f"
    readelf -rW "$f" | awk '/ fa/ {print $3}'
done
echo
echo "-- 编译期就定义了不同的宏 --"
for c in -fno-pie -fPIE -fPIC; do
    printf "  %-10s " "$c"
    gcc $c -dM -E -x c /dev/null | grep -E "__PIE__|__PIC__" | tr '\n' ' '
    echo
done

hr "B. 同一份 -fPIE 的 .o，链成三种产物"
echo "-- 链成 PIE --"
gcc -pie -o p_pie t_pie.o && one "gcc -pie" "成功"
readelf -hW p_pie | awk '/Type/{print "     "$2,$3,$4,$5}'
echo
echo "-- 链成非 PIE 可执行文件 --"
gcc -no-pie -o p_exec t_pie.o && one "gcc -no-pie" "成功"
readelf -hW p_exec | awk '/Type/{print "     "$2,$3,$4,$5}'
echo
echo "-- 链成共享库 --"
one "gcc -shared" "失败"
gcc -shared -o p_so.so t_pie.o 2>&1 | grep -E "relocation|final link" | sed 's/^/     /'

hr "C. 同一份 -fPIC 的 .o，链成三种产物：全部成功"
gcc -pie    -o c_pie    t_pic.o && one "gcc -fPIC -c 后 -pie" "成功 $(readelf -hW c_pie | awk '/Type/{print $2}')"
gcc -no-pie -o c_exec   t_pic.o && one "gcc -fPIC -c 后 -no-pie" "成功 $(readelf -hW c_exec | awk '/Type/{print $2}')"
gcc -shared -o c_so.so  t_pic.o && one "gcc -fPIC -c 后 -shared" "成功 $(readelf -hW c_so.so | awk '/Type/{print $2}')"

hr "D. .o 阶段还剩什么：可重定位的绝对地址 vs 已算死的偏移"
echo "-- 数据段里存指针：这是一个绝对值，但有重定位记录 --"
cat > ab.c <<'EOF'
int arr[4] = {1, 2, 3, 4};
int *p = arr;
int main(void) { return *p; }
EOF
for c in -fno-pie -fPIE -fPIC; do
    gcc -O2 $c -c ab.c -o "ab$(echo $c | tr -d -).o"
    printf "  %-10s " "$c"
    readelf -rW "ab$(echo $c | tr -d -).o" | awk '/ arr/ {print $3}'
done
echo "  三种编法都是 R_X86_64_64（64 位绝对地址），链接器都能改写"
echo
echo "-- 既然有重定位记录，链成 PIE 全都成功 --"
for c in -fno-pie -fPIE -fPIC; do
    printf "  %-10s " "$c"
    if gcc -pie -o "abpie$(echo $c | tr -d -)" "ab$(echo $c | tr -d -).o" 2>/dev/null; then echo "成功"; else echo "失败"; fi
done
echo
echo "-- PIE 里那条绝对地址变成了 RELATIVE，装载时加 bias --"
readelf -rW abpiefPIE 2>/dev/null | grep -E "RELATIVE" | head -3 | sed 's/^/  /'

hr "E. -fPIE -pie 与 -fPIE -no-pie 的产物差异"
for f in p_pie p_exec; do
    echo "-- $f --"
    readelf -hW "$f" | awk '/Type/{print "   Type     : "$2,$3,$4}'
    printf "   PT_INTERP: "; readelf -lW "$f" | grep -c INTERP
    fl=$(readelf -dW "$f" | awk '/FLAGS_1/{for(i=4;i<=NF;i++) printf "%s ", $i}' | sed 's/ *$//')
    printf "   FLAGS_1  : %s\n" "${fl:-（无）}"
    printf "   重定位条数: "; readelf -rW "$f" | grep -cE "^[0-9a-f]{16}"
    printf "   main 地址 : "; nm "$f" | awk '/ T main$/{print $1}'
done

hr "F. 失败的原因是「符号归属」，不是「位置无关」"
echo "-- 把 gv 改成 static：同样 -fPIE，链 .so 立刻成功 --"
cat > loc.c <<'EOF'
static int sv = 1;
__attribute__((noinline)) int use_static(void) { return sv; }
EOF
gcc -O2 -fPIE -c loc.c -o loc.o
rel=$(readelf -rW loc.o | awk '/ sv/ {print $3}' | sort -u)
one "-fPIE 下 sv 的重定位" "${rel:-（无重定位，直接相对）}"
gcc -shared -o loc.so loc.o && one "-fPIE 的 loc.o 链成 .so" "成功"
echo
echo "  同一个 -fPIE，只有全局符号才失败，static 完全没事。"
echo "  所以链接器拒绝的不是「相对地址」，是「相对一个归属未定的符号」。"
echo
echo "-- 反过来：-fno-pie 在 x86-64 上也能链成 PIE --"
gcc -pie -o n_pie t_nopie.o && one "-fno-pie 的 .o 链成 PIE" "成功（原书 i386 时代会失败）"
echo "  因为 x86-64 的 -fno-pie 仍用 RIP 相对（PC32 重定位），"
echo "  和 -fPIE 的差别只剩「敢不敢假设符号归属」，而链接器还能改。"

hr "G. -Bsymbolic 之后，那一格 GOT 还在吗"
cat > lib.c <<'EOF'
int fn(int x) { return x + 1; }
int inner_call(int x) { return fn(x); }
EOF
gcc -O2 -fPIC -shared -o libdef.so lib.c
gcc -O2 -fPIC -shared -Wl,-Bsymbolic -o libsym.so lib.c

for f in libdef.so libsym.so; do
    echo "-- $f --"
    printf "   fn 的地址        : "; nm -D --defined-only "$f" | awk '/ fn$/{print $1}'
    echo   "   inner_call 里怎么调 fn:"
    objdump -d --no-show-raw-insn "$f" | sed -n '/<inner_call>:/,/ret/p' | grep -E "^ +[0-9a-f]+:.*(jmp|call)" | sed 's/^/     /'
    printf "   重定位表里的 fn  : "
    if readelf -rW "$f" | grep -qw fn; then
        echo; readelf -rW "$f" | grep -w fn | sed 's/^/     /'
    else
        echo "（一条都没有）"
    fi
    echo   "   .got / .got.plt 尺寸:"
    readelf -SW "$f" | awk '$2 ~ /^\.got/ {printf "     %-9s 0x%s 字节\n", $2, $6}'
    echo
done
echo "  默认：0x20 字节的 .got.plt = 3 个保留槽 + fn 一槽，槽里有 JUMP_SLOT 重定位"
echo "  -Bsymbolic：0x18 字节 = 只剩 3 个保留槽，fn 的槽根本没被创建"

hr "H. 两个 .so 定义同名函数：谁生效"
cat > a.c <<'EOF'
int foo(void) { return 1; }
int a_call(void) { return foo(); }
EOF
cat > b.c <<'EOF'
int foo(void) { return 2; }
int b_call(void) { return foo(); }
EOF
gcc -O2 -fPIC -shared -o liba.so a.c
gcc -O2 -fPIC -shared -o libb.so b.c
gcc -O2 -fPIC -shared -Wl,-Bsymbolic -o libbs.so b.c

cat > m.c <<'EOF'
#include <stdio.h>
int foo(void); int a_call(void); int b_call(void);
int main(void) {
    printf("foo()=%d  a_call()=%d  b_call()=%d\n", foo(), a_call(), b_call());
    return 0;
}
EOF
gcc -o app_ab m.c -L. -la -lb  -Wl,-rpath,"$W"
gcc -o app_ba m.c -L. -lb -la  -Wl,-rpath,"$W"
gcc -o app_as m.c -L. -la -lbs -Wl,-rpath,"$W"

echo "-- 链接顺序 --la --lb（libb 是默认编法）--"
readelf -dW app_ab | awk '/NEEDED/{print "   "$5}'
printf "   运行结果: "; ./app_ab
echo
echo "-- 链接顺序 --lb --la --"
readelf -dW app_ba | awk '/NEEDED/{print "   "$5}'
printf "   运行结果: "; ./app_ba
echo
echo "-- libb 换成 -Bsymbolic 版（libbs）--"
printf "   运行结果: "; ./app_as
echo
echo "-- 两份 foo 的代码都在内存里，地址还恰好一样 --"
printf "   liba.so 的 foo: "; nm -D --defined-only liba.so | awk '/ foo$/{print $1}'
printf "   libb.so 的 foo: "; nm -D --defined-only libb.so | awk '/ foo$/{print $1}'
echo "   区别只在「谁的那一格 GOT 被填上」"

hr "I. LD_DEBUG 看绑定过程"
echo "-- app_ab：libb 内部调自己的 foo，被解析到了 liba --"
LD_DEBUG=bindings ./app_ab 2>&1 | grep -F "symbol \`foo'" | sed 's/^/  /'
echo
echo "-- app_as：libbs 内部不再参与全局查找，只看得到主程序那一处 --"
LD_DEBUG=bindings ./app_as 2>&1 | grep -F "symbol \`foo'" | sed 's/^/  /'

hr "J. dlopen 各自取各自的符号"
cat > d.c <<'EOF'
#include <stdio.h>
#include <dlfcn.h>
int main(void) {
    void *ha = dlopen("./liba.so", RTLD_NOW | RTLD_LOCAL);
    void *hb = dlopen("./libb.so", RTLD_NOW | RTLD_LOCAL);
    if (!ha || !hb) { printf("dlopen 失败: %s\n", dlerror()); return 1; }
    int (*fa)(void) = (int (*)(void))dlsym(ha, "foo");
    int (*fb)(void) = (int (*)(void))dlsym(hb, "foo");
    printf("liba 的 foo = %d\n", fa());
    printf("libb 的 foo = %d\n", fb());
    return 0;
}
EOF
gcc -o dapp d.c -ldl
./dapp | sed 's/^/  /'
echo
echo "  两份定义在符号表里共存，只在「全局查找链」上才分先后"

hr "汇总"
cat <<'TXT'
  编译期（-fPIE / -fPIC）：决定生成什么代码，只管假设有多强
  链接期（-pie / -no-pie / -shared）：决定产物是哪种 ELF 类型

  能不能链成功 = 编译期的假设 是否被 链接期的产物 接受

    选项        编译期假设                     能链成
    -fno-pie    地址写死                        ET_EXEC（x86-64 上 PIE 也行）
    -fPIE       符号归属已定（我就是老大）      PIE 或 ET_EXEC，不能 .so
    -fPIC       什么都不假设                   全部可以

  越往下越保守，代码越多；越往上越快，适用面越窄。
TXT

echo
echo "done. 工作目录: $W"
