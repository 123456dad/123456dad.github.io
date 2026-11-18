#!/usr/bin/env bash
# PIE / 非 PIE 的 vaddr 字段对照实验
set -u
WORK=/root/pie_lab
rm -rf "$WORK"; mkdir -p "$WORK"; cd "$WORK"

cat > t.c <<'EOF'
#include <stdio.h>
int g_inited = 42;
int g_bss;
int main(void) {
    printf("  &main     = %p\n", (void *)main);
    printf("  &g_inited = %p\n", (void *)&g_inited);
    printf("  &g_bss    = %p\n", (void *)&g_bss);
    return 0;
}
EOF

cat > probe.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <link.h>

static int cb(struct dl_phdr_info *info, size_t sz, void *data) {
    printf("dlpi_addr (load_bias) = 0x%012lx   名字=\"%s\"\n",
           (unsigned long)info->dlpi_addr,
           info->dlpi_name[0] ? info->dlpi_name : "(主程序)");
    for (int i = 0; i < info->dlpi_phnum; i++) {
        const ElfW(Phdr) *p = &info->dlpi_phdr[i];
        if (p->p_type != PT_LOAD) continue;
        printf("  PT_LOAD[%d] 文件里 vaddr=0x%08lx  运行时实际=0x%012lx  align=0x%lx\n",
               i, (unsigned long)p->p_vaddr,
               (unsigned long)(info->dlpi_addr + p->p_vaddr),
               (unsigned long)p->p_align);
    }
    return 1;
}
int main(void) { dl_iterate_phdr(cb, NULL); return 0; }
EOF

gcc -fPIE -pie   -o pie   t.c
gcc -no-pie      -o nopie t.c
gcc -fPIE -pie   -o probe probe.c

echo "########## 1. 两个程序的 ELF 类型与入口 ##########"
for f in pie nopie; do
  echo "--- $f ---"
  readelf -hW "$f" | grep -E "Type:|Entry point"
done

echo
echo "########## 2. PIE 的程序头表（注意 VirtAddr 从 0 开始） ##########"
readelf -lW pie | sed -n '/Program Headers:/,/Section to Segment/p' | grep -vE "^$"

echo
echo "########## 3. 非 PIE 的程序头表（VirtAddr 从 0x400000 开始） ##########"
readelf -lW nopie | sed -n '/Program Headers:/,/Section to Segment/p' | grep -vE "^$"

echo
echo "########## 4. 段表里的地址字段 ##########"
for f in pie nopie; do
  echo "--- $f ---"
  readelf -SW "$f" | grep -E "\[\s*[0-9]+\]\s+\.(text|rodata|data|bss)\b"
done

echo
echo "########## 5. 同一份源码，两份文件的 vaddr 差值 ##########"
echo "PIE 的 .text sh_addr   = $(readelf -SW pie   | awk '$3==".text"{print $5}')"
echo "非PIE 的 .text sh_addr = $(readelf -SW nopie | awk '$3==".text"{print $5}')"
echo "入口点差值: $(printf '0x%x' $(( $(readelf -hW nopie | awk '/Entry point/{print $4}') - $(readelf -hW pie | awk '/Entry point/{print $4}') )))"

echo
echo "########## 6. 运行时：PIE 连跑三次，地址每次都不同 ##########"
for i in 1 2 3; do
  echo "第 $i 次:"; ./pie
done

echo
echo "########## 7. 关掉 ASLR 再跑（setarch -R） ##########"
setarch -R ./pie 2>/dev/null || echo "（setarch 不可用，跳过）"

echo
echo "########## 8. dl_iterate_phdr：文件 vaddr + bias = 实际地址 ##########"
echo "--- 跑 PIE 版 ---"; ./probe
echo "--- 跑非 PIE 版 ---"; gcc -no-pie -o probe_nopie probe.c && ./probe_nopie

echo
echo "########## 9. 内核传给动态链接器的真实入口（AT_ENTRY 已含 bias） ##########"
LD_SHOW_AUXV=1 ./pie 2>/dev/null | grep -E "AT_(PHDR|ENTRY|BASE|PHENT)" | head -5

echo
echo "########## 10. /proc/self/maps 里的实际映射 ##########"
python3 - <<'PY'
import subprocess, os
p = subprocess.Popen(["./pie"], stdout=subprocess.PIPE)
out = p.communicate()[0].decode()
addr = out.split("&main")[1].split("=")[1].strip().splitlines()[0]
maps = open(f"/proc/{p.pid if p.poll() is None else ''}/maps").read() if False else ""
print("main 的运行时地址:", addr)
PY
cat > mapsdemo.c <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
int main(void){
    FILE *f = fopen("/proc/self/maps","r");
    char line[512]; int n=0;
    while (fgets(line,sizeof line,f) && n<6) { fputs(line, stdout); n++; }
    return 0;
}
EOF
gcc -fPIE -pie -o mapsdemo mapsdemo.c && ./mapsdemo
