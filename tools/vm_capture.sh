#!/usr/bin/env bash
# RIMEVIGIL (14978) - capture real 1280x720 frames on Linux (Xvfb + Mesa llvmpipe).
# usage: tools/vm_capture.sh <workdir> <outdir> [speed=2.5] [timeout=420]
set -u
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot48/Godot_v4.8-stable_linux.x86_64}"
WORK="${1:?workdir}"
OUT="${2:?outdir}"
SPEED="${3:-2.5}"
TMO="${4:-420}"
mkdir -p "$OUT"
cd "$WORK" || exit 2
timeout "$TMO" xvfb-run -a --server-args="-screen 0 1280x720x24" \
  env LIBGL_ALWAYS_SOFTWARE=1 "$GODOT_BIN" --path reference \
  --rendering-method gl_compatibility --resolution 1280x720 -- \
  --capture-dir="$OUT" --scenario=full --capture-speed="$SPEED"
RC=$?
echo "CAPTURE_EXIT=$RC"
exit "$RC"
