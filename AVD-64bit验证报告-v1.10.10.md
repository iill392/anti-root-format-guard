# 游龙防格机 v1.10.10 · 64 位 AVD 验证报告

日期：2026-12-22

## 测试环境

- 新建干净 AVD：`ShieldReal_API36_64`
- 设备：Pixel 7（AOSP Google APIs）
- 系统镜像：`system-images;android-36;google_apis;x86_64`
- 内核：`uname -m = x86_64`
- ABI：`ro.product.cpu.abilist = x86_64,arm64-v8a`（64 位）
- Android：16
- root：`adb root`，`uid=0`，SELinux context `u:r:su:s0`
- 安装的 Root 管理器：KernelSU Manager x86_64 APK，包名 `me.weishu.kernelsu`
- 测试方式：**不模拟管理器 overlay**，直接解压模块、执行 `customize.sh`、`post-fs-data.sh`、`service.sh`，验证永久版自行兜底挂载。

## 一、永久版 · SELinux Enforcing · 无管理器 overlay

结果：

- `customize_rc=0`
- `postfs_rc=0`
- `service_rc=0`
- 兜底标记：`/system/bin/toybox=1`、`/system/bin/pm=1`、`/system/bin/cmd=1`
- `/system/bin/toybox` 存在 1 个兜底 bind 挂载
- KSU/libsu 启动命令模拟：
  - `/system/bin/id` → `uid=0(root)`，context `u:r:su:s0`
  - `sh -c 'echo SHELL_TEST; id; cd /data/local/tmp'` → 正常输出 `SHELL_TEST` 与 `uid=0`
  - `cmd package path android` → `package:/system/framework/framework-res.apk`
  - `pm path android` → `package:/system/framework/framework-res.apk`
- KernelSU Manager 冷启动：
  - `am start -n me.weishu.kernelsu/.ui.MainActivity` 返回 0
  - `topResumedActivity = me.weishu.kernelsu/.ui.MainActivity`
  - `manager_startup_blocked_delta = 0`（管理器启动前后 `shield.log` 的 `BLOCKED` 数量无变化）
- root 危险命令探针 `rm -rf /system/__yl_real_probe`：
  - 返回 `137`（发起脚本被终止）
  - 终端输出彩色拦截文案：`游龙安全护盾提醒您: 检测到危险行为，已被游龙安全护盾拦截`
- 非 root 正常命令：
  - UID 2000 执行 `/system/bin/rm -f /data/local/tmp/...` → `rm_rc=0`
  - UID 2000 执行 `/system/bin/pm path android` → `package:/system/framework/framework-res.apk`
- 卸载：
  - `uninstall_rc=0`
  - `/system/bin/toybox` 恢复 ELF
  - `/system/bin/cmd` 恢复 ELF
  - `/system/bin/pm` 恢复原始脚本（`#!/s...`）
  - 块设备只读锁 `0`
  - `/data/local/tmp/youlong` 已移除
  - `/data/adb/youlong_shield` 已移除

## 二、永久版 · SELinux Permissive · 无管理器 overlay

结果：

- `customize_rc=0`、`postfs_rc=0`、`service_rc=0`
- 兜底标记：`toybox=1`、`pm=1`、`cmd=1`
- root `rm -rf /system/__yl_perm_mode_probe` → `137` + 彩色拦截文案
- root `dd if=/dev/zero of=/dev/block/by-name/__yl_fake bs=1 count=1` → `137` + 彩色拦截文案
- UID 2000 `pm path android` → 正常返回 `package:/system/framework/framework-res.apk`
- 卸载后恢复 `setenforce 1`，`toybox=ELFF`，块锁 `0`

## 三、临时 Root 版 · Enforcing · 完整 E2E

在同一个干净 64 位 AVD 上运行 `tests/temp_root_vm_e2e_test.sh`（v1.10.10 最终 ZIP）：

- `rc=0`
- **PASS=100 FAIL=0**
- 覆盖：热激活、14 个挂载、116 个块锁、guard 自检、KSU/libsu 启动链模拟 `BLOCKED=0`、root 命令拦截并终止脚本（137）、彩色输出、小凡.sh 各阶段探针、封禁脚本后续 dd/echo 未执行、热覆盖安装、软重启 stop/recover、卸载清理。

## 四、v1.10.10 变更

- `module/service.sh`：管理器 overlay 工作模式下复制到 `/data/local/tmp/youlong_pm_real`、`youlong_cmd_real` 后补 `chcon u:object_r:system_file:s0`，保证 Enforcing 下普通 App 调用被包装的 `pm/cmd` 时能执行公开原版副本。
- 其余拦截逻辑与 v1.10.9 相同：永久版 Enforcing/Permissive 兜底可用、context-aware `app-wrap`、递归保护 `/data`/`/sdcard`/`/storage`/`/system` 等、`mount remount` 拦截、命中后终止非交互脚本并保留彩色终端提示。

## 结论

在干净 64 位 Android 16 AVD、无管理器 overlay 的前提下，永久版在 Enforcing 和 Permissive 下都能自行兜底挂载，完成 root 命令拦截、普通进程透传、KernelSU 管理器启动不被误拦、卸载完全恢复；临时版完整 E2E PASS=100 FAIL=0。

测试完成后 AVD 已清理并关闭。
