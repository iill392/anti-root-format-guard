#!/system/bin/sh
# 游龙安全护盾·临时Root版 - 卸载时停守护进程、解除本模块及旧版 fallback 的 bind
MODDIR=${0%/*}
if [ -f "$MODDIR/start.sh" ]; then
  exec sh "$MODDIR/start.sh" uninstall
fi
# 模块目录已被提前挪走时按固定路径兜底清理
BB=/data/adb/ksu/bin/busybox
[ -x "$BB" ] || BB=/data/adb/magisk/busybox
[ -x "$BB" ] || BB=/data/adb/apatch/busybox
if [ -x "$BB" ]; then
  "$BB" rm -rf /data/adb/youlong_shield_temp /data/local/tmp/youlong_shield_temp
else
  rm -rf /data/adb/youlong_shield_temp /data/local/tmp/youlong_shield_temp
fi
exit 0
