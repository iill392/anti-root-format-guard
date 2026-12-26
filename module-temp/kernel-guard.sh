#!/system/bin/sh
# 游龙安全护盾 - 内核攻击面只读审计
# 只读取 /proc、/sys、/dev 状态并记录，不修改 sysctl、SELinux、设备节点或内核。
# 真正拦截内核漏洞需要平台级 LSM/内核 lockdown；本脚本用于发现开放面并留下证据。
MODDIR=${0%/*}
case "$MODDIR" in
  *youlong_shield_temp) STATE=/data/adb/youlong_shield_temp ;;
  *) STATE=/data/adb/youlong_shield ;;
esac
LOG="$STATE/shield.log"
OUT="$STATE/kernel_audit.txt"
mkdir -p "$STATE" 2>/dev/null
: >"$OUT" 2>/dev/null

say() { printf '%s\n' "$*" >>"$OUT" 2>/dev/null; }
log() { printf '%s shield-kernel: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG" 2>/dev/null; }

selinux=$(getenforce 2>/dev/null)
say "kernel-guard=readonly-audit"
say "selinux=$selinux"
[ "$selinux" = "Enforcing" ] || log "警告：SELinux=$selinux，内核层策略不会强制生效"

locks=$(grep -c ' /dev/block/' /proc/mounts 2>/dev/null)
say "block_readonly_locks=$locks"
[ "${locks:-0}" -gt 0 ] 2>/dev/null || log "警告：未检测到块设备只读锁"

for f in kptr_restrict dmesg_restrict perf_event_paranoid unprivileged_bpf_disabled modules_disabled unprivileged_userfaultfd; do
  v=$(cat "/proc/sys/kernel/$f" 2>/dev/null)
  [ -n "$v" ] && say "sysctl.$f=$v"
done
for f in /proc/sys/vm/unprivileged_userfaultfd /proc/sys/kernel/io_uring_disabled; do
  v=$(cat "$f" 2>/dev/null)
  [ -n "$v" ] && say "sysctl.${f#/proc/sys/}=$v"
done

surfaces=
for p in /dev/mem /dev/kmem /dev/port /dev/kmsg /dev/kgsl-3d0 /proc/kcore /sys/kernel/debug /sys/kernel/tracing; do
  if [ -e "$p" ]; then
    say "present=$p"
    surfaces="$surfaces $p"
  fi
done
say "present_surfaces=${surfaces:-none}"
say "manager_loaded=$(ls /sys/module/kernelsu /sys/module/magisk /sys/module/apatch 2>/dev/null | tr '\n' ',' || true)"

if [ -n "$surfaces" ]; then
  log "内核攻击面审计：检测到${surfaces}；当前为只读审计，不修改系统（可能被内核漏洞/高阶 root 工具利用）"
else
  log "内核攻击面审计：未发现 /dev/mem、/proc/kcore、debugfs 等明显入口；SELinux=$selinux 块锁=$locks"
fi
exit 0
