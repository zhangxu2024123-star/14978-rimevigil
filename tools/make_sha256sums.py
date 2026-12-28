#!/usr/bin/env python3
"""RIMEVIGIL (14978) - write SHA256SUMS.txt for the whole package (except itself).

usage: python3 tools/make_sha256sums.py     (from package root or anywhere)
Lines:  <sha256>  <relative/path>   (sorted by path, UTF-8, LF)
Excludes caches / scratch / generated negative variants / the sums file itself.
"""
import hashlib
import os
from pathlib import Path

HERE = Path(__file__).resolve().parent
PKG = HERE.parent
EXCLUDE_DIRS = {".godot", "__pycache__", ".import", "generated", "_deliver", "_vm"}
EXCLUDE_NAMES = {"SHA256SUMS.txt", "_sync.tgz", "_test_core.log", "_test_scene.log", "_probe.log",
                 "_tune1.py", "_tune2.py", "_ascii.py"}
EXCLUDE_PREFIX = ("variants/neg_",)


def h(p):
    d = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            d.update(b)
    return d.hexdigest()


def main():
    rows = []
    for dp, dn, fn in os.walk(PKG):
        dn[:] = sorted(d for d in dn if d not in EXCLUDE_DIRS)
        for name in sorted(fn):
            full = Path(dp) / name
            rel = full.relative_to(PKG).as_posix()
            if name in EXCLUDE_NAMES or rel.startswith(EXCLUDE_PREFIX) or name.endswith((".pyc", ".tmp")):
                continue
            rows.append((rel, h(full)))
    rows.sort()
    out = PKG / "SHA256SUMS.txt"
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("".join("%s  %s\n" % (hv, rel) for rel, hv in rows))
    print("SHA256SUMS:", len(rows), "files ->", out)


if __name__ == "__main__":
    main()
