#!/system/bin/sh
# 游龙安全护盾 - MuMu 真机形态测试
# 把 /system/bin/toybox 临时 bind 成转发包装，复刻管理器 overlay 之后
# /system/bin/rm、/system/bin/dd 本身变成脚本时的运行形态（$0 保留调用名）。
H=/data/local/tmp/shield_harness
LOG=/data/adb/youlong_shield/shield.log
BUSYBOX=/data/adb/ksu/bin/busybox

restore() {
  if [ -x "$BUSYBOX" ]; then
    "$BUSYBOX" umount /system/bin/toybox 2>/dev/null
  else
    umount /system/bin/toybox 2>/dev/null
  fi
}
trap restore EXIT INT TERM

expect=$(md5sum /system/bin/toybox | cut -d' ' -f1)

rm -rf "$H"
mkdir -p "$H/realbin" "$H/scratch/sub"
echo keep >"$H/scratch/sub/keep.txt"
cp -f /system/bin/toybox "$H/tb.real"
chmod 0755 "$H/tb.real"

for a in $(/system/bin/toybox 2>/dev/null | tr ' ' '\n' | grep -vE '^\[?$|^\]$|^$'); do
  ln -sf "$H/tb.real" "$H/realbin/$a"
done
ln -sf "$H/tb.real" "$H/realbin/toybox"
[ -x "$H/realbin/ls" ] && [ -x "$H/realbin/rm" ] || { echo "REALBIN BUILD FAILED"; exit 1; }

cat >"$H/wrap" <<'EOF'
#!/system/bin/sh
app=${0##*/}
case "$app" in
  rm|rmdir|dd|shred|mkfs.*|mke2fs|mkswap|wipefs|format|flash|erase|fdisk|parted|sgdisk|gdisk)
    exec /data/adb/modules/youlong_shield/guard.sh "$app" "$@" ;;
esac
exec /data/local/tmp/shield_harness/realbin/"${app}" "$@"
EOF
chmod 0755 "$H/wrap"

mount --bind "$H/wrap" /system/bin/toybox || { echo "BIND FAILED"; exit 1; }
echo "bind ok; toybox 头部: $(head -1 /system/bin/toybox)"
if ! ls / >/dev/null 2>&1; then
  echo "SANITY FAILED, restoring"
  restore
  exit 1
fi
echo "sanity ok"
echo

echo "===== 1. 系统命令正常 ====="
ls / >/dev/null && echo "ls ok"
cat /proc/version >/dev/null && echo "cat ok"
head -1 /proc/version >/dev/null && echo "head ok"
echo
echo "===== 2. 普通删除/写文件放行 ====="
rm -rf "$H/scratch"
echo "rm safe rc=$? exists=$([ -e "$H/scratch" ] && echo yes || echo no)"
dd if=/dev/zero of="$H/ok.bin" bs=1 count=1 2>/dev/null
echo "dd safe rc=$? size=$(stat -c %s "$H/ok.bin" 2>/dev/null)"
echo
echo "===== 3. 真实 rm 删危险路径（应拦截） ====="
out=$(rm -rf /data/system/__shield_fake 2>&1); echo "rm /data/system rc=$? msg=[$out]"
out=$(rm -rf /sdcard 2>&1); echo "rm /sdcard rc=$? msg=[$out]"
out=$(rm -rf /data/../data/data/__x 2>&1); echo "rm traversal rc=$? msg=[$out]"
echo
echo "===== 4. 真实 dd 写块设备（应拦截） ====="
out=$(dd if=/dev/zero of=/dev/block/__shield_fake bs=1 count=1 2>&1); echo "dd block rc=$? msg=[$out]"
echo
echo "===== 5. 关键目录未受影响 ====="
ls -d /data/system /data/data >/dev/null && echo "data dirs intact"
echo
echo "===== 6. 拦截日志 ====="
tail -n 6 "$LOG" 2>/dev/null

restore
trap - EXIT INT TERM
echo
echo "===== 7. 还原校验 ====="
ls -l /system/bin/toybox
now=$(md5sum /system/bin/toybox | cut -d' ' -f1)
[ "$expect" = "$now" ] && echo "toybox restored ok" || echo "toybox MISMATCH"
rm -rf "$H"
ls / >/dev/null && echo "system ok"
