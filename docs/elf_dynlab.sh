#!/usr/bin/env bash
# ============================================================================
#  动态链接完整可观察实验 —— ELF 侧（Linux / WSL）
#  对照物：《程序员的自我修养》第 7 章
#
#  用法：  bash elf_dynlab.sh
#  依赖：  gcc、readelf、objdump、ldd（binutils + glibc）
#  产物：  ~/dynelf/
#
#  注：Ubuntu 24.04 起 gcc 默认 -z now（BIND_NOW），要让"懒绑定"可见
#      必须显式加 -Wl,-z,lazy。脚本两条都编，最后对比。
# ============================================================================
set -u

W="$HOME/dynelf"
rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
RP="-Wl,-rpath,'\$ORIGIN'"      # 经 bash -c 再展开，保证 gcc 收到字面量 $ORIGIN

hr()  { printf '\n\n================ %s ================\n' "$*"; }
run() { printf '\n$ %s\n' "$*"; bash -c "$*"; }

# ---------------------------------------------------------------------------
hr "0. 源码：一个库 + 一个主程序 + 两个探针"
# ---------------------------------------------------------------------------
cat > mathx.c <<'EOF'
int g_scale = 3;

int  scale(int x)     { return x * g_scale; }
void set_scale(int v) { g_scale = v; }
EOF

cat > main.c <<'EOF'
#include <stdio.h>

extern int  g_scale;
extern int  scale(int);
extern void set_scale(int v);

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);   /* 关缓冲，才能和 LD_DEBUG 输出按时间交错 */
    printf("[1] 即将第一次调用 scale()\n");
    printf("    scale(7) = %d\n", scale(7));
    printf("[2] 第一次调用结束\n");
    set_scale(10);
    printf("[3] set_scale(10) 之后 scale(7) = %d\n", scale(7));
    printf("[4] g_scale = %d\n", g_scale);
    return 0;
}
EOF

# 探针 A：同一个变量三种问法 + 模块装载地址
cat > probe.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <dlfcn.h>

extern int g_scale;
extern int scale(int);

/* 直接读编译器为 g_scale 生成的 GOT 槽内容（ELF 里等价于"读 IAT"） */
static unsigned long got_g_scale(void)
{
    unsigned long v;
    __asm__ volatile ("movq g_scale@GOTPCREL(%%rip), %0" : "=r" (v));
    return v;
}

static void show_maps(void)
{
    FILE *f = fopen("/proc/self/maps", "r");
    char line[512];
    if (!f) return;
    printf("\n---- /proc/self/maps 里与本实验相关的行 ----\n");
    while (fgets(line, sizeof line, f))
        if (strstr(line, "mathx") || strstr(line, "probe"))
            fputs(line, stdout);
    fclose(f);
}

int main(void)
{
    Dl_info di;

    printf("&g_scale   (代码判定的地址)     = %p\n", (void *)&g_scale);
    printf("GOT[g_scale] 槽里的内容         = %p\n", (void *)got_g_scale());
    printf("dlsym(RTLD_DEFAULT,\"g_scale\")  = %p\n", dlsym(RTLD_DEFAULT, "g_scale"));
    printf("dlsym(RTLD_DEFAULT,\"scale\")    = %p\n", dlsym(RTLD_DEFAULT, "scale"));

    if (dladdr((void *)scale, &di))
        printf("dladdr(scale) → 定义在 %s\n", di.dli_fname);

    printf("调用一次 scale(7) = %d\n", scale(7));
    show_maps();
    return 0;
}
EOF

# 探针 B：把 .rela.plt 里每个槽在"调用前/调用后"的内容打出来
cat > slot.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <link.h>
#include <elf.h>

extern int scale(int);
extern ElfW(Dyn) _DYNAMIC[];

static ElfW(Addr) bias;

static int cb(struct dl_phdr_info *info, size_t sz, void *data)
{
    (void)sz; (void)data;
    if (info->dlpi_name == NULL || info->dlpi_name[0] == '\0') {
        bias = info->dlpi_addr;          /* 主程序自己的装载基址 */
        return 1;
    }
    return 0;
}

/* 运行时 .dynamic 里的指针可能已被 ld.so 加了 bias，也可能没有，两种都兜住 */
static void *fix(ElfW(Addr) a)
{
    if (!a) return NULL;
    return (void *)(a < bias ? a + bias : a);
}

static void dump(const char *tag)
{
    ElfW(Rela) *jmprel = NULL;
    ElfW(Sym)  *symtab = NULL;
    const char *strtab = NULL;
    size_t      pltsz  = 0;
    ElfW(Dyn)  *d;

    for (d = _DYNAMIC; d->d_tag != DT_NULL; d++)
        switch (d->d_tag) {
        case DT_JMPREL:   jmprel = fix(d->d_un.d_ptr);          break;
        case DT_PLTRELSZ: pltsz  = d->d_un.d_val;               break;
        case DT_SYMTAB:   symtab = fix(d->d_un.d_ptr);          break;
        case DT_STRTAB:   strtab = fix(d->d_un.d_ptr);          break;
        }

    if (!jmprel || !symtab || !strtab) { printf("解析 .dynamic 失败\n"); return; }

    printf("\n[%s]\n", tag);
    for (size_t i = 0; i < pltsz / sizeof(ElfW(Rela)); i++) {
        const char *nm   = strtab + symtab[ELF64_R_SYM(jmprel[i].r_info)].st_name;
        void      **slot = fix(jmprel[i].r_offset);
        printf("  %-10s GOT 槽 @%#lx  →  %p\n", nm, (unsigned long)jmprel[i].r_offset, *slot);
    }
}

int main(void)
{
    dl_iterate_phdr(cb, NULL);
    printf("主程序装载基址 (load bias) = %p\n", (void *)bias);

    dump("第一次调用 scale() 之前");
    printf("\n调用 scale(7) = %d\n", scale(7));
    dump("第一次调用 scale() 之后");
    printf("\n再调用 scale(7) = %d（这次不再查表）\n", scale(7));
    return 0;
}
EOF

# 显式运行时链接（7.7 节）
cat > host.c <<'EOF'
#include <stdio.h>
#include <dlfcn.h>

int main(void)
{
    void *h = dlopen("./libmathx.so", RTLD_NOW);
    if (!h) { printf("dlopen 失败: %s\n", dlerror()); return 1; }

    int (*p_scale)(int) = (int (*)(int))dlsym(h, "scale");
    void (*p_set)(int)  = (void (*)(int))dlsym(h, "set_scale");
    if (!p_scale || !p_set) { printf("dlsym 失败: %s\n", dlerror()); return 1; }

    printf("[dlopen] scale(7) = %d\n", p_scale(7));
    p_set(10);
    printf("[dlopen] set_scale(10) 之后 scale(7) = %d\n", p_scale(7));
    dlclose(h);
    return 0;
}
EOF

run "ls -l *.c"

# ---------------------------------------------------------------------------
hr "1. 构建：链接期只对齐'名字'，不对齐'地址'"
# ---------------------------------------------------------------------------
run "gcc -fPIC -shared -O0 -o libmathx.so mathx.c"
printf '\n$ gcc -O0 -o app main.c -L. -lmathx %s -Wl,-z,lazy\n' "$RP"
eval "gcc -O0 -o app main.c -L. -lmathx $RP -Wl,-z,lazy"
printf '\n$ gcc -O0 -o probe probe.c -L. -lmathx %s -Wl,-z,lazy\n' "$RP"
eval "gcc -O0 -o probe probe.c -L. -lmathx $RP -Wl,-z,lazy"
printf '\n$ gcc -O0 -o slot slot.c -L. -lmathx %s -Wl,-z,lazy -ldl\n' "$RP"
eval "gcc -O0 -o slot slot.c -L. -lmathx $RP -Wl,-z,lazy -ldl"
run "gcc -O0 -o host host.c -ldl"

run "file app libmathx.so"
run "ldd ./app"
run "./app"

# ---------------------------------------------------------------------------
hr "2. 链接期：库的'导出表' = .dynsym，程序的'依赖清单' = DT_NEEDED"
# ---------------------------------------------------------------------------
run "readelf --dyn-syms -W ./libmathx.so"
run "readelf --dyn-syms -W ./app"
run "readelf -dW ./app | head -8"

# ---------------------------------------------------------------------------
hr "3. .interp：内核只认这一行，它点出动态链接器的路径"
# ---------------------------------------------------------------------------
run "readelf -x .interp ./app"

# ---------------------------------------------------------------------------
hr "4. 调用点：不是 call 一个地址，而是 call 一张表（PLT）"
# ---------------------------------------------------------------------------
run "objdump -d --no-show-raw-insn --disassemble=main ./app"
run "objdump -d --no-show-raw-insn -j .plt ./app"
run "objdump -d --no-show-raw-insn -j .plt.sec ./app"

# ---------------------------------------------------------------------------
hr "5. 重定位表：装载时要填哪些槽、填成什么"
# ---------------------------------------------------------------------------
run "readelf -rW ./app"
run "readelf -rW ./libmathx.so"

# ---------------------------------------------------------------------------
hr "6. 文件里的 GOT：三个保留槽 + 指回 .plt 的占位值"
# ---------------------------------------------------------------------------
run "readelf -SW ./app | grep -E 'got|plt'"
run "readelf -x .got.plt ./app"
run "readelf -x .got ./app"

# ---------------------------------------------------------------------------
hr "7. GOT 槽在调用前后的变化（ELF 版'读 IAT'）"
# ---------------------------------------------------------------------------
run "./slot"

# ---------------------------------------------------------------------------
hr "8. 运行时探针：同一个变量，三种问法"
# ---------------------------------------------------------------------------
run "./probe"

# ---------------------------------------------------------------------------
hr "9. 懒绑定：第一次调用才解析"
# ---------------------------------------------------------------------------
printf '\n--- 先看本机默认（不加 -z lazy）是什么 ---\n'
run "gcc -O0 -o app_default main.c -L. -lmathx $RP"
run "readelf -dW ./app_default | grep -E 'FLAGS'"
run "readelf -SW ./app_default | grep -E '\.got'"
run "readelf -x .got.plt ./app_default 2>&1 | head -3"

printf '\n--- app（-z lazy）的绑定时机：binding 行应夹在 [1] 和 [2] 之间 ---\n'
run 'LD_DEBUG=bindings ./app 2>&1 | grep -E "^\[|scale|g_scale"'

printf '\n--- 对照：LD_BIND_NOW=1，绑定全部提前到启动阶段 ---\n'
run 'LD_BIND_NOW=1 LD_DEBUG=bindings ./app 2>&1 | grep -E "^\[|scale|g_scale"'

# ---------------------------------------------------------------------------
hr "10. 数据符号的两种处理：COPY 重定位 vs GOT 间接"
# ---------------------------------------------------------------------------
printf '\n【默认】主程序非 PIC 引用库里的变量 → COPY 重定位（变量被复制进可执行文件）\n'
run "readelf -rW ./app | grep -E 'COPY'"
printf '\n【改法】主程序也用 -fPIC -pie → 不再复制，改走 GOT 间接\n'
printf '\n$ gcc -O0 -fPIC -pie -o app_pic main.c -L. -lmathx %s -Wl,-z,lazy\n' "$RP"
eval "gcc -O0 -fPIC -pie -o app_pic main.c -L. -lmathx $RP -Wl,-z,lazy"
run "readelf -rW ./app_pic | grep -E 'g_scale'"
run "objdump -d --no-show-raw-insn --disassemble=main ./app_pic | grep -B1 -A1 g_scale"
run "./app_pic"

# ---------------------------------------------------------------------------
hr "11. 装载过程：库是怎么被找到的（LD_DEBUG=libs）"
# ---------------------------------------------------------------------------
run 'LD_DEBUG=libs ./app 2>&1 | grep -E "find library|trying file|mathx" | head -12'

# ---------------------------------------------------------------------------
hr "12. 显式运行时链接：dlopen / dlsym / dlclose（7.7 节）"
# ---------------------------------------------------------------------------
run "./host"
run "readelf -dW ./host | grep -E 'NEEDED|FLAGS'"

# ---------------------------------------------------------------------------
hr "完"
# ---------------------------------------------------------------------------
printf '\n产物全部在 %s\n' "$W"
