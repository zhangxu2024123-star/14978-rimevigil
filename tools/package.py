#!/usr/bin/env python3
"""RIMEVIGIL (14978) - deterministic zip packager.

usage: python3 tools/package.py [slug=rimevigil] [version=v1]
Writes  <parent-of-package>/14978_<slug>_<version>.zip   with the package
directory itself as the single root folder (14978/...), excluding caches,
scratch files, generated negative variants and the sync archive.
Also writes the sibling .sha256 file and prints both hashes.
"""
import hashlib
import os
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PKG = HERE.parent
PARENT = PKG.parent
EXCLUDE_DIRS = {".godot", "__pycache__", ".import", "_deliver", "_vm"}
EXCLUDE_NAMES = {"_sync.tgz", "_test_core.log", "_test_scene.log", "_probe.log", "_tune1.py", "_tune2.py", "_ascii.py"}
EXCLUDE_SUFFIX = (".pyc", ".tmp")
SKIP_TOP = {"variants/neg_no_overheat", "variants/neg_boss_no_phase", "variants/neg_dash_no_iframes",
            "variants/neg_no_combo_bonus", "variants/generated"}


def included(rel_posix: str) -> bool:
    parts = rel_posix.split("/")
    if any(p in EXCLUDE_DIRS for p in parts):
        return False
    if parts[-1] in EXCLUDE_NAMES or parts[-1].endswith(EXCLUDE_SUFFIX):
        return False
    for s in SKIP_TOP:
        if rel_posix == s or rel_posix.startswith(s + "/"):
            return False
    return True


def main():
    slug = sys.argv[1] if len(sys.argv) > 1 else "rimevigil"
    version = sys.argv[2] if len(sys.argv) > 2 else "v1"
    zip_path = PARENT / ("14978_%s_%s.zip" % (slug, version))
    files = []
    for dirpath, dirnames, filenames in os.walk(PKG):
        dirnames[:] = sorted(d for d in dirnames if d not in EXCLUDE_DIRS)
        for fn in sorted(filenames):
            full = Path(dirpath) / fn
            rel = full.relative_to(PKG).as_posix()
            if included(rel):
                files.append((rel, full))
    files.sort(key=lambda x: x[0])
    if zip_path.exists():
        zip_path.unlink()
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for rel, full in files:
            arc = "14978/" + rel
            zi = zipfile.ZipInfo(arc, date_time=(2026, 12, 28, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = 0o644 << 16
            with open(full, "rb") as f:
                z.writestr(zi, f.read())
    h = hashlib.sha256(zip_path.read_bytes()).hexdigest()
    sha_path = zip_path.with_name(zip_path.name + ".sha256")
    sha_path.write_text("%s  %s\n" % (h, zip_path.name), encoding="utf-8")
    print("PACKAGE %s" % zip_path)
    print("FILES %d" % len(files))
    print("SIZE %d" % zip_path.stat().st_size)
    print("SHA256 %s" % h)
    print("SHAFILE %s" % sha_path)


if __name__ == "__main__":
    main()
