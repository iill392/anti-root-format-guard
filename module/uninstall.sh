#!/system/bin/sh
# 游龙安全护盾 - 卸载时清理运行数据与内核层挂载
MODDIR=${0%/*}
STATE=/data/adb/youlong_shield

# 停掉看门狗和内核弹窗轮询
for p in "$STATE/watchdog.pid" "$STATE/wd-worker.pid" "$STATE/kwatch.pid"; do
  [ -f "$p" ] && kill "$(cat "$p" 2>/dev/null)" 2>/dev/null
  if [ -x "$MODDIR/real/toybox" ]; then "$MODDIR/real/toybox" rm -f "$p" 2>/dev/null; else rm -f "$p" 2>/dev/null; fi
done

# 解除内核层块设备只读锁（用 busybox 绕过自身 umount 包装）
BB=""
for c in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox /data/adb/apatch/busybox; do
  [ -x "$c" ] && BB="$c" && break
done
for f in $(find /dev/block -type b 2>/dev/null) \
         $(find /dev/disk -type b 2>/dev/null) \
         /dev/mmcblk* /dev/nvme* /dev/sd* /dev/loop*; do
  [ -b "$f" ] || continue
  if [ -n "$BB" ]; then "$BB" umount "$f" 2>/dev/null; else umount "$f" 2>/dev/null; fi
done

# 解除兜底 toybox 接管
for p in /system/bin/toybox /system/bin/pm /system/bin/cmd /system/bin/find /system/bin/mv /system/bin/mount \
         /system/bin/mke2fs /system/bin/mkswap /system/bin/wipefs /system/bin/fdisk /system/bin/parted \
         /system/bin/sgdisk /system/bin/gdisk /system/bin/format /system/bin/flash /system/bin/erase \
         /system/bin/mkfs.ext4 /system/bin/mkfs.ext2 /system/bin/mkfs.f2fs /system/bin/mkfs.vfat; do
  [ -f "$p" ] && grep -q 'youlong_shield/guard.sh' "$p" 2>/dev/null || continue
  for bb in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox /data/adb/apatch/busybox; do
    [ -x "$bb" ] && "$bb" umount "$p" 2>/dev/null && break
  done
  umount "$p" 2>/dev/null
done

if [ -x "$MODDIR/real/toybox" ]; then
  "$MODDIR/real/toybox" rm -rf /data/local/tmp/youlong /data/adb/youlong_shield 2>/dev/null
else
  rm -rf /data/local/tmp/youlong /data/adb/youlong_shield 2>/dev/null
fi
command -v pm >/dev/null 2>&1 && pm uninstall com.youlong.shieldpopup >/dev/null 2>&1
exit 0
