#!/system/bin/sh
# 游龙安全护盾 - 开机早期检查
MODDIR=${0%/*}
STATE=/data/adb/youlong_shield
mkdir -p "$STATE" 2>/dev/null

# 部分管理器安装后会重置文件权限，这里恢复执行位
chmod 0755 "$MODDIR/guard.sh" "$MODDIR"/*.sh "$MODDIR/system/bin/"* "$MODDIR/real/"* "$MODDIR/bin/"* 2>/dev/null
REAL="$MODDIR/real/toybox"
if [ -x "$REAL" ]; then
  "$REAL" rm -rf "$STATE/.mount.lock" "$STATE/.kblock.lock" 2>/dev/null
  "$REAL" rm -f "$STATE/.kblock.done" "$STATE/watchdog.pid" "$STATE/wd-worker.pid" "$STATE/kwatch.pid" 2>/dev/null
else
  rm -rf "$STATE/.mount.lock" "$STATE/.kblock.lock" 2>/dev/null
  rm -f "$STATE/.kblock.done" "$STATE/watchdog.pid" "$STATE/wd-worker.pid" "$STATE/kwatch.pid" 2>/dev/null
fi

if [ -f /system/bin/rm ] && grep -q 'youlong_shield/guard.sh' /system/bin/rm 2>/dev/null; then
  printf '%s shield: overlay 挂载正常\n' "$(date '+%Y-%m-%d %H:%M:%S')" >>"$STATE/shield.log" 2>/dev/null
else
  printf '%s shield: overlay 未检测到，管理器可能未挂载本模块\n' "$(date '+%Y-%m-%d %H:%M:%S')" >>"$STATE/shield.log" 2>/dev/null
fi
