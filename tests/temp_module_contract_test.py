#!/usr/bin/env python3
"""Static contract for both fixed modules and the standalone temporary-root package."""
from __future__ import annotations

import hashlib
import os
from pathlib import Path
import re
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "module-temp"
PERM = ROOT / "module"
ZIP = ROOT / "游龙安全护盾-临时Root版-v1.10.11-temp.1.zip"
PERM_ZIP = ROOT / "游龙安全护盾-v1.10.11.zip"
OLD_ZIP = ROOT / "游龙安全护盾-v1.10.0.zip"


def read(rel: str) -> str:
    return (SRC / rel).read_text(encoding="utf-8")


def main() -> int:
    failures: list[str] = []

    def check(ok: bool, message: str) -> None:
        print(("PASS  " if ok else "FAIL  ") + message)
        if not ok:
            failures.append(message)

    # The historical v1.10.0 archive is local-only and not part of the open-source tree.
    if OLD_ZIP.is_file():
        check(
            hashlib.sha256(OLD_ZIP.read_bytes()).hexdigest().upper()
            == "7C60EF1EDB2AFEE7E6268A1B29244F56664C5566E12902C1838B2E0B2809BBFD",
            "历史 v1.10.0 ZIP 保持原样",
        )
    else:
        print("PASS  历史 v1.10.0 ZIP 不在源码仓库中，跳过归档校验")
    check(PERM.is_dir(), "存在永久 Root 源码目录 module")

    for label, base in (("永久版", PERM), ("临时版", SRC)):
        for gone in ("watchdog.sh", "wd-worker.sh", "kernel-watch.sh"):
            check(not (base / gone).exists(), f"{label} 已删除 {gone}")

    perm_prop = (PERM / "module.prop").read_text(encoding="utf-8") if (PERM / "module.prop").is_file() else ""
    check("version=v1.10.11" in perm_prop and "versionCode=11110" in perm_prop, "永久版版本已升至 v1.10.11 / 11110")
    perm_service = (PERM / "service.sh").read_text(encoding="utf-8") if (PERM / "service.sh").is_file() else ""
    check(
        'start_bg "$MODDIR/watchdog.sh"' not in perm_service
        and 'start_bg "$MODDIR/kernel-watch.sh"' not in perm_service
        and 'sh "$MODDIR/kblock.sh"' in perm_service
        and "pkill -9 -f" in perm_service,
        "永久版不再启动后台轮询，只保留一次性块锁与旧看门狗残留清理",
    )

    check(SRC.is_dir(), "存在独立源码目录 module-temp")
    if not SRC.is_dir():
        print(f"\nFAILED: {len(failures)}")
        return 1

    prop = read("module.prop")
    check(re.search(r"^id=youlong_shield_temp$", prop, re.M) is not None, "module id 独立")
    check("version=v1.10.11-temp.1" in prop and "versionCode=11111" in prop, "临时版版本为 v1.10.11-temp.1 / 11111")

    required = [
        "guard.sh",
        "kernel-guard.sh",
        "start.sh",
        "customize.sh",
        "late-load.sh",
        "post-fs-data.sh",
        "post-mount.sh",
        "service.sh",
        "boot-completed.sh",
        "emulated-soft-reboot.sh",
        "hot-run.sh",
        "action.sh",
        "uninstall.sh",
        "wrappers/wrap.sh",
    ]
    for rel in required:
        check((SRC / rel).is_file(), f"存在 {rel}")

    guard = read("guard.sh") if (SRC / "guard.sh").is_file() else ""
    perm_guard = (PERM / "guard.sh").read_text(encoding="utf-8") if (PERM / "guard.sh").is_file() else ""
    check(
        "MODDIR=${MODDIR:-/data/adb/modules/youlong_shield_temp}" in guard
        and "STATE=${STATE:-/data/adb/youlong_shield_temp}" in guard,
        "guard 默认路径指向临时模块",
    )
    check(
        "/data/adb/modules/youlong_shield_temp|/data/adb/modules/youlong_shield_temp/*" in guard,
        "guard 保护临时模块目录",
    )

    wrap = read("wrappers/wrap.sh") if (SRC / "wrappers/wrap.sh").is_file() else ""
    check(
        "/data/adb/modules/youlong_shield_temp" in wrap
        and '"$MODDIR/guard.sh"' in wrap,
        "包装器把 root 命令交给临时模块 guard",
    )
    check(
        "/data/local/tmp/youlong_shield_temp" in wrap,
        "包装器使用公开的非 root 真实程序目录",
    )
    check("u:r:su:s0" in wrap and "u:r:ksu:s0" in wrap, "包装器仅拦截 root 工具域")
    check("exec /data/adb/modules/youlong_shield/guard.sh" not in wrap, "包装器不指向旧模块")

    customize = read("customize.sh") if (SRC / "customize.sh").is_file() else ""
    check("MODULE_HOT_INSTALL_REQUEST=true" in customize, "安装时申请 KernelSU 热安装")
    check("MODULE_HOT_RUN_SCRIPT=hot-run.sh" in customize, "热安装运行 hot-run.sh")
    legacy_writes = [
        line.strip()
        for line in customize.splitlines()
        if re.search(r"/data/adb/modules/youlong_shield/(?!temp)", line)
        and "pkill -9 -f" not in line
        and not line.strip().startswith("rm -f ")
    ]
    check(not legacy_writes, "临时版 customize 除清理旧看门狗/旧 PID 外不写旧模块路径")

    start = read("start.sh") if (SRC / "start.sh").is_file() else ""
    check("mount --bind" in start or "mount_bind" in start, "start.sh 自行 bind 接管，不依赖管理器 overlay")
    check("enforcing" not in start.lower() or "skip" not in start.lower(), "自行挂载不因 Enforcing 跳过")
    check("KSU_LATE_LOAD" in start, "识别 KernelSU late-load 运行环境")
    check("late-load" in start and "post-fs-data" in start, "覆盖 late-load 与软重启阶段")
    check("setenforce" not in start.lower(), "激活逻辑不切换 SELinux")
    for label, g in (("永久版", perm_guard), ("临时版", guard)):
        check(
            "umount) check_umount" not in g
            and "mount) check_mount" in g
            and "/data/adb/magisk|/data/adb/magisk/*" not in g
            and "st allow \"rm -rf /data/adb/modules\"" in g,
            f"{label} 只拦 mount 危险 remount，仍放行 umount 与 /data/adb 维护",
        )
        check(
            "/data|/data/*|/storage|/storage/*|/sdcard|/sdcard/*|/cache|/cache/*|/metadata|/metadata/*" in g
            and "st block \"rm -rf /sdcard/DCIM/camera\"" in g
            and "st block \"rm -rf /data/misc/wifi\"" in g,
            f"{label} 递归保护 /data、/sdcard、/storage、/cache、/metadata 后代",
        )
        check(
            "_real_script_clean()" in g and "YULONG_TEMP_WRAPPER_V1" in g and "_real_script_clean \"$_rc\"" in g,
            f"{label} pm/cmd 原始程序校验会拒绝本模块包装，避免 exec 递归",
        )
        check("stop_attacker_script()" in g and "*guard.sh*" in g, f"{label} 拦截后终止发起脚本（不杀交互 shell/管理器）")
        colored = g.find("printf '%s[1;%sm%s%s%s[0m\\n'")
        killer = g.find("stop_attacker_script\n  exit 126")
        check(colored != -1 and killer != -1 and colored < killer, f"{label} 先输出彩色终端提示，再终止发起脚本")
    check("kernel-guard.sh" in perm_service, "永久版启动调用内核攻击面只读审计")
    check('sh "$MODDIR/kernel-guard.sh"' in start, "临时版激活调用内核攻击面只读审计")
    check("mount|umount|pm|cmd" not in wrap and "find|mv|mount|pm|cmd" in wrap, "临时包装器拦截 mount，放行 umount/维护命令")
    fb = (ROOT / "module" / "mount-fallback.sh").read_text(encoding="utf-8")
    check("find|mv|mount|pm|cmd" in fb and "|mount|umount|" not in fb, "永久兜底 toybox 包装拦截 mount，不拦 umount")
    for w in ("mount", "find", "mv"):
        check((PERM / "system" / "bin" / w).is_file(), f"永久版增加 /system/bin/{w} 包装")
    for label, csrc in (("永久版", (PERM / "customize.sh").read_text(encoding="utf-8")), ("临时版", customize)):
        check(
            'pkill -9 -f "/data/adb/modules/youlong_shield/$_wn"' in csrc or 'pkill -9 -f "/data/adb/modules/youlong_shield_temp/$_wn"' in csrc,
            f"{label} 安装 customize 时立即清理旧看门狗残留",
        )
    check(
        "start_daemons" not in start
        and 'start_bg "$MODDIR/watchdog.sh"' not in start
        and 'start_bg "$MODDIR/kernel-watch.sh"' not in start
        and "start_kblock_once" in start
        and "stop_old_watchers" in start,
        "临时版不再启动后台轮询，只做一次性块锁并清理旧看门狗残留",
    )

    check(ZIP.is_file(), "临时 Root 版 ZIP 已构建")
    if ZIP.is_file():
        with zipfile.ZipFile(ZIP) as z:
            names = set(z.namelist())
            check("module.prop" in names and "META-INF/com/google/android/update-binary" in names, "ZIP 结构有效")
            check("late-load.sh" in names and "wrappers/wrap.sh" in names, "ZIP 包含 late-load 与包装器")
            check(all(not n.startswith("module/") for n in names), "ZIP 顶层路径符合模块格式")
            check(z.testzip() is None, "ZIP CRC 校验通过")
            for n in ("late-load.sh", "start.sh", "wrappers/wrap.sh", "customize.sh"):
                if n in names:
                    mode = (z.getinfo(n).external_attr >> 16) & 0o777
                    check(bool(mode & 0o111), f"ZIP 内 {n} 有执行位")
            check(all(n not in names for n in ("watchdog.sh", "wd-worker.sh", "kernel-watch.sh")), "临时版 ZIP 不含看门狗脚本")

    check(PERM_ZIP.is_file(), "永久 Root 版 v1.10.11 ZIP 已构建")
    if PERM_ZIP.is_file():
        with zipfile.ZipFile(PERM_ZIP) as z:
            names = set(z.namelist())
            check(z.testzip() is None, "永久版 ZIP CRC 校验通过")
            check("module.prop" in names and "guard.sh" in names, "永久版 ZIP 结构有效")
            check(all(n not in names for n in ("watchdog.sh", "wd-worker.sh", "kernel-watch.sh")), "永久版 ZIP 不含看门狗脚本")
            if "module.prop" in names:
                check("version=v1.10.11" in z.read("module.prop").decode("utf-8", "replace"), "永久版 ZIP 内版本为 v1.10.11")

    print(f"\n{'OK' if not failures else 'FAILED'}: {len(failures)} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
