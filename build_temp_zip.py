#!/usr/bin/env python3
"""Build the standalone temporary-root module ZIP."""
import hashlib
import os
import sys
import zipfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "module-temp")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "游龙安全护盾-临时Root版-v1.10.11-temp.1.zip")


def mode_for(rel: str) -> int:
    if rel.startswith("system/bin/") or rel.startswith("bin/") or rel.startswith("wrappers/"):
        return 0o755
    if rel.endswith(".sh") or rel.endswith("update-binary"):
        return 0o755
    return 0o644


def main() -> int:
    if os.path.exists(OUT):
        os.remove(OUT)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as z:
        for dirpath, _dirnames, filenames in os.walk(ROOT):
            rel_dir = os.path.relpath(dirpath, ROOT)
            for fn in sorted(filenames):
                full = os.path.join(dirpath, fn)
                rel = os.path.normpath(os.path.join(rel_dir, fn)).replace("\\", "/")
                info = zipfile.ZipInfo(rel)
                info.create_system = 3
                info.external_attr = mode_for(rel) << 16
                info.compress_type = zipfile.ZIP_DEFLATED
                with open(full, "rb") as f:
                    z.writestr(info, f.read())
    with open(OUT, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest().upper()
    print("built:", OUT)
    print("size:", os.path.getsize(OUT), "sha256:", digest)
    with zipfile.ZipFile(OUT) as z:
        for info in sorted(z.infolist(), key=lambda i: i.filename):
            print("%04o  %s" % ((info.external_attr >> 16) & 0o777, info.filename))
    return 0


if __name__ == "__main__":
    sys.exit(main())
