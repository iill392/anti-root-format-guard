# 游龙防格机模块

[简体中文](README.md) | [English](README.en.md)

面向 Android Root 设备的防格机、防清数据、防破坏模块，提供永久 Root 版与临时 Root 版，尽量在 Root 管理器正常使用的前提下拦截危险操作。

## 功能展示

### 1. 命令层危险操作拦截

通过系统命令包装器，拦截常见清盘、格机、写分区与篡改操作：

- 删除/截断：`rm`、`rmdir`、`shred`、`unlink`、`truncate`、`fallocate`
- 写盘与格式化：`dd`、`mkfs.*`、`mke2fs`、`mkswap`、`wipefs`、`format`、`flash`、`erase`
- 分区工具：`fdisk`、`parted`、`sgdisk`、`gdisk`
- 批量破坏：`find ... -delete`、`find ... -exec rm/dd/wipefs ...`
- 危险挂载：`mount ... rw,remount` 指向受保护挂载点时拦截
- 受保护应用：`pm` / `cmd package` 对指定应用执行 `uninstall`、`clear`、`delete`

命中拦截时：

- 终端输出 12 色轮换的彩色拦截提示
- 弹出拦截弹窗
- 写入 `shield.log`
- 终止发起命令的非交互脚本或 `sh -c` 子 shell，防止脚本忽略返回码继续执行后续清盘步骤

### 2. 关键目录递归保护

以下目录及其全部后代按危险目标处理：

```text
/data        /data/system    /data/data      /data/app
/data/user   /data/media     /data/tombstones /data/dalvik-cache
/sdcard      /storage        /cache          /metadata
/system      /vendor         /product        /odm
/system_ext  /boot
```

同时保护块设备节点与关键系统路径，例如：

```text
/dev/block/*   /dev/disk/*   /dev/mmcblk*   /dev/sd*   /dev/nvme*   /dev/loop*
/proc/*        /sys/*
/system/bin/*  /system/framework/*  /vendor/lib*
```

仅对以下维护路径放行：

- `/data/adb` 普通路径（模块自身目录仍保护）
- `/data/local/tmp` 普通路径（模块自身公开目录仍保护）

### 3. 脚本终止

拦截不只是返回错误码：

- 对普通交互式 Root shell 只拒绝当前命令，不关闭终端；
- 对非交互脚本或 `sh -c` 子 shell，命中第一条危险命令后终止发起脚本；
- 防止 `set +e` 脚本在第一条命令被拦截后继续执行后面的 `dd`、`wipefs`、`reboot` 等步骤。

### 4. SELinux 规则

模块内置 SELinux 策略，由 Root 管理器在开机时加载：

- 限制 `su` 域删除、改名、覆盖系统数据、应用数据、媒体目录等；
- 限制读取应用数据、系统数据等隐私路径；
- 限制直接打开、读取、写入块设备。

规则在 SELinux Enforcing 模式下生效。

### 5. 块设备只读保护

启动时将 `/dev/block/*` 等块设备节点做只读 bind 挂载，阻止直接写入块设备。只读锁由 `kblock.sh` 在启动时一次性建立。

### 6. Root 管理器兼容

针对 Magisk、KernelSU、APatch 等管理器的启动和维护路径做了专门兼容：

- 管理器启动中的 `id`、`echo`、`cd`、`pm/cmd` 查询等正常放行；
- `umount` 放行，避免打断管理器挂载流程；
- `mount` 只拦截危险的 `remount` 到受保护路径；
- `/data/adb` 管理器自身目录允许维护；
- 兜底包装器只让 root 工具域进入 guard，普通 App / 非 root 进程直接执行公开原版程序；
- 管理器未 overlay 模块时，永久版也能在 SELinux Enforcing / Permissive 下自行兜底挂载。

### 7. 管理器未挂载时的自动兜底

当 Root 管理器没有把模块挂载到 `/system/bin` 时：

- 自动接管 `/system/bin/toybox` 以及 `pm`、`cmd`、`mke2fs`、`sgdisk`、`find`、`mount`、`mv` 等命令；
- 将公开原版程序放到非 root 可访问路径并设置 `system_file` 标签；
- 普通 App / 非 root 进程走原版程序，不影响正常使用；
- 卸载时完整解除所有兜底绑定并恢复原系统程序。

### 8. 永久 Root 版 / 临时 Root 版

- **永久 Root 版**：适用于 KernelSU / Magisk / APatch 等常规 Root 环境，开机自动加载。
- **临时 Root 版**：适用于 KernelSU late-load / 热安装 / 临时提权环境，自行 bind 接管，不依赖管理器 overlay，支持软重启恢复，激活时自动停用旧的永久版模块。

### 9. 内核攻击面只读审计

`kernel-guard.sh` 在激活时记录：

- SELinux 模式
- 块设备只读锁数量
- `kptr_restrict`、`dmesg_restrict`、`perf_event_paranoid`、`unprivileged_bpf_disabled`、`modules_disabled` 等 sysctl
- `/dev/mem`、`/dev/kmem`、`/dev/port`、`/dev/kmsg`、`/proc/kcore`、debugfs/tracing 等明显攻击面

审计只写日志和状态文件，不修改内核参数、SELinux 或系统设备权限。

### 10. 弹窗与日志

- 弹窗 APK：`com.youlong.shieldpopup`
- 拦截日志：`shield.log`
- 内核审计记录：`kernel_audit.txt`
- 每次拦截写入 `BLOCKED` 记录，包含时间、uid、pid、命令和参数

## 安装与使用

永久 Root 版：

1. 在 Root 管理器中选择模块 ZIP 安装；
2. 重启设备；
3. 重启后模块自动挂载并生效。

临时 Root 版：

1. 先通过临时提权工具取得当前开机的临时 Root；
2. 在支持热安装的 KernelSU 管理器中安装对应模块 ZIP；
3. 热安装成功会显示激活状态；旧版环境可按临时版说明使用软重启。

安装后可通过日志确认状态：

```sh
cat /data/adb/youlong_shield/shield.log
cat /data/adb/youlong_shield/kernel_audit.txt
```

临时 Root 版对应路径为 `/data/adb/youlong_shield_temp/`。

## 验证与构建

```powershell
python build_zip.py
python build_temp_zip.py
python tests/temp_module_contract_test.py
```

仓库包含自动构建与静态契约 CI。发布包放在 `dist/`，签名说明见 [SIGNING.md](SIGNING.md)。

## 保护边界

本模块主要覆盖经过系统命令包装的格机/清数据脚本，以及 SELinux/块设备只读层能够约束的访问。以下情况不在用户态模块的绝对保证范围内：

- 原生 ELF / 直接 `open`、`write`、`ioctl`、`syscall` 或 `app_process` 绕过命令包装；
- 通过 `/data/adb/.../busybox`、原版 `toybox` 等绝对路径直接执行未包装程序；
- `echo >`、`cat >`、`cp`、`tee`、`sed -i`、Python/Perl 等非包装路径写入；
- Android Binder / 系统 API 发起的恢复出厂、卸载、清数据；
- Recovery、fastboot、EDL、OTA 等系统级或离线操作；
- SELinux 为 Permissive、规则未加载、非 `su` 域；
- 内核漏洞直接获得内核读写能力；
- root 进程主动 `umount` 解除只读挂载或修改系统防护。

## 许可

Apache License 2.0，见 [LICENSE](LICENSE)。
