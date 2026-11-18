#!/usr/bin/env bash
# 第 7 章补充实验：PIC 的"模块内 / 模块外"绑定边界 + 多个 .o 合并后的调用方式
# 用法（WSL 里）：bash elf_pic_bind_lab.sh
set -u
D="$HOME/picbind"
rm -rf "$D"; mkdir -p "$D"; cd "$D" || exit 1
hdr() { printf '\n==== %s ====\n' "$1"; }
body() { printf '%s\n' "$@"; }

hdr "0. 环境"
gcc --version | head -1
ld --version | head -1
/lib/x86_64-linux-gnu/libc.so.6 | head -1
body "uname: $(uname -srm)"

# ---------------------------------------------------------------- 源码
cat > a.c <<'EOF'
/* 翻译单元 a.c —— 和 lib.c 一起链成同一个 libm.so */
int gv = 100;                  /* 全局数据：外部可见，可被抢占 */
int fa(void) { return 1; }     /* 全局函数：外部可见，可被抢占 */
int use_global(void);          /* 前向声明，避免 -Wmissing-prototypes */
EOF

cat > lib.c <<'EOF'
/* 翻译单元 lib.c —— 与 a.c 不同 .o，但最终在同一个 .so 里 */
extern int gv;
int  fa(void);

static int sv = 200;           /* 只在 lib.c 内可见的静态数据 */

/* ① 模块内 + 跨 .o：地址链接期已确定，但绑定不是 local */
int use_global(void)       { return gv + fa(); }
/* ② 模块内 + 本 .o：static 数据，绑定一定是 local */
int use_static(void)       { return sv * 2; }
/* ③ 取模块内全局函数的地址 */
void *addr_fa(void)        { return (void *)fa; }
EOF

cat > same.c <<'EOF'
/* 单文件（同一翻译单元内定义与使用） */
int gv2 = 100;
int fa2(void) { return 1; }
int use2(void) { return gv2 + fa2(); }
EOF

cat > main.c <<'EOF'
#include <stdio.h>
extern int gv;
int  fa(void);
int  use_global(void);
int  use_static(void);
int main(void) {
    printf("gv=%d fa=%d use_global=%d use_static=%d\n",
           gv, fa(), use_global(), use_static());
    return 0;
}
EOF

# ------------------------------------------------------- 1. .o 阶段
hdr "1. 两个 .o（-fPIC -O2）：编译器留下什么重定位"
gcc -O2 -fPIC -c a.c -o a.o
gcc -O2 -fPIC -c lib.c -o lib.o
body "--- lib.o 的重定位（要看 gv 与 fa 的类型）---"
readelf -rW lib.o | sed -n '/\.rela.text/,$p' | grep -vE '^\s*$'
body ""
body "--- lib.o 里三个函数的反汇编 ---"
objdump -dr --no-show-raw-insn lib.o | sed -n '/<use_global>:/,/^$/p;/<use_static>:/,/^$/p;/<addr_fa>:/,/^$/p'

# ------------------------------------------------- 2. 链成 .so（合并）
hdr "2. 两个 .o 链成一个 .so：.text 是合并后的一整段"
gcc -shared -o libm.so a.o lib.o
readelf -SW libm.so | grep -E ' \.(text|plt|got) ' | sed 's/^ *\[ *[0-9]*\] *//'
body ""
body "--- 合并后 fa / use_global / use_static 的最终地址 ---"
nm -n libm.so | grep -E ' (fa|use_global|use_static|addr_fa)$'
body ""
body "--- use_global 反汇编：地址已定，但还是走 GOT / PLT ---"
objdump -d --no-show-raw-insn libm.so | sed -n '/<use_global>:/,/ret/p'
body ""
body "--- use_static 反汇编：static 数据直接 RIP 相对 ---"
objdump -d --no-show-raw-insn libm.so | sed -n '/<use_static>:/,/ret/p'
body ""
body "--- addr_fa 反汇编：取全局函数地址 = 取 GOT 项 ---"
objdump -d --no-show-raw-insn libm.so | sed -n '/<addr_fa>:/,/ret/p'
body ""
body "--- 动态重定位表 ---"
readelf -rW libm.so | grep -E 'gv|fa' || true

# ------------------------------------------- 3. -Bsymbolic 打破抢占
hdr "3. -Wl,-Bsymbolic：承认"不会再被抢"，链接器改写调用"
gcc -shared -Wl,-Bsymbolic -o libm_bsym.so a.o lib.o
objdump -d --no-show-raw-insn libm_bsym.so | sed -n '/<use_global>:/,/ret/p'
body ""
body "--- addr_fa 也变了 ---"
objdump -d --no-show-raw-insn libm_bsym.so | sed -n '/<addr_fa>:/,/ret/p'
body ""
body "--- .text / .plt 尺寸对比 ---"
readelf -SW libm.so      | grep -E ' \.(text|plt) ' | sed 's/^ *\[ *[0-9]*\] */  默认     /'
readelf -SW libm_bsym.so | grep -E ' \.(text|plt) ' | sed 's/^ *\[ *[0-9]*\] */  -Bsymbolic /'
body ""
body "--- 重定位表还剩什么 ---"
readelf -rW libm_bsym.so | grep -E 'gv|fa' || body "  （gv / fa 的重定位全部消失）"

# ------------------------------------------ 4. -fvisibility=hidden
hdr "4. -fvisibility=hidden：让符号从"可抢占"变成"local"，编译器直接假设"
cat > vis.c <<'EOF'
int gv3 = 100;
int fa3(void) { return 1; }
__attribute__((visibility("default")))
int use3(void) { return gv3 + fa3(); }
EOF
gcc -O2 -fPIC -fvisibility=hidden -c vis.c -o vis.o
body "--- vis.o 反汇编（注意 gv3 / fa3 已是 local）---"
objdump -dr --no-show-raw-insn vis.o | sed -n '/<use3>:/,/^$/p'
body ""
body "--- vis.o 符号表（gv3 / fa3 的绑定）---"
readelf -sW vis.o | grep -E ' (gv3|fa3|use3)$'

# ------------------------- 5. 单文件里 -fno-semantic-interposition
hdr "5. 同一翻译单元内：-fno-semantic-interposition 能砍掉 PLT"
gcc -O2 -fPIC -c same.c -o same_def.o
gcc -O2 -fPIC -fno-semantic-interposition -c same.c -o same_nsi.o
body "--- 默认 -fPIC ---"
objdump -dr --no-show-raw-insn same_def.o | sed -n '/<use2>:/,/^$/p'
body "--- 加 -fno-semantic-interposition ---"
objdump -dr --no-show-raw-insn same_nsi.o | sed -n '/<use2>:/,/^$/p'

# ------------------- 6. 跨 .o 时该选项无效，LTO 才有效
hdr "6. 跨 .o 时 -fno-semantic-interposition 无效（编译器看不到对方定义）"
gcc -O2 -fPIC -fno-semantic-interposition -c lib.c -o lib_nsi.o
body "--- lib_nsi.o 的 use_global（gv / fa 的定义在 a.c，编译器看不见）---"
objdump -dr --no-show-raw-insn lib_nsi.o | sed -n '/<use_global>:/,/^$/p'
body ""
body "--- 换 -flto：链接期看到全部定义，能改写 ---"
gcc -O2 -fPIC -flto -fno-semantic-interposition -c lib.c -o lib_lto.o 2>/dev/null || true
gcc -O2 -fPIC -flto -fno-semantic-interposition -c a.c  -o a_lto.o 2>/dev/null || true
gcc -shared -flto -o libm_lto.so lib_lto.o a_lto.o 2>/dev/null || true
if [ -f libm_lto.so ]; then
  objdump -d --no-show-raw-insn libm_lto.so | sed -n '/<use_global>:/,/ret/p'
else
  body "  （本机 gcc 未带 LTO 插件，跳过）"
fi

# ------------------------------------- 7. 主程序一侧的对照
hdr "7. 主程序调用 .so：外部数据走 GOT，外部函数走 PLT"
gcc -O2 -fPIE -c main.c -o main.o
body "--- main.o 反汇编（看 gv / fa 的取法）---"
objdump -dr --no-show-raw-insn main.o | sed -n '/<main>:/,/^$/p'
body ""
gcc -o app main.o -L. -lm -Wl,-rpath,"$D"
body "--- 链接后 app 的 main ---"
objdump -d --no-show-raw-insn app | sed -n '/<main>:/,/ret/p'
body ""
body "--- 运行 ---"
./app

# -------------------------- 8. -ffunction-sections 仍会合并
hdr "8. -ffunction-sections 之后，output section 仍然是同一个 .text"
gcc -O2 -fPIC -ffunction-sections -c a.c   -o a_fs.o
gcc -O2 -fPIC -ffunction-sections -c lib.c -o lib_fs.o
body "--- .o 阶段：每个函数各有自己的节 ---"
readelf -SW a_fs.o | grep -E ' \.text' | sed 's/^ *\[ *[0-9]*\] */  /'
body ""
gcc -shared -Wl,--gc-sections -o libm_fs.so a_fs.o lib_fs.o
body "--- 链接后：全部并回一个 .text ---"
readelf -SW libm_fs.so | grep -E ' \.text' | sed 's/^ *\[ *[0-9]*\] */  /'
body ""
body "--- 但仍走 PLT（合并 ≠ 允许本地绑定）---"
objdump -d --no-show-raw-insn libm_fs.so | sed -n '/<use_global>:/,/ret/p'

# --------------------------------------- 9. rel32 的边界
hdr "9. 相对跳转的射程：rel32 = ±2 GiB"
python3 - <<'PY'
print("  e8/rel32 可编码范围: -2147483648 .. +2147483647 字节（约 ±2 GiB）")
print("  实测 .so 的 .text 大小:")
PY
readelf -SW libm.so | grep -E ' \.text ' | awk '{print "   ", $2, "=", $6, "字节"}'
body ""
body "--- -mcmodel=large 与 -fPIC 是否兼容 ---"
gcc -O2 -fPIC -mcmodel=large -c lib.c -o lib_l.o 2>&1 | head -3 || true

hdr "完成"
body "目录: $D"
