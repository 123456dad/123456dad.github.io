#!/usr/bin/env bash
set -u
mkdir -p /root/pic_pie_demo
cd /root/pic_pie_demo || exit 1
rm -f *.o *.so app1 app2 app3 app_pie app_exec app_pic2pie 2>/dev/null

cat > demo.c <<'EOF'
int counter = 0;
int local   = 7;

int  bump(void)       { return ++counter; }
int  read_local(void) { return local; }
int *addr_local(void) { return &local; }
EOF

cat > main.c <<'EOF'
#include <stdio.h>
extern int bump(void);
extern int read_local(void);
extern int *addr_local(void);
int main(void){
    printf("  bump()       = %d\n", bump());
    printf("  read_local() = %d\n", read_local());
    printf("  addr_local() = %p\n", (void*)addr_local());
    printf("  &main        = %p\n", (void*)main);
    return 0;
}
EOF

echo "########## 第 1 步  编译：同一份 demo.c，三种 -f 选项 ##########"
gcc -c -O1 -fno-pic -o demo_nopic.o demo.c
gcc -c -O1 -fPIE    -o demo_pie.o  demo.c
gcc -c -O1 -fPIC    -o demo_pic.o  demo.c
gcc -c -O1 -fPIE    -o main.o main.c
for f in demo_nopic.o demo_pie.o demo_pic.o; do
  printf "  %-15s %5s 字节\n" "$f" "$(stat -c%s $f)"
done

echo
echo "########## 第 2 步  .o 里的重定位表：谁留下了绝对地址 ##########"
for f in demo_nopic.o demo_pie.o demo_pic.o; do
  echo "--- $f ---"
  readelf -rW "$f" | grep "R_X86_64" | sed 's/^/   /'
done

echo
echo "########## 第 3 步  指令级差异：read_local() 的三种写法 ##########"
for f in demo_nopic.o demo_pie.o demo_pic.o; do
  echo "--- $f 的 read_local() ---"
  objdump -dr --no-show-raw-insn "$f" | awk '/<read_local>:/{p=1} p&&/^$/{p=0} p' | sed 's/^/   /'
done

echo
echo "########## 第 4 步  链接：-pie / -no-pie / -shared 决定产物类型 ##########"
gcc -pie     -o app_pie      demo_pie.o  main.o
gcc -no-pie  -o app_exec     demo_nopic.o main.o
gcc -fPIC -pie -o app_pic2pie demo_pic.o  main.o
gcc -shared -fPIC -o libdemo.so demo_pic.o
for f in app_pie app_exec app_pic2pie libdemo.so; do
  echo "--- $f ---"
  readelf -hW "$f" | grep "Type:" | sed 's/^ *//;s/^/   /'
  fl=$(readelf -dW "$f" | grep "FLAGS_1" | sed 's/.*Flags: *//')
  echo "   FLAGS_1: ${fl:-（无）}"
  printf "   PT_INTERP: "; readelf -lW "$f" | grep -c "INTERP"
done

echo
echo "########## 第 5 步  运行：PIE 每次换地址，非 PIE 永远不变 ##########"
for i in 1 2; do
  echo "--- ./app_pie 第 $i 次 ---"
  ./app_pie
done
for i in 1 2; do
  echo "--- ./app_exec 第 $i 次 ---"
  ./app_exec
done

echo
echo "########## 第 6 步  真正的分歧：符号抢占（gv 同时定义在主程序和库里） ##########"
cat > lib.c <<'EOF'
int gv = 100;                 /* 库里也有一个 gv */
int get_lib(void) { return gv; }
EOF
cat > app.c <<'EOF'
#include <stdio.h>
int gv = 200;                 /* 主程序里也定义 gv */
extern int get_lib(void);
int main(void){
    printf("  app 看到的 gv = %d\n", gv);
    printf("  lib 读到的 gv = %d\n", get_lib());
    return 0;
}
EOF
gcc -fPIC -shared -o libg_pic.so lib.c
gcc -no-pie -o app1 app.c -L. -lg_pic -Wl,-rpath,'$ORIGIN'
gcc -fPIE -shared -o libg_pie.so lib.c
gcc -no-pie -o app2 app.c -L. -lg_pie -Wl,-rpath,'$ORIGIN'
gcc -fPIC -fno-semantic-interposition -shared -o libg_nsi.so lib.c
gcc -no-pie -o app3 app.c -L. -lg_nsi -Wl,-rpath,'$ORIGIN'
echo "--- app1：库用 -fPIC 编译 ---";  ./app1
echo "--- app2：库用 -fPIE 编译 ---";  ./app2
echo "--- app3：库用 -fPIC -fno-semantic-interposition ---"; ./app3

echo
echo "--- 三个库里与 gv 相关的重定位 ---"
for f in libg_pic.so libg_pie.so libg_nsi.so; do
  echo "  [$f]"
  readelf -rW "$f" | grep -i "gv" | sed 's/^/     /' || echo "     （没有针对 gv 的重定位）"
done

echo
echo "########## 第 7 步  代价：-fPIC 编出来的可执行文件多花多少指令 ##########"
for f in app_pie app_pic2pie; do
  echo "--- $f 的 read_local() ---"
  objdump -d --no-show-raw-insn "$f" | awk '/<read_local>:/{p=1} p&&/^$/{p=0} p' | sed 's/^/   /'
done
echo "--- .text 尺寸 ---"
size -A app_pie app_pic2pie 2>/dev/null | grep -E "^\.text" | sed 's/^/   /'

# ===== 第 6 步：符号抢占单独脚本 =====
#!/usr/bin/env bash
set -u
cd /root/pic_pie_demo || exit 1

cat > lib.c <<'EOF'
int gv = 100;                 /* 库里也有一个 gv */
int get_lib(void) { return gv; }
EOF
cat > app.c <<'EOF'
#include <stdio.h>
int gv = 200;                 /* 主程序里也定义 gv */
extern int get_lib(void);
int main(void){
    printf("  app 看到的 gv = %d\n", gv);
    printf("  lib 读到的 gv = %d\n", get_lib());
    return 0;
}
EOF

echo "=== 6.1 用 -fPIE 编共享库，链接器是否接受？ ==="
gcc -fPIE -shared -o libg_pie.so lib.c 2>&1 | sed 's/^/  /'
echo "  产物是否生成: $([ -f libg_pie.so ] && echo 是 || echo 否)"

echo
echo "=== 6.2 三种合法写法（都能生成 .so） ==="
gcc -fPIC -shared -o libg_pic.so  lib.c                       && echo "  libg_pic.so   ok"
gcc -fPIC -Wl,-Bsymbolic -shared -o libg_bsym.so lib.c        && echo "  libg_bsym.so  ok"
gcc -fPIC -shared -o libg_static.so lib.c -Wl,-Bsymbolic-functions && echo "  libg_staticf.so ok"

for pair in "app1:g_pic" "app2:g_bsym"; do
  a=${pair%%:*}; l=${pair##*:}
  gcc -no-pie -o $a app.c -L. -l$l -Wl,-rpath,'$ORIGIN'
done

echo
echo "=== 6.3 运行结果 ==="
echo "--- app1：库普通 -fPIC 链接 ---"; ./app1
echo "--- app2：库 -fPIC + -Bsymbolic 链接 ---"; ./app2

echo
echo "=== 6.4 app1（非 PIE）里的 COPY 重定位：谁抢了 gv ==="
readelf -rW app1 | grep -E "gv|COPY" | sed 's/^/  /'

echo
echo "=== 6.5 两个库访问 gv 的重定位对照 ==="
for f in libg_pic.so libg_bsym.so; do
  echo "  [$f]"; readelf -rW $f | grep -i "gv" | sed 's/^/     /'
done

echo
echo "=== 6.6 两个库里 get_lib 的指令 ==="
for f in libg_pic.so libg_bsym.so; do
  echo "  [$f]"
  objdump -d --no-show-raw-insn $f | awk '/<get_lib>:/{p=1} p&&/^$/{p=0} p' | sed 's/^/     /'
done
