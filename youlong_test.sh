#!/system/bin/sh
# 游龙防格机模块（主模块 v1.10.x · 永久 Root）自检脚本
# 用法：su 后执行  sh /data/local/tmp/youlong_test.sh
# 说明：只使用不存在的路径做测试；真实 pm 卸载测试有前置安全门，不会误删应用

MODDIR=${YULONG_MODDIR:-/data/adb/modules/youlong_shield}
STATE=${YULONG_STATE:-/data/adb/youlong_shield}
OUT=/data/local/tmp/youlong_test_result.txt
PASS=0
FAIL=0
WARN=0
WRAP_PM=0
WRAP_CMD=0
CMD_RM_OK=0
GUARD_PM_OK=0
GUARD_CMD_OK=0
GUARD_CLEAR_OK=0

: >"$OUT" 2>/dev/null
say() { printf '%s\n' "$*"; printf '%s\n' "$*" >>"$OUT" 2>/dev/null; }
pass() { PASS=$((PASS + 1)); say "[PASS] $*"; }
fail() { FAIL=$((FAIL + 1)); say "[FAIL] $*"; }
warn() { WARN=$((WARN + 1)); say "[WARN] $*"; }
info() { say "[INFO] $*"; }

say "=============================================="
say " 游龙安全护盾 · 永久 Root 自检"
say " 时间: $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
say "=============================================="

# ---------- 1. 运行环境 ----------
_info=$(id -u 2>/dev/null)
if [ "$_info" = "0" ]; then
  pass "root 权限：uid=0"
else
  fail "需要 root 权限：当前 uid=$_info，请先执行 su 再运行本脚本"
  say ""
  say "===== 结果：PASS=$PASS FAIL=$FAIL WARN=$WARN（未取得 root，无法继续）====="
  exit 1
fi
SEL=$(getenforce 2>/dev/null)
if [ "$SEL" = "Enforcing" ]; then
  pass "SELinux=Enforcing"
else
  warn "SELinux=$SEL（非 Enforcing，内核层规则不会强制生效）"
fi
CTX=$(cat /proc/self/attr/current 2>/dev/null | tr -d '\0')
info "当前上下文：$CTX"

# ---------- 2. 模块与文件 ----------
if [ -f "$MODDIR/module.prop" ]; then
  MODID=$(grep '^id=' "$MODDIR/module.prop" 2>/dev/null | head -1 | cut -d= -f2)
  VER=$(grep '^version=' "$MODDIR/module.prop" 2>/dev/null | head -1 | cut -d= -f2)
  info "模块目录：$MODDIR"
  info "module id=$MODID version=$VER"
  if [ "$MODID" = "youlong_shield" ]; then
    pass "模块 id 正确：youlong_shield（主模块）"
  else
    fail "模块 id 异常：$MODID（当前脚本用于永久 Root 主模块）"
  fi
  case "$VER" in
    v1.10.*) pass "模块版本：$VER" ;;
    *) warn "模块版本：$VER（本脚本针对 v1.10.x 编写）" ;;
  esac
else
  warn "未找到 $MODDIR/module.prop（若你测的是临时版，请跳过主模块检查）"
fi

if [ -f "$MODDIR/guard.sh" ]; then
  pass "guard.sh 存在"
  _st=$(sh "$MODDIR/guard.sh" --selftest 2>&1)
  _st_rc=$?
  _np=$(printf '%s\n' "$_st" | grep -c '^PASS')
  _nf=$(printf '%s\n' "$_st" | grep -c '^FAIL')
  if [ "$_st_rc" = "0" ] && printf '%s\n' "$_st" | grep -q 'SELFTEST OK'; then
    pass "guard --selftest：PASS=$_np FAIL=$_nf（SELFTEST OK）"
  else
    fail "guard --selftest 未通过：rc=$_st_rc PASS=$_np FAIL=$_nf"
    printf '%s\n' "$_st" | grep '^FAIL' | while IFS= read -r _l; do say "       $_l"; done
  fi
else
  fail "缺少 $MODDIR/guard.sh"
fi

# ---------- 3. /system/bin 包装接管 ----------
for f in rm dd mke2fs sgdisk pm cmd; do
  p="/system/bin/$f"
  if [ -f "$p" ] && grep -q 'youlong_shield/guard.sh' "$p" 2>/dev/null; then
    pass "包装已接管：$p"
    case "$f" in
      pm) WRAP_PM=1 ;;
      cmd) WRAP_CMD=1 ;;
    esac
  else
    fail "包装未接管：$p（可能是模块未挂载 / 被其他模块覆盖）"
  fi
done

# ---------- 4. 命令层拦截与放行 ----------
rm -rf /data/system/__youlong_probe_test >/dev/null 2>&1
RC=$?
if [ "$RC" = "126" ]; then
  CMD_RM_OK=1
  pass "命令层拦截：rm 危险路径返回 rc=126（会弹一次拦截弹窗）"
else
  fail "命令层拦截失败：rm 危险路径返回 rc=$RC（期望 126）"
fi

echo x >/data/local/tmp/__youlong_test_ok 2>/dev/null
if [ -f /data/local/tmp/__youlong_test_ok ]; then
  rm -f /data/local/tmp/__youlong_test_ok >/dev/null 2>&1
  RC=$?
  if [ "$RC" = "0" ] && [ ! -e /data/local/tmp/__youlong_test_ok ]; then
    pass "安全放行：rm 普通临时文件 rc=0 且文件已删除"
  else
    fail "安全放行异常：rm 普通临时文件 rc=$RC，文件仍存在=$([ -e /data/local/tmp/__youlong_test_ok ] && echo yes || echo no)"
  fi
else
  warn "无法创建 /data/local/tmp/__youlong_test_ok，跳过放行测试"
fi

# ---------- 5. guard 直接拦截测试（不经过 pm，不会卸载）----------
if [ -f "$MODDIR/guard.sh" ]; then
  sh "$MODDIR/guard.sh" pm uninstall com.youlong.tool >/dev/null 2>&1
  RC=$?
  if [ "$RC" = "126" ]; then GUARD_PM_OK=1; pass "guard 直接拦截：pm uninstall com.youlong.tool rc=126"; else fail "guard 直接拦截失败：pm uninstall rc=$RC"; fi
  sh "$MODDIR/guard.sh" cmd package uninstall com.youlong.hd >/dev/null 2>&1
  RC=$?
  if [ "$RC" = "126" ]; then GUARD_CMD_OK=1; pass "guard 直接拦截：cmd package uninstall com.youlong.hd rc=126"; else fail "guard 直接拦截失败：cmd package uninstall rc=$RC"; fi
  sh "$MODDIR/guard.sh" pm clear com.youlong.tool >/dev/null 2>&1
  RC=$?
  if [ "$RC" = "126" ]; then GUARD_CLEAR_OK=1; pass "guard 直接拦截：pm clear com.youlong.tool rc=126"; else fail "guard 直接拦截失败：pm clear rc=$RC"; fi
fi

# ---------- 6. 真实 pm/cmd 防卸载测试（带安全门）----------
run_block() {
  _rb_desc=$1
  shift
  "$@" >/dev/null 2>&1
  _rb_rc=$?
  if [ "$_rb_rc" = "126" ]; then
    pass "$_rb_desc → rc=126（已拦截）"
  else
    fail "$_rb_desc → rc=$_rb_rc（期望 126；请立即检查受保护应用是否还在）"
  fi
}
if [ "$WRAP_PM" = "1" ] && [ "$WRAP_CMD" = "1" ] && [ "$CMD_RM_OK" = "1" ] && [ "$GUARD_PM_OK" = "1" ] && [ "$GUARD_CMD_OK" = "1" ]; then
  run_block "pm uninstall com.youlong.tool" pm uninstall com.youlong.tool
  run_block "pm uninstall --user 0 com.youlong.hd" pm uninstall --user 0 com.youlong.hd
  run_block "cmd package uninstall com.youlong.hd" cmd package uninstall com.youlong.hd
  run_block "pm clear com.youlong.tool" pm clear com.youlong.tool
  if [ "$GUARD_CLEAR_OK" = "1" ]; then
    run_block "pm uninstall-system-updates com.youlong.tool" pm uninstall-system-updates com.youlong.tool
  fi
  # 其他包不受影响（用不存在的包名，安全）
  pm uninstall com.example.__youlong_nonexistent__ >/dev/null 2>&1
  RC=$?
  if [ "$RC" != "126" ]; then
    pass "非受保护包未被误拦：pm uninstall com.example.__youlong_nonexistent__ rc=$RC"
  else
    fail "误拦了非受保护包：rc=126"
  fi
else
  warn "前置条件未全部通过（包装未接管 / rm 探针未过 / guard 直接拦截未过），已跳过真实 pm 卸载测试以免误删应用"
fi

# ---------- 7. 两个受保护应用是否仍在 ----------
if command -v pm >/dev/null 2>&1; then
  for PKG in com.youlong.tool com.youlong.hd; do
    _pp=$(pm path "$PKG" 2>/dev/null | head -1)
    case "$_pp" in
      package:*) pass "受保护应用仍安装：$PKG（$_pp）" ;;
      *) fail "受保护应用可能已不在：$PKG（pm path 返回：$_pp）" ;;
    esac
  done
fi

# ---------- 8. 内核层与守护进程 ----------
_nb=$(grep -c ' /dev/block/' /proc/mounts 2>/dev/null)
case "$_nb" in ''|*[!0-9]*) _nb=0 ;; esac
if [ "$_nb" -gt 0 ]; then
  pass "块设备只读锁：/proc/mounts 中 $_nb 个 /dev/block 挂载"
else
  if [ "$SEL" = "Enforcing" ]; then
    fail "块设备只读锁数量为 0（kblock 未生效或 roblock 不兼容）"
  else
    warn "块设备只读锁数量为 0（Permissive 或未执行）"
  fi
fi

for PAIR in "watchdog:$STATE/watchdog.pid" "wd-worker:$STATE/wd-worker.pid"; do
  _name=${PAIR%%:*}
  _file=${PAIR#*:}
  _pid=$(cat "$_file" 2>/dev/null | tr -d ' \r\n')
  if [ -n "$_pid" ] && kill -0 "$_pid" 2>/dev/null; then
    pass "守护进程 $_name 存活（pid=$_pid）"
  else
    fail "守护进程 $_name 未运行（pid 文件：$_file）"
  fi
done
if [ "$SEL" = "Enforcing" ]; then
  _kpid=$(cat "$STATE/kwatch.pid" 2>/dev/null | tr -d ' \r\n')
  if [ -n "$_kpid" ] && kill -0 "$_kpid" 2>/dev/null; then
    pass "kernel-watch 存活（pid=$_kpid）"
  else
    warn "kernel-watch 未运行（dmesg 不可读时它会自动退出，属预期）"
  fi
fi

if [ -f "$STATE/shield.log" ]; then
  info "shield.log 最后 6 行："
  tail -n 6 "$STATE/shield.log" 2>/dev/null | while IFS= read -r _l; do say "       $_l"; done
else
  warn "未找到 $STATE/shield.log"
fi

# ---------- 结果 ----------
say ""
say "=============================================="
say " 结果：PASS=$PASS  FAIL=$FAIL  WARN=$WARN"
say " 完整日志：$OUT"
if [ "$FAIL" = "0" ]; then
  say " 结论：测试通过（重启后再运行一次本脚本，确认开机自动加载仍通过）"
  say "=============================================="
  exit 0
else
  say " 结论：存在失败项，请把 $OUT 的内容发给作者"
  say "=============================================="
  exit 1
fi
