extends SceneTree
## RIMEVIGIL (order 14978) - INDEPENDENT verifier harness.
##
## This file is the verifier's own oracle + pilot. It is written separately
## from tests/test_core.gd and from the candidate's autopilot.gd. It loads the
## candidate core through the public contract in PROBLEM.md section 4, drives
## it with synthetic inputs, injects probe bullets / sandbox dummies, and
## measures outcomes. It prints one line:  VERIFY_JSON:{...}
##
## Usage (from verify.py, candidate copied to a temp project):
##   godot --headless --path <tmp> --script _verify_harness.gd

const DT := 1.0 / 60.0
const SEED := 14978
const BOT_PRIORITY := [
	"overclocked_chamber", "cryo_lattice", "quickhands", "reinforced_plating",
	"flare_core", "ember_well", "servo_kick", "rail_affinity",
	"scatter_affinity", "siphon_rime", "phase_coil", "combo_engine", "glass_cannon",
]

var checks: Array = []
var fatal := ""
var notes: Dictionary = {}
var C = null
var SCR = null


func _initialize() -> void:
	_run.call_deferred()


func ck(group: String, name: String, cond: bool, detail: String = "") -> void:
	checks.append({"group": group, "name": name, "ok": cond, "detail": detail})


func _finish() -> void:
	print("VERIFY_JSON:" + JSON.stringify({"checks": checks, "fatal": fatal, "notes": notes}))
	quit(0)


func _steps(core, n: int, inp: Dictionary = {}) -> void:
	for i in range(n):
		core.step(DT, inp)


func _secs(core, secs: float, inp: Dictionary = {}) -> void:
	_steps(core, int(round(secs / DT)), inp)


func _alive(core, secs: float, inp: Dictionary = {}) -> void:
	# long probe windows: keep the probe subject alive (probe-aid, not gameplay)
	for i in range(int(round(secs / DT))):
		core.player.hp = core.player.max_hp
		core.player.invuln_t = 0.0
		core.step(DT, inp)


func _n(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


func _run() -> void:
	var core_path := "res://scripts/arena_core.gd"
	if not FileAccess.file_exists(ProjectSettings.globalize_path(core_path)):
		fatal = "scripts/arena_core.gd is missing"
		ck("CONTRACT", "core script exists", false, fatal)
		_finish()
		return
	SCR = load(core_path)
	if SCR == null or not (SCR is GDScript):
		fatal = "scripts/arena_core.gd failed to load as GDScript"
		ck("CONTRACT", "core script loads", false, fatal)
		_finish()
		return
	var inst = SCR.new()
	if inst == null:
		fatal = "core script could not be instantiated"
		ck("CONTRACT", "core instantiates", false, fatal)
		_finish()
		return
	C = inst
	ck("CONTRACT", "core script loads and instantiates", true)

	var need_methods := ["start_run", "step", "choose_upgrade", "apply_upgrade", "debug_sandbox",
		"debug_spawn", "debug_clear", "snapshot", "digest", "result_summary", "take_events",
		"goto_title", "compute_grade", "upgrade_info", "active_enemy_count", "wave_total"]
	var missing_methods: Array = []
	for m in need_methods:
		if not C.has_method(m):
			missing_methods.append(m)
	ck("CONTRACT", "all public methods exist", missing_methods.is_empty(), str(missing_methods))

	var need_props := ["state", "sandbox", "wave", "wave_name", "wave_time", "run_time", "player",
		"weapons", "current_weapon", "switch_cd", "heat", "overheated", "overheat_t", "energy",
		"flare_t", "combo", "combo_t", "best_combo", "score", "kills", "enemies", "pbullets",
		"ebullets", "zones", "spawn_queue", "boss", "upgrades", "upgrade_counts",
		"upgrade_offer", "mods", "stats"]
	var missing_props: Array = []
	for p in need_props:
		if C.get(p) == null:
			missing_props.append(p)
	ck("CONTRACT", "all public state fields exist", missing_props.is_empty(), str(missing_props))
	ck("CONTRACT", "WAVE_COUNT == 9 and BOSS_HP == 2500", int(SCR.WAVE_COUNT) == 9 and _n(float(SCR.BOSS_HP), 2500.0, 0.01), "%s / %s" % [str(SCR.WAVE_COUNT), str(SCR.BOSS_HP)])
	ck("CONTRACT", "3 weapons (pulse/scatter/lance) declared", SCR.WEAPON_BASE.size() == 3 and String(SCR.WEAPON_BASE[0].id) == "pulse" and String(SCR.WEAPON_BASE[1].id) == "scatter" and String(SCR.WEAPON_BASE[2].id) == "lance")
	var kinds_need := ["skitter", "archer", "bulwark", "weaver", "drifter", "stalker", "hoarfrost"]
	var missing_kinds: Array = []
	for k in kinds_need:
		if not SCR.ENEMY_BASE.has(k):
			missing_kinds.append(k)
	ck("CONTRACT", "6 frostborn types + hoarfrost boss declared", missing_kinds.is_empty(), str(missing_kinds))
	ck("CONTRACT", ">= 13 upgrades declared", SCR.UPGRADES.size() >= 13, str(SCR.UPGRADES.size()))
	var upgrade_ids: Array = []
	for u in SCR.UPGRADES:
		upgrade_ids.append(String(u.id))
	notes["upgrade_ids"] = upgrade_ids
	notes["engine"] = str(Engine.get_version_info().get("string", ""))

	if not missing_methods.is_empty():
		fatal = "public contract methods missing: " + str(missing_methods)
		_finish()
		return

	var core = C
	var game_seed: int = SEED

	# ================================================================ BOOT
	ck("BOOT", "fresh object state is title", String(core.state) == "title", String(core.state))
	core.start_run(game_seed)
	ck("BOOT", "start_run -> combat / wave 1 / non-sandbox", String(core.state) == "combat" and int(core.wave) == 1 and not bool(core.sandbox), "%s w=%d" % [core.state, int(core.wave)])
	ck("BOOT", "wave 1 is FIRST FROST", String(core.wave_name) == "FIRST FROST", String(core.wave_name))
	ck("BOOT", "player starts 100/100 HP at (640,410)", _n(float(core.player.hp), 100.0, 0.01) and _n(float(core.player.max_hp), 100.0, 0.01) and core.player.pos.is_equal_approx(Vector2(640, 410)), str(core.player.pos))
	ck("BOOT", "fresh counters are zero", float(core.energy) == 0.0 and float(core.heat) == 0.0 and int(core.combo) == 0 and int(core.score) == 0 and int(core.kills) == 0)
	ck("BOOT", "3 weapons start at 24/6/4 with pulse selected", core.weapons.size() == 3 and int(core.weapons[0].mag) == 24 and int(core.weapons[1].mag) == 6 and int(core.weapons[2].mag) == 4 and int(core.current_weapon) == 0)
	ck("BOOT", "weapons carry the documented specs", _n(float(core.weapons[0].heat), 3.2, 0.001) and _n(float(core.weapons[1].heat), 17.0, 0.001) and _n(float(core.weapons[2].heat), 21.0, 0.001) and _n(float(core.weapons[0].reload), 1.10, 0.001) and _n(float(core.weapons[1].reload), 1.50, 0.001) and _n(float(core.weapons[2].reload), 1.90, 0.001) and _n(float(core.weapons[1].cd), 0.56, 0.001) and _n(float(core.weapons[2].cd), 0.80, 0.001))
	core.step(DT, {})
	ck("BOOT", "first simulation step spawns wave-1 enemies", core.enemies.size() >= 4 and core.spawn_queue.size() > 0, "enemies=%d queue=%d" % [core.enemies.size(), core.spawn_queue.size()])
	ck("BOOT", "level geometry is the documented 1244x684 arena", _n(float(SCR.ARENA.position.x), 18.0, 0.01) and _n(float(SCR.ARENA.position.y), 18.0, 0.01) and _n(float(SCR.ARENA.size.x), 1244.0, 0.01) and _n(float(SCR.ARENA.size.y), 684.0, 0.01))

	# ================================================================ CONTROLS
	core.debug_sandbox(game_seed)
	ck("CONTROLS", "debug_sandbox clears the wave director", String(core.state) == "combat" and bool(core.sandbox) and int(core.wave) == 0 and core.enemies.is_empty() and core.spawn_queue.is_empty())
	var x0: float = core.player.pos.x
	_secs(core, 0.5, {"move": Vector2(1, 0)})
	var dx: float = core.player.pos.x - x0
	ck("CONTROLS", "walk speed 252 px/s (0.5s -> ~126px)", _n(dx, 126.0, 14.0), "dx=%.2f" % dx)
	core.debug_sandbox(game_seed)
	var p0: Vector2 = core.player.pos
	_secs(core, 0.5, {"move": Vector2(1, 1)})
	var dlen: float = core.player.pos.distance_to(p0)
	ck("CONTROLS", "diagonal input is normalised", _n(dlen, 126.0, 2.5), "len=%.2f" % dlen)
	core.debug_sandbox(game_seed)
	_secs(core, 6.0, {"move": Vector2(-1, -1)})
	ck("CONTROLS", "player is clamped inside the arena border", core.player.pos.x >= 33.0 and core.player.pos.y >= 33.0, str(core.player.pos))
	core.debug_sandbox(game_seed)
	_secs(core, 0.4, {"move": Vector2.ZERO})
	ck("CONTROLS", "idle input keeps the player still", _n(core.player.pos.x, 640.0, 0.01) and _n(core.player.pos.y, 410.0, 0.01))
	core.debug_sandbox(game_seed)
	core.step(DT, {"aim": Vector2(900, 250), "fire": true})
	var b0 = core.pbullets[0] if core.pbullets.size() > 0 else {}
	var aim_dir: Vector2 = (Vector2(900, 250) - core.player.pos).normalized()
	ck("CONTROLS", "aim point steers the shot (speed 940 toward the crosshair)", not b0.is_empty() and _n(float(b0.vel.length()), 940.0, 1.0) and Vector2(b0.vel).normalized().dot(aim_dir) > 0.995, "")
	ck("CONTROLS", "player facing follows the aim point", Vector2(core.player.facing).dot(aim_dir) > 0.995)

	# ================================================================ WEAPONS
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", Vector2(1100, 410), false, 99999.0)
	core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
	ck("WEAPONS", "PULSE shot: 1 bullet, mag 24->23, +3.2 heat", core.pbullets.size() == 1 and int(core.weapons[0].mag) == 23 and _n(float(core.heat), 3.2, 0.01) and int(core.stats.shots) == 1, "bul=%d mag=%d heat=%.2f" % [core.pbullets.size(), int(core.weapons[0].mag), float(core.heat)])
	var sh0: int = int(core.stats.shots)
	_alive(core, 1.0, {"aim": Vector2(1100, 410), "fire": true})
	var sh1: int = int(core.stats.shots) - sh0
	ck("WEAPONS", "PULSE cadence ~8.3/s (7..9 in one second)", sh1 >= 7 and sh1 <= 9, "shots=%d" % sh1)
	var burn_guard := 0
	while int(core.weapons[0].mag) > 0 and burn_guard < 600:
		core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
		core.player.hp = core.player.max_hp
		burn_guard += 1
	ck("WEAPONS", "firing the magazine dry starts an automatic reload", int(core.weapons[0].mag) == 0 and float(core.weapons[0].reload_t) > 0.0)
	_alive(core, 1.25, {"aim": Vector2(1100, 410)})
	ck("WEAPONS", "PULSE reload finishes at 24 rounds after 1.10s", int(core.weapons[0].mag) == 24)
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", Vector2(1100, 410), false, 99999.0)
	core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
	core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
	core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
	_alive(core, 0.25, {"aim": Vector2(1100, 410)})
	ck("WEAPONS", "PULSE fire cooldown is 0.12s (not 3 shots in 3 frames)", int(core.stats.shots) == 1, "shots=%d" % int(core.stats.shots))
	var rel0: int = int(core.stats.reloads)
	core.step(DT, {"aim": Vector2(1100, 410), "reload": true})
	ck("WEAPONS", "manual reload starts with R and costs reload_t>1.0", float(core.weapons[0].reload_t) > 1.0 and int(core.stats.reloads) == rel0 + 1, "reload_t=%.2f" % float(core.weapons[0].reload_t))
	_alive(core, 1.2, {"aim": Vector2(1100, 410)})
	ck("WEAPONS", "manual reload completes", int(core.weapons[0].mag) == 24)
	# switching and per-weapon magazines
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", Vector2(1100, 410), false, 99999.0)
	core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
	_alive(core, 0.2, {"aim": Vector2(1100, 410)})
	var pm: int = int(core.weapons[0].mag)
	core.step(DT, {"aim": Vector2(1100, 410), "switch_to": 1})
	ck("WEAPONS", "switch_to=1 brings SCATTER COIL up", int(core.current_weapon) == 1 and int(core.weapons[1].mag) == 6)
	ck("WEAPONS", "stowed magazine is preserved", int(core.weapons[0].mag) == pm)
	core.step(DT, {"aim": Vector2(1100, 410), "switch_to": 2})
	ck("WEAPONS", "switch lock: an immediate second switch is ignored", int(core.current_weapon) == 1)
	_alive(core, 0.3, {"aim": Vector2(1100, 410)})
	core.step(DT, {"aim": Vector2(1100, 410), "switch_to": 0})
	ck("WEAPONS", "switch back to PULSE after the 0.16s lock", int(core.current_weapon) == 0)
	_alive(core, 0.2, {"aim": Vector2(1100, 410)})
	core.step(DT, {"aim": Vector2(1100, 410), "switch_to": 1})
	_alive(core, 0.25, {"aim": Vector2(1100, 410)})
	var before_sc = core.pbullets.size()
	core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
	ck("WEAPONS", "SCATTER COIL fires 5 pellets and costs 17 heat", core.pbullets.size() >= 5 and int(core.weapons[1].mag) == 5 and _n(float(core.heat), 17.0, 0.05), "bullets=%d heat=%.2f" % [core.pbullets.size(), float(core.heat)])
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", Vector2(760, 410), false, 100.0)
	core.debug_spawn("skitter", Vector2(860, 410), false, 100.0)
	core.step(DT, {"aim": Vector2(900, 410), "switch_to": 2})
	_alive(core, 0.25, {"aim": Vector2(900, 410)})
	core.step(DT, {"aim": Vector2(900, 410), "fire": true})
	_alive(core, 0.45, {"aim": Vector2(900, 410)})
	ck("WEAPONS", "LANCE RAIL pierces two lined-up dummies for 46 each", _n(float(core.enemies[0].hp), 54.0, 0.01) and _n(float(core.enemies[1].hp), 54.0, 0.01), str([core.enemies[0].hp, core.enemies[1].hp]))

	# ================================================================ HEAT
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", Vector2(1100, 410), false, 99999.0)
	core.heat = 90.0
	var hg := 0
	while not bool(core.overheated) and hg < 120:
		core.player.hp = core.player.max_hp
		core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
		hg += 1
	ck("HEAT", "holding fire triggers OVERHEAT at heat 100", bool(core.overheated))
	ck("HEAT", "from heat 90 the fourth shot (102.8) overheats", int(core.stats.shots) == 4, "shots=%d" % int(core.stats.shots))
	ck("HEAT", "overheat starts a ~2.0s lock and pins heat near 100", float(core.heat) > 99.0 and _n(float(core.overheat_t), 2.0 - DT, 0.01), "heat=%.2f lock=%.3f" % [float(core.heat), float(core.overheat_t)])
	var locked_mag: int = int(core.weapons[0].mag)
	_alive(core, 0.8, {"aim": Vector2(1100, 410), "fire": true})
	ck("HEAT", "no shot may be fired during the overheat lock", int(core.weapons[0].mag) == locked_mag, "mag %d -> %d" % [locked_mag, int(core.weapons[0].mag)])
	_alive(core, 1.4, {"aim": Vector2(1100, 410)})
	ck("HEAT", "after the lock: overheated=false, heat=0", not bool(core.overheated) and float(core.heat) == 0.0)
	core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
	ck("HEAT", "firing is possible again after venting", int(core.weapons[0].mag) < locked_mag)
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", Vector2(1100, 410), false, 99999.0)
	_alive(core, 0.6, {"aim": Vector2(1100, 410), "fire": true})
	var hot: float = core.heat
	_alive(core, 1.5, {"aim": Vector2(1100, 410)})
	ck("HEAT", "passive cooling ~24/s after a 0.3s delay", hot > 12.0 and core.heat < hot - 15.0, "%.1f -> %.1f" % [hot, core.heat])
	ck("HEAT", "heat stays within 0..100", core.heat >= 0.0 and core.heat <= 100.0)
	# cold-start full-auto: reload cooling means overheat lands on shot 38
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", Vector2(1100, 410), false, 99999.0)
	var cg := 0
	while not bool(core.overheated) and cg < 600:
		core.player.hp = core.player.max_hp
		core.step(DT, {"aim": Vector2(1100, 410), "fire": true})
		cg += 1
	ck("HEAT", "cold-start full-auto PULSE overheats on shot 38 (24 + reload cooling + 14)", bool(core.overheated) and int(core.stats.shots) == 38, "shots=%d" % int(core.stats.shots))

	# ================================================================ DASH + I-FRAMES
	core.debug_sandbox(game_seed)
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 30.0, "t": 1.0})
	core.step(DT, {})
	ck("DASH", "an enemy bullet injected at the player deals 30 damage", _n(float(core.player.hp), 70.0, 0.01), "hp=%.1f" % float(core.player.hp))
	ck("DASH", "a hit grants ~0.5s of i-frames", float(core.player.invuln_t) > 0.35)
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 30.0, "t": 1.0})
	core.step(DT, {})
	ck("DASH", "a second bullet during i-frames does nothing", _n(float(core.player.hp), 70.0, 0.01))
	core.ebullets.clear()
	_steps(core, 36, {})
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 10.0, "t": 1.0})
	core.step(DT, {})
	ck("DASH", "damage applies again after i-frames expire", _n(float(core.player.hp), 60.0, 0.01), "hp=%.1f" % float(core.player.hp))
	core.debug_sandbox(game_seed)
	var dpx: float = core.player.pos.x
	core.step(DT, {"move": Vector2(1, 0), "dash": true})
	ck("DASH", "dash starts, moves >14px in one tick, enters dash state", float(core.player.dash_t) > 0.1 and core.player.pos.x - dpx > 14.0, "dx=%.1f" % (core.player.pos.x - dpx))
	ck("DASH", "dash cooldown is armed at 1.25s", _n(float(core.player.dash_cd), 1.25, 0.005), "%.3f" % float(core.player.dash_cd))
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 30.0, "t": 1.0})
	core.step(DT, {})
	ck("DASH", "dash i-frames ignore a point-blank bullet", _n(float(core.player.hp), 100.0, 0.01), "hp=%.1f" % float(core.player.hp))
	_alive(core, 0.22, {})
	core.step(DT, {"move": Vector2(1, 0), "dash": true})
	ck("DASH", "a second dash inside the cooldown is refused", float(core.player.dash_t) <= 0.0 and float(core.player.dash_cd) > 0.7, "cd=%.2f" % float(core.player.dash_cd))
	_alive(core, 1.0, {})
	core.step(DT, {"move": Vector2(1, 0), "dash": true})
	ck("DASH", "after ~1.25s the dash is ready again", float(core.player.dash_t) > 0.05)
	core.debug_sandbox(game_seed)

	# ================================================================ SURGE / FLARE
	var nd = core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 300.0)
	var fd = core.debug_spawn("skitter", core.player.pos + Vector2(250, 0), false, 300.0)
	core.ebullets.append({"pos": core.player.pos + Vector2(50, 0), "vel": Vector2.ZERO, "r": 6.0, "dmg": 5.0, "t": 2.0})
	core.ebullets.append({"pos": core.player.pos + Vector2(400, 0), "vel": Vector2.ZERO, "r": 6.0, "dmg": 5.0, "t": 2.0})
	core.energy = 100.0
	core.heat = 60.0
	core.step(DT, {"surge": true})
	ck("SURGE", "surge spends all 100 entropy and counts one use", float(core.energy) == 0.0 and int(core.stats.surges) == 1, "energy=%.1f surges=%d" % [float(core.energy), int(core.stats.surges)])
	ck("SURGE", "surge deals 70 damage to a dummy 90px away", _n(300.0 - float(core.enemies[0].hp), 70.0, 0.01), "hp=%.1f" % float(core.enemies[0].hp))
	ck("SURGE", "surge does not reach a dummy 250px away", _n(float(core.enemies[1].hp), 300.0, 0.01), "hp=%.1f" % float(core.enemies[1].hp))
	ck("SURGE", "surge clears enemy bullets inside 260px only", core.ebullets.size() == 1 and Vector2(core.ebullets[0].pos).x > core.player.pos.x + 300.0, "ebullets=%d" % core.ebullets.size())
	ck("SURGE", "surge grants 4.0s FLARE", float(core.flare_t) > 3.9 and float(core.flare_t) <= 4.01, "flare=%.2f" % float(core.flare_t))
	ck("SURGE", "surge vents all heat and cancels overheat", float(core.heat) == 0.0 and not bool(core.overheated))
	core.debug_clear()
	core.debug_spawn("skitter", core.player.pos + Vector2(130, 0), false, 500.0)
	core.step(DT, {"aim": core.player.pos + Vector2(130, 0), "fire": true})
	ck("SURGE", "FLARE shortens the fire cooldown by 20% (0.096 - dt)", _n(float(core.weapons[0].fire_cd), 0.096 - DT, 0.0008), "cd=%.4f" % float(core.weapons[0].fire_cd))
	for i in range(30):
		core.step(DT, {"aim": core.player.pos + Vector2(130, 0)})
		if int(core.stats.hits) > 0:
			break
	ck("SURGE", "FLARE raises PULSE damage 9 -> 13.5", _n(500.0 - float(core.enemies[0].hp), 13.5, 0.02), "loss=%.2f" % (500.0 - float(core.enemies[0].hp)))
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", core.player.pos + Vector2(130, 0), false, 500.0)
	for i in range(30):
		core.step(DT, {"aim": core.player.pos + Vector2(130, 0), "fire": true})
		if int(core.stats.hits) > 0:
			break
	ck("SURGE", "a PULSE hit grants 1.6 entropy", _n(float(core.energy), 1.6, 0.05), "energy=%.3f" % float(core.energy))

	# ================================================================ SCORE / COMBO
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	for i in range(20):
		core.step(DT, {"aim": Vector2(730, 410)})
	ck("SCORE", "first skitter kill: score round(10*1.1)=11, combo 1", int(core.score) == 11 and int(core.combo) == 1 and int(core.kills) == 1, "score=%d combo=%d" % [int(core.score), int(core.combo)])
	ck("SCORE", "the combo timer is refilled to a 3.0s window", _n(float(core.combo_t), 3.0, 0.3), "combo_t=%.2f" % float(core.combo_t))
	ck("SCORE", "a kill pays 4 entropy (plus hit energy)", float(core.energy) > 5.4 and float(core.energy) < 6.4, "energy=%.2f" % float(core.energy))
	core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	_alive(core, 0.5, {"aim": Vector2(730, 410), "fire": true})
	ck("SCORE", "second kill: combo 2, score 11+12=23", int(core.combo) == 2 and int(core.score) == 23 and int(core.kills) == 2, "score=%d combo=%d" % [int(core.score), int(core.combo)])
	ck("SCORE", "best_combo tracks the peak", int(core.best_combo) == 2)
	_alive(core, 3.3, {})
	ck("SCORE", "combo lapses after 3.0s without a kill", int(core.combo) == 0 and float(core.combo_t) == 0.0)
	core.debug_sandbox(game_seed)
	core.debug_spawn("archer", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	for i in range(20):
		core.step(DT, {"aim": Vector2(730, 410)})
	ck("SCORE", "first archer kill scores round(15*1.1)=17", int(core.score) == 17, "score=%d" % int(core.score))

	# ================================================================ UPGRADES
	ck("UPGRADES", "13 upgrade ids are unique", _uniq(upgrade_ids).size() == upgrade_ids.size() and upgrade_ids.size() >= 13)
	core.debug_sandbox(game_seed)
	ck("UPGRADES", "unknown upgrade id is refused", not core.apply_upgrade("definitely_not_real") and core.upgrades.is_empty())
	core.debug_sandbox(game_seed)
	core.apply_upgrade("reinforced_plating")
	ck("UPGRADES", "reinforced_plating: 100 -> 125 max HP and heals 25", _n(float(core.player.max_hp), 125.0, 0.01) and _n(float(core.player.hp), 125.0, 0.01))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("overclocked_chamber")
	var oc1: float = float(core.weapons[0].dmg)
	core.apply_upgrade("overclocked_chamber")
	ck("UPGRADES", "overclocked_chamber: +16% damage per stack, stacks twice", _n(oc1, 9.0 * 1.16, 0.002) and _n(float(core.weapons[0].dmg), 9.0 * 1.16 * 1.16, 0.003), "%.3f -> %.3f" % [oc1, float(core.weapons[0].dmg)])
	ck("UPGRADES", "a third stack is refused (max 2)", not core.apply_upgrade("overclocked_chamber"))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("cryo_lattice")
	ck("UPGRADES", "cryo_lattice: heat per shot -20% (all weapons)", _n(float(core.weapons[0].heat), 3.2 * 0.8, 0.002) and _n(float(core.weapons[2].heat), 21.0 * 0.8, 0.002))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("quickhands")
	ck("UPGRADES", "quickhands: reload -24% (all weapons)", _n(float(core.weapons[0].reload), 1.10 * 0.76, 0.002) and _n(float(core.weapons[1].reload), 1.50 * 0.76, 0.002))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("servo_kick")
	ck("UPGRADES", "servo_kick: move speed +12%", _n(float(core.player.speed), 252.0 * 1.12, 0.01))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("phase_coil")
	core.step(DT, {"move": Vector2(1, 0), "dash": true})
	ck("UPGRADES", "phase_coil: dash cooldown 1.25 -> 0.975s", _n(float(core.player.dash_cd), 1.25 * 0.78, 0.002), "%.3f" % float(core.player.dash_cd))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("ember_well")
	core.debug_spawn("skitter", core.player.pos + Vector2(120, 0), false, 500.0)
	for i in range(30):
		core.step(DT, {"aim": core.player.pos + Vector2(120, 0), "fire": true})
		if int(core.stats.hits) > 0:
			break
	ck("UPGRADES", "ember_well: energy gain +35% (hit 1.6 -> 2.16)", _n(float(core.energy), 1.6 * 1.35, 0.03), "energy=%.3f" % float(core.energy))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("flare_core")
	core.debug_spawn("skitter", core.player.pos + Vector2(235, 0), false, 300.0)
	core.energy = 100.0
	core.step(DT, {"surge": true})
	ck("UPGRADES", "flare_core: surge +25% radius & damage, FLARE 5.0s", _n(300.0 - float(core.enemies[0].hp), 87.5, 0.02) and float(core.flare_t) > 4.9 and float(core.flare_t) <= 5.01, "hp=%.1f flare=%.2f" % [float(core.enemies[0].hp), float(core.flare_t)])
	core.debug_sandbox(game_seed)
	core.apply_upgrade("glass_cannon")
	ck("UPGRADES", "glass_cannon: damage +40%, max HP 100 -> 80", _n(float(core.weapons[0].dmg), 9.0 * 1.4, 0.002) and _n(float(core.player.max_hp), 80.0, 0.01) and _n(float(core.player.hp), 80.0, 0.01))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("combo_engine")
	core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	for i in range(16):
		core.step(DT, {"aim": Vector2(730, 410)})
	ck("UPGRADES", "combo_engine: combo window 3.0 -> 3.8s", _n(float(core.combo_t), 3.8, 0.35), "combo_t=%.2f" % float(core.combo_t))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("rail_affinity")
	ck("UPGRADES", "rail_affinity: LANCE only +30% (46 -> 59.8)", _n(float(core.weapons[2].dmg), 46.0 * 1.3, 0.002) and _n(float(core.weapons[0].dmg), 9.0, 0.002))
	core.debug_sandbox(game_seed)
	core.apply_upgrade("scatter_affinity")
	ck("UPGRADES", "scatter_affinity: SCATTER pellets 5 -> 7", int(core.weapons[1].pellets) == 7)
	core.debug_sandbox(game_seed)
	core.apply_upgrade("siphon_rime")
	core.player.hp = 50.0
	core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	for i in range(16):
		core.step(DT, {"aim": Vector2(730, 410)})
	ck("UPGRADES", "siphon_rime: a kill restores 1.5 HP", _n(float(core.player.hp), 51.5, 0.01), "hp=%.2f" % float(core.player.hp))
	ck("UPGRADES", "successful apply_upgrade records the id and count", bool(core.upgrades.has("siphon_rime")) and int(core.upgrade_counts.get("siphon_rime", 0)) == 1)
	core.debug_sandbox(game_seed)
	ck("UPGRADES", "upgrade_info returns name/tag/desc for any declared id", not core.upgrade_info("cryo_lattice").is_empty() and String(core.upgrade_info("cryo_lattice").name) == "CRYO LATTICE" and String(core.upgrade_info("cryo_lattice").tag) == "HEAT")

	# ================================================================ ENEMY ARCHETYPES
	core.debug_sandbox(game_seed)
	core.debug_spawn("skitter", core.player.pos + Vector2(300, 0), true)
	var sk0: float = core.enemies[0].pos.distance_to(core.player.pos)
	_alive(core, 1.2, {})
	ck("ENEMIES", "skitter (melee swarmer) closes >=70px in 1.2s", core.enemies[0].pos.distance_to(core.player.pos) < sk0 - 70.0, "%.0f -> %.0f" % [sk0, core.enemies[0].pos.distance_to(core.player.pos)])
	_alive(core, 3.4, {})
	ck("ENEMIES", "skitter contact damages the player", float(core.player.hp) < 100.0 or float(core.stats.damage_taken) > 0.0, "hp=%.1f dmg=%.1f" % [float(core.player.hp), float(core.stats.damage_taken)])
	core.debug_sandbox(game_seed)
	core.debug_spawn("archer", core.player.pos + Vector2(170, 0), true)
	_alive(core, 1.6, {})
	ck("ENEMIES", "archer kites: retreats beyond 235px from 170px", core.enemies[0].pos.distance_to(core.player.pos) > 235.0, "dist=%.0f" % core.enemies[0].pos.distance_to(core.player.pos))
	var aimed := false
	var pe := 0
	for i in range(260):
		core.player.hp = 100.0
		core.step(DT, {})
		if int(core.stats.enemy_shots) > pe:
			for b in core.ebullets:
				var tp: Vector2 = core.player.pos - b.pos
				if b.vel.length() > 1.0 and tp.length() > 1.0 and b.vel.normalized().dot(tp.normalized()) > 0.94:
					aimed = true
			pe = int(core.stats.enemy_shots)
		if aimed:
			break
	ck("ENEMIES", "archer telegraphs then fires at the player", int(core.stats.enemy_shots) >= 1 and aimed, "shots=%d aimed=%s" % [int(core.stats.enemy_shots), str(aimed)])
	core.debug_sandbox(game_seed)
	core.debug_spawn("bulwark", core.player.pos + Vector2(420, 0), true)
	_alive(core, 2.0, {})
	ck("ENEMIES", "bulwark is slow (<=~115px advance in 2s)", core.enemies[0].pos.distance_to(core.player.pos) > 300.0, "dist=%.0f" % core.enemies[0].pos.distance_to(core.player.pos))
	core.debug_sandbox(game_seed)
	core.debug_spawn("bulwark", core.player.pos + Vector2(110, 0), true)
	_alive(core, 2.2, {})
	var bdirs: Dictionary = {}
	for b in core.ebullets:
		if b.vel.length() > 1.0:
			bdirs[snappedf(Vector2(b.vel).angle(), 0.06)] = true
	ck("ENEMIES", "bulwark slam releases a 10-bolt radial ring", int(core.stats.enemy_shots) >= 10 and bdirs.size() >= 8, "shots=%d dirs=%d" % [int(core.stats.enemy_shots), bdirs.size()])
	core.debug_sandbox(game_seed)
	core.debug_spawn("weaver", core.player.pos + Vector2(255, 0), true)
	_alive(core, 1.6, {})
	ck("ENEMIES", "weaver drops a frost zone on the player", core.zones.size() >= 1 and Vector2(core.zones[0].pos).distance_to(core.player.pos) < 130.0, "zones=%d" % core.zones.size())
	var wz: float = core.player.pos.x
	_alive(core, 0.3, {"move": Vector2(1, 0)})
	var wmoved: float = core.player.pos.x - wz
	ck("ENEMIES", "frost zone slows movement to ~0.55x", wmoved > 15.0 and wmoved < 252.0 * 0.3 * 0.8, "moved=%.1f (normal 75.6)" % wmoved)
	ck("ENEMIES", "weaver fires a 3-bolt fan (~2.4s cadence)", int(core.stats.enemy_shots) >= 3, "shots=%d" % int(core.stats.enemy_shots))
	core.debug_sandbox(game_seed)
	core.debug_spawn("drifter", core.player.pos + Vector2(250, 0), true)
	_alive(core, 3.3, {})
	ck("ENEMIES", "drifter self-destructs into a 10-bolt ring (not a scored kill)", core.enemies.is_empty() and int(core.kills) == 0 and int(core.stats.enemy_shots) >= 10, "enemies=%d kills=%d shots=%d" % [core.enemies.size(), int(core.kills), int(core.stats.enemy_shots)])
	core.debug_sandbox(game_seed)
	core.debug_spawn("drifter", core.player.pos + Vector2(100, 0), false, 20.0)
	_alive(core, 0.6, {"aim": core.player.pos + Vector2(100, 0), "fire": true})
	ck("ENEMIES", "killing a drifter before its fuse cancels the explosion", int(core.kills) == 1 and int(core.stats.enemy_shots) == 0)
	core.debug_sandbox(game_seed)
	core.debug_spawn("stalker", core.player.pos + Vector2(300, 0), true)
	var tele := false
	var lunged := false
	var prevp: Vector2 = core.enemies[0].pos
	for i in range(240):
		core.player.hp = 100.0
		core.step(DT, {})
		if core.enemies.is_empty():
			break
		var np: Vector2 = core.enemies[0].pos
		var jmp: float = np.distance_to(prevp)
		if jmp > 45.0:
			tele = true
		elif jmp > 6.0:
			lunged = true
		prevp = np
	ck("ENEMIES", "stalker teleports (single-tick jump >45px)", tele)
	ck("ENEMIES", "stalker then lunges in a fast straight line", lunged)
	ck("ENEMIES", "stalker is melee-only (no projectiles)", int(core.stats.enemy_shots) == 0)

	# ================================================================ BOSS
	core.debug_sandbox(game_seed)
	var bid: int = core.debug_spawn("hoarfrost", Vector2(640, 240), true)
	ck("BOSS", "debug_spawn('hoarfrost') creates the boss at phase 1, 2500 HP", bid > 0 and not core.boss.is_empty() and int(core.boss.phase) == 1 and _n(float(core.boss.max_hp), 2500.0, 0.01) and _n(float(core.boss.hp), 2500.0, 0.01), "hp=%s" % str(core.boss.get("hp", -1)))
	_alive(core, 4.0, {})
	ck("BOSS", "phase 1 opens with an aimed 5-bolt fan within 4s", int(core.stats.enemy_shots) >= 5, "shots=%d" % int(core.stats.enemy_shots))
	_alive(core, 8.0, {})
	ck("BOSS", "phase 1 summons adds (enemies >= 3)", core.enemies.size() >= 3, "enemies=%d" % core.enemies.size())
	core.debug_sandbox(game_seed)
	core.debug_spawn("hoarfrost", Vector2(640, 240), true)
	core.boss.hp = float(core.boss.max_hp) * 0.65
	core.step(DT, {})
	ck("BOSS", "65% HP -> phase 2 with a 0.95s shift shield", int(core.boss.phase) == 2 and float(core.boss.shift_inv) > 0.8 and int(core.stats.boss_phases) == 1, "phase=%s inv=%s" % [str(core.boss.get("phase", -1)), str(core.boss.get("shift_inv", -1))])
	ck("BOSS", "phase shift emits a radial ring (>=14 bolts)", core.ebullets.size() >= 14, "ebullets=%d" % core.ebullets.size())
	_alive(core, 1.25, {})
	var e2a: int = int(core.stats.enemy_shots)
	_alive(core, 2.0, {})
	var e2: int = int(core.stats.enemy_shots) - e2a
	ck("BOSS", "phase 2 sustains its double spiral + rings + fan (>22 bolts / 2s)", e2 > 22, "shots=%d" % e2)
	core.boss.hp = float(core.boss.max_hp) * 0.32
	core.step(DT, {})
	ck("BOSS", "32% HP -> phase 3 with a shift shield", int(core.boss.phase) == 3 and float(core.boss.shift_inv) > 0.8 and int(core.stats.boss_phases) == 2)
	ck("BOSS", "phase 3 shift emits a 20-bolt ring", core.ebullets.size() >= 20, "ebullets=%d" % core.ebullets.size())
	_alive(core, 1.25, {})
	var e3a: int = int(core.stats.enemy_shots)
	_alive(core, 2.0, {})
	var e3: int = int(core.stats.enemy_shots) - e3a
	ck("BOSS", "phase 3 fires faster than phase 2", e3 > e2 and e3 > 40, "p2=%d p3=%d per 2s" % [e2, e3])
	# real victory
	core.start_run(game_seed)
	core.enemies.clear()
	core.spawn_queue.clear()
	core.debug_spawn("hoarfrost", core.player.pos + Vector2(120, 0), true, 1.0)
	_alive(core, 0.6, {"aim": core.player.pos + Vector2(120, 0), "fire": true})
	ck("BOSS", "boss death in a real run -> state victory", String(core.state) == "victory", String(core.state))
	ck("BOSS", "victory exposes a letter grade S/A/B/C", String(core.compute_grade()) in ["S", "A", "B", "C"], String(core.compute_grade()))
	ck("BOSS", "boss kill is counted in kills_by_kind", int(core.stats.kills_by_kind.get("hoarfrost", 0)) == 1)
	var rs = core.result_summary()
	ck("BOSS", "result_summary carries state/score/grade/stats/time", String(rs.state) == "victory" and int(rs.score) > 0 and String(rs.grade) == String(core.compute_grade()) and rs.has("stats") and float(rs.time) >= 0.0)
	core.start_run(game_seed)
	ck("BOSS", "start_run after victory resets a clean run", String(core.state) == "combat" and int(core.wave) == 1 and float(core.player.hp) == 100.0 and int(core.score) == 0 and int(core.kills) == 0 and core.upgrades.is_empty())
	core.debug_sandbox(game_seed)
	core.debug_spawn("hoarfrost", core.player.pos + Vector2(120, 0), true, 1.0)
	_alive(core, 0.6, {"aim": core.player.pos + Vector2(120, 0), "fire": true})
	ck("BOSS", "sandbox boss kill does NOT switch to victory", String(core.state) == "combat" and int(core.kills) == 1)

	# ================================================================ FLOW (independent verifier pilot)
	var bot = _new_bot()
	core.start_run(game_seed)
	var guard := 0
	while String(core.state) == "combat" and guard < 60 * 90:
		core.step(DT, _bot_think(core, bot, DT))
		guard += 1
	ck("FLOW", "verifier pilot clears wave 1 into the upgrade screen", String(core.state) == "upgrade" and int(core.wave) == 1, "state=%s wave=%s t=%.1f" % [String(core.state), str(core.wave), float(core.run_time)])
	ck("FLOW", "the upgrade offer has 3 distinct valid ids", core.upgrade_offer.size() == 3 and _uniq(core.upgrade_offer).size() == 3 and _all_valid_upgrades(core), str(core.upgrade_offer))
	ck("FLOW", "wave clear awards bonus score and +1 wave_clears", int(core.stats.wave_clears) == 1 and int(core.score) >= 100, "score=%d" % int(core.score))
	var pick: int = _bot_choose(core)
	var picked_id = String(core.upgrade_offer[pick]) if pick >= 0 and pick < core.upgrade_offer.size() else ""
	var pick_ok: bool = core.choose_upgrade(pick)
	ck("FLOW", "choose_upgrade starts wave 2 and records the pick", pick_ok and String(core.state) == "combat" and int(core.wave) == 2 and bool(core.upgrades.has(picked_id)) and int(core.upgrade_counts.get(picked_id, 0)) == 1 and core.upgrade_offer.is_empty(), "picked=%s" % picked_id)
	ck("FLOW", "choose_upgrade is refused outside the upgrade state", not core.choose_upgrade(0))
	# full run
	guard = 0
	while String(core.state) in ["combat", "upgrade"] and guard < 60 * 760:
		if String(core.state) == "combat":
			core.step(DT, _bot_think(core, bot, DT))
		else:
			core.choose_upgrade(_bot_choose(core))
		guard += 1
	var full = core.result_summary()
	notes["full_run"] = full
	notes["full_run_digest"] = String(core.digest())
	ck("FLOW", "verifier pilot completes the full run -> VICTORY", String(core.state) == "victory", "state=%s wave=%d hp=%.1f t=%.1f" % [String(core.state), int(core.wave), float(core.player.hp), float(core.run_time)])
	ck("FLOW", "victory happens on wave 9 with the Hoarfrost dead", int(core.wave) == 9 and int(core.stats.kills_by_kind.get("hoarfrost", 0)) == 1)
	ck("FLOW", "8 wave clears, 8 upgrades, 2 boss phases", int(core.stats.wave_clears) == 8 and core.upgrades.size() == 8 and int(core.stats.boss_phases) == 2, "clears=%d upgrades=%d phases=%d" % [int(core.stats.wave_clears), core.upgrades.size(), int(core.stats.boss_phases)])
	ck("FLOW", "full run shows real play: kills > 100, score > 0, HP > 0, time > 60s", int(core.kills) > 100 and int(core.score) > 0 and float(core.player.hp) > 0.0 and float(core.run_time) > 60.0, "kills=%d score=%d hp=%.1f t=%.1f" % [int(core.kills), int(core.score), float(core.player.hp), float(core.run_time)])
	ck("FLOW", "full run exercised every weapon, surge, dash and reload", int(core.stats.surges) > 0 and int(core.stats.dashes) > 0 and int(core.stats.reloads) > 0 and int(core.stats.switch_count) > 0 and int(core.stats.shots) > 100, "stats=%s" % str(core.stats))
	ck("FLOW", "full run grade is consistent with result_summary", String(full.grade) in ["S", "A", "B", "C"] and String(full.grade) == String(core.compute_grade()), String(full.grade))
	ck("FLOW", "full run defeated all six regular archetypes", int(core.stats.kills_by_kind.get("skitter", 0)) > 0 and int(core.stats.kills_by_kind.get("archer", 0)) > 0 and int(core.stats.kills_by_kind.get("bulwark", 0)) > 0 and int(core.stats.kills_by_kind.get("weaver", 0)) > 0 and int(core.stats.kills_by_kind.get("drifter", 0)) > 0 and int(core.stats.kills_by_kind.get("stalker", 0)) > 0)

	# determinism of a 15s prefix
	core.start_run(game_seed)
	bot = _new_bot()
	_play_prefix(core, bot, 15.0)
	var da: String = String(core.digest())
	core.start_run(game_seed)
	bot = _new_bot()
	_play_prefix(core, bot, 15.0)
	var db: String = String(core.digest())
	ck("FLOW", "same seed + same pilot inputs -> identical 15s digest (length 64)", da.length() == 64 and da == db, "%s vs %s" % [da.substr(0, 12), db.substr(0, 12)])
	core.start_run(game_seed)
	bot = _new_bot()
	_play_prefix(core, bot, 15.0)
	var dc: String = String(core.digest())
	ck("FLOW", "start_run after victory replays the identical 15s prefix", da == dc)

	# idle defeat + restart
	core.start_run(game_seed)
	guard = 0
	while String(core.state) == "combat" and guard < 60 * 90:
		core.step(DT, {})
		guard += 1
	ck("FLOW", "a player who gives no input is defeated", String(core.state) == "defeat", "state=%s t=%.1f" % [String(core.state), float(core.run_time)])
	ck("FLOW", "idle defeat: zero kills, still wave 1, <65s, HP 0", int(core.kills) == 0 and int(core.wave) == 1 and float(core.run_time) < 65.0 and float(core.player.hp) <= 0.0, "t=%.1f" % float(core.run_time))
	notes["idle_defeat_time"] = snappedf(float(core.run_time), 0.01)
	core.start_run(game_seed)
	ck("FLOW", "start_run after defeat gives a clean run", String(core.state) == "combat" and int(core.wave) == 1 and float(core.player.hp) == 100.0 and int(core.score) == 0 and int(core.kills) == 0 and core.upgrades.is_empty())
	# snapshot/digest/take_events helpers
	var ds1: String = String(core.digest())
	ck("FLOW", "digest is stable and 64 hex chars", ds1.length() == 64 and ds1 == String(core.digest()))
	core.step(DT, {"aim": Vector2(700, 410), "fire": true})
	var evs = core.take_events()
	ck("FLOW", "take_events returns a non-empty array and drains the queue", evs.size() > 0 and core.events.is_empty())
	ck("FLOW", "goto_title returns to the title state", core.goto_title() == null and String(core.state) == "title")
	ck("FLOW", "wave_total() == 9, active_enemy_count() sane", int(core.wave_total()) == 9 and int(core.active_enemy_count()) >= 0)

	_finish()


# ---------------------------------------------------------------- helpers
func _uniq(arr: Array) -> Array:
	var d: Dictionary = {}
	for x in arr:
		d[String(x)] = true
	return d.keys()


func _all_valid_upgrades(core) -> bool:
	for o in core.upgrade_offer:
		if core.upgrade_info(String(o)).is_empty():
			return false
	return true


func _play_prefix(core, bot: Dictionary, secs: float) -> void:
	var n := int(round(secs / DT))
	for i in range(n):
		if String(core.state) == "combat":
			core.step(DT, _bot_think(core, bot, DT))
		elif String(core.state) == "upgrade":
			core.choose_upgrade(_bot_choose(core))
		else:
			break


# ---------------------------------------------------------------- independent pilot
func _new_bot() -> Dictionary:
	return {"time": 0.0, "last_switch": -10.0, "last_reload": -10.0, "strafe_sign": 1.0, "strafe_t": 0.0}


func _bot_choose(core) -> int:
	var best := 0
	var best_rank := 1.0e9
	var hp_frac: float = float(core.player.hp) / maxf(1.0, float(core.player.max_hp))
	for i in range(core.upgrade_offer.size()):
		var id = String(core.upgrade_offer[i])
		var rank := float(BOT_PRIORITY.find(id))
		if rank < 0.0:
			rank = 50.0
		if id == "reinforced_plating" and hp_frac < 0.62:
			rank = -5.0
		if id == "siphon_rime" and hp_frac < 0.55:
			rank = 1.5
		if id == "glass_cannon":
			rank = 100.0 if hp_frac < 0.8 else 40.0
		if rank < best_rank:
			best_rank = rank
			best = i
	return best


func _bot_target(core) -> Dictionary:
	var p = core.player
	var best: Dictionary = {}
	var best_score := 1.0e9
	for e in core.enemies:
		if e.dead or float(e.spawn_t) > 0.0:
			continue
		var d: float = e.pos.distance_to(p.pos)
		var s := d
		var k = String(e.kind)
		if k == "hoarfrost":
			s -= 50.0
		elif k == "drifter" and float(e.age) > 1.3:
			s -= 70.0
		elif k == "weaver":
			s -= 30.0
		if s < best_score:
			best_score = s
			best = e
	return best


func _bot_think(core, st: Dictionary, dt: float) -> Dictionary:
	st["time"] = float(st["time"]) + dt
	st["strafe_t"] = float(st["strafe_t"]) + dt
	if float(st["strafe_t"]) > 5.0:
		st["strafe_t"] = 0.0
		st["strafe_sign"] = -float(st["strafe_sign"])
	var time: float = float(st["time"])
	var strafe_sign: float = float(st["strafe_sign"])
	var p = core.player
	var inp := {"move": Vector2.ZERO, "aim": p.aim, "fire": false, "reload": false, "dash": false, "surge": false, "switch_to": -1}
	var target: Dictionary = _bot_target(core)
	if not target.is_empty():
		inp["aim"] = target.pos

	var move := Vector2.ZERO
	var nearest_d := 1.0e9
	var nearest_e: Dictionary = {}
	for e in core.enemies:
		if e.dead or float(e.spawn_t) > 0.0:
			continue
		var dv: Vector2 = p.pos - e.pos
		var l = maxf(dv.length(), 0.001)
		if l < nearest_d:
			nearest_d = l
			nearest_e = e
		var big := 360.0
		var k = String(e.kind)
		if k == "hoarfrost":
			big = 430.0
		elif k == "bulwark":
			big = 320.0
		if l < big:
			move += (dv / l) * pow(1.0 - l / big, 1.3) * 2.2

	for b in core.ebullets:
		var rel: Vector2 = p.pos - b.pos
		var v: Vector2 = b.vel
		var sp = v.length()
		if sp < 1.0:
			continue
		var dirv = v / sp
		var along = rel.dot(dirv)
		if along < -8.0 or along > sp * 0.55:
			continue
		var perp = rel - dirv * along
		var miss = perp.length()
		if miss < 42.0:
			var away = perp.normalized() if miss > 0.5 else dirv.orthogonal() * strafe_sign
			var w = (1.0 - miss / 42.0) * (1.0 - along / (sp * 0.55 + 1.0))
			move += away * w * 3.2

	for z in core.zones:
		if float(z.t) > 0.0 and z.pos.distance_to(p.pos) < float(z.r) + 14.0:
			var zo: Vector2 = p.pos - z.pos
			if zo.length() < 0.5:
				zo = Vector2.RIGHT
			move += zo.normalized() * 1.8

	if p.pos.x < 160.0:
		move.x += (160.0 - p.pos.x) / 60.0
	if p.pos.x > 1120.0:
		move.x -= (p.pos.x - 1120.0) / 60.0
	if p.pos.y < 130.0:
		move.y += (130.0 - p.pos.y) / 55.0
	if p.pos.y > 610.0:
		move.y -= (p.pos.y - 610.0) / 55.0

	if move.length() > 0.02:
		move = move.normalized().rotated(0.24 * strafe_sign)
		if move.length() > 1.0:
			move = move.normalized()
	else:
		var to_center: Vector2 = Vector2(640.0, 390.0) - p.pos
		if to_center.length() > 40.0:
			move = to_center.normalized() * 0.35
	if move.length() < 0.05 and not nearest_e.is_empty():
		move = (p.pos - nearest_e.pos).normalized() * 0.45
	inp["move"] = move

	# weapon choice (conservative: PULSE is the workhorse)
	var cur: int = int(core.current_weapon)
	var desire: int = cur
	var avail: Array = [int(core.weapons[0].mag), int(core.weapons[1].mag), int(core.weapons[2].mag)]
	var cur_empty = avail[cur] <= 0 and float(core.weapons[cur].reload_t) > 0.0
	if cur_empty:
		for alt in [0, 1, 2]:
			if avail[alt] > 0:
				desire = alt
				break
	elif not target.is_empty():
		var td: float = target.pos.distance_to(p.pos)
		var tk = String(target.kind)
		if cur == 0:
			if td < 150.0 and avail[1] > 0 and float(core.heat) < 55.0:
				desire = 1
			elif td > 440.0 and avail[2] > 0 and float(core.heat) < 45.0 and tk != "skitter":
				desire = 2
		elif cur == 1:
			if td >= 210.0 or avail[1] <= 0 or float(core.heat) > 80.0:
				desire = 0 if avail[0] > 0 else cur
		elif cur == 2:
			if td < 380.0 or avail[2] <= 0 or float(core.heat) > 80.0:
				desire = 0 if avail[0] > 0 else cur
	if desire != cur and float(core.switch_cd) <= 0.0 and time - float(st["last_switch"]) > 0.6:
		inp["switch_to"] = desire
		st["last_switch"] = time

	var wcur = core.weapons[cur]
	var mag_ok = int(wcur.mag) > 0 and float(wcur.reload_t) <= 0.0
	if int(wcur.mag) <= 0 and float(wcur.reload_t) <= 0.0:
		inp["reload"] = true
	if not target.is_empty() and mag_ok and float(core.heat) + float(wcur.heat) <= 99.2:
		inp["fire"] = true
	if mag_ok and int(wcur.mag) <= int(wcur.mag_size) / 3 and nearest_d > 330.0 and time - float(st["last_reload"]) > 0.7 and float(wcur.reload_t) <= 0.0:
		inp["reload"] = true
		st["last_reload"] = time

	var danger := false
	for b in core.ebullets:
		var rel2: Vector2 = p.pos - b.pos
		var v2: Vector2 = b.vel
		var sp2 = v2.length()
		if sp2 < 1.0:
			continue
		var dv2 = v2 / sp2
		var along2 = rel2.dot(dv2)
		if along2 < -4.0 or along2 > sp2 * 0.24:
			continue
		var perp2 = rel2 - dv2 * along2
		if perp2.length() < 24.0:
			danger = true
			break
	if not danger:
		for e in core.enemies:
			if e.dead or float(e.spawn_t) > 0.0:
				continue
			var k = String(e.kind)
			if k in ["skitter", "stalker", "bulwark", "hoarfrost"] and e.pos.distance_to(p.pos) < 52.0:
				danger = true
				break
	if danger and float(p.dash_cd) <= 0.0 and float(p.dash_t) <= 0.0 and move.length() > 0.2:
		inp["dash"] = true

	if float(core.energy) >= 100.0 and not target.is_empty() and nearest_d < 260.0:
		inp["surge"] = true

	return inp
