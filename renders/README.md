# renders/ — real 1280×720 frames from the running Godot project

Produced on the Linux VM with **Godot 4.8.stable.official.6b1d9928d**, `Xvfb` (1280×720×24) and
Mesa **llvmpipe** (`LIBGL_ALWAYS_SOFTWARE=1`, `--rendering-method gl_compatibility`):

```bash
bash tools/vm_capture.sh "$PWD" "$PWD/renders" 2.5 420
# = xvfb-run -a --server-args="-screen 0 1280x720x24" env LIBGL_ALWAYS_SOFTWARE=1 \
#   godot --path reference --rendering-method gl_compatibility --resolution 1280x720 -- \
#   --capture-dir=$PWD/renders --scenario=full --capture-speed=2.5
```

Raw run log (VM): `../logs/capture_vm.log`. Each frame is written by the game itself with
`get_viewport().get_texture().get_image().save_png(path)` right after
`await RenderingServer.frame_post_draw`; no post-processing, no compositing, no upscaling.

| file | when it was captured (state) |
|---|---|
| `01_title.png` | title screen, ~1.2 s after boot |
| `02_wave1_combat.png` | wave 1, wave_time ≥ 6.5 s, ≥3 kills (pilot) |
| `03_upgrade_screen.png` | first upgrade draft after wave 1 (3 sigil cards) |
| `04_wave3_combat.png` | wave 3, wave_time ≥ 5 s |
| `05_wave6_combat.png` | wave 6, wave_time ≥ 5.5 s |
| `06_wave8_swarm.png` | wave 8, wave_time ≥ 7 s (crowded) |
| `07_boss_phase1.png` | wave 9, boss phase 1, wave_time ≥ 4.5 s |
| `08_boss_phase2.png` | boss phase 2, 2.7 s after the shift shield dropped |
| `09_boss_phase3.png` | boss phase 3, 2.5 s after the shift shield dropped |
| `10_victory.png` | victory result screen (0.85 s after boss death) |
| `11_defeat.png` | a NEW run with **no pilot input** — real idle defeat, 0.55 s after HP hit 0 |
| `12_retry_after_defeat.png` | 0.7 s after the same `_begin_run()` path the R key calls (wave 1, HP 100) |

`capture_manifest.json` is written by the same capture run: `shots`, `shot_count`,
`victory`/`defeat`/`retry` result blobs, `auto_pilot: true`, `note`, `audio_streams_loaded: 16`,
`audio_play_calls`, `engine`, `seed`.

**Honesty**: gameplay / draft / boss / victory frames are driven by the built-in **auto-pilot**
(`AUTO-PILOT CAPTURE` tag drawn top-centre in capture mode). They are not human play. The defeat
frame is a real no-input run; retry is the real restart path. The VM has **no sound card**; WAVs
are loaded and played through Godot's dummy audio driver (not listened to). See `../ENVIRONMENT.md`
§6, `../CHANGES.md` and `../HANDOFF.md`.
