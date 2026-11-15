#!/bin/bash
# ============================================================================
# 《程序员的自我修养》第 11 章 · 运行库 —— x86-64 / glibc 2.39 实测
#   原书主讲 MSVC CRT + 已废弃的 .ctors / __CTOR_LIST__ / __libc_csu_init
#   本脚本把每条机制在 Linux/glibc 侧重新做一遍，并补上原书缺失的现代实现
#   用法：bash elf_crt_lab.sh > elf_crt_lab.out.txt 2>&1
# ============================================================================
set -u
D=~/crtlab
rm -rf "$D"; mkdir -p "$D"; cd "$D" || exit 1

hdr() { echo; echo "================================================================"; echo "## $*"; echo "================================================================"; }
run() { echo "\$ $*"; "$@" 2>&1; echo "  (exit=$?)"; }

# ---------------------------------------------------------------- 0
hdr "0. 环境"
uname -sr; gcc --version | head -1; ld --version | head -1; ldd --version | head -1

# ---------------------------------------------------------------- 1
hdr "1. glibc 的启动文件：crt1.o / Scrt1.o / crti.o / crtn.o 到底在哪、多大"
for f in crt1.o Scrt1.o crti.o crtn.o crtbegin.o crtbeginS.o crtend.o crtendS.o \
         crtbeginT.o libc.so libc.a libm.so; do
  p=$(gcc -print-file-name=$f)
  if [ -e "$p" ]; then
    printf "  %-12s %-62s %8s 字节\n" "$f" "$p" "$(stat -c %s "$p")"
  else
    printf "  %-12s (未找到)\n" "$f"
  fi
done
echo "--- 默认的可执行文件走哪套（PIE 用 Scrt1.o，-no-pie 用 crt1.o）---"
echo '$ gcc -### -o t t.c 2>&1 | tr " " "\n" | grep -E "crt[0-9]|Scrt"' >/dev/null
printf '#include <stdio.h>\nint main(void){return 0;}\n' > t.c
run gcc -o t_pie t.c
gcc -### -o t_pie t.c 2>&1 | tr ' ' '\n' | grep -E 'Scrt1|crt1|crti\.o|crtn\.o|crtbegin|crtend' | sed 's/^/    /'
echo "--- -no-pie 版本 ---"
gcc -### -no-pie -o t_nopie t.c 2>&1 | tr ' ' '\n' | grep -E 'Scrt1|crt1|crti\.o|crtn\.o|crtbegin|crtend' | sed 's/^/    /'
echo "  （原书第 11 章写的是 crt1.o/crti.o/crtn.o 三件套；PIE 时代多出 Scrt1.o，"
echo "    crtbegin.o/crtend.o 来自 GCC 而不是 glibc，原书 11.2.1 已经点到了这一点）"

# ---------------------------------------------------------------- 2
hdr "2. _start 的真面目（x86-64 版）"
echo "--- 从 Scrt1.o 反汇编（这就是默认 PIE 可执行文件的入口）---"
objdump -d --no-show-raw-insn "$(gcc -print-file-name=Scrt1.o)" | sed -n '/<_start>:/,/^$/p'
echo "--- 已链接好的可执行文件里再看一遍（地址已重定位）---"
objdump -d --no-show-raw-insn t_pie | sed -n '/<_start>:/,/^$/p'

# ---------------------------------------------------------------- 3
hdr "3. 拦截 __libc_start_main：看 _start 到底递进来什么"
cat > pre.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <dlfcn.h>
typedef int (*lsm_t)(int (*)(int, char **, char **), int, char **,
                     void (*)(void), void (*)(void), void (*)(void), void *);
static lsm_t real_lsm;

int __libc_start_main(int (*main)(int, char **, char **), int argc, char **ubp_av,
                      void (*init)(void), void (*fini)(void), void (*rtld_fini)(void),
                      void *stack_end) {
    if (!real_lsm) real_lsm = (lsm_t)dlsym(RTLD_NEXT, "__libc_start_main");
    dprintf(2, "[拦截] __libc_start_main(\n");
    dprintf(2, "           main      = %p\n", (void *)main);
    dprintf(2, "           argc      = %d\n", argc);
    dprintf(2, "           ubp_av    = %p   (argv[0]=%s)\n", (void *)ubp_av,
            ubp_av && ubp_av[0] ? ubp_av[0] : "(null)");
    dprintf(2, "           init      = %p   <- 书里是 __libc_csu_init\n", (void *)init);
    dprintf(2, "           fini      = %p   <- 书里是 __libc_csu_fini\n", (void *)fini);
    dprintf(2, "           rtld_fini = %p   <- 来自 rdx\n", (void *)rtld_fini);
    dprintf(2, "           stack_end = %p\n", stack_end);
    dprintf(2, "         )\n");
    return real_lsm(main, argc, ubp_av, init, fini, rtld_fini, stack_end);
}
EOF
run gcc -shared -fPIC -o pre.so pre.c
cat > hello.c <<'EOF'
#include <stdio.h>
int main(int argc, char **argv) { printf("hello, argc=%d\n", argc); return 0; }
EOF
run gcc -O0 -o hello hello.c
echo "\$ LD_PRELOAD=./pre.so ./hello A B"
LD_PRELOAD=./pre.so ./hello A B 2>&1 | sed 's/^/  /'
echo "--- 关键：init / fini 都是 (nil)。glibc 2.34 删掉了 __libc_csu_init/__libc_csu_fini ---"
echo "\$ nm -D /lib/x86_64-linux-gnu/libc.so.6 | grep -c csu"
nm -D /lib/x86_64-linux-gnu/libc.so.6 2>/dev/null | grep csu | sed 's/^/    /'
echo "    （0 条 = 这两个符号在现代 glibc 里已经不存在）"
echo "\$ nm -D /lib/x86_64-linux-gnu/libc.so.6 | grep libc_start"
nm -D /lib/x86_64-linux-gnu/libc.so.6 2>/dev/null | grep libc_start | sed 's/^/    /'

# ---------------------------------------------------------------- 4
hdr "4. 自己写一个 _start，绕过 crt1.o（复现书里那段启动汇编）"
cat > mystart.s <<'EOF'
    .text
    .globl _start
    .type _start,@function
_start:
    xorl  %ebp, %ebp            /* 标记最外层栈帧 */
    movq  %rdx, %r9             /* rtld_fini，第 6 个参数 */
    popq  %rsi                  /* argc */
    movq  %rsp, %rdx            /* argv */
    andq  $-16, %rsp            /* 对齐 16 字节 */
    pushq %rax
    pushq %rsp                  /* stack_end，第 7 个参数（走栈） */
    xorl  %r8d, %r8d            /* fini = NULL */
    xorl  %ecx, %ecx            /* init = NULL */
    leaq  main(%rip), %rdi      /* main，第 1 个参数 */
    call  __libc_start_main@PLT
    hlt
    .section .note.GNU-stack,"",@progbits
EOF
run gcc -c mystart.s -o mystart.o
run gcc -nostartfiles -o hello_min hello.c mystart.o
echo "\$ ./hello_min   # 用自己写的 _start 启动"
./hello_min | sed 's/^/  /'
echo "\$ LD_PRELOAD=./pre.so ./hello_min   # 确认走的确实是这条路径"
LD_PRELOAD=./pre.so ./hello_min 2>&1 | grep -E 'main|argc|init|fini' | sed 's/^/  /'
echo "--- 反过来：直接用 -e main 把 main 当入口会怎样 ---"
run gcc -nostartfiles -no-pie -Wl,-e,main -o hello_emain hello.c
echo "\$ ./hello_emain; echo exit=\$?"
./hello_emain; echo "  exit=$?"
echo "  main 以为 rdi/rsi 是 argc/argv（其实是启动器随手留的垃圾），返回时 ret 到垃圾地址"

# ---------------------------------------------------------------- 5
hdr "5. .init_array 取代 .ctors：构造函数表到底长什么样"
cat > global.cpp <<'EOF'
#include <cstdio>
struct HelloWorld {
    HelloWorld()  { std::printf("  [ctor] HelloWorld()\n"); }
    ~HelloWorld() { std::printf("  [dtor] ~HelloWorld()\n"); }
};
HelloWorld Hw;
int main() { std::printf("  [main] 开始\n"); return 0; }
EOF
run g++ -O0 -o ginit global.cpp
echo "--- 相关节（注意没有 .ctors，只有 .init_array / .fini_array）---"
readelf -SW ginit | awk '$2 ~ /init_array|fini_array|ctors|dtors|\.init$|\.fini$/ {printf "    %-14s addr=%-10s size=%s\n", $2, $4, $6}'
echo "--- 节里存的就是函数指针（每 8 字节一个）---"
objdump -s -j .init_array ginit | sed 's/^/    /'
echo "--- 这些指针指向谁 ---"
nm -C ginit | grep -E '_GLOBAL__sub_I|frame_dummy' | sed 's/^/    /'
echo "--- 再看 _GLOBAL__sub_I_ 本体：它把 ctor 调了，并向 __cxa_atexit 注册了 dtor ---"
objdump -d --no-show-raw-insn -C ginit | sed -n '/<_GLOBAL__sub_I/,/^$/p' | head -16
echo "--- 对照：__do_global_ctors_aux / __CTOR_LIST__ 这些符号还在吗 ---"
for s in __do_global_ctors_aux __CTOR_LIST__ __CTOR_END__ __DTOR_LIST__ __libc_csu_init; do
  n=$(nm -a ginit 2>/dev/null | grep -c " $s\$")
  printf "    %-24s 符号出现次数 = %s\n" "$s" "$n"
done

# ---------------------------------------------------------------- 6
hdr "6. constructor / destructor 属性与优先级（对照 MSVC 的 .CRT\$XCU 字母序）"
cat > ctor.c <<'EOF'
#include <stdio.h>
__attribute__((constructor))            static void c_default(void) { puts("  ctor 默认优先级"); }
__attribute__((constructor(101)))       static void c_101(void)     { puts("  ctor 101"); }
__attribute__((constructor(102)))       static void c_102(void)     { puts("  ctor 102"); }
__attribute__((destructor))             static void d_default(void) { puts("  dtor 默认优先级"); }
__attribute__((destructor(101)))        static void d_101(void)     { puts("  dtor 101"); }
int main(void) { puts("  main"); return 0; }
EOF
run gcc -O0 -o ctor ctor.c
readelf -SW ctor | awk '$2 ~ /init_array|fini_array/ {printf "    %-18s addr=%-10s size=%s\n", $2, $4, $6}'
echo "\$ ./ctor"
./ctor | sed 's/^/  /'
echo "  规则：构造按优先级从小到大；析构反着来。111 以下留给实现，用户只能用 101 以上。"

# ---------------------------------------------------------------- 7
hdr "7. 全局构造/析构的顺序：跨编译单元、静态对象、atexit"
cat > a.cpp <<'EOF'
#include <cstdio>
struct A { A() { std::printf("  A()\n"); } ~A() { std::printf("  ~A()\n"); } };
A a;
EOF
cat > b.cpp <<'EOF'
#include <cstdio>
struct B { B() { std::printf("  B()\n"); } ~B() { std::printf("  ~B()\n"); } };
B b;
EOF
cat > m.cpp <<'EOF'
#include <cstdio>
#include <cstdlib>
struct M { M() { std::printf("  M()\n"); } ~M() { std::printf("  ~M()\n"); } };
static M m;
static void bye(void) { std::printf("  atexit 注册的函数\n"); }
int main() { std::atexit(bye); std::printf("  main()\n"); return 0; }
EOF
run g++ -O0 -o order m.cpp a.cpp b.cpp
echo "\$ ./order   # 注意链接顺序 a.o 在 b.o 之前"
./order | sed 's/^/  /'
echo "  结论：构造按"链接顺序 + 单元内定义顺序"，析构严格逆序；atexit 注册的排在最前（最后才跑）。"
echo "        这正是 C++ 著名的"静态初始化顺序问题"——跨 TU 的顺序只有链接顺序保证。"
echo "--- -fno-use-cxa-atexit：改用 atexit 注册析构（会丢掉 __dso_handle）---"
run g++ -O0 -fno-use-cxa-atexit -o order_no m.cpp a.cpp b.cpp
nm -C order_no | grep -E 'cxa_atexit|atexit' | sed 's/^/    /'

# ---------------------------------------------------------------- 8
hdr "8. TLS 的四种模型：__thread 变量到底怎么寻址"
cat > tls.c <<'EOF'
#include <stdio.h>
#include <pthread.h>
__thread int tls_var = 42;          /* 隐式 TLS */
_Thread_local int tls2 = 7;
static void *th(void *a) {
    (void)a;
    tls_var += 100;
    printf("  子线程: &tls_var=%p  tls_var=%d\n", (void *)&tls_var, tls_var);
    return NULL;
}
int main(void) {
    pthread_t t;
    printf("  主线程: &tls_var=%p  tls_var=%d\n", (void *)&tls_var, tls_var);
    pthread_create(&t, NULL, th, NULL);
    pthread_join(t, NULL);
    printf("  回到主线程: tls_var=%d（没被子线程改掉）\n", tls_var);
    return 0;
}
EOF
run gcc -O0 -o tls tls.c -lpthread
./tls
echo "--- TLS 段（PT_TLS）与 .tdata/.tbss ---"
readelf -lW tls | grep -E 'TLS|LOAD' | sed 's/^/    /'
readelf -SW tls | awk '$2 ~ /tdata|tbss/ {printf "    %-8s addr=%-10s size=%s\n", $2, $4, $6}'
echo "--- 访问方式：local-exec 直接 %fs:偏移 ---"
objdump -d --no-show-raw-insn tls | grep -E '%fs:' | head -8 | sed 's/^/    /'
echo "--- 换模型（-ftls-model=）：看重定位类型就分出胜负 ---"
echo "先看 .o 阶段（编译器生成的原始重定位）："
for m in local-exec initial-exec global-dynamic local-dynamic; do
  gcc -O2 -fPIC -ftls-model=$m -c tls.c -o "tls_$m.o" 2>/dev/null
  printf "  %-16s " "$m"
  readelf -rW "tls_$m.o" | grep -oE 'R_X86_64_(TLSGD|TLSLD|GOTTPOFF|TPOFF32|TPOFF64)' | sort -u | tr '\n' ' '
  echo
done
echo
echo "再链接成 .so（.rela.dyn 里的样子）："
for m in local-exec initial-exec global-dynamic local-dynamic; do
  printf "\n  [%s]\n" "$m"
  if gcc -O2 -fPIC -shared -ftls-model=$m -o "tls_$m.so" tls.c -lpthread 2>err.txt; then
    printf "    重定位: "
    readelf -rW "tls_$m.so" | grep -oE 'R_X86_64_(TLSGD|TLSLD|TPOFF32|TPOFF64|DTPMOD64|DTPOFF64)' \
      | sort | uniq -c | awk '{printf "%s×%s  ", $2, $1}'
    printf "\n    __tls_get_addr 未定义符号: "
    nm -D --undefined-only "tls_$m.so" | grep -c tls_get_addr
    echo "    访问指令："
    objdump -d --no-show-raw-insn "tls_$m.so" \
      | grep -E 'tls_get_addr@plt>|%fs:\(%r' | grep -v '@plt>:' | head -3 | sed 's/^/      /'
  else
    echo "    编不出来（这本身就是结论）："
    sed 's/^/      /' err.txt | head -3
  fi
done
echo
echo "  local-exec      ：TPOFF32，链接期就把"相对 fs 基址的偏移"算死 —— 所以 .so 里根本不能用"
echo "  initial-exec    ：TPOFF64，偏移由动态链接器装载时填，一条 mov %fs:off(%rbx) 直达"
echo "  global-dynamic  ：TLSGD → GOT 里一对 DTPMOD64+DTPOFF64，每次访问都 call __tls_get_addr"
echo "  local-dynamic   ：TLSLD → GOT 里只有 DTPMOD64，模块 ID 本地已知，少查一次表"
echo "  （gcc 的合法取值是 global-dynamic，不是 general-dynamic —— 写错直接 unknown TLS model）"
echo "  这套"四种模型"与 MSVC 的 __declspec(thread) + TEB TLS 数组，是同一个问题的两套答案。"

# ---------------------------------------------------------------- 9
hdr "9. 运行库与多线程：errno / strtok / strtok_r"
cat > thr.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <pthread.h>
#include <sched.h>

static void *set_err(void *a) {
    errno = (int)(long)a;
    sched_yield();
    printf("  线程 %ld: errno=%d  &errno=%p\n", (long)a, errno, (void *)&errno);
    return NULL;
}

/* strtok 的经典坑：内部状态是一个静态指针，两个线程共用一份。
   这里用 barrier 强制"两个线程都做完第一次调用，再各自做第二次"，让竞态必然发生。 */
static pthread_barrier_t bar;
static void *tok_unsafe(void *a) {
    char buf[64];
    snprintf(buf, sizeof buf, "%s", (char *)a);
    char *t1 = strtok(buf, ",");
    pthread_barrier_wait(&bar);
    char *t2 = strtok(NULL, ",");
    pthread_barrier_wait(&bar);
    printf("  [strtok  ] 串=%-6s 第一次->%-6s 第二次->%-6s\n",
           (char *)a, t1 ? t1 : "(null)", t2 ? t2 : "(null)");
    return NULL;
}
static void *tok_safe(void *a) {
    char buf[64];
    char *save = NULL;
    snprintf(buf, sizeof buf, "%s", (char *)a);
    char *t1 = strtok_r(buf, ",", &save);
    pthread_barrier_wait(&bar);
    char *t2 = strtok_r(NULL, ",", &save);
    pthread_barrier_wait(&bar);
    printf("  [strtok_r] 串=%-6s 第一次->%-6s 第二次->%-6s\n",
           (char *)a, t1 ? t1 : "(null)", t2 ? t2 : "(null)");
    return NULL;
}

int main(void) {
    pthread_t t1, t2;
    printf("--- errno 是每线程一份（它是宏，展开成 __errno_location()）---\n");
    pthread_create(&t1, NULL, set_err, (void *)111L);
    pthread_create(&t2, NULL, set_err, (void *)222L);
    pthread_join(t1, NULL); pthread_join(t2, NULL);

    pthread_barrier_init(&bar, NULL, 2);
    printf("--- 两个线程同时用 strtok(\",\") 切不同的串（barrier 保证交错）---\n");
    pthread_create(&t1, NULL, tok_unsafe, "a,b,c");
    pthread_create(&t2, NULL, tok_unsafe, "1,2,3");
    pthread_join(t1, NULL); pthread_join(t2, NULL);

    printf("--- 换成 strtok_r（状态存在调用者自己的 save 里）---\n");
    pthread_create(&t1, NULL, tok_safe, "a,b,c");
    pthread_create(&t2, NULL, tok_safe, "1,2,3");
    pthread_join(t1, NULL); pthread_join(t2, NULL);
    pthread_barrier_destroy(&bar);
    return 0;
}
EOF
run gcc -O0 -o thr thr.c -lpthread
./thr | sed 's/^/  /'
echo "  注意上看那段：strtok 的第二个线程会把第一个线程的位置改成自己的，"
echo "  于是出现 "a,b,c -> a" 之后又冒出一个 "3" 之类串台的输出 —— 这就是 11.3.1 说的"局部静态变量被弄乱"。"
echo "--- errno 的实现：确实是个宏 ---"
echo '#include <errno.h>' | gcc -E -dM - | grep -E 'define errno' | sed 's/^/    /'

# ---------------------------------------------------------------- 10
hdr "10. fread 的 Linux 版：从 fread 到 read(2)"
echo "\$ grep -n 'define BUFSIZ' /usr/include/stdio.h"
grep -n 'define BUFSIZ' /usr/include/stdio.h | sed 's/^/    /'
printf '#include <stdio.h>\nint main(void){printf("  sizeof(FILE)=%%zu\\n", sizeof(FILE));return 0;}\n' > sf.c
run gcc -O0 -o sf sf.c
./sf
python3 -c "open('/tmp/big.txt','w').write('0123456789'*10240)" 2>/dev/null || \
  python3 -c "open('/tmp/big.txt','w').write('x'*102400)"
ls -l /tmp/big.txt | awk '{print "    测试文件大小 = "$5" 字节"}'
cat > fread1.c <<'EOF'
#include <stdio.h>
int main(void) {
    FILE *f = fopen("/tmp/big.txt", "rb");
    if (!f) { perror("fopen"); return 1; }
    char c;
    for (int i = 0; i < 3; i++) {
        size_t n = fread(&c, 1, 1, f);       /* 每次只要 1 字节 */
        printf("  fread(1) -> %zu 字节，读到 '%c'，fileno=%d\n", n, c, fileno(f));
    }
    fclose(f);
    return 0;
}
EOF
run gcc -O0 -o fread1 fread1.c
echo "\$ ./fread1"
./fread1 | sed 's/^/  /'
echo "\$ strace -e trace=read,openat ./fread1   # 只读 3 字节，内核却给了 4KB"
strace -e trace=read ./fread1 2>&1 | grep -E 'read\(3' | sed 's/^/    /'
echo "  这就是缓冲区：第一次 fread 触发一次 read(3, buf, 4096)（st_blksize），"
echo "  后两次直接从用户态缓冲里取，一次系统调用都不用。"

# ---------------------------------------------------------------- 11
hdr "11. 三种缓冲模式与 stdbuf：write 次数差多少"
cat > buf.c <<'EOF'
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    int mode = argc > 1 ? atoi(argv[1]) : 0;   /* 0=默认 1=无缓冲 2=行缓冲 3=全缓冲 */
    static char b[1 << 16];
    if (mode == 1)      setvbuf(stdout, NULL, _IONBF, 0);
    else if (mode == 2) setvbuf(stdout, b, _IOLBF, sizeof b);
    else if (mode == 3) setvbuf(stdout, b, _IOFBF, sizeof b);
    for (int i = 0; i < 5; i++) printf("line %d\n", i);
    return 0;
}
EOF
run gcc -O0 -o buf buf.c
for m in 0 1 2 3; do
  case $m in 0) n="默认（重定向到文件=全缓冲）";; 1) n="_IONBF 无缓冲";; 2) n="_IOLBF 行缓冲";; 3) n="_IOFBF 全缓冲";; esac
  printf "  %-26s write 次数 = " "$n"
  strace -f -e trace=write ./buf $m 2>&1 | grep -c 'write(1'
done
echo "\$ stdbuf -o0 ./buf 0   # 不改源码，用 LD_PRELOAD 改缓冲"
printf "  stdbuf -o0  write 次数 = "; strace -f -e trace=write stdbuf -o0 ./buf 0 2>&1 | grep -c 'write(1'
printf "  stdbuf -oL  write 次数 = "; strace -f -e trace=write stdbuf -oL ./buf 0 2>&1 | grep -c 'write(1'
printf "  stdbuf -o16384 write 次数 = "; strace -f -e trace=write stdbuf -o16384 ./buf 0 2>&1 | grep -c 'write(1'
echo "  stdbuf 的原理：LD_PRELOAD 一个 libstdbuf.so，在 main 之前对 stdout 调 setvbuf。"
echo "  注意 stdbuf 的取值是 0 / L / 字节数，没有 -oB 这种写法（写错会报 invalid mode）。"

# ---------------------------------------------------------------- 12
hdr "12. 文本换行：原书讲 MSVC 把 \r\n 转成 \n，Linux 侧是"什么都不做""
printf 'a\r\nb\r\nc\r\n' > /tmp/crlf.txt
cat > crlf.c <<'EOF'
#include <stdio.h>
int main(void) {
    FILE *f = fopen("/tmp/crlf.txt", "r");
    int c, n = 0;
    while ((c = fgetc(f)) != EOF) { printf("  byte[%d] = 0x%02x\n", n++, c); }
    fclose(f);
    return 0;
}
EOF
run gcc -O0 -o crlf crlf.c
./crlf | sed 's/^/  /'
echo "  文件里是 0x0d 0x0a，glibc 原样返回 —— 换行转换是 MSVC CRT 的行为，不是 C 标准的要求。"
echo "  想看也不难：wine 之外没有 glibc 开关能做这事，只能自己过滤（或用 fmemopen 之类的自定义流）。"

# ---------------------------------------------------------------- 13
hdr "13. 把几个数字钉住"
echo "  启动文件个数（gcc 默认 PIE 可执行文件）："
printf "    "
gcc -### -o /dev/null t.c 2>&1 | tr ' ' '\n' | grep -E 'Scrt1|crt1|crti\.o|crtn\.o|crtbegin|crtend' | wc -l
echo "  .init_array / .fini_array 条目数："
for f in ginit ctor; do
  for s in .init_array .fini_array; do
    sz=$(readelf -SW $f | awk -v n=$s '$2==n{print $6; exit}')
    if [ -n "$sz" ]; then
      printf "    %-6s %-12s size=%-6s → %d 个函数指针\n" "$f" "$s" "0x$sz" $((0x$sz / 8))
    fi
  done
done
echo "  PT_TLS 段："
readelf -lW tls | grep -E '^  TLS' | sed 's/^/    /'
echo "  sizeof(FILE) = $(./sf | sed 's/.*=//')"
echo
echo "================================================================"
echo "## 完"
echo "================================================================"
