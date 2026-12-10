#!/bin/bash
# 动态链接下 S 的确定：S = l_addr + st_value
# 支撑 07. 动态链接.md 的 7.0.1：跨模块符号如何查、如何填
set -u
WORK=${1:-/root/slook}
mkdir -p "$WORK"; cd "$WORK"

cat > lib.c <<'EOF'
int gv = 7;
int read_gv(void) { return gv; }
EOF

cat > host.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <dlfcn.h>
extern int gv;
extern int read_gv(void);
void *p = &gv;
int main(void) {
    Dl_info info;
    dladdr((void *)&gv, &info);
    printf("&gv        = %p\n", (void *)&gv);
    printf("dli_fbase  = %p\n", info.dli_fbase);
    printf("st_value   = 0x%lx\n", (unsigned long)((char *)&gv - (char *)info.dli_fbase));
    printf("p          = %p\n", p);
    printf("*p         = %d\n", *(int *)p);
    printf("read_gv()  = %d\n", read_gv());
    return 0;
}
EOF

gcc -fPIC -shared -O0 -o liba.so lib.c
gcc -fPIC -pie  -O0 -o host host.c ./liba.so -Wl,-rpath,'$ORIGIN'

hr() { printf '\n======== %s ========\n' "$1"; }

hr "1. liba.so 里 gv 的符号与初值"
readelf -sW liba.so | grep -E ' gv$| read_gv$'
readelf -x .data liba.so

hr "2. host 的 .dynsym：gv 是 UND，链接期不知道它在哪"
readelf -sW host | grep -E ' gv$| read_gv$'

hr "3. host 里带 gv 的重定位与文件态槽位"
readelf -rW host | grep -E 'gv'
printf -- '--- .got 文件态（占位，重定位未应用）---\n'
readelf -x .got host

hr "4. 运行时：S = l_addr + st_value"
./host

hr "5. ld.so 的查找过程（LD_DEBUG=bindings）"
LD_DEBUG=bindings ./host 2>&1 | grep -F "symbol" | grep -E "gv|read_gv"

hr "6. 抢占：host2 自己定义 gv=100，库里的 read_gv 跟谁走"
cat > host2.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <dlfcn.h>
int gv = 100;
extern int read_gv(void);
int main(void) {
    Dl_info info;
    dladdr((void *)&gv, &info);
    printf("host 的 &gv   = %p  (在 %s 里)\n", (void *)&gv, info.dli_fname);
    printf("host 看到 *gv = %d\n", gv);
    printf("库里 read_gv()= %d\n", read_gv());
    return 0;
}
EOF
gcc -fPIC -pie -O0 -o host2 host2.c ./liba.so -Wl,-rpath,'$ORIGIN'
./host2
LD_DEBUG=bindings ./host2 2>&1 | grep -F "gv" | head -6
