#!/system/bin/sh
# 游龙安全护盾 - 端到端测试（PATH 层 + bind 挂载层）
MOD=/data/adb/modules/youlong_shield
SHIM=/data/local/tmp/shield_path
T=/data/local/tmp/shield_e2e
LOG=/data/adb/youlong_shield/shield.log
MSG='检测到危险行为，已被游龙安全护盾拦截'

rm -rf "$SHIM" "$T"
mkdir -p "$SHIM" "$T/scratch/sub"
cp -a "$MOD/system/bin/." "$SHIM/"
chmod 0755 "$SHIM"/*
echo keep >"$T/scratch/sub/keep.txt"

echo "===== A. PATH 层包装（与模块挂载后的调用链一致） ====="
export PATH="$SHIM:$PATH"
echo "which rm -> $(command -v rm)"
echo "which dd -> $(command -v dd)"
echo
echo "A1. 普通删除放行"
rm -rf "$T/scratch"
echo "rc=$? exists=$([ -e "$T/scratch" ] && echo yes || echo no)"
echo
echo "A2. rm 删除 /data/system 子项"
out=$(rm -rf /data/system/__shield_fake 2>&1); rc=$?
echo "rc=$rc msg=[$out]"
echo
echo "A3. rm 删除 /data/data 子项"
out=$(rm -rf /data/data/__shield_fake 2>&1); rc=$?
echo "rc=$rc msg=[$out]"
echo
echo "A4. rm 通过 .. 穿越删除 /data/system"
out=$(rm -rf /data/../data/system/__shield_fake 2>&1); rc=$?
echo "rc=$rc msg=[$out]"
echo
echo "A5. rm 删除整卡 /sdcard"
out=$(rm -rf /sdcard 2>&1); rc=$?
echo "rc=$rc msg=[$out]"
echo
echo "A6. dd 写块设备"
out=$(dd if=/dev/zero of=/dev/block/__shield_fake bs=1 count=1 2>&1); rc=$?
echo "rc=$rc msg=[$out]"
echo
echo "A7. mkfs.ext4 格式化"
out=$(mkfs.ext4 /dev/block/__shield_fake 2>&1); rc=$?
echo "rc=$rc msg=[$out]"
echo
echo "A8. 安全 dd 放行"
dd if=/dev/zero of="$T/ok.bin" bs=1 count=1 2>/dev/null
echo "rc=$? size=$(stat -c %s "$T/ok.bin" 2>/dev/null)"
echo
echo "A9. 安全 rm 放行"
rm -rf "$T/ok.bin"
echo "rc=$? exists=$([ -e "$T/ok.bin" ] && echo yes || echo no)"
echo
echo "A10. 消息精确匹配"
out=$(rm -rf /data/system/__shield_fake 2>&1)
[ "$out" = "$MSG" ] && echo "MSG OK" || echo "MSG MISMATCH: [$out]"
echo

echo "===== B. bind 挂载层（验证内核级接管真实系统二进制） ====="
BIN=/system/bin/mke2fs
if [ -x "$BIN" ] && [ ! -L "$BIN" ]; then
  cp -f "$BIN" /data/local/tmp/mke2fs.orig
  mount --bind "$MOD/system/bin/mke2fs" "$BIN"
  echo "bind rc=$?"
  echo "head: $(head -1 "$BIN")"
  out=$(mke2fs /dev/block/__shield_fake 2>&1); rc=$?
  echo "B1 mke2fs rc=$rc msg=[$out]"
  umount "$BIN"; echo "umount rc=$?"
  echo "md5 orig=$(md5sum /data/local/tmp/mke2fs.orig | cut -d' ' -f1)"
  echo "md5 now =$(md5sum "$BIN" | cut -d' ' -f1)"
else
  echo "skip: $BIN 不是普通二进制"
fi
echo

echo "===== C. 安装后系统状态 ====="
ls -l /system/bin/rm /system/bin/dd
echo "toybox 可用: $(toybox --version 2>/dev/null)"
echo
echo "===== D. 拦截日志 ====="
tail -n 10 "$LOG"
echo
rm -rf "$SHIM" "$T" /data/local/tmp/shield_path
