# 游龙防格机 · 临时 Root 版

[简体中文](README.md) | [English](README.en.md)

适用于 KernelSU late-load、热安装或临时提权环境，在当前开机内提供防格机、防清数据、防破坏能力。

## 功能

- **独立模块身份**：module id 为 `youlong_shield_temp`，状态目录、公开目录、暂存目录和日志均独立。
- **热安装**：`customize.sh` 声明 `MODULE_HOT_INSTALL_REQUEST=true` 与 `MODULE_HOT_RUN_SCRIPT=hot-run.sh`，支持热安装的 KernelSU 安装后立即生效。
- **自行挂载**：不依赖 `post-fs-data.sh` 或管理器 overlay，激活时自行 bind `/system/bin/toybox`、`pm`、`cmd`、`mke2fs`、`sgdisk` 等命令，Enforcing / Permissive 都启用。
- **避免挂载扩散**：先把模块目录私有 bind 到 `/dev/.youlong_shield_temp` 并设为 private，再 bind 到 `/system/bin` 和公开目录，避免 Android shared 挂载递归。
- **统一包装器**：只有 `su`、`ksu`、`magisk`、`apatch` 等 root 工具域进入 guard；普通用户和其他 root 域直接执行公开原版程序。
- **递归保护**：覆盖 `/data`、`/storage`、`/sdcard`、`/cache`、`/metadata`、`/system`、`/vendor`、`/product`、`/odm`、`/system_ext`、`/boot` 等路径及全部后代。
- **脚本终止与彩色提示**：命中拦截时先输出彩色终端提示并拉起弹窗，再终止发起命令的非交互脚本或 `sh -c` 子 shell。
- **旧模块共存**：激活时停用旧 `youlong_shield` 并创建其 `disable` 标记；若是本模块创建的标记，卸载时会自动撤销。
- **软重启支持**：`emulated-soft-reboot.sh` 可在模拟软重启前停止运行态并解除本模块 bind，重新触发 `post-fs-data.sh` 后恢复挂载。
- **卸载清理**：解除全部 bind、释放块设备只读锁、清理状态目录和公开目录。
- **内核攻击面审计**：`kernel-guard.sh` 只读记录 SELinux、块锁、危险 sysctl 和设备节点，不修改内核参数。

## 安装与使用

1. 通过临时提权工具取得当前开机的临时 Root。
2. 打开对应的 KernelSU / KernelSU-Next 管理器，确认处于工作或越狱模式。
3. 安装临时 Root 版模块 ZIP。
   - 支持热安装的环境：安装日志出现 `result=OK mode=hot` 即已生效，不需要重启。
   - 旧版环境：变量不被识别时模块会留在 `modules_update`，此时使用管理器的软重启，不要完整重启。
4. 完整重启会失效临时 Root，需要重新提权，之后会再次执行本模块的 `late-load.sh`。

怀疑没有生效时，可在 root 终端执行：

```sh
su -c 'sh /data/adb/modules/youlong_shield_temp/action.sh'
```

## 状态与日志

```sh
cat /data/adb/youlong_shield_temp/status.txt
cat /data/adb/youlong_shield_temp/shield.log
cat /data/adb/youlong_shield_temp/kernel_audit.txt
```

## 验证命令

```sh
# 激活状态
cat /data/adb/youlong_shield_temp/status.txt

# 包装器是否接管 toybox，应输出 1
grep -c YULONG_TEMP_WRAPPER_V1 /system/bin/toybox

# 命令层拦截，应被拦截
rm -rf /data/system/__youlong_temp_probe

# 块设备只读锁数量，应大于 0
grep -c ' /dev/block/' /proc/mounts

# guard 自检
sh /data/adb/modules/youlong_shield_temp/guard.sh --selftest | tail -2
```

## 文件

- `module-temp/`：临时 Root 版完整源码
- `build_temp_zip.py`：构建临时 Root 版 ZIP
- `tests/temp_module_contract_test.py`：静态契约测试
- `tests/temp_root_vm_e2e_test.sh`：VM 端到端测试

## 边界

- 模块本身不提供漏洞提权，能否使用由临时提权工具、内核和设备决定。
- 只支持提供 KernelSU 兼容用户态阶段或热安装的环境。
- 命令层只覆盖经过包装的命令；原生 ELF、直接 syscall/ioctl、Binder、Recovery/fastboot、内核漏洞等不在用户态命令层的绝对保证范围内。
- 临时版与永久版共用弹窗包名 `com.youlong.shieldpopup`，两者同时启用会冲突，因此激活临时版会自动停用旧永久版。
