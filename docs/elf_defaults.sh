#!/bin/bash
# gcc 默认状态基线：优化级别、PIC/PIE、绑定策略、以及 -o 与 -O 的区别
# 支撑 07. 动态链接.md 的 §7.0.3「默认基线」与铁律 1 的反例
set -u
WORK=${1:-/root/defopt}
mkdir -p "$WORK"; cd "$WORK"

hr() { printf '\n======== %s ========\n' "$1"; }

cat > t.c <<'EOF'
int gv = 7;
static int sv = 3;
int get(void) { return gv + sv; }
int main(void) { return get() & 0; }
EOF

cat > a32.c <<'EOF'
int gv = 7;
int addr_low(void) { return (int)(long)&gv; }
EOF

hr "1. 默认优化级别：不加 -O 就是 -O0"
printf -- '--- 不加任何 -O，__OPTIMIZE__ 定义了几次（0 = 未定义）---\n'
echo | gcc -dM -E -x c - | grep -c '__OPTIMIZE__' || true
printf -- '--- 加 -O ---\n'
echo | gcc -O -dM -E -x c - | grep '__OPTIMIZE__'
printf -- '--- -O 与 -O1 的优化开关是否完全一致（无输出=一致）---\n'
diff <(gcc -Q --help=optimizers -O  2>/dev/null) \
     <(gcc -Q --help=optimizers -O1 2>/dev/null) && echo "(identical)"

hr "2. 默认 PIC 状态：-fPIE 是开的"
gcc -Q --help=common | grep -E '\-f(pic|PIC|pie|PIE)'
printf -- '--- 默认宏 ---\n'
echo | gcc -dM -E -x c - | grep -E '__PIC__|__PIE__'
printf -- '--- 坑：-Q --help=common 里 -fPIC 也显示 enabled，但它只是级别开关 ---\n'
printf -- '--- 加 -fno-pie 后两个都灭 ---\n'
gcc -fno-pie -Q --help=common | grep -E '\-f(pic|PIC|pie|PIE)'

hr "3. 默认链接策略：-pie -z now -z relro"
printf -- '--- spec 原文 ---\n'
gcc -dumpspecs | grep -o '%{static|shared|r:;!no-pie:-pie -z now}'
gcc -dumpspecs | grep -o -- '-z relro'
printf -- '--- 默认产物的 ELF 头与动态标志 ---\n'
gcc -O0 -o t_default t.c
readelf -hW t_default | grep -E 'Type:'
readelf -dW t_default | grep FLAGS_1
printf -- '--- 显式 -z lazy 后 NOW 消失 ---\n'
gcc -O0 -Wl,-z,lazy -o t_lazy t.c && readelf -dW t_lazy | grep FLAGS_1

hr "4. 默认 / -fPIE / -fno-pie：普通代码的 .o 完全相同"
gcc -c -O0 -o d.o t.c
gcc -c -O0 -fPIE    -o p.o t.c
gcc -c -O0 -fno-pie -o n.o t.c
md5sum d.o p.o n.o

hr "5. 反例：把地址当 32 位立即数时，-fno-pie 才不一样"
gcc -c -O2 -fno-pie -o a_nopie.o a32.c
gcc -c -O2 -fPIE    -o a_fPIE.o  a32.c
gcc -c -O2 -fPIC    -o a_fPIC.o  a32.c
md5sum a_nopie.o a_fPIE.o a_fPIC.o
printf -- '--- -fno-pie：R_X86_64_32 ---\n'
objdump -dr --disassemble=addr_low a_nopie.o | tail -5
printf -- '--- -fPIE：R_X86_64_PC32 ---\n'
objdump -dr --disassemble=addr_low a_fPIE.o | tail -5
printf -- '--- -fPIC：R_X86_64_GOTPCRELX ---\n'
objdump -dr --disassemble=addr_low a_fPIC.o | tail -5

hr "6. -fPIC 的 .o 链成 PIE：GOT 槽被放松成 lea"
gcc -O0 -fPIC -o t_pic t.c
printf -- '--- 默认版 get() ---\n'; objdump -d --disassemble=get t_default | grep -A7 '<get>:'
printf -- '--- -fPIC 版 get() ---\n'; objdump -d --disassemble=get t_pic | grep -A7 '<get>:'
printf -- '--- -fPIC 版里还有没有 gv 的 GOT 重定位（应该没有）---\n'
readelf -rW t_pic | grep -E 'gv' || echo '(none)'

hr "7. -o 与 -O 的区别"
cat > hello.c <<'EOF'
#include <stdio.h>
int main(void) { printf("hi\n"); return 0; }
EOF
printf -- '--- -o 只决定输出文件名 ---\n'
gcc -O0 -o weird_name hello.c && ls -l weird_name
printf -- '--- -O 不写数字等于 -O1 ---\n'
echo | gcc -O -dM -E -x c - | grep '__OPTIMIZE__'
printf -- '--- 手滑成 -o2 会得到一个名叫 2 的文件 ---\n'
gcc -o2 hello.c 2>/dev/null; ls -l 2 2>/dev/null && echo "（文件 2 就是产物）" ; rm -f 2
