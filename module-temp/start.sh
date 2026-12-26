#!/system/bin/sh
# 游龙安全护盾·临时Root版 - 生命周期入口
# 由 late-load.sh / post-fs-data.sh / post-mount.sh / service.sh /
# boot-completed.sh / hot-run.sh / action.sh 调用。
PATH=/system/bin:/system/sbin:/system/xbin:/product/bin:/apex/com.android.runtime/bin:/data/adb/ksu/bin:/data/adb/magisk:/data/adb/apatch:$PATH
export PATH

MODDIR=${YULONG_MODDIR:-${0%/*}}
[ -f "$MODDIR/guard.sh" ] || MODDIR=/data/adb/modules/youlong_shield_temp
STATE=/data/adb/youlong_shield_temp
PUB=/data/local/tmp/youlong_shield_temp
STAGE=/dev/.youlong_shield_temp
WRAP="$MODDIR/wrappers/wrap.sh"
LEGACY_MOD=/data/adb/modules/youlong_shield
LEGACY_STATE=/data/adb/youlong_shield
MODE=${1:-ensure}
LOCK="$STATE/.start.lock"
REPAIRED=0

mkdir -p "$STATE" 2>/dev/null
LOG="$STATE/shield.log"

log() { printf '%s shield-temp: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG" 2>/dev/null; }

write_status() {
  printf '%s result=%s mode=%s repaired=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$MODE" "$REPAIRED" >"$STATE/status.txt" 2>/dev/null
}

for _bb in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox /data/adb/apatch/busybox /system/bin/busybox; do
  if [ -x "$_bb" ]; then BB=$_bb; break; fi
done

real_rm() {
  if [ -n "$BB" ]; then
    "$BB" rm "$@" 2>/dev/null
  elif [ -x "$MODDIR/real/toybox" ]; then
    "$MODDIR/real/toybox" rm "$@" 2>/dev/null
  else
    /system/bin/toybox rm "$@" 2>/dev/null
  fi
}

real_rm_rf() {
  real_rm -rf "$1"
}

real_rmdir() {
  if [ -n "$BB" ]; then
    "$BB" rmdir "$@" 2>/dev/null
  elif [ -x "$MODDIR/real/toybox" ]; then
    "$MODDIR/real/toybox" rmdir "$@" 2>/dev/null
  else
    /system/bin/toybox rmdir "$@" 2>/dev/null
  fi
}

real_mount_bind() {
  if [ -n "$BB" ]; then
    "$BB" mount --bind "$1" "$2" 2>/dev/null
  else
    /system/bin/toybox mount --bind "$1" "$2" 2>/dev/null
  fi
}

real_umount() {
  if [ -n "$BB" ]; then
    "$BB" umount "$1" 2>/dev/null
  else
    /system/bin/toybox umount "$1" 2>/dev/null
  fi
}

real_make_private() {
  if [ -n "$BB" ]; then
    "$BB" mount --make-private "$1" 2>/dev/null
  else
    /system/bin/toybox mount --make-private "$1" 2>/dev/null
  fi
}

is_private_mount() {
  while read -r _mi_id _mi_par _mi_dev _mi_root _mi_mnt _mi_rest; do
    if [ "$_mi_mnt" = "$1" ]; then
      case "$_mi_rest" in
        *shared:*) return 1 ;;
        *) return 0 ;;
      esac
    fi
  done < /proc/self/mountinfo
  return 1
}

mount_root_for() {
  _mr=
  while read -r _mi_id _mi_par _mi_dev _mi_root _mi_mnt _mi_rest; do
    [ "$_mi_mnt" = "$1" ] && _mr=$_mi_root
  done < /proc/self/mountinfo
  printf '%s' "$_mr"
}

record_mount() {
  if [ -f "$STATE/mounts.txt" ] && grep -qxF "$1" "$STATE/mounts.txt" 2>/dev/null; then
    return 0
  fi
  printf '%s\n' "$1" >>"$STATE/mounts.txt"
}

bind_record() {
  if real_mount_bind "$1" "$2"; then
    record_mount "$2"
    return 0
  fi
  log "bind 失败: $2"
  return 1
}

prepare_stage() {
  _ps_force=$1
  mkdir -p "$STAGE" 2>/dev/null || return 1
  _ps_root=$(mount_root_for "$STAGE")
  _ps_need=0
  [ "$_ps_force" = 1 ] && _ps_need=1
  if [ -z "$_ps_root" ]; then
    _ps_need=1
  else
    case "$_ps_root" in
      *youlong_shield_temp*) ;;
      *) log "私有挂载暂存点被其他挂载占用: $_ps_root"; return 1 ;;
    esac
  fi
  if [ "$_ps_need" = 0 ] && ! is_private_mount "$STAGE"; then
    _ps_need=1
  fi
  if [ "$_ps_need" = 1 ]; then
    _ps_n=0
    while [ "$_ps_n" -lt 16 ]; do
      _ps_root=$(mount_root_for "$STAGE")
      [ -n "$_ps_root" ] || break
      case "$_ps_root" in
        *youlong_shield_temp*) real_umount "$STAGE" || break ;;
        *) log "无法清理暂存点旧挂载: $_ps_root"; return 1 ;;
      esac
      _ps_n=$((_ps_n + 1))
    done
    # 从非 shared 父挂载点(/dev)挂入，再立刻设为 private，避免 Android shared 子树把后续 bind 递归复制。
    if ! real_mount_bind "$MODDIR" "$STAGE"; then
      log "私有暂存挂载失败: $STAGE"
      return 1
    fi
    if ! real_make_private "$STAGE" || ! is_private_mount "$STAGE"; then
      log "暂存挂载设为 private 失败，已撤销以防挂载扩散"
      real_umount "$STAGE"
      return 1
    fi
  fi
  if [ ! -x "$STAGE/real/toybox" ] || [ ! -f "$STAGE/wrappers/wrap.sh" ]; then
    log "私有暂存视图缺少原始程序或包装器"
    return 1
  fi
  return 0
}

attach_public_file() {
  _src=$1
  _dst=$2
  if [ -L "$_dst" ]; then
    return 1
  fi
  if [ -e "$_dst" ]; then
    [ -f "$_dst" ] || return 1
  else
    : >"$_dst" || return 1
  fi
  chmod 0755 "$_dst" 2>/dev/null
  if bind_record "$_src" "$_dst"; then
    return 0
  fi
  # 极少数不支持文件 bind 的环境：公开副本可读可执行，补 system_file 标签。
  cp -f "$_src" "$_dst" 2>/dev/null || return 1
  chmod 0755 "$_dst" 2>/dev/null
  chcon u:object_r:system_file:s0 "$_dst" 2>/dev/null
  log "文件 bind 不可用，已复制公开原版程序: $_dst"
  return 0
}

prepare_public() {
  _pp_force=$1
  [ -f "$MODDIR/real/toybox" ] && [ -x "$MODDIR/real/toybox" ] && [ -s "$MODDIR/real/toybox" ] || {
    log "缺少可用的 real/toybox，拒绝接管系统命令"
    return 1
  }
  _first=
  IFS= read -r _first <"$MODDIR/real/toybox" 2>/dev/null
  case "$_first" in
    \#\!*) log "real/toybox 是脚本而非原始 ELF，拒绝接管"; return 1 ;;
  esac
  prepare_stage "$_pp_force" || return 1

  mkdir -p "$PUB/real" 2>/dev/null || return 1
  chmod 0755 "$PUB" "$PUB/real" 2>/dev/null
  chcon u:object_r:system_file:s0 "$PUB" "$PUB/real" 2>/dev/null

  attach_public_file "$STAGE/real/toybox" "$PUB/toybox" || {
    log "公开原版 toybox 准备失败"
    return 1
  }
  [ -x "$PUB/toybox" ] && [ -s "$PUB/toybox" ] || return 1

  for _src in "$STAGE/real/"*; do
    [ -f "$_src" ] || continue
    _b=${_src##*/}
    case "$_b" in toybox|busybox) continue ;; esac
    [ -x "$_src" ] || continue
    attach_public_file "$_src" "$PUB/real/$_b" || log "公开原版 $_b 准备失败"
  done

  # 原版 mkfs.ext4/ext2 在系统中是指向 mke2fs 的软链；公开目录也复制这种调用名。
  if [ -f "$PUB/real/mke2fs" ] && [ -x "$PUB/real/mke2fs" ]; then
    for _alias in mkfs.ext4 mkfs.ext2; do
      if [ ! -e "$PUB/real/$_alias" ] && [ ! -L "$PUB/real/$_alias" ]; then
        ln -s mke2fs "$PUB/real/$_alias" 2>/dev/null
      fi
    done
  fi

  chmod 0755 "$WRAP" "$MODDIR"/*.sh 2>/dev/null
  chcon u:object_r:system_file:s0 "$WRAP" 2>/dev/null
  log "公开原版程序已就绪: $PUB"
  return 0
}

need_mount_repair() {
  [ -f /system/bin/toybox ] && [ ! -L /system/bin/toybox ] || return 0
  grep -q 'YULONG_TEMP_WRAPPER_V1' /system/bin/toybox 2>/dev/null || return 0
  [ -x "$PUB/toybox" ] && [ -s "$PUB/toybox" ] || return 0
  [ -s "$PUB/real/cmd" ] || return 0
  [ -s "$PUB/real/pm" ] || return 0
  for _b in pm cmd rm rmdir dd shred unlink truncate fallocate mkfs.ext4 mkfs.ext2 mkfs.f2fs mkfs.vfat mke2fs mkswap wipefs fdisk parted sgdisk gdisk format flash erase find mv mount umount; do
    _p=/system/bin/$_b
    [ -f "$_p" ] && [ ! -L "$_p" ] || continue
    [ "$_p" = /system/bin/toybox ] && continue
    grep -q 'YULONG_TEMP_WRAPPER_V1' "$_p" 2>/dev/null || return 0
  done
  return 1
}

mount_wrappers() {
  [ -f "$STAGE/wrappers/wrap.sh" ] || { log "缺少暂存 wrappers/wrap.sh"; return 1; }
  chmod 0755 "$WRAP" 2>/dev/null
  _wrap_src="$STAGE/wrappers/wrap.sh"

  # 1) 先接管 toybox：Android 的 rm/dd/mount/find 等多是指向它的软链。
  if ! bind_record "$_wrap_src" /system/bin/toybox; then
    return 1
  fi
  if ! /system/bin/ls / >/dev/null 2>&1; then
    log "toybox 包装自检失败，撤销本次 toybox bind"
    real_umount /system/bin/toybox
    return 1
  fi

  # 2) 再接管独立二进制/脚本（旧模块 overlay 若把软链换成了普通文件，这里也会覆盖）。
  for _b in pm cmd rm rmdir dd shred unlink truncate fallocate mkfs.ext4 mkfs.ext2 mkfs.f2fs mkfs.vfat mke2fs mkswap wipefs fdisk parted sgdisk gdisk format flash erase find mv mount umount; do
    _p=/system/bin/$_b
    [ -f "$_p" ] && [ ! -L "$_p" ] || continue
    [ "$_p" = /system/bin/toybox ] && continue
    bind_record "$_wrap_src" "$_p" || log "接管 $_p 失败"
  done

  if ! grep -q 'YULONG_TEMP_WRAPPER_V1' /system/bin/toybox 2>/dev/null; then
    log "toybox 包装标记校验失败"
    return 1
  fi
  return 0
}

ensure_mounts() {
  REPAIRED=0
  if need_mount_repair; then
    force_mounts 0 || return 1
    log "自挂载已启用（不依赖管理器 overlay / post-fs-data）"
  fi
  return 0
}

force_mounts() {
  _fm_force=${1:-0}
  REPAIRED=0
  prepare_public "$_fm_force" || return 1
  mount_wrappers || return 1
  REPAIRED=1
  return 0
}

pid_cmdline() {
  [ -r "/proc/$1/cmdline" ] || return 0
  if [ -n "$BB" ]; then
    "$BB" tr '\0' ' ' <"/proc/$1/cmdline" 2>/dev/null
  else
    cat "/proc/$1/cmdline" 2>/dev/null
  fi
}

pid_matches() {
  _pc=$(pid_cmdline "$1")
  case "$_pc" in
    *"$2"*) return 0 ;;
  esac
  return 1
}

pid_file_matches() {
  [ -f "$1" ] || return 1
  _pf=$(cat "$1" 2>/dev/null)
  case "$_pf" in ''|*[!0-9]*) return 1 ;; esac
  pid_matches "$_pf" "$2"
}

stop_pid_file() {
  [ -f "$1" ] || return 0
  _sp=$(cat "$1" 2>/dev/null)
  real_rm -f "$1" 2>/dev/null
  case "$_sp" in ''|*[!0-9]*) return 0 ;; esac
  if pid_matches "$_sp" "$2"; then
    kill "$_sp" 2>/dev/null
    sleep 0.1
    if pid_matches "$_sp" "$2"; then
      kill -9 "$_sp" 2>/dev/null
    fi
  fi
}

kill_pattern() {
  if [ -n "$BB" ]; then
    "$BB" pkill -9 -f "$1" 2>/dev/null
  elif command -v pkill >/dev/null 2>&1; then
    pkill -9 -f "$1" 2>/dev/null
  fi
}

stop_old_watchers() {
  _sw_state=$1
  _sw_mod=$2
  stop_pid_file "$_sw_state/watchdog.pid" "$_sw_mod/watchdog.sh"
  stop_pid_file "$_sw_state/wd-worker.pid" "$_sw_mod/wd-worker.sh"
  stop_pid_file "$_sw_state/kwatch.pid" "$_sw_mod/kernel-watch.sh"
  # 从旧版 hot 升级时，内存中的旧看门狗不会自己退出，这里只清理旧看门狗相关进程。
  kill_pattern "$_sw_mod/watchdog.sh"
  kill_pattern "$_sw_mod/wd-worker.sh"
  kill_pattern "$_sw_mod/kernel-watch.sh"
  case "$_sw_mod" in
    *youlong_shield_temp) kill_pattern "$PUB/toybox sleep" ;;
    *) kill_pattern "/data/local/tmp/youlong/toybox sleep" ;;
  esac
  real_rm -f "$_sw_state/watchdog.pid" "$_sw_state/wd-worker.pid" "$_sw_state/kwatch.pid" 2>/dev/null
}

stop_runtime() {
  _sr_state=$1
  _sr_mod=$2
  stop_old_watchers "$_sr_state" "$_sr_mod"
  # 清理一次性 kblock 及手工 ensure-mounts 的残留子进程。
  kill_pattern "$_sr_mod/kblock.sh"
  kill_pattern "$_sr_mod/start.sh ensure-mounts"
}

retire_legacy_runtime() {
  if [ -d "$LEGACY_MOD" ] || [ -d "$LEGACY_STATE" ]; then
    stop_runtime "$LEGACY_STATE" "$LEGACY_MOD"
  fi
  if [ -f "$LEGACY_MOD/module.prop" ]; then
    if [ ! -f "$LEGACY_MOD/disable" ]; then
      if : >"$LEGACY_MOD/disable" 2>/dev/null; then
        : >"$STATE/.legacy_disabled_by_temp" 2>/dev/null
        log "已停用旧的永久版模块 youlong_shield（文件保留，未删除）"
      fi
    fi
  fi
}

start_bg() {
  if command -v nohup >/dev/null 2>&1; then
    nohup sh "$1" </dev/null >/dev/null 2>&1 &
  elif command -v setsid >/dev/null 2>&1; then
    setsid sh "$1" </dev/null >/dev/null 2>&1 &
  else
    sh "$1" </dev/null >/dev/null 2>&1 &
  fi
}

start_kblock_once() {
  if [ ! -f "$STATE/.kblock.done" ] && [ ! -d "$STATE/.kblock.lock" ]; then
    start_bg "$MODDIR/kblock.sh"
    log "块设备只读保护已启动（一次性）"
  fi
}

ensure_popup() {
  _app=$MODDIR/app/popup.apk
  [ -f "$_app" ] || return 0
  [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] || return 0
  command -v pm >/dev/null 2>&1 || return 0
  _sum=$(md5sum "$_app" 2>/dev/null | cut -d' ' -f1)
  [ -n "$_sum" ] || return 0
  _mark="$STATE/popup.md5"
  if [ -z "$(pm path com.youlong.shieldpopup 2>/dev/null)" ] || [ "$_sum" != "$(cat "$_mark" 2>/dev/null)" ]; then
    cp -f "$_app" /data/local/tmp/youlong_shield_popup.apk 2>/dev/null
    chmod 0644 /data/local/tmp/youlong_shield_popup.apk 2>/dev/null
    if pm install -r /data/local/tmp/youlong_shield_popup.apk >/dev/null 2>&1; then
      printf '%s' "$_sum" >"$_mark" 2>/dev/null
      log "拦截弹窗 APK 已安装/更新"
    else
      log "拦截弹窗 APK 安装失败（将在 boot-completed/action 时重试）"
    fi
    real_rm -f /data/local/tmp/youlong_shield_popup.apk 2>/dev/null
  fi
  return 0
}

unmount_ours() {
  _targets="$STATE/.unmount_targets"
  : >"$_targets" 2>/dev/null
  # 必须先恢复 /system/bin/toybox，再拆公开原版程序；否则 mksh 里外部 printf/date 会因助手已卸载而失败。
  for _t in /system/bin/toybox /system/bin/pm /system/bin/cmd /system/bin/rm /system/bin/rmdir /system/bin/dd /system/bin/shred /system/bin/unlink /system/bin/truncate /system/bin/fallocate /system/bin/mkfs.ext4 /system/bin/mkfs.ext2 /system/bin/mkfs.f2fs /system/bin/mkfs.vfat /system/bin/mke2fs /system/bin/mkswap /system/bin/wipefs /system/bin/fdisk /system/bin/parted /system/bin/sgdisk /system/bin/gdisk /system/bin/format /system/bin/flash /system/bin/erase /system/bin/find /system/bin/mv /system/bin/mount /system/bin/umount; do
    printf '%s\n' "$_t" >>"$_targets" 2>/dev/null
  done
  [ -f "$STATE/mounts.txt" ] && cat "$STATE/mounts.txt" >>"$_targets" 2>/dev/null
  for _t in "$PUB/toybox" "$PUB"/real/* "$STAGE"; do
    printf '%s\n' "$_t" >>"$_targets" 2>/dev/null
  done
  while IFS= read -r _t; do
    [ -n "$_t" ] || continue
    _n=0
    while [ "$_n" -lt 16 ]; do
      _root=$(mount_root_for "$_t")
      [ -n "$_root" ] || break
      case "$_root" in
        *youlong_shield_temp*|/wrappers/wrap.sh|/real/*)
          real_umount "$_t" || break
          _n=$((_n + 1))
          ;;
        *) break ;;
      esac
    done
  done <"$_targets"
  real_rm -f "$_targets" "$STATE/mounts.txt" 2>/dev/null
}

unmount_legacy() {
  for _t in /system/bin/toybox /system/bin/pm /system/bin/cmd /system/bin/mke2fs /system/bin/sgdisk /system/bin/mkfs.ext4 /system/bin/mkfs.f2fs; do
    _n=0
    while [ "$_n" -lt 8 ]; do
      _root=$(mount_root_for "$_t")
      [ -n "$_root" ] || break
      case "$_root" in
        *youlong_shield*|*youlong_shield_temp*|*/local/tmp/youlong/*)
          real_umount "$_t" || break
          _n=$((_n + 1))
          ;;
        *) break ;;
      esac
    done
  done
  real_rm_rf /data/local/tmp/youlong
}

release_block_locks() {
  [ -n "$BB" ] || return 0
  _rbl_round=0
  while [ "$_rbl_round" -lt 8 ]; do
    _rbl_found=0
    _rbl_targets="$STATE/.roblock_targets"
    : >"$_rbl_targets" 2>/dev/null
    while read -r _mi_id _mi_par _mi_dev _mi_root _mi_mnt _mi_rest; do
      case "$_mi_mnt" in
        /dev/block/*|/dev/disk/*|/dev/mmcblk*|/dev/nvme*|/dev/sd*|/dev/loop*)
          printf '%s\n' "$_mi_mnt" >>"$_rbl_targets" 2>/dev/null
          ;;
      esac
    done < /proc/self/mountinfo
    if [ -s "$_rbl_targets" ]; then
      _rbl_found=1
      while IFS= read -r _rbl_t; do
        "$BB" umount "$_rbl_t" 2>/dev/null
      done <"$_rbl_targets"
    fi
    real_rm -f "$_rbl_targets" 2>/dev/null
    [ "$_rbl_found" = 0 ] && break
    _rbl_round=$((_rbl_round + 1))
  done
}

do_stop() {
  stop_runtime "$STATE" "$MODDIR"
  real_rm_rf "$STATE/.mount.lock" 2>/dev/null
  unmount_ours
  real_rm_rf "$PUB"
  real_rmdir "$STAGE" 2>/dev/null
  log "临时模块运行态已停止，原系统 bind 已解除"
}

sync_boot_session() {
  _bid=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
  [ -n "$_bid" ] || return 0
  _oldbid=$(cat "$STATE/.boot_id" 2>/dev/null)
  if [ "$_bid" != "$_oldbid" ]; then
    # 完整重启后内核里的 bind 已不存在；清掉上一次启动遗留的完成标记。
    real_rm -f "$STATE/.kblock.done" "$STATE/.kblock.lock" "$STATE/.boot_id" 2>/dev/null
    real_rm -f "$STATE/watchdog.pid" "$STATE/wd-worker.pid" "$STATE/kwatch.pid" 2>/dev/null
    printf '%s\n' "$_bid" >"$STATE/.boot_id" 2>/dev/null
  fi
}

acquire_lock() {
  _n=0
  while ! mkdir "$LOCK" 2>/dev/null; do
    _lp=$(cat "$LOCK/pid" 2>/dev/null)
    case "$_lp" in
      ''|*[!0-9]*) ;;
      *)
        if ! kill -0 "$_lp" 2>/dev/null || ! pid_matches "$_lp" "start.sh"; then
          real_rm_rf "$LOCK" 2>/dev/null
          continue
        fi
        ;;
    esac
    _n=$((_n + 1))
    [ "$_n" -ge 100 ] && return 1
    sleep 0.1
  done
  printf '%s' "$$" >"$LOCK/pid" 2>/dev/null
  trap 'real_rm_rf "$LOCK" 2>/dev/null' EXIT INT TERM HUP
  return 0
}

activate_full() {
  log "开始激活 mode=$MODE KSU_LATE_LOAD=${KSU_LATE_LOAD:-0}"
  # 覆盖安装/热升级时清掉旧版看门狗，防止删除脚本后旧进程仍在内存里弹窗。
  stop_old_watchers "$STATE" "$MODDIR"
  sync_boot_session
  retire_legacy_runtime
  case "$MODE" in
    hot|late-load|post-fs-data|action|activate)
      # 覆盖安装时旧包装 inode 仍可能挂在上层，这些阶段必须强制压入新包装。
      force_mounts 1
      _mount_rc=$?
      ;;
    *)
      ensure_mounts
      _mount_rc=$?
      ;;
  esac
  if [ "$_mount_rc" != 0 ]; then
    write_status "FAIL" "mount"
    log "激活失败：命令包装未挂载，保留原系统程序不受影响"
    return 1
  fi
  start_kblock_once
  sh "$MODDIR/kernel-guard.sh" >/dev/null 2>&1
  ensure_popup
  write_status "OK" "active"
  return 0
}

if ! acquire_lock; then
  log "另一个激活实例仍在运行，跳过 mode=$MODE"
  exit 0
fi

case "$MODE" in
  hot|late-load|post-fs-data|service|boot-completed|action|activate)
    activate_full
    exit $?
    ;;
  post-mount)
    if ensure_mounts; then
      write_status "OK" "mounts"
      exit 0
    fi
    write_status "FAIL" "mount"
    exit 1
    ;;
  ensure-mounts|repair-mounts)
    if ensure_mounts; then
      if [ "$REPAIRED" = 1 ]; then
        exit 10
      fi
      exit 0
    fi
    exit 1
    ;;
  stop)
    do_stop
    REPAIRED=0
    write_status "STOPPED" "stopped"
    exit 0
    ;;
  uninstall)
    do_stop
    stop_runtime "$LEGACY_STATE" "$LEGACY_MOD"
    unmount_legacy
    release_block_locks
    if [ -f "$STATE/.legacy_disabled_by_temp" ]; then
      real_rm -f "$LEGACY_MOD/disable" 2>/dev/null
    fi
    real_rm_rf "$STATE"
    exit 0
    ;;
  status)
    [ -f "$STATE/status.txt" ] && cat "$STATE/status.txt"
    exit 0
    ;;
  *)
    log "未知模式: $MODE"
    exit 2
    ;;
esac
