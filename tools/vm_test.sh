#!/usr/bin/env bash
# RIMEVIGIL (14978) - run a headless GDScript test scene on the VM.
# usage: tools/vm_test.sh <workdir> <script path relative to workdir> <log> [timeout=600]
set -u
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot48/Godot_v4.8-stable_linux.x86_64}"
WORK="${1:?workdir}"
SCRIPT="${2:?script}"
LOG="${3:?log}"
TMO="${4:-600}"
cd "$WORK" || exit 2
timeout "$TMO" "$GODOT_BIN" --headless --path reference --script "$WORK/$SCRIPT" > "$LOG" 2>&1
RC=$?
echo "TEST_EXIT=$RC"
exit "$RC"
