#!/system/bin/sh
# 仅用于 AVD 测试夹具：模拟永久 Root 管理器在开机时完成的工作
# 1) 用 magiskpolicy --live 逐条应用主模块 sepolicy.rule
# 2) 把主模块 system/bin 包装挂到 /system/bin（toybox 符号链接用模拟包装统一接管）
# 3) 运行主模块 post-fs-data.sh / service.sh
MODDIR=/data/adb/modules/youlong_shield
STATE=/data/adb/youlong_shield
LOG=/data/local/tmp/avd_manager_sim.log
: >"$LOG" 2>/dev/null
log() { echo "$*"; echo "$*" >>"$LOG"; }

[ "$(id -u)" = 0 ] || { echo "need root"; exit 1; }
log "env: uid=$(id -u) selinux=$(getenforce) ctx=$(cat /proc/self/attr/current 2>/dev/null | tr -d '\0')"

# 1) SELinux 规则（与主模块 AVD 验证方式一致）
MP=/data/local/tmp/magiskpolicy
RULES="$MODDIR/sepolicy.rule"
ok=0; bad=0
if [ -x "$MP" ] && [ -f "$RULES" ]; then
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    out=$("$MP" --live "$line" 2>&1)
    case "$out" in *Syntax*|*error*|*Error*) bad=$((bad + 1)); log "rule_fail: $line | $out" ;; *) ok=$((ok + 1)) ;; esac
  done <"$RULES"
  log "sepolicy: ok=$ok fail=$bad"
else
  log "sepolicy: missing magiskpolicy or rules"
fi

# 2) 模拟管理器挂载：普通文件直接 bind 模块包装；toybox 符号链接由统一包装分发
[ -x "$MODDIR/real/toybox" ] || { log "missing real/toybox"; exit 1; }
mkdir -p "$STATE" 2>/dev/null
WRAP="$STATE/sim-toybox-wrap"
cat >"$WRAP" <<'EOF'
#!/system/bin/sh
app=${0##*/}
case "$app" in
  rm|rmdir|dd|shred|mkfs.*|mke2fs|mkswap|wipefs|format|flash|erase|fdisk|parted|sgdisk|gdisk|find|mv|unlink|truncate|fallocate|mount|umount|pm|cmd)
    exec /data/adb/modules/youlong_shield/guard.sh "$app" "$@" ;;
  toybox|busybox)
    sub=$1
    case "$sub" in
      rm|rmdir|dd|shred|mkfs.*|mke2fs|mkswap|wipefs|format|flash|erase|fdisk|parted|sgdisk|gdisk|find|mv|unlink|truncate|fallocate|mount|umount)
        shift
        exec /data/adb/modules/youlong_shield/guard.sh "$sub" "$@" ;;
    esac
    exec /data/adb/modules/youlong_shield/real/toybox "$@" ;;
esac
exec /data/adb/modules/youlong_shield/real/toybox "$app" "$@"
EOF
chmod 0755 "$WRAP"

# 先挂普通文件（此时 mount 还是原版 toybox）
for b in mke2fs sgdisk pm cmd; do
  p="/system/bin/$b"
  [ -f "$p" ] && [ ! -L "$p" ] || { log "skip missing/non-regular $p"; continue; }
  mount --bind "$MODDIR/system/bin/$b" "$p" 2>>"$LOG" && log "bound $p" || log "bind failed $p"
done
# 最后挂 toybox 统一包装
mount --bind "$WRAP" /system/bin/toybox 2>>"$LOG" && log "bound /system/bin/toybox (sim wrapper)" || log "bind failed toybox"

# 3) 运行主模块开机脚本
log "run post-fs-data.sh"
sh "$MODDIR/post-fs-data.sh" >>"$LOG" 2>&1
log "run service.sh"
sh "$MODDIR/service.sh" >>"$LOG" 2>&1
log "done"
