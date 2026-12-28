#!/usr/bin/env bash
# RIMEVIGIL (14978) - run the headless test suite (core + scene/input + starter smoke).
# usage: bash tests/run_all.sh            (from the package root, Godot 4.8 on PATH via GODOT_BIN or default VM path)
#        GODOT_BIN=/path/to/godot bash tests/run_all.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot48/Godot_v4.8-stable_linux.x86_64}"
cd "$ROOT" || exit 2
mkdir -p logs
FAIL=0

echo "== test_core.gd =="
timeout 600 "$GODOT_BIN" --headless --path reference --script "$ROOT/tests/test_core.gd" > logs/test_core.log 2>&1
RC=$?; echo "test_core exit=$RC"; tail -3 logs/test_core.log; [ "$RC" -eq 0 ] || FAIL=1

echo "== test_scene.gd =="
timeout 300 "$GODOT_BIN" --headless --path reference --script "$ROOT/tests/test_scene.gd" > logs/test_scene.log 2>&1
RC=$?; echo "test_scene exit=$RC"; tail -3 logs/test_scene.log; [ "$RC" -eq 0 ] || FAIL=1

echo "== starter smoke =="
timeout 60 "$GODOT_BIN" --headless --path starter --quit-after 10 > logs/starter_smoke.log 2>&1
RC=$?; echo "starter smoke exit=$RC"; grep -E "starter shell|SCRIPT ERROR|Parse Error" logs/starter_smoke.log | head -3; [ "$RC" -eq 0 ] || FAIL=1

if [ "$FAIL" -eq 0 ]; then echo "ALL_SUITE_DONE ok"; else echo "ALL_SUITE_DONE FAILED"; fi
exit "$FAIL"
