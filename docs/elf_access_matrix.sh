#!/bin/bash
# 六种访问 × 三种编译选项的重定位矩阵（-fno-pie / -fPIE / -fPIC）
# 支撑 07. 动态链接.md 的 7.0.3 与 7.8.2
set -u
WORK=${1:-/root/accmat}
mkdir -p "$WORK"; cd "$WORK"

cat > t.c <<'EOF'
extern int ext_gv;                 /* 模块外变量 */
void ext_fn(void);                 /* 模块外函数 */
static int st_gv = 1;              /* 模块内 static 变量 */
int in_gv = 2;                     /* 模块内全局变量 */
static void st_fn(void) {}         /* 模块内 static 函数 */
void in_fn(void) {}                /* 模块内全局函数 */
static int use2(void);
void use(void) {
    st_fn(); in_fn(); ext_fn();    /* 三种函数调用 */
    (void)use2();
}
static int use2(void) { return st_gv + in_gv + ext_gv; }
EOF

hr() { printf '\n==== %s ====\n' "$1"; }
for m in -fno-pie -fPIE -fPIC; do
    tag=$(echo $m | tr -cd 'a-zA-Z')
    gcc $m -c -O0 -o t_$tag.o t.c
    hr "$m 的 .o 重定位表"
    readelf -rW t_$tag.o | sed -n '/\.rela\.text/,/^$/p' | head -14
    printf -- '.text 大小: 0x%x\n' "$(size -A t_$tag.o | awk '$1==".text"{print $2}')"
done
hr "md5：-fno-pie 与 -fPIE 是否逐字节同构"
md5sum t_fnopie.o t_fPIE.o
