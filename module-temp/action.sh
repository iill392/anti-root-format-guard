#!/system/bin/sh
# 管理器“操作”按钮 / 手动补激活：su -c sh /data/adb/modules/youlong_shield_temp/action.sh
MODDIR=${0%/*}
sh "$MODDIR/start.sh" action
RC=$?
cat /data/adb/youlong_shield_temp/status.txt 2>/dev/null
exit "$RC"
