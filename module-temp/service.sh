#!/system/bin/sh
# service 阶段：late-load 与软重启都会执行
MODDIR=${0%/*}
exec sh "$MODDIR/start.sh" service
