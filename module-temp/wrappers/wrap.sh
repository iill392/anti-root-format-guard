#!/system/bin/sh
# 游龙安全护盾·临时Root版 - 统一命令包装器
# YULONG_TEMP_WRAPPER_V1
# 只有 root 工具域（su/ksu/magisk/apatch）的 root 进程进入 guard。
# 普通进程、init 等其他 root 域直接执行原始程序，避免在 Enforcing 下卡住系统命令。
MODDIR=/data/adb/modules/youlong_shield_temp
PUB=/data/local/tmp/youlong_shield_temp
REAL="$PUB/toybox"

app=${0##*/}
[ -n "$app" ] || exit 127

is_guarded() {
  case "$1" in
    rm|rmdir|shred|unlink|truncate|fallocate|dd|mkfs.*|mke2fs|mkswap|wipefs|format|flash|erase|fdisk|parted|sgdisk|gdisk|find|mv|mount|pm|cmd) return 0 ;;
  esac
  return 1
}

# /system/bin/toybox <子命令> ... 或 busybox <子命令> ...
case "$app" in
  toybox|busybox)
    [ "$#" -gt 0 ] || exec "$REAL" "$@"
    sub=$1
    if is_guarded "$sub"; then
      shift
      app=$sub
    else
      exec "$REAL" "$@"
    fi
    ;;
esac

exec_original() {
  if [ -x "$PUB/real/$app" ]; then
    exec "$PUB/real/$app" "$@"
  fi
  exec "$REAL" "$app" "$@"
}

if ! is_guarded "$app"; then
  if [ -x "$PUB/real/$app" ]; then
    exec "$PUB/real/$app" "$@"
  fi
  exec "$REAL" "$app" "$@"
fi

# 用 shell 内建 read 读取 UID/上下文，不依赖尚未接管完成的 toybox。
uid=$(
  while IFS= read -r line; do
    case "$line" in
      Uid:*) set -- $line; printf '%s' "$2"; break ;;
    esac
  done < /proc/self/status 2>/dev/null
)

if [ "$uid" = "0" ]; then
  ctx=
  IFS= read -r ctx < /proc/self/attr/current 2>/dev/null
  case "$ctx" in
    u:r:su:s0*|u:r:ksu:s0*|u:r:magisk:s0*|u:r:apatch:s0*)
      exec "$MODDIR/guard.sh" "$app" "$@"
      ;;
  esac
fi

# 非 root 或非 root 工具域：优先执行同名的原始独立程序。
if [ -x "$PUB/real/$app" ]; then
  exec "$PUB/real/$app" "$@"
fi

# mkfs.ext4 / mkfs.ext2 的公开副本通常是指向已 bind 的 mke2fs 的软链。
case "$app" in
  mkfs.ext4|mkfs.ext2)
    if [ -x "$PUB/real/$app" ]; then
      exec "$PUB/real/$app" "$@"
    fi
    ;;
esac

exec "$REAL" "$app" "$@"
