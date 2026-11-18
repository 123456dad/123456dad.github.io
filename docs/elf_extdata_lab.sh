#!/bin/bash
# 第 7 章补充实验：外部数据到底怎么被访问
# 同一个 extern int ext_g，三种编法/链接选项，看代码与重定位表怎么变
# 在 WSL (gcc 13.3 / glibc 2.39 / binutils 2.42) 里直接 bash 运行

D=~/extdata
rm -rf "$D"; mkdir -p "$D"; cd "$D"

echo "==== 0. 环境 ===="
gcc --version | head -1
ld --version | head -1

cat > ext.c <<'EOF'
int ext_g = 7;
int ext_f(int x) { return x + 1; }
EOF

cat > app.c <<'EOF'
#include <stdio.h>
extern int ext_g;
extern int ext_f(int);
int local_g = 100;

int main(void) {
    printf("ext_g=%d local_g=%d ext_f(1)=%d\n", ext_g, local_g, ext_f(1));
    return 0;
}
EOF

gcc -O2 -fPIC -shared -o libext.so ext.c

echo
echo "==== 1. libext.so 里的 ext_g 在哪 ===="
nm -D --defined-only libext.so | grep -E "ext_g|ext_f"

build() {   # $1=输出名  $2...=额外选项
    local out=$1; shift
    echo
    echo "--- gcc $* -o $out ---"
    gcc -O2 "$@" -o "$out" app.c -L. -lext -Wl,-rpath,"$D" 2>&1 | sed 's/^/    /'
    [ -f "$out" ] || { echo "    （未生成）"; return; }
    echo "  [main 里访问 ext_g 的那条指令]"
    objdump -d --no-show-raw-insn "$out" | sed -n '/<main>:/,/ret/p' | grep -E "ext_g|ext_f" | sed 's/^/    /'
    echo "  [重定位表里与 ext_g 有关的条目]"
    readelf -rW "$out" | grep ext_g | sed 's/^/    /'
    echo "  [ext_g 这个符号在本文件里的位置]"
    readelf -sW "$out" | grep -w ext_g | sed 's/^/    /'
}

echo
echo "==== 2. 默认：-fPIE -pie（copy relocation）===="
build app_copy -fPIE -pie

echo
echo "==== 3. -fPIE -pie -z nocopyreloc（被拒绝的写法）===="
build app_nocopy_pie -fPIE -pie -Wl,-z,nocopyreloc

echo
echo "==== 4. -fPIC -pie -z nocopyreloc（真走 GOT）===="
build app_nocopy_pic -fPIC -pie -Wl,-z,nocopyreloc

echo
echo "==== 5. 三个能跑的程序输出 ===="
for f in app_copy app_nocopy_pie app_nocopy_pic; do
    if [ -x "$f" ]; then printf "  %-16s " "$f"; ./"$f"; fi
done

echo
echo "==== 6. 三者 .bss 里有没有 ext_g 的副本 ===="
for f in app_copy app_nocopy_pie app_nocopy_pic; do
    [ -x "$f" ] || continue
    printf "  %-16s " "$f"
    readelf -SW "$f" | grep -E " \.bss " | awk '{print "bss at",$4,"size",$6}'
done

echo
echo "==== 7. 三种写法的启动开销：(R_X86_64_COPY 条数 / GLOB_DAT 条数) ===="
for f in app_copy app_nocopy_pie app_nocopy_pic; do
    [ -x "$f" ] || continue
    c=$(readelf -rW "$f" | grep -c COPY)
    g=$(readelf -rW "$f" | grep -c GLOB_DAT)
    printf "  %-16s COPY=%s GLOB_DAT=%s\n" "$f" "$c" "$g"
done

echo
echo "==== 完成 ===="
echo "目录: $D"
