#!/system/bin/sh
# KernelSU 软重启阶段：初始 late-load 不走这里，但 emulated-soft-reboot 会重新触发
MODDIR=${0%/*}
exec sh "$MODDIR/start.sh" post-fs-data
