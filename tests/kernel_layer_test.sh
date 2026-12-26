#!/system/bin/sh
# 游龙安全护盾 - 内核层与命令层验收测试（MuMu / KernelSU 实机形态）
MSG='检测到危险行为，已被游龙安全护盾拦截'
BB=/data/adb/ksu/bin/busybox

echo "===== 1. 内核层块设备只读锁 ====="
echo "锁定节点数: $(grep -c ' /dev/block/' /proc/mounts)"
echo "--- 绕过护盾脚本，用 busybox 直接写块设备 ---"
$BB dd if=/dev/zero of=/dev/block/sda6 bs=1 count=1 2>&1
echo "内核拒绝写盘 rc=$?"
echo "--- 读取块设备仍然正常 ---"
$BB dd if=/dev/block/sda6 bs=4096 count=1 2>/dev/null | $BB md5sum
echo

echo "===== 2. 命令层删除拦截 ====="
out=$(rm -rf /data/system/__shield_fake 2>&1); echo "rm /data/system rc=$? msg=[$out]"
out=$(rm -rf /sdcard 2>&1); echo "rm /sdcard rc=$? msg=[$out]"
out=$(rm -rf /data/../data/data/__x 2>&1); echo "rm traversal rc=$? msg=[$out]"
echo

echo "===== 3. 命令层写盘拦截 ====="
out=$(dd if=/dev/zero of=/dev/block/__shield_fake bs=1 count=1 2>&1); echo "dd block rc=$? msg=[$out]"
out=$(mkfs.ext4 /dev/block/__shield_fake 2>&1); echo "mkfs.ext4 rc=$? msg=[$out]"
echo

echo "===== 4. 安全操作 ====="
$BB rm -rf /data/local/tmp/__shield_safe
echo "safe rm rc=$?"
$BB dd if=/dev/zero of=/data/local/tmp/__shield_safe.bin bs=1 count=1 2>/dev/null
echo "safe dd rc=$? size=$($BB stat -c %s /data/local/tmp/__shield_safe.bin 2>/dev/null)"
ls / >/dev/null && echo "ls ok"
df /data >/dev/null && echo "df ok"
rm -f /data/local/tmp/__shield_safe.bin
