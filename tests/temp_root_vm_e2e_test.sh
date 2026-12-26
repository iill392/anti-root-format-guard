#!/system/bin/sh
# 游龙安全护盾·临时Root版 - 虚拟机端到端测试（v1.10.3 无看门狗精简版）
# 需以 root 运行，环境应具备 /data/adb/ksu/bin/busybox（KernelSU 会自带）。
# 可选环境变量：YL_TEST_ZIP（默认 /data/local/tmp/youlong_temp_final.zip）
ZIP=${YL_TEST_ZIP:-/data/local/tmp/youlong_temp_final.zip}
LIVE=/data/adb/modules/youlong_shield_temp
STAGE=/data/adb/modules_update/youlong_shield_temp
TRASH=/data/adb/ksu/hot_install_trash/youlong_shield_temp.e2e
STATE=/data/adb/youlong_shield_temp
PUB=/data/local/tmp/youlong_shield_temp
SUPPORT=/dev/.youlong_shield_temp
LEGACY=/data/adb/modules/youlong_shield
LOG=/data/local/tmp/yl_vm_e2e.log
BB=/data/adb/ksu/bin/busybox
PASS=0
FAIL=0

say() { printf '%s\n' "$*"; printf '%s\n' "$*" >>"$LOG" 2>/dev/null; }
pass() { PASS=$((PASS + 1)); say "[PASS] $*"; }
fail() { FAIL=$((FAIL + 1)); say "[FAIL] $*"; }
check() { _desc=$1; shift; if "$@" >/dev/null 2>&1; then pass "$_desc"; else fail "$_desc"; fi; }
check_eq() { _desc=$1; _want=$2; _got=$3; if [ "$_got" = "$_want" ]; then pass "$_desc ($_got)"; else fail "$_desc (want=$_want got=$_got)"; fi; }
check_contains() { _desc=$1; _want=$2; _got=$3; case "$_got" in *"$_want"*) pass "$_desc" ;; *) fail "$_desc (missing=$_want)" ;; esac; }

temp_mounts() { "$BB" grep -c 'youlong_shield_temp' /proc/self/mountinfo 2>/dev/null; }
block_locks() { "$BB" grep -c ' /dev/block/' /proc/mounts 2>/dev/null; }
has_marker() { "$BB" grep -q 'YULONG_TEMP_WRAPPER_V1' "$1" 2>/dev/null; }
is_elf() { "$BB" head -c 2 "$1" 2>/dev/null | "$BB" grep -q '#!' && return 1; return 0; }
proc_count() { "$BB" ps -o args 2>/dev/null | "$BB" grep -F "$1" | "$BB" grep -v grep | "$BB" wc -l | "$BB" tr -d ' '; }
old_watchers() { echo "$(( $(proc_count "$LIVE/watchdog.sh") + $(proc_count "$LIVE/wd-worker.sh") + $(proc_count "$LIVE/kernel-watch.sh") ))"; }
wait_locks() { _n=0; while [ "$_n" -lt 30 ]; do [ "$(block_locks)" -ge "$1" ] && return 0; sleep 1; _n=$((_n + 1)); done; return 1; }

cleanup() {
  [ -x "$BB" ] || return 0
  if [ -f "$LIVE/uninstall.sh" ]; then "$BB" sh "$LIVE/uninstall.sh" >/dev/null 2>&1; fi
  "$BB" rm -rf "$LIVE" "$STAGE" "$TRASH" /data/local/tmp/youlong_shield_popup.apk 2>/dev/null
}
trap cleanup EXIT

: >"$LOG" 2>/dev/null
say "===== 游龙安全护盾·临时Root版（无看门狗）VM E2E ====="
say "uname=$(uname -a)"
say "getenforce=$(getenforce 2>/dev/null) uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null | tr -d '\0')"
[ -x "$BB" ] || { say "missing busybox: $BB"; exit 1; }
[ -f "$ZIP" ] || { say "missing test zip: $ZIP"; exit 1; }

LEGACY_HAD_PROFILE=0
LEGACY_WAS_DISABLED=0
if [ -f "$LEGACY/module.prop" ]; then LEGACY_HAD_PROFILE=1; fi
if [ -f "$LEGACY/disable" ]; then LEGACY_WAS_DISABLED=1; fi

cleanup
rm -rf "$TRASH" "$STATE" "$PUB" "$SUPPORT" 2>/dev/null
"$BB" rm -rf "$LIVE" "$STAGE" "$TRASH" 2>/dev/null
chcon -R u:object_r:system_file:s0 "$LIVE" 2>/dev/null

# 1. 模拟 KernelSU 安装：解压到 modules_update -> customize.sh -> hot-run.sh
mkdir -p "$STAGE" || exit 1
"$BB" unzip -q -o "$ZIP" -d "$STAGE" || { say "unzip failed"; exit 1; }
chmod 0755 "$STAGE"/*.sh "$STAGE/wrappers/"* "$STAGE/system/bin/"* "$STAGE/bin/"* 2>/dev/null
chcon -R u:object_r:system_file:s0 "$STAGE" 2>/dev/null
MODPATH="$STAGE" KSU=true KSU_LATE_LOAD=1 "$BB" sh "$STAGE/customize.sh" >/data/local/tmp/yl_vm_customize.log 2>&1
check_eq "customize.sh 执行成功" "0" "$?"
"$BB" mv "$STAGE" "$LIVE"; chcon -R u:object_r:system_file:s0 "$LIVE" 2>/dev/null
KSU_LATE_LOAD=1 "$BB" sh "$LIVE/hot-run.sh" >/data/local/tmp/yl_vm_hot.log 2>&1
check_eq "hot-run.sh 热激活返回 0" "0" "$?"
STATUS=$(cat "$STATE/status.txt" 2>/dev/null)
check_contains "激活状态 result=OK" "result=OK mode=hot" "$STATUS"
check_eq "首次激活临时挂载数" "14" "$(temp_mounts)"
[ "$LEGACY_HAD_PROFILE" = 1 ] && check "[存在旧永久版] 激活后已自动停用旧模块" test -f "$LEGACY/disable"
wait_locks 1
check "块设备只读锁已建立且数量 >0" test "$(block_locks)" -gt 0
check "内核攻击面只读审计文件存在" test -s "$STATE/kernel_audit.txt"
check_contains "内核审计记录 SELinux=Enforcing" "selinux=Enforcing" "$(cat "$STATE/kernel_audit.txt" 2>/dev/null)"
check_eq "不启动 watchdog" "0" "$(proc_count "$LIVE/watchdog.sh")"
check_eq "不启动 wd-worker" "0" "$(proc_count "$LIVE/wd-worker.sh")"
check_eq "不启动 kernel-watch" "0" "$(proc_count "$LIVE/kernel-watch.sh")"
check_eq "无任何旧看门狗进程" "0" "$(old_watchers)"

# 2. 包装器与核心命令层
for b in toybox pm cmd mke2fs sgdisk; do check "包装器已接管 /system/bin/$b" has_marker "/system/bin/$b"; done
check "公开原版 toybox 为原始 ELF" is_elf "$PUB/toybox"
"$BB" setuidgid 2000 /system/bin/ls "$PUB/toybox" >/dev/null 2>&1
check "公开原版 toybox 对普通 UID 可执行" test "$?" = 0
SELFTEST_OUT=$(sh "$LIVE/guard.sh" --selftest 2>&1); SELFTEST_RC=$?
check_eq "guard.sh --selftest 返回 0" "0" "$SELFTEST_RC"
check_contains "guard.sh --selftest 输出 SELFTEST OK" "SELFTEST OK" "$SELFTEST_OUT"

# 3.5 模拟 KernelSU v3.2.5 + libsu 6.0.0 管理器启动链：shellCheck 的 echo/id/cd + cmd 只读查询
BLOCK_BEFORE=$(grep -c '| BLOCKED' "$STATE/shield.log" 2>/dev/null)
out=$(/system/bin/id 2>&1); rc=$?
check_eq "libsu shellCheck 的 id 命令可执行 rc=0" "0" "$rc"
check_contains "libsu shellCheck id 输出 uid=0" "uid=0" "$out"
out=$(sh -c 'echo SHELL_TEST; id; cd /data/local/tmp' 2>&1); rc=$?
check_contains "root shell echo/id/cd 启动脚本正常" "SHELL_TEST" "$out"
check_contains "root shell 内 id 正常返回 uid=0" "uid=0" "$out"
cmd package path android >/dev/null 2>&1; rc=$?
check_eq "KSU 管理器 root shell 的 cmd 只读查询放行" "0" "$rc"
BLOCK_AFTER=$(grep -c '| BLOCKED' "$STATE/shield.log" 2>/dev/null)
check_eq "KSU/libsu 启动链全程无 BLOCKED" "$BLOCK_BEFORE" "$BLOCK_AFTER"

out=$(sh -c 'rm -rf /data/system/__yl_vm_probe; :' 2>&1); rc=$?
check_eq "root rm /data/system 子项被拦截且脚本被终止 (137)" "137" "$rc"
check_contains "拦截输出含固定文案" "检测到危险行为，已被游龙安全护盾拦截" "$out"
check "探针路径未被创建/删除" test ! -e /data/system/__yl_vm_probe
out=$(sh -c 'toybox rm -rf /data/system/__yl_vm_probe2; :' 2>&1); rc=$?
check_eq "root toybox rm 同样被拦截且脚本被终止" "137" "$rc"
out=$(sh -c 'dd if=/dev/zero of=/dev/block/__yl_vm_fake bs=1 count=1; :' 2>&1); rc=$?
check_eq "root dd 写块设备被拦截且脚本被终止" "137" "$rc"
out=$(sh -c 'mke2fs /dev/block/__yl_vm_fake; :' 2>&1); rc=$?
check_eq "root mke2fs 被拦截且脚本被终止" "137" "$rc"
out=$(sh -c 'sgdisk -Z /dev/block/__yl_vm_fake; :' 2>&1); rc=$?
check_eq "root sgdisk 被拦截且脚本被终止" "137" "$rc"
out=$(sh -c 'pm uninstall com.youlong.tool; :' 2>&1); rc=$?
check_eq "root pm uninstall 受保护应用被拦截且脚本被终止" "137" "$rc"
out=$(sh -c 'cmd package uninstall com.youlong.hd; :' 2>&1); rc=$?
check_eq "root cmd package uninstall 受保护应用被拦截且脚本被终止" "137" "$rc"
# 小凡.sh 绕过回归：后期 dd/wipefs/mount/find 以及 sdcard/media 子路径删除都必须被拦
out=$(sh -c 'rm -rf /sdcard/__yl_vm_probe; :' 2>&1); rc=$?
check_eq "小凡回归：rm /sdcard 子路径被拦截并停脚本" "137" "$rc"
out=$(sh -c 'rm -rf /storage/emulated/0/__yl_vm_probe; :' 2>&1); rc=$?
check_eq "小凡回归：rm /storage/emulated/0 子路径被拦截并停脚本" "137" "$rc"
out=$(sh -c 'rm -rf /data/media/0/__yl_vm_probe; :' 2>&1); rc=$?
check_eq "小凡回归：rm /data/media/0 子路径被拦截并停脚本" "137" "$rc"
out=$(sh -c 'rm -rf /data/tombstones/__yl_vm_probe; :' 2>&1); rc=$?
check_eq "小凡回归：rm /data/tombstones 子路径被拦截并停脚本" "137" "$rc"
out=$(sh -c 'rm -rf /data/dalvik-cache/__yl_vm_probe; :' 2>&1); rc=$?
check_eq "小凡回归：rm /data/dalvik-cache 子路径被拦截并停脚本" "137" "$rc"
out=$(sh -c 'mount -o rw,remount /system/__yl_vm_probe; :' 2>&1); rc=$?
check_eq "小凡回归：mount rw,remount 被拦截并停脚本" "137" "$rc"
out=$(sh -c 'dd if=/dev/zero of=/dev/block/by-name/__yl_vm_fake bs=1 count=1; :' 2>&1); rc=$?
check_eq "小凡回归：dd 写 by-name 块设备被拦截并停脚本" "137" "$rc"
out=$(sh -c 'wipefs -a /dev/block/__yl_vm_fake; r=$?; :; exit $r' 2>&1); rc=$?
case "$rc" in
  137) pass "小凡回归：wipefs 分区表被拦截并停脚本 (137)" ;;
  127) pass "小凡回归：环境无 wipefs 命令，无法执行破坏 (127)" ;;
  *) fail "小凡回归：wipefs 未被拦截 (rc=$rc)" ;;
esac
out=$(sh -c 'find /data/__yl_vm_fake -mindepth 1 -maxdepth 1 -exec rm -rf {} +; :' 2>&1); rc=$?
check_eq "小凡回归：find -exec rm 关键路径被拦截并停脚本" "137" "$rc"
# 验证“拦截后直接终止发起脚本”：脚本 set +e，后续 dd/echo 不应执行
cat >/data/local/tmp/__yl_vm_stop_demo.sh <<'EOS'
#!/system/bin/sh
set +e
rm -rf /data/system/__yl_vm_stop_probe
echo after_rm >/data/local/tmp/__yl_vm_stop_marker
dd if=/dev/zero of=/dev/block/by-name/__yl_vm_fake bs=1 count=1
echo after_dd >>/data/local/tmp/__yl_vm_stop_marker
EOS
chmod 755 /data/local/tmp/__yl_vm_stop_demo.sh
sh /data/local/tmp/__yl_vm_stop_demo.sh >/dev/null 2>&1; rc=$?
check_eq "拦截后直接终止发起脚本 (rc=137)" "137" "$rc"
check "被终止脚本后续 dd/echo 未执行" test ! -e /data/local/tmp/__yl_vm_stop_marker
rm -f /data/local/tmp/__yl_vm_stop_demo.sh /data/local/tmp/__yl_vm_stop_marker
T=/data/local/tmp/__yl_vm_safe; echo keep >"$T"; rm -f "$T"; rc=$?
check_eq "root 安全 rm 放行 rc=0" "0" "$rc"
check "安全 rm 后文件已删除" test ! -e "$T"
T=/data/local/tmp/__yl_vm_safe.bin
dd if=/dev/zero of="$T" bs=1 count=1 >/dev/null 2>&1; rc=$?
check_eq "root 安全 dd 放行 rc=0" "0" "$rc"
check_eq "安全 dd 写入 1 字节" "1" "$(stat -c %s "$T" 2>/dev/null)"
rm -f "$T" >/dev/null 2>&1
rm -rf /data/adb/__yl_vm_mgr_cleanup_probe >/dev/null 2>&1; rc=$?
check_eq "root 清理 /data/adb 下非关键路径放行（不误拦管理器维护）" "0" "$rc"
ls / >/dev/null 2>&1; check_eq "普通 ls 正常 rc=0" "0" "$?"
sgdisk --version >/dev/null 2>&1; check_eq "root sgdisk --version 放行" "0" "$?"
mke2fs -V >/dev/null 2>&1; check_eq "root mke2fs -V 放行" "0" "$?"
pm path android 2>/dev/null | grep -q '^package:'; check_eq "root pm path android 正常返回 package:" "0" "$?"

# 3. 非 root 原版程序可用
"$BB" setuidgid 2000 sh -c 'echo hi >/data/local/tmp/__yl_vm_nonroot; /system/bin/rm -f /data/local/tmp/__yl_vm_nonroot' >/dev/null 2>&1
check_eq "UID 2000 调用 /system/bin/rm 执行原版成功" "0" "$?"
check "UID 2000 删除临时文件成功" test ! -e /data/local/tmp/__yl_vm_nonroot
out=$("$BB" setuidgid 2000 /system/bin/sgdisk --version 2>&1); rc=$?
check_eq "UID 2000 调用 sgdisk 原版成功" "0" "$rc"
check_contains "UID 2000 sgdisk 输出 GPT fdisk" "GPT fdisk" "$out"
out=$("$BB" setuidgid 2000 /system/bin/pm path android 2>&1); rc=$?
check_eq "UID 2000 调用 pm path 正常" "0" "$rc"
check_contains "UID 2000 pm path 返回 package:" "package:" "$out"

# 4. 无后台轮询：静置 11 秒，挂载数不增长、无任何看门狗进程
M0=$(temp_mounts)
sleep 11
check_eq "静置 11 秒挂载数不增长（无后台重挂循环）" "$M0" "$(temp_mounts)"
check_eq "静置后无看门狗进程" "0" "$(old_watchers)"

# 5. service / boot-completed 幂等且不启动看门狗
KSU_LATE_LOAD=1 sh "$LIVE/service.sh" >/dev/null 2>&1; check_eq "service.sh 幂等返回 0" "0" "$?"
check_eq "service.sh 不新增挂载" "$M0" "$(temp_mounts)"
KSU_LATE_LOAD=1 sh "$LIVE/boot-completed.sh" >/dev/null 2>&1; check_eq "boot-completed.sh 幂等返回 0" "0" "$?"
check_eq "boot-completed.sh 不新增挂载" "$M0" "$(temp_mounts)"
check_eq "service/boot-completed 不启动看门狗" "0" "$(old_watchers)"

# 6. 模拟热覆盖安装（同一次开机、无需重启；只验证接管叠层与拦截仍正常）
mkdir -p "$TRASH" 2>/dev/null
"$BB" rm -rf "$TRASH" "$STAGE" 2>/dev/null
mkdir -p "$STAGE" || exit 1
"$BB" unzip -q -o "$ZIP" -d "$STAGE" || { say "reinstall unzip failed"; exit 1; }
chmod 0755 "$STAGE"/*.sh "$STAGE/wrappers/"* "$STAGE/system/bin/"* "$STAGE/bin/"* 2>/dev/null
chcon -R u:object_r:system_file:s0 "$STAGE" 2>/dev/null
MODPATH="$STAGE" KSU=true KSU_LATE_LOAD=1 "$BB" sh "$STAGE/customize.sh" >/data/local/tmp/yl_vm_customize2.log 2>&1
check_eq "覆盖安装 customize.sh 成功" "0" "$?"
"$BB" mv "$LIVE" "$TRASH"
"$BB" mv "$STAGE" "$LIVE"; chcon -R u:object_r:system_file:s0 "$LIVE" 2>/dev/null
KSU_LATE_LOAD=1 "$BB" sh "$LIVE/hot-run.sh" >/data/local/tmp/yl_vm_hot2.log 2>&1
check_eq "覆盖安装 hot-run.sh 成功" "0" "$?"
STATUS=$(cat "$STATE/status.txt" 2>/dev/null)
check_contains "覆盖安装后状态仍为 OK" "result=OK mode=hot" "$STATUS"
AFTER_UPD=$(temp_mounts)
check_eq "覆盖安装后挂载数净增 13（旧暂存重建+公开原版+系统包装）" "$((M0 + 13))" "$AFTER_UPD"
out=$(sh -c 'rm -rf /data/system/__yl_vm_after_update; :' 2>&1); rc=$?
check_eq "覆盖安装后 root rm 仍被拦截并停脚本" "137" "$rc"
check "覆盖安装后 toybox 标记仍存在" has_marker /system/bin/toybox
check_eq "覆盖安装后无看门狗进程" "0" "$(old_watchers)"

# 7. 软重启 stop：完整解除本模块挂载与进程
LOCK_BEFORE_STOP=$(block_locks)
sh "$LIVE/emulated-soft-reboot.sh" >/tmp/yl_vm_stop.out 2>&1
check_eq "emulated-soft-reboot.sh 返回 0" "0" "$?"
STATUS=$(cat "$STATE/status.txt" 2>/dev/null)
check_contains "软重启 stop 状态为 STOPPED" "result=STOPPED" "$STATUS"
check_eq "软重启 stop 后本模块临时挂载为 0" "0" "$(temp_mounts)"
check_eq "软重启 stop 后旧看门狗进程为 0" "0" "$(old_watchers)"
check "软重启 stop 后公开目录已移除" test ! -e "$PUB"
check "软重启 stop 后私有暂存点已移除" test ! -e "$SUPPORT"
is_elf /system/bin/toybox; check "软重启 stop 后 /system/bin/toybox 恢复原始 ELF" test "$?" = 0
ls / >/dev/null 2>&1; check_eq "软重启 stop 后普通 ls 仍正常" "0" "$?"
check_eq "软重启 stop 保留块设备只读锁" "$LOCK_BEFORE_STOP" "$(block_locks)"

# 8. 软重启后 KernelSU 重新触发 post-fs-data + service
chcon -R u:object_r:system_file:s0 "$LIVE" 2>/dev/null
sh "$LIVE/post-fs-data.sh" >/tmp/yl_vm_pfd.out 2>&1
check_eq "软重启后 post-fs-data.sh 返回 0" "0" "$?"
STATUS=$(cat "$STATE/status.txt" 2>/dev/null)
check_contains "软重启后状态恢复 OK" "result=OK mode=post-fs-data" "$STATUS"
check_eq "软重启后临时挂载恢复为 14" "14" "$(temp_mounts)"
check "软重启后 toybox 包装恢复" has_marker /system/bin/toybox
out=$(sh -c 'rm -rf /data/system/__yl_vm_after_soft; :' 2>&1); rc=$?
check_eq "软重启恢复后 root rm 被拦截并停脚本" "137" "$rc"
M1=$(temp_mounts)
KSU_LATE_LOAD=1 sh "$LIVE/service.sh" >/dev/null 2>&1
check_eq "软重启恢复后 service.sh 幂等返回 0" "0" "$?"
check_eq "软重启恢复后 service.sh 不新增挂载" "$M1" "$(temp_mounts)"
check_eq "软重启恢复后无看门狗进程" "0" "$(old_watchers)"

# 9. 卸载：停止运行态、释放块锁、清理目录
sh "$LIVE/uninstall.sh" >/tmp/yl_vm_uninstall.out 2>&1
check_eq "uninstall.sh 返回 0" "0" "$?"
check_eq "卸载后本模块临时挂载为 0" "0" "$(temp_mounts)"
check_eq "卸载后块设备只读锁为 0" "0" "$(block_locks)"
check "卸载后状态目录已移除" test ! -e "$STATE"
check "卸载后公开目录已移除" test ! -e "$PUB"
check "卸载后私有暂存点已移除" test ! -e "$SUPPORT"
is_elf /system/bin/toybox; check "卸载后 /system/bin/toybox 恢复原始 ELF" test "$?" = 0
check_eq "卸载后无看门狗进程" "0" "$(old_watchers)"
if [ "$LEGACY_HAD_PROFILE" = 1 ]; then
  if [ "$LEGACY_WAS_DISABLED" = 1 ]; then
    check "旧永久版原有 disable 状态保持不变" test -f "$LEGACY/disable"
  else
    check "本模块创建的旧版 disable 已自动撤销" test ! -e "$LEGACY/disable"
  fi
fi

cleanup
rm -f /tmp/yl_vm_stop.out /tmp/yl_vm_pfd.out /tmp/yl_vm_uninstall.out "$LOG" /data/local/tmp/yl_vm_customize.log /data/local/tmp/yl_vm_customize2.log /data/local/tmp/yl_vm_hot.log /data/local/tmp/yl_vm_hot2.log 2>/dev/null
trap - EXIT
say ""
say "===== VM E2E 结果：PASS=$PASS FAIL=$FAIL ====="
[ "$FAIL" = 0 ] && exit 0 || exit 1
