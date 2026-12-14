#!/usr/bin/env bash
# rdma_pd_ah_probe.sh —— 《RDMA杂谈》第 7/8 章（PD / AH）实测脚本
#
# 在 WSL Ubuntu 24.04 里跑（需要 libibverbs-dev）：
#   sudo apt-get install -y --no-install-recommends libibverbs-dev
#   bash rdma_pd_ah_probe.sh > rdma_pd_ah_probe.out.txt 2>&1
#
# 说明：本机没有 HCA（WSL 内核无 RDMA 驱动，rxe 也加不进来），
#       所以脚本只做三件不需要硬件的事：读 ABI、看符号与反汇编、读 man 页契约。

set -u
cd "$(dirname "$0")" || exit 1

echo "### 0. 环境"
. /etc/os-release 2>/dev/null && echo "os      : $PRETTY_NAME"
echo "kernel  : $(uname -r)"
echo "gcc     : $(gcc -dumpfullversion) "
echo "libibverbs: $(pkg-config --modversion libibverbs 2>/dev/null || echo '未安装 pkg-config')"
echo

echo "### 1. 本机是否具备 RDMA 能力"
ls /sys/class/infiniband 2>&1 | head -3
rdma link add rxe0 type rxe netdev eth0 2>&1 | head -3
echo

echo "### 2. ABI 探针"
gcc -O0 -Wall -o /tmp/rdma_pd_ah_probe rdma_pd_ah_probe.c -libverbs || exit 1
/tmp/rdma_pd_ah_probe
echo

echo "### 3. ibv_alloc_pd / ibv_dealloc_pd 的导出符号（双版本 ABI）"
nm -D --defined-only /usr/lib/x86_64-linux-gnu/libibverbs.so.1 \
  | grep -E "ibv_(alloc_pd|dealloc_pd|create_ah|destroy_ah)"
echo

echo "### 4. 反汇编：libibverbs.so.1 里 ibv_alloc_pd 的 provider 分发"
objdump -d --no-show-raw-insn --disassemble=ibv_alloc_pd \
  /usr/lib/x86_64-linux-gnu/libibverbs.so.1 | sed -n '/<ibv_alloc_pd/,/ret/p' | head -30
echo

echo "### 5. 反汇编：ibv_dealloc_pd（尾调用 provider 的 dealloc_pd）"
objdump -d --no-show-raw-insn --disassemble=ibv_dealloc_pd \
  /usr/lib/x86_64-linux-gnu/libibverbs.so.1 | sed -n '/<ibv_dealloc_pd/,/ret/p' | head -30
echo

echo "### 6. 头文件里的原型：谁需要 PD，谁不需要"
grep -nE "^struct ibv_(mr|srq|qp|ah) \*ibv_(reg_mr|reg_mr_iova2|create_srq|create_qp|create_ah)\(" \
  /usr/include/infiniband/verbs.h
grep -nE "^struct ibv_cq \*ibv_create_cq\(" /usr/include/infiniband/verbs.h
echo

echo "### 7. man 页契约（ibv_alloc_pd / ibv_create_ah 的 RETURN VALUE + NOTES）"
man -P cat 3 ibv_alloc_pd 2>/dev/null | col -bx | sed -n '/RETURN VALUE/,/SEE ALSO/p'
man -P cat 3 ibv_create_ah 2>/dev/null | col -bx | sed -n '/NOTES/,/SEE ALSO/p'
