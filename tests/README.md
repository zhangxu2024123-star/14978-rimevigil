# tests/ — executable acceptance tests (pack-authored, player/CI-facing)

Both scripts run headless with Godot 4.8 and exit 0 only when every assertion passes.

```bash
GODOT=~/tools/godot48/Godot_v4.8-stable_linux.x86_64
"$GODOT" --headless --path reference --script "$PWD/tests/test_core.gd"    # 152 assertions
"$GODOT" --headless --path reference --script "$PWD/tests/test_scene.gd"   # 46 assertions
bash tests/run_all.sh                                                       # all of the above + starter smoke
```

## `test_core.gd` — 152 assertions, pure simulation

Loads `res://scripts/arena_core.gd` directly and covers, group by group:
boot/start, movement (speed, diagonal, bounds), the 3 weapons (cadence, magazines, auto/manual reload,
switch lock, 5-pellet scatter, piercing rail), heat/overheat (incl. the cold-start shot-38 overheat),
dash/i-frames, surge/FLARE, combo/score, all 13 upgrades (base behaviour + 2-stack cap + invalid id),
the 6 enemy archetypes (movement/shots/telegraph/zone/explosion/teleport), the boss (2500 HP, phase
thresholds at 66%/33%, shift shield + ring, phase-2/3 barrage rates, sandbox vs real victory), the
wave→upgrade→next-wave flow via the built-in pilot, a full pilot run to VICTORY, identical 15–20 s
determinism digests, a no-input DEFEAT, restart resets, snapshot/digest/events.

## `test_scene.gd` — 46 assertions, real `main.tscn` + real InputEvents

Instantiates the actual scene, switches off automatic processing and calls the scene's own
`_input(event)` / `_process(1/60)` (the same paths the OS keyboard/mouse drive). Covers: boot,
ENTER start, WASD hold through `_input`, mouse-motion aim, LMB fire, 1/2/3 switches, R reload,
SPACE dash, SHIFT surge, ESC pause freeze/resume, upgrade screen via the wave director (key 1 and
mouse-click card 2), lethal enemy bullet → defeat → `R` restart, a 1-HP boss shot with the mouse →
victory → `R` restart, ENTER back to title, and R-inside-pause restart.

## Notes

- No rendering or sound device is needed for these (Godot falls back to the dummy audio driver and
  logs ALSA warnings on the VM; they are harmless and expected).
- `test_scene.gd` drives fixed 1/60 ticks so its assertions do not depend on wall-clock frame rate.
- The full independent verifier is separate: see `../verifier/README.md`. Its harness is written
  independently of these tests and loads only the documented public contract in `PROBLEM.md` §4.
