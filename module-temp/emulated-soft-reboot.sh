#!/system/bin/sh
# KernelSU 模拟软重启前，先停守护进程并解除本模块自己的 bind
MODDIR=${0%/*}
exec sh "$MODDIR/start.sh" stop
