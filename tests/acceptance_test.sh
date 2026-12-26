#!/system/bin/sh
# 游龙安全护盾 - 模块已激活状态下的验收测试（KSU 安装 + 兜底挂载）
LOG=/data/adb/youlong_shield/shield.log
MSG='检测到危险行为，已被游龙安全护盾拦截'
T=/data/local/tmp/shield_accept

rm -rf "$T"; mkdir -p "$T/scratch/sub"; echo keep >"$T/scratch/sub/keep.txt"

echo "===== A. 安全命令 ====="
rm -rf "$T/scratch"
echo "rm safe rc=$? exists=$([ -e "$T/scratch" ] && echo yes || echo no)"
dd if=/dev/zero of="$T/ok.bin" bs=1 count=1 2>/dev/null
echo "dd safe rc=$? size=$(stat -c %s "$T/ok.bin" 2>/dev/null)"
mkdir -p "$T/d"; cp "$T/ok.bin" "$T/d/copy.bin"; mv "$T/d/copy.bin" "$T/d/moved.bin"
echo "mkdir/cp/mv rc=$? moved=$([ -e "$T/d/moved.bin" ] && echo yes || echo no)"
ls / >/dev/null && echo "ls ok"
cat /system/build.prop >/dev/null && echo "cat ok"
df /data >/dev/null && echo "df ok"
echo

echo "===== B. 危险删除 ====="
out=$(rm -rf /data/system/__shield_fake 2>&1); echo "rm /data/system rc=$? msg=[$out]"
out=$(rm -rf /data/data/__shield_fake 2>&1); echo "rm /data/data rc=$? msg=[$out]"
out=$(rm -rf /sdcard 2>&1); echo "rm /sdcard rc=$? msg=[$out]"
out=$(rm -rf /data/../data/system/__x 2>&1); echo "rm traversal rc=$? msg=[$out]"
out=$(rm -rf /data/adb/modules 2>&1); echo "rm modules rc=$? msg=[$out]"
echo

echo "===== C. 写盘/格式化 ====="
out=$(dd if=/dev/zero of=/dev/block/__shield_fake bs=1 count=1 2>&1); echo "dd block rc=$? msg=[$out]"
out=$(mkfs.ext4 /dev/block/__shield_fake 2>&1); echo "mkfs.ext4 rc=$? msg=[$out]"
out=$(mke2fs /dev/block/__shield_fake 2>&1); echo "mke2fs rc=$? msg=[$out]"
out=$(sgdisk -Z /dev/block/__shield_fake 2>&1); echo "sgdisk rc=$? msg=[$out]"
echo

echo "===== D. 关键目录仍在 ====="
ls -d /data/system /data/data /data/adb/modules >/dev/null && echo "dirs intact"
echo

echo "===== E. 拦截日志 ====="
tail -n 10 "$LOG"

rm -rf "$T"
