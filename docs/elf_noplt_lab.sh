#!/bin/bash
# 对应《程序员的自我修养》第 7 章 §7.4.6：-fno-plt 到底改了什么、代价是什么
# 环境：Ubuntu 24.04 / gcc 13.3 / binutils 2.42
set -u
mkdir -p /root/nopltlab
cd /root/nopltlab || exit 1
rm -rf ./*

cat > ext.c <<'EOF'
int ext_fn(int x) { return x + 100; }
EOF
gcc -O2 -fPIC -shared -Wl,-soname,libext.so -o libext.so ext.c

cat > probe.c <<'EOF'
#include <stdio.h>
extern int ext_fn(int);
int local_fn(int x) { return x * 3; }

__attribute__((noinline)) int take_addr(void) {
    int (*p)(int) = local_fn;
    return p(7) + local_fn(1);
}

__attribute__((noinline)) int direct(void) {
    return local_fn(2) + ext_fn(3);
}

int main(void) {
    printf("take=%d direct=%d\n", take_addr(), direct());
    return 0;
}
EOF

echo "############ [1] 体积与节区：默认 vs -fno-plt ############"
gcc -O2 -fno-pie -no-pie probe.c -L. -lext -Wl,-rpath,/root/nopltlab -o a_plt
gcc -O2 -fno-pie -no-pie -fno-plt probe.c -L. -lext -Wl,-rpath,/root/nopltlab -o a_noplt
size a_plt a_noplt
echo
for f in a_plt a_noplt; do
  echo "[$f]"
  readelf -SW "$f" | grep -E '\.plt|\.got|rela\.' | awk '{printf "  %-12s 0x%-6s\n", $2, $6}'
done

echo
echo "############ [2] 默认版：直接调用 vs 取地址后调用 ############"
echo "--- direct() ---"
objdump -d --no-show-raw-insn a_plt | sed -n '/<direct>:/,/^$/p'
echo "--- take_addr() ---"
objdump -d --no-show-raw-insn a_plt | sed -n '/<take_addr>:/,/^$/p'

echo
echo "############ [3] -fno-plt 版：同样两段 ############"
echo "--- direct() ---"
objdump -d --no-show-raw-insn a_noplt | sed -n '/<direct>:/,/^$/p'
echo "--- take_addr() ---"
objdump -d --no-show-raw-insn a_noplt | sed -n '/<take_addr>:/,/^$/p'

echo
echo "############ [4] 重定位类型：JUMP_SLOT -> GLOB_DAT ############"
for f in a_plt a_noplt; do
  echo "[$f]"
  readelf -rW "$f" | grep -E 'JUMP_SLOT|GLOB_DAT' | awk '{printf "  %-30s %s\n", $3, $5}'
done

echo
echo "############ [5] 取地址 与 直接调用 互不影响 ############"
cat > addr.c <<'EOF'
#include <stdio.h>
extern int ext_fn(int);
int (*volatile fp)(int);

__attribute__((noinline)) int addr_case(void) {
    fp = ext_fn;
    return fp(1);
}

__attribute__((noinline)) int direct_case(void) {
    return ext_fn(2);
}

int main(void) {
    printf("addr=%d direct=%d\n", addr_case(), direct_case());
    return 0;
}
EOF

echo "=== 非 PIE（-fno-pie -no-pie）==="
gcc -O2 -fno-pie -no-pie addr.c -L. -lext -Wl,-rpath,/root/nopltlab -o b_plt
gcc -O2 -fno-pie -no-pie -fno-plt addr.c -L. -lext -Wl,-rpath,/root/nopltlab -o b_noplt
echo "--- 默认：addr_case ---"
objdump -d --no-show-raw-insn b_plt | sed -n '/<addr_case>:/,/^$/p'
echo "--- 默认：direct_case ---"
objdump -d --no-show-raw-insn b_plt | sed -n '/<direct_case>:/,/^$/p'
echo "--- 默认：ext_fn 重定位 ---"
readelf -rW b_plt | grep ext_fn
echo "--- -fno-plt：addr_case ---"
objdump -d --no-show-raw-insn b_noplt | sed -n '/<addr_case>:/,/^$/p'
echo "--- -fno-plt：direct_case ---"
objdump -d --no-show-raw-insn b_noplt | sed -n '/<direct_case>:/,/^$/p'
echo "--- -fno-plt：ext_fn 重定位 ---"
readelf -rW b_noplt | grep ext_fn

echo
echo "=== 同一份源码编成 PIE：取地址直接读 GOT，没有桩地址错位 ==="
gcc -O2 addr.c -L. -lext -Wl,-rpath,/root/nopltlab -o b_pie
objdump -d --no-show-raw-insn b_pie | sed -n '/<addr_case>:/,/^$/p'
objdump -d --no-show-raw-insn b_pie | sed -n '/<direct_case>:/,/^$/p'

echo
echo "############ [6] __attribute__((noplt)) 的作用范围 ############"
cat > attr.c <<'EOF'
#include <stdio.h>
extern int puts(const char *) __attribute__((noplt));

__attribute__((noinline)) void f1(void) { puts("one"); }
__attribute__((noinline)) void f2(void) { puts("two"); }
__attribute__((noinline)) void f3(void) { puts("three"); }

int main(void) { f1(); f2(); f3(); return 0; }
EOF
gcc -O1 -fno-pie -no-pie attr.c -o d_attr
sed 's/ __attribute__((noplt))//' attr.c > plain.c
gcc -O1 -fno-pie -no-pie plain.c -o d_plain
echo "--- 带 noplt 声明：三处 puts 全走 GOT ---"
objdump -d --no-show-raw-insn d_attr | grep -E 'call.*puts|jmp.*puts'
readelf -rW d_attr | grep puts
echo "--- 不带声明：三处 puts 全走桩 ---"
objdump -d --no-show-raw-insn d_plain | grep -E 'call.*puts|jmp.*puts'
readelf -rW d_plain | grep puts

echo
echo "############ [7] 混合情形：一 TU 声明 noplt、另一 TU 普通调用，桩落进 .plt.got ############"
cat > tu1.c <<'EOF'
extern int puts(const char *) __attribute__((noplt));
__attribute__((noinline)) void f_noplt(void) { puts("from-tu1-noplt"); }
EOF
cat > tu2.c <<'EOF'
#include <stdio.h>
__attribute__((noinline)) void f_plain(void) { puts("from-tu2-plain"); }
void f_noplt(void);
int main(void) { f_noplt(); f_plain(); return 0; }
EOF
gcc -O1 -fno-pie -no-pie tu1.c tu2.c -o e_mix
echo "--- 两处调用点 ---"
objdump -d --no-show-raw-insn e_mix | grep -E 'call.*puts|jmp.*puts'
echo "--- puts 只有一条 GLOB_DAT，没有 JUMP_SLOT ---"
readelf -rW e_mix | grep -E 'puts|JUMP_SLOT'
echo "--- 桩节 ---"
readelf -SW e_mix | grep -E '\.plt|\.got'
echo "--- .plt.got 内容（复用的是 GLOB_DAT 那个槽）---"
objdump -d --no-show-raw-insn -j .plt.got e_mix | tail -6

echo
echo "############ [8] 运行确认 ############"
./a_plt; ./a_noplt; ./b_plt; ./b_noplt; ./b_pie; ./d_attr; ./d_plain; ./e_mix
