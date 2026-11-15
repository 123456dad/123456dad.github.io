#!/bin/bash
# elf_plt_got.sh —— 把 .got / .got.plt / .plt / .plt.got / .plt.sec 与 -z now/lazy 的绑定时机
# 全部用真实文件、真实运行、真实地址跑一遍。在 WSL (Ubuntu 24.04) 里执行：
#   bash elf_plt_got.sh
# 环境：gcc 13.3 / binutils 2.42 / glibc 2.39
set -u
D=~/pltlab2
rm -rf $D; mkdir -p $D; cd $D

# ---------------------------------------------------------------- 源码
cat > lib.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <dlfcn.h>
int libdata = 42;
int libfn(int x) {
    puts("  [libfn: puts() called from inside the library]");
    return x + libdata;
}
void *lib_self_base(void) { Dl_info i; dladdr((void *)lib_self_base, &i); return i.dli_fbase; }
EOF

cp /mnt/c/Users/Pengruoyu/AppData/Local/Temp/pltlab/probe.c .
cp /mnt/c/Users/Pengruoyu/AppData/Local/Temp/pltlab/dlprobe.c .

# ---------------------------------------------------------------- 构建
gcc -O0 -fPIC -shared -Wl,-soname,liblazy.so.1 lib.c -o liblazy.so.1.0
ln -sf liblazy.so.1.0 liblazy.so; ln -sf liblazy.so.1.0 liblazy.so.1
gcc -O0 -fPIC -shared -Wl,-soname,libnow.so.1  -Wl,-z,now lib.c -o libnow.so.1.0
ln -sf libnow.so.1.0 libnow.so; ln -sf libnow.so.1.0 libnow.so.1

gcc -O0 probe.c -L. -llazy -Wl,-rpath,'$ORIGIN' -Wl,-z,lazy -o probe_lazy      # 懒 exe + 懒库
gcc -O0 probe.c -L. -llazy -Wl,-rpath,'$ORIGIN'                -o probe_now     # 立即 exe + 懒库
gcc -O0 probe.c -L. -lnow  -Wl,-rpath,'$ORIGIN' -Wl,-z,lazy   -o probe_lazynow # 懒 exe + 立即库
gcc -O0 probe.c -L. -lnow  -Wl,-rpath,'$ORIGIN'                -o probe_nownow  # 立即 exe + 立即库

# ---------------------------------------------------------------- 工具函数
secs()  { readelf -SW "$1" | grep -E '\.(plt|plt\.got|plt\.sec|got|got\.plt)$|\.(plt|plt\.got|plt\.sec|got|got\.plt) ' | sed 's/^ *//'; }
flags() { readelf -dW "$1" | grep -E 'FLAGS|BIND_NOW|TEXTREL' || echo "  (无 FLAGS / BIND_NOW 标记)"; }
reloc() { readelf -rW "$1" | grep -E 'JUMP_SLOT|GLOB_DAT' | sed 's/^ *//'; }
slot()  { readelf -rW "$1" | awk -v s="$2" '$3=="R_X86_64_JUMP_SLOT" && $5 ~ s {print "0x" $1; exit}'; }
gotaddr() {
  local a
  a=$(readelf -SW "$1" | awk '$2==".got.plt"{print "0x"$4; exit}')
  [ -z "$a" ] && a=$(readelf -SW "$1" | awk '$2==".got"{print "0x"$4; exit}')
  echo "$a"
}
hdr() { echo; echo "=================================================================="; echo "## $*"; echo "=================================================================="; }

hdr "0. 环境"
gcc --version | head -1; ld --version | head -1; uname -r

# ================================================================ 1
hdr "1. 五个节在文件里的样子（地址 大小 权限）"
for f in liblazy.so.1.0 libnow.so.1.0 probe_lazy probe_now; do
  echo "--- $f"
  secs $f
done

hdr "1b. 每个构建产物的绑定标记与重定位"
for f in liblazy.so.1.0 libnow.so.1.0 probe_lazy probe_now; do
  echo "--- $f"; flags $f; echo "  relocs:"; reloc $f
done

# ================================================================ 2
hdr "2. 懒绑定现场：probe_lazy 的三个 PLT 节"
objdump -d -j .plt     probe_lazy | sed -n '/Disassembly/,$p'
objdump -d -j .plt.got probe_lazy | sed -n '/Disassembly/,$p'
objdump -d -j .plt.sec probe_lazy | sed -n '/Disassembly/,$p'
echo "--- .got 与 .got.plt 的文件初始值"
readelf -x .got     probe_lazy
readelf -x .got.plt probe_lazy

hdr "2b. .plt.got 里的 __cxa_finalize 是谁调的"
objdump -d probe_lazy | grep -B10 'call.*<__cxa_finalize@plt>' | head -22

# ================================================================ 3
hdr "3. 立即绑定现场：probe_now（默认 -z now）"
objdump -d -j .plt     probe_now | sed -n '/Disassembly/,$p'
objdump -d -j .plt.got probe_now | sed -n '/Disassembly/,$p'
objdump -d -j .plt.sec probe_now | sed -n '/Disassembly/,$p'
echo "--- .got（注意 .got.plt 已经不存在，GOT[0..2] 挪到了 .got 开头）"
readelf -x .got probe_now

# ================================================================ 4
hdr "4. 运行时追踪：槽里到底是谁的地址"
for pair in "probe_lazy liblazy.so.1.0" "probe_now liblazy.so.1.0" "probe_lazynow libnow.so.1.0" "probe_nownow libnow.so.1.0"; do
  set -- $pair; exe=$1; lib=$2
  es=$(slot $exe libfn); eg=$(gotaddr $exe); ls=$(slot $lib puts); lg=$(gotaddr $lib)
  echo
  echo "########## $exe  +  $lib"
  echo "# exe slot(libfn)=$es  exe GOT=$eg   lib slot(puts)=$ls  lib GOT=$lg"
  ./$exe "$es" "$ls" "$eg" "$lg" "$exe + $lib"
  LD_BIND_NOW=1 ./$exe "$es" "$ls" "$eg" "$lg" "$exe + $lib  [LD_BIND_NOW=1]"
done

# ================================================================ 5
hdr "5. LD_DEBUG=bindings 的时序（只挑 libfn / puts / dladdr）"
LD_DEBUG=bindings ./probe_now \
  "$(slot probe_now libfn)" "$(slot liblazy.so.1.0 puts)" \
  "$(gotaddr probe_now)" "$(gotaddr liblazy.so.1.0)" "timeline" 2>&1 \
  | grep -E ">>>|start   exe|1st call|2nd call|normal symbol .(libfn|puts)." | head -24

# ================================================================ 6
hdr "6. RELRO 到底锁住了哪一段：直接往 GOT 槽里写"
for f in liblazy.so.1.0 libnow.so.1.0; do
  echo "--- $f"
  readelf -lW $f | grep -E 'GNU_RELRO|LOAD' | sed 's/  */ /g'
  readelf -SW $f | awk '$2==".got"||$2==".got.plt"{print "    ",$2,"vaddr="$4,"size="$6}'
done
cp /mnt/c/Users/Pengruoyu/AppData/Local/Temp/pltlab/wtest.c .
gcc -O0 wtest.c -L. -llazy -Wl,-rpath,'$ORIGIN' -o wtest_lazy
gcc -O0 wtest.c -L. -lnow  -Wl,-rpath,'$ORIGIN' -o wtest_now
S_PL=$(slot liblazy.so.1.0 puts | sed 's/^0x//'); G_PL=$(readelf -SW liblazy.so.1.0 | awk '$2==".got"{print $4}')
S_PN=$(slot libnow.so.1.0 puts  | sed 's/^0x//')
echo "--- 懒绑定库 liblazy（partial RELRO）：.got.plt 里的 puts 槽 vs .got 里的 libdata 槽"
./wtest_lazy "$S_PL" "liblazy .got.plt[puts]"
./wtest_lazy "$G_PL" "liblazy .got[0]"
echo "--- 立即绑定库 libnow（full RELRO）：puts 槽"
./wtest_now "$S_PN" "libnow .got[puts]"

# ================================================================ 7
hdr "7. dlopen：RTLD_LAZY / RTLD_NOW 能改什么、不能改什么"
gcc -O0 dlprobe.c -o dlprobe
PL=$(slot liblazy.so.1.0 puts | sed 's/^0x//'); PN=$(slot libnow.so.1.0 puts | sed 's/^0x//')
echo "--- dlopen(liblazy, RTLD_LAZY)"; ./dlprobe ./liblazy.so.1.0 0 $PL
echo "--- dlopen(liblazy, RTLD_NOW)";  ./dlprobe ./liblazy.so.1.0 1 $PL
echo "--- dlopen(libnow, RTLD_LAZY)（库自己带 DF_BIND_NOW，LAZY 压不住）"; ./dlprobe ./libnow.so.1.0 0 $PN

# ================================================================ 8
hdr "8. 系统库自己是怎么编的"
for l in libc.so.6 libm.so.6 libstdc++.so.6 libz.so.1; do
  p=$(ldconfig -p | awk -v n="$l" '$1==n{print $NF; exit}')
  [ -z "$p" ] && continue
  printf "%-16s %s\n" "$l" "$p"
  flags "$p" | sed 's/^/    /'
done

# ================================================================ 9
hdr "9. gcc 默认给谁追 -z now"
gcc -dumpspecs | grep -a -A1 'static|shared|r:' | head -4
echo "--- 实测：同样一份源码，四种构建方式的 FLAGS 与节"
gcc -O0 probe.c -L. -llazy -Wl,-rpath,'$ORIGIN'              -o v_default
gcc -O0 probe.c -L. -llazy -Wl,-rpath,'$ORIGIN' -Wl,-z,lazy  -o v_lazy
gcc -O0 -no-pie probe.c -L. -llazy -Wl,-rpath,'$ORIGIN'      -o v_nopie
gcc -O0 -fPIC -shared -Wl,-soname,v.so.1 lib.c               -o v_shared.so
for f in v_default v_lazy v_nopie v_shared.so; do
  echo "--- $f"; flags $f | sed 's/^/    /'
  secs $f | grep -E '\.(got|plt)' | sed 's/^/    /'
done

# ================================================================ 10
hdr "10. -fno-plt：把 PLT 整层删掉，函数也走 GOT"
gcc -O0 -fno-plt probe.c -L. -llazy -Wl,-rpath,'$ORIGIN' -o probe_noplt
secs probe_noplt
echo "--- 重定位（注意函数变成了 GLOB_DAT，不再有 JUMP_SLOT）"
reloc probe_noplt
echo "--- 调用点"
objdump -d probe_noplt | grep -E 'call *\*0x[0-9a-f]+\(%rip\)' | head -8
echo "--- 对比：普通 PLT 构建里同样这几行长什么样"
objdump -d probe_now | grep -E 'call +[0-9a-f]+ <(libfn|dladdr)@plt>' | head -4
echo "--- FLAGS"
flags probe_noplt

exit 0
