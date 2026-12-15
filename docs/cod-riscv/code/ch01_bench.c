/* 第 1 章实测：CPU 性能公式三要素在真机上的样子
 *
 * 编译： gcc -O2 -fopenmp -march=native -DN=1024 ch01_bench.c -o ch01_bench
 * 运行： ./ch01_bench
 *
 * 产出三组数据：
 *   A. 挂钟时间 vs CPU 时间（单线程 / OpenMP 2,4,8 线程）
 *   B. 同一 matmul 的不同实现：朴素 / ikj / 缓存分块 / OpenMP 1..16 线程
 *      -> 实证"算法/编译/存储层次/并行"叠加后的复合加速，而非单一 200x
 *   C. 指令类型对 CPI 的影响：add 链 / imul 链 / idiv（运行时变量作除数）
 *      -> 每条循环体指令数相近，TSC ticks/iter 却差一个数量级
 */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <time.h>
#include <omp.h>

#ifndef N
#define N 1024
#endif
#ifndef BS
#define BS 64
#endif

#define BARRIER(x) __asm__ volatile("" : "+r"(x))

static double wall_now(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}
static double cpu_now(void) {
    struct timespec ts;
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}
static uint64_t rdtsc(void) {
    uint32_t lo, hi;
    __asm__ volatile("rdtsc" : "=a"(lo), "=d"(hi));
    return ((uint64_t)hi << 32) | lo;
}

/* ---------- A. 挂钟时间 vs CPU 时间 ---------- */
static volatile double sink;

static double spin_one(long iters) {
    double x = 1.0;
    for (long i = 0; i < iters; i++) {
        x = x * 0.999999 + 0.000001;
        BARRIER(x);
    }
    sink += x;
    return x;
}

static void part_a(void) {
    printf("\n=== A. wall clock time vs CPU time ===\n");
    const long iters = 150000000L;
    double w0 = wall_now(), c0 = cpu_now();
    spin_one(iters);
    double w1 = wall_now() - w0, c1 = cpu_now() - c0;
    printf("1 thread : wall=%.4f s  cpu=%.4f s  cpu/wall=%.2f\n", w1, c1, c1 / w1);

    for (int t = 2; t <= 8; t *= 2) {
        w0 = wall_now(); c0 = cpu_now();
        #pragma omp parallel for schedule(static) num_threads(t)
        for (int k = 0; k < t; k++) spin_one(iters);
        w1 = wall_now() - w0; c1 = cpu_now() - c0;
        printf("%d threads: wall=%.4f s  cpu=%.4f s  cpu/wall=%.2f\n",
               t, w1, c1, c1 / w1);
    }
}

/* ---------- B. matmul：实现层次与并行 ---------- */
static double A[N][N], Bm[N][N], C[N][N];

static void init_mat(void) {
    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) {
            A[i][j] = (i * 7 + j * 13) % 17 * 0.01;
            Bm[i][j] = (i * 3 + j * 11) % 19 * 0.01;
            C[i][j] = 0.0;
        }
}

static double matmul_naive(void) {
    double t0 = wall_now();
    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) {
            double s = 0.0;
            for (int k = 0; k < N; k++) s += A[i][k] * Bm[k][j];
            C[i][j] = s;
        }
    return wall_now() - t0;
}

static double matmul_ikj(void) {
    double t0 = wall_now();
    memset(C, 0, sizeof(C));
    for (int i = 0; i < N; i++)
        for (int k = 0; k < N; k++) {
            double a = A[i][k];
            for (int j = 0; j < N; j++) C[i][j] += a * Bm[k][j];
        }
    return wall_now() - t0;
}

static double matmul_block(void) {
    double t0 = wall_now();
    memset(C, 0, sizeof(C));
    for (int ii = 0; ii < N; ii += BS)
        for (int kk = 0; kk < N; kk += BS)
            for (int jj = 0; jj < N; jj += BS)
                for (int i = ii; i < ii + BS; i++)
                    for (int k = kk; k < kk + BS; k++) {
                        double a = A[i][k];
                        for (int j = jj; j < jj + BS; j++) C[i][j] += a * Bm[k][j];
                    }
    return wall_now() - t0;
}

static double matmul_omp(int threads) {
    double t0 = wall_now();
    memset(C, 0, sizeof(C));
    #pragma omp parallel for schedule(static) num_threads(threads)
    for (int i = 0; i < N; i++)
        for (int k = 0; k < N; k++) {
            double a = A[i][k];
            for (int j = 0; j < N; j++) C[i][j] += a * Bm[k][j];
        }
    return wall_now() - t0;
}

static void part_b(void) {
    double flops = 2.0 * N * N * N;
    printf("\n=== B. matmul %dx%d (GFLOPS = 2*N^3/t/1e9, total %.1f MFLOP) ===\n",
           N, N, flops / 1e6);
    init_mat();
    double t, base;
    t = matmul_naive();
    base = t;
    printf("naive i-j-k (O2)          : %.4f s  %6.2f GFLOPS  checksum=%.3f  speedup=1.00x\n",
           t, flops / t / 1e9, C[N / 2][N / 3]);
    t = matmul_ikj();
    printf("ikj (O2, cache-friendly)  : %.4f s  %6.2f GFLOPS  checksum=%.3f  speedup=%.2fx\n",
           t, flops / t / 1e9, C[N / 2][N / 3], base / t);
    t = matmul_block();
    printf("ikj + blocked BS=%d        : %.4f s  %6.2f GFLOPS  checksum=%.3f  speedup=%.2fx\n",
           BS, t, flops / t / 1e9, C[N / 2][N / 3], base / t);
    for (int th = 1; th <= 16; th *= 2) {
        t = matmul_omp(th);
        printf("ikj + OpenMP %2d threads   : %.4f s  %6.2f GFLOPS  checksum=%.3f  speedup=%.2fx\n",
               th, t, flops / t / 1e9, C[N / 2][N / 3], base / t);
    }
}

/* ---------- C. 指令类型与 CPI ---------- */
__attribute__((noinline)) long loop_add(long n, long x) {
    for (long i = 0; i < n; i++) { x += 1; BARRIER(x); }
    return x;
}
__attribute__((noinline)) long loop_mul(long n, long x) {
    long d = 3;
    __asm__ volatile("" : "+r"(d));   /* 让编译器不知道 d=3，强制生成 imul */
    for (long i = 0; i < n; i++) { x = x * d + 1; BARRIER(x); }
    return x;
}
__attribute__((noinline)) long loop_div(long n, long x) {
    long d = 3;
    __asm__ volatile("" : "+r"(d));   /* 强制生成 64 位 idiv */
    for (long i = 0; i < n; i++) { x = x / d; x += 1; BARRIER(x); }
    return x;
}

static void part_c(void) {
    printf("\n=== C. instruction type vs TSC ticks (n=50,000,000 iters; TSC freq in env info) ===\n");
    const long n = 50000000L;
    long r;
    uint64_t c0, c1;
    double t0, t1;

    c0 = rdtsc(); t0 = wall_now(); r = loop_add(n, 1); c1 = rdtsc(); t1 = wall_now();
    printf("add  chain: %.4f s  %.2f ticks/iter  x=%ld\n", t1 - t0, (double)(c1 - c0) / n, r & 1);

    c0 = rdtsc(); t0 = wall_now(); r = loop_mul(n, 1); c1 = rdtsc(); t1 = wall_now();
    printf("imul chain: %.4f s  %.2f ticks/iter  x=%ld\n", t1 - t0, (double)(c1 - c0) / n, r & 1);

    c0 = rdtsc(); t0 = wall_now(); r = loop_div(n, 1000000); c1 = rdtsc(); t1 = wall_now();
    printf("idiv+add  : %.4f s  %.2f ticks/iter  x=%ld\n", t1 - t0, (double)(c1 - c0) / n, r & 1);
}

int main(void) {
    printf("N=%d BS=%d OMP_max_threads=%d\n", N, BS, omp_get_max_threads());
    part_a();
    part_b();
    part_c();
    return 0;
}
