#!/bin/bash
# elf_so_org.sh -- 《程序员的自我修养》第 8 章（Linux 共享库的组织）全部实测脚本
#
# 用法：  bash elf_so_org.sh > elf_so_org.out.txt 2>&1
# 环境：  Ubuntu 24.04 / gcc 13.3 / binutils 2.42 / glibc 2.39 (WSL2 亦可)
# 说明：  一切都在 $HOME/ch8lab 下进行，不修改系统目录，只有 D5 会临时写
#        /etc/ld.so.conf.d/ch8lab.conf 并在同一段里删除、重跑 ldconfig。
# 产出：  0  环境       1  SONAME/NEEDED/软链    2  ld.so.cache
#        2.2 版本脚本   3  .symver 双版本       4  查找顺序（RPATH/LD_LIBRARY_PATH/RUNPATH/cache）
#        5  LD_PRELOAD  6  构造/析构+dlopen      7  GROUP 共享库脚本
#        8  strip       9  未定义符号/可见性    10 ldd
#        11 libc 与 ld.so 的真名                  12 缓存结构逐字段解析
#        13 链接期谁认 LD_LIBRARY_PATH           14 大库 strip 比例 + debuglink
#        15 $ORIGIN   16 -export-dynamic         17 版本脚本 vs -fvisibility=hidden

#!/bin/bash
# Chapter 8 lab: Linux shared library organization (x86-64, Ubuntu 24.04)
ROOT=$HOME/ch8lab
rm -rf "$ROOT"; mkdir -p "$ROOT"/so "$ROOT"/ver "$ROOT"/symver "$ROOT"/order "$ROOT"/pre "$ROOT"/cd "$ROOT"/script
say(){ printf '\n===== %s =====\n' "$*"; }

say "0 environment"
uname -sr
gcc --version | sed -n 1p
ld --version | sed -n 1p
ldd --version | sed -n 1p
getconf LONG_BIT
ls -ld /lib
ls /lib64/ld-linux-x86-64.so.2

########################################################################
say "1.1 build a shared lib with SONAME"
cd "$ROOT/so" || exit 1
cat > foo.c <<'EOF'
const char *foo_tag(void) { return "libfoo-1.0.0"; }
int foo_add(int a, int b) { return a + b; }
EOF
gcc -shared -fPIC -Wl,-soname,libfoo.so.1 -o libfoo.so.1.0.0 foo.c
ln -sf libfoo.so.1.0.0 libfoo.so.1
ln -sf libfoo.so.1 libfoo.so
ls -l libfoo.so*
readelf -dW libfoo.so.1.0.0

say "1.2 NEEDED records SONAME, not file name"
cat > app.c <<'EOF'
#include <stdio.h>
const char *foo_tag(void);
int foo_add(int, int);
int main(void) { printf("tag=%s add=%d\n", foo_tag(), foo_add(2, 3)); return 0; }
EOF
gcc app.c -L. -lfoo -o app
readelf -dW app | grep -E 'NEEDED|RPATH|RUNPATH|FLAGS'
LD_LIBRARY_PATH=. ./app
echo "--- removing the visible name (only libfoo.so.1.0.0 kept):"
mkdir -p ../hide && cp libfoo.so.1.0.0 ../hide/
(cd ../hide && LD_LIBRARY_PATH=. ../so/app; echo "exit=$?")

say "1.3 no SONAME -> NEEDED records the file name given at link time"
cat > bar.c <<'EOF'
const char *bar_tag(void) { return "libbar-2.1.0"; }
EOF
gcc -shared -fPIC -o libbar.so.2.1.0 bar.c
readelf -dW libbar.so.2.1.0 | grep -E 'SONAME' || echo "(no SONAME)"
ln -sf libbar.so.2.1.0 libbar.so
cat > app2.c <<'EOF'
#include <stdio.h>
const char *bar_tag(void);
int main(void) { printf("tag=%s\n", bar_tag()); return 0; }
EOF
gcc app2.c -L. -lbar -o app2
readelf -dW app2 | grep NEEDED
echo "--- rename the file, the program breaks:"
mv libbar.so.2.1.0 libbar.so.2.1.1
LD_LIBRARY_PATH=. ./app2; echo "exit=$?"
mv libbar.so.2.1.1 libbar.so.2.1.0

say "1.4 ldconfig -n refreshes SONAME links"
mkdir -p ../lctest && cp libfoo.so.1.0.0 ../lctest/ && cp libbar.so.2.1.0 ../lctest/
cd ../lctest
ls -l
ldconfig -n . 2>&1
echo "--- after ldconfig -n .:"
ls -l

########################################################################
say "2.1 ld.so.cache"
file /etc/ld.so.cache
ls -l /etc/ld.so.cache
xxd -l 48 /etc/ld.so.cache
ldconfig -p | wc -l
ldconfig -p | grep -E 'libc\.so\.6|libm\.so\.6|libstdc' | head -5
ls /etc/ld.so.conf.d/
cat /etc/ld.so.conf

say "2.2 version script"
cd "$ROOT/ver" || exit 1
cat > lib.c <<'EOF'
int foo(void) { return 41; }
int internal_helper(void) { return 1; }
EOF
cat > lib.ver <<'EOF'
VERS_1.2 {
    global:
        foo;
    local:
        *;
};
EOF
gcc -shared -fPIC -Wl,--version-script,lib.ver -Wl,-soname,libver.so.1 -o libver.so.1.2.0 lib.c
ln -sf libver.so.1.2.0 libver.so.1
ln -sf libver.so.1 libver.so
readelf -V libver.so.1.2.0
echo "--- dynsym (note @VERS_1.2 and the hidden helper):"
readelf --dyn-syms -W libver.so.1.2.0

cat > main.c <<'EOF'
#include <stdio.h>
int foo(void);
int main(void) { printf("foo=%d\n", foo()); return 0; }
EOF
gcc main.c -L. -lver -o main
echo "--- main's version needs (.gnu.version_r):"
readelf -V main | sed -n '1,40p'
LD_LIBRARY_PATH=. ./main

say "2.3 an older lib (only VERS_1.1) -> version not found"
mkdir -p old && cd old
cat > lib.ver <<'EOF'
VERS_1.1 {
    global:
        foo;
    local:
        *;
};
EOF
cp ../lib.c .
gcc -shared -fPIC -Wl,--version-script,lib.ver -Wl,-soname,libver.so.1 -o libver.so.1.0.0 lib.c
ln -sf libver.so.1.0.0 libver.so.1
readelf -V libver.so.1.0.0 | grep -A3 'Version definition'
LD_LIBRARY_PATH=. ../main; echo "exit=$?"
LD_LIBRARY_PATH=. LD_DEBUG=versions ../main 2>&1 | grep -iE 'error|not found|version' | head -6
cd ..

########################################################################
say "3 .symver: one name, two implementations in one .so"
cd "$ROOT/symver" || exit 1
cat > sv.c <<'EOF'
#include <stdio.h>
int old_print(const char *s) { printf("[v1.1 impl] %s\n", s); return 0; }
int new_print(const char *s) { printf("[v1.2 impl] %s\n", s); return 0; }
__asm__(".symver old_print,myprint@VERS_1.1");
__asm__(".symver new_print,myprint@@VERS_1.2");
EOF
cat > sv.ver <<'EOF'
VERS_1.1 { global: myprint; local: *; };
VERS_1.2 { global: myprint; } VERS_1.1;
EOF
gcc -shared -fPIC -Wl,--version-script,sv.ver -Wl,-soname,libsv.so.1 -o libsv.so.1.2.0 sv.c
ln -sf libsv.so.1.2.0 libsv.so.1
ln -sf libsv.so.1 libsv.so
readelf -V libsv.so.1.2.0
nm -D --with-symbol-versions libsv.so.1.2.0 | grep myprint

cat > use_default.c <<'EOF'
int myprint(const char *);
int main(void) { return myprint("linked against the default @@"); }
EOF
cat > use_old.c <<'EOF'
int myprint(const char *);
__asm__(".symver ref_myprint,myprint@VERS_1.1");
int ref_myprint(const char *);
int main(void) { return ref_myprint("pinned to VERS_1.1"); }
EOF
gcc use_default.c -L. -lsv -o use_default
gcc use_old.c -L. -lsv -o use_old
echo "--- use_default NEEDED versions:"; readelf -V use_default | grep -A3 'Version needs'
echo "--- use_old NEEDED versions:"; readelf -V use_old | grep -A3 'Version needs'
LD_LIBRARY_PATH=. ./use_default
LD_LIBRARY_PATH=. ./use_old

########################################################################
say "4 search order: RPATH / LD_LIBRARY_PATH / RUNPATH / cache"
cd "$ROOT/order" || exit 1
mkdir -p rp lp up sys
for d in rp lp up sys; do
  cat > m_$d.c <<EOF
const char *order_tag(void) { return "loaded from: $d"; }
EOF
  gcc -shared -fPIC -Wl,-soname,liborder.so.1 -o $d/liborder.so.1.0.0 m_$d.c
  ln -sf liborder.so.1.0.0 $d/liborder.so.1
  ln -sf liborder.so.1 $d/liborder.so
done
cat > main.c <<'EOF'
#include <stdio.h>
const char *order_tag(void);
int main(void) { printf("%s\n", order_tag()); return 0; }
EOF
cp rp/liborder.so .
P=$PWD
gcc main.c -L. -lorder -Wl,--disable-new-dtags,-rpath,$P/rp -o app_rpath
gcc main.c -L. -lorder -Wl,-rpath,$P/up -o app_runpath
echo "--- tags:"
readelf -dW app_rpath   | grep -E 'RPATH|RUNPATH'
readelf -dW app_runpath | grep -E 'RPATH|RUNPATH'
echo "--- A) app_rpath alone:";               ./app_rpath
echo "--- B) app_runpath alone:";             ./app_runpath
echo "--- C) app_rpath + LD_LIBRARY_PATH=lp (RPATH wins):"
LD_LIBRARY_PATH=$P/lp ./app_rpath
echo "--- D) app_runpath + LD_LIBRARY_PATH=lp (LD_LIBRARY_PATH wins):"
LD_LIBRARY_PATH=$P/lp ./app_runpath
echo "--- E) LD_DEBUG=libs, first 6 search lines:"
LD_DEBUG=libs LD_LIBRARY_PATH=$P/lp ./app_runpath 2>&1 | sed -n '1,12p'

echo "--- F) plain binary, no rpath: library only in sys/, reached through ld.so.cache"
gcc main.c -L. -lorder -o app_plain
rm -f liborder.so
./app_plain; echo "exit=$? (expected failure)"
echo "$P/sys" > /etc/ld.so.conf.d/ch8lab.conf
ldconfig
ldconfig -p | grep liborder
./app_plain
rm -f /etc/ld.so.conf.d/ch8lab.conf
ldconfig
./app_plain; echo "exit=$? (cache entry gone)"
cp rp/liborder.so.1.0.0 . 2>/dev/null

########################################################################
say "5 LD_PRELOAD"
cd "$ROOT/pre" || exit 1
cat > hello.c <<'EOF'
#include <stdio.h>
int main(void) { puts("hello from libc puts"); return 0; }
EOF
cat > hook.c <<'EOF'
#include <unistd.h>
#include <string.h>
int puts(const char *s) {
    write(1, "[hooked] ", 9);
    write(1, s, strlen(s));
    write(1, "\n", 1);
    return 0;
}
EOF
gcc hello.c -o hello
gcc -shared -fPIC hook.c -o hook.so
echo "--- normal:"; ./hello
echo "--- LD_PRELOAD:"; LD_PRELOAD=./hook.so ./hello
echo "--- who won the binding:"
LD_PRELOAD=./hook.so LD_DEBUG=bindings ./hello 2>&1 | grep -i 'puts' | head -3
echo "--- LD_PRELOAD of a criticial lib missing is fatal:"
LD_PRELOAD=./nope.so ./hello; echo "exit=$?"

########################################################################
say "6 constructors / destructors"
cd "$ROOT/cd" || exit 1
cat > libctor.c <<'EOF'
#include <stdio.h>
__attribute__((constructor(200))) static void c200(void) { puts("  [lib] ctor(200)"); }
__attribute__((constructor(101))) static void c101(void) { puts("  [lib] ctor(101)"); }
__attribute__((destructor(101)))  static void d101(void) { puts("  [lib] dtor(101)"); }
__attribute__((destructor(200)))  static void d200(void) { puts("  [lib] dtor(200)"); }
int lib_value(void) { return 7; }
EOF
cat > main.c <<'EOF'
#include <stdio.h>
__attribute__((constructor)) static void mctor(void) { puts("  [main] ctor (no priority = 65535)"); }
__attribute__((destructor))  static void mdtor(void) { puts("  [main] dtor"); }
int lib_value(void);
int main(void) { printf("  [main] main() lib_value=%d\n", lib_value()); return 0; }
EOF
gcc -shared -fPIC -Wl,-soname,libctor.so.1 -o libctor.so.1.0.0 libctor.c
ln -sf libctor.so.1.0.0 libctor.so.1
ln -sf libctor.so.1 libctor.so
gcc main.c -L. -lctor -o app
echo "--- .init_array of the lib:"
readelf -x .init_array libctor.so.1.0.0
echo "--- run:"
LD_LIBRARY_PATH=. ./app

say "6.2 dlopen / dlclose"
cat > dl.c <<'EOF'
#include <stdio.h>
#include <dlfcn.h>
int main(void) {
    puts("before dlopen");
    void *h = dlopen("./libctor.so.1", RTLD_NOW);
    if (!h) { printf("dlopen failed: %s\n", dlerror()); return 1; }
    puts("after dlopen (ctor already ran)");
    int (*f)(void) = (int (*)(void))dlsym(h, "lib_value");
    printf("dlsym lib_value = %d\n", f());
    dlclose(h);
    puts("after dlclose (dtor already ran)");
    return 0;
}
EOF
gcc dl.c -o dl -ldl
./dl

########################################################################
say "7 shared library scripts (GROUP)"
cd "$ROOT/script" || exit 1
LIBC=$(ls /lib/x86_64-linux-gnu/libc.so.6)
LIBM=$(ls /lib/x86_64-linux-gnu/libm.so.6)
cat > combo.lds <<EOF
GROUP ( $LIBM $LIBC )
EOF
cat combo.lds
ld -shared -soname libcombo.so.1 -o libcombo.so.1.0.0 -T combo.lds 2>&1 | head -5
readelf -dW libcombo.so.1.0.0 2>/dev/null | grep -E 'NEEDED|SONAME'
ln -sf libcombo.so.1.0.0 libcombo.so.1
ln -sf libcombo.so.1 libcombo.so
cat > app.c <<'EOF'
#include <stdio.h>
#include <math.h>
int main(void) { printf("cos(0)=%.3f\n", cos(0.0)); return 0; }
EOF
gcc app.c -L. -lcombo -o app 2>&1 | head -3
readelf -dW app | grep NEEDED
LD_LIBRARY_PATH=. ./app
ldd ./app | sed -n '1,6p'

########################################################################
say "8 strip and size"
cd "$ROOT/so" || exit 1
ls -l libfoo.so.1.0.0 | awk '{print "original:", $5}'
cp libfoo.so.1.0.0 s_g.so; strip -g s_g.so;            ls -l s_g.so | awk '{print "strip -g (debug only):", $5}'
cp libfoo.so.1.0.0 s_all.so; strip --strip-all s_all.so; ls -l s_all.so | awk '{print "strip -all:", $5}'
echo "--- sections left after --strip-all:"
readelf -SW s_all.so | grep -E 'symtab|dynsym|debug' 
echo "--- dynsym survives, so the lib still links and loads:"
readelf --dyn-syms -W s_all.so | grep -E 'foo_add|foo_tag'
gcc app.c -L. -lfoo -o app_after 2>&1 | head -3
LD_LIBRARY_PATH=. ./app_after

say "9 undefined symbols and visibility"
cd "$ROOT/so" || exit 1
cat > lazy.c <<'EOF'
extern int not_there(void);
int wrapper(void) { return not_there(); }
EOF
gcc -shared -fPIC -o lazy.so lazy.c 2>&1; echo "default build: exit=$?"
ls -l lazy.so
gcc -shared -fPIC -Wl,-z,defs -o lazy2.so lazy.c 2>&1 | head -4; echo "with -z defs: exit=$?"
cat > vis.c <<'EOF'
__attribute__((visibility("default"))) int pub_api(void) { return 1; }
__attribute__((visibility("hidden")))  int hidden_helper(void) { return 2; }
int another_internal(void) { return 3; }
EOF
gcc -shared -fPIC -fvisibility=hidden vis.c -o vis_hidden.so
gcc -shared -fPIC vis.c -o vis_plain.so
echo "--- -fvisibility=hidden dynsym:"; readelf --dyn-syms -W vis_hidden.so | grep -E 'pub_api|hidden_helper|another_internal'
echo "--- default dynsym:";             readelf --dyn-syms -W vis_plain.so  | grep -E 'pub_api|hidden_helper|another_internal'

say "10 ldd / readelf interpreter"
readelf -lW app | grep -A1 INTERP
ldd app

echo
echo "ALL DONE"
#!/bin/bash
ROOT=$HOME/ch8lab
say(){ printf '\n===== %s =====\n' "$*"; }

say "B0 libc.so is itself a linker script (GROUP)"
ls -l /usr/lib/x86_64-linux-gnu/libc.so /usr/lib/x86_64-linux-gnu/libm.so
cat /usr/lib/x86_64-linux-gnu/libc.so
echo "---"
cat /usr/lib/x86_64-linux-gnu/libm.so

say "B1 no-SONAME: NEEDED = the name on the command line"
cd "$ROOT/so" || exit 1
echo "--- link with -lbar (through symlink libbar.so):"
readelf -dW app2 | grep NEEDED
echo "--- link with an explicit path ./libbar.so.2.1.0:"
gcc app2.c ./libbar.so.2.1.0 -o app3
readelf -dW app3 | grep NEEDED
LD_LIBRARY_PATH=. ./app3; echo "exit=$?"

say "B2 ABI break by changing the signature (C has no overloading)"
cd "$ROOT" && mkdir -p abi && cd abi
cat > v1.c <<'EOF'
int compute(int a) { return a * 2; }
EOF
cat > v2.c <<'EOF'
int compute(int a, int b) { return a * 2 + b; }
EOF
gcc -shared -fPIC -Wl,-soname,libabi.so.1 -o libabi.so.1.0.0 v1.c
ln -sf libabi.so.1.0.0 libabi.so.1; ln -sf libabi.so.1 libabi.so
cat > app.c <<'EOF'
#include <stdio.h>
int compute(int);
int main(void) { printf("compute(21) = %d  (expect 42)\n", compute(21)); return 0; }
EOF
gcc app.c -L. -labi -o app
echo "--- against v1:"; LD_LIBRARY_PATH=. ./app
gcc -shared -fPIC -Wl,-soname,libabi.so.1 -o libabi.so.1.1.0 v2.c
ln -sf libabi.so.1.1.0 libabi.so.1
echo "--- same SONAME, new ABI, old binary NOT recompiled:"
LD_LIBRARY_PATH=. ./app; echo "exit=$?"

say "B3 GROUP script, done right (runtime arg + --no-as-needed)"
cd "$ROOT/script" || exit 1
cat > app.c <<'EOF'
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    double x = (argc > 1) ? atof(argv[1]) : 0.5;
    printf("cos(%g) = %.6f\n", x, cos(x));
    return 0;
}
EOF
rm -f app
gcc app.c -L. -Wl,--no-as-needed -lcombo -o app
readelf -dW app | grep NEEDED
LD_LIBRARY_PATH=. ./app 0.5
echo "--- ldd:"; LD_LIBRARY_PATH=. ldd ./app
echo "--- objdump -p NEEDED of libcombo.so.1.0.0:"; objdump -p libcombo.so.1.0.0 | grep NEEDED

say "B4 real-world symbol versioning in glibc"
readelf -dW /lib/x86_64-linux-gnu/libc.so.6 | grep SONAME
objdump -T /lib/x86_64-linux-gnu/libc.so.6 | grep -E ' printf$|__printf_chk$' | head -4
echo "--- memcpy has TWO versions:"
nm -D --with-symbol-versions /lib/x86_64-linux-gnu/libc.so.6 | grep ' memcpy'
echo "--- how many version strings does libc define:"
readelf -V /lib/x86_64-linux-gnu/libc.so.6 | grep -c 'Name: GLIBC_'

say "B5 strip on a real-sized library"
cd "$ROOT" && mkdir -p st && cd st
cp /lib/x86_64-linux-gnu/libm.so.6 orig.so
cp orig.so g.so; strip -g g.so
cp orig.so all.so; strip --strip-all all.so
ls -l orig.so g.so all.so | awk '{printf "%-8s %8d\n", $9, $5}'
echo "--- which sections survived --strip-all:"
readelf -SW all.so | awk '{print $2}' | grep -E '^\.(symtab|dynsym|debug|gnu_debuglink)$'
all.so 2>/dev/null; echo "(run libm as a program: exit=$?)"

say "B6 LD_DEBUG=files, modern one-liner sample"
cd "$ROOT/so" || exit 1
LD_LIBRARY_PATH=. LD_DEBUG=files ./app 2>&1 | sed -n '1,14p'

say "B7 \$ORIGIN in rpath"
cd "$ROOT/order" || exit 1
mkdir -p orig && cp rp/liborder.so.1.0.0 orig/ && ln -sf liborder.so.1.0.0 orig/liborder.so.1
gcc main.c -L. -lorder -Wl,-rpath,'$ORIGIN/orig' -o app_origin
readelf -dW app_origin | grep -E 'RPATH|RUNPATH'
echo "--- run from a different cwd:"
cd /tmp && "$ROOT/order/app_origin"

say "B8 -z defs / --no-undefined exit codes"
cd "$ROOT/so" || exit 1
gcc -shared -fPIC -Wl,-z,defs -o lazy2.so lazy.c >/dev/null 2>&1; echo "-z defs exit=$?"
gcc -shared -fPIC -o lazy3.so lazy.c >/dev/null 2>&1;     echo "default exit=$?"
echo "--- does the permissive lib load at runtime?"
cat > drv.c <<'EOF'
#include <stdio.h>
extern int wrapper(void);
int main(void) { printf("wrapper=%d\n", wrapper()); return 0; }
EOF
gcc drv.c -L. -llazy3 -o drv -Wl,-rpath,. 2>&1 | head -2
echo "--- linking against it already fails (undefined at link time):"
gcc drv.c ./lazy3.so -o drv2 2>&1 | head -3; echo "exit=$?"

say "B9 dlopen does NOT need the lib at link time, but symbol must exist"
cd "$ROOT/cd" || exit 1
cat > dl2.c <<'EOF'
#include <stdio.h>
#include <dlfcn.h>
int main(void) {
    void *h = dlopen("./libctor.so.1", RTLD_NOW);
    printf("RTLD_NOW  h=%p\n", h);
    if (!h) { printf("reason: %s\n", dlerror()); return 1; }
    int *p = (int *)dlsym(h, "no_such_symbol");
    printf("dlsym(no_such_symbol) = %p, dlerror: %s\n", (void *)p, dlerror());
    printf("dlopen again returns the same handle? %d\n", dlopen("./libctor.so.1", RTLD_NOW) == h);
    return 0;
}
EOF
gcc dl2.c -o dl2 -ldl
./dl2

echo; echo "ALL DONE 2"
#!/bin/bash
ROOT=$HOME/ch8lab
say(){ printf '\n===== %s =====\n' "$*"; }

say "C1 who searches LD_LIBRARY_PATH at LINK time?"
cd "$ROOT/so" || exit 1
rm -f app_nolibpath
echo "--- gcc without -L, LD_LIBRARY_PATH set:"
LD_LIBRARY_PATH=$PWD gcc app.c -lfoo -o app_nolibpath >/dev/null 2>&1; echo "exit=$?"
echo "--- gcc without -L, LIBRARY_PATH set:"
LIBRARY_PATH=$PWD gcc app.c -lfoo -o app_nolibpath >/dev/null 2>&1; echo "exit=$?"
echo "--- ld directly, LD_LIBRARY_PATH set:"
ld -o app_nolibpath /usr/lib/x86_64-linux-gnu/Scrt1.o /usr/lib/x86_64-linux-gnu/crti.o \
   $(gcc -print-file-name=crtbeginS.o) /tmp/none.o 2>/dev/null | head -2
echo "--- ld -lfoo with LD_LIBRARY_PATH only:"
gcc -c app.c -o app.o
LD_LIBRARY_PATH=$PWD ld -o app_nolibpath app.o -lfoo -dynamic-linker /lib64/ld-linux-x86-64.so.2 \
   /usr/lib/x86_64-linux-gnu/libc.so.6 /usr/lib/x86_64-linux-gnu/Scrt1.o 2>&1 | head -3; echo "exit=$?"
echo "--- ld -lfoo with -L.:"
ld -o app_nolibpath app.o -L. -lfoo -dynamic-linker /lib64/ld-linux-x86-64.so.2 \
   /usr/lib/x86_64-linux-gnu/libc.so.6 /usr/lib/x86_64-linux-gnu/Scrt1.o 2>&1 | head -3; echo "exit=$?"

say "C2 GROUP library + --copy-dt-needed-entries"
cd "$ROOT/script" || exit 1
rm -f app
echo "--- modern default (no copy-dt-needed-entries):"
gcc app.c -L. -lcombo -o app 2>&1 | head -3
echo "--- with the legacy switch:"
gcc app.c -L. -Wl,--no-as-needed -Wl,--copy-dt-needed-entries -lcombo -o app 2>&1 | head -3
readelf -dW app | grep NEEDED
LD_LIBRARY_PATH=. ./app 0.5
echo "--- and the honest way (list both):"
gcc app.c -L. -lcombo -lm -o app2 2>&1 | head -2
readelf -dW app2 | grep NEEDED
LD_LIBRARY_PATH=. ./app2 0.5

say "C3 a big unstripped library, real strip ratio"
cd "$ROOT" && mkdir -p big && cd big
{
  echo '#include <string.h>'
  for i in $(seq 1 1200); do
    echo "int fn_$i(const char *s) { return (int)strlen(s) + $i; }"
  done
} > big.c
gcc -shared -fPIC -g -O2 -o big.so big.c
cp big.so g.so;   strip -g g.so
cp big.so all.so; strip --strip-all all.so
ls -l big.so g.so all.so | awk '{printf "%-8s %8d\n", $9, $5}'
echo "--- strip --strip-all removed only these:"
readelf -SW big.so | awk '{print $2}' | grep -E 'symtab|debug' | tr '\n' ' '; echo
readelf -SW all.so | awk '{print $2}' | grep -E 'symtab|debug' | tr '\n' ' '; echo "(empty = gone)"
echo "--- build-id still there:"
readelf -n all.so | grep -i 'build id'
echo "--- modern practice: split debug info out and link it back"
objcopy --only-keep-debug big.so big.debug
objcopy --strip-debug --add-gnu-debuglink=big.debug big.so big_split.so
ls -l big.debug big_split.so | awk '{printf "%-12s %8d\n", $9, $5}'
readelf -SW big_split.so | grep debuglink

say "C4 \$ORIGIN rpath"
cd "$ROOT/order" || exit 1
ln -sf liborder.so.1.0.0 rp/liborder.so
ln -sf rp/liborder.so.1.0.0 liborder.so
gcc main.c -L. -lorder -Wl,-rpath,'$ORIGIN/rp' -o app_origin
readelf -dW app_origin | grep -E 'RPATH|RUNPATH'
cp app_origin /tmp/app_origin_test; mkdir -p /tmp/o1 && cp app_origin /tmp/o1/
echo "--- run with an absolute-ish rpath from another cwd (expect failure):"
(cd /tmp && ./app_origin_test; echo "exit=$?")
echo "--- run from a dir that has rp/ next to it (expect success):"
(cd /tmp/o1 && ./app_origin; echo "exit=$?")

say "C5 lazy lib naming"
cd "$ROOT/so" || exit 1
ln -sf lazy3.so liblazy3.so
gcc drv.c -L. -llazy3 -o drv 2>&1 | head -2
echo "--- with -Wl,--allow-shlib-undefined (default for exe is to check):"
gcc drv.c -L. -Wl,--allow-shlib-undefined -llazy3 -o drv 2>&1 | head -2
readelf -dW drv 2>/dev/null | grep NEEDED
LD_LIBRARY_PATH=. ./drv; echo "exit=$?"

say "C6 SONAME mismatch: link against a .so whose SONAME differs"
cd "$ROOT" && mkdir -p mis && cd mis
cat > a.c <<'EOF'
int funny(void) { return 5; }
EOF
gcc -shared -fPIC -Wl,-soname,libweird.so.9 -o libfunny.so.1.0.0 a.c
ln -sf libfunny.so.1.0.0 libfunny.so
cat > m.c <<'EOF'
#include <stdio.h>
int funny(void);
int main(void){ printf("%d\n", funny()); return 0; }
EOF
gcc m.c -L. -lfunny -o m
readelf -dW m | grep NEEDED
echo "--- the file on disk is libfunny.so.1.0.0 but NEEDED says libweird.so.9:"
LD_LIBRARY_PATH=. ./m; echo "exit=$?"
ln -sf libfunny.so.1.0.0 libweird.so.9
LD_LIBRARY_PATH=. ./m; echo "exit=$?"

echo; echo "ALL DONE 3"
#!/bin/bash
ROOT=$HOME/ch8lab
say(){ printf '\n===== %s =====\n' "$*"; }

say "D1 \$ORIGIN, correctly set up"
cd "$ROOT/order" || exit 1
rm -rf /tmp/o1; mkdir -p /tmp/o1/rp
cp rp/liborder.so.1.0.0 /tmp/o1/rp/; ln -sf liborder.so.1.0.0 /tmp/o1/rp/liborder.so.1
cp app_origin /tmp/o1/
readelf -dW /tmp/o1/app_origin | grep -E 'RUNPATH|RPATH'
echo "--- cwd=/tmp/o1:"
(cd /tmp/o1 && ./app_origin; echo "exit=$?")
echo "--- move the whole tree elsewhere, still works (rpath is relative to the exe):"
cp -r /tmp/o1 /tmp/o2 && (cd / && /tmp/o2/app_origin; echo "exit=$?")
echo "--- LD_LIBRARY_PATH also understands \$ORIGIN:"
cd /tmp && LD_LIBRARY_PATH='$ORIGIN/o2/rp' /tmp/o1/app_origin; echo "exit=$?"

say "D2 -export-dynamic / --export-dynamic for reverse references from a plugin"
cd "$ROOT" && mkdir -p expdyn && cd expdyn
cat > main.c <<'EOF'
#include <stdio.h>
#include <dlfcn.h>
int host_value = 42;
int host_add(int a) { return a + host_value; }
int main(void) {
    void *h = dlopen("./plugin.so", RTLD_NOW);
    if (!h) { printf("dlopen failed: %s\n", dlerror()); return 1; }
    int (*f)(void) = (int (*)(void))dlsym(h, "plugin_entry");
    printf("plugin_entry() = %d\n", f());
    return 0;
}
EOF
cat > plugin.c <<'EOF'
#include <stdio.h>
extern int host_value;
int host_add(int);
int plugin_entry(void) { return host_add(host_value); }
EOF
gcc -shared -fPIC plugin.c -o plugin.so
gcc main.c -o main_plain -ldl
gcc main.c -Wl,--export-dynamic -o main_dyn -ldl
echo "--- without --export-dynamic:"
./main_plain; echo "exit=$?"
echo "--- with --export-dynamic:"
./main_dyn; echo "exit=$?"
echo "--- is .dynsym bigger with it?"
echo "dynsym entries (plain / export-dynamic):"
readelf --dyn-syms -W main_plain | sed -n '4,$p' | wc -l
readelf --dyn-syms -W main_dyn   | sed -n '4,$p' | wc -l
readelf --dyn-syms -W main_dyn | grep -E 'host_value|host_add'

say "D3 -static / -Bstatic: which -lc gets picked"
cd "$ROOT" && mkdir -p stat && cd stat
printf '#include <stdio.h>\nint main(void){puts("hi");return 0;}\n' > s.c
gcc s.c -o s_dyn
gcc -static s.c -o s_static
ls -l s_dyn s_static | awk '{printf "%-10s %8d\n", $9, $5}'
file s_dyn s_static
echo "--- dynamic one has .interp / .dynamic, static one does not:"
readelf -SW s_dyn    | grep -cE '\.(interp|dynamic|dynsym)' 
readelf -SW s_static | grep -cE '\.(interp|dynamic|dynsym)'
readelf -lW s_static | grep -c LOAD
echo "--- ld -Bstatic -lc against the shared-only world:"
ld -o s_bad /usr/lib/x86_64-linux-gnu/crt1.o /usr/lib/x86_64-linux-gnu/crti.o \
   $(gcc -print-file-name=crtbeginT.o) s.o -Bstatic -lc 2>&1 | head -3
gcc -c s.c -o s.o

say "D4 SONAME + version script together (typical production recipe)"
cd "$ROOT" && mkdir -p prod && cd prod
cat > lib.h <<'EOF'
int api_open(void);
int api_close(void);
EOF
cat > lib.c <<'EOF'
#include "lib.h"
static int refcount = 0;
int api_open(void)  { return ++refcount; }
int api_close(void) { return --refcount; }
int api_debug_dump(void) { return -1; }
EOF
cat > lib.map <<'EOF'
LIBX_1.0 {
    global:
        api_open;
        api_close;
    local:
        *;
};
EOF
gcc -shared -fPIC -fvisibility=hidden -Wl,--version-script,lib.map \
    -Wl,-soname,libx.so.1 -Wl,-z,defs -Wl,--no-undefined \
    -o libx.so.1.0.0 lib.c
ln -sf libx.so.1.0.0 libx.so.1; ln -sf libx.so.1 libx.so
readelf -dW libx.so.1.0.0 | grep -E 'SONAME|FLAGS'
nm -D --with-symbol-versions libx.so.1.0.0
echo "--- static helper leaked?"
readelf --dyn-syms -W libx.so.1.0.0 | grep -c api_debug_dump

echo; echo "ALL DONE 4"
#!/bin/bash
ROOT=$HOME/ch8lab
say(){ printf '\n===== %s =====\n' "$*"; }

say "E1 version script alone vs -fvisibility=hidden alone"
cd "$ROOT/prod" || exit 1
echo "--- (a) version script only:"
gcc -shared -fPIC -Wl,--version-script,lib.map -Wl,-soname,libx.so.1 -o x_vs.so.1.0.0 lib.c
nm -D --with-symbol-versions x_vs.so.1.0.0 | grep -E 'api_open|api_close|api_debug'
echo "--- (b) -fvisibility=hidden only:"
gcc -shared -fPIC -fvisibility=hidden -Wl,-soname,libx.so.1 -o x_hid.so.1.0.0 lib.c
nm -D --with-symbol-versions x_hid.so.1.0.0 | grep -E 'api_open|api_close|api_debug' || echo "(nothing exported)"
echo "--- (c) both, API marked default in the header:"
cat > lib.h <<'EOF'
#define API __attribute__((visibility("default")))
API int api_open(void);
API int api_close(void);
EOF
gcc -shared -fPIC -fvisibility=hidden -Wl,--version-script,lib.map -Wl,-soname,libx.so.1 -o x_both.so.1.0.0 lib.c
nm -D --with-symbol-versions x_both.so.1.0.0 | grep -E 'api_open|api_close|api_debug' || echo "(nothing exported)"
echo "--- (d) both, but the version script has no 'local: *':"
cat > lib.map2 <<'EOF'
LIBX_1.0 { global: api_open; };
EOF
gcc -shared -fPIC -fvisibility=hidden -Wl,--version-script,lib.map2 -Wl,-soname,libx.so.1 -o x_bad.so.1.0.0 lib.c
nm -D --with-symbol-versions x_bad.so.1.0.0 | grep -E 'api_open|api_close'
echo "--- (d) proof: api_close was LOCAL in .symtab, but exported as GLOBAL DEFAULT in .dynsym:"
readelf -sW x_bad.so.1.0.0 | grep -E 'api_close'
readelf --dyn-syms -W x_bad.so.1.0.0 | grep -E 'api_close'

say "E4 readelf -d of a .so: no BIND_NOW; the default exe has it"
cd "$ROOT/so" || exit 1
echo "--- libfoo.so.1.0.0 (shared, lazy):"
readelf -dW libfoo.so.1.0.0 | grep -E 'FLAGS|BIND' || echo "(no FLAGS entry -> lazy binding)"
echo "--- app (default executable, gcc appends -z now):"
readelf -dW app | grep -E 'FLAGS|BIND'
#!/bin/bash
ROOT=$HOME/ch8lab
say(){ printf '\n===== %s =====\n' "$*"; }

say "F1 why did api_close show up in case (d)?"
cd "$ROOT/prod" || exit 1
readelf --dyn-syms -W x_bad.so.1.0.0
echo "--- sections: is api_close in .text but hidden?"
readelf -sW x_bad.so.1.0.0 | grep -E 'api_close|api_open'
echo "--- and in case (b), the hidden build:"
readelf -sW x_hid.so.1.0.0 | grep -E 'api_close|api_open'

say "F2 -Bstatic vs -Bdynamic with our own libs"
cd "$ROOT" && mkdir -p pick && cd pick
cat > lib.c <<'EOF'
int which(void) { return 111; }
EOF
cat > main.c <<'EOF'
#include <stdio.h>
int which(void);
int main(void){ printf("which() = %d\n", which()); return 0; }
EOF
gcc -c -fPIC lib.c -o lib_pic.o
gcc -c lib.c -o lib_nopic.o
ar rcs libpick.a lib_nopic.o
gcc -shared -fPIC -Wl,-soname,libpick.so.1 -o libpick.so.1.0.0 lib.c
ln -sf libpick.so.1.0.0 libpick.so.1; ln -sf libpick.so.1 libpick.so
gcc main.c -L. -lpick -o app_dyn
readelf -dW app_dyn | grep NEEDED
ls -l app_dyn | awk '{print "app_dyn size:", $5}'
gcc main.c -L. -Wl,-Bstatic -lpick -Wl,-Bdynamic -o app_st
readelf -dW app_st | grep NEEDED
ls -l app_st | awk '{print "app_st size:", $5}'
./app_dyn; ./app_st
echo "--- which() now lives in the exe:"
nm app_st | grep -w which

say "F3 hand-written static link"
cd "$ROOT/stat" || exit 1
LIBGCC=$(dirname $(gcc -print-libgcc-file-name))
ld -static -o s_hand /usr/lib/x86_64-linux-gnu/crt1.o /usr/lib/x86_64-linux-gnu/crti.o \
   $(gcc -print-file-name=crtbeginT.o) s.o --start-group -lc -lgcc -lgcc_eh -L$LIBGCC --end-group \
   $(gcc -print-file-name=crtend.o) /usr/lib/x86_64-linux-gnu/crtn.o 2>&1 | head -3
ls -l s_hand 2>/dev/null | awk '{print "size:", $5}'
./s_hand
file s_hand | cut -c1-80

say "F4 the whole gcc -shared recipe, one command at a time"
cd "$ROOT" && mkdir -p recipe && cd recipe
printf 'int f(void){return 1;}\n' > f.c
echo "1) gcc -c -fPIC f.c -o f.o"
gcc -c -fPIC f.c -o f.o
echo "2) ld -shared -soname libf.so.1 -o libf.so.1.0.0 f.o"
ld -shared -soname libf.so.1 -o libf.so.1.0.0 f.o
readelf -dW libf.so.1.0.0 | grep -E 'SONAME|NEEDED'
echo "--- compare with gcc -shared -fPIC (which also links libc and crt files):"
gcc -shared -fPIC -Wl,-soname,libf.so.1 -o libf2.so.1.0.0 f.c
readelf -dW libf2.so.1.0.0 | grep -E 'SONAME|NEEDED'
ls -l libf.so.1.0.0 libf2.so.1.0.0 | awk '{printf "%-18s %6d\n", $9, $5}'

echo; echo "ALL DONE 6"
#!/bin/bash
say(){ printf '\n===== %s =====\n' "$*"; }

say "G1 libc / ld.so: file name vs SONAME"
ls -l /lib/x86_64-linux-gnu/libc.so.6 /lib/x86_64-linux-gnu/libm.so.6
readelf -dW /lib/x86_64-linux-gnu/libc.so.6 | grep SONAME
ls -l /lib64/ld-linux-x86-64.so.2
readelf -dW /lib64/ld-linux-x86-64.so.2 | grep SONAME
ls /usr/lib/x86_64-linux-gnu/libc-*.so /usr/lib/x86_64-linux-gnu/ld-*.so 2>/dev/null

say "G2 ld.so.cache real layout"
xxd -l 64 /etc/ld.so.cache
python3 - <<'EOF'
import struct
d=open('/etc/ld.so.cache','rb').read()
magic=d[:20].decode()
nlibs, len_strings = struct.unpack('<II', d[20:28])
flags=d[28]; ext_off, = struct.unpack('<I', d[32:36])
print('magic        :', magic, '(20 bytes)')
print('nlibs        :', nlibs)
print('len_strings  :', len_strings)
print('flags        :', flags)
print('ext_offset   :', ext_off)
print('file size    :', len(d))
hdr=48
print('header+entries+strings =', hdr + nlibs*24 + len_strings, '(ext_offset=%d)' % ext_off)
# first 3 entries: flags,key,value,osversion,hwcap
for i in range(3):
    off = hdr + i*24
    f,k,v,o = struct.unpack('<IIII', d[off:off+16])
    hw = d[off+16:off+24].hex()
    def s(x): 
        e=d.index(b'\0',x); return d[x:e].decode()
    print('  entry%-2d key=%-28s value=%-52s hwcap=%s' % (i, s(k), s(v), hw))
EOF

say "G3 ldd vs ld.so --list vs --verify"
cd "$HOME/ch8lab/so" || exit 1
LD_LIBRARY_PATH=. ldd ./app | sed -n '1,5p'
echo "---"
LD_LIBRARY_PATH=. /lib64/ld-linux-x86-64.so.2 --list ./app | sed -n '1,5p'
echo "---"
/lib64/ld-linux-x86-64.so.2 --verify ./app; echo "verify exit=$?"

say "G4 objdump -p of a .so: SONAME/NEEDED/relocs"
cd "$HOME/ch8lab/so" || exit 1
objdump -p libfoo.so.1.0.0 | sed -n '/Dynamic Section/,/^$/p' | head -12
readelf -lW libfoo.so.1.0.0 | grep -E 'LOAD|GNU_RELRO|GNU_STACK'

say "G5 export-dynamic variants"
cd "$HOME/ch8lab/expdyn" || exit 1
readelf -dW main_dyn | grep -E 'FLAGS|NEEDED'
readelf -sW main_dyn | grep -c 'GLOBAL'
readelf -sW main_plain | grep -c 'GLOBAL'

echo; echo "ALL DONE 7"
#!/bin/bash
L=/usr/lib/x86_64-linux-gnu/libstdc++.so.6
nm -D --with-symbol-versions $L | grep -E 'cxx11' | head -3
echo "---"
nm -D --with-symbol-versions $L | grep -E '_ZNSsC1Ev' | head -2
echo "--- GLIBCXX version nodes:"
readelf -V $L | grep -c 'Name: GLIBCXX'
echo "--- newest nodes:"
readelf -V $L | grep 'Name: GLIBCXX' | tail -3
echo "--- SONAME:"
readelf -dW $L | grep SONAME
