#!/usr/bin/env python3
"""RIMEVIGIL (order 14978) - independent acceptance verifier.

Runs three groups of checks against a candidate project directory:

  STATIC   file layout / provenance / no-network / no-prebuilt-art / docs checks
  HARNESS  an independent GDScript oracle+pilot (verifier/harness_core.gd) that
           loads the candidate's scripts/arena_core.gd through the public
           contract in PROBLEM.md section 4, drives it with synthetic inputs,
           probes every mechanic, then plays a full run to VICTORY itself and
           a no-input run to DEFEAT.
  RENDER   launches the real project under Xvfb + Mesa llvmpipe via the
           documented capture CLI (--capture-dir --scenario=full), then checks
           the manifest, PNG dimensions, pixel statistics and unique frames.

Verdict ACCEPT only when every executed check passes (exit 0); otherwise
REJECT (exit 1).  RENDER is skipped with --skip-render (e.g. on a box without
Xvfb); the canonical evidence run includes it.

Examples
  python3 verifier/verify.py --candidate reference --godot /path/to/godot \
          --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference
  python3 verifier/verify.py --candidate starter --godot /path/to/godot \
          --skip-render --json verifier/logs/verify_starter.json
"""
import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import zlib
from pathlib import Path

ORDER = 14978
TITLE = "RIMEVIGIL"
REQUIRED_WAVS = [
    "sfx_pulse.wav", "sfx_scatter.wav", "sfx_lance.wav", "sfx_hit.wav", "sfx_kill.wav",
    "sfx_hurt.wav", "sfx_dash.wav", "sfx_surge.wav", "sfx_overheat.wav", "sfx_reload.wav",
    "sfx_upgrade.wav", "sfx_boss_phase.wav", "sfx_victory.wav", "sfx_defeat.wav",
    "sfx_click.wav", "music_hearth.wav",
]
FORBIDDEN_GD = [
    r"HTTPRequest", r"HTTPClient", r"WebSocketPeer", r"StreamPeerTCP", r"StreamPeerUDP",
    r"UDPServer", r"TCPServer", r"OS\.execute\b", r"OS\.create_process\b", r"OS\.shell_open\b",
    r"JavaScriptBridge", r"https?://", r"\bENetMultiplayerPeer\b", r"\bMultiplayerPeer\b",
]


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def check(group, name, ok, detail=""):
    return {"group": group, "name": name, "ok": bool(ok), "detail": str(detail)[:400]}


# ------------------------------------------------------------------ STATIC
def static_checks(pkg_root, cand):
    out = []

    def exists(rel):
        return (cand / rel).exists()

    def text(rel):
        try:
            return (cand / rel).read_text(encoding="utf-8", errors="replace")
        except Exception:
            return ""

    out.append(check("STATIC", "candidate project.godot exists", exists("project.godot")))
    pj = text("project.godot")
    out.append(check("STATIC", "project targets Godot 4.8 + GL Compatibility + 1280x720",
                     'config/features=PackedStringArray("4.8"' in pj and 'renderer/rendering_method="gl_compatibility"' in pj
                     and "window/size/viewport_width=1280" in pj and "window/size/viewport_height=720" in pj))
    out.append(check("STATIC", "main scene is res://main.tscn", 'run/main_scene="res://main.tscn"' in pj))
    out.append(check("STATIC", "main.tscn exists and binds scripts/main.gd",
                     exists("main.tscn") and 'path="res://scripts/main.gd"' in text("main.tscn")))
    gd_files = ["scripts/arena_core.gd", "scripts/main.gd", "scripts/autopilot.gd"]
    missing = [g for g in gd_files if not exists(g)]
    out.append(check("STATIC", "core + presentation + autopilot scripts exist", not missing, str(missing)))
    sizes = {g: (cand / g).stat().st_size if (cand / g).exists() else 0 for g in gd_files}
    out.append(check("STATIC", "scripts carry real implementation (core>30KB, main>40KB, autopilot>4KB)",
                     sizes["scripts/arena_core.gd"] > 30000 and sizes["scripts/main.gd"] > 40000
                     and sizes["scripts/autopilot.gd"] > 4000, str(sizes)))

    wavs = sorted((cand / "audio").glob("*.wav")) if (cand / "audio").is_dir() else []
    wav_names = {p.name for p in wavs}
    out.append(check("STATIC", "all 16 original WAV streams are present",
                     all(n in wav_names for n in REQUIRED_WAVS) and len(wavs) >= 16,
                     str(sorted(wav_names - set(REQUIRED_WAVS)))[:120]))
    prov = text("audio/PROVENANCE.txt")
    out.append(check("STATIC", "audio/PROVENANCE.txt documents original synthesis",
                     "gen_audio.py" in prov and "14978" in prov and "original" in prov.lower()))

    # WAV headers
    good_wav = 0
    for p in wavs:
        try:
            with open(p, "rb") as f:
                h = f.read(12)
            if h[:4] == b"RIFF" and h[8:12] == b"WAVE":
                good_wav += 1
        except Exception:
            pass
    out.append(check("STATIC", ">=16 WAV files are valid RIFF/WAVE", good_wav >= 16, str(good_wav)))

    gd_text = ""
    gd_all = list(cand.rglob("*.gd"))
    for p in gd_all:
        try:
            gd_text += "\n" + p.read_text(encoding="utf-8", errors="replace")
        except Exception:
            pass
    bad = []
    for pat in FORBIDDEN_GD:
        if re.search(pat, gd_text):
            bad.append(pat)
    out.append(check("STATIC", "no network / process / shell calls in GDScript", not bad, str(bad)))

    bad_ext = []
    for p in cand.rglob("*"):
        if p.is_file() and p.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp", ".svg", ".ttf", ".otf", ".woff", ".woff2", ".ogg", ".mp3", ".flac"}:
            if ".godot" in p.parts:
                continue
            bad_ext.append(p.name)
    out.append(check("STATIC", "all art/fonts are procedural (no raster/font/audio-other than WAV assets)", not bad_ext, str(bad_ext)[:200]))
    out.append(check("STATIC", "no third-party addons / GDExtension / plugins",
                     not (cand / "addons").exists() and not list(cand.rglob("*.gdextension")) and not list(cand.rglob("*.dll"))))
    leaks = [p.name for p in gd_all if (p.name.endswith("_test.gd") or "test_" in p.name)]
    out.append(check("STATIC", "candidate project contains no test/verifier scripts of its own", not leaks, str(leaks)))
    non_ascii = []
    for p in gd_all:
        try:
            b = p.read_bytes()
            if any(x > 127 for x in b):
                non_ascii.append(p.name)
        except Exception:
            pass
    out.append(check("STATIC", "GDScript sources are ASCII-only (system fallback font safe)", not non_ascii, str(non_ascii)))
    references_helpers = any(s in gd_text for s in ["_verify_harness", "res://tests/", "res://verifier/"])
    out.append(check("STATIC", "candidate does not reference verifier/test helpers", not references_helpers))

    docs = ["README.md", "PROBLEM.md", "ENVIRONMENT.md", "RIGHTS.md", "CHANGES.md",
            "HANDOFF.md", "PLAYTEST_RUBRIC.md", "SHA256SUMS.txt"]
    missing_docs = [d for d in docs if not (pkg_root / d).is_file()]
    out.append(check("STATIC", "package docs present (README/PROBLEM/ENVIRONMENT/RIGHTS/CHANGES/HANDOFF/PLAYTEST_RUBRIC/SHA256SUMS)",
                     not missing_docs, str(missing_docs)))
    sums = pkg_root / "SHA256SUMS.txt"
    n_sums = len([ln for ln in sums.read_text(encoding="utf-8", errors="replace").splitlines() if re.search(r"[0-9a-f]{64}", ln)]) if sums.is_file() else 0
    out.append(check("STATIC", "SHA256SUMS.txt lists >= 40 hashed files", n_sums >= 40, str(n_sums)))
    return out


# ------------------------------------------------------------------ HARNESS
def run_harness(proj_dir, godot, log_dir, timeout=900):
    """Copy verifier/harness_core.gd into the temp project and run it headless."""
    harness_src = Path(__file__).resolve().parent / "harness_core.gd"
    harness_dst = proj_dir / "_verify_harness.gd"
    shutil.copy2(harness_src, harness_dst)
    cmd = [godot, "--headless", "--path", str(proj_dir), "--script", str(harness_dst)]
    t0 = time.time()
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        raw = p.stdout.decode("utf-8", errors="replace")
    except subprocess.TimeoutExpired as e:
        raw = (e.stdout or b"").decode("utf-8", errors="replace") + "\n[HARNESS TIMEOUT after %ss]\n" % timeout
    dur = time.time() - t0
    if log_dir:
        (Path(log_dir) / "harness.log").write_text(raw, encoding="utf-8")
    payload = None
    for line in reversed(raw.splitlines()):
        if line.startswith("VERIFY_JSON:"):
            try:
                payload = json.loads(line[len("VERIFY_JSON:"):])
            except Exception:
                payload = None
            break
    if payload is None:
        tail = "\n".join(raw.strip().splitlines()[-12:])
        return [], "harness produced no VERIFY_JSON (exit unknown); tail:\n" + tail, dur, raw
    if payload.get("fatal"):
        return payload.get("checks", []), str(payload.get("fatal")), dur, raw
    return payload.get("checks", []), None, dur, raw


# ------------------------------------------------------------------ RENDER
def decode_png(path):
    """Minimal PNG reader (8-bit RGB/RGBA, non-interlaced, filters 0-4)."""
    data = Path(path).read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos = 8
    w = h = bd = ct = interlace = None
    idat = bytearray()
    while pos + 8 <= len(data):
        ln, typ = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + ln]
        pos += 12 + ln
        if typ == b"IHDR":
            w, h, bd, ct, _c, _f, interlace = struct.unpack(">IIBBBBB", body)
        elif typ == b"IDAT":
            idat += body
        elif typ == b"IEND":
            break
    if bd != 8 or ct not in (2, 6) or interlace != 0:
        raise ValueError("unsupported PNG flavour bd=%s ct=%s interlace=%s" % (bd, ct, interlace))
    ch = 4 if ct == 6 else 3
    stride = w * ch
    raw = zlib.decompress(bytes(idat))
    out = bytearray(h * stride)
    prev = bytearray(stride)
    off = 0
    for y in range(h):
        ft = raw[off]
        line = bytearray(raw[off + 1:off + 1 + stride])
        off += stride + 1
        if ft == 1:
            for i in range(ch, stride):
                line[i] = (line[i] + line[i - ch]) & 255
        elif ft == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif ft == 3:
            for i in range(stride):
                left = line[i - ch] if i >= ch else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 255
        elif ft == 4:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                b = prev[i]
                c = prev[i - ch] if i >= ch else 0
                p = a + b - c
                pa = abs(p - a); pb = abs(p - b); pc = abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        elif ft != 0:
            raise ValueError("bad filter %s" % ft)
        out[y * stride:(y + 1) * stride] = line
        prev = line
    return w, h, ch, bytes(out)


def image_stats(path):
    w, h, ch, px = decode_png(path)
    step_y = max(1, h // 90)
    step_x = max(1, w // 160)
    vals = []
    colors = set()
    stride = w * ch
    for y in range(0, h, step_y):
        base = y * stride
        for x in range(0, w, step_x):
            i = base + x * ch
            r, g, b = px[i], px[i + 1], px[i + 2]
            vals.append(0.2126 * r + 0.7152 * g + 0.0722 * b)
            colors.add((r >> 3, g >> 3, b >> 3))
    n = max(1, len(vals))
    mean = sum(vals) / n
    var = sum((v - mean) ** 2 for v in vals) / n
    return {"w": w, "h": h, "mean": round(mean, 2), "std": round(var ** 0.5, 2), "colors": len(colors)}


def render_checks(proj_dir, godot, log_dir, speed=2.5, timeout=600):
    out = []
    renders = Path(proj_dir) / "renders"
    renders.mkdir(exist_ok=True)
    xvfb = shutil.which("xvfb-run")
    if not xvfb:
        out.append(check("RENDER", "xvfb-run available for real GPU-less rendering", False, "use --skip-render on hosts without Xvfb"))
        return out
    cmd = [xvfb, "-a", "--server-args=-screen 0 1280x720x24",
           "env", "LIBGL_ALWAYS_SOFTWARE=1", godot, "--path", str(proj_dir),
           "--rendering-method", "gl_compatibility", "--resolution", "1280x720", "--",
           "--capture-dir=" + str(renders), "--scenario=full", "--capture-speed=" + str(speed)]
    t0 = time.time()
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        raw = p.stdout.decode("utf-8", errors="replace")
        rc = p.returncode
    except subprocess.TimeoutExpired as e:
        raw = (e.stdout or b"").decode("utf-8", errors="replace") + "\n[RENDER TIMEOUT after %ss]\n" % timeout
        rc = -9
    dur = time.time() - t0
    if log_dir:
        (Path(log_dir) / "render.log").write_text(raw, encoding="utf-8")
    cap_lines = [ln for ln in raw.splitlines() if ln.startswith("CAPTURE ")]
    done = [ln for ln in raw.splitlines() if ln.startswith("CAPTURE_DONE")]
    out.append(check("RENDER", "capture run exits 0 with CAPTURE_DONE", rc == 0 and len(done) == 1,
                     "rc=%s done=%s dur=%.1fs" % (rc, len(done), dur)))
    out.append(check("RENDER", "capture log shows 12 successful 1280x720 PNG writes",
                     len([ln for ln in cap_lines if " 1280x720 err=0 " in ln]) >= 12, str(len(cap_lines))))
    manifest_path = renders / "capture_manifest.json"
    manifest = {}
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except Exception as e:
        out.append(check("RENDER", "capture_manifest.json is valid JSON", False, str(e)))
    shots = manifest.get("shots", [])
    pngs = sorted(renders.glob("*.png"))
    out.append(check("RENDER", "manifest lists >= 10 shots matching PNG files on disk",
                     isinstance(shots, list) and len(shots) >= 10 and len(pngs) == len(shots) and manifest.get("shot_count") == len(shots),
                     "shots=%s pngs=%d" % (len(shots) if isinstance(shots, list) else "?", len(pngs))))
    names = " ".join(shots) if isinstance(shots, list) else ""

    def has(tok):
        return tok in names

    out.append(check("RENDER", "shots cover title, upgrade, >=4 combat stages, boss phase 1/2/3, victory, defeat, retry",
                     has("title") and has("upgrade") and sum(1 for s in shots if "wave" in s) >= 4
                     and has("boss_phase1") and has("boss_phase2") and has("boss_phase3")
                     and has("victory") and has("defeat") and has("retry"), names[:240]))
    dims_ok = True
    dims_detail = []
    hashes = set()
    stats = []
    big = True
    for p in pngs:
        try:
            info = image_stats(p)
            stats.append((p.name, info))
            if info["w"] != 1280 or info["h"] != 720:
                dims_ok = False
                dims_detail.append("%s=%dx%d" % (p.name, info["w"], info["h"]))
            hashes.add(sha256_file(p))
            if p.stat().st_size < 20000:
                big = False
                dims_detail.append("%s small=%d" % (p.name, p.stat().st_size))
        except Exception as e:
            dims_ok = False
            dims_detail.append("%s err=%s" % (p.name, e))
    out.append(check("RENDER", "every shot decodes as a real 1280x720 PNG (>=20KB)", dims_ok and big,
                     "; ".join(dims_detail)[:300]))
    out.append(check("RENDER", "all shots are distinct frames (unique sha256)", len(hashes) == len(pngs) and len(pngs) >= 10,
                     "%d unique / %d files" % (len(hashes), len(pngs))))
    # every frame must look like a rendered scene, not a blank page
    weak = []
    for name, info in stats:
        # title/defeat etc. are dark but not flat: require real luminance variance + palette
        if info["std"] < 6.0 or info["colors"] < 40:
            weak.append("%s std=%.1f colors=%d" % (name, info["std"], info["colors"]))
    out.append(check("RENDER", "pixel statistics: every frame has luminance variance (std>=6) and >=40 colours (not blank)",
                     len(stats) == len(pngs) and not weak, "; ".join(weak)[:300]))
    vic = manifest.get("victory", {}) or {}
    dfe = manifest.get("defeat", {}) or {}
    rty = manifest.get("retry", {}) or {}
    out.append(check("RENDER", "manifest victory is a real full-run victory with grade S/A/B/C and kills>100",
                     vic.get("state") == "victory" and vic.get("grade") in ("S", "A", "B", "C")
                     and int(vic.get("kills", 0)) > 100 and int(vic.get("score", 0)) > 0
                     and float(vic.get("time", 0)) > 60, str(vic)[:240]))
    out.append(check("RENDER", "manifest defeat is a real wave-1 defeat from a no-input run",
                     dfe.get("state") == "defeat" and int(dfe.get("wave", 0)) == 1 and float(dfe.get("time", 0)) < 65
                     and int(dfe.get("kills", 0)) == 0, str(dfe)[:240]))
    out.append(check("RENDER", "manifest retry shows a fresh wave-1 run at full HP",
                     rty.get("state") == "combat" and int(rty.get("wave", 0)) == 1 and float(rty.get("hp", 0)) == 100.0
                     and int(rty.get("kills", 0)) == 0 and int(rty.get("score", 0)) == 0, str(rty)[:200]))
    out.append(check("RENDER", "capture was produced by the labelled auto-pilot path (not claimed as human play)",
                     manifest.get("auto_pilot") is True and "AUTO-PILOT" in str(manifest.get("note", "")).upper(),
                     str(manifest.get("note", ""))[:160]))
    out.append(check("RENDER", "16 audio streams loaded and >100 play calls happened during capture",
                     int(manifest.get("audio_streams_loaded", 0)) >= 16 and int(manifest.get("audio_play_calls", 0)) > 100,
                     "streams=%s plays=%s" % (manifest.get("audio_streams_loaded"), manifest.get("audio_play_calls"))))
    return out


# ------------------------------------------------------------------ main
def group_counts(checks):
    groups = {}
    for c in checks:
        g = groups.setdefault(c["group"], {"ok": 0, "total": 0})
        g["total"] += 1
        if c["ok"]:
            g["ok"] += 1
    return groups


def main():
    ap = argparse.ArgumentParser(description="RIMEVIGIL 14978 independent verifier")
    ap.add_argument("--candidate", default="reference", help="candidate project dir, relative to package root or absolute")
    ap.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    ap.add_argument("--json", default="", help="write the verification report JSON here")
    ap.add_argument("--log-dir", default="", help="write harness.log / render.log / verify.log here")
    ap.add_argument("--skip-render", action="store_true", help="run STATIC + HARNESS only (no Xvfb)")
    ap.add_argument("--keep-temp", action="store_true")
    ap.add_argument("--render-timeout", type=int, default=600)
    ap.add_argument("--harness-timeout", type=int, default=900)
    ap.add_argument("--capture-speed", type=float, default=2.5)
    args = ap.parse_args()

    pkg_root = Path(__file__).resolve().parent.parent
    cand = Path(args.candidate)
    if not cand.is_absolute():
        cand = pkg_root / cand
    godot = args.godot
    log_dir = Path(args.log_dir) if args.log_dir else None
    if log_dir:
        log_dir.mkdir(parents=True, exist_ok=True)

    t_start = time.time()
    checks = []
    harness_notes = {}
    harness_fatal = None
    harness_dur = 0.0
    render_dur = 0.0
    godot_version = ""
    try:
        godot_version = subprocess.run([godot, "--version"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                       timeout=30).stdout.decode("utf-8", "replace").strip().splitlines()[0]
    except Exception as e:
        godot_version = "UNKNOWN: %s" % e

    # ---- STATIC (never mutate the candidate)
    if not cand.is_dir():
        checks.append(check("STATIC", "candidate directory exists", False, str(cand)))
    else:
        checks.extend(static_checks(pkg_root, cand))

    # ---- copy candidate to a temp project (clean of caches) and run HARNESS + RENDER
    tmp_root = Path(tempfile.mkdtemp(prefix="rimevigil_verify_"))
    proj = tmp_root / "project"

    def _ignore(_dir, names):
        return [n for n in names if n in (".godot", "__pycache__", "_sync.tgz", "_verify_harness.gd", "renders") or n.endswith(".import")]

    if cand.is_dir() and (cand / "project.godot").exists():
        try:
            shutil.copytree(cand, proj, ignore=_ignore)
            hc, harness_fatal, harness_dur, _raw = run_harness(proj, godot, log_dir, timeout=args.harness_timeout)
            for c in hc:
                checks.append({"group": c.get("group", "HARNESS"), "name": c.get("name", "?"),
                               "ok": bool(c.get("ok", False)), "detail": str(c.get("detail", ""))[:400]})
            # reload notes from the raw harness log
            try:
                raw = (log_dir / "harness.log").read_text(encoding="utf-8", errors="replace") if log_dir else ""
                for line in reversed(raw.splitlines()):
                    if line.startswith("VERIFY_JSON:"):
                        payload = json.loads(line[len("VERIFY_JSON:"):])
                        harness_notes = payload.get("notes", {}) or {}
                        break
            except Exception:
                harness_notes = {}
            if not args.skip_render:
                rc = render_checks(proj, godot, log_dir, speed=args.capture_speed, timeout=args.render_timeout)
                checks.extend(rc)
                render_dur = sum(1 for _ in rc) and 0 or 0
        except Exception as e:
            checks.append(check("HARNESS", "verifier harness could not run", False, repr(e)))
    else:
        checks.append(check("HARNESS", "candidate has a runnable project.godot", False, "project.godot missing"))
    if harness_fatal:
        checks.append(check("HARNESS", "harness completed without a fatal contract error", False, harness_fatal[:300]))
    elif cand.is_dir() and (cand / "project.godot").exists():
        checks.append(check("HARNESS", "harness completed without a fatal contract error", True))

    ok = sum(1 for c in checks if c["ok"])
    total = len(checks)
    groups = group_counts(checks)
    passed = (ok == total) and total > 0 and harness_fatal is None
    verdict = "ACCEPT" if passed else "REJECT"
    report = {
        "order": ORDER, "title": TITLE, "candidate": str(cand), "verdict": verdict,
        "ok": ok, "total": total, "passed": passed,
        "groups": groups, "godot_version": godot_version, "godot_bin": godot,
        "harness_fatal": harness_fatal, "harness_notes": harness_notes,
        "render_skipped": bool(args.skip_render),
        "duration_s": round(time.time() - t_start, 2),
        "harness_s": round(harness_dur, 2),
        "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "checks": checks,
    }
    if args.json:
        outp = Path(args.json)
        outp.parent.mkdir(parents=True, exist_ok=True)
        outp.write_text(json.dumps(report, indent=1, ensure_ascii=False), encoding="utf-8")

    lines = []
    lines.append("RIMEVIGIL 14978 verifier -> candidate=%s" % cand)
    lines.append("godot: %s" % godot_version)
    for g, c in groups.items():
        lines.append("  group %-9s %3d / %3d ok" % (g, c["ok"], c["total"]))
    fails = [c for c in checks if not c["ok"]]
    for c in fails[:40]:
        lines.append("  FAIL [%s] %s :: %s" % (c["group"], c["name"], c["detail"][:200]))
    if len(fails) > 40:
        lines.append("  ... and %d more failures" % (len(fails) - 40))
    if harness_notes.get("full_run"):
        fr = harness_notes["full_run"]
        lines.append("  pilot full run: %s wave=%s kills=%s score=%s hp=%s time=%ss grade=%s" % (
            fr.get("state"), fr.get("wave"), fr.get("kills"), fr.get("score"), fr.get("hp"), fr.get("time"), fr.get("grade")))
    lines.append("VERIFY SUMMARY: %d/%d checks passed -> verdict=%s (%s)" % (ok, total, verdict, ",".join("%s %d/%d" % (g, c["ok"], c["total"]) for g, c in groups.items())))
    text_out = "\n".join(lines) + "\n"
    print(text_out)
    if log_dir:
        (log_dir / "verify.log").write_text(text_out, encoding="utf-8")

    if args.keep_temp:
        print("temp project kept at", tmp_root)
    else:
        shutil.rmtree(tmp_root, ignore_errors=True)
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
