extends Node2D
## RIMEVIGIL (order 14978) - STARTING SHELL. DELIBERATELY INCOMPLETE.
##
## This placeholder boots in Godot 4.8, paints a labelled placeholder screen
## and exits cleanly. It contains NO game rules. Your task is to build the
## game described in the package's PROBLEM.md (see README.md next to this
## file for the short version and the acceptance contract).
##
## Missing on purpose (non-exhaustive):
##   * scripts/arena_core.gd  (all simulation + public contract API)
##   * weapons / heat / reload / dash / surge / combo / score
##   * six frostborn enemy AIs, waves, upgrade drafts, 3-phase Hoarfrost boss
##   * full flow: title -> run -> victory/defeat -> restart
##   * procedural presentation, HUD, audio playback, capture CLI
##
## The 16 original WAV assets in audio/ ARE provided (same as reference).
## They were synthesised by tools/gen_audio.py (see audio/PROVENANCE.txt).

const VIEW := Vector2(1280.0, 720.0)
var t := 0.0

const TODO := [
	"[ ] scripts/arena_core.gd : deterministic rules + documented public API",
	"[ ] WASD/arrows move, mouse aim, LMB fire, 1/2/3 weapon switch, R reload",
	"[ ] 3 weapons: PULSE CARBINE 24/1.10s, SCATTER COIL 6/1.50s, LANCE RAIL 4/1.90s",
	"[ ] shared CORE HEAT (100) -> 2.0s OVERHEAT lock; passive cooling 24/s after 0.3s",
	"[ ] SPACE dash (0.16s, i-frames, 1.25s cooldown); SHIFT THERMAL SURGE at 100 entropy",
	"[ ] 6 frostborn AIs: skitter, archer, bulwark, weaver, drifter, stalker",
	"[ ] 8 waves + 3-phase THE HOARFATHER boss (66% / 33% phase shifts)",
	"[ ] 13 stackable hearth sigils, 3-card draft after every wave",
	"[ ] title -> combat -> upgrade -> victory / defeat -> restart loop",
	"[ ] procedural art + HUD + audio, capture CLI (--capture-dir=... --scenario=full)",
]


func _ready() -> void:
	print("RIMEVIGIL starter shell v0 (INCOMPLETE) - placeholder only, no game rules")


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().quit()


func _draw() -> void:
	var f = ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.024, 0.043, 0.078))
	for i in range(8):
		draw_rect(Rect2(0, float(i) * 90.0, 1280, 91),
			Color(0.028 + 0.006 * float(i), 0.048 + 0.008 * float(i), 0.088 + 0.01 * float(i), 1.0))
	for i in range(40):
		var x = fmod(float(i) * 197.0 + 31.0, 1280.0)
		var y = fmod(float(i) * 113.0 + float(t) * (12.0 + float(i % 5) * 4.0), 720.0)
		draw_circle(Vector2(x, y), 1.4, Color(0.8, 0.9, 1.0, 0.35))
	# placeholder emblem (a broken ring - the real emblem is not implemented)
	draw_arc(Vector2(640, 130), 58.0, 0.5, PI * 1.4, 40, Color(0.43, 0.91, 0.95, 0.8), 4.0)
	draw_arc(Vector2(640, 130), 58.0, PI * 1.55, PI * 1.85, 16, Color(1.0, 0.72, 0.35, 0.9), 4.0)
	var title := "RIMEVIGIL"
	var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 84).x
	draw_string(f, Vector2(640.0 - tw * 0.5, 268.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 84, Color(0.94, 0.98, 1.0))
	draw_string(f, Vector2(392.0, 306.0), "STARTER SHELL - NOT THE GAME", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1.0, 0.45, 0.35))
	draw_string(f, Vector2(300.0, 338.0), "This shell boots and draws a placeholder. Every rule is missing.", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.55, 0.64, 0.72))
	var y := 386.0
	for line in TODO:
		draw_string(f, Vector2(190.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.82, 0.9, 0.96))
		y += 26.0
	draw_string(f, Vector2(413.0, 692.0), "READ PROBLEM.md  |  audio/ assets are provided  |  ESC quits this shell", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.64, 0.72))
