#!/system/bin/sh
# 游龙安全护盾 - AVD（Android 16, SELinux Enforcing, x86_64）内核层验证
# 需推到 AVD 并以 root 执行：su 0 sh /data/local/tmp/avd_selinux_test.sh
# 说明：AOSP 的 su 默认是宽容域，必须先 enforce su 才能看到删除拦截；
# 执行后 adbd 可能断开，重启模拟器即可恢复。

MP=/data/local/tmp/magiskpolicy
MOD=/data/adb/modules/youlong_shield

echo "===== 0. 环境 ====="
getenforce
uname -m

echo "===== 1. 内核层块设备锁 ====="
echo "锁定节点: $(grep -c ' /dev/block/' /proc/mounts)"
$MOD/real/toybox dd if=/dev/zero of=/dev/block/loop7 bs=1 count=1 2>&1
echo "写块设备 rc=$?（预期非 0）"
$MOD/real/toybox dd if=/dev/block/loop7 bs=512 count=1 2>/dev/null | $MOD/real/toybox md5sum
echo "读取块设备正常"

echo "===== 2. sepolicy.rule 语法 ====="
fail=0
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue;; esac
  out=$($MP --live "$line" 2>&1)
  case "$out" in *"Syntax error"*) echo "FAIL: $line"; fail=$((fail+1));; esac
done <"$MOD/sepolicy.rule"
echo "语法失败数: $fail"

echo "===== 3. SELinux 删除拦截（su 域） ====="
rm -f /data/local/tmp/__su_prot
echo hi >/data/local/tmp/__su_prot
$MP --live "deny su shell_data_file dir remove_name" "deny su shell_data_file file unlink" >/dev/null 2>&1
$MP --live "enforce su" >/dev/null 2>&1
rm -f /data/local/tmp/__su_prot
echo "rm rc=$?（预期非 0）"
ls -l /data/local/tmp/__su_prot 2>&1
echo "（文件仍在 = 内核拦截成功；重启模拟器恢复 su 宽容）"
