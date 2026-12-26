#!/system/bin/sh
# 游龙安全护盾·临时Root版 - 拦截核心
# 由 system/bin 下同名包装脚本调用: guard.sh <命令名> [原参数...]
# 命中毁灭级操作时输出固定提示并返回 126，未命中则原样交给系统原始程序执行。
MODDIR=${MODDIR:-/data/adb/modules/youlong_shield_temp}
STATE=${STATE:-/data/adb/youlong_shield_temp}
PUB=${PUB:-/data/local/tmp/youlong_shield_temp}
LOG="$STATE/shield.log"
MSG='检测到危险行为，已被游龙安全护盾拦截'
MSG_PREFIX='游龙安全护盾提醒您: '
# 受保护应用：禁止通过 pm / cmd package 卸载、删除、清除其数据
PROTECTED_PKGS="com.youlong.tool com.youlong.hd"

applet=$1
[ -n "$applet" ] || exit 2
shift
ARGS="$*"

# 拦截命中后终止发起命令的非交互脚本/子 shell，防止 `set +e` 脚本继续执行后续清盘步骤。
# 不杀交互式登录 shell、Root 管理器或系统守护进程；只从父进程链里找最近的非交互 sh。
stop_attacker_script() {
  [ "$(id -u 2>/dev/null)" = "0" ] || return 0
  _sp=$PPID
  _sn=0
  while [ -n "$_sp" ] && [ "$_sp" -gt 1 ] 2>/dev/null && [ "$_sn" -lt 16 ]; do
    _scomm=
    IFS= read -r _scomm <"/proc/$_sp/comm" 2>/dev/null
    _scmd=$(tr '\0' ' ' <"/proc/$_sp/cmdline" 2>/dev/null)
    case "$_scomm" in
      sh|mksh|ash|dash|bash|busybox)
        case "$_scmd" in
          *guard.sh*) : ;;
          *" -c "*|*" -c"|*.sh|*.sh\ *)
            kill -9 "$_sp" 2>/dev/null
            return 0
            ;;
        esac
        ;;
    esac
    _spp=
    while IFS= read -r _sline; do
      case "$_sline" in
        PPid:*) set -- $_sline; _spp=$2; break ;;
      esac
    done <"/proc/$_sp/status" 2>/dev/null
    [ -n "$_spp" ] || break
    _sp=$_spp
    _sn=$((_sn + 1))
  done
  return 0
}

reject() {
  if [ "$(id -u 2>/dev/null)" = 0 ] || [ -w "$STATE" ]; then
    mkdir -p "$STATE" 2>/dev/null
    printf '%s uid=%s pid=%s cmd=%s %s | BLOCKED\n' \
      "$(date '+%Y-%m-%d %H:%M:%S')" "$(id -u 2>/dev/null)" "$$" "$applet" "$ARGS" \
      >>"$LOG" 2>/dev/null
  fi
  notify_popup
  # 命令行彩色提示：前缀 + 文案，12 色轮换，连续触发颜色不同
  mkdir -p "$STATE" 2>/dev/null
  idx=$(cat "$STATE/.color_idx" 2>/dev/null)
  case "$idx" in ''|*[!0-9]*) idx=0 ;; esac
  idx=$(( (idx + 1) % 12 ))
  printf '%s' "$idx" >"$STATE/.color_idx" 2>/dev/null
  case "$idx" in
    0) c=31 ;; 1) c=32 ;; 2) c=33 ;; 3) c=34 ;; 4) c=35 ;; 5) c=36 ;;
    6) c=91 ;; 7) c=92 ;; 8) c=93 ;; 9) c=94 ;; 10) c=95 ;; 11) c=96 ;;
  esac
  esc=$(printf '\033')
  printf '%s[1;%sm%s%s%s[0m\n' "$esc" "$c" "$MSG_PREFIX" "$MSG" "$esc"
  # 先输出终端彩色提示，再终止发起脚本；否则父脚本/终端被结束后提示会丢失。
  stop_attacker_script
  exit 126
}

# 拦截弹窗：root 下拉起弹窗 Activity，2 秒内只弹一次，避免刷屏
notify_popup() {
  [ "$(id -u 2>/dev/null)" = 0 ] || return 0
  command -v am >/dev/null 2>&1 || return 0
  mkdir -p "$STATE" 2>/dev/null
  now=$(date +%s 2>/dev/null)
  case "$now" in ''|*[!0-9]*) return 0 ;; esac
  last=$(cat "$STATE/.popup_ts" 2>/dev/null)
  case "$last" in ''|*[!0-9]*) last=0 ;; esac
  [ $((now - last)) -lt 2 ] && return 0
  printf '%s' "$now" >"$STATE/.popup_ts" 2>/dev/null
  am start -n com.youlong.shieldpopup/.PopupActivity --es msg "$MSG" >/dev/null 2>&1 &
}

# 规范化路径：拼成绝对路径、尽量解析符号链接（/sdcard -> /storage/emulated/0）、
# 去掉 . 和 ..，避免靠拼接绕过黑名单。
canon() {
  p=$1
  case "$p" in
    '') p=$PWD ;;
    /*) ;;
    *) p=$PWD/$p ;;
  esac
  r=$(readlink -f "$p" 2>/dev/null)
  [ -n "$r" ] && p=$r
  p=$(printf '%s' "$p" | sed -e 's#//*#/#g' -e 's#/\./#/#g' -e 's#/\.$#/#')
  while printf '%s' "$p" | grep -q '/[^/][^/]*/\.\./'; do
    p=$(printf '%s' "$p" | sed 's#/[^/][^/]*/\.\./#/#g')
  done
  p=$(printf '%s' "$p" | sed 's#/\.\.$##')
  [ -z "$p" ] && p=/
  [ "$p" != / ] && p=${p%/}
  printf '%s' "$p"
}

# 毁灭级目标清单（整盘/整分区/系统关键目录）
is_protected() {
  case "$1" in
    # 模块自身目录先保护；其余 /data/adb 与 /data/local/tmp 允许 Root 管理器/临时文件维护。
    /data/adb/modules/youlong_shield|/data/adb/modules/youlong_shield/*) return 0 ;;
    /data/adb/modules/youlong_shield_temp|/data/adb/modules/youlong_shield_temp/*) return 0 ;;
    /data/adb/modules_update/youlong_shield_temp|/data/adb/modules_update/youlong_shield_temp/*) return 0 ;;
    /data/adb/youlong_shield|/data/adb/youlong_shield/*) return 0 ;;
    /data/adb/youlong_shield_temp|/data/adb/youlong_shield_temp/*) return 0 ;;
    /data/local/tmp/youlong_shield_temp|/data/local/tmp/youlong_shield_temp/*) return 0 ;;
    /data/adb|/data/adb/*|/data/local/tmp|/data/local/tmp/*) return 1 ;;
    # /data（含 sdcard/media）、/storage、/sdcard、/cache、/metadata 全部后代都按毁灭级处理。
    /data|/data/*|/storage|/storage/*|/sdcard|/sdcard/*|/cache|/cache/*|/metadata|/metadata/*) return 0 ;;
    /system|/system/*|/vendor|/vendor/*|/product|/product/*|/odm|/odm/*|/system_ext|/system_ext/*|/boot|/boot/*) return 0 ;;
    /|/system|/vendor|/product|/odm|/system_ext|/vendor_dlkm|/system_dlkm|/odm_dlkm) return 0 ;;
    /boot|/cache|/metadata|/persist|/efs|/firmware|/apex|/linkerconfig|/mnt) return 0 ;;
    /boot/*|/metadata/*|/persist/*|/efs/*|/firmware/*) return 0 ;;
    /mnt/vendor/persist|/mnt/vendor/efs|/mnt/media_rw) return 0 ;;
    /mnt/vendor/persist/*|/mnt/vendor/efs/*) return 0 ;;
    /data|/data/system|/data/data|/data/app|/data/user|/data/user_de) return 0 ;;
    /data/media|/data/media/0|/data/misc|/data/property|/data/vendor) return 0 ;;
    /sdcard|/storage|/storage/emulated|/storage/emulated/0) return 0 ;;
    /dev/block|/proc|/sys) return 0 ;;
    /dev/block/*|/proc/*|/sys/*) return 0 ;;
    /data/system/*|/data/data/*|/data/user/*|/data/user_de/*|/data/app/*) return 0 ;;
    /data/vendor/*|/data/property/*|/data/apex/*|/data/apexrollback/*|/data/backup/*|/data/ota/*|/data/ota_package/*|/data/gsi/*|/data/gsi_persistent/*) return 0 ;;
    /data/app-staging/*|/data/app-private/*|/data/app-metadata/*|/data/misc/keystore/*|/data/misc/gatekeeper/*|/data/misc/credstore/*|/data/misc/keychain/*) return 0 ;;
    /data/misc/apexdata/*|/data/misc/apexrollback/*|/data/misc/odsign/*|/data/misc/odrefresh/*|/data/misc/installd/*|/data/misc/net/*|/data/misc/bluetooth/*|/data/misc/bluedroid/*) return 0 ;;
    /data/adb/modules/youlong_shield|/data/adb/modules/youlong_shield/*) return 0 ;;
    /data/adb/modules/youlong_shield_temp|/data/adb/modules/youlong_shield_temp/*) return 0 ;;
    /data/adb/modules_update/youlong_shield_temp|/data/adb/modules_update/youlong_shield_temp/*) return 0 ;;
    /data/adb/youlong_shield|/data/adb/youlong_shield/*) return 0 ;;
    /data/adb/youlong_shield_temp|/data/adb/youlong_shield_temp/*) return 0 ;;
    /data/local/tmp/youlong_shield_temp|/data/local/tmp/youlong_shield_temp/*) return 0 ;;
    /dev/.youlong_shield_temp|/dev/.youlong_shield_temp/*) return 0 ;;
    /system/bin|/system/bin/*|/system/app|/system/app/*|/system/priv-app|/system/priv-app/*) return 0 ;;
    /system/framework|/system/framework/*|/system/lib|/system/lib/*|/system/lib64|/system/lib64/*) return 0 ;;
    /system/etc/init|/system/etc/init/*) return 0 ;;
    /vendor/bin|/vendor/bin/*|/vendor/lib|/vendor/lib/*|/vendor/lib64|/vendor/lib64/*) return 0 ;;
  esac
  return 1
}

# 删除类：任一操作数落在毁灭级目标内即拦截
check_rm() {
  for a in "$@"; do
    case "$a" in
      --) continue ;;
      -*) continue ;;
    esac
    is_protected "$(canon "$a")" && return 0
  done
  return 1
}

# dd 写盘：写入块设备或关键分区即拦截
check_dd() {
  for a in "$@"; do
    case "$a" in
      of=*)
        o=$(canon "${a#of=}")
        case "$o" in
          /dev/block/*|/dev/disk/*|/dev/mmcblk*|/dev/sd*|/dev/nvme*|/dev/loop*) return 0 ;;
        esac
        case "$o" in
          /system|/system/*|/vendor|/vendor/*|/product|/product/*|/odm|/odm/*) return 0 ;;
          /boot|/boot/*|/data/system|/data/system/*) return 0 ;;
        esac
        ;;
    esac
  done
  return 1
}

# 格式化/擦除类工具：一律拦截，只有查看帮助/版本时放行
check_fs_tool() {
  for a in "$@"; do
    case "$a" in
      -h|--help|-V|--version) return 1 ;;
    esac
  done
  return 0
}

# 分区工具：查看类参数放行，其余拦截
check_disk_tool() {
  for a in "$@"; do
    case "$a" in
      -l|--list|-h|--help|-V|--version|-p|print) return 1 ;;
    esac
  done
  return 0
}

# find -delete / find -exec 危险命令：路径在关键区域即拦截
check_find() {
  has_delete=0
  has_exec=0
  for a in "$@"; do
    case "$a" in
      -delete) has_delete=1 ;;
      -exec|-execdir) has_exec=1 ;;
    esac
  done
  [ "$has_delete" = 0 ] && [ "$has_exec" = 0 ] && return 1
  for a in "$@"; do
    case "$a" in
      -*) continue ;;
    esac
    if is_protected "$(canon "$a")"; then
      if [ "$has_delete" = 1 ]; then
        return 0
      fi
      for b in "$@"; do
        case "$(basename "$b" 2>/dev/null)" in
          rm|rmdir|dd|shred|mv|unlink|truncate|fallocate|mkfs.*|mke2fs|mkswap|wipefs|fdisk|parted|sgdisk|gdisk) return 0 ;;
        esac
      done
    fi
  done
  return 1
}

# mv：源或目标是关键路径即拦截，防止把系统目录移走或移入
check_mv() {
  for a in "$@"; do
    case "$a" in
      -*) continue ;;
    esac
    is_protected "$(canon "$a")" && return 0
  done
  return 1
}

# mount：只拦“remount 关键路径”，避免重挂载成 rw 绕过只读
check_mount() {
  remount=0
  for a in "$@"; do
    case "$a" in *remount*) remount=1 ;; esac
  done
  [ "$remount" = 1 ] || return 1
  for a in "$@"; do
    case "$a" in
      -*) continue ;;
    esac
    is_protected "$(canon "$a")" && return 0
  done
  return 1
}

# umount：拦块设备节点/关键挂载点，以及 umount -a；不拦模块自己的文件 bind
check_umount() {
  for a in "$@"; do
    case "$a" in
      -a|--all) return 0 ;;
    esac
  done
  for a in "$@"; do
    case "$a" in
      -*) continue ;;
    esac
    c=$(canon "$a")
    [ -b "$c" ] && return 0
    case "$c" in
      /|/system|/vendor|/product|/odm|/data|/cache|/metadata|/persist|/efs|/sdcard|/storage/emulated/0|/dev/block|/dev/disk|/dev/.youlong_shield_temp) return 0 ;;
      /dev/block/*|/dev/disk/*|/dev/mmcblk*|/dev/sd*|/dev/nvme*|/dev/loop*) return 0 ;;
    esac
  done
  return 1
}

# pm / cmd package：拦截对受保护应用包的卸载/删除/清数据
# 默认保护 com.youlong.tool、com.youlong.hd；可在 $STATE/protected_pkgs.txt 每行追加一个包名
check_pkg_remove() {
  has_action=0
  for a in "$@"; do
    case "$a" in
      uninstall|uninstall-system-updates|uninstall-existing|delete|clear) has_action=1 ;;
    esac
  done
  [ "$has_action" = 1 ] || return 1
  for p in $PROTECTED_PKGS $(cat "$STATE/protected_pkgs.txt" 2>/dev/null); do
    for a in "$@"; do
      [ "$a" = "$p" ] && return 0
    done
  done
  return 1
}

selftest() {
  fails=0
  pass() { printf 'PASS  %s\n' "$1"; }
  fail() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }
  st() {
    want=$1 desc=$2 chk=$3
    shift 3
    if "$chk" "$@"; then got=block; else got=allow; fi
    if [ "$got" = "$want" ]; then pass "$desc"; else fail "$desc (want $want got $got)"; fi
  }
  st block "rm -rf /"                         check_rm -rf /
  st block "rm -rf /data"                     check_rm -rf /data
  st block "rm -rf /data/system/users/0"      check_rm -rf /data/system/users/0
  st block "rm -rf /data/data/com.android"    check_rm -rf /data/data/com.android
  st block "rm -rf /sdcard"                   check_rm -rf /sdcard
  st block "rm -rf /storage/emulated/0"       check_rm -rf /storage/emulated/0
  st block "rm -rf /system/framework"         check_rm -rf /system/framework
  st block "rm -rf /system/..//data"          check_rm -rf /system/..//data
  st allow "rm -rf /data/adb/modules"         check_rm -rf /data/adb/modules
  st block "rm -rf /data/adb/modules/youlong_shield" check_rm -rf /data/adb/modules/youlong_shield
  st block "rm -rf /data/adb/modules/youlong_shield_temp" check_rm -rf /data/adb/modules/youlong_shield_temp
  st block "rm -rf /data/local/tmp/youlong_shield_temp/toybox" check_rm -rf /data/local/tmp/youlong_shield_temp/toybox
  st block "rm -rf /dev/.youlong_shield_temp" check_rm -rf /dev/.youlong_shield_temp
  st block "dd of=/dev/block/sda"             check_dd of=/dev/block/sda
  st block "dd of=/dev/block/by-name/userdata" check_dd of=/dev/block/by-name/userdata
  st block "mkfs.ext4 /dev/block/sda1"        check_fs_tool /dev/block/sda1
  st block "mkfs.f2fs /dev/block/sda1"        check_fs_tool /dev/block/sda1
  st block "mke2fs -t ext4 /dev/block/sda1"   check_fs_tool -t ext4 /dev/block/sda1
  st block "wipefs -a /dev/block/sda"         check_fs_tool -a /dev/block/sda
  st block "fdisk /dev/block/sda"             check_disk_tool /dev/block/sda
  st block "parted /dev/block/sda mklabel gpt" check_disk_tool /dev/block/sda mklabel gpt
  st allow "dd of=/data/local/tmp/a.bin"      check_dd of=/data/local/tmp/a.bin
  st allow "mkfs.ext4 --help"                 check_fs_tool --help
  st allow "fdisk -l"                         check_disk_tool -l
  st allow "rm -rf /data/local/tmp/x"         check_rm -rf /data/local/tmp/x
  st allow "rm -rf ./build"                   check_rm -rf ./build
  st block "rm -rf /sdcard/DCIM/camera"       check_rm -rf /sdcard/DCIM/camera
  st block "rm /system/etc/hosts"             check_rm /system/etc/hosts
  st block "rm -rf /data/misc/wifi"           check_rm -rf /data/misc/wifi
  st block "find / -name x -delete"           check_find / -name x -delete
  st block "find /data -delete"               check_find /data -delete
  st allow "find /data/local/tmp -delete"     check_find /data/local/tmp -delete
  st block "mv /data/system /tmp/x"           check_mv /data/system /tmp/x
  st allow "mv /data/local/tmp/a /data/local/tmp/b" check_mv /data/local/tmp/a /data/local/tmp/b
  st block "unlink /dev/block/sda"            check_rm /dev/block/sda
  st block "truncate -s 0 /data/system/x"     check_rm -s 0 /data/system/x
  st block "mount -o rw,remount /system"      check_mount -o rw,remount /system
  st allow "mount -o rw,remount /data/local/tmp" check_mount -o rw,remount /data/local/tmp
  st block "umount /dev/block/sda6"           check_umount /dev/block/sda6
  st allow "umount /system/bin/toybox"        check_umount /system/bin/toybox
  st block "umount -a"                        check_umount -a
  st block "pm uninstall com.youlong.tool"    check_pkg_remove uninstall com.youlong.tool
  st block "pm uninstall --user 0 com.youlong.hd" check_pkg_remove uninstall --user 0 com.youlong.hd
  st block "cmd package uninstall com.youlong.hd" check_pkg_remove package uninstall com.youlong.hd
  st block "pm clear com.youlong.tool"        check_pkg_remove clear com.youlong.tool
  st allow "pm path com.youlong.tool"         check_pkg_remove path com.youlong.tool
  st allow "pm uninstall com.example.other"   check_pkg_remove uninstall com.example.other
  st block "rm -rf /metadata/keys"            check_rm -rf /metadata/keys
  st block "rm -rf /cache/x"                  check_rm -rf /cache/x
  st block "find / -exec rm -rf {} +"         check_find / -exec rm -rf {} +
  st allow "find /data/local/tmp -exec rm {} +" check_find /data/local/tmp -exec rm {} +
  if [ "$fails" -eq 0 ]; then
    printf 'SELFTEST OK\n'
  else
    printf 'SELFTEST FAILED: %s\n' "$fails"
  fi
  exit "$fails"
}

if [ "$applet" = "--selftest" ]; then
  selftest
fi

case "$applet" in
  rm|rmdir|shred) check_rm "$@" && reject ;;
  unlink|truncate|fallocate) check_rm "$@" && reject ;;
  dd) check_dd "$@" && reject ;;
  mkfs.*|mke2fs|mkswap|wipefs|format|flash|erase) check_fs_tool "$@" && reject ;;
  fdisk|parted|sgdisk|gdisk) check_disk_tool "$@" && reject ;;
  find) check_find "$@" && reject ;;
  mv) check_mv "$@" && reject ;;
  mount) check_mount "$@" && reject ;;
  pm|cmd) check_pkg_remove "$@" && reject ;;
esac

# 交给系统原始程序：优先安装时保存的副本，其次是 toybox/busybox 多合一
# 只接受真实 ELF（脚本包装会导致包装套包装的递归，用 shell 内建 read 判断，避免再调用外部 grep）
_real_ok() {
  [ -f "$1" ] && [ -x "$1" ] || return 1
  _first=
  IFS= read -r _first < "$1" 2>/dev/null
  case "$_first" in
    *'#!/system/bin/sh'*|*'#!/sbin/sh'*) return 1 ;;
  esac
  return 0
}
run_real() {
  # 原始 pm/cmd 可能是脚本；允许干净脚本，但拒绝已被本模块包装过的脚本，防止 exec 递归。
  _real_script_clean() {
    [ -f "$1" ] && [ -x "$1" ] && [ -s "$1" ] || return 1
    _rsc_first=
    IFS= read -r _rsc_first < "$1" 2>/dev/null || true
    case "$_rsc_first" in
      '#!/system/bin/sh'*|'#!/sbin/sh'*) ;;
      *) return 0 ;;
    esac
    _rsc_n=0
    while IFS= read -r _rsc_line && [ "$_rsc_n" -lt 80 ]; do
      case "$_rsc_line" in
        *youlong_shield*|*YULONG_TEMP_WRAPPER_V1*) return 1 ;;
      esac
      _rsc_n=$((_rsc_n + 1))
    done <"$1"
    return 0
  }
  # pm 是 shell 脚本、cmd 是 ELF：它们不是 toybox 包装，直接放行原始文件
  case "$applet" in
    pm|cmd)
      for _rc in "$MODDIR/real/$applet" "$PUB/real/$applet" "/data/local/tmp/youlong_${applet}_real" "/data/local/tmp/youlong/real-$applet"; do
        if _real_script_clean "$_rc"; then
          chmod 0755 "$_rc" 2>/dev/null
          exec "$_rc" "$@"
        fi
      done ;;
  esac
  if _real_ok "$MODDIR/real/$applet"; then
    chmod 0755 "$MODDIR/real/$applet" 2>/dev/null
    exec "$MODDIR/real/$applet" "$@"
  fi
  # mkfs.ext2/ext4 是 mke2fs 的软链，单独映射，避免放行的 --help 跑到 127
  case "$applet" in
    mkfs.ext4|mkfs.ext2)
      if _real_ok "$MODDIR/real/mke2fs"; then
        chmod 0755 "$MODDIR/real/mke2fs" 2>/dev/null
        exec "$MODDIR/real/mke2fs" "$@"
      fi
      ;;
  esac
  for tb in "$MODDIR/real/toybox" "$MODDIR/real/busybox"; do
    if _real_ok "$tb"; then
      chmod 0755 "$tb" 2>/dev/null
      exec "$tb" "$applet" "$@"
    fi
  done
  for tb in /system/bin/toybox /system/bin/busybox; do
    if _real_ok "$tb" && ! grep -q 'youlong_shield/guard.sh' "$tb" 2>/dev/null; then
      exec "$tb" "$applet" "$@"
    fi
  done
  printf '游龙安全护盾: 未找到 %s 的系统原始程序，已拒绝执行\n' "$applet" >&2
  exit 127
}

run_real "$@"
