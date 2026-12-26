#!/system/bin/sh
# 游龙安全护盾 - 安装脚本（Magisk / KernelSU / APatch 通用）
MODPATH=${MODPATH:-$(cd "${0%/*}" 2>/dev/null && pwd)}
command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$@"; }
command -v set_perm >/dev/null 2>&1 || set_perm() { chown "$1:$2" "$4" 2>/dev/null; chmod "$3" "$4" 2>/dev/null; }

ui_print "- 正在安装 游龙安全护盾"

# 覆盖安装时立刻清掉旧版看门狗残留，避免还没重启就被旧进程继续弹窗。
if command -v pkill >/dev/null 2>&1; then
  for _wn in watchdog.sh wd-worker.sh kernel-watch.sh; do
    pkill -9 -f "/data/adb/modules/youlong_shield/$_wn" 2>/dev/null
    pkill -9 -f "/data/adb/modules/youlong_shield_temp/$_wn" 2>/dev/null
  done
  pkill -9 -f "/data/local/tmp/youlong/toybox sleep" 2>/dev/null
  pkill -9 -f "/data/local/tmp/youlong_shield_temp/toybox sleep" 2>/dev/null
fi
# 保存系统原始程序副本，供拦截器放行安全命令时调用。
# 覆盖安装时 /system/bin 可能仍挂着旧版包装脚本，凡含 youlong_shield 标记的一律不能当原版备份。
mkdir -p "$MODPATH/real"
OLDREAL=/data/adb/modules/youlong_shield/real
OTHERREAL=/data/adb/modules/youlong_shield_temp/real
PUBLIC=/data/local/tmp/youlong_shield_temp/real
LEGACY=/data/local/tmp/youlong
save_real() {
  _name=$1
  _dst="$MODPATH/real/$_name"
  set -- "/system/bin/$_name" "$OLDREAL/$_name" "$OTHERREAL/$_name" "$PUBLIC/$_name" "$LEGACY/$_name"
  case "$_name" in
    pm) set -- "$@" "$PUBLIC/pm" "$LEGACY/real-pm" /data/local/tmp/youlong_pm_real ;;
    cmd) set -- "$@" "$PUBLIC/cmd" "$LEGACY/real-cmd" /data/local/tmp/youlong_cmd_real ;;
  esac
  for _src in "$@"; do
    [ -f "$_src" ] && [ -x "$_src" ] && [ -s "$_src" ] || continue
    if grep -q 'youlong_shield' "$_src" 2>/dev/null; then
      continue
    fi
    if cp -f "$_src" "$_dst" 2>/dev/null; then
      chmod 0755 "$_dst" 2>/dev/null
      return 0
    fi
  done
  return 1
}

save_real toybox || true
save_real busybox || true
for c in pm cmd mkfs.ext4 mkfs.ext2 mkfs.f2fs mkfs.vfat mke2fs mkswap wipefs fdisk parted sgdisk gdisk format flash erase; do
  save_real "$c" || true
done

chmod 0755 "$MODPATH"/*.sh "$MODPATH/system/bin/"* 2>/dev/null
chmod 0755 "$MODPATH/real/"* 2>/dev/null

if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH" 0 0 0755 0644
  set_perm "$MODPATH/guard.sh" 0 0 0755
fi

# 管理器可能重置权限，最后再补一次执行位
chmod 0755 "$MODPATH/guard.sh" "$MODPATH"/*.sh "$MODPATH/system/bin/"* "$MODPATH/real/"* "$MODPATH/bin/"* 2>/dev/null

if [ -n "$KSU" ] || [ -d /data/adb/ksu ]; then
  ui_print "- 检测到 KernelSU，安装兼容模块"
elif [ -d /data/adb/apatch ]; then
  ui_print "- 检测到 APatch，安装兼容模块"
elif [ -n "$MAGISK_VER" ] || [ -d /data/adb/magisk ]; then
  ui_print "- 检测到 Magisk，安装兼容模块"
else
  ui_print "- 按通用模块格式安装"
fi

ui_print "- 重启后生效"
ui_print "- 危险操作将返回: 检测到危险行为，已被游龙安全护盾拦截"
