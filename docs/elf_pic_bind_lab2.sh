#!/usr/bin/env bash
set -u
cd "$HOME/picbind" || exit 1
hdr() { printf '\n==== %s ====\n' "$1"; }

hdr "A. static 数据真的是 RIP 相对（避免常量折叠）"
cat > st.c <<'EOF'
static int sv = 200;                     /* 本 .o 私有 */
int use_static(int x) { sv += x; return sv; }
EOF
gcc -O2 -fPIC -c st.c -o st.o
objdump -dr --no-show-raw-insn st.o | sed -n '/<use_static>:/,/^$/p'
body() { printf '%s\n' "$@"; }
body ""
gcc -shared -o libst.so st.o
body "--- 链接成 .so 之后 ---"
objdump -d --no-show-raw-insn libst.so | sed -n '/<use_static>:/,/ret/p'
body ""
body "--- 与 -Bsymbolic 版本的全局变量写法并排（lea 取地址 vs mov 解引用）---"
objdump -d --no-show-raw-insn libm_bsym.so | sed -n '/<use_global>:/,/ret/p'

hdr "B. -Bsymbolic 的 call 是货真价实的 rel32（e8 + 4 字节偏移）"
objdump -d libm.so | sed -n '/<use_global>:/,/ret/p'
body "  ^ 默认：call fa@plt（跳桩）"
body ""
objdump -d libm_bsym.so | sed -n '/<use_global>:/,/ret/p'
body "  ^ -Bsymbolic：e8 直接算到 1100 <fa>"

hdr "C. 可执行文件引用 .so 里的数据：copy relocation"
body "--- app 的重定位表里有没有 COPY ---"
readelf -rW app | grep -iE 'COPY|gv' || body "  （无）"
body ""
body "--- app 自己符号表里的 gv（在 .bss 里分了一份）---"
readelf -sW app | grep -E ' gv$' | sed 's/^ */  /'
readelf -SW app | grep -E ' \.(bss|got) ' | sed 's/^ *\[ *[0-9]*\] */  /'
body ""
body "--- .so 里 gv 的原始地址 ---"
nm -D libm.so | grep -w gv | sed 's/^/  /'
body ""
body "--- 对比：用 -fPIC（不是 -fPIE）编同一个 main.c ---"
gcc -O2 -fPIC -c main.c -o main_pic.o
objdump -dr --no-show-raw-insn main_pic.o | sed -n '/<main>:/,/^$/p' | head -14

hdr "D. -mcmodel=large 下跨模块调用长什么样"
gcc -O2 -fPIC -mcmodel=large -c lib.c -o lib_l.o 2>&1 | head -3
readelf -rW lib_l.o | grep -E 'gv|fa' | sed 's/^/  /'
body ""
objdump -dr --no-show-raw-insn lib_l.o | sed -n '/<use_global>:/,/^$/p'

hdr "E. 静态链接：多 .o 合并 + 全 local 绑定，call 一律 rel32"
cat > s1.c <<'EOF'
int sfa(void) { return 1; }
EOF
cat > s2.c <<'EOF'
int sfa(void);
int suse(void) { return sfa() + 1; }
EOF
gcc -O2 -c s1.c -o s1.o; gcc -O2 -c s2.c -o s2.o
gcc -static -no-pie -o s_app s1.o s2.o
body "--- 静态链接后 suse ---"
objdump -d s_app | sed -n '/<suse>:/,/ret/p'
body ""
body "--- 有没有 PLT 桩指向 sfa ---"
objdump -d s_app | grep -c 'sfa@plt' || true
