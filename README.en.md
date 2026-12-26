# Youlong Anti-Format Guard

[简体中文](README.md) | [English](README.en.md)

An Android Root protection module designed to prevent bricking, data wiping, partition destruction, and destructive system tampering. It ships in a permanent-root edition and a temporary-root edition, with Root manager compatibility as a priority.

## Features

### 1. Command-layer interception

System command wrappers intercept destructive commands such as:

- Deletion / truncation: `rm`, `rmdir`, `shred`, `unlink`, `truncate`, `fallocate`
- Raw writes / formatting: `dd`, `mkfs.*`, `mke2fs`, `mkswap`, `wipefs`, `format`, `flash`, `erase`
- Partition tools: `fdisk`, `parted`, `sgdisk`, `gdisk`
- Batch destruction: `find ... -delete`, `find ... -exec rm/dd/wipefs ...`
- Dangerous mounts: `mount ... rw,remount` against protected mount points
- Protected packages: `pm` / `cmd package` actions such as `uninstall`, `clear`, `delete`

When a command is blocked, the module:

- prints a colored interception message in the terminal;
- shows an interception popup;
- writes a `BLOCKED` record to `shield.log`;
- terminates the originating non-interactive script or `sh -c` subshell so remaining wipe steps are not executed after a failed command.

### 2. Recursive protection for critical paths

The following paths and all of their descendants are treated as protected:

```text
/data        /data/system    /data/data      /data/app
/data/user   /data/media     /data/tombstones /data/dalvik-cache
/sdcard      /storage        /cache          /metadata
/system      /vendor         /product        /odm
/system_ext  /boot
```

Critical device nodes and system paths are also protected:

```text
/dev/block/*   /dev/disk/*   /dev/mmcblk*   /dev/sd*   /dev/nvme*   /dev/loop*
/proc/*        /sys/*
/system/bin/*  /system/framework/*  /vendor/lib*
```

Maintenance exceptions:

- normal paths under `/data/adb` (the module's own directories remain protected);
- normal paths under `/data/local/tmp` (the module's own public directory remains protected).

### 3. Script termination

Protection does more than return an error code:

- for an ordinary interactive root shell, only the current command is rejected;
- for a non-interactive script or `sh -c` subshell, the originating script is terminated on the first blocked command;
- this prevents a `set +e` script from continuing with `dd`, `wipefs`, `reboot`, and other later steps.

### 4. SELinux policy

Built-in SELinux rules are loaded by the Root manager at boot:

- restrict `su` from deleting, renaming, or overwriting system data, app data, media data, and related protected types;
- restrict privacy-sensitive reads of app and system data;
- restrict direct opening, reading, or writing of block devices.

The rules take effect when SELinux is in Enforcing mode.

### 5. Read-only block-device protection

At startup, block-device nodes under `/dev/block/*` are bind-mounted read-only to block direct writes to raw block devices. The locks are applied once by `kblock.sh`.

### 6. Root manager compatibility

Startup and maintenance paths of Magisk, KernelSU, and APatch are explicitly considered:

- manager startup commands such as `id`, `echo`, `cd`, `pm/cmd` queries, and `libksud.so` calls remain usable;
- `umount` is allowed to avoid interrupting manager mount workflows;
- `mount` only blocks dangerous `remount` operations on protected paths;
- normal maintenance under `/data/adb` is allowed;
- the fallback wrapper only routes root tool domains into the guard, while ordinary apps and non-root processes execute the public original binaries;
- when the manager does not overlay the module, the permanent edition can still install its fallback wrapper under both SELinux Enforcing and Permissive modes.

### 7. Fallback when manager overlay is unavailable

If the Root manager does not mount the module over `/system/bin`:

- the module takes over `/system/bin/toybox` and independent commands such as `pm`, `cmd`, `mke2fs`, `sgdisk`, `find`, `mount`, and `mv`;
- public original binaries are placed in a non-root-accessible location with `system_file` labels;
- ordinary apps and non-root processes use the original binaries normally;
- uninstallation removes every fallback binding and restores the original system commands.

### 8. Permanent-root and temporary-root editions

- **Permanent-root edition**: for regular Root environments such as KernelSU, Magisk, and APatch; loaded automatically on boot.
- **Temporary-root edition**: for KernelSU late-load, hot installation, and temporary-root environments; performs its own bind mounts, does not depend on manager overlay, supports recovery after emulated soft reboot, and disables an existing permanent edition automatically on activation.

### 9. Read-only kernel attack-surface audit

`kernel-guard.sh` records the following at activation:

- SELinux mode;
- number of read-only block-device locks;
- kernel sysctls such as `kptr_restrict`, `dmesg_restrict`, `perf_event_paranoid`, `unprivileged_bpf_disabled`, and `modules_disabled`;
- visible kernel/debug surfaces such as `/dev/mem`, `/dev/kmem`, `/dev/port`, `/dev/kmsg`, `/proc/kcore`, debugfs, and tracing.

The audit only writes logs and status files. It does not modify kernel parameters, SELinux, or system device permissions.

### 10. Popup and logs

- Popup APK: `com.youlong.shieldpopup`
- Interception log: `shield.log`
- Kernel audit status: `kernel_audit.txt`
- Every blocked operation is logged with time, uid, pid, command, and arguments.

## Installation and usage

Permanent-root edition:

1. Install the module ZIP from your Root manager.
2. Reboot the device.
3. The module mounts itself and becomes active after boot.

Temporary-root edition:

1. Obtain temporary root for the current boot with your temporary-root tool.
2. Install the temporary-edition ZIP in a KernelSU manager that supports hot installation.
3. Hot installation reports activation status; for older environments, follow the temporary-edition notes and use an emulated soft reboot if needed.

Check status and logs:

```sh
cat /data/adb/youlong_shield/shield.log
cat /data/adb/youlong_shield/kernel_audit.txt
```

For the temporary-root edition, logs live under `/data/adb/youlong_shield_temp/`.

## Build and tests

```powershell
python build_zip.py
python build_temp_zip.py
python tests/temp_module_contract_test.py
```

The repository includes CI for building the archives and running the static contract tests. Release archives are in `dist/`; see [SIGNING.md](SIGNING.md) for APK signing details.

## Protection boundaries

This module primarily covers destructive scripts that invoke wrapped system commands, together with access that SELinux and read-only block-device layers can constrain. It cannot absolutely guarantee protection against:

- native ELF binaries using direct `open`, `write`, `ioctl`, `syscall`, `app_process`, or similar paths;
- direct execution of unwrapped binaries via absolute paths such as `/data/adb/.../busybox` or an original `toybox`;
- shell redirection or non-wrapped tools such as `echo >`, `cat >`, `cp`, `tee`, `sed -i`, Python, or Perl;
- factory reset, uninstall, or data clearing through Android Binder/system APIs;
- Recovery, fastboot, EDL, OTA, and other system-level or offline operations;
- SELinux Permissive mode, unloaded policy rules, or non-`su` domains;
- kernel vulnerabilities that obtain arbitrary kernel read/write capability;
- a root process actively unmounting read-only bind mounts or disabling protections.

## License

Apache License 2.0. See [LICENSE](LICENSE).
