#!/system/bin/sh
# 游龙安全护盾 - 兜底挂载（管理器 overlay 未生效时使用；Enforcing / Permissive 都可用）
# 仅 root 工具域进入 guard；普通 App/非 root 进程走公开原版程序。
MODDIR=${0%/*}
STATE=/data/adb/youlong_shield
LOG="$STATE/shield.log"
PUB=/data/local/tmp/youlong
REAL="$MODDIR/real/toybox"

log() { printf '%s shield: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG" 2>/dev/null; }
run_real() { if [ -x "$REAL" ]; then "$REAL" "$@"; else "$@"; fi; }

# 同一时间只允许一个实例挂载，避免重复 bind；开机时 post-fs-data.sh 会清掉残留锁
if ! mkdir "$STATE/.mount.lock" 2>/dev/null; then
  exit 0
fi
trap 'run_real rmdir "$STATE/.mount.lock" 2>/dev/null' EXIT INT TERM

# 管理器已把包装脚本挂到 /system/bin/rm 时无需兜底
if [ -f /system/bin/rm ] && grep -q 'youlong_shield/guard.sh' /system/bin/rm 2>/dev/null; then
  exit 0
fi

# 已经是本模块的兜底挂载
if grep -q 'youlong_shield/guard.sh' /system/bin/toybox 2>/dev/null; then
  exit 0
fi

# 没有原始 toybox 副本时绝不接管，避免把系统命令全部弄坏。
# 运行期重新从原始 /system/bin 刷新一次，防止“覆盖安装时把包装脚本当成原版备份”导致递归。
if [ -x /system/bin/toybox ] && ! grep -q 'youlong_shield/guard.sh' /system/bin/toybox 2>/dev/null; then
  cp -f /system/bin/toybox "$MODDIR/real/toybox" 2>/dev/null
  chmod 0755 "$MODDIR/real/toybox" 2>/dev/null
fi
for c in pm cmd mkfs.ext4 mkfs.ext2 mkfs.f2fs mkfs.vfat mke2fs mkswap wipefs fdisk parted sgdisk gdisk format flash erase; do
  p="/system/bin/$c"
  if [ -f "$p" ] && [ ! -L "$p" ] && [ -x "$p" ] && ! grep -q 'youlong_shield/guard.sh' "$p" 2>/dev/null; then
    cp -f "$p" "$MODDIR/real/$c" 2>/dev/null
    chmod 0755 "$MODDIR/real/$c" 2>/dev/null
  fi
done
[ -f "$REAL" ] || { log "缺少原始 toybox 副本，兜底取消"; exit 1; }
chmod 0755 "$REAL" 2>/dev/null
[ -x "$REAL" ] || { log "原始 toybox 不可执行，兜底取消"; exit 1; }
if head -1 "$REAL" 2>/dev/null | grep -q '^#!'; then
  log "原始 toybox 副本异常（是脚本），兜底取消"
  exit 1
fi

# 所有公开原版副本放到非 root 进程可执行、带 system_file 标签的位置。
run_real rm -rf "$PUB" 2>/dev/null
mkdir -p "$PUB/real" || exit 1
chmod 0755 "$PUB" "$PUB/real" 2>/dev/null
chcon u:object_r:system_file:s0 "$PUB" "$PUB/real" 2>/dev/null
cp -f "$REAL" "$PUB/toybox" 2>/dev/null
chmod 0755 "$PUB/toybox" 2>/dev/null
chcon u:object_r:system_file:s0 "$PUB/toybox" 2>/dev/null
[ -x "$PUB/toybox" ] || { log "公开 toybox 副本创建失败，兜底取消"; exit 1; }

for r in "$MODDIR/real/"*; do
  [ -f "$r" ] && [ -x "$r" ] || continue
  b=${r##*/}
  case "$b" in toybox|busybox) continue ;; esac
  cp -f "$r" "$PUB/real/$b" 2>/dev/null
  chmod 0755 "$PUB/real/$b" 2>/dev/null
  chcon u:object_r:system_file:s0 "$PUB/real/$b" 2>/dev/null
done
if [ -f "$PUB/real/mke2fs" ] && [ -x "$PUB/real/mke2fs" ]; then
  for alias in mkfs.ext4 mkfs.ext2; do
    [ -e "$PUB/real/$alias" ] || ln -s mke2fs "$PUB/real/$alias" 2>/dev/null
  done
fi

# 公开的统一包装器：root 工具域进入 guard；普通进程直接执行公开原版。
cat >"$PUB/app-wrap" <<EOF
#!/system/bin/sh
# marker: youlong_shield/guard.sh
MODDIR=$MODDIR
PUB=$PUB
REAL=$PUB/toybox
app=\${0##*/}
[ -n "\$app" ] || exit 127
is_guarded() {
  case "\$1" in
    rm|rmdir|shred|unlink|truncate|fallocate|dd|mkfs.*|mke2fs|mkswap|wipefs|format|flash|erase|fdisk|parted|sgdisk|gdisk|find|mv|mount|pm|cmd) return 0 ;;
  esac
  return 1
}
case "\$app" in
  toybox|busybox)
    [ "\$#" -gt 0 ] || exec "\$REAL" "\$@"
    sub=\$1
    if is_guarded "\$sub"; then shift; app=\$sub; else exec "\$REAL" "\$@"; fi
    ;;
esac
exec_original() {
  if [ -x "\$PUB/real/\$app" ]; then exec "\$PUB/real/\$app" "\$@"; fi
  exec "\$REAL" "\$app" "\$@"
}
if ! is_guarded "\$app"; then exec_original "\$@"; fi
uid=\$(
  while IFS= read -r line; do
    case "\$line" in Uid:*) set -- \$line; printf '%s' "\$2"; break ;; esac
  done < /proc/self/status 2>/dev/null
)
if [ "\$uid" = "0" ]; then
  ctx=
  IFS= read -r ctx < /proc/self/attr/current 2>/dev/null
  case "\$ctx" in
    u:r:su:s0*|u:r:ksu:s0*|u:r:magisk:s0*|u:r:apatch:s0*) exec "\$MODDIR/guard.sh" "\$app" "\$@" ;;
  esac
fi
exec_original "\$@"
EOF
chmod 0755 "$PUB/app-wrap" 2>/dev/null
chcon u:object_r:system_file:s0 "$PUB/app-wrap" 2>/dev/null

# 先接管 toybox（所有指向 toybox 的软链自动一起接管）
if mount --bind "$PUB/app-wrap" /system/bin/toybox 2>/dev/null && /system/bin/ls / >/dev/null 2>&1; then
  log "兜底挂载生效（Enforcing/Permissive 通用，仅 root 工具域进入 guard）"
else
  umount /system/bin/toybox 2>/dev/null
  log "兜底挂载失败，未接管"
  exit 1
fi

# 独立二进制也绑定公开包装器（避免 /data/adb 标签在 Enforcing 下影响普通进程）
for b in pm cmd mke2fs mkswap wipefs fdisk parted sgdisk gdisk format flash erase mkfs.ext4 mkfs.ext2 mkfs.f2fs mkfs.vfat; do
  p="/system/bin/$b"
  [ -f "$p" ] && [ ! -L "$p" ] || continue
  [ -x "$MODDIR/real/$b" ] || continue
  mount --bind "$PUB/app-wrap" "$p" 2>/dev/null && log "已接管 $p" || log "接管失败 $p"
done
exit 0
