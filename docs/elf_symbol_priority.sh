#!/bin/bash
# 共享库符号优先级 / 全局符号介入 / DT_RPATH vs DT_RUNPATH 实测
#
# 用法（在 WSL 里）：
#   cd /mnt/d/My_Desktop/书 && bash elf_symbol_priority.sh
#
# 实验会自动在 ~/sympri 建目录，跑完保留现场，可自行进去改。
# 对应笔记：程序员的自我修养笔记/07. 动态链接.md §7.6.2

set -u
WORK="$HOME/sympri"
rm -rf "$WORK"; mkdir -p "$WORK"; cd "$WORK" || exit 1

sep() { printf '\n========== %s ==========\n' "$1"; }
run() { printf '\n$ %s\n' "$*"; "$@"; }

sep "0. 环境"
gcc --version | head -1
ld --version | head -1
uname -m

sep "1. 准备源码：a1/a2 各定义一个同名函数 a，b1/b2 各自调用它"
cat > a1.c <<'EOF'
#include <stdio.h>
void a(void) { printf("a1.c\n"); }
EOF
cat > a2.c <<'EOF'
#include <stdio.h>
void a(void) { printf("a2.c\n"); }
EOF
cat > b1.c <<'EOF'
void a(void);
void b1(void) { a(); }
EOF
cat > b2.c <<'EOF'
void a(void);
void b2(void) { a(); }
EOF
cat > main.c <<'EOF'
#include <stdio.h>
#include <string.h>
void b1(void); void b2(void);

int main(void)
{
    b1();
    b2();
    /* 把四个 .so 的 VMA 也打出来，省得再单独抓 maps */
    FILE *f = fopen("/proc/self/maps", "r");
    char line[512];
    while (f && fgets(line, sizeof line, f))
        if (strstr(line, "b1.so") || strstr(line, "b2.so") ||
            strstr(line, "a1.so") || strstr(line, "a2.so"))
            fputs(line, stdout);
    if (f) fclose(f);
    return 0;
}
EOF
ls -1 *.c

sep "2. 编译四个共享对象（关键：soname + rpath=\$ORIGIN）"
# soname 让 NEEDED 只记裸文件名；rpath 让库自己能找到同目录的依赖
run gcc -fPIC -shared -O0 -Wl,-soname,a1.so a1.c -o a1.so
run gcc -fPIC -shared -O0 -Wl,-soname,a2.so a2.c -o a2.so
run gcc -fPIC -shared -O0 b1.c ./a1.so -Wl,-soname,b1.so -Wl,-rpath,'$ORIGIN' -o b1.so
run gcc -fPIC -shared -O0 b2.c ./a2.so -Wl,-soname,b2.so -Wl,-rpath,'$ORIGIN' -o b2.so

sep "3. NEEDED 里应该只有裸文件名"
printf '$ readelf -dW b1.so | grep -E "NEEDED|RUNPATH"\n'
readelf -dW b1.so | grep -E "NEEDED|RUNPATH"
printf '$ readelf -dW b2.so | grep -E "NEEDED|RUNPATH"\n'
readelf -dW b2.so | grep -E "NEEDED|RUNPATH"

sep "4. ldd：a1.so / a2.so 被解析到哪"
run ldd b1.so
run ldd b2.so

sep "5. 链接主程序（b1 在前）并运行 → 两个 a1.c"
run gcc -O0 main.c ./b1.so ./b2.so -Wl,-rpath,'$ORIGIN' -Wl,-rpath-link,. -o main
printf '$ readelf -dW main | grep -E "NEEDED|RUNPATH"\n'
readelf -dW main | grep -E "NEEDED|RUNPATH"
run ./main

sep "6. 反转链接顺序（b2 在前）→ 两个 a2.c"
run gcc -O0 main.c ./b2.so ./b1.so -Wl,-rpath,'$ORIGIN' -Wl,-rpath-link,. -o main_rev
run ./main_rev

sep "7. LD_PRELOAD 强行插到最前 → 也是 a2.c"
run env LD_PRELOAD=./a2.so ./main

sep "8. 谁被真正绑定：LD_DEBUG=bindings"
printf '$ LD_DEBUG=bindings ./main 2>&1 | grep "symbol .a."\n'
LD_DEBUG=bindings ./main 2>&1 | grep "symbol \`a'" | head -4

sep "9. 装载与 .init 执行顺序：LD_DEBUG=libs"
printf '$ LD_DEBUG=libs ./main 2>&1 | grep "calling init"\n'
LD_DEBUG=libs ./main 2>&1 | grep "calling init"

sep "10. DT_RUNPATH 不向间接依赖传递（场景 A：库自带 RUNPATH）"
printf '$ readelf -dW b1.so | grep RUNPATH\n'
readelf -dW b1.so | grep RUNPATH
run ./main

sep "11. 场景 B：库去掉 RUNPATH（主程序仍有）→ 加载失败"
run gcc -fPIC -shared -O0 b1.c ./a1.so -o b1b.so
run gcc -fPIC -shared -O0 b2.c ./a2.so -o b2b.so
printf '$ readelf -dW b1b.so | grep -E "NEEDED|RUNPATH"\n'
readelf -dW b1b.so | grep -E "NEEDED|RUNPATH" || true
run gcc -O0 main.c ./b1b.so ./b2b.so -Wl,-rpath,'$ORIGIN' -Wl,-rpath-link,. -o mB
printf '$ readelf -dW mB | grep RUNPATH\n'
readelf -dW mB | grep RUNPATH
printf '$ ./mB\n'
./mB || echo "  → 失败：DT_RUNPATH 只作用于本对象的直接依赖，不传递给间接依赖"

sep "12. 场景 C：换成旧式 DT_RPATH（--disable-new-dtags）→ 又能跑"
run gcc -fPIC -shared -O0 b1.c ./a1.so -Wl,--disable-new-dtags -Wl,-rpath,'$ORIGIN' -o b1c.so
run gcc -fPIC -shared -O0 b2.c ./a2.so -Wl,--disable-new-dtags -Wl,-rpath,'$ORIGIN' -o b2c.so
printf '$ readelf -dW b1c.so | grep -E "RPATH|RUNPATH"\n'
readelf -dW b1c.so | grep -E "RPATH|RUNPATH"
run gcc -O0 main.c ./b1c.so ./b2c.so -Wl,--disable-new-dtags -Wl,-rpath,'$ORIGIN' -Wl,-rpath-link,. -o mC
printf '$ readelf -dW mC | grep -E "RPATH|RUNPATH"\n'
readelf -dW mC | grep -E "RPATH|RUNPATH"
printf '$ ./mC\n'
./mC

sep "13. 附：NEEDED 里出现 '/' 会怎样（依赖库没有 soname）"
run gcc -fPIC -shared -O0 a1.c -o a1ns.so
run gcc -fPIC -shared -O0 b1.c ./a1ns.so -o b1ns.so
printf '$ readelf -dW b1ns.so | grep NEEDED\n'
readelf -dW b1ns.so | grep NEEDED
echo "  → 依赖库没有 soname 时，NEEDED 原样记下链接时给的 ./a1ns.so"
printf '\n$ gcc -O0 main.c ./b1ns.so ./b2.so -Wl,-rpath,$ORIGIN -Wl,-rpath-link,. -o mP2\n'
gcc -O0 main.c ./b1ns.so ./b2.so -Wl,-rpath,'$ORIGIN' -Wl,-rpath-link,. -o mP2
printf '$ readelf -dW mP2 | grep NEEDED\n'
readelf -dW mP2 | grep NEEDED
printf '\n$ ./mP2        （在库目录里能跑）\n'
./mP2 | head -2
printf '\n$ cd /tmp && ~/sympri/mP2\n'
( cd /tmp && "$WORK/mP2" 2>&1 | head -3 )
echo "  ↑ 名字里带 '/' 时 ld.so 直接把它当路径（相对当前工作目录），完全不查 RUNPATH"

sep "完成"
echo "现场保留在 $WORK"
