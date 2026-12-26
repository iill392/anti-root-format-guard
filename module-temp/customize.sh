#!/system/bin/sh
# 游龙安全护盾·临时Root版 - 安装脚本（KernelSU / KernelSU-Next 热安装 + 软重启兜底）
MODPATH=${MODPATH:-$(cd "${0%/*}" 2>/dev/null && pwd)}
command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$@"; }
command -v set_perm >/dev/null 2>&1 || set_perm() { chown "$1:$2" "$4" 2>/dev/null; chmod "$3" "$4" 2>/dev/null; }

ui_print "- 正在安装 游龙安全护盾·临时Root版"
ui_print "- module id: youlong_shield_temp（与永久版 youlong_shield 独立）"

# 覆盖安装时立刻清掉旧版看门狗残留，避免热激活前旧进程继续弹窗。
if command -v pkill >/dev/null 2>&1; then
  for _wn in watchdog.sh wd-worker.sh kernel-watch.sh; do
    pkill -9 -f "/data/adb/modules/youlong_shield_temp/$_wn" 2>/dev/null
    pkill -9 -f "/data/adb/modules/youlong_shield/$_wn" 2>/dev/null
  done
  pkill -9 -f "/data/local/tmp/youlong_shield_temp/toybox sleep" 2>/dev/null
  pkill -9 -f "/data/local/tmp/youlong/toybox sleep" 2>/dev/null
fi
mkdir -p "$MODPATH/real" 2>/dev/null
OLD_SELF=/data/adb/modules/youlong_shield_temp
OLD_LEGACY=/data/adb/modules/youlong_shield

# 保存系统原始程序。绝不能被 /system/bin 里旧模块的包装脚本污染。
save_real() {
  _name=$1
  _dst="$MODPATH/real/$_name"
  set -- "/system/bin/$_name" "$OLD_SELF/real/$_name" "$OLD_LEGACY/real/$_name"
  case "$_name" in
    toybox) set -- "$@" /data/local/tmp/youlong/toybox ;;
    pm) set -- "$@" /data/local/tmp/youlong_pm_real /data/local/tmp/youlong/real-pm ;;
    cmd) set -- "$@" /data/local/tmp/youlong_cmd_real /data/local/tmp/youlong/real-cmd ;;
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

save_real toybox || ui_print "! 未找到原始 toybox，激活时会拒绝接管 /system/bin/toybox"
for c in pm cmd mkfs.ext4 mkfs.ext2 mkfs.f2fs mkfs.vfat mke2fs mkswap wipefs fdisk parted sgdisk gdisk format flash erase; do
  save_real "$c" || true
done

# 极少数系统没有可读的原始 pm 脚本，可用等价的两行脚本代替。
if [ ! -s "$MODPATH/real/pm" ] && [ -s "$MODPATH/real/cmd" ]; then
  printf '#!/system/bin/sh\nexec cmd package "$@"\n' >"$MODPATH/real/pm"
  chmod 0755 "$MODPATH/real/pm"
fi

chmod 0755 "$MODPATH"/*.sh "$MODPATH/wrappers/"*.sh "$MODPATH/system/bin/"* "$MODPATH/real/"* "$MODPATH/bin/"* 2>/dev/null

if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH" 0 0 0755 0644
  set_perm "$MODPATH/start.sh" 0 0 0755
fi

# 管理器可能重置权限，最后再补一次执行位。
chmod 0755 "$MODPATH"/*.sh "$MODPATH/wrappers/"*.sh "$MODPATH/system/bin/"* "$MODPATH/real/"* "$MODPATH/bin/"* 2>/dev/null
chcon u:object_r:system_file:s0 "$MODPATH/wrappers/wrap.sh" "$MODPATH/guard.sh" "$MODPATH/start.sh" 2>/dev/null

if [ "$KSU_LATE_LOAD" = "1" ]; then
  ui_print "- 检测到 KernelSU late-load（临时 Root）"
elif [ -n "$KSU" ]; then
  ui_print "- 检测到 KernelSU，按模块流程安装"
elif [ -d /data/adb/apatch ]; then
  ui_print "- 检测到 APatch，按模块流程安装"
elif [ -n "$MAGISK_VER" ] || [ -d /data/adb/magisk ]; then
  ui_print "- 检测到 Magisk，按模块流程安装"
else
  ui_print "- 按通用模块格式安装"
fi

if [ -f "$OLD_LEGACY/module.prop" ]; then
  ui_print "- 检测到旧的永久版 youlong_shield：激活时会停用它以避免双重挂载（文件保留）"
fi

# 新版 KernelSU / KernelSU-Next 在 ksud 安装结束后直接执行该脚本，无需重启。
# 旧版不识别这两个变量时，模块留在 modules_update，软重启后由 post-fs-data.sh 激活。
MODULE_HOT_INSTALL_REQUEST=true
MODULE_HOT_RUN_SCRIPT=hot-run.sh
ui_print "- 新版 KernelSU 会自动热激活；旧版请用管理器“软重启”，不要完整重启"
ui_print "- 安装完成"
