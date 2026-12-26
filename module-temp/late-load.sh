#!/system/bin/sh
# KernelSU / KernelSU-Next late-load：不依赖 post-fs-data，直接激活
MODDIR=${0%/*}
exec sh "$MODDIR/start.sh" late-load
