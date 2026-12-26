#!/system/bin/sh
# KernelSU 热安装：swap 到 /data/adb/modules 后立即由 ksud 调用（不用重启）
MODDIR=${0%/*}
exec sh "$MODDIR/start.sh" hot
