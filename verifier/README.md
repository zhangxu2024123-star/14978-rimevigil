# verifier/ — independent acceptance verifier for RIMEVIGIL (order 14978)

```
verify.py            STATIC (17) + orchestrator + RENDER checks (12) + JSON/log writer
harness_core.gd      the verifier's own oracle + its own pilot (GDScript, headless)
logs/                canonical outputs: verify_reference.json (ACCEPT), verify_starter.json (REJECT),
                     verify_neg_*.json (REJECT), harness.log/render.log/verify.log per candidate
```

## Run

```bash
# from the package root (14978/)
GODOT=~/tools/godot48/Godot_v4.8-stable_linux.x86_64

python3 verifier/verify.py --candidate reference --godot "$GODOT" \
  --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference
#   -> "VERIFY SUMMARY: 168/168 checks passed -> verdict=ACCEPT (STATIC 17/17, CONTRACT..FLOW 139/139, RENDER 12/12)"  exit 0

python3 verifier/verify.py --candidate starter --godot "$GODOT" --skip-render \
  --json verifier/logs/verify_starter.json --log-dir verifier/logs/starter       # REJECT, exit 1

# negative regressions
python3 variants/make_variants.py variants/generated
for v in neg_no_overheat neg_boss_no_phase neg_dash_no_iframes neg_no_combo_bonus; do
  python3 verifier/verify.py --candidate "variants/generated/$v" --godot "$GODOT" \
    --skip-render --json "verifier/logs/verify_$v.json" --log-dir "verifier/logs/$v"
done                                                                              # all REJECT, exit 1
```

Options: `--skip-render` (no Xvfb needed), `--keep-temp`, `--capture-speed 2.5`,
`--render-timeout 600`, `--harness-timeout 900`, `--json OUT`, `--log-dir DIR`, `--godot PATH`
(or env `GODOT_BIN`). The candidate dir is resolved relative to the package root; it is **copied
to a temp project first** (never modified). `harness_core.gd` is copied in as `_verify_harness.gd`,
run with `--headless --script`, and prints one `VERIFY_JSON:{...}` line.

Exit code: **0 = ACCEPT** (every executed check ok, no harness fatal), **1 = REJECT**.

## Why this is an independent oracle

- `harness_core.gd` does **not** import `tests/`, the candidate's `autopilot.gd` or any candidate test.
  It loads only `res://scripts/arena_core.gd` and talks to the public contract documented in
  `PROBLEM.md` §4 (methods, input dict, public state fields, constant values).
- It contains its **own pilot** (a GDScript re-implementation of a kiting/heat-aware bot) that plays
  the game through the same `step(dt, input)` / `choose_upgrade(i)` API a human uses; it never calls
  private helpers. Expected outcomes are recomputed from the written spec (numbers in PROBLEM.md
  §5–§6), not read from the candidate's own results.
- It measures game-rule facts itself: displacement per second, shot counts per second, heat after
  shots, overheat lock length, i-frame windows via injected probe bullets, kill score deltas,
  upgrade deltas, enemy distances/aim vectors/bullet direction histograms, teleport/lunge jumps,
  boss phase thresholds and bolt-rate windows, full-run results, 15 s digest equality.
- Sandbox probes (`debug_sandbox`, `debug_spawn(ai=false, hp_override)`) and `ebullets.append({...})`
  probe bullets are part of the documented contract in PROBLEM.md §4.3. Long boss windows top the
  probe player's HP each step so the subject survives; real-flow checks (victory/defeat/full run)
  do not.
- RENDER launches the real project under Xvfb/llvmpipe via the documented capture CLI, then
  independently: decodes every PNG (own zlib/filter-donor PNG reader), checks 1280×720, ≥20 KB,
  unique sha256 per frame, luminance std ≥ 6 and ≥ 40 sampled colours (non-blank), capture-log
  `CAPTURE … 1280x720 err=0` lines, manifest fields (`shots`/`shot_count`/`victory`/`defeat`/`retry`/
  `auto_pilot`/`audio_streams_loaded`/`audio_play_calls`), victory has grade + kills>100, defeat is
  wave-1 idle (<65 s, 0 kills), retry is fresh wave-1 at 100 HP, and the capture is labelled as
  auto-pilot (not claimed human).

## Groups / checks (reference: 168 = 17 + 139 + 12)

| group | # | what it establishes |
|---|---|---|
| STATIC | 17 | layout, Godot 4.8/GL/1280×720 project, 3 real scripts (size), 16 valid WAVs + provenance, **no network/process APIs**, no raster/font/other audio assets, no addons/GDExtension, no test/verifier files inside candidate, ASCII-only GDScript, no references to verifier helpers, package docs (8), SHA256SUMS ≥40 entries |
| CONTRACT | 7 | loads/instantiates, all 16 public methods, all 30 public state fields, constants (WAVE_COUNT 9, BOSS_HP 2500), 3 weapons, 6+1 enemy kinds, ≥13 upgrades |
| BOOT | 9 | title → start_run values, HP/position, zero counters, weapon mags/specs, first-step spawns, arena geometry |
| CONTROLS | 7 | walk speed/diagonal normalisation/bounds/idle, aim→shot direction & facing, sandbox clears the wave |
| WEAPONS | 13 | pulse shot+heat+cadence, auto reload, manual reload, cooldown 0.12 s, switch lock + preserved mags, scatter 5 pellets/17 heat, lance penetration |
| HEAT | 9 | overheat at 100, 2.0 s lock, no fire while locked, vent to 0 and can fire, passive cooling, bounds, cold-start shot 38 |
| DASH | 9 | injected bullet damage, hit i-frames, second bullet ignored, expiry, dash displacement/cooldown, dash i-frames, refused re-dash, ready again |
| SURGE | 9 | cost, 70 dmg inside 200px, not outside, clears bullets <260px only, 4.0 s flare, vents heat, flare cd ×0.8, flare dmg ×1.5, hit energy 1.6 |
| SCORE | 7 | first skitter kill 11/combo 1/window 3.0 s/kill energy, second kill 12→23, best combo, lapse after 3.0 s, archer base 15→17 |
| UPGRADES | 18 | 13 unique ids, unknown refused, every upgrade's effect (all 13), 2-stack cap, record/count, upgrade_info |
| ENEMIES | 14 | each archetype's defining behaviour: skitter close+touch; archer kite+telegraph+aimed; bulwark slow+10-ring; weaver zone+slow+3-fan; drifter self-destruct vs early-kill cancel; stalker teleport+lunge, melee-only |
| BOSS | 15 | spawn/HP/phase 1, fan ≥5/4 s, adds, 65%→phase2+shift shield+ring ≥14, phase-2 rate >22/2 s, 32%→phase3, ring ≥20, phase-3 rate > phase-2 & >40/2 s, real victory+grade+kill stats+summary, reset, sandbox kill stays combat |
| FLOW | 21 | independent pilot clears wave 1 → 3 distinct valid offers → choose_upgrade → wave 2/record/refusal; **full run VICTORY** (wave 9, all 6 archetypes + boss killed, 8 clears, 8 upgrades, 2 phases, kills>100, all weapons/surge/dash/reload used); grade consistency; 15 s digest determinism twice and after victory restart; idle DEFEAT (<65 s, 0 kills, HP 0) + clean restart; digest stability; take_events; goto_title; wave_total/enemy count |
| HARNESS | 1 | harness finished without fatal contract error |
| RENDER | 12 | capture exit 0 + CAPTURE_DONE; 12 `1280x720 err=0` lines; manifest ↔ PNGs; coverage of title/upgrade/4 waves/boss 1-2-3/victory/defeat/retry; PNG decode dims+size; unique frames; pixel variance/palette; victory/defeat/retry manifest semantics; auto-pilot label; 16 audio streams + >100 play calls |

Starter: **15/19** (STATIC 15/17 — missing arena_core.gd/autopilot.gd and script sizes; CONTRACT 0/1 — core script missing;
HARNESS 0/1 — fatal contract error) → REJECT. Negative totals: no_overheat 150/156, boss_no_phase 149/156,
dash_no_iframes 150/156, no_combo_bonus 153/156.
Negative regressions: each breaks exactly one family (HEAT / BOSS / DASH / SCORE) → REJECT
(`logs/verify_neg_*.json`).

## Limits of this verifier

- It checks behaviours against the **written** spec, not against every conceivable cheat: a
  candidate could special-case probe inputs if it were trying to game the verifier. The RENDER
  pixel checks are heuristics (non-blank + coverage + manifest), not a full visual/originality judgement;
  the human/agent rubric (`PLAYTEST_RUBRIC.md`) covers feel and originality.
- RENDER uses the candidate's own documented capture CLI (so a fake capture implementation could
  produce misleading frames); the manifest semantics + pixel statistics + static checks make this
  non-trivial, and the HARNESS group independently verifies the rules in headless mode.
- RENDER needs `xvfb-run`; on Windows/without Xvfb use `--skip-render` (verdict then rests on
  STATIC+HARNESS = 156 checks).
- The verifier is not proof of fun, balance, audio output or human playability; see the honest
  limits in `../ENVIRONMENT.md` §6 and `../HANDOFF.md`.
- Canonical evidence was produced on one Linux VM with Godot 4.8 + llvmpipe; Python 3.10 stdlib only.
