extends Node2D
## RIMEVIGIL - The Last Hearth (order 14978)
## Presentation layer: 100% procedural vector art + procedural WAV audio.
## All rules live in scripts/arena_core.gd (deterministic simulation).

const CoreScript = preload("res://scripts/arena_core.gd")
const AutoScript = preload("res://scripts/autopilot.gd")

const VIEW := Vector2(1280.0, 720.0)
const STEP := 1.0 / 60.0
const GAME_SEED := 14978

# palette
const C_BG := Color(0.024, 0.043, 0.078)
const C_PANEL := Color(0.043, 0.075, 0.118, 0.94)
const C_PANEL_HI := Color(0.063, 0.106, 0.16, 0.96)
const C_LINE := Color(0.25, 0.38, 0.5, 0.65)
const C_ICE := Color(0.62, 0.83, 0.95)
const C_CYAN := Color(0.43, 0.91, 0.95)
const C_TEAL := Color(0.35, 0.84, 0.74)
const C_MINT := Color(0.68, 1.0, 0.86)
const C_LAV := Color(0.72, 0.68, 1.0)
const C_VIOLET := Color(0.72, 0.5, 0.96)
const C_AMBER := Color(1.0, 0.72, 0.35)
const C_ORANGE := Color(1.0, 0.48, 0.28)
const C_RED := Color(1.0, 0.32, 0.3)
const C_WHITE := Color(0.95, 0.98, 1.0)
const C_DIM := Color(0.55, 0.64, 0.72)

const WAVE_BANNERS := [
	"", "WAVE 01  |  FIRST FROST", "WAVE 02  |  COLD ARITHMETIC", "WAVE 03  |  PRESSURE RIDGE",
	"WAVE 04  |  WHITE NOISE", "WAVE 05  |  GLASS TIDE", "WAVE 06  |  LANTERN LOSS",
	"WAVE 07  |  HOARLOCK", "WAVE 08  |  LAST LIGHT", "WAVE 09  |  THE HOARFATHER",
]

var core = null
var bot = null
var paused := false

var anim_t := 0.0
var keys_held: Dictionary = {}
var mouse_world := Vector2(640.0, 300.0)
var mouse_down := false
var edge: Dictionary = {"dash": false, "surge": false, "reload": false, "switch_to": -1}
var sim_accum := 0.0

var banner_text := ""
var banner_sub := ""
var banner_t := 0.0
var last_wave_seen := -1
var prev_state := "title"

var particles: Array = []
var rings: Array = []
var floaters: Array = []
var trail: Array = []
var shake := 0.0
var hurt_flash := 0.0
var surge_flash := 0.0

var audio: Dictionary = {}
var sfx_players: Array = []
var sfx_cursor := 0
var music_player: AudioStreamPlayer = null
var sfx_last: Dictionary = {}
var audio_events := 0

var stars: Array = []
var snow: Array = []
var cracks: Array = []
var vrng := RandomNumberGenerator.new()

var prev_shots := 0
var prev_hits := 0
var prev_kills := 0

# ---- capture / evidence mode (only active with --capture-dir=...)
var capture_mode := false
var capture_dir := ""
var capture_speed := 2.5
var scenario := "full"
var cap_stage := 0
var cap_wait := 0.0
var cap_shots := 0
var cap_done := false
var cap_autopilot := true
var cap_manifest: Dictionary = {}
var cap_shot_names: Array = []
var cap_started_ms := 0
var cap_phase_t := 0.0
var cap_upgrade_wait := 0.0
var auto_play := false


func _ready() -> void:
	_parse_args()
	core = CoreScript.new()
	bot = AutoScript.new()
	vrng.seed = 98714978
	_build_scenery()
	_build_audio()
	cap_started_ms = Time.get_ticks_msec()
	print("RIMEVIGIL boot v%s seed=%d mode=%s" % [CoreScript.VERSION, GAME_SEED, ("capture:" + scenario) if capture_mode else "human"])
	set_process(true)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s = String(a)
		if s.begins_with("--capture-dir="):
			capture_mode = true
			capture_dir = s.substr("--capture-dir=".length())
		elif s.begins_with("--scenario="):
			scenario = s.substr("--scenario=".length())
		elif s.begins_with("--capture-speed="):
			capture_speed = clampf(float(s.substr("--capture-speed=".length())), 0.5, 8.0)
		elif s == "--autoplay":
			auto_play = true
	if capture_mode:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(capture_dir))


# ================================================================ scenery data
func _build_scenery() -> void:
	for i in range(130):
		stars.append({
			"x": vrng.randf_range(0.0, 1280.0), "y": vrng.randf_range(0.0, 500.0),
			"r": vrng.randf_range(0.5, 1.9), "a": vrng.randf_range(0.25, 0.8),
			"sp": vrng.randf_range(0.4, 1.8), "ph": vrng.randf_range(0.0, TAU),
		})
	for i in range(110):
		snow.append({
			"x": vrng.randf_range(-40.0, 1320.0), "y": vrng.randf_range(0.0, 760.0),
			"sp": vrng.randf_range(14.0, 52.0), "drift": vrng.randf_range(6.0, 26.0),
			"r": vrng.randf_range(0.8, 2.4), "a": vrng.randf_range(0.18, 0.55),
			"ph": vrng.randf_range(0.0, TAU),
		})
	var arena = CoreScript.ARENA
	for i in range(16):
		var pts: Array = []
		var p = Vector2(vrng.randf_range(arena.position.x + 40, arena.end.x - 40), vrng.randf_range(arena.position.y + 40, arena.end.y - 40))
		pts.append(p)
		var ang = vrng.randf_range(0.0, TAU)
		for k in range(vrng.randi_range(3, 6)):
			ang += vrng.randf_range(-0.7, 0.7)
			p += Vector2.from_angle(ang) * vrng.randf_range(22.0, 70.0)
			p.x = clampf(p.x, arena.position.x + 20, arena.end.x - 20)
			p.y = clampf(p.y, arena.position.y + 20, arena.end.y - 20)
			pts.append(p)
		cracks.append(pts)


# ================================================================ audio
func _build_audio() -> void:
	var names = ["sfx_pulse", "sfx_scatter", "sfx_lance", "sfx_hit", "sfx_kill", "sfx_hurt",
		"sfx_dash", "sfx_surge", "sfx_overheat", "sfx_reload", "sfx_upgrade",
		"sfx_boss_phase", "sfx_victory", "sfx_defeat", "sfx_click", "music_hearth"]
	for nm in names:
		var path = ProjectSettings.globalize_path("res://audio/%s.wav" % nm)
		if FileAccess.file_exists(path):
			var st = AudioStreamWAV.load_from_file(path)
			if st != null:
				audio[nm] = st
	for i in range(10):
		var pl = AudioStreamPlayer.new()
		pl.bus = "Master"
		add_child(pl)
		sfx_players.append(pl)
	if audio.has("music_hearth"):
		music_player = AudioStreamPlayer.new()
		music_player.stream = audio["music_hearth"]
		music_player.volume_db = -16.0
		add_child(music_player)
		music_player.finished.connect(_on_music_finished)
		music_player.play()


func _on_music_finished() -> void:
	if music_player != null and music_player.stream != null:
		music_player.play()


func _play_sfx(nm: String, vol_db: float = -6.0, pitch: float = 1.0) -> void:
	if not audio.has(nm):
		return
	var now = Time.get_ticks_msec()
	if sfx_last.has(nm) and now - int(sfx_last[nm]) < 45:
		return
	sfx_last[nm] = now
	audio_events += 1
	if sfx_players.is_empty():
		return
	var pl = sfx_players[sfx_cursor]
	sfx_cursor = (sfx_cursor + 1) % sfx_players.size()
	pl.stream = audio[nm]
	pl.volume_db = vol_db
	pl.pitch_scale = pitch
	pl.play()


# ================================================================ input
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kc = event.keycode
		if event.pressed:
			keys_held[kc] = true
			if not event.echo:
				_on_key_press(kc)
		else:
			keys_held.erase(kc)
	elif event is InputEventMouseMotion:
		mouse_world = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			mouse_world = event.position
			mouse_down = true
			_on_click(event.position)
		else:
			mouse_down = false


func _on_key_press(kc: int) -> void:
	match core.state:
		"title":
			if kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE:
				_begin_run()
		"combat":
			if kc == KEY_ESCAPE:
				paused = not paused
				_play_sfx("sfx_click", -14.0)
			elif paused:
				if kc == KEY_R:
					_begin_run()
				elif kc == KEY_Q:
					_go_title()
			else:
				if kc == KEY_SPACE:
					edge.dash = true
				elif kc == KEY_SHIFT or kc == KEY_E:
					edge.surge = true
				elif kc == KEY_R:
					edge.reload = true
				elif kc == KEY_1:
					edge.switch_to = 0
				elif kc == KEY_2:
					edge.switch_to = 1
				elif kc == KEY_3:
					edge.switch_to = 2
		"upgrade":
			if kc == KEY_ESCAPE:
				paused = not paused
			elif not paused and (kc == KEY_1 or kc == KEY_KP_1):
				_choose_card(0)
			elif not paused and (kc == KEY_2 or kc == KEY_KP_2):
				_choose_card(1)
			elif not paused and (kc == KEY_3 or kc == KEY_KP_3):
				_choose_card(2)
		"victory", "defeat":
			if kc == KEY_R:
				_begin_run()
			elif kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_ESCAPE:
				_go_title()


func _on_click(pos: Vector2) -> void:
	match core.state:
		"title":
			_begin_run()
		"upgrade":
			if paused:
				return
			for i in range(core.upgrade_offer.size()):
				var rect = _card_rect(i, core.upgrade_offer.size())
				if rect.has_point(pos):
					_choose_card(i)
		"victory", "defeat":
			if _restart_rect().has_point(pos):
				_begin_run()
			elif _title_rect().has_point(pos):
				_go_title()


func _choose_card(i: int) -> void:
	if core.state != "upgrade":
		return
	if i >= 0 and i < core.upgrade_offer.size():
		if core.choose_upgrade(i):
			_play_sfx("sfx_upgrade", -8.0)
			paused = false


func _begin_run() -> void:
	core.start_run(GAME_SEED)
	bot.reset()
	paused = false
	sim_accum = 0.0
	particles.clear()
	rings.clear()
	floaters.clear()
	trail.clear()
	shake = 0.0
	hurt_flash = 0.0
	surge_flash = 0.0
	edge = {"dash": false, "surge": false, "reload": false, "switch_to": -1}
	keys_held.clear()
	mouse_down = false
	last_wave_seen = 1
	banner_text = WAVE_BANNERS[1]
	banner_sub = "HOLD THE HEARTH"
	banner_t = 2.4
	prev_shots = 0
	prev_hits = 0
	prev_kills = 0
	_play_sfx("sfx_click", -10.0)


func autopilot_off_by_default() -> bool:
	return not capture_mode and not auto_play


func _go_title() -> void:
	core.goto_title()
	paused = false
	particles.clear()
	rings.clear()
	floaters.clear()
	trail.clear()
	banner_t = 0.0
	last_wave_seen = -1
	_play_sfx("sfx_click", -12.0)


# ================================================================ process
func _process(delta: float) -> void:
	anim_t += delta
	if capture_mode and not cap_done:
		_capture_update(delta)
	# ---- simulation stepping (fixed 1/60 logic step, deterministic)
	if core.state == "combat" and not paused:
		var scale := capture_speed if capture_mode else 1.0
		sim_accum += delta * scale
		var n := 0
		while sim_accum >= STEP and n < 12:
			sim_accum -= STEP
			n += 1
			var inp = _current_input()
			core.step(STEP, inp)
			edge = {"dash": false, "surge": false, "reload": false, "switch_to": -1}
			if core.state != "combat":
				break
		if n >= 12:
			sim_accum = 0.0
	elif core.state == "upgrade" and capture_mode and not paused and cap_autopilot:
		cap_upgrade_wait += delta
		if cap_upgrade_wait > 0.55:
			cap_upgrade_wait = 0.0
			var idx = bot.choose_offer(core)
			if core.choose_upgrade(idx):
				_play_sfx("sfx_upgrade", -8.0)
	else:
		cap_upgrade_wait = 0.0

	# ---- drain simulation events -> visuals / audio
	var evs = core.take_events()
	for ev in evs:
		_on_event(ev)
	if core.state == "combat" and core.wave != last_wave_seen:
		last_wave_seen = core.wave
		banner_text = WAVE_BANNERS[clampi(core.wave, 0, WAVE_BANNERS.size() - 1)]
		if core.wave == 9:
			banner_sub = "THE HOARFATHER DESCENDS"
		else:
			banner_sub = "HOLD THE HEARTH"
		banner_t = 2.2
	# hit ticks (stats delta, throttled)
	if int(core.stats.hits) != prev_hits:
		prev_hits = int(core.stats.hits)
		if int(core.stats.hits) % 2 == 0:
			_play_sfx("sfx_hit", -20.0, 0.9 + 0.2 * float(int(core.stats.hits) % 5) * 0.25)
	if int(core.stats.shots) != prev_shots:
		prev_shots = int(core.stats.shots)
	# ---- visual timers (real delta, never feed back into simulation)
	_update_visuals(delta)
	queue_redraw()


func _current_input() -> Dictionary:
	if capture_mode and cap_autopilot:
		return bot.think(core, STEP)
	if auto_play and core.state == "combat":
		return bot.think(core, STEP)
	var mv := Vector2.ZERO
	if keys_held.has(KEY_A) or keys_held.has(KEY_LEFT):
		mv.x -= 1.0
	if keys_held.has(KEY_D) or keys_held.has(KEY_RIGHT):
		mv.x += 1.0
	if keys_held.has(KEY_W) or keys_held.has(KEY_UP):
		mv.y -= 1.0
	if keys_held.has(KEY_S) or keys_held.has(KEY_DOWN):
		mv.y += 1.0
	return {
		"move": mv, "aim": mouse_world, "fire": mouse_down,
		"reload": edge.reload, "dash": edge.dash, "surge": edge.surge,
		"switch_to": edge.switch_to,
	}


func _update_visuals(delta: float) -> void:
	banner_t = maxf(0.0, banner_t - delta)
	shake = maxf(0.0, shake - delta * 30.0)
	hurt_flash = maxf(0.0, hurt_flash - delta * 2.2)
	surge_flash = maxf(0.0, surge_flash - delta * 3.0)
	var i := particles.size() - 1
	while i >= 0:
		var pt = particles[i]
		pt.t = float(pt.t) - delta
		if float(pt.t) <= 0.0:
			particles.remove_at(i)
		else:
			pt.pos = pt.pos + pt.vel * delta
			pt.vel = pt.vel * (1.0 - minf(0.9, float(pt.drag) * delta))
		i -= 1
	i = rings.size() - 1
	while i >= 0:
		var rg = rings[i]
		rg.t = float(rg.t) - delta
		if float(rg.t) <= 0.0:
			rings.remove_at(i)
		else:
			var u: float = 1.0 - float(rg.t) / float(rg.life)
			rg.r = float(rg.r0) + (float(rg.r1) - float(rg.r0)) * (1.0 - pow(1.0 - u, 2.0))
		i -= 1
	i = floaters.size() - 1
	while i >= 0:
		var fl = floaters[i]
		fl.t = float(fl.t) - delta
		if float(fl.t) <= 0.0:
			floaters.remove_at(i)
		else:
			fl.pos = fl.pos + Vector2(0.0, -26.0 * delta)
		i -= 1
	i = trail.size() - 1
	while i >= 0:
		trail[i].t = float(trail[i].t) - delta
		if float(trail[i].t) <= 0.0:
			trail.remove_at(i)
		i -= 1
	if core.state == "combat" and core.player is Dictionary and not core.player.is_empty():
		if float(core.player.dash_t) > 0.0:
			trail.append({"pos": core.player.pos, "t": 0.24})


# ================================================================ events -> fx
func _burst(pos: Vector2, count: int, color: Color, speed: float = 190.0, size: float = 3.0, life: float = 0.5, spread_angle: float = TAU, base_angle: float = 0.0) -> void:
	for k in range(count):
		var a = base_angle + vrng.randf_range(-spread_angle * 0.5, spread_angle * 0.5)
		var sp = speed * vrng.randf_range(0.25, 1.0)
		particles.append({
			"pos": pos, "vel": Vector2.from_angle(a) * sp, "t": life * vrng.randf_range(0.5, 1.0),
			"life": life, "color": color, "size": size * vrng.randf_range(0.5, 1.3), "drag": 2.5,
		})


func _ring(pos: Vector2, r0: float, r1: float, life: float, color: Color, width: float = 3.0) -> void:
	rings.append({"pos": pos, "r": r0, "r0": r0, "r1": r1, "t": life, "life": life, "color": color, "width": width})


func _float(pos: Vector2, text: String, color: Color, size: int = 18, life: float = 0.9) -> void:
	floaters.append({"pos": pos, "text": text, "t": life, "life": life, "color": color, "size": size})


func _on_event(ev: Dictionary) -> void:
	var t = String(ev.type)
	match t:
		"fire":
			var wi = int(ev.get("wi", 0))
			var p: Vector2 = core.player.pos
			var f: Vector2 = core.player.facing
			var nm = ["sfx_pulse", "sfx_scatter", "sfx_lance"][clampi(wi, 0, 2)]
			var vol = [-15.0, -10.0, -7.0][clampi(wi, 0, 2)]
			_play_sfx(nm, vol, 0.94 + vrng.randf_range(0.0, 0.12))
			var col = [C_CYAN, C_MINT, C_LAV][clampi(wi, 0, 2)]
			_burst(p + f * 22.0, 3 if wi == 0 else 6, col, 240.0, 2.4, 0.18, 0.7, f.angle())
		"kill":
			var pos: Vector2 = ev.pos
			var kind = String(ev.get("kind", "skitter"))
			var col = _enemy_color(kind)
			var n = 26 if kind == "hoarfrost" else (12 if kind == "bulwark" else 8)
			_burst(pos, n, col, 260.0, 3.2, 0.6)
			_burst(pos, maxi(3, n / 3), C_WHITE, 140.0, 2.0, 0.35)
			_ring(pos, 6.0, 46.0 if kind == "hoarfrost" else 30.0, 0.42, col, 2.5)
			_float(pos + Vector2(0, -18), "+%d" % int(ev.get("gain", 0)), C_AMBER if int(ev.get("combo", 0)) >= 8 else C_ICE, 17)
			_play_sfx("sfx_kill", -13.0, 0.9 + vrng.randf_range(0.0, 0.25))
			if kind == "hoarfrost":
				_ring(pos, 20.0, 420.0, 1.1, C_WHITE, 6.0)
				_ring(pos, 10.0, 320.0, 0.8, C_AMBER, 3.0)
				_burst(pos, 60, C_AMBER, 420.0, 4.0, 1.2)
				shake = 16.0
		"hurt":
			hurt_flash = 0.65
			shake = 11.0
			_burst(core.player.pos, 12, C_RED, 210.0, 3.0, 0.45)
			_play_sfx("sfx_hurt", -5.0)
		"dash":
			_play_sfx("sfx_dash", -11.0, 1.0 + vrng.randf_range(-0.06, 0.06))
			_ring(ev.pos, 4.0, 30.0, 0.3, C_CYAN, 2.0)
			_burst(ev.pos, 6, C_CYAN, 110.0, 2.2, 0.3)
		"surge":
			surge_flash = 0.7
			shake = maxf(shake, 9.0)
			var radius = float(ev.get("radius", 200.0))
			_ring(ev.pos, 20.0, radius * 1.15, 0.55, C_AMBER, 6.0)
			_ring(ev.pos, 10.0, radius * 0.75, 0.4, C_WHITE, 3.0)
			_burst(ev.pos, 46, C_AMBER, radius * 2.2, 3.4, 0.7)
			_float(ev.pos + Vector2(0, -34), "THERMAL SURGE", C_AMBER, 22, 1.1)
			_play_sfx("sfx_surge", -3.0)
		"overheat":
			_float(core.player.pos + Vector2(0, -30), "OVERHEAT", C_ORANGE, 20, 1.0)
			_play_sfx("sfx_overheat", -8.0)
		"cooled":
			_float(core.player.pos + Vector2(0, -30), "VENTED", C_CYAN, 17, 0.8)
		"reload":
			_play_sfx("sfx_reload", -14.0)
		"switch":
			_play_sfx("sfx_click", -16.0, 1.2)
		"zone":
			_ring(ev.pos, 8.0, 80.0, 0.5, C_ICE, 2.0)
			_play_sfx("sfx_reload", -24.0, 0.55)
		"explode":
			_ring(ev.pos, 8.0, 100.0, 0.45, C_ORANGE, 4.0)
			_burst(ev.pos, 18, C_ORANGE, 300.0, 3.2, 0.55)
			shake = maxf(shake, 5.0)
			_play_sfx("sfx_scatter", -10.0, 0.7)
		"slam":
			_ring(ev.pos, 10.0, 120.0, 0.5, C_LAV, 3.0)
			_burst(ev.pos, 10, C_LAV, 220.0, 2.6, 0.4)
			_play_sfx("sfx_scatter", -18.0, 0.6)
		"blink":
			_ring(ev.pos, 4.0, 34.0, 0.35, C_VIOLET, 2.0)
			_ring(ev.to, 4.0, 34.0, 0.35, C_VIOLET, 2.0)
			_burst(ev.pos, 6, C_VIOLET, 150.0, 2.2, 0.3)
		"boss_spawn":
			banner_text = "THE HOARFATHER"
			banner_sub = "KEEPER OF THE LONG NIGHT"
			banner_t = 2.8
			shake = 7.0
			_play_sfx("sfx_boss_phase", -5.0)
		"boss_phase":
			var ph = int(ev.get("phase", 2))
			banner_text = "PHASE II  |  THE TIDE TURNS" if ph == 2 else "PHASE III  |  LAST LIGHT"
			banner_sub = "THE HOARFATHER"
			banner_t = 2.4
			shake = 13.0
			surge_flash = 0.55
			var bp: Vector2 = core.player.pos
			if not core.boss.is_empty():
				bp = core.boss.pos
			_ring(bp, 10.0, 320.0, 0.7, C_VIOLET if ph == 2 else C_ORANGE, 5.0)
			_play_sfx("sfx_boss_phase", -3.0, 0.92 + 0.1 * float(ph))
		"wave_clear":
			banner_text = "WAVE %02d CLEARED" % int(ev.get("wave", 1))
			banner_sub = "+%d SCORE  |  HEARTHLIGHT +8" % int(ev.get("bonus", 0))
			banner_t = 1.6
			_play_sfx("sfx_upgrade", -10.0)
		"upgrade":
			_burst(core.player.pos, 14, C_AMBER, 150.0, 2.6, 0.6)
			_ring(core.player.pos, 10.0, 70.0, 0.5, C_AMBER, 2.5)
		"victory":
			shake = 6.0
			surge_flash = 0.8
			_play_sfx("sfx_victory", -2.0)
		"defeat":
			shake = 14.0
			hurt_flash = 0.9
			_play_sfx("sfx_defeat", -2.0)


func _enemy_color(kind: String) -> Color:
	match kind:
		"skitter": return C_ICE
		"archer": return C_CYAN
		"bulwark": return C_LAV
		"weaver": return C_VIOLET
		"drifter": return C_ORANGE
		"stalker": return C_RED
		"hoarfrost": return C_AMBER
	return C_ICE


# ================================================================ capture mode
func _capture_update(delta: float) -> void:
	cap_wait += delta
	if cap_wait > 900.0:
		print("CAPTURE_ABORT timeout")
		cap_done = true
		get_tree().quit(3)
		return
	match cap_stage:
		0:
			if anim_t > 1.2 and cap_wait > 1.2:
				_take_shot("01_title.png")
				cap_stage = 1
				cap_wait = 0.0
		1:
			if cap_wait > 0.35:
				cap_autopilot = true
				_begin_run()
				cap_stage = 2
				cap_wait = 0.0
		2:
			if core.state == "combat" and core.wave == 1 and core.wave_time >= 6.5 and core.kills >= 3:
				_take_shot("02_wave1_combat.png")
				cap_stage = 3
				cap_wait = 0.0
			elif core.state == "defeat":
				_capture_fail("died during wave 1")
		3:
			if core.state == "upgrade" and cap_wait > 0.25:
				_take_shot("03_upgrade_screen.png")
				cap_stage = 4
				cap_wait = 0.0
		4:
			if core.state == "combat" and core.wave >= 3 and core.wave_time >= 5.0:
				_take_shot("04_wave3_combat.png")
				cap_stage = 5
				cap_wait = 0.0
			elif core.state == "defeat":
				_capture_fail("died before wave 3")
		5:
			if core.state == "combat" and core.wave >= 6 and core.wave_time >= 5.5:
				_take_shot("05_wave6_combat.png")
				cap_stage = 6
				cap_wait = 0.0
			elif core.state == "defeat":
				_capture_fail("died before wave 6")
		6:
			if core.state == "combat" and core.wave >= 8 and core.wave_time >= 7.0:
				_take_shot("06_wave8_swarm.png")
				cap_stage = 7
				cap_wait = 0.0
			elif core.state == "defeat":
				_capture_fail("died before wave 8")
		7:
			if core.state == "combat" and not core.boss.is_empty() and float(core.boss.spawn_t) <= 0.0 and int(core.boss.phase) == 1 and core.wave_time >= 4.5:
				_take_shot("07_boss_phase1.png")
				cap_stage = 8
				cap_wait = 0.0
			elif core.state == "defeat":
				_capture_fail("died before boss")
		8:
			if core.state == "victory":
				cap_stage = 11
				cap_wait = 0.0
			elif core.state == "combat" and not core.boss.is_empty():
				if int(core.boss.phase) == 2:
					cap_phase_t += delta
					if cap_phase_t > 2.7 and float(core.boss.shift_inv) <= 0.0:
						_take_shot("08_boss_phase2.png")
						cap_stage = 9
						cap_phase_t = 0.0
			elif core.state == "defeat":
				_capture_fail("died during boss phase 1")
		9:
			if core.state == "victory":
				cap_stage = 11
				cap_wait = 0.0
			elif core.state == "combat" and not core.boss.is_empty() and int(core.boss.phase) == 3:
				cap_phase_t += delta
				if cap_phase_t > 2.5 and float(core.boss.shift_inv) <= 0.0:
					_take_shot("09_boss_phase3.png")
					cap_stage = 10
					cap_phase_t = 0.0
			elif core.state == "defeat":
				_capture_fail("died during boss phase 2")
		10:
			if core.state == "victory":
				cap_stage = 11
				cap_wait = 0.0
			elif core.state == "defeat":
				_capture_fail("died during boss phase 3")
		11:
			if core.state == "victory" and cap_wait > 0.85:
				_take_shot("10_victory.png")
				cap_manifest["victory"] = _result_blob()
				cap_stage = 12
				cap_wait = 0.0
		12:
			if cap_wait > 0.5:
				# deliberate new run with NO pilot input: a real defeat path
				cap_autopilot = false
				_begin_run()
				cap_stage = 13
				cap_wait = 0.0
		13:
			if core.state == "defeat" and cap_wait > 0.55:
				_take_shot("11_defeat.png")
				cap_manifest["defeat"] = _result_blob()
				cap_stage = 14
				cap_wait = 0.0
		14:
			if cap_wait > 0.45:
				# drive the same key handler the OS keyboard feeds
				_begin_run()
				cap_autopilot = false
				cap_stage = 15
				cap_wait = 0.0
		15:
			if cap_wait > 0.7 and core.state == "combat":
				_take_shot("12_retry_after_defeat.png")
				cap_manifest["retry"] = {
					"state": core.state, "wave": core.wave, "hp": core.player.hp,
					"kills": core.kills, "score": core.score,
				}
				cap_stage = 16
				cap_wait = 0.0
		16:
			if cap_wait > 0.5:
				_finish_capture()


func _result_blob() -> Dictionary:
	var r = core.result_summary()
	return {
		"state": r.state, "wave": r.wave, "wave_name": r.wave_name, "kills": r.kills,
		"score": r.score, "best_combo": r.best_combo, "hp": r.hp, "max_hp": r.max_hp,
		"time": r.time, "grade": r.grade, "upgrades": r.upgrades,
	}


func _capture_fail(why: String) -> void:
	print("CAPTURE_ABORT %s wave=%d t=%.1f hp=%.1f" % [why, core.wave, core.run_time, core.player.hp])
	cap_done = true
	get_tree().quit(4)


func _finish_capture() -> void:
	cap_done = true
	cap_manifest["shots"] = cap_shot_names.duplicate()
	cap_manifest["shot_count"] = cap_shots
	cap_manifest["auto_pilot"] = true
	cap_manifest["note"] = "Screens captured from the real running viewport (Xvfb+llvmpipe). Gameplay/upgrade/boss/victory run by the built-in AUTO-PILOT; defeat/retry from a new run with no pilot input; retry uses the same _begin_run() path as the R key."
	cap_manifest["playfield"] = "1280x720"
	cap_manifest["seed"] = GAME_SEED
	cap_manifest["engine"] = Engine.get_version_info().get("string", "")
	cap_manifest["sim_time_total"] = snappedf(anim_t, 0.01)
	cap_manifest["audio_streams_loaded"] = audio.size()
	cap_manifest["audio_play_calls"] = audio_events
	if capture_dir != "":
		var path = capture_dir.path_join("capture_manifest.json")
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(cap_manifest, "  "))
			f.close()
	print("CAPTURE_DONE shots=%d total_s=%.2f manifest=%s" % [cap_shots, anim_t, capture_dir.path_join("capture_manifest.json")])
	get_tree().quit(0)


func _take_shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	if img == null:
		print("CAPTURE %s err=NO_IMAGE" % file_name)
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var path = capture_dir.path_join(file_name)
	var err = img.save_png(path)
	cap_shots += 1
	cap_shot_names.append(file_name)
	print("CAPTURE %s %dx%d err=%d state=%s wave=%d phase=%s t=%.1f hp=%.0f score=%d kills=%d sim=%.1f" % [
		file_name, img.get_width(), img.get_height(), err, core.state, core.wave,
		str(int(core.boss.phase) if not core.boss.is_empty() else 0), core.run_time,
		float(core.player.hp), core.score, core.kills, core.run_time,
	])


# ================================================================ drawing helpers
func _f() -> Font:
	return ThemeDB.fallback_font


func _label(pos: Vector2, text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, shadow: bool = true) -> void:
	var f = ThemeDB.fallback_font
	if shadow:
		draw_string_outline(f, pos, text, align, width, size, 4, Color(0.0, 0.02, 0.05, color.a * 0.7))
	draw_string(f, pos, text, align, width, size, color)


func _label_r(right_x: float, y: float, text: String, size: int, color: Color) -> void:
	var w = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_label(Vector2(right_x - w, y), text, size, color, HORIZONTAL_ALIGNMENT_LEFT, -1.0)


func _label_c(cx: float, y: float, text: String, size: int, color: Color) -> void:
	var w = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_label(Vector2(cx - w * 0.5, y), text, size, color, HORIZONTAL_ALIGNMENT_LEFT, -1.0)


func _tracked(cx: float, baseline_y: float, text: String, size: int, color: Color, spacing: float, outline: bool = true) -> void:
	var f = ThemeDB.fallback_font
	var widths: Array = []
	var total := 0.0
	for i in range(text.length()):
		var w = f.get_string_size(text.substr(i, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		widths.append(w)
		total += w
	total += spacing * maxf(0.0, float(text.length() - 1))
	var x = cx - total * 0.5
	for i in range(text.length()):
		var ch = text.substr(i, 1)
		if outline:
			draw_string_outline(f, Vector2(x, baseline_y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.0, 0.02, 0.05, color.a * 0.7))
		draw_string(f, Vector2(x, baseline_y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		x += float(widths[i]) + spacing


func _rr(rect: Rect2, color: Color, radius: int = 10, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> void:
	var sb = StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	draw_style_box(sb, rect)


func _rr_outline(rect: Rect2, color: Color, radius: int = 10, border_w: int = 2) -> void:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(radius)
	sb.border_color = color
	sb.set_border_width_all(border_w)
	draw_style_box(sb, rect)


func _bar(rect: Rect2, frac: float, color: Color, bg: Color = Color(0.1, 0.14, 0.2, 0.9), radius: int = 4) -> void:
	_rr(rect, bg, radius)
	var f = clampf(frac, 0.0, 1.0)
	if f > 0.001:
		_rr(Rect2(rect.position, Vector2(maxf(4.0, rect.size.x * f), rect.size.y)), color, radius)


func _poly(points: Array, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), color)


func _ngon(center: Vector2, radius: float, sides: int, rot: float = 0.0) -> Array:
	var pts: Array = []
	for i in range(sides):
		pts.append(center + Vector2.from_angle(rot + TAU * float(i) / float(sides)) * radius)
	return pts


func _star_pts(center: Vector2, r_out: float, r_in: float, points: int, rot: float = 0.0) -> Array:
	var pts: Array = []
	for i in range(points * 2):
		var rr = r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2.from_angle(rot + PI * float(i) / float(points)) * rr)
	return pts


func _wrap(text: String, max_w: float, size: int) -> Array:
	var f = ThemeDB.fallback_font
	var words = text.split(" ")
	var lines: Array = []
	var cur = ""
	for w in words:
		var trial = w if cur == "" else cur + " " + w
		if f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
			cur = trial
		else:
			if cur != "":
				lines.append(cur)
			cur = w
	if cur != "":
		lines.append(cur)
	return lines


# ================================================================ draw root
func _draw() -> void:
	_draw_background()
	if core == null:
		return
	var st = core.state
	if st == "title":
		_draw_title()
		_draw_flash()
		return
	_draw_arena()
	_draw_entities()
	_draw_effects()
	if st == "combat":
		_draw_hud()
	if st == "upgrade":
		_draw_upgrade()
	elif st == "victory":
		_draw_result(true)
	elif st == "defeat":
		_draw_result(false)
	if paused and st != "title":
		_draw_pause()
	_draw_flash()


# ================================================================ background
func _draw_background() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), C_BG)
	# horizontal tonal bands, subtle
	for i in range(8):
		var c = Color(0.028 + 0.006 * float(i), 0.048 + 0.008 * float(i), 0.088 + 0.01 * float(i), 1.0)
		draw_rect(Rect2(0, float(i) * 90.0, 1280, 91), c)
	# aurora ribbons
	var cols = [C_TEAL, C_CYAN, C_VIOLET]
	for k in range(3):
		var base_y = 90.0 + float(k) * 62.0
		var amp = 36.0 + float(k) * 12.0
		var seg = 48.0
		var x = -seg
		while x < 1280.0 + seg:
			var y1 = base_y + amp * sin(float(x) * 0.0048 + anim_t * (0.22 + 0.07 * float(k)) + float(k) * 1.9)
			var y2 = base_y + amp * sin(float(x + seg) * 0.0048 + anim_t * (0.22 + 0.07 * float(k)) + float(k) * 1.9)
			var cc = Color(cols[k].r, cols[k].g, cols[k].b, 0.05 + 0.025 * float(k))
			draw_line(Vector2(x, y1), Vector2(x + seg, y2), cc, 54.0 - float(k) * 8.0)
			draw_line(Vector2(x, y1 + 20.0), Vector2(x + seg, y2 + 20.0), Color(cols[k].r, cols[k].g, cols[k].b, 0.022), 30.0)
			x += seg
	# stars
	for s in stars:
		var tw = 0.55 + 0.45 * sin(anim_t * float(s.sp) + float(s.ph))
		draw_circle(Vector2(s.x, s.y), float(s.r), Color(0.82, 0.9, 1.0, float(s.a) * tw))
	# snow
	for sn in snow:
		var yy = fmod(float(sn.y) + anim_t * float(sn.sp), 780.0) - 20.0
		var xx = float(sn.x) + sin(anim_t * 0.6 + float(sn.ph)) * float(sn.drift)
		draw_circle(Vector2(xx, yy), float(sn.r), Color(0.86, 0.94, 1.0, float(sn.a)))
	# bottom haze
	draw_rect(Rect2(0, 640, 1280, 80), Color(0.02, 0.035, 0.07, 0.5))


# ================================================================ title
func _draw_title() -> void:
	var cx := 640.0
	var cy := 212.0
	# emblem halo
	for i in range(5):
		draw_circle(Vector2(cx, cy), 170.0 - float(i) * 26.0, Color(1.0, 0.55, 0.25, 0.028 + 0.012 * float(i)))
	# rotating outer rings
	draw_arc(Vector2(cx, cy), 152.0, 0.0, TAU, 72, Color(C_ICE.r, C_ICE.g, C_ICE.b, 0.28), 2.0)
	draw_arc(Vector2(cx, cy), 166.0, anim_t * 0.25, anim_t * 0.25 + PI * 1.2, 48, Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.5), 3.0)
	draw_arc(Vector2(cx, cy), 166.0, anim_t * 0.25 + PI * 1.35, anim_t * 0.25 + PI * 1.75, 24, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.6), 3.0)
	draw_arc(Vector2(cx, cy), 122.0, -anim_t * 0.4, -anim_t * 0.4 + PI * 0.9, 40, Color(C_VIOLET.r, C_VIOLET.g, C_VIOLET.b, 0.5), 2.0)
	draw_arc(Vector2(cx, cy), 122.0, -anim_t * 0.4 + PI * 1.0, -anim_t * 0.4 + PI * 1.7, 40, Color(C_VIOLET.r, C_VIOLET.g, C_VIOLET.b, 0.24), 2.0)
	# tick marks
	for i in range(24):
		var a = float(i) * TAU / 24.0 + anim_t * 0.12
		var r0 = 146.0 if i % 3 != 0 else 140.0
		draw_line(Vector2(cx, cy) + Vector2.from_angle(a) * r0, Vector2(cx, cy) + Vector2.from_angle(a) * 152.0,
			Color(C_ICE.r, C_ICE.g, C_ICE.b, 0.5 if i % 3 == 0 else 0.25), 2.0)
	# crystal satellites
	for i in range(6):
		var a = float(i) * TAU / 6.0 + anim_t * 0.3
		var p = Vector2(cx, cy) + Vector2.from_angle(a) * 166.0
		var col = C_CYAN if i % 2 == 0 else C_VIOLET
		_poly(_ngon(p, 8.0, 4, a + anim_t), Color(col.r, col.g, col.b, 0.85))
		draw_circle(p, 3.0, C_WHITE)
	# inner hex hearth
	var hex = _ngon(Vector2(cx, cy), 88.0, 6, anim_t * 0.12)
	_poly(hex, Color(0.07, 0.13, 0.2, 0.92))
	var hex_line = hex.duplicate()
	hex_line.append(hex[0])
	draw_polyline(PackedVector2Array(hex_line), Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.8), 2.5)
	var hex2 = _ngon(Vector2(cx, cy), 66.0, 6, -anim_t * 0.1 + 0.3)
	_poly(hex2, Color(0.045, 0.085, 0.135, 0.95))
	# flame
	var f = 1.0 + 0.06 * sin(anim_t * 4.2)
	var flame: Array = [
		Vector2(cx, cy - 58.0 * f), Vector2(cx + 15.0, cy - 26.0), Vector2(cx + 30.0, cy + 2.0),
		Vector2(cx + 22.0, cy + 30.0), Vector2(cx, cy + 44.0), Vector2(cx - 22.0, cy + 30.0),
		Vector2(cx - 30.0, cy + 2.0), Vector2(cx - 15.0, cy - 26.0),
	]
	_poly(flame, Color(1.0, 0.5, 0.2, 0.9))
	var flame_in: Array = []
	for p in flame:
		flame_in.append(Vector2(cx, cy + 16.0) + (p - Vector2(cx, cy + 16.0)) * 0.62)
	_poly(flame_in, Color(1.0, 0.82, 0.45, 0.95))
	draw_circle(Vector2(cx, cy + 16.0), 9.0 + 1.5 * sin(anim_t * 6.0), Color(1.0, 0.96, 0.8, 0.95))
	# orbiting motes
	for i in range(10):
		var a2 = float(i) * TAU / 10.0 - anim_t * 0.55
		var rr = 190.0 + 10.0 * sin(anim_t * 1.3 + float(i))
		draw_circle(Vector2(cx, cy) + Vector2.from_angle(a2) * rr, 2.2, Color(1.0, 0.78, 0.45, 0.55))
	# ---- titles
	_tracked(cx, 448.0, "RIMEVIGIL", 106, Color(0.94, 0.98, 1.0, 1.0), 14.0)
	_tracked(cx, 492.0, "T H E   L A S T   H E A R T H", 22, Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.95), 3.0)
	_label_c(cx, 526.0, "A TOP-DOWN SURVIVAL TRIAL  |  HOLD THE HEARTH AGAINST THE HOARFATHER", 13, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.95))
	# pulsing prompt
	var pulse = 0.65 + 0.35 * sin(anim_t * 3.4)
	_label_c(cx, 578.0, "PRESS  ENTER  OR  CLICK  TO LIGHT THE HEARTH", 21, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.55 + 0.45 * pulse))
	_label_c(cx, 602.0, "EXPERT TRIAL  |  09 WAVES  |  3 WEAPONS  |  6 FROSTBORN TYPES  |  3-PHASE HOARFATHER", 12, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.9))
	# controls plaque
	_rr(Rect2(168.0, 624.0, 944.0, 58.0), Color(0.035, 0.06, 0.1, 0.78), 12, Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.5), 1)
	_label_c(cx, 646.0, "WASD MOVE   |   MOUSE AIM   |   LMB FIRE   |   1 / 2 / 3 WEAPONS   |   R RELOAD", 13, Color(0.82, 0.9, 0.96, 0.95))
	_label_c(cx, 668.0, "SPACE DASH (I-FRAMES)   |   SHIFT SURGE (100 ENTROPY)   |   ESC PAUSE   |   OVERHEAT LOCKS ALL FIRE", 13, Color(0.82, 0.9, 0.96, 0.95))
	# footer
	_label(Vector2(24, 710), "ORDER 14978  |  ORIGINAL PROCEDURAL BUILD  |  GODOT 4.8", 11, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7))
	_label_r(1256.0, 710.0, "SEED 14978  |  v1.0.0  |  AUTO-PILOT OFF", 11, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7))


# ================================================================ arena floor
func _draw_arena() -> void:
	var ar: Rect2 = CoreScript.ARENA
	var r = Rect2(ar.position - Vector2(5, 5), ar.size + Vector2(10, 10))
	draw_rect(r, Color(0.035, 0.062, 0.105, 0.96))
	# radial ice glow
	for i in range(6):
		draw_circle(Vector2(640, 380), 430.0 - float(i) * 55.0, Color(0.28, 0.52, 0.68, 0.012))
	# faint grid
	for gx in range(80, 1240, 80):
		draw_line(Vector2(gx, ar.position.y), Vector2(gx, ar.end.y), Color(0.5, 0.7, 0.85, 0.035), 1.0)
	for gy in range(80, 700, 80):
		draw_line(Vector2(ar.position.x, gy), Vector2(ar.end.x, gy), Color(0.5, 0.7, 0.85, 0.035), 1.0)
	# cracks
	for c in cracks:
		draw_polyline(PackedVector2Array(c), Color(0.62, 0.85, 1.0, 0.07), 1.4)
	# border glow + frame
	draw_rect(ar.grow(2.0), Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.10), false, 6.0)
	draw_rect(ar, Color(C_ICE.r, C_ICE.g, C_ICE.b, 0.55), false, 2.0)
	# corner brackets
	for c in [ar.position, Vector2(ar.end.x, ar.position.y), Vector2(ar.position.x, ar.end.y), ar.end]:
		var sx = 1.0 if c.x < 640.0 else -1.0
		var sy = 1.0 if c.y < 360.0 else -1.0
		draw_line(c, c + Vector2(46.0 * sx, 0), Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.85), 4.0)
		draw_line(c, c + Vector2(0, 46.0 * sy), Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.85), 4.0)
		draw_circle(c + Vector2(7.0 * sx, 7.0 * sy), 3.0, C_AMBER)
	# zones (frost fields)
	for z in core.zones:
		var a = clampf(float(z.t) / maxf(float(z.life), 0.01), 0.0, 1.0)
		draw_circle(z.pos, float(z.r), Color(0.5, 0.8, 1.0, 0.09 + 0.05 * a))
		draw_arc(z.pos, float(z.r), 0.0, TAU, 44, Color(0.7, 0.92, 1.0, 0.42 * (0.4 + 0.6 * a)), 2.0)
		draw_arc(z.pos, float(z.r) * 0.62, anim_t, anim_t + PI * 1.2, 26, Color(0.8, 0.96, 1.0, 0.22 * a), 2.0)
		for k in range(6):
			var ang = float(k) * TAU / 6.0 + anim_t * 0.4
			draw_line(z.pos, z.pos + Vector2.from_angle(ang) * float(z.r) * 0.8, Color(0.8, 0.95, 1.0, 0.12 * a), 1.5)


# ================================================================ entities
func _draw_entities() -> void:
	# zones drawn in arena; here: player bullets, enemies, boss, player, enemy bullets, fx
	if core.state == "combat" or core.state == "upgrade" or core.state == "victory" or core.state == "defeat":
		_draw_player_bullets()
		_draw_enemies()
		_draw_player()
		_draw_enemy_bullets()


func _draw_player_bullets() -> void:
	for b in core.pbullets:
		var dir: Vector2 = b.vel.normalized()
		var wi = int(b.wi)
		var col: Color = [C_CYAN, C_MINT, C_LAV][clampi(wi, 0, 2)]
		var trail_len: float = [16.0, 12.0, 40.0][clampi(wi, 0, 2)]
		draw_line(b.pos - dir * trail_len, b.pos, Color(col.r, col.g, col.b, 0.22), 7.0)
		draw_line(b.pos - dir * trail_len, b.pos, Color(col.r, col.g, col.b, 0.9), 2.4)
		draw_circle(b.pos, float(b.r) + 1.6, Color(col.r, col.g, col.b, 0.45))
		draw_circle(b.pos, float(b.r), C_WHITE)
		if wi == 2:
			draw_circle(b.pos - dir * 6.0, 2.0, C_AMBER)


func _draw_enemy_bullets() -> void:
	for b in core.ebullets:
		var s = float(b.t)
		var a = clampf(s / 0.5, 0.0, 1.0)
		draw_circle(b.pos, float(b.r) * 1.9, Color(1.0, 0.35, 0.22, 0.12 * a))
		draw_circle(b.pos, float(b.r) + 1.2, Color(0.15, 0.05, 0.08, 0.9))
		draw_circle(b.pos, float(b.r), Color(1.0, 0.42, 0.28, 0.95))
		draw_circle(b.pos, float(b.r) * 0.48, Color(1.0, 0.92, 0.75, 1.0))


func _draw_player() -> void:
	if core.player.is_empty():
		return
	var p = core.player
	var pos: Vector2 = p.pos
	for tr in trail:
		var ta = clampf(float(tr.t) / 0.24, 0.0, 1.0)
		draw_circle(tr.pos, 12.0, Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.16 * ta))
		draw_arc(tr.pos, 14.0, 0.0, TAU, 18, Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.35 * ta), 2.0)
	# glow
	draw_circle(pos, 34.0 + 3.0 * sin(anim_t * 3.0), Color(1.0, 0.62, 0.3, 0.055))
	draw_circle(pos, 23.0, Color(1.0, 0.7, 0.4, 0.08))
	# heat ring around the lamplighter
	var heatf = clampf(float(core.heat) / 100.0, 0.0, 1.0)
	var hcol = C_CYAN.lerp(C_ORANGE, heatf)
	if core.overheated:
		hcol = C_RED if int(anim_t * 10.0) % 2 == 0 else C_ORANGE
	draw_arc(pos, 26.0, -PI * 0.5, -PI * 0.5 + TAU * heatf, 36, hcol, 3.0)
	if float(core.flare_t) > 0.0:
		for k in range(6):
			var a = anim_t * 3.0 + float(k) * TAU / 6.0
			draw_arc(pos, 32.0 + 2.0 * sin(anim_t * 8.0 + k), a, a + 0.55, 8, Color(1.0, 0.76, 0.4, 0.8), 2.5)
	# body hex
	var facing: Vector2 = p.facing
	var rot = facing.angle() + anim_t * 0.35
	var body = _ngon(pos, 13.0, 6, rot)
	_poly(body, Color(0.075, 0.125, 0.19, 1.0))
	var bl = body.duplicate()
	bl.append(body[0])
	draw_polyline(PackedVector2Array(bl), Color(0.86, 0.94, 1.0, 0.92), 2.2)
	# barrel
	draw_line(pos + facing * 8.0, pos + facing * 24.0, Color(0.8, 0.9, 1.0, 0.95), 4.0)
	draw_circle(pos + facing * 24.0, 3.2, C_ICE)
	# core
	draw_circle(pos, 7.0 + 1.0 * sin(anim_t * 5.0), Color(1.0, 0.7, 0.36, 0.95))
	draw_circle(pos, 3.4, Color(1.0, 0.97, 0.82, 1.0))
	# muzzle flash
	var w = core.weapons[core.current_weapon]
	var cool = float(w.cd) - float(w.fire_cd)
	if cool < 0.05 and int(w.mag) >= 0:
		draw_circle(pos + facing * 27.0, 7.0, Color(1.0, 0.85, 0.55, 0.75))
	# invulnerability shimmer
	if float(p.invuln_t) > 0.0 or float(p.dash_t) > 0.0:
		var ia = 0.4 + 0.3 * sin(anim_t * 26.0)
		draw_arc(pos, 20.0, 0.0, TAU, 22, Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, ia), 2.4)


func _draw_enemy_hp(e) -> void:
	if float(e.hp) >= float(e.max_hp) - 0.01 or String(e.kind) == "hoarfrost":
		return
	var w = maxf(26.0, float(e.radius) * 2.4)
	var p = Vector2(e.pos.x - w * 0.5, e.pos.y - float(e.radius) - 12.0)
	draw_rect(Rect2(p, Vector2(w, 4.0)), Color(0.03, 0.05, 0.08, 0.9))
	draw_rect(Rect2(p, Vector2(w * clampf(float(e.hp) / float(e.max_hp), 0.0, 1.0), 4.0)), Color(1.0, 0.55, 0.36, 0.95))


func _draw_enemies() -> void:
	for e in core.enemies:
		if e.dead:
			continue
		var pos: Vector2 = e.pos
		var kind = String(e.kind)
		var col = _enemy_color(kind)
		var r = float(e.radius)
		if float(e.spawn_t) > 0.0:
			var prog = 1.0 - clampf(float(e.spawn_t) / 0.75, 0.0, 1.0)
			draw_arc(pos, r + 12.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 24, Color(col.r, col.g, col.b, 0.8), 2.5)
			draw_circle(pos, r * 0.5 * prog, Color(col.r, col.g, col.b, 0.25))
			draw_arc(pos, r + 5.0, anim_t * 2.0, anim_t * 2.0 + PI, 14, Color(C_RED.r, C_RED.g, C_RED.b, 0.6), 2.0)
			continue
		var flash = float(e.hit_flash) > 0.0
		if kind == "hoarfrost":
			_draw_boss(e)
			continue
		draw_circle(pos, r * 1.9, Color(col.r, col.g, col.b, 0.07))
		match kind:
			"skitter":
				var rot = anim_t * 5.0 + float(e.id)
				_poly(_star_pts(pos, r + 3.0, r * 0.62, 4, rot), Color(col.r, col.g, col.b, 0.95))
				draw_circle(pos, r * 0.42, Color(0.08, 0.12, 0.18, 1.0))
				draw_circle(pos, r * 0.2, C_RED)
			"archer":
				_poly(_ngon(pos, r + 3.0, 4, PI * 0.25 + sin(anim_t * 2.0 + float(e.id)) * 0.12), Color(col.r, col.g, col.b, 0.92))
				draw_circle(pos, r * 0.52, Color(0.04, 0.09, 0.14, 1.0))
				draw_circle(pos, r * 0.26, C_AMBER if float(e.windup) > 0.0 else C_WHITE)
				if float(e.windup) > 0.0:
					var aa = (player_dir(pos)).angle()
					draw_line(pos, pos + Vector2.from_angle(aa) * 96.0, Color(1.0, 0.5, 0.3, 0.35 + 0.3 * sin(anim_t * 30.0)), 1.6)
					draw_arc(pos, r + 10.0 + 6.0 * (1.0 - float(e.windup) / 0.45), 0.0, TAU, 20, Color(1.0, 0.55, 0.3, 0.6), 2.0)
			"bulwark":
				var hx = _ngon(pos, r + 2.0, 6, anim_t * 0.3)
				_poly(hx, Color(0.16, 0.18, 0.34, 0.98))
				var hl = hx.duplicate()
				hl.append(hx[0])
				draw_polyline(PackedVector2Array(hl), Color(col.r, col.g, col.b, 0.95), 3.0)
				_poly(_ngon(pos, r * 0.55, 6, -anim_t * 0.4), Color(0.06, 0.08, 0.16, 1.0))
				draw_arc(pos, r * 0.78, anim_t, anim_t + PI * 0.9, 16, Color(col.r, col.g, col.b, 0.6), 2.0)
				draw_circle(pos, r * 0.18, C_ORANGE if float(e.windup) > 0.0 else col)
				if float(e.windup) > 0.0:
					var pp = 1.0 - float(e.windup) / 0.55
					draw_arc(pos, r + 12.0 + 20.0 * pp, 0.0, TAU, 30, Color(1.0, 0.55, 0.3, 0.65), 2.6)
			"weaver":
				draw_arc(pos, r, anim_t * 1.6, anim_t * 1.6 + PI * 1.45, 24, Color(col.r, col.g, col.b, 0.95), 3.0)
				for k in range(3):
					var a = anim_t * 2.4 + float(k) * TAU / 3.0 + float(e.id)
					var np = pos + Vector2.from_angle(a) * (r + 2.0)
					draw_line(pos, np, Color(col.r, col.g, col.b, 0.35), 1.5)
					_poly(_ngon(np, 5.0, 3, a), C_MINT if k == 0 else col)
				draw_circle(pos, r * 0.38, Color(0.06, 0.08, 0.16, 1.0))
				draw_circle(pos, r * 0.2, C_MINT)
			"drifter":
				var hot = clampf(float(e.age) / 2.2, 0.0, 1.0)
				var dc = col.lerp(C_RED, 0.5 + 0.5 * sin(anim_t * 14.0))
				_poly(_star_pts(pos, r + 4.0 + 2.0 * hot, r * 0.5, 5, anim_t * 2.0 + float(e.id)), Color(dc.r, dc.g, dc.b, 0.95))
				draw_circle(pos, r * 0.32, Color(1.0, 0.9, 0.66, 1.0))
				if float(e.windup) > 0.0:
					var pp2 = 1.0 - float(e.windup) / 0.6
					draw_arc(pos, 88.0 * pp2, 0.0, TAU, 32, Color(1.0, 0.5, 0.25, 0.7), 2.5)
					draw_circle(pos, 88.0 * pp2, Color(1.0, 0.45, 0.2, 0.06))
			"stalker":
				var blink = 0.35 if float(e.windup) > 0.0 and int(anim_t * 24.0) % 2 == 0 else 1.0
				if float(e.lunge_t) > 0.0:
					draw_line(pos - e.lunge_dir * 44.0, pos, Color(col.r, col.g, col.b, 0.28), 8.0)
				_poly(_ngon(pos, r + 5.0, 3, anim_t * 0.8 + float(e.id)), Color(col.r, col.g, col.b, 0.85 * blink))
				_poly(_ngon(pos, r * 0.5, 3, anim_t * 0.8 + float(e.id) + PI), Color(0.05, 0.05, 0.1, 0.95))
				draw_circle(pos, 2.6, Color(1.0, 0.8, 0.5, blink))
		if flash:
			draw_circle(pos, r + 2.0, Color(1.0, 1.0, 1.0, 0.55))
		_draw_enemy_hp(e)


func player_dir(from: Vector2) -> Vector2:
	var d: Vector2 = core.player.pos - from
	if d.length() < 0.01:
		return Vector2.RIGHT
	return d.normalized()


func _draw_boss(e) -> void:
	var pos: Vector2 = e.pos
	var R = float(e.radius)
	var ph = int(e.phase)
	var col: Color = [C_CYAN, C_VIOLET, C_ORANGE][clampi(ph - 1, 0, 2)]
	var pulse = 1.0 + 0.03 * sin(anim_t * 3.0)
	draw_circle(pos, R * 2.6, Color(col.r, col.g, col.b, 0.045))
	draw_circle(pos, R * 1.8, Color(col.r, col.g, col.b, 0.07))
	draw_circle(pos, R * 1.25, Color(col.r, col.g, col.b, 0.1))
	# outer rotating 12-gon ring
	for k in range(2):
		var ring = _ngon(pos, (R + 16.0 + float(k) * 16.0) * pulse, 12, anim_t * (0.25 if k == 0 else -0.18) + float(k) * 0.13)
		var rl = ring.duplicate()
		rl.append(ring[0])
		draw_polyline(PackedVector2Array(rl), Color(col.r, col.g, col.b, 0.7 if k == 0 else 0.33), 3.0 if k == 0 else 2.0)
	# arcs
	for k in range(3):
		var a0 = anim_t * (0.9 + 0.2 * float(k)) + float(k) * TAU / 3.0
		draw_arc(pos, R + 6.0, a0, a0 + PI * 0.55, 20, Color(col.r, col.g, col.b, 0.8), 3.5)
	# spikes
	for k in range(10):
		var a = anim_t * 0.4 + float(k) * TAU / 10.0
		draw_line(pos + Vector2.from_angle(a) * R * 0.62, pos + Vector2.from_angle(a) * R * 1.02, Color(col.r, col.g, col.b, 0.55), 2.0)
	# body
	_poly(_ngon(pos, R * 0.92, 8, anim_t * 0.12), Color(0.055, 0.08, 0.14, 0.98))
	var body = _ngon(pos, R * 0.92, 8, anim_t * 0.12)
	body.append(body[0])
	draw_polyline(PackedVector2Array(body), Color(col.r, col.g, col.b, 0.9), 3.0)
	_poly(_ngon(pos, R * 0.62, 6, -anim_t * 0.22), Color(0.03, 0.05, 0.09, 1.0))
	# eye
	var to_p = player_dir(pos)
	draw_arc(pos, R * 0.4, 0.0, TAU, 26, Color(col.r, col.g, col.b, 0.55), 2.0)
	draw_circle(pos, R * 0.25, Color(col.r, col.g, col.b, 0.85))
	draw_circle(pos + to_p * R * 0.1, R * 0.12, Color(0.02, 0.04, 0.07, 1.0))
	draw_circle(pos + to_p * R * 0.12, R * 0.05, C_WHITE)
	# phase crown
	for k in range(ph + 2):
		var a2 = -PI * 0.5 + (float(k) - float(ph + 1) * 0.5) * 0.34
		var cp = pos + Vector2.from_angle(a2) * (R + 30.0)
		_poly(_ngon(cp, 6.0, 4, a2), col if k < ph else Color(0.2, 0.26, 0.34, 0.8))
	# hit flash / invuln shield
	if float(e.hit_flash) > 0.0:
		draw_circle(pos, R * 1.05, Color(1, 1, 1, 0.28))
	if float(e.shift_inv) > 0.0:
		draw_arc(pos, R * 1.5, 0.0, TAU, 48, Color(1.0, 0.95, 0.8, 0.75), 4.0)
		draw_arc(pos, R * 1.75, -anim_t * 3.0, -anim_t * 3.0 + PI * 1.2, 32, Color(col.r, col.g, col.b, 0.6), 2.5)


# ================================================================ fx draw
func _draw_effects() -> void:
	for rg in rings:
		var a = clampf(float(rg.t) / float(rg.life), 0.0, 1.0)
		draw_arc(rg.pos, float(rg.r), 0.0, TAU, 40, Color(rg.color.r, rg.color.g, rg.color.b, a * 0.75), float(rg.width) * (0.4 + 0.6 * a))
	for pt in particles:
		var pa = clampf(float(pt.t) / float(pt.life), 0.0, 1.0)
		draw_circle(pt.pos, maxf(0.6, float(pt.size) * (0.5 + 0.5 * pa)), Color(pt.color.r, pt.color.g, pt.color.b, pa))
	for fl in floaters:
		var fa = clampf(float(fl.t) / float(fl.life), 0.0, 1.0)
		_label_c(fl.pos.x, fl.pos.y, String(fl.text), int(fl.size), Color(fl.color.r, fl.color.g, fl.color.b, minf(1.0, fa * 1.6)))


# ================================================================ HUD
func _draw_hud() -> void:
	var p = core.player
	if p.is_empty():
		return
	# ---------------- top-left vitals
	_rr(Rect2(18.0, 14.0, 336.0, 112.0), C_PANEL, 12, Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.55), 1)
	var hp_frac = clampf(float(p.hp) / float(p.max_hp), 0.0, 1.0)
	var hp_col = C_AMBER.lerp(C_RED, clampf((0.5 - hp_frac) * 2.0, 0.0, 1.0))
	_label(Vector2(32, 36), "HEARTHLIGHT", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	_label_r(340, 36, "%d / %d" % [int(ceil(float(p.hp))), int(p.max_hp)], 11, C_ICE)
	_bar(Rect2(32, 42, 308, 13), hp_frac, hp_col, Color(0.09, 0.13, 0.19, 0.95), 5)
	# energy
	_label(Vector2(32, 72), "ENTROPY", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	_label_r(340, 72, "%d%%" % int(float(core.energy)), 11, C_CYAN if float(core.energy) >= 100.0 else C_DIM)
	_bar(Rect2(32, 78, 308, 8), float(core.energy) / 100.0, C_CYAN, Color(0.09, 0.13, 0.19, 0.95), 4)
	if float(core.energy) >= 100.0:
		var pl = 0.55 + 0.45 * sin(anim_t * 8.0)
		_label_r(340, 100, "SURGE READY  [SHIFT]", 11, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, pl))
	# heat
	_label(Vector2(32, 102), "CORE HEAT", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	var hf = clampf(float(core.heat) / 100.0, 0.0, 1.0)
	var hc = C_CYAN.lerp(C_ORANGE, clampf(hf * 1.4, 0.0, 1.0))
	if core.overheated and int(anim_t * 12.0) % 2 == 0:
		hc = C_RED
	_bar(Rect2(100, 93, 226, 8), hf, hc, Color(0.09, 0.13, 0.19, 0.95), 4)
	for k in range(4):
		var hx = 100.0 + 226.0 * (0.25 * float(k + 1))
		draw_line(Vector2(hx, 93), Vector2(hx, 101), Color(0.02, 0.04, 0.07, 0.7), 1.5)
	if core.overheated:
		_label_r(340, 102, "VENT %.1fs" % float(core.overheat_t), 11, C_ORANGE)
	if float(core.flare_t) > 0.0:
		_rr(Rect2(236.0, 108.0, 104.0, 14.0), Color(0.3, 0.16, 0.06, 0.9), 5)
		_label_c(288.0, 119.5, "FLARE %.1fs" % float(core.flare_t), 10, C_AMBER)

	# ---------------- top center wave (shifted down 9px while the capture badge is shown)
	var htop := 9.0 if capture_mode else 0.0
	_label_c(640.0, 36.0 + htop, "WAVE %02d / %02d" % [maxi(core.wave, 1), int(CoreScript.WAVE_COUNT)], 12, C_DIM)
	_tracked(640.0, 62.0 + htop, core.wave_name, 20, C_WHITE, 3.0, false)
	if not core.boss.is_empty() and float(core.boss.spawn_t) <= 0.0:
		var b = core.boss
		var bw = 520.0
		var bx = 640.0 - bw * 0.5
		var bfrac = clampf(float(b.hp) / float(b.max_hp), 0.0, 1.0)
		var bcol: Color = [C_CYAN, C_VIOLET, C_ORANGE][clampi(int(b.phase) - 1, 0, 2)]
		_label_c(640.0, 88.0 + htop, "-  PHASE %s  -" % ["I", "II", "III"][clampi(int(b.phase) - 1, 0, 2)], 12, bcol)
		_rr(Rect2(bx - 3.0, 95.0 + htop, bw + 6.0, 17.0), Color(0.02, 0.035, 0.06, 0.9), 6)
		_rr(Rect2(bx, 98.0 + htop, maxf(4.0, bw * bfrac), 11.0), bcol, 4)
		for mark in [0.333, 0.666]:
			var mx = bx + bw * float(mark)
			draw_line(Vector2(mx, 97.0 + htop), Vector2(mx, 111.0 + htop), Color(0.02, 0.03, 0.05, 0.85), 2.0)
		if float(b.shift_inv) > 0.0:
			_label_c(640.0, 128.0 + htop, "PHASE SHIFT - SHIELDED", 12, C_WHITE)

	# ---------------- top-right score
	_rr(Rect2(946.0, 14.0, 316.0, 132.0), C_PANEL, 12, Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.55), 1)
	var tm = int(core.run_time)
	_label(Vector2(962, 36), "SCORE", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	_label_r(1248, 36, "%02d:%02d" % [tm / 60, tm % 60], 11, C_DIM)
	_label_r(1248, 68, "%07d" % core.score, 34, C_WHITE)
	_label(Vector2(962, 94), "KILLS", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	_label_r(1248, 94, "%d" % core.kills, 14, C_ICE)
	_label(Vector2(962, 116), "COMBO", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	var ccol = C_AMBER if core.combo >= 8 else (C_ICE if core.combo > 0 else C_DIM)
	_label_r(1248, 116, "x%d" % core.combo, 15, ccol)
	var cfrac = clampf(float(core.combo_t) / (CoreScript.COMBO_WINDOW + float(core.mods.combo_window_bonus)), 0.0, 1.0)
	if core.combo > 0:
		_bar(Rect2(962.0, 123.0, 94.0, 5.0), cfrac, C_AMBER, Color(0.09, 0.13, 0.19, 0.95), 3)

	# ---------------- bottom-left arsenal
	for i in range(3):
		var w = core.weapons[i]
		var active = i == core.current_weapon
		var rect = Rect2(20.0 + float(i) * 214.0, 650.0, 206.0, 54.0)
		_rr(rect, C_PANEL_HI if active else C_PANEL, 10, C_CYAN if active else Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.45), 2 if active else 1)
		var wc: Color = [C_CYAN, C_MINT, C_LAV][i]
		_rr(Rect2(rect.position + Vector2(8.0, 8.0), Vector2(20.0, 20.0)), Color(wc.r, wc.g, wc.b, 0.16), 5, Color(wc.r, wc.g, wc.b, 0.7), 1)
		_label(rect.position + Vector2(13.0, 23.0), str(i + 1), 13, wc, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
		_label(rect.position + Vector2(34.0, 20.0), String(w.short), 12, C_WHITE if active else C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
		_label_r(rect.end.x - 10.0, rect.position.y + 44.0, "%d / %d" % [int(w.mag), int(w.mag_size)], 18, wc if active else C_DIM)
		if float(w.reload_t) > 0.0:
			var rp = 1.0 - clampf(float(w.reload_t) / maxf(float(w.reload), 0.01), 0.0, 1.0)
			_bar(Rect2(rect.position + Vector2(8.0, 46.0), Vector2(190.0, 4.0)), rp, C_AMBER, Color(0.08, 0.12, 0.18, 0.9), 2)
			_label_r(rect.end.x - 10.0, rect.position.y + 19.0, "RELOAD", 9, C_AMBER)
		elif int(w.mag) <= 0:
			_label_r(rect.end.x - 10.0, rect.position.y + 19.0, "EMPTY", 9, C_RED)
		else:
			_label_r(rect.end.x - 10.0, rect.position.y + 19.0, "AUTO", 9, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7))
		_label(rect.position + Vector2(34.0, 36.0), "HEAT %.1f" % float(w.heat), 9, Color(wc.r, wc.g, wc.b, 0.75), HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
		# tiny heat preview bar
		var shot_heat = float(w.heat)
		_bar(Rect2(rect.position + Vector2(8.0, 47.0), Vector2(190.0, 3.0)), clampf(shot_heat / 100.0 * 2.0, 0.0, 1.0), Color(wc.r, wc.g, wc.b, 0.6), Color(0.08, 0.12, 0.18, 0.8), 2)

	# ---------------- bottom-right abilities
	var px0 = 976.0
	_rr(Rect2(px0, 650.0, 138.0, 54.0), C_PANEL, 10, Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.45), 1)
	var dc = clampf(float(p.dash_cd), 0.0, CoreScript.DASH_CD)
	var ready = float(p.dash_cd) <= 0.0
	_label(Vector2(px0 + 12.0, 668.0), "DASH", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	_label_r(px0 + 128.0, 668.0, "READY" if ready else "%.1fs" % dc, 11, C_CYAN if ready else C_AMBER)
	_bar(Rect2(px0 + 12.0, 678.0, 114.0, 7.0), 1.0 - dc / CoreScript.DASH_CD, C_CYAN if ready else C_AMBER, Color(0.09, 0.13, 0.19, 0.95), 4)
	_label(Vector2(px0 + 12.0, 699.0), "SPACE", 9, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7), HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)

	var sx0 = 1126.0
	_rr(Rect2(sx0, 650.0, 138.0, 54.0), C_PANEL, 10, Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.45), 1)
	var ser = float(core.energy) >= 100.0
	_label(Vector2(sx0 + 12.0, 668.0), "SURGE", 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	_label_r(sx0 + 128.0, 668.0, "READY" if ser else "%d%%" % int(float(core.energy)), 11, C_AMBER if ser else C_DIM)
	_bar(Rect2(sx0 + 12.0, 678.0, 114.0, 7.0), float(core.energy) / 100.0, C_AMBER if ser else C_CYAN, Color(0.09, 0.13, 0.19, 0.95), 4)
	_label(Vector2(sx0 + 12.0, 699.0), "SHIFT", 9, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7), HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)

	# footer hint
	_label_c(640.0, 712.0, "WASD MOVE  |  MOUSE AIM  |  LMB FIRE  |  1/2/3 WEAPONS  |  R RELOAD  |  SPACE DASH  |  SHIFT SURGE  |  ESC PAUSE", 10, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.55))

	# ---------------- wave banner
	if banner_t > 0.0 and core.state == "combat":
		var ba = clampf(banner_t / 0.5, 0.0, 1.0)
		_rr(Rect2(330.0, 150.0, 620.0, 76.0), Color(0.02, 0.04, 0.07, 0.62 * ba), 10)
		_tracked(640.0, 188.0, banner_text, 30, Color(0.96, 0.98, 1.0, ba), 4.0)
		_label_c(640.0, 214.0, banner_sub, 13, Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, ba * 0.95))

	# ---------------- crosshair
	var aim_pos: Vector2 = p.aim
	var xc = C_AMBER if core.overheated else C_ICE
	draw_arc(aim_pos, 11.0, 0.0, TAU, 20, Color(xc.r, xc.g, xc.b, 0.8), 1.8)
	for k in range(4):
		var a = float(k) * PI * 0.5
		draw_line(aim_pos + Vector2.from_angle(a) * 14.0, aim_pos + Vector2.from_angle(a) * 20.0, Color(xc.r, xc.g, xc.b, 0.9), 2.0)
	draw_circle(aim_pos, 2.0, C_WHITE)

	if capture_mode:
		_rr(Rect2(542.0, 3.0, 196.0, 20.0), Color(0.16, 0.05, 0.22, 0.72), 6)
		_label_c(640.0, 18.0, "AUTO-PILOT CAPTURE", 11, Color(1.0, 0.75, 0.95, 0.95))


# ================================================================ upgrade overlay
func _card_rect(i: int, n: int) -> Rect2:
	var w := 330.0
	var gap := 34.0
	var total = float(n) * w + float(maxi(n - 1, 0)) * gap
	var x0 = 640.0 - total * 0.5
	return Rect2(x0 + float(i) * (w + gap), 190.0, w, 396.0)


func _draw_upgrade_card(i: int, id: String, n: int) -> void:
	var info = core.upgrade_info(id)
	var rect = _card_rect(i, n)
	var tag = String(info.tag)
	var accent = _tag_color(tag)
	_rr(Rect2(rect.position + Vector2(0, 6), rect.size), Color(0, 0, 0, 0.35), 16)
	_rr(rect, Color(0.045, 0.072, 0.115, 0.97), 16, Color(accent.r, accent.g, accent.b, 0.8), 2)
	# top strip
	_rr(Rect2(rect.position + Vector2(1, 1), Vector2(rect.size.x - 2, 6)), Color(accent.r, accent.g, accent.b, 0.85), 3)
	# key cap
	_rr(Rect2(rect.position + Vector2(16, 18), Vector2(38, 34)), Color(accent.r, accent.g, accent.b, 0.15), 8, Color(accent.r, accent.g, accent.b, 0.8), 1)
	_label_c(rect.position.x + 35.0, rect.position.y + 42.0, str(i + 1), 20, accent)
	_label(Vector2(rect.position.x + 64.0, rect.position.y + 40.0), tag, 12, accent, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	# icon medallion
	var ic = rect.position + Vector2(rect.size.x * 0.5, 128.0)
	draw_circle(ic, 60.0, Color(accent.r, accent.g, accent.b, 0.07))
	draw_circle(ic, 46.0, Color(accent.r, accent.g, accent.b, 0.1))
	draw_arc(ic, 52.0, anim_t * 0.4, anim_t * 0.4 + PI * 1.3, 32, Color(accent.r, accent.g, accent.b, 0.65), 2.5)
	draw_arc(ic, 58.0, -anim_t * 0.5 + 2.0, -anim_t * 0.5 + 2.0 + PI * 0.6, 20, Color(accent.r, accent.g, accent.b, 0.4), 2.0)
	_draw_upgrade_icon(tag, ic, accent)
	# name
	var nm = String(info.name)
	var nsize = 22
	if nm.length() > 20:
		nsize = 19
	if nm.length() > 23:
		nsize = 17
	_label_c(rect.position.x + rect.size.x * 0.5, rect.position.y + 232.0, nm, nsize, C_WHITE)
	# divider
	draw_line(rect.position + Vector2(40, 248), rect.position + Vector2(rect.size.x - 40, 248), Color(accent.r, accent.g, accent.b, 0.35), 1.5)
	# description (wrapped)
	var lines = _wrap(String(info.desc), rect.size.x - 56.0, 16)
	for li in range(lines.size()):
		_label_c(rect.position.x + rect.size.x * 0.5, rect.position.y + 280.0 + float(li) * 24.0, String(lines[li]), 16, Color(0.82, 0.9, 0.96, 0.98))
	# stack pips
	var have = int(core.upgrade_counts.get(id, 0))
	_label(Vector2(rect.position.x + 26.0, rect.end.y - 24.0), "STACK %d / %d" % [have + 1, CoreScript.UPGRADE_MAX_STACKS], 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	for k in range(CoreScript.UPGRADE_MAX_STACKS):
		var pp = rect.position + Vector2(140.0 + float(k) * 20.0, rect.size.y - 28.0)
		draw_circle(pp, 6.0, accent if k <= have else Color(0.18, 0.24, 0.32, 0.9))
	_label_r(rect.end.x - 26.0, rect.end.y - 24.0, "PICK  %d" % (i + 1), 11, accent)


func _tag_color(tag: String) -> Color:
	match tag:
		"VITAL": return C_AMBER
		"OFFENSE": return C_ORANGE
		"HEAT": return C_CYAN
		"TEMPO": return C_MINT
		"MOBILITY": return C_CYAN
		"SURGE": return C_AMBER
		"RISK": return C_RED
		"ARSENAL": return C_LAV
		"SUSTAIN": return C_MINT
	return C_ICE


func _draw_upgrade_icon(tag: String, c: Vector2, col: Color) -> void:
	match tag:
		"VITAL":
			_rr(Rect2(c - Vector2(22, 9), Vector2(44, 18)), col, 5)
			_rr(Rect2(c - Vector2(9, 22), Vector2(18, 44)), col, 5)
		"OFFENSE":
			_poly([c + Vector2(-28, 12), c + Vector2(0, -24), c + Vector2(28, 12), c + Vector2(14, 12), c + Vector2(0, -6), c + Vector2(-14, 12)], col)
			draw_line(c + Vector2(0, -4), c + Vector2(0, 26), col, 4.0)
		"HEAT":
			for k in range(3):
				var a = float(k) * PI / 3.0
				draw_line(c - Vector2.from_angle(a) * 26.0, c + Vector2.from_angle(a) * 26.0, col, 4.0)
			_poly(_ngon(c, 10.0, 6, PI / 6.0), Color(0.045, 0.072, 0.115, 1.0))
		"TEMPO":
			draw_arc(c, 24.0, 0.0, TAU, 30, col, 4.0)
			draw_line(c, c + Vector2(0, -15), col, 4.0)
			draw_line(c, c + Vector2(11, 7), col, 4.0)
		"MOBILITY":
			draw_line(c + Vector2(-26, 0), c + Vector2(20, 0), col, 5.0)
			_poly([c + Vector2(20, -14), c + Vector2(36, 0), c + Vector2(20, 14)], col)
			draw_line(c + Vector2(-10, -18), c + Vector2(-22, -18), col, 4.0)
			draw_line(c + Vector2(-10, 18), c + Vector2(-22, 18), col, 4.0)
		"SURGE":
			_poly([c + Vector2(0, -30), c + Vector2(18, -4), c + Vector2(10, 8), c + Vector2(20, 22), c + Vector2(0, 30), c + Vector2(-20, 22), c + Vector2(-10, 8), c + Vector2(-18, -4)], col)
			_poly([c + Vector2(0, -10), c + Vector2(8, 8), c + Vector2(0, 20), c + Vector2(-8, 8)], Color(1.0, 0.96, 0.8, 0.95))
		"RISK":
			_poly(_ngon(c, 28.0, 3, -PI * 0.5), Color(col.r, col.g, col.b, 0.9))
			draw_circle(c + Vector2(-8, 0), 4.0, Color(0.04, 0.06, 0.1, 1.0))
			draw_circle(c + Vector2(8, 0), 4.0, Color(0.04, 0.06, 0.1, 1.0))
			draw_line(c + Vector2(-10, 15), c + Vector2(10, 15), Color(0.04, 0.06, 0.1, 1.0), 3.0)
		"ARSENAL":
			_rr(Rect2(c - Vector2(26, 8), Vector2(52, 16)), col, 7)
			_poly([c + Vector2(26, -9), c + Vector2(38, 0), c + Vector2(26, 9)], col)
			draw_circle(c + Vector2(-14, 0), 4.0, Color(0.04, 0.06, 0.1, 1.0))
		"SUSTAIN":
			_poly([c + Vector2(0, -28), c + Vector2(20, 2), c + Vector2(14, 20), c + Vector2(0, 28), c + Vector2(-14, 20), c + Vector2(-20, 2)], col)
			draw_arc(c + Vector2(0, 6), 9.0, 0.0, PI, 10, Color(0.04, 0.06, 0.1, 0.9), 3.0)
		_:
			draw_circle(c, 22.0, col)


func _draw_upgrade() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.012, 0.022, 0.042, 0.8))
	_tracked(640.0, 92.0, "WAVE %02d CLEARED" % core.wave, 16, C_CYAN, 5.0)
	_tracked(640.0, 146.0, "CHOOSE A HEARTH SIGIL", 40, C_WHITE, 5.0)
	_label_c(640.0, 174.0, "Every sigil stacks up to two times. There is no reroll: the shelf is watching.", 13, C_DIM)
	var n = core.upgrade_offer.size()
	for i in range(n):
		_draw_upgrade_card(i, String(core.upgrade_offer[i]), n)
	_label_c(640.0, 630.0, "PRESS  1  |  2  |  3   OR CLICK A SIGIL", 16, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.75 + 0.25 * sin(anim_t * 4.0)))
	_label_c(640.0, 668.0, "HEARTHLIGHT %d / %d    |    WAVE %d CLEAR BONUS +%d    |    SCORE %d" % [
		int(ceil(float(core.player.hp))), int(core.player.max_hp), core.wave, int(CoreScript.WAVE_CLEAR_BONUS) * core.wave, core.score], 13, C_ICE)
	_label_c(640.0, 700.0, "ESC PAUSE", 10, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7))


# ================================================================ results
func _restart_rect() -> Rect2:
	return Rect2(492.0, 618.0, 250.0, 56.0)


func _title_rect() -> Rect2:
	return Rect2(762.0, 618.0, 160.0, 56.0)


func _draw_stat(label: String, value: String, x: float, y: float, col: Color = C_WHITE, vsize: int = 26) -> void:
	_label_r(x, y, value, vsize, col)
	_label(Vector2(x + 16.0, y), label, 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)


func _draw_result(win: bool) -> void:
	var r = core.result_summary()
	var accent = C_AMBER if win else C_RED
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.012, 0.022, 0.042, 0.84))
	# halo
	for i in range(4):
		draw_circle(Vector2(640, 80), 300.0 - float(i) * 40.0, Color(accent.r, accent.g, accent.b, 0.016))
	if win:
		_tracked(640.0, 128.0, "THE HEARTH HOLDS", 58, Color(0.98, 0.97, 0.92, 1.0), 8.0)
		_tracked(640.0, 164.0, "D A W N   B R E A K S   O V E R   T H E   I C E", 17, C_AMBER, 3.0)
	else:
		_tracked(640.0, 128.0, "THE LONG NIGHT", 62, Color(1.0, 0.62, 0.55, 1.0), 8.0)
		_tracked(640.0, 164.0, "T H E   H E A R T H   G O E S   C O L D", 17, C_RED, 3.0)
	_label_c(640.0, 194.0, ("THE HOARFATHER IS UNMADE  |  THE SHELF ENDURES" if win else "THE FROSTBORN REACHED THE EMPTY HEARTH"), 14, C_DIM)

	# grade badge (victory only)
	var gx := 222.0
	var gy := 385.0
	if win:
		var grade = String(r.grade)
		var gcol = C_AMBER if grade == "S" else (C_CYAN if grade == "A" else (C_MINT if grade == "B" else C_ICE))
		for k in range(3):
			draw_arc(Vector2(gx, gy), 104.0 + float(k) * 8.0, anim_t * (0.25 + 0.1 * float(k)), anim_t * (0.25 + 0.1 * float(k)) + PI * (1.0 + 0.3 * float(k)), 46, Color(gcol.r, gcol.g, gcol.b, 0.35), 2.0)
		draw_circle(Vector2(gx, gy), 92.0, Color(0.04, 0.065, 0.105, 0.95))
		draw_arc(Vector2(gx, gy), 92.0, 0.0, TAU, 56, Color(gcol.r, gcol.g, gcol.b, 0.85), 3.0)
		_tracked(gx, gy + 34.0, grade, 108, gcol, 0.0)
		_label_c(gx, gy + 132.0, "GRADE", 12, C_DIM)
		_label_c(gx, gy + 152.0, ("S: %d+ & HP >= %d" % [CoreScript.GRADE_S_SCORE, int(CoreScript.GRADE_S_HP)]), 10, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7))
	else:
		# broken hearth glyph
		var hx = _ngon(Vector2(gx, gy), 86.0, 6, 0.2)
		_poly(hx, Color(0.075, 0.06, 0.075, 0.9))
		var hl = hx.duplicate()
		hl.append(hx[0])
		draw_polyline(PackedVector2Array(hl), Color(C_RED.r, C_RED.g, C_RED.b, 0.7), 3.0)
		draw_line(Vector2(gx - 36, gy - 44), Vector2(gx + 12, gy + 8), C_RED, 5.0)
		draw_line(Vector2(gx + 12, gy + 8), Vector2(gx - 6, gy + 40), C_RED, 5.0)
		draw_line(Vector2(gx + 12, gy + 8), Vector2(gx + 42, gy + 30), C_RED, 4.0)
		_label_c(gx, gy + 124.0, "THE HEARTH IS DARK", 12, C_RED)
		_label_c(gx, gy + 146.0, "FALLEN AT WAVE %02d" % int(r.wave), 14, C_AMBER)

	# stats panel
	var sx := 392.0
	var sy := 248.0
	_rr(Rect2(sx, sy, 700.0, 298.0), Color(0.035, 0.06, 0.1, 0.86), 16, Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.5), 1)
	_label(Vector2(sx + 34.0, sy + 38.0), "RUN LEDGER", 12, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	draw_line(Vector2(sx + 34.0, sy + 48.0), Vector2(sx + 666.0, sy + 48.0), Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.45), 1.5)
	_draw_stat("SCORE", "%d" % int(r.score), sx + 220.0, sy + 94.0, C_WHITE, 30)
	_draw_stat("KILLS", "%d" % int(r.kills), sx + 424.0, sy + 94.0, C_ICE, 30)
	_draw_stat("BEST COMBO", "x%d" % int(r.best_combo), sx + 672.0, sy + 94.0, C_AMBER, 30)
	_draw_stat("TIME", "%02d:%02d" % [int(r.time) / 60, int(r.time) % 60], sx + 220.0, sy + 154.0, C_WHITE, 26)
	_draw_stat("HEARTHLIGHT", "%d / %d" % [int(ceil(float(r.hp))), int(r.max_hp)], sx + 424.0, sy + 154.0, C_ICE, 26)
	_draw_stat("WAVE", "%d / %d" % [int(r.wave) if not win else 9, int(CoreScript.WAVE_COUNT)], sx + 672.0, sy + 154.0, C_WHITE, 26)
	# small stats row
	var st: Dictionary = r.stats
	_label(Vector2(sx + 34.0, sy + 200.0), "SURGES %d    DASHES %d    SHOTS %d    HITS %d    RELOADS %d    DAMAGE TAKEN %d" % [
		int(st.surges), int(st.dashes), int(st.shots), int(st.hits), int(st.reloads), int(round(float(st.damage_taken)))], 12, C_DIM)
	# upgrades taken
	_label(Vector2(sx + 34.0, sy + 232.0), "HEARTH SIGILS  (%d)" % r.upgrades.size(), 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	var ux := sx + 34.0
	var uy := sy + 248.0
	var ui := 0
	for id in r.upgrades:
		var info = core.upgrade_info(String(id))
		var tag = String(info.get("tag", "VITAL"))
		var ac = _tag_color(tag)
		var nm = String(info.get("name", String(id)))
		var tw = ThemeDB.fallback_font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 22.0
		if ux + tw > sx + 676.0:
			break
		_rr(Rect2(ux, uy, tw, 24.0), Color(ac.r, ac.g, ac.b, 0.14), 6, Color(ac.r, ac.g, ac.b, 0.65), 1)
		_label(Vector2(ux + 10.0, uy + 16.0), nm, 11, ac, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
		ux += tw + 8.0
		ui += 1
	if r.upgrades.size() > ui:
		_label(Vector2(ux + 4.0, uy + 16.0), "+%d more" % (r.upgrades.size() - ui), 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	# buttons
	_rr(_restart_rect(), Color(0.92, 0.6, 0.28, 0.95), 12)
	_label_c(_restart_rect().position.x + _restart_rect().size.x * 0.5, 654.0, "R  |  REDEPLOY", 20, Color(0.06, 0.05, 0.04, 1.0))
	_rr(_title_rect(), Color(0.07, 0.11, 0.16, 0.95), 12, Color(C_LINE.r, C_LINE.g, C_LINE.b, 0.7), 1)
	_label_c(_title_rect().position.x + _title_rect().size.x * 0.5, 654.0, "ENTER | TITLE", 15, C_ICE)
	_label_c(640.0, 700.0, "New run resets weapons, heat, combo, sigils and wave. Seeds are fixed at 14978.", 11, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7))


func _draw_pause() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.01, 0.02, 0.04, 0.72))
	_tracked(640.0, 300.0, "PAUSED", 64, C_WHITE, 12.0)
	_label_c(640.0, 350.0, "THE SHELF WAITS.", 16, C_DIM)
	_label_c(640.0, 404.0, "ESC  RESUME      |      R  RESTART RUN      |      Q  TITLE", 17, C_AMBER)
	_label_c(640.0, 450.0, "The simulation is frozen - no timers, cooldowns or spawns advance.", 12, C_DIM)


func _draw_flash() -> void:
	if hurt_flash > 0.0:
		draw_rect(Rect2(0, 0, 1280, 720), Color(1.0, 0.2, 0.15, hurt_flash * 0.16))
	if surge_flash > 0.0:
		draw_rect(Rect2(0, 0, 1280, 720), Color(1.0, 0.8, 0.5, surge_flash * 0.12))
	# soft vignette bars
	draw_rect(Rect2(0, 0, 1280, 5), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(0, 715, 1280, 5), Color(0, 0, 0, 0.35))
