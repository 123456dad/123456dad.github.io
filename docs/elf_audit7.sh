#!/bin/bash
# elf_audit7.sh -- 第 7 章"整体复核"用的证据脚本
#
# 覆盖笔记里这几处被修正/需要佐证的说法：
#   1) /proc/self/maps 里各模块的 VMA 数、libc 映射大小、heap 与可执行文件的随机空档
#   2) 只 -shared 不带 -fPIC 的成败条件（不是"一律失败"）
#   3) COPY 重定位的落点是 .bss，不是 .data
#   4) GNU_RELRO 的末尾是否页对齐（mprotect 的实际范围）
#   5) dlopen 会自动装载 DT_NEEDED 依赖
#   6) dlopen("裸名字") 的搜索顺序里，调用者的 RUNPATH 排在 LD_LIBRARY_PATH 之后
#   7) -fPIC 在 .o 里是 mov GOTPCREL + mov，lea 是链接期放松的产物
#
# 用法（WSL 里执行）：
#   cd /mnt/d/My_Desktop/书 && bash elf_audit7.sh
# 所有产物落在 ~/audit7，不改动工作区。

set -u
BASE="${HOME}/audit7"
rm -rf "$BASE"
mkdir -p "$BASE"
cd "$BASE" || exit 1

hr() { echo; echo "================================================================"; echo "== $*"; echo "================================================================"; }

# ---------------------------------------------------------------- 1) maps
hr "1) 动态链接程序的地址空间分布"
mkdir -p maps && cd maps || exit 1
cat > Lib.c <<'EOF'
#include <stdio.h>
#include <unistd.h>

void foobar(int i)
{
    printf("Printing from Lib.so %d\n", i);
    sleep(-1);
}
EOF
cat > Program1.c <<'EOF'
void foobar(int i);

int main(void)
{
    foobar(1);
    return 0;
}
EOF
gcc -fPIC -shared -O0 -o Lib.so Lib.c
gcc -O0 -o Program1 Program1.c ./Lib.so -Wl,-rpath,'$ORIGIN'

./Program1 &
PID=$!
sleep 1
echo "--- /proc/$PID/maps ---"
cat /proc/$PID/maps
echo
echo "--- 每个模块的 VMA 数与映射长度 ---"
awk '{print $6}' /proc/$PID/maps | grep -v '^$' | sort | uniq -c
echo
EXE_END=$(awk '/Program1$/{e=strtonum("0x" substr($1, index($1,"-")+1))} END{printf "%d", e}' /proc/$PID/maps)
HEAP=$(awk '/\[heap\]/{print strtonum("0x" substr($1,1,index($1,"-")-1))}' /proc/$PID/maps)
if [ -n "${EXE_END:-}" ] && [ -n "${HEAP:-}" ]; then
  echo "exe 末地址 = 0x$(printf %x "$EXE_END")"
  echo "heap 起点  = 0x$(printf %x "$HEAP")"
  echo "空档       = $(( (HEAP - EXE_END) / 1024 / 1024 )) MB（每次运行都不同）"
fi
echo
echo "--- libc 映射长度（首个 VMA 起点到末个 VMA 终点）---"
awk '/libc\.so\.6/{
       split($1,a,"-"); s=strtonum("0x" a[1]); e=strtonum("0x" a[2]);
       if (first=="" || s<first) first=s;
       if (e>last) last=e;
     }
     END{ if (first!="") printf "0x%x = %.2f MB\n", last-first, (last-first)/1024/1024 }' /proc/$PID/maps
kill $PID 2>/dev/null
wait 2>/dev/null

# ------------------------------------------------- 2) -shared 不带 -fPIC
cd "$BASE" || exit 1
hr "2) 只 -shared 不带 -fPIC：成败取决于代码形状"
mkdir -p nopic && cd nopic || exit 1
cat > has_global.c <<'EOF'
int gv = 7;
int use(void) { return gv; }
EOF
cat > pure_calc.c <<'EOF'
int f(int x) { return x + 1; }
EOF
echo "--- 有全局变量访问 ---"
if gcc -shared -O0 -o s1.so has_global.c 2>err1.txt; then
  echo "意外：居然链接成功了"
else
  echo "链接失败（如预期），前两行原因："
  head -2 err1.txt
fi
echo "--- 纯计算函数 ---"
if gcc -shared -O0 -fno-pic -o s2.so pure_calc.c 2>err2.txt; then
  echo "链接成功"
else
  echo "链接失败："; head -2 err2.txt
fi
readelf -dW s2.so 2>/dev/null | grep -i textrel && echo "有 TEXTREL" || echo "无 TEXTREL（代码段不需要改）"

# ---------------------------------------------------------- 3) COPY 落点
cd "$BASE" || exit 1
hr "3) COPY 重定位：副本落在 .bss，初值从库的 .data 抄"
mkdir -p copy && cd copy || exit 1
cat > libext.c <<'EOF'
int ext_g = 7;
EOF
cat > app.c <<'EOF'
#include <stdio.h>
extern int ext_g;
int main(void) { printf("ext_g=%d\n", ext_g); return 0; }
EOF
gcc -fPIC -shared -O0 -o libext.so libext.c
gcc -fno-pie -no-pie -O0 -o app_copy app.c -L. -lext
echo "--- 重定位 ---"
readelf -rW app_copy | grep -E 'COPY|Symbol.s'
echo "--- 符号落点 ---"
readelf -sW app_copy | grep ext_g
echo "--- 节表 ---"
readelf -SW app_copy | grep -E '\.(data|bss)'
echo "--- .bss 在文件里有没有内容 ---"
readelf -x .bss app_copy 2>&1 | head -3
echo "--- 库里的初值 ---"
readelf -x .data libext.so
echo "--- 运行 ---"
LD_LIBRARY_PATH=. ./app_copy

# ------------------------------------------------------------- 4) RELRO
cd "$BASE" || exit 1
hr "4) GNU_RELRO 的末尾是否页对齐"
for f in "$BASE/maps/Lib.so" "$BASE/maps/Program1" \
         /bin/ls /bin/bash /usr/lib/x86_64-linux-gnu/libc.so.6; do
  [ -e "$f" ] || continue
  set -- $(readelf -lW "$f" 2>/dev/null | awk '$1=="GNU_RELRO"{print $3, $6}')
  [ -z "${1:-}" ] && continue
  A=$1; S=$2
  printf '%-22s relro=[0x%x,+0x%x)  end=0x%x  end%%4096=%d  mprotect_len=0x%x\n' \
    "$(basename "$f")" "$A" "$S" $((A+S)) $(((A+S)%4096)) \
    $(( ((A+S)/4096*4096) - (A/4096*4096) ))
done

# ------------------------------------------------------------- 5) dlopen
cd "$BASE" || exit 1
hr "5) dlopen 会自动装载 DT_NEEDED 依赖"
mkdir -p dl && cd dl || exit 1
cat > dep.c <<'EOF'
int dep_val(void) { return 40; }
EOF
cat > mid.c <<'EOF'
int dep_val(void);
int mid_fn(void) { return dep_val() + 2; }
EOF
cat > host.c <<'EOF'
#include <stdio.h>
#include <dlfcn.h>
int main(int argc, char **argv)
{
    const char *p = argc > 1 ? argv[1] : "./libmid.so";
    void *h = dlopen(p, RTLD_NOW);
    if (!h) { printf("dlopen FAILED: %s\n", dlerror()); return 1; }
    int (*f)(void) = (int (*)(void))dlsym(h, "mid_fn");
    printf("mid_fn() = %d\n", f());
    return 0;
}
EOF
gcc -fPIC -shared -O0 -o libdep.so dep.c
gcc -fPIC -shared -O0 -o libmid.so mid.c ./libdep.so -Wl,-rpath,'$ORIGIN'
gcc -O0 -o host host.c -ldl
echo "--- libmid.so 的依赖 ---"
readelf -dW libmid.so | grep NEEDED
echo "--- 只 dlopen libmid.so，看 libdep 会不会跟进来 ---"
LD_LIBRARY_PATH=. ./host ./libmid.so
echo "--- LD_DEBUG=libs 里的 init 顺序（依赖先）---"
LD_DEBUG=libs LD_LIBRARY_PATH=. ./host ./libmid.so 2>&1 | grep 'calling init'
echo "--- 把依赖藏起来，dlopen 应当失败并报依赖的名字 ---"
mv libdep.so /tmp/libdep.so.$$
LD_LIBRARY_PATH=. ./host ./libmid.so
mv /tmp/libdep.so.$$ libdep.so

# ----------------------------------- 6) dlopen 搜索顺序里的 RUNPATH
cd "$BASE" || exit 1
hr "6) dlopen(\"裸名字\") 用调用者的 RUNPATH，且 LD_LIBRARY_PATH 优先"
mkdir -p dls/rpathdir dls/ldpathdir && cd dls || exit 1
cat > plug.c <<'EOF'
int plug_id(void) { return PLUG_ID; }
EOF
cat > host2.c <<'EOF'
#include <stdio.h>
#include <dlfcn.h>
int main(void)
{
    void *h = dlopen("libplug.so", RTLD_NOW);
    if (!h) { printf("dlopen FAILED: %s\n", dlerror()); return 1; }
    int (*f)(void) = (int (*)(void))dlsym(h, "plug_id");
    printf("plug_id() = %d\n", f());
    return 0;
}
EOF
gcc -fPIC -shared -O0 -DPLUG_ID=111 -Wl,-soname,libplug.so -o rpathdir/libplug.so plug.c
gcc -fPIC -shared -O0 -DPLUG_ID=222 -Wl,-soname,libplug.so -o ldpathdir/libplug.so plug.c
gcc -O0 -o host2 host2.c -ldl -Wl,-rpath,'$ORIGIN/rpathdir'
echo "--- 只有 RUNPATH ---"
LD_DEBUG=libs ./host2 2>&1 | grep -E 'find library=libplug|search path|trying file=.*libplug' | head -5
./host2
echo "--- LD_LIBRARY_PATH 与 RUNPATH 同时可用 ---"
LD_DEBUG=libs LD_LIBRARY_PATH="$PWD/ldpathdir" ./host2 2>&1 \
  | grep -E 'find library=libplug|search path=' | head -5
LD_LIBRARY_PATH="$PWD/ldpathdir" ./host2

# ----------------------------------------- 7) -fPIC 的指令形态与 lea
cd "$BASE" || exit 1
hr "7) -fPIC 在 .o 里是 mov GOTPCREL + mov；lea 是链接期放松出来的"
mkdir -p pic && cd pic || exit 1
cat > g.c <<'EOF'
int gv = 100;
int use(void) { return gv; }
EOF
cat > m.c <<'EOF'
int use(void);
int main(void) { return use(); }
EOF
gcc -c -O0 -fno-pie -o g_nopie.o g.c
gcc -c -O0 -fPIE    -o g_pie.o   g.c
gcc -c -O0 -fPIC    -o g_pic.o   g.c
for f in g_nopie.o g_pie.o g_pic.o; do
  echo "--- $f ---"
  size -A "$f" | awk '$1==".text"{printf ".text = %d (0x%x)\n", $2, $2}'
  objdump -dr --disassemble=use "$f" | sed -n '/<use>:/,/^$/p'
done
gcc -shared -O0 -fPIC -o g_so.so g.c
gcc -pie    -O0 -fPIC -o g_pie.out  g.c m.c
gcc -no-pie -O0 -fPIC -o g_exec.out g.c m.c
for f in g_so.so g_pie.out g_exec.out; do
  echo "--- $f 链接后 ---"
  objdump -d --disassemble=use "$f" | sed -n '/<use>:/,/^$/p'
done

hr "完成，产物在 $BASE"
