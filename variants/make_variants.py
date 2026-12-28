#!/usr/bin/env python3
"""RIMEVIGIL (14978) - regression negative-example generator.

Creates deliberately broken copies of reference/ so the independent verifier can
be shown to discriminate (it must REJECT every one of them).  Variants are
generated outside the delivered zip (only their verify JSON/logs ship).

usage:  python3 variants/make_variants.py <out_root>
        -> <out_root>/neg_no_overheat/ , neg_boss_no_phase/, neg_dash_no_iframes/, neg_no_combo_bonus/

Then:
  python3 verifier/verify.py --candidate <out_root>/<name> --godot ... --skip-render \
      --json verifier/logs/verify_<name>.json --log-dir verifier/logs/<name>
"""
import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PKG = HERE.parent
REF = PKG / "reference"

# name -> list of (old, new) replacements in scripts/arena_core.gd
VARIANTS = {
    "neg_no_overheat": [(
        "\tif heat >= HEAT_MAX:\n\t\theat = HEAT_MAX\n\t\toverheated = true\n\t\toverheat_t = OVERHEAT_TIME\n\t\tevents.append({\"type\": \"overheat\", \"pos\": p.pos})",
        "\tif heat >= HEAT_MAX:\n\t\theat = 99.0",
    )],
    "neg_boss_no_phase": [(
        "\tif int(e.phase) == 1 and float(e.hp) <= float(e.max_hp) * 0.66:\n\t\t_boss_shift(e, 2)\n\telif int(e.phase) == 2 and float(e.hp) <= float(e.max_hp) * 0.33:\n\t\t_boss_shift(e, 3)",
        "\tpass",
    )],
    "neg_dash_no_iframes": [
        ("\tif float(player.dash_t) > 0.0 or float(player.invuln_t) > 0.0:\n\t\treturn",
         "\tif float(player.invuln_t) > 0.0:\n\t\treturn"),
        ("\t\t\tp.invuln_t = maxf(float(p.invuln_t), DASH_TIME + 0.08)",
         "\t\t\tp.invuln_t = 0.0"),
        ("\t\t\tif float(player.dash_t) <= 0.0 and float(player.invuln_t) <= 0.0:\n\t\t\t\tebullets.remove_at(i)",
         "\t\t\tif float(player.invuln_t) <= 0.0:\n\t\t\t\tebullets.remove_at(i)"),
    ],
    "neg_no_combo_bonus": [(
        "\tvar mult = 1.0 + 0.1 * float(mini(combo, COMBO_MAX_MULT))",
        "\tvar mult = 1.0",
    )],
}


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    out_root = Path(sys.argv[1]).resolve()
    out_root.mkdir(parents=True, exist_ok=True)
    for name, reps in VARIANTS.items():
        dst = out_root / name
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(REF, dst, ignore=shutil.ignore_patterns(".godot", "__pycache__", "*.import"))
        core = dst / "scripts" / "arena_core.gd"
        s = core.read_text(encoding="utf-8")
        for old, new in reps:
            n = s.count(old)
            if n != 1:
                raise SystemExit("variant %s: pattern occurs %d times (expected 1): %r" % (name, n, old[:60]))
            s = s.replace(old, new, 1)
        with open(core, "w", encoding="utf-8", newline="\n") as f:
            f.write(s)
        print("wrote", dst)
    print("VARIANTS_DONE", len(VARIANTS))


if __name__ == "__main__":
    main()
