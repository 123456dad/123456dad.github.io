#!/bin/bash
# 同一个重定位类型在四种产物里的四种命运
# 支撑 07. 动态链接.md 的 7.0.2：类型 != 时机
set -u
WORK=${1:-/root/rltype}
mkdir -p "$WORK"; cd "$WORK"

cat > m.c <<'EOF'
int gv = 7;
void *p = &gv;
int get(void) { return gv; }
int main(void) { return (int)(long)p & 0; }
EOF

hr() { printf '\n======== %s ========\n' "$1"; }

hr "1. .o    -- S=0，两类重定位都还在"
gcc -c -O0 -o m.o m.c
readelf -rW m.o

hr "2. -no-pie 可执行 -- 链接期全部消解，.rela 里没有 gv"
gcc -fno-pie -no-pie -O0 -o m_exec m.c
readelf -rW m_exec
printf -- '--- .data: p 已是绝对地址 ---\n'
readelf -x .data m_exec
printf -- '--- 符号 ---\n'
readelf -sW m_exec | grep -E ' gv$| p$| get$'
printf -- '--- get() ---\n'
objdump -d --disassemble=get m_exec | tail -6

hr "3. -fPIC -pie -- 降级成 RELATIVE，符号名消失"
gcc -fPIC -pie -O0 -o m_pie m.c
readelf -rW m_pie
printf -- '--- .data ---\n'
readelf -x .data m_pie
printf -- '--- get(): GOTPCRELX 被放松成 lea ---\n'
objdump -d --disassemble=get m_pie | tail -6

hr "4. -fPIC -shared -- 原样保留 R_X86_64_64 + GLOB_DAT"
gcc -fPIC -shared -O0 -o m.so m.c
readelf -rW m.so | grep -E 'gv'
printf -- '--- get(): 走 GOT ---\n'
objdump -d --disassemble=get m.so | tail -6

hr "5. 跨模块 PC32：链 .so 直接报错"
cat > ext.c <<'EOF'
extern int gv;
int get2(void) { return gv; }
EOF
gcc -fno-pic -c -O0 -o ext.o ext.c
readelf -rW ext.o | grep gv
gcc -shared -O0 -o ext.so ext.c 2>&1 | head -4

hr "6. 跨模块 PC32 链成非 PIE 可执行：COPY 把变量搬进来，PC32 又能算了"
cat > main2.c <<'EOF'
#include <stdio.h>
extern int gv;
extern int get2(void);
int main(void) { printf("get2=%d gv=%d\n", get2(), gv); return 0; }
EOF
gcc -fno-pie -no-pie -O0 -o m_cross main2.c ext.o ./m.so -Wl,-rpath,'$ORIGIN'
readelf -rW m_cross | grep -E 'gv'
printf -- '--- 运行 ---\n'
./m_cross

hr "7. 四种产物的完整重定位表：除了 p = &gv，还有哪些"
printf -- '--- m.o ---\n';    readelf -rW m.o
printf -- '--- m_exec (-no-pie) ---\n'; readelf -rW m_exec
printf -- '--- m_pie (-fPIC -pie) ---\n'; readelf -rW m_pie
printf -- '--- m.so (-fPIC -shared) ---\n'; readelf -rW m.so
printf -- '--- m.so 里有几条 .rela.plt ---\n'
readelf -SW m.so | grep -c '\.rela\.plt' || true
printf -- '--- m_exec 的 .plt 节（应该在，但只有 PLT0 或干脆没有）---\n'
readelf -SW m_exec | grep -E '\.plt|\.got' || true

hr "8. 为什么没有 JUMP_SLOT：m.c 里一次函数调用都没有。加一句 printf 就有了"
cat > mc.c <<'EOF'
#include <stdio.h>
int gv = 7;
void *p = &gv;
int get(void) { return gv; }
int main(void) { printf("gv=%d\n", get()); return 0; }
EOF
gcc -O0 -o mc_nopie mc.c
readelf -rW mc_nopie | grep -E 'JUMP_SLOT|gv'
printf -- '--- 节区：.plt / .plt.sec 冒出来了 ---\n'
readelf -SW mc_nopie | grep -E '\.plt|\.got' || true
printf -- '--- 运行 ---\n'
./mc_nopie
