#!/system/bin/sh
# 元模块挂载完成后检查接管是否仍然位于最上层
MODDIR=${0%/*}
exec sh "$MODDIR/start.sh" post-mount
