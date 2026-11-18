#!/usr/bin/env bash
# 第 7 章补充实验：PIE 内部的绑定，以及"为什么 .so 内部调用还要绕 PLT"
# 用法（WSL 里）：bash elf_pie_bind_lab.sh
set -u
D="$HOME/piebind"
rm -rf "$D"; mkdir -p "$D"; cd "$D" || exit 1
hdr() { printf '\n==== %s ====\n' "$1"; }
b()   { printf '%s\n' "$@"; }

hdr "0. 环境"
gcc --version | head -1
ld --version | head -1

# ------------------------------------------------------------ 源码
cat > app.c <<'EOF'
#include <stdio.h>

int gv = 100;                                  /* 本可执行文件定义的全局数据 */
__attribute__((noinline)) int fa(int x) { return x + 1; }        /* 全局函数 */
__attribute__((noinline)) static int fs(int x) { return x + 2; } /* 本文件私有 */

int use_local(int x) { return gv + fa(x) + fs(x); }
void *addr_fa(void) { return (void *)fa; }
void *addr_gv(void) { return (void *)&gv; }

extern int ext_g;                              /* 别人 .so 里的数据 */
extern int ext_f(int);                         /* 别人 .so 里的函数 */
extern int inner_call(int);
int use_ext(int x) { return ext_g + ext_f(x); }

int main(void) {
    printf("use_local=%d use_ext=%d inner_call=%d\n",
           use_local(1), use_ext(1), inner_call(1));
    return 0;
}
EOF

cat > libext.c <<'EOF'
int ext_g = 7;
__attribute__((noinline)) int ext_f(int x) { return x * 10; }
EOF

cat > libinner.c <<'EOF'
/* 库自己定义的全局函数，供库自己（和外部）调用 */
__attribute__((noinline)) int ifn(int x) { return x + 1; }
__attribute__((noinline)) int inner_call(int x) { return ifn(x); }
EOF

cat > libpre.c <<'EOF'
/* 用来抢占 ifn 的"恶意"实现 */
__attribute__((noinline)) int ifn(int x) { (void)x; return 999; }
EOF

hdr "1. 四个产物"
gcc -O2 -fPIC -shared -o libext.so        libext.c
gcc -O2 -fPIC -shared -o libinner.so      libinner.c
gcc -O2 -fPIC -shared -o libinner_bsym.so libinner.c -Wl,-Bsymbolic
gcc -O2 -fPIC -shared -o libpre.so        libpre.c
gcc -O2 -fPIE -pie -o app_pie  app.c -L. -lext -linner      -Wl,-rpath,"$D"
gcc -O2 -fPIC -pie -o app_pic  app.c -L. -lext -linner      -Wl,-rpath,"$D"
gcc -O2 -fPIE -pie -o app_bsym app.c -L. -lext -linner_bsym -Wl,-rpath,"$D"
ls -1 *.so app_* | sed 's/^/  /'
b ""
b "--- 三个 app 的 ELF 类型（都是 DYN，因为都是 PIE）---"
for f in app_pie app_pic app_bsym; do
  printf '  %-9s ' "$f"; readelf -hW "$f" | grep -o 'DYN (Position-Independent Executable file)'
done

# --------------------------------------------- 2. -fPIE 的可执行文件
hdr "2. -fPIE -pie：内部一切直接寻址"
b "--- use_local：gv 直接读，fa() 直接 call ---"
objdump -d --no-show-raw-insn app_pie | sed -n '/<use_local>:/,/ret/p'
b ""
b "--- addr_fa：取自己函数的地址，只一条 lea ---"
objdump -d --no-show-raw-insn app_pie | sed -n '/<addr_fa>:/,/ret/p'
b ""
b "--- addr_gv ---"
objdump -d --no-show-raw-insn app_pie | sed -n '/<addr_gv>:/,/ret/p'
b ""
b "--- use_ext：外部数据与外部函数 ---"
objdump -d --no-show-raw-insn app_pie | sed -n '/<use_ext>:/,/ret/p'
b ""
b "--- 全程序有几处 call 走了 PLT ---"
objdump -d app_pie | grep -E 'call.*@plt' | sed 's/^/  /'
b ""
b "--- 重定位表里与本程序自身符号有关的部分 ---"
readelf -rW app_pie | grep -E ' (gv|fa)$' | sed 's/^/  /' || b "  （gv / fa 没有任何重定位）"

# --------------------------------------------- 3. -fPIC 的可执行文件
hdr "3. -fPIC -pie：同一份源码，编译器按"可被抢占"编"
b "--- use_local ---"
objdump -d --no-show-raw-insn app_pic | sed -n '/<use_local>:/,/ret/p'
b ""
b "--- addr_fa ---"
objdump -d --no-show-raw-insn app_pic | sed -n '/<addr_fa>:/,/ret/p'
b ""
b "--- 与 -fPIE 版的 .text 大小对比 ---"
readelf -SW app_pie | grep -E ' \.text ' | sed 's/^ *\[ *[0-9]*\] */  -fPIE  /'
readelf -SW app_pic | grep -E ' \.text ' | sed 's/^ *\[ *[0-9]*\] */  -fPIC  /'

# -------------------------------- 4. copy relocation：外部数据到底怎么访问
hdr "4. 外部数据：copy relocation 让它"看起来"也是相对的"
b "--- app_pie 的重定位表 ---"
readelf -rW app_pie | grep -iE 'COPY|ext_g' | sed 's/^/  /'
b ""
b "--- ext_g 在 app 的 .bss 里有一份副本吗 ---"
readelf -sW app_pie | grep -E ' ext_g$' | sed 's/^ */  /'
readelf -SW app_pie | grep -E ' \.bss ' | sed 's/^ *\[ *[0-9]*\] */  /'
b ""
b "--- 禁用 copy reloc（-z nocopyreloc）之后 ---"
gcc -O2 -fPIE -pie -Wl,-z,nocopyreloc -o app_nocopy app.c -L. -lext -linner -Wl,-rpath,"$D" 2>&1 | head -3
if [ -f app_nocopy ]; then
  objdump -d --no-show-raw-insn app_nocopy | sed -n '/<use_ext>:/,/ret/p'
  b ""
  readelf -rW app_nocopy | grep -E 'ext_g|ext_f' | sed 's/^/  /'
fi

# ------------------------------------- 5. 为什么 .so 内部调用要走 PLT
hdr "5. .so 内部调用自己的全局函数：走 PLT 桩"
objdump -d --no-show-raw-insn libinner.so | sed -n '/<inner_call>:/,/ret/p'
b ""
b "--- 对比：libinner_bsym.so（-Bsymbolic）---"
objdump -d --no-show-raw-insn libinner_bsym.so | sed -n '/<inner_call>:/,/ret/p'

hdr "6. 这层桩到底有什么用：LD_PRELOAD 实测"
b "--- 正常跑 ---"
b "  app_pie        : $(./app_pie | head -1)"
b "  app_bsym       : $(./app_bsym | head -1)"
b ""
b "--- LD_PRELOAD=libpre.so（它把 ifn 实现成 return 999）---"
b "  app_pie        : $(LD_PRELOAD=./libpre.so ./app_pie | head -1)"
b "  app_bsym       : $(LD_PRELOAD=./libpre.so ./app_bsym | head -1)"
b ""
b "  ↑ app_pie 里 .so 的 ifn 被抢走了（inner_call=999）"
b "  ↑ app_bsym 里 -Bsymbolic 让它直接 call，抢不动"

hdr "7. 可执行文件自身能不能被抢"
b "--- 给主程序 -rdynamic，让 fa 进 .dynsym，再造一个抢它的 preload ---"
sed 's/ifn/fa/g' libpre.c > libpre_fa.c
gcc -O2 -fPIC -shared -o libpre_fa.so libpre_fa.c
gcc -O2 -fPIE -pie -rdynamic -o app_rdyn app.c -L. -lext -linner -Wl,-rpath,"$D"
b "  app_rdyn              : $(./app_rdyn | head -1)"
b "  app_rdyn + preload fa : $(LD_PRELOAD=./libpre_fa.so ./app_rdyn | head -1)"
b "  ↑ use_local 仍是 2：解析链顶端就是主程序本身，没人能抢"

hdr "8. 小结数据"
b "  -fPIE 的 .text 里 call 到 PLT 的条数: $(objdump -d app_pie | grep -c 'call.*@plt')"
b "  -fPIE 的 use_local 里有几条指令    :  见第 2 节"
b "  libinner.so 的 inner_call 走 PLT   :  见第 5 节"
