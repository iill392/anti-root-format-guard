#!/system/bin/sh
# 游龙安全护盾 - 开机启动（只做拦截，不启动任何看门狗/后台轮询）
MODDIR=${0%/*}
STATE=/data/adb/youlong_shield
mkdir -p "$STATE" 2>/dev/null

if [ "$(getenforce 2>/dev/null)" = "Enforcing" ]; then
  printf '%s shield: SELinux=Enforcing，内核层规则生效\n' "$(date '+%Y-%m-%d %H:%M:%S')" >>"$STATE/shield.log" 2>/dev/null
else
  printf '%s shield: 警告：SELinux=%s，内核层删除/隐私规则不执行，仅命令层+块设备锁\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$(getenforce 2>/dev/null)" >>"$STATE/shield.log" 2>/dev/null
fi

# 日志超过 512KB 轮转一次
if [ -f "$STATE/shield.log" ] && [ "$(wc -c <"$STATE/shield.log" 2>/dev/null)" -gt 524288 ] 2>/dev/null; then
  mv -f "$STATE/shield.log" "$STATE/shield.log.1" 2>/dev/null
fi

# 从旧版升级时，旧看门狗进程可能还在内存里；本版不再启动它，这里只负责清理残留。
for _p in "$STATE/watchdog.pid" "$STATE/wd-worker.pid" "$STATE/kwatch.pid"; do
  if [ -f "$_p" ]; then
    _pid=$(cat "$_p" 2>/dev/null)
    case "$_pid" in ''|*[!0-9]*) ;; *) kill -9 "$_pid" 2>/dev/null ;; esac
    if [ -x "$MODDIR/real/toybox" ]; then "$MODDIR/real/toybox" rm -f "$_p" 2>/dev/null; else rm -f "$_p" 2>/dev/null; fi
  fi
done
if command -v pkill >/dev/null 2>&1; then
  for _n in watchdog.sh wd-worker.sh kernel-watch.sh; do
    pkill -9 -f "$MODDIR/$_n" 2>/dev/null
  done
  pkill -9 -f "/data/local/tmp/youlong/toybox sleep" 2>/dev/null
fi

# 给非 root 的 pm/cmd 包装器准备公开原版副本（/data/adb 普通进程无法访问）
cp -f "$MODDIR/real/pm" /data/local/tmp/youlong_pm_real 2>/dev/null
cp -f "$MODDIR/real/cmd" /data/local/tmp/youlong_cmd_real 2>/dev/null
chmod 0755 /data/local/tmp/youlong_pm_real /data/local/tmp/youlong_cmd_real 2>/dev/null
chcon u:object_r:system_file:s0 /data/local/tmp/youlong_pm_real /data/local/tmp/youlong_cmd_real 2>/dev/null

if [ -f /system/bin/rm ] && grep -q 'youlong_shield/guard.sh' /system/bin/rm 2>/dev/null; then
  printf '%s shield: 已启动，管理器挂载生效\n' "$(date '+%Y-%m-%d %H:%M:%S')" >>"$STATE/shield.log" 2>/dev/null
else
  # 管理器没能把模块挂进 /system 时走兜底
  sh "$MODDIR/mount-fallback.sh"
fi

# 内核层：块设备只读锁（一次性执行，无常驻进程）
sh "$MODDIR/kblock.sh"

# 安装拦截弹窗 APK（已安装且 APK 未变化则跳过）
APP=$MODDIR/app/popup.apk
if [ -f "$APP" ] && command -v pm >/dev/null 2>&1; then
  sum=$(md5sum "$APP" 2>/dev/null | cut -d' ' -f1)
  mark="$STATE/popup.md5"
  if [ -z "$(pm path com.youlong.shieldpopup 2>/dev/null)" ] || [ "$sum" != "$(cat "$mark" 2>/dev/null)" ]; then
    # 弹窗 APK 在 /data/adb 下 system_server 读不到，先拷到 /data/local/tmp
    cp -f "$APP" /data/local/tmp/youlong_popup.apk 2>/dev/null
    chmod 0644 /data/local/tmp/youlong_popup.apk 2>/dev/null
    pm install -r /data/local/tmp/youlong_popup.apk >/dev/null 2>&1 && printf '%s' "$sum" >"$mark" 2>/dev/null
    rm -f /data/local/tmp/youlong_popup.apk 2>/dev/null
  fi
fi

# 内核攻击面只读审计（只写状态/日志，不改内核、SELinux 或设备权限）
sh "$MODDIR/kernel-guard.sh" >/dev/null 2>&1
