#!/bin/bash
# ============================================================================
# 《程序员的自我修养》第 10 章 · 内存 —— x86-64 / glibc 2.39 实测
#   原书基线是 i386 + Linux 2.4/2.6，本章几乎所有"地址"和"调用惯例"细节都过时了
#   用法：bash elf_mem_lab.sh > elf_mem_lab.out.txt 2>&1
# ============================================================================
set -u
D=~/memlab
rm -rf "$D"; mkdir -p "$D"; cd "$D" || exit 1

hdr() { echo; echo "================================================================"; echo "## $*"; echo "================================================================"; }
run() { echo "\$ $*"; "$@" 2>&1; echo "  (exit=$?)"; }

# ---------------------------------------------------------------- 0
hdr "0. 环境"
uname -sr
gcc --version | head -1
ldd --version | head -1
echo "PAGE_SIZE = $(getconf PAGE_SIZE)   LONG_BIT = $(getconf LONG_BIT)"

# ---------------------------------------------------------------- 1
hdr "1. 一个进程的真实地址空间（/proc/self/maps）"
cat > showmaps.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int g_inited = 42;            /* .data  */
int g_zero;                   /* .bss   */
const char g_ro[] = "ro";     /* .rodata*/
static int s_local = 7;

int main(int argc, char **argv) {
    void *h1 = malloc(64);
    void *h2 = malloc(200 * 1024);      /* 超过 MMAP_THRESHOLD 的候选 */
    printf("%-22s %p\n", "&g_inited (.data)", (void *)&g_inited);
    printf("%-22s %p\n", "&g_zero  (.bss)", (void *)&g_zero);
    printf("%-22s %p\n", "g_ro     (.rodata)", (void *)g_ro);
    printf("%-22s %p\n", "main()   (.text)", (void *)main);
    printf("%-22s %p\n", "&s_local (static)", (void *)&s_local);
    printf("%-22s %p\n", "malloc(64)", h1);
    printf("%-22s %p\n", "malloc(200K)", h2);
    printf("%-22s %p\n", "&argc (stack)", (void *)&argc);
    printf("%-22s %p\n", "&h1 (stack local)", (void *)&h1);
    printf("%-22s %p\n", "cur brk", sbrk(0));
    printf("%-22s %p\n", "libc puts", (void *)puts);
    printf("\n--- /proc/self/maps ---\n");
    FILE *f = fopen("/proc/self/maps", "r");
    char line[512];
    while (fgets(line, sizeof line, f)) fputs(line, stdout);
    fclose(f);
    free(h1); free(h2);
    return 0;
}
EOF
run gcc -O0 -o showmaps showmaps.c
./showmaps > maps.o0.txt 2>&1
sed -n '1,12p' maps.o0.txt
echo "--- /proc/self/maps 全文（本章所有地址的原始来源）---"
sed -n '/proc\/self\/maps ---/,$p' maps.o0.txt | sed '1d' | sed 's/^/    /'

# ---------------------------------------------------------------- 2
hdr "2. 与原书图 10-1（内核 2.4 · i386）逐项对照"
cat > layout.py <<'PYEOF'
import re, sys
lines = open(sys.argv[1]).read().splitlines()
regions = []
for l in lines:
    m = re.match(r'^([0-9a-f]+)-([0-9a-f]+) (\S{4}) \S+ \S+ \S+\s*(.*)$', l)
    if not m: continue
    a, b, perm, name = m.groups()
    regions.append((int(a, 16), int(b, 16), perm, name.strip()))
if not regions:
    print("no maps"); sys.exit()
lo = min(r[0] for r in regions); hi = max(r[1] for r in regions)
print("    最低映射地址 = 0x%012x   最高映射地址 = 0x%012x" % (lo, hi))
print("    最高地址位宽 = %d 位（x86-64 用户空间 47 位，上界 0x7fff_ffff_ffff）" % hi.bit_length())
print("    映射区间总数 = %d" % len(regions))
print()
print("    原书图 10-1 的坐标          本次实测（x86-64, glibc 2.39）")
print("    --------------------------  ------------------------------------------------")
def find(pat):
    for a, b, p, n in regions:
        if re.search(pat, n): return a, b, p, n
    return None
for label, pat in [("0x08048000 代码段起点", r'showmaps'),
                   ("0x40000000 共享库区",   r'libc\.so'),
                   ("0xbfffffff 栈顶",       r'\[stack\]'),
                   ("（heap 紧随 BSS）",      r'\[heap\]')]:
    r = find(pat)
    if r:
        print("    %-26s  0x%012x-0x%012x %s  %s" % (label, r[0], r[1], r[2], r[3][:40]))
    else:
        print("    %-26s  (未命中)" % label)
print()
print("    结论：")
print("      · 代码段不在 0x08048000 —— 默认 PIE，装在 mmap 区（0x55.. / 0x56..）")
print("      · 共享库不在 0x40000000 —— 与代码段、堆一起挤在 mmap 区，随机布局")
print("      · 栈顶不是 0xbfffffff —— 在 0x7ffc.. 一带，向下增长")
print("      · 堆首地址 = BSS 末尾页对齐处，brk 停在那儿（不再接在 0x08048000 后）")
PYEOF
python3 layout.py maps.o0.txt

# ---------------------------------------------------------------- 3
hdr "3. 栈帧：rbp 帧指针、红区、以及 -O2 下帧指针消失"
cat > frame.c <<'EOF'
int add3(int a, int b, int c) {
    int s = a + b + c;
    int t = s * 2;
    return t;
}
EOF
run gcc -O0 -fno-omit-frame-pointer -c frame.c -o frame_o0.o
objdump -d --no-show-raw-insn frame_o0.o | sed -n '/<add3>:/,/^$/p'
echo "--- 同样源码 -O2（帧指针默认被省掉，rbp 变回通用寄存器）---"
run gcc -O2 -c frame.c -o frame_o2.o
objdump -d --no-show-raw-insn frame_o2.o | sed -n '/<add3>:/,/^$/p'
echo "--- x86-64 特有：128 字节红区（red zone），叶子函数可以不动 rsp ---"
cat > redzone.c <<'EOF'
long leaf(long x) {
    volatile long a[4];
    a[0] = x; a[1] = x + 1; a[2] = x + 2; a[3] = x + 3;
    return a[0] + a[1] + a[2] + a[3];
}
EOF
run gcc -O2 -fno-stack-protector -c redzone.c -o redzone.o
echo "  默认（-O2）：没有 sub \$N,%rsp，直接往 -0x28(%rsp) 写 —— 那 128 字节就是红区"
objdump -d --no-show-raw-insn redzone.o | sed -n '/<leaf>:/,/^$/p'
run gcc -O2 -fno-stack-protector -mno-red-zone -c redzone.c -o redzone_norz.o
echo "  -mno-red-zone（内核代码必须这么编，中断会踩坏红区）：先 sub rsp 再写"
objdump -d --no-show-raw-insn redzone_norz.o | sed -n '/<leaf>:/,/^$/p'
echo "--- 未初始化局部变量：MSVC Debug 填 0xCC（书里图 10-6），gcc 用 -ftrivial-auto-var-init ---"
cat > uninit.c <<'EOF'
#include <stdio.h>
int main(void) {
    int a[4];
    printf("%08x %08x %08x %08x\n", a[0], a[1], a[2], a[3]);
    return 0;
}
EOF
run gcc -O0 -o uninit_default uninit.c
printf "  默认（栈上残留）：            "; ./uninit_default
run gcc -O0 -ftrivial-auto-var-init=pattern -o uninit_pattern uninit.c
printf "  -ftrivial-auto-var-init=pattern："; ./uninit_pattern
run gcc -O0 -ftrivial-auto-var-init=zero -o uninit_zero uninit.c
printf "  -ftrivial-auto-var-init=zero：   "; ./uninit_zero
echo "  gcc 的 pattern 是 0xFE（不是 MSVC 的 0xCC，0xCCCC 在 GBK 里正好是"烫"）"

# ---------------------------------------------------------------- 4
hdr "4. 栈的大小与"爆栈""
echo "\$ ulimit -s"; ulimit -s
echo "\$ getconf PTHREAD_STACK_MIN"; getconf PTHREAD_STACK_MIN
cat > stacksize.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <pthread.h>
static void *th(void *a) {
    pthread_attr_t at; size_t sz = 0;
    (void)a;
    pthread_getattr_np(pthread_self(), &at);
    pthread_attr_getstacksize(&at, &sz);
    printf("  线程默认栈大小 = %zu 字节 (%zu MB)\n", sz, sz / 1048576);
    pthread_attr_destroy(&at);
    return NULL;
}
int main(void) {
    pthread_t t;
    char probe;
    printf("  主线程栈上的局部变量地址 = %p\n", (void *)&probe);
    pthread_create(&t, NULL, th, NULL);
    pthread_join(t, NULL);
    return 0;
}
EOF
run gcc -O0 -o stacksize stacksize.c -lpthread
./stacksize
cat > deep.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <signal.h>
#include <string.h>
#include <unistd.h>
static unsigned long n;
static void on_segv(int sig, siginfo_t *si, void *uc) {
    (void)uc;
    const char *msg = "\n";
    (void)msg;
    dprintf(2, "  捕获信号 %d（%s），栈已撑爆\n", sig, strsignal(sig));
    dprintf(2, "  崩溃时递归深度 = %lu 层\n", n);
    dprintf(2, "  触发的地址     = %p\n", si->si_addr);
    _exit(0);
}
static int recurse(unsigned long k) {
    volatile char pad[512];
    pad[0] = (char)k;
    n = k;
    return recurse(k + 1) + pad[0];
}
int main(void) {
    static char altbuf[65536];
    stack_t ss;
    ss.ss_sp = altbuf; ss.ss_size = sizeof altbuf; ss.ss_flags = 0;
    sigaltstack(&ss, NULL);
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_sigaction = on_segv;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    sigaction(SIGSEGV, &sa, NULL);
    printf("  开始无限递归...\n"); fflush(stdout);
    recurse(1);
    return 0;
}
EOF
run gcc -O0 -o deep deep.c
echo "\$ (ulimit -s 8192; ./deep)   # 默认 8MB"
(ulimit -s 8192; ./deep) 2>&1 | sed 's/^/  /'
echo "\$ (ulimit -s 1024; ./deep)   # 栈上限压到 1MB"
(ulimit -s 1024; ./deep) 2>&1 | sed 's/^/  /'

# ---------------------------------------------------------------- 5
hdr "5. 调用惯例：x86-64 System V 的整数参数全走寄存器"
cat > callconv.c <<'EOF'
extern int callee(int a, int b, int c, int d, int e, int f, int g, int h);
int caller(void) { return callee(1, 2, 3, 4, 5, 6, 7, 8); }
EOF
run gcc -O2 -c callconv.c -o callconv.o
objdump -d --no-show-raw-insn callconv.o | sed -n '/<caller>:/,/^$/p'
echo "  前 6 个整数参数：rdi rsi rdx rcx r8 r9；第 7 个起才入栈（这里 7、8 是 push 进去的）"
cat > callconv2.c <<'EOF'
extern int f(int a, int b, int c, int d, int e, int f2, int g, int h);
int g8(void) { return f(1, 2, 3, 4, 5, 6, 7, 8); }
EOF
run gcc -O0 -fno-omit-frame-pointer -c callconv2.c -o callconv2.o
echo "  调用方 -O0 的视角：前 6 个先写进寄存器，7/8 压栈"
objdump -d --no-show-raw-insn callconv2.o | sed -n '/<g8>:/,/^$/p' | head -18
echo "  被调方 -O0 的视角（对应书里图 10-4 的 rbp+8/rbp+12，这里是 rbp+16/rbp+24）："
cat > callee8.c <<'EOF'
int f(int a, int b, int c, int d, int e, int f2, int g, int h) {
    int s = a + b + c + d + e + f2 + g + h;
    return s;
}
EOF
run gcc -O0 -fno-omit-frame-pointer -c callee8.c -o callee8.o
objdump -d --no-show-raw-insn callee8.o | sed -n '/<f>:/,/^$/p' | head -12
echo "  ……只有第 7、8 个参数才从栈上读（rbp+16 / rbp+24，每槽 8 字节）："
objdump -d --no-show-raw-insn callee8.o | grep -E '0x1[08]\(%rbp\)' | sed 's/^/    /'
echo "--- 名字修饰：书里 cdecl 的 _foo / stdcall 的 _foo@12 在 x86-64 上都不存在 ---"
cat > nm.c <<'EOF'
int foo(int n, float m) { return n + (int)m; }
int __attribute__((stdcall)) bar(int n) { return n; }
int __attribute__((fastcall)) baz(int n) { return n; }
EOF
run gcc -c nm.c -o nm.o 2>&1 | head -8
echo "  目标文件里的符号名（注意没有任何前缀/后缀）："
nm nm.o | sed 's/^/    /'
echo "--- 想用微软那套寄存器约定：__attribute__((ms_abi)) ---"
cat > msabi.c <<'EOF'
int __attribute__((ms_abi)) g(int a, int b, int c, int d, int e);
int call_ms(void) { return g(1, 2, 3, 4, 5); }
EOF
run gcc -O2 -c msabi.c -o msabi.o
objdump -d --no-show-raw-insn msabi.o | sed -n '/<call_ms>:/,/^$/p'
echo "  ms_abi 第 1、2 个参数在 rcx/rdx；System V 是 rdi/rsi"

# ---------------------------------------------------------------- 6
hdr "6. 返回值传递：≤16 字节走 rax[:rdx]，>16 字节走隐藏指针（sret）"
cat > ret.c <<'EOF'
#include <stdio.h>
typedef struct { long a; }        S8;
typedef struct { long a, b; }     S16;
typedef struct { long a, b, c; }  S24;
typedef struct { char buf[128]; } S128;
S8   f8(void)   { S8  s;  s.a = 1;              return s; }
S16  f16(void)  { S16 s;  s.a = 1; s.b = 2;     return s; }
S24  f24(void)  { S24 s;  s.a = 1; s.b = 2; s.c = 3; return s; }
S128 f128(void) { S128 s; s.buf[0] = 7;         return s; }
int main(void) {
    printf("sizeof: S8=%zu S16=%zu S24=%zu S128=%zu\n",
           sizeof(S8), sizeof(S16), sizeof(S24), sizeof(S128));
    S8 a = f8(); S16 b = f16(); S24 c = f24(); S128 d = f128();
    printf("值: %ld %ld %ld %d\n", a.a, b.b, c.c, d.buf[0]);
    return 0;
}
EOF
run gcc -O0 -o ret ret.c
./ret
for f in f8 f16 f24 f128; do
  echo "--- $f ---"
  objdump -d --no-show-raw-insn ret | sed -n "/<$f>:/,/^$/p" | head -12
done
echo "--- 调用点：f24 与 f128 的隐藏参数都藏在 rdi 里 ---"
objdump -d --no-show-raw-insn ret | sed -n '/<main>:/,/^$/p' | grep -B3 -A1 -E 'call.*<(f24|f128)>' | sed 's/^/    /'

# ---------------------------------------------------------------- 7
hdr "7. 堆：brk 还是 mmap —— glibc 的两条路"
cat > heap1.c <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <malloc.h>
int main(void) {
    void *p1 = malloc(1000);
    printf("malloc(1000)  -> %p\n", p1);
    void *p2 = malloc(200 * 1024);
    printf("malloc(200K)  -> %p\n", p2);
    void *p3 = malloc(1024 * 1024);
    printf("malloc(1M)    -> %p\n", p3);
    printf("malloc_usable_size: p1=%zu p2=%zu p3=%zu\n",
           malloc_usable_size(p1), malloc_usable_size(p2), malloc_usable_size(p3));
    free(p1); free(p2); free(p3);
    return 0;
}
EOF
run gcc -O0 -o heap1 heap1.c
echo "\$ strace -e trace=brk,mmap ./heap1"
strace -e trace=brk,mmap ./heap1 2>&1 | grep -E 'brk|mmap\(NULL, [0-9]+, PROT_READ\|PROT_WRITE' | sed 's/^/    /'
echo "  读法：brk(0x...) 是堆顶移动；mmap 出匿名可读写的块（208896 / 1052672）才是大块分配"

# ---------------------------------------------------------------- 8
hdr "8. MMAP_THRESHOLD 是可变的：一次 free 就能把它顶上去"
cat > thresh.c <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <malloc.h>
static void probe(const char *tag, size_t n) {
    size_t before = mallinfo2().hblkhd;
    void *p = malloc(n);
    size_t after = mallinfo2().hblkhd;
    printf("  %-32s malloc(%-7zu) = %p  hblkhd %+7ld  %s\n",
           tag, n, p, (long)(after - before),
           after > before ? "→ mmap" : "→ brk 堆");
    free(p);
}
int main(void) {
    probe("默认阈值(128KB)之下", 64 * 1024);
    probe("默认阈值(128KB)之上", 1024 * 1024);
    probe("刚 free 过 1MB，再来 512KB", 512 * 1024);
    mallopt(M_MMAP_THRESHOLD, 64 * 1024);
    probe("mallopt 压回 64KB 后 700KB", 700 * 1024);
    return 0;
}
EOF
run gcc -O0 -o thresh thresh.c
./thresh
echo "  规则：free 一个 mmap 块会把阈值抬到该块大小（64 位上界 32MB）；"
echo "        抬上去后同类请求改走 brk，省掉 mmap/munmap；mallopt 可以钉死它。"
echo "\$ strace -e trace=brk ./thresh"
strace -e trace=brk ./thresh 2>&1 | grep brk | sed 's/^/    /'
echo "--- mallinfo2：brk 区(arena) 与 mmap 区(hblkhd) 分开统计 ---"
cat > mi.c <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <malloc.h>
static void show(const char *t) {
    struct mallinfo2 m = mallinfo2();
    printf("  %-10s arena=%zu  hblkhd=%zu  uordblks=%zu\n", t, m.arena, m.hblkhd, m.uordblks);
}
int main(void) {
    void *p, *q;
    show("起始");
    p = malloc(1000);  show("+1KB");
    q = malloc(1024 * 1024); show("+1MB");
    free(p); free(q);
    return 0;
}
EOF
run gcc -O0 -o mi mi.c
./mi

# ---------------------------------------------------------------- 9
hdr "9. 一个 chunk 长什么样：tcache + size|flags"
cat > chunk.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <malloc.h>

static void dump(const char *tag, unsigned char *base, size_t n) {
    printf("%s\n", tag);
    for (size_t i = 0; i < n; i += 16) {
        printf("    %p  ", base + i);
        for (size_t j = 0; j < 16 && i + j < n; j++) printf("%02x ", base[i + j]);
        printf("\n");
    }
}

int main(void) {
    unsigned char *p = malloc(0x100);
    printf("malloc(0x100) = %p, malloc_usable_size = %zu\n", p, malloc_usable_size(p));
    dump("  chunk 头（p-16 起 32 字节：前 8 字节 prev_size，后 8 字节 size|flags）",
         p - 16, 32);
    unsigned long sz = *(unsigned long *)(p - 8);
    printf("  size 字段 = %#lx → chunk 大小 = %lu，低 3 位 flags = %#lx（PREV_INUSE）\n",
           sz, sz & ~7UL, sz & 7UL);
    memset(p, 'A', 0x100);
    free(p);
    dump("  free 之后（tcache 把 fd/key 写进了用户区前 16 字节）", p - 16, 32);
    unsigned char *q = malloc(0x100);
    printf("  再 malloc(0x100) = %p  %s\n", q,
           q == p ? "（tcache 命中，拿回同一块）" : "（另一块）");
    free(q);
    return 0;
}
EOF
run gcc -O0 -o chunk chunk.c
./chunk

# ---------------------------------------------------------------- 10
hdr "10. 到底能 malloc 多大？"
echo "\$ cat /proc/sys/vm/overcommit_memory"; cat /proc/sys/vm/overcommit_memory
cat > maxmalloc.c <<'EOF'
#include <stdio.h>
#include <stdlib.h>
int main(void) {
    unsigned long lo = 1UL << 20, hi = 1UL << 46, best = 0;
    while (lo < hi) {
        void *p = malloc(lo);
        if (p) { best = lo; free(p); lo *= 2; } else break;
    }
    printf("  幂次探测：成功到 %lu 字节 = %.2f GB\n", best, best / 1073741824.0);
    unsigned long a = best, b = lo;
    while (b - a > (1UL << 20)) {
        unsigned long m = a + (b - a) / 2;
        void *p = malloc(m);
        if (p) { a = m; free(p); } else b = m;
    }
    printf("  二分逼近：最大约 %lu 字节 = %.2f GB\n", a, a / 1073741824.0);
    return 0;
}
EOF
run gcc -O2 -o maxmalloc maxmalloc.c
echo "\$ ./maxmalloc   # 默认 overcommit"
./maxmalloc
echo "\$ (ulimit -v 1048576; ./maxmalloc)   # 地址空间限 1GB"
(ulimit -v 1048576; ./maxmalloc) 2>&1 | sed 's/^/  /'
echo "  上限 = min(地址空间限额, 物理内存+swap 的 overcommit 余量)。"
echo "  书上 2.9GB / 1.9GB 是 i386 32 位地址空间的产物，x86-64 上这两个数字不复存在。"

# ---------------------------------------------------------------- 11
hdr "11. 手写 first-fit 空闲链表分配器（对应书里图 10-15 / 10-16）"
cat > mymalloc.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <stdint.h>

#define HEAP_SIZE (1 << 20)
typedef struct hdr {
    size_t size;              /* 整块（含头）字节数 */
    int    is_free;
    struct hdr *next;
} hdr;

static hdr *freelist;

static void init(void) {
    char *heap = mmap(NULL, HEAP_SIZE, PROT_READ | PROT_WRITE,
                      MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    freelist = (hdr *)heap;
    freelist->size = HEAP_SIZE;
    freelist->is_free = 1;
    freelist->next = NULL;
}

static void *my_malloc(size_t n) {
    size_t need = (n + sizeof(hdr) + 15) & ~(size_t)15;   /* 16 字节对齐 */
    for (hdr *p = freelist; p; p = p->next) {
        if (!p->is_free || p->size < need) continue;
        if (p->size - need >= sizeof(hdr) + 16) {          /* 剩余够再切一块 */
            hdr *rest = (hdr *)((char *)p + need);
            rest->size = p->size - need;
            rest->is_free = 1;
            rest->next = p->next;
            p->next = rest;
            p->size = need;
        }
        p->is_free = 0;
        return (char *)p + sizeof(hdr);
    }
    return NULL;
}

static void my_free(void *ptr) {
    if (!ptr) return;
    hdr *p = (hdr *)((char *)ptr - sizeof(hdr));
    p->is_free = 1;
    for (hdr *q = freelist; q; q = q->next)              /* 相邻空闲块合并 */
        while (q->next && q->is_free && q->next->is_free &&
               (char *)q + q->size == (char *)q->next) {
            q->size += q->next->size;
            q->next = q->next->next;
        }
}

static void show(const char *tag) {
    printf("  %-26s ", tag);
    for (hdr *p = freelist; p; p = p->next)
        printf("[%s %zu] ", p->is_free ? "FREE" : "USED", p->size);
    printf("\n");
}

int main(void) {
    init();
    show("初始");
    void *a = my_malloc(100);  printf("  a = malloc(100)  -> %p\n", a);
    void *b = my_malloc(1000); printf("  b = malloc(1000) -> %p\n", b);
    void *c = my_malloc(300);  printf("  c = malloc(300)  -> %p\n", c);
    show("三块之后");
    my_free(b); show("free(b)");
    my_free(a); show("free(a)（与 b 合并）");
    memset(c, 1, 300);
    printf("  c 仍可正常读写 300 字节\n");
    return 0;
}
EOF
run gcc -O0 -o mymalloc mymalloc.c
./mymalloc

# ---------------------------------------------------------------- 12
hdr "12. 位图分配器（对应书里图 10-17）"
cat > bitmap.c <<'EOF'
#include <stdio.h>
#define NBLK   16
#define PERINT 16
static unsigned int bm[NBLK / PERINT];   /* 每块 2 bit：11=头 10=体 00=空闲 */
enum { FREE, HEAD, BODY };

static void setb(int i, int v) {
    int w = i / PERINT, s = (i % PERINT) * 2;
    bm[w] = (bm[w] & ~(3u << s)) | ((unsigned)v << s);
}
static int getb(int i) {
    int w = i / PERINT, s = (i % PERINT) * 2;
    return (bm[w] >> s) & 3u;
}
static void dump(void) {
    printf("  位图 : ");
    for (int i = NBLK - 1; i >= 0; --i)
        printf("%s ", getb(i) == HEAD ? "11" : getb(i) == BODY ? "10" : "00");
    printf("\n  块号 : ");
    for (int i = NBLK - 1; i >= 0; --i) printf("%2d ", i);
    printf("\n");
}
static int balloc(int n) {
    for (int i = 0; i + n <= NBLK; ++i) {
        int ok = 1;
        for (int j = 0; j < n; ++j) if (getb(i + j) != FREE) { ok = 0; break; }
        if (!ok) continue;
        setb(i, HEAD);
        for (int j = 1; j < n; ++j) setb(i + j, BODY);
        return i;
    }
    return -1;
}
int main(void) {
    dump();
    printf("  balloc(3) -> 起始块 %d\n", balloc(3)); dump();
    printf("  balloc(1) -> 起始块 %d\n", balloc(1)); dump();
    printf("  balloc(4) -> 起始块 %d\n", balloc(4)); dump();
    return 0;
}
EOF
run gcc -O0 -o bitmap bitmap.c
./bitmap

# ---------------------------------------------------------------- 13
hdr "13. 再跑一次：ASLR 让本章所有地址都不可复现"
for i in 1 2; do
  echo "--- 第 $i 次运行 showmaps ---"
  ./showmaps 2>/dev/null | sed -n '1p;5p;7p;8p;10p' | sed 's/^/    /'
done
echo "  所以本章记的应当是"布局与方向"，而不是任何具体常量；书里的 0x08048000 只是那个年代的产物。"
echo
echo "================================================================"
echo "## 完"
echo "================================================================"
