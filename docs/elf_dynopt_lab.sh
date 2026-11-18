#!/bin/bash
# 动态链接相关编译/链接选项实测 —— 第 7 章 §7.8 配套
# 环境：Ubuntu 24.04 / gcc 13.3 / glibc 2.39 / binutils 2.42
# 运行：bash elf_dynopt_lab.sh > elf_dynopt_lab.out.txt 2>&1

D=~/dynopt
rm -rf $D; mkdir -p $D; cd $D

line() { printf '%s\n' "------------------------------------------------------------------------"; }
sec()  { echo; line; echo "== $* =="; line; }
tsize() { size -A "$1" 2>/dev/null | awk '$1==".text"{print "0x"$2}'; }

# =====================================================================
sec "1. 编译期三个选项：-fno-pic / -fPIE / -fPIC"
# =====================================================================
cat > k.c <<'EOF'
int gv = 100;
int use(void) { return gv; }
int main(void) { return use(); }
EOF

echo "  预定义宏："
for m in -fno-pie -fPIE -fPIC; do
    printf '    %-9s ' "$m"
    echo | gcc $m -dM -E - 2>/dev/null | grep -E '__PIC__ |__PIE__ ' | \
        awk '{printf "%s=%-3s ", $2, $3}'
    echo
done

echo
echo "  gv 的重定位类型与 .text 大小："
for m in -fno-pie -fPIE -fPIC; do
    tag=$(echo $m | tr -cd 'a-zA-Z')
    gcc -O2 $m -c k.c -o k_$tag.o
    rel=$(readelf -rW k_$tag.o | awk '/ gv/ {print $3; exit}')
    [[ -z $rel ]] && rel="（无重定位）"
    printf '    %-9s %-26s .text=%s\n' "$m" "$rel" "$(tsize k_$tag.o)"
done

echo
echo "  同一份 .o 换三种链接方式（看编译期假设能否被兑现）："
printf '    %-9s %-10s %-10s %-10s\n' 编译 "链 .so" "链 PIE" "链 EXEC"
for m in -fno-pie -fPIE -fPIC; do
    tag=$(echo $m | tr -cd 'a-zA-Z')
    printf '    %-9s ' "$m"
    for l in "-shared" "-pie" "-no-pie"; do
        if gcc $l -o t_${tag}$(echo $l | tr -cd 'a-z').out k_$tag.o 2>/dev/null
        then printf '%-10s ' OK; else printf '%-10s ' FAIL; fi
    done
    echo
done
echo "  注：-shared 会因 main 之外还有全局 gv 的 PC32 引用而拒收 -fno-pie/-fPIE 的 .o；"
echo "      -fPIC 是唯一三种产物都能链的（假设最弱）。"

# =====================================================================
sec "2. 链接期产物类型：-pie / -no-pie / -shared / -static / -static-pie"
# =====================================================================
printf 'int main(void){return 0;}\n' > m.c
run2() {
    label="$1"; name="$2"; shift 2
    if gcc "$@" -o "$name" m.c 2>/dev/null; then
        ty=$(readelf -hW $name | awk '/Type:/{print $2}')
        fl=$(readelf -dW $name 2>/dev/null | awk '/FLAGS_1/{for(i=4;i<=NF;i++) printf "%s ", $i}')
        ip=$(readelf -lW $name 2>/dev/null | grep -c INTERP)
        printf '  %-13s Type=%-5s FLAGS_1=%-10s PT_INTERP=%s\n' "$label" "$ty" "${fl:-无}" "$ip"
    else
        printf '  %-13s （此组合不存在）\n' "$label"
    fi
}
run2 "-no-pie"     o_nopie    -no-pie
run2 "（默认）"     o_default
run2 "-pie"        o_pie      -pie
run2 "-static"     o_static   -static
run2 "-static-pie" o_spie     -static-pie

# =====================================================================
sec "3. -z now / -z lazy：BIND_NOW 标志与 GOT 布局"
# =====================================================================
cat > n.c <<'EOF'
#include <stdio.h>
#include <stdint.h>
#include <unistd.h>
extern uint64_t _GLOBAL_OFFSET_TABLE_[];
int main(void){
    printf("    GOT[1]=%016lx  GOT[2]=%016lx\n",
           _GLOBAL_OFFSET_TABLE_[1], _GLOBAL_OFFSET_TABLE_[2]);
    printf("hi\n"); sleep(0);
    return 0;
}
EOF
gcc -O2 -o n_now  -Wl,-z,now  n.c
gcc -O2 -o n_lazy -Wl,-z,lazy n.c

showdyn() {
    echo "  $1:"
    printf '    BIND_NOW   : %s\n' "$(readelf -dW $1 | grep -c BIND_NOW)"
    printf '    FLAGS_1    : %s\n' "$(readelf -dW $1 | awk '/FLAGS_1/{for(i=4;i<=NF;i++) printf "%s ", $i}')"
    gp=$(readelf -SW $1 | grep -o '\.got\.plt' | head -1)
    printf '    .got       : %s\n' "$(size -A $1 | awk '$1==".got"{printf "0x%x", $2}')"
    if [[ -n $gp ]]; then
        printf '    .got.plt   : %s\n' "$(size -A $1 | awk '$1==".got.plt"{printf "0x%x", $2}')"
    else
        printf '    .got.plt   : （不存在，已并进 .got）\n'
    fi
    printf '    GLOB_DAT   : %s 条    JUMP_SLOT: %s 条\n' \
        "$(readelf -rW $1 | grep -c GLOB_DAT)" "$(readelf -rW $1 | grep -c JUMP_SLOT)"
    printf '    跑起来后   : '; ./$1 | grep GOT
}
showdyn n_now
showdyn n_lazy

echo
echo "  LD_BIND_NOW=1 强制立即绑定（程序本身还是懒绑定布局）："
printf '    n_lazy + LD_BIND_NOW=1 : '
LD_BIND_NOW=1 ./n_lazy | grep GOT

# =====================================================================
sec "4. -z relro / -z norelro：GNU_RELRO 段有无与大小"
# =====================================================================
cat > r.c <<'EOF'
#include <stdio.h>
int main(void){ printf("x\n"); return 0; }
EOF
r_one() {
    label="$1"; opt="$2"; name="$3"
    gcc -O2 $opt -o $name r.c 2>/dev/null
    has=$(readelf -lW $name | grep -c GNU_RELRO)
    bn=$(readelf -dW $name | grep -c BIND_NOW)
    if [[ $has -gt 0 ]]; then
        printf '  %-26s GNU_RELRO 有  BIND_NOW=%s\n' "$label" "$bn"
    else
        printf '  %-26s GNU_RELRO 无  BIND_NOW=%s\n' "$label" "$bn"
    fi
}
r_one "-Wl,-z,relro"            "-Wl,-z,relro"          r_relro
r_one "-Wl,-z,norelro"          "-Wl,-z,norelro"        r_norelro
r_one "-Wl,-z,relro,-z,now"     "-Wl,-z,relro,-z,now"   r_full

# =====================================================================
sec "5. -Bsymbolic vs -Bsymbolic-functions：函数绑、数据不绑"
# =====================================================================
cat > libs.c <<'EOF'
int gv = 100;
int fn(int x) { return x + gv; }
int call_fn(int x) { return fn(x); }   /* 内部调自己的 fn */
int read_gv(void) { return gv; }       /* 内部读自己的 gv */
EOF

gcc -O2 -fPIC -shared -o lib_d.so  libs.c
gcc -O2 -fPIC -shared -o lib_b.so  libs.c -Wl,-Bsymbolic
gcc -O2 -fPIC -shared -o lib_bf.so libs.c -Wl,-Bsymbolic-functions

printf '  %-11s %-9s %-11s %-10s\n' 库 ".got.plt" "JUMP_SLOT" "GLOB_DAT"
for f in lib_d lib_b lib_bf; do
    gp=$(size -A $f.so | awk '$1==".got.plt"{printf "0x%x", $2}')
    printf '  %-11s %-9s %-11s %-10s\n' "$f.so" "${gp:-—}" \
        "$(readelf -rW $f.so | grep -c JUMP_SLOT)" "$(readelf -rW $f.so | grep -c GLOB_DAT)"
done

echo
echo "  call_fn（内部调 fn）与 read_gv（内部读 gv）的指令："
for f in lib_d lib_b lib_bf; do
    echo "  --- $f.so ---"
    objdump -d --no-show-raw-insn $f.so | sed -n '/<call_fn>:/,/ret/p' | grep -E "jmp|call" | sed 's/^/    /'
    objdump -d --no-show-raw-insn $f.so | sed -n '/<read_gv>:/,/ret/p' | grep -E "mov|lea" | sed 's/^/    /'
done

echo
echo "  抢占测试（libpre.so 同时提供 fn=999 和 gv=777）："
cat > pre.c <<'EOF'
int gv = 777;
int fn(int x) { return 999; }
EOF
gcc -O2 -fPIC -shared -o libpre.so pre.c
cat > uselib.c <<'EOF'
#include <stdio.h>
int call_fn(int); int read_gv(void);
int main(void){ printf("call_fn(1)=%-4d read_gv()=%d\n", call_fn(1), read_gv()); return 0; }
EOF
for f in lib_d lib_b lib_bf; do
    gcc -O2 -o app_$f uselib.c -L. -l${f#lib} -Wl,-rpath,$D
    printf '    %-9s 正常      : ' "$f"
    ./app_$f
    printf '    %-9s +PRELOAD  : ' "$f"
    LD_PRELOAD=$D/libpre.so ./app_$f
done

# =====================================================================
sec "6. -fvisibility=hidden / -rdynamic：谁能被外面看见"
# =====================================================================
cat > vis.c <<'EOF'
int  plain_var = 1;
int  plain_fn(void) { return plain_var; }
__attribute__((visibility("default"))) int exported_fn(void) { return 2; }
EOF
gcc -O2 -fPIC -fvisibility=hidden -shared -o libvis.so vis.c
echo "  -fvisibility=hidden 后 .dynsym 里的导出："
readelf --dyn-syms -W libvis.so | awk '$4=="FUNC"||$4=="OBJECT"' | sed 's/^/    /'
echo "  （只剩显式标了 default 的；plain_fn/plain_var 变成 LOCAL，外部 dlsym 找不到）"

echo
cat > ex.c <<'EOF'
int helper(void) { return 42; }
int main(void){ return helper() == 42 ? 0 : 1; }
EOF
gcc -O2 -o ex_plain ex.c
gcc -O2 -rdynamic -o ex_rdyn ex.c
for f in ex_plain ex_rdyn; do
    printf '  %-10s .dynsym 里 helper 的条数: %s   .symtab: %s\n' "$f" \
        "$(readelf --dyn-syms -W $f | grep -cw helper)" \
        "$(readelf -sW $f | grep -cw helper)"
done

# =====================================================================
sec "7. -Wl,--as-needed / --no-as-needed：DT_NEEDED 留几个"
# =====================================================================
printf 'int used_fn(void){return 1;}\n'   > la.c
printf 'int unused_fn(void){return 2;}\n' > lb.c
gcc -fPIC -shared -o libla.so la.c
gcc -fPIC -shared -o liblb.so lb.c
cat > ua.c <<'EOF'
int used_fn(void);
int main(void){ return used_fn(); }
EOF
for l in "--as-needed" "--no-as-needed"; do
    name="an_$(echo $l | tr -cd 'a-z')"
    gcc -O2 -Wl,$l -o $name ua.c -L. -lla -llb -Wl,-rpath,$D
    printf '  %-16s DT_NEEDED: ' "$l"
    readelf -dW $name | awk '/NEEDED/{printf "%s ", $5}'; echo
done

# =====================================================================
sec "8. -Wl,--enable-new-dtags / --disable-new-dtags：RUNPATH 还是 RPATH"
# =====================================================================
for l in "--enable-new-dtags" "--disable-new-dtags"; do
    name="dt_$(echo $l | tr -cd 'a-z')"
    gcc -O2 -Wl,$l -Wl,-rpath,/tmp/foo -o $name ua.c -L. -lla 2>/dev/null
    printf '  %-24s ' "$l"
    readelf -dW $name | awk '/RPATH|RUNPATH/{print $2}'
done

# =====================================================================
sec "9. -Wl,-z,defs：库里留未定义符号是否报错"
# =====================================================================
cat > und.c <<'EOF'
int missing_fn(void);
int wrap(void) { return missing_fn() + 1; }
EOF
gcc -O2 -fPIC -c und.c -o und.o
printf '  不带 -z defs : '
if gcc -shared -o libund1.so und.o 2>/dev/null; then echo "链接成功（未定义符号留到装载期）"; else echo "失败"; fi
printf '  带 -z defs   : '
if gcc -shared -Wl,-z,defs -o libund2.so und.o 2>err1.txt; then
    echo "成功"
else
    echo "失败 —— $(grep -o "undefined reference to .missing_fn." err1.txt | head -1)"
fi

# =====================================================================
sec "10. -Wl,-z,nocopyreloc：COPY 变成 GLOB_DAT"
# =====================================================================
printf 'int ext_g = 5;\nint ext_f(void){return ext_g;}\n' > le.c
gcc -O2 -fPIC -shared -o libe.so le.c
cat > ce.c <<'EOF'
#include <stdio.h>
extern int ext_g;
int main(void){ printf("ext_g=%d\n", ext_g); return 0; }
EOF
gcc -O2 -fPIE -c ce.c -o ce_pie.o
gcc -O2 -fPIC -c ce.c -o ce_pic.o
gcc -fPIE -pie -o c_copy   ce_pie.o -L. -le -Wl,-rpath,$D
gcc -fPIC -pie -Wl,-z,nocopyreloc -o c_nocopy ce_pic.o -L. -le -Wl,-rpath,$D
for f in c_copy c_nocopy; do
    echo "  $f:"
    readelf -rW $f | grep -E "COPY|GLOB_DAT" | grep ext_g | sed 's/^/    /'
    objdump -d --no-show-raw-insn $f | sed -n '/<main>:/,/ret/p' | grep -E "ext_g" | sed 's/^/    /'
done
echo "  跑一下确认两者都对："
printf '    c_copy   : '; ./c_copy
printf '    c_nocopy : '; ./c_nocopy

# =====================================================================
sec "11. -Wl,--hash-style=sysv / gnu / both：.hash 与 .gnu.hash"
# =====================================================================
for h in sysv gnu both; do
    gcc -O2 -Wl,--hash-style=$h -o hs_$h m.c 2>/dev/null
    printf '  %-6s 节: %-24s DT: ' "$h" \
        "$(readelf -SW hs_$h | grep -oE '\.gnu\.hash|\.hash' | tr '\n' ' ')"
    readelf -dW hs_$h | awk '/HASH/{printf "%s ", $2}'; echo
done

# =====================================================================
sec "12. 运行期环境变量（实测输出）"
# =====================================================================
echo "  LD_DEBUG=libs 看装载顺序："
LD_DEBUG=libs ./n_lazy 2>&1 >/dev/null | grep -E "calling init|find library" | head -6 | sed 's/^/    /'
echo
echo "  LD_DEBUG=bindings 看符号绑定到谁（拿 lib_d + preload 举例）："
LD_DEBUG=bindings LD_PRELOAD=$D/libpre.so ./app_lib_d 2>&1 | grep -E "\`(fn|gv)'" | head -4 | sed 's/^/    /'
echo
echo "  LD_TRACE_LOADED_OBJECTS=1（ldd 的实体）："
LD_TRACE_LOADED_OBJECTS=1 ./n_lazy 2>/dev/null | sed 's/^/    /'

# =====================================================================
sec "13. 同一份源码，四种产物的关键差异"
# =====================================================================
printf '  %-22s %-6s %-10s %-10s %-12s\n' 链接选项 Type FLAGS_1 JUMP_SLOT "main 地址"
for l in "-no-pie" "" "-pie" "-pie -Wl,-z,now"; do
    name="f_$(echo "$l" | tr -cd 'a-z')"
    [[ -z $l ]] && name=f_default
    gcc -O2 $l -o $name n.c 2>/dev/null || continue
    ty=$(readelf -hW $name | awk '/Type:/{print $2}')
    fl=$(readelf -dW $name | awk '/FLAGS_1/{for(i=4;i<=NF;i++) printf "%s%s", $i, (i<NF?" ":"")}')
    js=$(readelf -rW $name | grep -c JUMP_SLOT)
    ma=$(nm $name | awk '$3=="main"{print "0x"$1}')
    printf '  %-22s %-6s %-10s %-10s %-12s\n' "${l:-（默认）}" "$ty" "${fl:-无}" "$js" "$ma"
done
echo
echo "== 全部完成 =="
