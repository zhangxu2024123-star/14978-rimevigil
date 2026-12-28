#!/usr/bin/env bash
# RIMEVIGIL (14978) - canonical full evidence pipeline (Linux VM, Godot 4.8 + Xvfb/llvmpipe).
# usage: bash tools/vm_full.sh            (from the package root)
# It never touches the candidate sources; it only writes logs, renders and verifier output.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot48/Godot_v4.8-stable_linux.x86_64}"
export GODOT_BIN
cd "$ROOT" || exit 2
mkdir -p logs verifier/logs
TOTAL=0

echo "== tests/run_all.sh =="
bash tests/run_all.sh > logs/run_all_console.log 2>&1
RC=$?; echo "run_all rc=$RC"; tail -2 logs/run_all_console.log; [ "$RC" -eq 0 ] || TOTAL=1

echo "== capture renders/ =="
rm -f renders/*.png renders/capture_manifest.json
bash tools/vm_capture.sh "$ROOT" "$ROOT/renders" 2.5 420 > logs/capture_vm.log 2>&1
RC=$?; echo "capture rc=$RC"; tail -2 logs/capture_vm.log; [ "$RC" -eq 0 ] || TOTAL=1

echo "== verify reference (full: STATIC + HARNESS + RENDER) =="
python3 verifier/verify.py --candidate reference --godot "$GODOT_BIN" \
  --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference \
  > logs/verify_reference_console.log 2>&1
RC=$?; echo "verify reference rc=$RC"; tail -2 logs/verify_reference_console.log; [ "$RC" -eq 0 ] || TOTAL=1

echo "== verify starter (skip-render, must REJECT) =="
python3 verifier/verify.py --candidate starter --godot "$GODOT_BIN" --skip-render \
  --json verifier/logs/verify_starter.json --log-dir verifier/logs/starter \
  > logs/verify_starter_console.log 2>&1
RC=$?; echo "verify starter rc=$RC"; tail -1 logs/verify_starter_console.log; [ "$RC" -eq 1 ] || TOTAL=1

echo "== generate + verify negative variants (must all REJECT) =="
rm -rf variants/generated
python3 variants/make_variants.py variants/generated > logs/variants_make.log 2>&1 || TOTAL=1
for V in neg_no_overheat neg_boss_no_phase neg_dash_no_iframes neg_no_combo_bonus; do
  python3 verifier/verify.py --candidate "variants/generated/$V" --godot "$GODOT_BIN" --skip-render \
    --json "verifier/logs/verify_${V}.json" --log-dir "verifier/logs/$V" \
    > "logs/verify_${V}_console.log" 2>&1
  RC=$?
  echo "$V rc=$RC"; tail -1 "logs/verify_${V}_console.log"
  [ "$RC" -eq 1 ] || TOTAL=1
done

echo "VM_FULL_DONE rc=$TOTAL"
exit "$TOTAL"
