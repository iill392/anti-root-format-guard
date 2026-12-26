# 游龙防格机模块（主模块 v1.10.11 · 永久 Root）

适用于已永久 Root（KernelSU / Magisk / APatch）的 Android 设备：模块由 Root 管理器在开机时自动挂载，重启后持续生效。

开源仓库：<https://github.com/iill392/anti-root-format-guard>  
仓库内 `dist/` 放当前已构建发布包；根目录的 ZIP 是本地构建输出（不提交）。签名说明见 [SIGNING.md](SIGNING.md)，64 位 AVD 验证见 [AVD-64bit验证报告-v1.10.10.md](AVD-64bit验证报告-v1.10.10.md)。

## 安装包

- `游龙安全护盾-v1.10.11.zip` — 588,060 字节，SHA256 `E835C4AEAFE4355E69755BDFE0E430B37C812685F9DB7F13F20A91759DFBE42A`
- module id：`youlong_shield`；name：`游龙防格机模块`；author：`游龙`

安装：在 KernelSU / Magisk / APatch 管理器里选择安装该 zip，安装完成后正常重启。

### v1.10.11：增加内核攻击面只读审计（不改内核参数/不影响现有拦截）

- 新增 `kernel-guard.sh`，永久版 `service.sh`、临时版 `start.sh` 激活时自动执行；只读取状态并写入 `kernel_audit.txt` 与 `shield.log`，**不修改 SELinux、sysctl、设备节点或内核**。
- 审计内容：SELinux 模式、块设备只读锁数量、`kptr_restrict`/`dmesg_restrict`/`perf_event_paranoid`/`unprivileged_bpf_disabled`/`modules_disabled`/`unprivileged_userfaultfd` 等 sysctl、`/dev/mem`、`/dev/kmem`、`/dev/port`、`/dev/kmsg`、`/proc/kcore`、debugfs/tracing 等明显攻击面。
- 64 位 AVD 实测：永久版 `kernel_audit.txt` 记录 `kernel-guard=readonly-audit`、`selinux=Enforcing`、`block_readonly_locks=116`；现有兜底、彩色拦截、终止脚本（root `rm` 返回 137）和卸载清理全部正常。临时版完整 E2E **PASS=100 FAIL=0**。
- 边界：该脚本是**只读审计**，不是内核漏洞拦截器；真正阻挡内核漏洞需要平台级 LSM/eBPF/内核 lockdown，用户态模块无法保证拦住任意内核 R/W 漏洞。

### v1.10.10（历史）：干净 64 位 AVD 多模式适配验证

- 新建干净 64 位 Android 16 AVD：`ShieldReal_API36_64`（Pixel 7、`system-images;android-36;google_apis;x86_64`、`uname -m=x86_64`、`ro.product.cpu.abilist=x86_64,arm64-v8a`）。
- 永久版在 **不模拟管理器 overlay** 的情况下分别验证：
  - SELinux Enforcing：兜底自动挂载 `/system/bin/toybox/pm/cmd`；KSU/libsu 启动命令全部正常；KernelSU Manager 冷启动后 `topResumedActivity=me.weishu.kernelsu/.ui.MainActivity`，启动前后 `shield.log` 的 `BLOCKED` 增量 `0`；root `rm` 探针返回 `137` 并输出彩色拦截文案；UID 2000 的 `rm`、`pm path android` 正常；卸载后 toybox/cmd 恢复 ELF、pm 恢复脚本、块锁 0、公开目录和状态目录移除。
  - SELinux Permissive：兜底同样生效，root `rm`、`dd of=/dev/block/by-name/...` 均返回 `137` + 彩色拦截文案，UID 2000 `pm path android` 正常；恢复 Enforcing 后卸载清理完成。
- 修复 `service.sh` 在管理器 overlay 模式下复制公开 `pm/cmd` 后未设置 `system_file` 标签的问题，避免部分 Enforcing 设备普通 App 调用包装命令失败。
- 临时版 v1.10.10-temp.1 在同一干净 64 位 AVD 运行完整 E2E：**PASS=100 FAIL=0**。
- 完整记录见 [AVD-64bit验证报告-v1.10.10.md](<E:/防格机/AVD-64bit验证报告-v1.10.10.md>)。

### v1.10.9（历史）：修复部分手机永久版兜底不生效（Enforcing 无 overlay 场景）

- 原因：永久版原先依赖 Root 管理器把模块 overlay 到 `/system/bin`；当管理器未挂载/部分挂载时，旧 `mount-fallback.sh` 在 Enforcing 下直接退出，导致 `rm/dd/wipefs` 全部走原版，表现为“完全没有任何拦截”。
- 修复：重写永久版兜底，使其在 Enforcing / Permissive 都可用；把原版 toybox/pm/cmd 等复制到 `/data/local/tmp/youlong` 并设置 `system_file` 标签；统一 `app-wrap` 只让 root 工具域（su/ksu/magisk/apatch）进入 guard，普通 App/非 root 直接走公开原版，避免连累系统。
- 永久版兜底现在也接管 `/system/bin/toybox`，可拦截 `toybox rm/dd/wipefs/mount` 等子命令；同时补齐 `pm/cmd/mke2fs/sgdisk/find/mount/mv` 等绑定。
- 卸载脚本补齐对 pm/cmd/find/mv/mount 等全部兜底绑定的解除，避免卸载后残留绑定影响 Root 管理器或后续安装。
- AVD（Enforcing、**不模拟管理器 overlay**）实测：永久版 `service.sh` 自动启用兜底，`/system/bin/toybox` 和 `/system/bin/pm` 出现包装标记；`rm -rf /system/...` 返回 137 并输出彩色拦截文案；UID 2000 执行 `rm`、`pm path android` 正常；卸载后 toybox/cmd 恢复 ELF、pm 恢复脚本、块锁 0、绑定 0。临时版完整 E2E **PASS=100 FAIL=0**。

### v1.10.8（历史）：修复停止脚本后终端彩色提示丢失

- v1.10.7 先 `kill -9` 发起脚本、后打印彩色提示；`su -c "sh 脚本"` 场景下父脚本/终端管道先结束，`guard.sh` 再写 stdout 会丢失或遇到 EPIPE，终端看不到彩色拦截文案。
- v1.10.8 调整顺序：先写 `BLOCKED` 日志、拉起弹窗、输出 12 色轮换的彩色终端提示，最后再终止发起脚本并返回 126。静态契约已断言彩色 `printf` 位于 `stop_attacker_script` 之前。
- AVD 实测完整 E2E **PASS=98 FAIL=0**，拦截输出仍包含固定文案；实测命令子 shell/发起脚本被终止返回 137。

### v1.10.7（历史）：命中拦截后直接终止发起脚本（防 `set +e` 脚本继续执行）

- 旧行为：`guard.sh` 只返回 `126` 并弹窗；像 `小凡.sh` 这样开头 `set +e` 的脚本会忽略返回码，继续执行后面的 dd/wipefs/reboot。
- 新行为：`guard.sh` 命中拦截后，沿父进程链查找最近的非交互 `sh/mksh/ash/dash/busybox` 脚本或 `sh -c` 子 shell，直接 `kill -9` 该脚本进程；不杀交互式登录 shell、Root 管理器 App、系统守护进程。脚本后续行不会执行。
- 模块自身脚本（`customize.sh`、`service.sh`、`post-fs-data.sh`、`uninstall.sh`、`mount-fallback.sh`）内部清理改用 `$MODDIR/real/toybox` 原版二进制，避免清理自身受保护状态目录时被自己的 guard 终止。
- AVD 实测：危险命令被拦截后子 shell 返回 `137`；测试用 `set +e` 脚本在第一条 `rm -rf /data/system/...` 被拦后立即终止，后续 `dd`/`echo` 均未执行；热覆盖安装、软重启恢复、卸载全部正常。临时版完整 E2E **PASS=98 FAIL=0**；永久版 `customize/post-fs-data/service/uninstall` 返回 0，116 个块锁建立/释放。
- 边界：该机制只对经过命令包装并被 `guard.sh` 检出的 shell 脚本/子 shell 生效；`VT内核.sh` 解包出的原生 arm64 ELF 直接做系统调用，不经过 guard，不能靠该机制终止。

### v1.10.6（历史）：针对 `小凡.sh` 清数据/毁引导脚本加固

- 复现视频/脚本命令链：`mount -o rw,remount` → `find /data ... -exec rm` → `rm -rf /data/media/0/*`、`/data/tombstones`、`/data/dalvik-cache/*`、`/sdcard/*` → `dd of=/dev/block/by-name/*` → `wipefs -a /dev/block/sd*`。
- 旧规则只保护 `/data`、`/sdcard`、`/storage/emulated/0` 的**根路径**，子路径（如 `/data/media/0/DCIM`、`/data/tombstones/x`、`/sdcard/DCIM/camera`）会被放行；v1.10.6 改为保护 `/data`、`/storage`、`/sdcard`、`/cache`、`/metadata`、`/system`、`/vendor`、`/product`、`/odm`、`/system_ext`、`/boot` 的**全部后代**，仅保留 `/data/adb`（模块自身目录除外）和 `/data/local/tmp` 给 Root 管理器/临时文件维护。
- `mount` 重新纳入拦截：只拦 `mount ... remount` 到受保护挂载点；`umount` 继续放行给 Root 管理器启动流程，避免影响 Magisk/KernelSU。
- 永久版补齐 `system/bin/mount`、`system/bin/find`、`system/bin/mv` 包装（之前缺少，overlay 下会直接走原版 toybox）；临时版统一包装器同步拦截 `mount`。
- `find ... -exec rm`、`dd of=/dev/block/by-name/*`、`wipefs -a` 继续由 guard 拒绝并返回 126；`wipefs` 在无该命令的环境返回 127，无法执行破坏。
- AVD 回归新增 9 条 `小凡.sh` 探针（`/sdcard`、`/storage/emulated/0`、`/data/media/0`、`/data/tombstones`、`/data/dalvik-cache`、`mount remount`、`dd by-name`、`wipefs`、`find -exec rm`），临时版完整 E2E **PASS=96 FAIL=0**。

### v1.10.5（历史）：对照 KSU v3.2.5 + libsu 6.0.0 源码封死启动链

- KernelSU 管理器启动链：`KsuCli.install()` → `libksud.so debug su` → `grant_root()` → `exec("sh")`；libsu `ShellImpl.shellCheck()` 只向 root shell 发送 `echo SHELL_TEST`、`id`、`cd <cwd>`；随后执行的是绝对路径原生 `libksud.so install --libadbroot ...`，不经过 `guard.sh`。管理器 JNI 直接走内核超级调用，也不经过命令包装。`id`、`echo`、`cd` 均不在 `is_guarded` 列表。
- 理论上唯一剩余入口是 `/system/bin/toybox` 包装器要正确执行非拦截命令（如 `id`）以及 `pm/cmd` 原始副本不能是旧包装脚本。v1.10.5 加固：`guard.sh` 的 `run_real` 增加 `_real_script_clean`，任何含 `youlong_shield` / `YULONG_TEMP_WRAPPER_V1` 标记的脚本都不会被当成原版执行，并增加公开原版候选路径，杜绝 exec 递归；永久版 `customize.sh` 改用与临时版一致的严格 `save_real`，覆盖安装不会被旧包装污染备份。
- 安装阶段立即清理旧版残留看门狗：永久版、临时版 `customize.sh` 一开始就 `pkill -9 -f` 旧 `watchdog.sh` / `wd-worker.sh` / `kernel-watch.sh` 并清 PID 文件，避免“装完还没重启，旧看门狗进程仍在内存里继续弹窗”。
- AVD 回归新增 KSU/libsu 启动链模拟：`/system/bin/id`、`sh -c 'echo SHELL_TEST; id; cd /data/local/tmp'`、`cmd package path android` 全部成功，且启动链前后 `shield.log` 的 `BLOCKED` 计数保持 0；临时版完整 E2E **PASS=87 FAIL=0**。

### v1.10.4（历史）不再误拦 Root 管理器的启动/维护命令

- 真机视频定位：管理器停在启动页期间反复弹出拦截窗，而 v1.10.3 已无看门狗/`kernel-watch`，弹窗只可能来自 `guard.sh` 的 `reject`，说明命令层误拦了 Root 管理器自身的启动/维护命令。
- 对照 Magisk 官方源码确认：管理器启动会执行 `app_init → mount_partitions`，其中包含 `umount /system`、`umount -l /system` 等正常维护命令；旧 `guard.sh` 的 `umount /system` 规则直接返回 126 并弹窗，导致该启动脚本中断/重试，表现为卡第一屏、反复弹窗。旧版还保护 `/data/adb`、`/data/adb/modules` 及管理器自己的 `/data/adb/magisk|ksu|apatch`，会误伤管理器清理/更新自身文件。
- 修复：`mount`/`umount` 不再进入拦截（它们不会直接擦除数据，重启即可恢复）；根管理器维护目录 `/data/adb/magisk`、`/data/adb/ksu`、`/data/adb/apatch`、`/data/adb/modules` 及 `/data/adb` 普通路径不再被 `rm/mv/dd` 误拦。仍保留真正毁灭级拦截：`/data` 整棵、`/data/system`、`/data/data`、`/data/user`、`/sdcard`、`/system` 关键目录、块设备写入、`mkfs/wipefs/fdisk/parted/sgdisk`、受保护应用卸载/清数据。模块自身目录仍受保护。
- AVD 临时版 v1.10.4 完整 E2E 实测 **PASS=81 FAIL=0**，已加入“root 清理 `/data/adb` 下非关键路径放行”回归用例并通过。

### v1.10.3（历史）删除看门狗和后台轮询弹窗

- 需求调整：只保留防格机拦截能力，不再常驻看门狗。
- 已从永久版和临时版删除 `watchdog.sh`、`wd-worker.sh`、`kernel-watch.sh`：开机/激活后不启动任何轮询守护进程，不再有后台定时弹窗、SELinux 策略重载或 AVC 轮询。
- 保留核心拦截：`guard.sh` 命令层、`system/bin` 包装、`sepolicy.rule`（由 Root 管理器在开机时加载）、`kblock.sh` 一次性块设备只读锁、真正的拦截弹窗。
- 升级保护：永久版 `service.sh` 和临时版激活流程会清理旧版可能残留在内存里的看门狗进程；临时版热升级先 `kill` 旧 `watchdog/wd-worker/kernel-watch` 再挂新包装。
- AVD 实测：临时版 v1.10.3 完整 VM E2E **PASS=80 FAIL=0**；静置 11 秒挂载数不变、全程 `watchdog/wd-worker/kernel-watch` 进程数均为 0。永久版 v1.10.3 在 AVD 验证 `customize/service/uninstall` 返回 0，116 个块锁建立/释放，旧看门狗残留进程被 `service.sh` 清理。

### v1.10.2（历史）Permissive overlay 看门狗循环修复

- **AVD 复现**：在 Android 16 x86_64 AVD 中模拟“管理器 overlay 已把 `/system/bin/rm` 换成本模块包装，但 `/system/bin/toybox` 仍是原版”，并把 SELinux 切到 Permissive。旧 `wd-worker.sh` 24 秒内触发 2 次 `防护挂载丢失，已自动恢复` 弹窗；`mount-fallback.sh` 因检测到 `/system/bin/rm` 已是本模块包装而直接退出，但看门狗只看 `toybox`，于是每 5 秒重试、每 10 秒弹窗。Root 管理器打开时会被这层弹窗不断抢前台，看起来就是“所有管理器都打不开、一开就弹拦截窗”。
- **修复**：看门狗在 Permissive 下先确认 `toybox` 和 `rm` 都没有本模块标记才调用兜底；管理器 overlay 正常时直接判定已接管，不再重试/弹窗。兜底失败、SELinux 恢复失败、块锁/策略/挂载告警等自动恢复类通知统一按类别冷却 10 分钟，只有实际恢复成功才记成功日志。修复版同一 24 秒 AVD 测试为 0 次弹窗。

### v1.10.1（历史）循环弹窗 / Root 管理器被卡住

- **根因**：`wd-worker.sh` 在检测到 `/sys/fs/selinux/policy` 哈希变化后调用 `ksud sepolicy apply`。重新加载规则本身会再次改变 live policy 哈希，但旧代码记录的是**重载前**的哈希；于是下一轮又判定“策略被改动”，再次重载、再次弹窗，形成每轮约 10 秒的死循环。重载策略期间 Root 管理器请求会被反复打断/超时，弹窗又不断抢前台，看起来就是“Root 管理器打不开 + 一直弹防格机窗”。
- **修复**：重载完成后重新读取 `/sys/fs/selinux/policy` 的哈希并作为基线，彻底断开自激循环。临时 Root 版同步修复。
- **复现与验证**：AVD 中用会在每次 `sepolicy apply` 时真实改动 live policy 的替身 `ksud` 复现：旧逻辑每约 11 秒重载一次（16:34:55、16:35:06、16:35:17、16:35:28 连续增长）；换用修复后的 `wd-worker.sh` 后，一次外部策略变化只触发一次重载，30 秒内不再复发。

## 功能

1. **命令层拦截**（`guard.sh` + `system/bin/` 包装）
   - 拦截危险 `rm / rmdir / dd / shred / mkfs* / mke2fs / mkswap / wipefs / fdisk / parted / sgdisk / gdisk / format / flash / erase / mount / umount` 等，以及关键路径（`/data/system`、`/data/data`、`/data/user`、`/data/app`、`/data/vendor`、`/data/misc/keystore` 等）的写/删/改名
   - 命中时：返回 rc=126、弹窗 `游龙防格机已阻止此威胁`、`shield.log` 记录，并输出彩色命令行提示 `游龙安全护盾提醒您: 检测到危险行为，已被游龙安全护盾拦截`
   - `guard.sh --selftest` 共 48 项自检
2. **SELinux 规则**（`sepolicy.rule` 共 78 条）
   - 对 `su` 域限制系统/应用数据目录与块设备的写、删、读；在 AVD Android 16 x86_64 Enforcing 上验证 78 条全部成功、0 失败
3. **块设备只读锁**（`kblock.sh` + `bin/roblock` / `bin/roblock-x86_64`）
   - 对 `/dev/block` 下块设备节点做只读绑定挂载，阻止直接写块设备
4. **指定应用防卸载**（`system/bin/pm`、`system/bin/cmd` 包装 + `guard.sh: check_pkg_remove`）
   - 受保护包名：`com.youlong.tool`、`com.youlong.hd`
   - 拦截 `pm uninstall`、`pm uninstall --user 0`、`pm uninstall-system-updates`、`pm uninstall-existing`、`pm delete`、`pm clear`，以及 `cmd package` 对应子命令
   - 放行 `pm list`、`pm path`、`cmd package path` 以及卸载其他包；非 root 调用直接透传原版 `pm/cmd`
   - 可在 `/data/adb/youlong_shield/protected_pkgs.txt` 每行追加一个受保护包名
5. **弹窗与启动**
   - `mount-fallback.sh` 在 permissive / 管理器未 overlay 时用 bind + 公共原版副本兜底接管 toybox 及非 toybox 命令
   - 弹窗 APK：`com.youlong.shieldpopup`（`popup/` 源码与预编译 `popup/popup.apk`，安装时拷到 `/data/local/tmp` 后 `pm install -r`）
   - v1.10.3 起无常驻看门狗/后台轮询；只有真正拦截到危险命令或块设备/卸载保护命中时弹窗

## 验证

### 自检脚本

`youlong_test.sh` 是永久 Root 主模块 v1.10.x 的自检脚本：

```sh
adb push E:\防格机\youlong_test.sh /data/local/tmp/youlong_test.sh
adb shell su -c "sh /data/local/tmp/youlong_test.sh"
```

或在手机终端 `su` 后：

```sh
sh /data/local/tmp/youlong_test.sh
```

- 结果同时保存到 `/data/local/tmp/youlong_test_result.txt`
- 只使用不存在的路径做拦截探针；真实 `pm uninstall` 测试有安全门（包装已接管 + rm 探针 rc=126 + guard 直接拦截通过才会执行）
- 会触发多次拦截弹窗，点“好的”或等 6 秒自动关闭，属正常
- 预期：`FAIL=0`；重启后再运行一次仍 `FAIL=0` 即验证永久 Root 下开机自动加载正常

MuMu（KernelSU、Permissive、主模块 v1.10.0）实测：`PASS=27 FAIL=0 WARN=1`（唯一 WARN 是 SELinux=Permissive），重新安装并连续重启两次后复测结果一致。

AVD（Android 16 x86_64、Enforcing）v1.10.3 实测：临时版 E2E `PASS=80 FAIL=0`；永久版验证启动/卸载与旧看门狗清理；116 个块设备只读锁；无任何看门狗进程。历史 v1.10.0 的 `PASS=29` 曾包含看门狗存活检查，v1.10.3 已不再启动看门狗。

### 手动验证要点

```sh
su
getenforce
grep '^version' /data/adb/modules/youlong_shield/module.prop
sh /data/adb/modules/youlong_shield/guard.sh --selftest | tail -2
rm -rf /data/system/__youlong_probe_test; echo "rc=$?"   # 期望 126 + 彩色提示 + 弹窗
pm uninstall com.youlong.tool; echo "rc=$?"               # 期望 126；只在确认模块已接管后运行
pm path com.youlong.tool; pm path com.youlong.hd          # 应仍返回 base.apk 路径
```

## 已知限制

- 命令层只覆盖已包装的命令与 `pm/cmd`；绕过包装直接调用 `app_process`、应用内 binder 自行卸载不在命令层范围
- SELinux 规则只在 Enforcing 生效；若 `su` 域为 permissive，内核层规则不强制
- 应用被系统真正卸载后不会自动重装（未实现 APK 备份/自愈）
- 模块依赖永久 Root 管理器开机挂载；未 Root 或不能挂载 `/system/bin` 的环境无法使用
- `youlong_test.sh` 尚未在真机 Enforcing 上运行验证，只在 MuMu Permissive 与 AVD 模拟环境完整跑通

## 性能与资源（v1.10.3）

- 无常驻看门狗/工作进程：v1.10.3 已删除，空闲时没有后台轮询开销
- 包装命令每次多一次 shell 启动：100 次包装 `rm -f` 约 9 秒（模拟器）；日常 App/UI 不经过命令包装，不受影响
- 开机时块设备只读锁一次性执行（AVD 约 5 秒）

## 目录结构

- `module/`：主模块源码（`guard.sh`、`kblock.sh`、`mount-fallback.sh`、`customize.sh`、`service.sh`、`post-fs-data.sh`、`uninstall.sh`、`sepolicy.rule`、`system/bin/*`、`bin/*`、`app/popup.apk`、`module.prop`、`META-INF/`）
- `popup/`：弹窗 APK 源码、资源与构建脚本 `build_popup.ps1`
- `build_zip.py`：打包主模块（输出 `游龙安全护盾-v1.10.11.zip`）
- `youlong_test.sh`：永久 Root 自检脚本
- `tests/`、`tools/`：内核层/挂载/AVD 模拟相关测试脚本与 `roblock.rs`

## 临时 Root 版（独立模块）

月虹提权助手 / DirtyFrag（KernelSU late-load）环境下请使用单独的临时 Root 版；v1.10.3 双版本均已删除看门狗和后台轮询弹窗，只保留拦截与一次性启动。

- 安装包：`游龙安全护盾-临时Root版-v1.10.11-temp.1.zip`
- module id：`youlong_shield_temp`（独立于 `youlong_shield`）
- 特性：不依赖 `post-fs-data.sh` 或管理器 overlay，安装时热生效（新版 KernelSU），支持软重启、自动停用旧模块；v1.10.3 起不再启动看门狗。
- 详细原理、安装、验证与已知限制见 `README-临时Root版.md`。
