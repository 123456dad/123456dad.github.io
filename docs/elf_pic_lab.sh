#!/usr/bin/env bash
# -fno-pic / -fPIE / -fPIC 三者的代码生成差异
set -u
W=/root/pic_lab
rm -rf "$W"; mkdir -p "$W"; cd "$W"

cat > t.c <<'EOF'
int gv = 1;
extern int ext_fn(int);
int call_ext(int x) { return ext_fn(x); }
int bump(void)      { return ++gv; }
int *addr(void)     { return &gv; }
EOF

cat > u.c <<'EOF'
int ext_fn(int x) { return x * 2; }
EOF

echo "########## 1. .o 里的重定位：谁要经过 GOT ##########"
for m in -fno-pic -fPIE -fPIC; do
  tag=$(echo "$m" | tr -d '-')
  gcc -c -O1 "$m" -o "$tag.o" t.c
  echo "--- gcc $m ---"
  objdump -dr "$tag.o" | grep -E "R_X86_64" | sed 's/^ *//'
done

echo
echo "########## 2. bump() 的机器码：直接访问 vs 走 GOT ##########"
for m in -fno-pic -fPIE -fPIC; do
  tag=$(echo "$m" | tr -d '-')
  echo "--- gcc $m ---"
  objdump -d --no-show-raw-insn "$tag.o" | sed -n '/<bump>:/,/^$/p' | sed 's/^ *//' | grep -v "^$"
done

echo
echo "########## 3. call_ext()：调用外部函数的三条路径 ##########"
for m in -fno-pic -fPIE -fPIC; do
  tag=$(echo "$m" | tr -d '-')
  echo "--- gcc $m ---"
  objdump -d --no-show-raw-insn "$tag.o" | sed -n '/<call_ext>:/,/^$/p' | sed 's/^ *//' | grep -v "^$"
done

echo
echo "########## 4. 链成可执行文件：PIE 的标志位 ##########"
gcc -fPIE -pie  -O1 -o a_pie  t.c u.c
gcc -no-pie     -O1 -o a_exec t.c u.c
for f in a_pie a_exec; do
  echo "--- $f ---"
  readelf -hW "$f" | grep -E "Type:"
  readelf -dW "$f" | grep -E "FLAGS_1|FLAGS " | head -2
done

echo
echo "########## 5. 同样 -fPIC 代码链成 .so 与链成可执行文件 ##########"
gcc -shared -fPIC -O1 -o libt.so t.c u.c 2>&1 | head -2
readelf -dW libt.so | grep -E "FLAGS_1|SONAME" | head -2
echo "( .so 即使内容可用，DF_1_PIE 不会出现 )"
gcc -fPIC -pie -O1 -o a_from_pic t.c u.c 2>&1 | head -2
readelf -dW a_from_pic | grep -E "FLAGS_1" | head -1

echo
echo "########## 6. 本机 gcc 的默认值 ##########"
gcc -v 2>&1 | tr ' ' '\n' | grep -E "enable-default-pie|enable-default-ssp" || echo "（未开启默认 PIE）"

#include <stdio.h>
extern int bump(void);
int main(void) { printf("%d\n", bump()); return 0; }
EOF

echo "########## 4. 可执行文件的类型与 PIE 标志 ##########"
gcc -fPIE -pie -O1 -o a_pie  t.c u.c m.c
gcc -no-pie    -O1 -o a_exec t.c u.c m.c
for f in a_pie a_exec; do
  echo "--- $f ---"
  readelf -hW "$f" | grep -E "Type:"
  readelf -dW "$f" | grep -E "FLAGS_1|FLAGS" | head -2
done

echo
echo "########## 5. 同一份 -fPIC 代码，两种产物 ##########"
gcc -shared -fPIC -O1 -o libt.so t.c u.c
echo "--- libt.so ---"
readelf -hW libt.so | grep -E "Type:"
echo "  FLAGS_1 条数: $(readelf -dW libt.so | grep -c FLAGS_1)  （PIE 标志不存在）"
gcc -fPIC -pie -O1 -o a_from_pic t.c u.c m.c
echo "--- a_from_pic（-fPIC 编译 + -pie 链接） ---"
readelf -dW a_from_pic | grep -E "FLAGS_1" | head -1

echo
echo "########## 6. 同样 -O1，-fPIE 与 -fPIC 生成的 bump() ##########"
gcc -fPIE -pie -O1 -o a_pie2 t.c u.c m.c
gcc -fPIC -pie -O1 -o a_pic2 t.c u.c m.c
for f in a_pie2 a_pic2; do
  echo "--- $f ---"
  objdump -d --no-show-raw-insn "$f" | sed -n '/<bump>:/,/^$/p' | sed 's/^ *//' | grep -v "^$"
done

echo
echo "########## 7. 两份产物的 .text 与 .got 大小 ##########"
for f in a_pie2 a_pic2; do
  echo "--- $f ---"
  size -A "$f" | grep -E "^\.text|^\.got|^\.data"
done
