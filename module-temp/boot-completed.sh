#!/system/bin/sh
# 启动完成后补装弹窗并确认守护进程
MODDIR=${0%/*}
exec sh "$MODDIR/start.sh" boot-completed
