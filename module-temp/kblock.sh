#!/system/bin/sh
# 游龙安全护盾·临时Root版 - 内核层块设备只读锁
# 把块设备节点 bind 到自身并 remount 成只读，任何进程写入都会被内核拒绝。
MODDIR=${0%/*}
STATE=/data/adb/youlong_shield_temp
LOG="$STATE/shield.log"
BB=
for _b in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox /data/adb/apatch/busybox /system/bin/busybox; do
  [ -x "$_b" ] && BB=$_b && break
done
k_rmdir() {
  if [ -n "$BB" ]; then "$BB" rmdir "$@" 2>/dev/null; else "$MODDIR/real/toybox" rmdir "$@" 2>/dev/null; fi
}

case "$(uname -m)" in
  aarch64|arm64) HELPER="$MODDIR/bin/roblock" ;;
  x86_64|amd64) HELPER="$MODDIR/bin/roblock-x86_64" ;;
  *) HELPER="" ;;
esac

log() { printf '%s shield: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG" 2>/dev/null; }

is_mounted() {
  while IFS=' ' read -r _ t _; do
    [ "$t" = "$1" ] && return 0
  done < /proc/mounts
  return 1
}

if [ -z "$HELPER" ] || [ ! -x "$HELPER" ]; then
  log "内核层块设备保护未启用：当前架构 $(uname -m) 无可用 roblock"
  exit 1
fi

CHECK=0
[ "$1" = "--check" ] && CHECK=1

# 同一时间只允许一个实例挂载，避免重复 bind
if ! mkdir "$STATE/.kblock.lock" 2>/dev/null; then
  exit 0
fi
trap 'k_rmdir "$STATE/.kblock.lock"' EXIT INT TERM

# 正常模式每次开机只做一遍；看门狗用 --check 增量补齐
if [ "$CHECK" = 0 ] && [ -e "$STATE/.kblock.done" ]; then
  exit 0
fi

n=0
failed=0
for f in $(find /dev/block -type b 2>/dev/null) \
         $(find /dev/disk -type b 2>/dev/null) \
         /dev/mmcblk* /dev/nvme* /dev/sd* /dev/loop*; do
  [ -b "$f" ] || continue
  is_mounted "$f" && continue
  if "$HELPER" "$f" 2>/dev/null; then
    n=$((n + 1))
  else
    failed=$((failed + 1))
  fi
done

if [ "$CHECK" = 1 ]; then
  [ "$n" -gt 0 ] && log "看门狗补齐块设备只读锁（新增 $n 个节点，失败 $failed 个）"
else
  log "内核层块设备只读保护已生效（新增 $n 个节点，失败 $failed 个）"
  [ "$n" -gt 0 ] && touch "$STATE/.kblock.done" 2>/dev/null
fi
k_rmdir "$STATE/.kblock.lock"
