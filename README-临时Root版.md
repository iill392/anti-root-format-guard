# 游龙安全护盾 · 临时 Root 版

独立模块，不复用永久 Root 版的 module id。目标环境：月虹提权助手等工具通过 DirtyFrag（CVE-2026-43284）/ KernelSU late-load 得到当前开机有效的临时 Root 后，直接安装本模块即可使用；完整重启后临时 Root 失效，重新提权后由管理器的 late-load 流程自动加载本模块。

- 安装包：`游龙安全护盾-临时Root版-v1.10.11-temp.1.zip`
- 大小 / SHA256：610,372 字节 / `F0DF94CCCFF5B2C78788DA7ECBA30BE4E1C4C1A5652B41C6F7AA04295B0C34C7`
- module id：`youlong_shield_temp`
- 运行目录：`/data/adb/modules/youlong_shield_temp`、`/data/adb/youlong_shield_temp`
- 公开原版程序：`/data/local/tmp/youlong_shield_temp`
- 私有挂载暂存点：`/dev/.youlong_shield_temp`（仅当前开机有效）

## 调研结论：为什么旧模块在临时 Root 下不加载

1. 月虹提权助手本身是提权工作台，DirtyFrag VR 路线基于 DirtyFrag（CVE-2026-43284），最后把所选 KernelSU 管理器的 `libksud.so` 作为 `ksud late-load` 调起来；它给的是**当前内核运行期内**的 KernelSU 环境，不是开机时的 Magisk/永久 KernelSU 启动环境。参考：[月虹源码仓库](https://github.com/qq2070006042-create/yuehong-privilege-assistant)、[DirtyFragX 说明](https://github.com/dugongzi/DirtyFragX)。
2. 上游 KernelSU 的 `late-load.rs` 顺序是：`late-load.sh` → 元模块挂载 → `post-mount.sh` → `service.sh` → `boot-completed.sh`，**没有执行 `post-fs-data.sh`，也没有 permanent-root 那种开机早期的模块 overlay 阶段**。参考：[KernelSU late_load.rs](https://github.com/tiann/KernelSU/blob/main/userspace/ksud/src/late_load.rs)、[Temp Root 模块兼容说明](https://github.com/fynks/awesome-temporary-root/blob/main/docs/modules/index.md)。
3. 旧模块的包装器要等 post-fs-data / overlay 才落到 `/system/bin`；兜底 `mount-fallback.sh` 又只在 Permissive 下运行。月虹激活完会恢复 SELinux Enforcing，所以旧模块在真机临时 Root 下只剩 `service.sh` 的部分逻辑，命令层没有接管，`post-fs-data.sh` 的清理也没有执行。
4. 旧兜底把 `$STATE/toybox-wrap` 放在 `/data/adb` 下。即使强行在 Enforcing 下 bind，普通进程也读不到这个包装脚本；且脚本对非 root 的 `rm` 等命令也会转进 `/data/adb/.../guard.sh`，在真机 Enforcing 下会出错。

## 新模块怎么改的

- **独立身份**：`youlong_shield_temp`，状态目录、公开目录、暂存目录、日志、PID 全部独立。
- **支持热安装**：`customize.sh` 设置 `MODULE_HOT_INSTALL_REQUEST=true`、`MODULE_HOT_RUN_SCRIPT=hot-run.sh`。新版 KernelSU / KernelSU-Next 在 `ksud module install` 结束后直接执行 `hot-run.sh`，当前这次开机立即生效，不用重启。
- **覆盖全部 late-load 生命周期**：
  - `late-load.sh`：每次重新提权后执行，不依赖 `post-fs-data.sh`。
  - `post-fs-data.sh`：兼容软重启后 KernelSU 重新触发 post-fs-data 的流程。
  - `post-mount.sh`：元模块（OverlayFS / Magic Mount 等）挂完后确认包装仍在最上层。
  - `service.sh`、`boot-completed.sh`：幂等补挂载、一次性块设备只读锁、补装弹窗；v1.10.3 起不启动任何看门狗或后台轮询。
  - `emulated-soft-reboot.sh`：KernelSU 模拟软重启前清理旧版看门狗残留并解除本模块挂载，避免旧进程占着公开程序导致 `umount` 失败。
- **不依赖管理器 overlay**：启动阶段自行 bind `/system/bin/toybox`、`pm`、`cmd`、`mke2fs`、`sgdisk` 等；Enforcing / Permissive 都启用。
- **避免 shared 挂载递归**：Android 的 `/data` 是 shared 挂载，直接从 `/data` 多次 bind 会被内核传播出成倍挂载。临时版先把模块目录私有 bind 到 `/dev/.youlong_shield_temp` 并 `mount --make-private`，再从私有视图 bind 到 `/system/bin` 和公开目录。实测热更新从 14 层只增到 27 层，软重启/卸载能全部收回，不会指数增长。
- **统一包装器、只拦 root 工具域**：`wrappers/wrap.sh` 让 `u:r:su:s0`、`u:r:ksu:s0`、`u:r:magisk:s0`、`u:r:apatch:s0` 的 root 命令进入 `guard.sh`；普通用户、init 等其他 root 域直接执行原始程序。公开原版程序来自模块里的 `real/`（bind 到 `/data/local/tmp/youlong_shield_temp`），普通 shell 也能正常执行 `ls/rm/mke2fs/sgdisk/pm`。
- **v1.10.3 删除看门狗**：从临时版删除 `watchdog.sh`、`wd-worker.sh`、`kernel-watch.sh`，激活后不再启动任何后台守护或轮询弹窗；只保留真正的命令拦截弹窗。热升级时旧版残留的看门狗进程会先被清理。
- **v1.10.4 修复管理器误拦**：真机视频显示管理器卡启动页时反复弹窗，v1.10.3 已无后台轮询，弹窗只能来自 `guard.sh`；对照 Magisk 源码确认其启动会执行 `umount /system` 等维护命令，旧规则把它拦截并弹窗。现放行 `mount/umount` 及 `/data/adb` 下管理器自身维护命令，只拦真正毁灭级目标（详见永久版 README）。
- **v1.10.5 KSU 启动链加固**：核对 KSU v3.2.5 + libsu 6.0.0 源码，管理器启动只发送 `echo/id/cd` 和原生 `libksud.so`，不经过 guard；补上 `pm/cmd` 原始副本防递归校验、公开候选备份、安装时立即清理旧看门狗，并用 AVD 模拟 KSU/libsu 启动链确认 `BLOCKED=0`。
- **v1.10.6 针对 `小凡.sh` 加固**：递归保护 `/data`、`/storage`、`/sdcard`、`/cache`、`/metadata`、`/system` 等全部后代；重新拦截危险 `mount remount`（仍放行 `umount`），临时包装器同步拦截 `mount`。AVD 新增 9 条对应探针，完整 E2E **PASS=96 FAIL=0**。
- **v1.10.7 拦截后终止发起脚本**：命中 guard 时沿父进程链找到最近的非交互脚本/`sh -c` 子 shell 并 `kill -9`，解决 `set +e` 脚本忽略 126 继续执行的问题；交互式 shell/Root 管理器不受影响。模块自身脚本改用原版 toybox 做内部清理，避免自我终止。AVD E2E **PASS=98 FAIL=0**。
- **v1.10.8 修复彩色提示丢失**：先输出 12 色轮换的终端拦截文案并拉起弹窗，再终止发起脚本，避免父脚本/终端管道先结束导致彩色提示写不出去；AVD E2E **PASS=98 FAIL=0**。
- **v1.10.9 永久版兜底修复**：临时版自身逻辑未变；主要修复永久版在 Enforcing 且管理器未 overlay 时兜底不生效的问题。AVD E2E 最终 **PASS=100 FAIL=0**。
- **v1.10.10 64 位 AVD 验证**：新建干净 64 位 Android 16 AVD `ShieldReal_API36_64`，永久版在 Enforcing/Permissive、不模拟管理器 overlay 的条件下验证兜底、拦截、Root 管理器启动、普通进程透传和卸载恢复；临时版完整 E2E **PASS=100 FAIL=0**。
- **v1.10.11 内核攻击面只读审计**：新增 `kernel-guard.sh`，只记录 SELinux/块锁/危险设备节点/sysctl，不修改内核或系统设置；64 位 AVD E2E **PASS=100 FAIL=0**，永久版审计文件正常生成且现有拦截/清理不受影响。
- **旧模块共存**：激活时停掉旧 `youlong_shield` 的旧看门狗残留并创建它的 `disable` 标记（文件不删）；若是本模块创建的 `disable`，卸载临时版时会自动撤掉，恢复旧模块。
- **卸载清理**：清理旧看门狗残留和一次性 kblock 子进程、按“先 `/system/bin`、后公开目录和暂存点”的顺序解除全部 bind，并释放 `roblock` 的块设备只读锁。
- **核心防护保留**：命令层、`sepolicy.rule`、块设备只读锁、防卸载包名、弹窗、自检均保留；路径为临时版。
- **历史问题说明**：v1.10.1 曾修复 `wd-worker` 重载 SELinux 后记录旧哈希导致的自激循环；v1.10.2 曾修复 Permissive overlay 下看门狗每 10 秒弹窗。v1.10.3 直接删除看门狗与后台轮询脚本，不再存在这类后台弹窗循环。

## 安装与使用

1. 用月虹提权助手等工具成功取得临时 Root，打开对应的 KernelSU / KernelSU-Next 管理器，确认处于工作 / 越狱模式。
2. 在管理器里安装 `游龙安全护盾-临时Root版-v1.10.11-temp.1.zip`。
   - 新版 KernelSU：安装日志出现 `result=OK mode=hot` 即已热生效，**不用重启**。
   - 旧版 KernelSU：变量不被识别时模块会留在 `modules_update`，此时点管理器的 **软重启**（或 `su -c '/data/adb/ksud soft-reboot'`），不要点完整重启。软重启保留 late-load 的内核模块，随后 `post-fs-data.sh` 会自行挂载。
3. 安装后如果怀疑没生效，可在 root 终端补一次激活：

```sh
su -c 'sh /data/adb/modules/youlong_shield_temp/action.sh'
```

4. 完整重启会清掉临时 Root，这是漏洞提权本身的性质；重新提权后 KernelSU 会再次执行本模块的 `late-load.sh`。

## 验证命令

```sh
# 1) 激活状态：result=OK
su -c 'cat /data/adb/youlong_shield_temp/status.txt'

# 2) 包装器是否在 /system/bin/toybox 上：应输出 1
su -c 'grep -c YULONG_TEMP_WRAPPER_V1 /system/bin/toybox'

# 3) 命令层拦截：应返回 126，并弹出拦截提示
su -c 'rm -rf /data/system/__youlong_temp_probe'; echo "rc=$?"

# 4) 安全命令放行：rc=0，文件消失
su -c 'touch /data/local/tmp/__yl_ok; rm -f /data/local/tmp/__yl_ok; echo rc=$?'

# 5) 块设备锁数量：应大于 0（本次 AVD 实测 116）
su -c "grep -c ' /dev/block/' /proc/mounts"

# 6) 原版 guard 自检：SELFTEST OK
su -c 'sh /data/adb/modules/youlong_shield_temp/guard.sh --selftest | tail -2'
```

## 本次实测

- **自动化 VM 端到端测试（最终 ZIP，Pixel 7 API 36 AVD / Android 16 / x86_64 / Enforcing）**：`tests/temp_root_vm_e2e_test.sh` 实测 **PASS=98 FAIL=0**。覆盖热激活、14 个挂载、116 个块锁、guard 自检、KSU/libsu 启动链模拟（`BLOCKED=0`）、`小凡.sh` 各阶段安全探针、拦截后子 shell/发起脚本被终止（rc=137，后续 `dd`/`echo` 未执行）、root 命令拦截与安全放行、UID 2000 原版程序、`service/boot-completed` 幂等、热覆盖安装（14→27）、模拟软重启 stop、`post-fs-data` 恢复 14、卸载清理。
- **无看门狗验证**：激活后、`service.sh`/`boot-completed.sh` 后、热覆盖安装后、软重启恢复后、卸载后，`watchdog.sh` / `wd-worker.sh` / `kernel-watch.sh` 进程数全部为 0；静置 11 秒临时挂载数保持 14 不变，没有后台重挂或轮询弹窗。
- **永久版 v1.10.3 AVD 冒烟**：`customize.sh`、`service.sh`、`uninstall.sh` 全部返回 0；启动 116 个块设备只读锁，卸载后释放为 0；用假 `watchdog.sh` 进程模拟旧版残留，`service.sh` 执行后被清理（killed）。
- **历史复现记录**：v1.10.1 修复的 SELinux 策略重载自激循环、v1.10.2 修复的 Permissive overlay 看门狗循环，均已在 AVD 中复现并验证；v1.10.3 起相关看门狗脚本整体删除，不再参与运行。

未在真机 KernelSU late-load 内核驱动上直接验证：AVD/MuMu 只验证了本模块脚本、挂载、SELinux 标签和清理逻辑；真机还需要月虹本身支持你的精确机型/内核/固件。AVD 的 `su` 域本身是 permissive，`sepolicy.rule` 的内核拒绝效果真机 Enforcing 仍需实机确认。

## 已知限制

- 模块本身不提供漏洞提权，也不保证任意机型兼容 DirtyFrag；能否提权由月虹和你的内核决定。
- 只支持有 KernelSU 兼容用户态阶段（`late-load.sh` / `post-fs-data.sh` / `service.sh`）或新版 ksud 热安装的环境；只有裸 uid=0 shell、没有 ksud 的环境需要自行运行模块目录下的 `start.sh`，且模块文件必须已在 `/data/adb/modules/youlong_shield_temp`。
- 和永久版一样，命令层只覆盖经过包装的命令；直接 syscall、应用内 binder、`app_process` 等绕过路径不在范围。
- 临时版与永久版共用弹窗包名 `com.youlong.shieldpopup`；两者同时启用会冲突，所以激活临时版会自动停用旧模块。
- ZIP 未做签名，按 KernelSU 模块正常安装方式使用；不同 KernelSU 分支若没有 `pkill`/`busybox`，会退化为普通 `pkill` 或拒绝私有挂载，绝不会在 shared 挂载上扩散绑定。

## 文件

- `module-temp/`：临时 Root 模块完整源码。
- `build_temp_zip.py`：构建临时 Root 版 ZIP。
- `tests/temp_module_contract_test.py`：静态契约与源码保护测试。
- `tests/temp_root_vm_e2e_test.sh`：虚拟机端到端测试脚本（AVD Enforcing v1.10.4 实测，见下文）。
- `module/`、`build_zip.py`、`游龙安全护盾-v1.10.0.zip`：原永久 Root 模块，未改动。
