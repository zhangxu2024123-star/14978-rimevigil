#!/usr/bin/env bash
# RIMEVIGIL (14978) - dev probe: run the built-in autopilot headless.
# usage: tools/vm_probe.sh <workdir> [seed] [report_dt]
set -u
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot48/Godot_v4.8-stable_linux.x86_64}"
WORK="${1:?workdir}"
SEED="${2:-14978}"
REPORT="${3:-10}"
cd "$WORK" || exit 2
timeout 180 "$GODOT_BIN" --headless --path reference --script "$PWD/tools/probe_bot.gd" -- --seed="$SEED" --report="$REPORT"
RC=$?
echo "PROBE_EXIT=$RC"
exit "$RC"
