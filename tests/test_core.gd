extends SceneTree
## RIMEVIGIL (14978) - headless simulation tests.
## Run:  godot --headless --path reference --script "$PWD/tests/test_core.gd"
## Loads res://scripts/arena_core.gd directly (no rendering) and exercises the
## contract documented in PROBLEM.md section 4.

var passed: int = 0
var failed: int = 0
var fails: Array = []
var CoreScript = null
var AutoScript = null
const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func ok(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
		print("ok %d - %s" % [passed + failed, name])
	else:
		failed += 1
		fails.append(name)
		print("not ok %d - %s%s" % [passed + failed, name, (" [" + detail + "]") if detail != "" else ""])


func near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


func _steps(core, steps: int, inp: Dictionary = {}) -> void:
	for i in range(steps):
		core.step(DT, inp)


func _secs(core, secs: float, inp: Dictionary = {}) -> void:
	_steps(core, int(round(secs / DT)), inp)


func _secs_alive(core, secs: float, inp: Dictionary = {}) -> void:
	# keep the idle probe player topped up so long boss-pattern windows run
	for i in range(int(round(secs / DT))):
		core.player.hp = core.player.max_hp
		core.player.invuln_t = 0.0
		core.step(DT, inp)


func _run() -> void:
	CoreScript = load("res://scripts/arena_core.gd")
	AutoScript = load("res://scripts/autopilot.gd")
	ok(CoreScript != null, "arena_core.gd loads")
	ok(AutoScript != null, "autopilot.gd loads")
	var core = CoreScript.new()

	# ------------------------------------------------------------ A. boot/start
	ok(core.state == "title", "boot state is title")
	ok(core.VERSION == "1.0.0", "VERSION is 1.0.0")
	core.start_run(14978)
	ok(core.state == "combat" and core.wave == 1 and not core.sandbox, "start_run -> combat, wave 1, non-sandbox")
	ok(core.wave_name == "FIRST FROST", "wave 1 name FIRST FROST", core.wave_name)
	ok(core.player.hp == 100.0 and core.player.max_hp == 100.0, "player starts at 100/100 HP")
	ok(core.player.pos.is_equal_approx(Vector2(640, 410)), "player starts at (640,410)")
	ok(core.energy == 0.0 and core.heat == 0.0 and core.combo == 0 and core.score == 0 and core.kills == 0, "fresh run counters are zero")
	ok(core.weapons.size() == 3, "three weapons")
	ok(core.weapons[0].name == "PULSE CARBINE" and core.weapons[1].name == "SCATTER COIL" and core.weapons[2].name == "LANCE RAIL", "weapon names")
	ok(core.weapons[0].mag == 24 and core.weapons[1].mag == 6 and core.weapons[2].mag == 4, "magazine sizes 24/6/4")
	ok(core.upgrades.is_empty() and core.boss.is_empty(), "fresh run: no upgrades, no boss")
	core.step(DT, {})
	ok(core.enemies.size() >= 4, "first wave spawns enemies on first step", str(core.enemies.size()))
	ok(core.spawn_queue.size() > 0, "wave keeps a spawn queue")

	# ------------------------------------------------------------ B. movement
	core.debug_sandbox(14978)
	var x0: float = core.player.pos.x
	_secs(core, 0.5, {"move": Vector2(1, 0)})
	var dx: float = core.player.pos.x - x0
	ok(near(dx, 252.0 * 0.5, 14.0), "move right 0.5s covers ~126px", "dx=%.2f" % dx)
	core.debug_sandbox(14978)
	var diag_start: Vector2 = core.player.pos
	_secs(core, 0.5, {"move": Vector2(1, 1)})
	var diag_len: float = core.player.pos.distance_to(diag_start)
	ok(near(diag_len, dx, 2.0), "diagonal is normalised (not faster)", "diag len=%.2f vs %.2f" % [diag_len, dx])
	core.debug_sandbox(14978)
	_secs(core, 12.0, {"move": Vector2(-1, -1)})
	ok(core.player.pos.x >= CoreScript.ARENA.position.x + 14.0 and core.player.pos.y >= CoreScript.ARENA.position.y + 14.0, "player clamped inside arena", str(core.player.pos))
	ok(core.state == "combat" and core.player.hp > 0.0, "sandbox wall probe stays in combat")
	core.debug_sandbox(14978)
	_secs(core, 0.5, {"move": Vector2(0, 0)})
	ok(near(core.player.pos.x, 640.0, 0.01) and near(core.player.pos.y, 410.0, 0.01), "idle input does not move the player")

	# ------------------------------------------------------------ C. weapons
	core.debug_sandbox(14978)
	var dummy = core.debug_spawn("skitter", Vector2(1000, 410), false, 9999.0)
	core.step(DT, {"aim": Vector2(1000, 410), "fire": true})
	ok(core.pbullets.size() == 1 and core.weapons[0].mag == 23, "PULSE CARBINE fires one bullet, mag 24->23", "bullets=%d mag=%d" % [core.pbullets.size(), core.weapons[0].mag])
	ok(near(core.heat, 3.2, 0.01), "PULSE shot adds 3.2 heat", "heat=%.2f" % core.heat)
	ok(core.stats.shots == 1, "stats.shots increments")
	var shots_a: int = int(core.stats.shots)
	_secs_alive(core, 1.0, {"aim": Vector2(1000, 410), "fire": true})
	var shots_b: int = int(core.stats.shots) - shots_a
	ok(shots_b >= 7 and shots_b <= 9, "PULSE cadence ~8.3 shots/s", "shots in 1s=%d" % shots_b)
	# burn the magazine
	var burn_guard := 0
	while int(core.weapons[0].mag) > 0 and burn_guard < 600:
		core.player.hp = core.player.max_hp
		core.step(DT, {"aim": Vector2(1000, 410), "fire": true})
		burn_guard += 1
	ok(int(core.weapons[0].mag) == 0 and float(core.weapons[0].reload_t) > 0.0, "empty magazine triggers auto reload")
	_secs_alive(core, 1.25, {"aim": Vector2(1000, 410)})
	ok(int(core.weapons[0].mag) == 24, "reload restores 24 rounds after ~1.1s", "mag=%d" % int(core.weapons[0].mag))
	# manual reload
	core.debug_clear()
	dummy = core.debug_spawn("skitter", Vector2(1000, 410), false, 9999.0)
	core.debug_sandbox(14978)
	dummy = core.debug_spawn("skitter", Vector2(1000, 410), false, 9999.0)
	for i in range(3):
		core.step(DT, {"aim": Vector2(1000, 410), "fire": true})
	_secs_alive(core, 0.2, {"aim": Vector2(1000, 410)})
	var mag_before = int(core.weapons[0].mag)
	var rel_before = int(core.stats.reloads)
	core.step(DT, {"aim": Vector2(1000, 410), "reload": true})
	ok(float(core.weapons[0].reload_t) > 0.9 and int(core.stats.reloads) == rel_before + 1, "R starts a manual reload", "reload_t=%.2f" % float(core.weapons[0].reload_t))
	_secs_alive(core, 1.2, {"aim": Vector2(1000, 410)})
	ok(int(core.weapons[0].mag) == 24 and mag_before < 24, "manual reload fills the magazine", "mag=%d" % int(core.weapons[0].mag))
	# switching keeps per-weapon magazines
	core.debug_sandbox(14978)
	dummy = core.debug_spawn("skitter", Vector2(1000, 410), false, 9999.0)
	core.step(DT, {"aim": Vector2(1000, 410), "fire": true})
	_secs_alive(core, 0.2, {"aim": Vector2(1000, 410)})
	var pulse_mag = int(core.weapons[0].mag)
	core.step(DT, {"aim": Vector2(1000, 410), "switch_to": 1})
	ok(core.current_weapon == 1, "switch_to=1 selects SCATTER COIL")
	ok(int(core.weapons[0].mag) == pulse_mag and int(core.weapons[1].mag) == 6, "weapon magazines are kept separately")
	core.step(DT, {"aim": Vector2(1000, 410), "switch_to": 2})
	ok(core.current_weapon == 1, "switch is locked for 0.16s after switching (spam guard)")
	_secs_alive(core, 0.3, {"aim": Vector2(1000, 410)})
	core.step(DT, {"aim": Vector2(1000, 410), "switch_to": 2})
	ok(core.current_weapon == 2, "switch_to=2 selects LANCE RAIL once the lock ends")
	_secs_alive(core, 0.2, {"aim": Vector2(1000, 410)})
	core.step(DT, {"aim": Vector2(1000, 410), "fire": true})
	ok(core.pbullets.size() == 1 and int(core.weapons[2].mag) == 3, "LANCE fires one heavy round")
	core.debug_sandbox(14978)
	dummy = core.debug_spawn("skitter", Vector2(1000, 410), false, 9999.0)
	core.step(DT, {"aim": Vector2(1000, 410), "switch_to": 1})
	_secs_alive(core, 0.2, {"aim": Vector2(1000, 410)})
	core.step(DT, {"aim": Vector2(1000, 410), "fire": true})
	ok(core.pbullets.size() == 5, "SCATTER COIL fires 5 pellets", "pellets=%d" % core.pbullets.size())
	ok(near(core.heat, 17.0, 0.01), "SCATTER shot adds 17 heat")
	# LANCE pierces up to 3 enemies
	core.debug_sandbox(14978)
	var d1 = core.debug_spawn("skitter", Vector2(760, 410), false, 100.0)
	var d2 = core.debug_spawn("skitter", Vector2(860, 410), false, 100.0)
	core.step(DT, {"aim": Vector2(900, 410), "switch_to": 2})
	_secs_alive(core, 0.2, {"aim": Vector2(900, 410)})
	core.step(DT, {"aim": Vector2(900, 410), "fire": true})
	_secs_alive(core, 0.4, {"aim": Vector2(900, 410)})
	ok(near(float(core.enemies[0].hp), 54.0, 0.01) and near(float(core.enemies[1].hp), 54.0, 0.01), "LANCE pierces a second enemy for 46", str([core.enemies[0].hp, core.enemies[1].hp]))

	# ------------------------------------------------------------ D. heat
	# (start near the limit so the 24-round reload does not inject a cooling pause)
	core.debug_sandbox(14978)
	dummy = core.debug_spawn("skitter", Vector2(1200, 410), false, 9999.0)
	core.heat = 90.0
	var guard = 0
	while not core.overheated and guard < 120:
		core.player.hp = core.player.max_hp
		core.step(DT, {"aim": Vector2(1200, 410), "fire": true})
		guard += 1
	ok(core.overheated, "sustained PULSE fire triggers OVERHEAT")
	ok(int(core.stats.shots) == 4, "from heat 90, shots 91->102.8: overheat lands on the 4th shot", "shots=%d" % int(core.stats.shots))
	ok(core.heat > 99.0 and core.heat <= 100.0 and near(float(core.overheat_t), 2.0 - DT, 0.01), "overheat pins heat at ~100 and starts the 2.0s lock", "heat=%.2f overheat_t=%.3f" % [core.heat, float(core.overheat_t)])
	var mag_locked = int(core.weapons[0].mag)
	_secs_alive(core, 0.8, {"aim": Vector2(1200, 410), "fire": true})
	ok(int(core.weapons[0].mag) == mag_locked, "cannot fire during the overheat lock", "mag %d -> %d" % [mag_locked, int(core.weapons[0].mag)])
	_secs_alive(core, 1.35, {"aim": Vector2(1200, 410)})
	ok(not core.overheated and core.heat == 0.0 and float(core.overheat_t) == 0.0, "lock ends after ~2.0s with heat back to 0")
	core.step(DT, {"aim": Vector2(1200, 410), "fire": true})
	ok(int(core.weapons[0].mag) < mag_locked, "firing works again after venting")
	# holding fire from a cold start: 24-round magazine reloads and cools, overheat lands on shot 38
	core.debug_sandbox(14978)
	dummy = core.debug_spawn("skitter", Vector2(1200, 410), false, 9999.0)
	var cold_guard = 0
	while not core.overheated and cold_guard < 600:
		core.player.hp = core.player.max_hp
		core.step(DT, {"aim": Vector2(1200, 410), "fire": true})
		cold_guard += 1
	ok(core.overheated and int(core.stats.shots) == 38, "cold-start full-auto PULSE overheats on shot 38 (24 in mag + reload cooling + 14)", "shots=%d" % int(core.stats.shots))
	# passive cooling
	core.debug_sandbox(14978)
	dummy = core.debug_spawn("skitter", Vector2(1200, 410), false, 9999.0)
	_secs_alive(core, 1.0, {"aim": Vector2(1200, 410), "fire": true})
	var heat_peak: float = core.heat
	_secs_alive(core, 1.6, {"aim": Vector2(1200, 410)})
	ok(heat_peak > 20.0 and core.heat < heat_peak - 20.0, "heat cools ~24/s after the 0.3s delay", "%.1f -> %.1f" % [heat_peak, core.heat])
	ok(core.heat >= 0.0, "heat never goes negative")

	# ------------------------------------------------------------ E. dash / i-frames
	core.debug_sandbox(14978)
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 50.0, "t": 1.0})
	core.step(DT, {})
	ok(near(core.player.hp, 50.0, 0.01), "enemy bullet injected at the player deals its damage", "hp=%.1f" % core.player.hp)
	ok(float(core.player.invuln_t) > 0.4, "hit grants ~0.5s of invulnerability")
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 50.0, "t": 1.0})
	core.step(DT, {})
	ok(near(core.player.hp, 50.0, 0.01), "a second bullet during i-frames is ignored")
	core.ebullets.clear()
	_steps(core, 36, {})
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 10.0, "t": 1.0})
	core.step(DT, {})
	ok(near(core.player.hp, 40.0, 0.01), "damage applies again after i-frames expire", "hp=%.1f" % core.player.hp)
	# dash motion + i-frame
	core.debug_sandbox(14978)
	core.player.hp = 100.0
	var px0: float = core.player.pos.x
	core.step(DT, {"move": Vector2(1, 0), "dash": true})
	ok(float(core.player.dash_t) > 0.10, "dash starts (dash_t>0)")
	ok(core.player.pos.x - px0 > 14.0, "dash moves faster than walking", "dx=%.1f" % (core.player.pos.x - px0))
	core.ebullets.append({"pos": core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 50.0, "t": 1.0})
	core.step(DT, {})
	ok(near(core.player.hp, 100.0, 0.01), "dash i-frames ignore a point-blank bullet")
	_secs_alive(core, 0.22, {})
	core.step(DT, {"dash": true})
	ok(float(core.player.dash_t) <= 0.0 and float(core.player.dash_cd) > 0.7, "dash cooldown prevents immediate re-dash", "cd=%.2f" % float(core.player.dash_cd))
	_secs_alive(core, 1.0, {})
	core.step(DT, {"move": Vector2(1, 0), "dash": true})
	ok(float(core.player.dash_t) > 0.05, "dash is available again after ~1.25s")
	ok(float(core.player.dash_cd) > 1.0 and float(core.player.dash_cd) <= 1.25, "dash cooldown starts at 1.25s", "cd=%.2f" % float(core.player.dash_cd))

	# ------------------------------------------------------------ F. surge / flare
	core.debug_sandbox(14978)
	var near_d = core.debug_spawn("skitter", core.player.pos + Vector2(100, 0), false, 200.0)
	var far_d = core.debug_spawn("skitter", core.player.pos + Vector2(260, 0), false, 200.0)
	core.ebullets.append({"pos": core.player.pos + Vector2(60, 0), "vel": Vector2.ZERO, "r": 6.0, "dmg": 5.0, "t": 2.0})
	core.ebullets.append({"pos": core.player.pos + Vector2(400, 0), "vel": Vector2.ZERO, "r": 6.0, "dmg": 5.0, "t": 2.0})
	core.energy = 100.0
	core.heat = 80.0
	core.step(DT, {"surge": true})
	ok(core.energy == 0.0 and int(core.stats.surges) == 1, "surge spends 100 entropy")
	ok(near(float(core.enemies[0].hp), 130.0, 0.01), "surge deals 70 damage inside 200px", "hp=%.1f" % float(core.enemies[0].hp))
	ok(near(float(core.enemies[1].hp), 200.0, 0.01), "surge does not reach a dummy 260px away")
	ok(core.ebullets.size() == 1 and core.ebullets[0].pos.x > core.player.pos.x + 300.0, "surge clears enemy bullets within 260px only", "bullets=%d" % core.ebullets.size())
	ok(float(core.flare_t) > 3.9 and float(core.flare_t) <= 4.01, "surge grants a 4.0s FLARE", "flare=%.2f" % core.flare_t)
	ok(core.heat == 0.0 and not core.overheated, "surge vents all heat")
	# flare boosts damage and fire rate
	core.debug_clear()
	var fd_pos: Vector2 = core.player.pos + Vector2(140, 0)
	core.debug_spawn("skitter", fd_pos, false, 500.0)
	core.step(DT, {"aim": fd_pos, "fire": true})
	ok(near(float(core.weapons[0].fire_cd), 0.12 * 0.8 - DT, 0.0005), "FLARE shortens fire cooldown by 20%", "cd=%.4f" % float(core.weapons[0].fire_cd))
	for i in range(30):
		core.step(DT, {"aim": fd_pos})
		if int(core.stats.hits) > 0:
			break
	ok(near(500.0 - float(core.enemies[0].hp), 13.5, 0.01), "FLARE raises PULSE damage 9 -> 13.5", "loss=%.2f" % (500.0 - float(core.enemies[0].hp)))
	# energy from hits
	core.debug_sandbox(14978)
	var fd_pos2: Vector2 = core.player.pos + Vector2(120, 0)
	core.debug_spawn("skitter", fd_pos2, false, 500.0)
	for i in range(30):
		core.step(DT, {"aim": fd_pos2, "fire": true})
		if int(core.stats.hits) > 0:
			break
	ok(near(core.energy, 1.6, 0.05), "PULSE hit grants 1.6 entropy", "energy=%.2f" % core.energy)

	# ------------------------------------------------------------ G. combo / score
	core.debug_sandbox(14978)
	var k1 = core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	_secs_alive(core, 0.3, {"aim": Vector2(730, 410)})
	ok(core.kills == 1 and core.combo == 1, "first kill raises combo to 1")
	ok(core.score == 11, "first skitter kill scores round(10*1.1)=11", "score=%d" % core.score)
	ok(near(core.combo_t, 3.0, 0.25), "combo window is 3.0s", "combo_t=%.2f" % core.combo_t)
	ok(core.energy > 5.0, "kill adds 4 entropy on top of hit energy", "energy=%.2f" % core.energy)
	var k2 = core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	_secs_alive(core, 0.5, {"aim": Vector2(730, 410), "fire": true})
	ok(core.kills == 2 and core.combo == 2 and core.score == 23, "second kill: combo 2, +12 score -> 23", "score=%d combo=%d kills=%d" % [core.score, core.combo, core.kills])
	ok(core.best_combo == 2, "best_combo tracks the peak")
	_secs_alive(core, 3.2, {})
	ok(core.combo == 0 and core.combo_t == 0.0, "combo resets after 3.0s without a kill")
	core.debug_sandbox(14978)
	var ka = core.debug_spawn("archer", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	_secs_alive(core, 0.3, {"aim": Vector2(730, 410)})
	ok(core.score == 17, "first archer kill scores round(15*1.1)=17", "score=%d" % core.score)

	# ------------------------------------------------------------ H. upgrades
	var U = CoreScript.UPGRADES
	ok(U.size() == 13, "13 upgrade definitions", str(U.size()))
	core.debug_sandbox(14978)
	ok(core.apply_upgrade("reinforced_plating") and near(core.player.max_hp, 125.0, 0.01) and near(core.player.hp, 125.0, 0.01), "reinforced_plating: +25 max HP and heals 25")
	core.debug_sandbox(14978)
	core.apply_upgrade("overclocked_chamber")
	ok(near(float(core.weapons[0].dmg), 9.0 * 1.16, 0.001), "overclocked_chamber: damage +16%", "dmg=%.3f" % float(core.weapons[0].dmg))
	core.apply_upgrade("overclocked_chamber")
	ok(near(float(core.weapons[0].dmg), 9.0 * 1.16 * 1.16, 0.001), "upgrades stack (2 stacks)")
	ok(not core.apply_upgrade("overclocked_chamber"), "third stack of the same upgrade is refused")
	ok(not core.apply_upgrade("no_such_upgrade"), "unknown upgrade id is refused")
	core.debug_sandbox(14978)
	core.apply_upgrade("cryo_lattice")
	ok(near(float(core.weapons[0].heat), 3.2 * 0.8, 0.001) and near(float(core.weapons[1].heat), 17.0 * 0.8, 0.001), "cryo_lattice: heat per shot -20%")
	core.debug_sandbox(14978)
	core.apply_upgrade("quickhands")
	ok(near(float(core.weapons[0].reload), 1.1 * 0.76, 0.001) and near(float(core.weapons[2].reload), 1.9 * 0.76, 0.001), "quickhands: reload time -24%")
	core.debug_sandbox(14978)
	core.apply_upgrade("servo_kick")
	ok(near(float(core.player.speed), 252.0 * 1.12, 0.01), "servo_kick: move speed +12%")
	core.debug_sandbox(14978)
	core.apply_upgrade("phase_coil")
	core.step(DT, {"move": Vector2(1, 0), "dash": true})
	ok(near(float(core.player.dash_cd), 1.25 * 0.78, 0.001), "phase_coil: dash cooldown -22%", "cd=%.3f" % float(core.player.dash_cd))
	core.debug_sandbox(14978)
	core.apply_upgrade("ember_well")
	var ew_pos: Vector2 = core.player.pos + Vector2(120, 0)
	core.debug_spawn("skitter", ew_pos, false, 500.0)
	for i in range(30):
		core.step(DT, {"aim": ew_pos, "fire": true})
		if int(core.stats.hits) > 0:
			break
	ok(near(core.energy, 1.6 * 1.35, 0.03), "ember_well: energy gain +35%", "energy=%.3f" % core.energy)
	core.debug_sandbox(14978)
	core.apply_upgrade("flare_core")
	var f1 = core.debug_spawn("skitter", core.player.pos + Vector2(235, 0), false, 200.0)
	core.energy = 100.0
	core.step(DT, {"surge": true})
	ok(near(200.0 - float(core.enemies[0].hp), 87.5, 0.01) and near(float(core.flare_t), 5.0, 0.02), "flare_core: surge radius/damage +25%, flare 5.0s", "hp=%.1f flare=%.2f" % [float(core.enemies[0].hp), core.flare_t])
	core.debug_sandbox(14978)
	core.apply_upgrade("glass_cannon")
	ok(near(float(core.weapons[0].dmg), 9.0 * 1.4, 0.001) and near(float(core.player.max_hp), 80.0, 0.01) and near(float(core.player.hp), 80.0, 0.01), "glass_cannon: damage +40%, max HP 100->80")
	core.debug_sandbox(14978)
	core.apply_upgrade("combo_engine")
	k1 = core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	_secs_alive(core, 0.2, {"aim": Vector2(730, 410)})
	ok(near(core.combo_t, 3.8, 0.3), "combo_engine: combo window 3.0 -> 3.8s", "combo_t=%.2f" % core.combo_t)
	core.debug_sandbox(14978)
	core.apply_upgrade("rail_affinity")
	ok(near(float(core.weapons[2].dmg), 46.0 * 1.3, 0.001) and near(float(core.weapons[0].dmg), 9.0, 0.001), "rail_affinity: LANCE only +30%")
	core.debug_sandbox(14978)
	core.apply_upgrade("scatter_affinity")
	ok(int(core.weapons[1].pellets) == 7, "scatter_affinity: pellets 5 -> 7")
	core.debug_sandbox(14978)
	core.apply_upgrade("siphon_rime")
	core.player.hp = 50.0
	k1 = core.debug_spawn("skitter", core.player.pos + Vector2(90, 0), false, 5.0)
	core.step(DT, {"aim": Vector2(730, 410), "fire": true})
	for i in range(18):
		core.step(DT, {"aim": Vector2(730, 410)})
	ok(near(core.player.hp, 51.5, 0.01), "siphon_rime: each kill restores 1.5 HP", "hp=%.2f" % core.player.hp)

	# ------------------------------------------------------------ I. enemy archetypes
	# skitter: closes distance, then touches
	core.debug_sandbox(14978)
	var sid = core.debug_spawn("skitter", core.player.pos + Vector2(300, 0), true)
	var sk_dist0: float = core.enemies[0].pos.distance_to(core.player.pos)
	_secs_alive(core, 1.2, {})
	ok(core.enemies[0].pos.distance_to(core.player.pos) < sk_dist0 - 70.0, "skitter closes distance fast", "%.0f -> %.0f" % [sk_dist0, core.enemies[0].pos.distance_to(core.player.pos)])
	_secs_alive(core, 3.2, {})
	ok(core.player.hp < 100.0 or core.stats.damage_taken > 0.0, "skitter melee touch damages the player", "hp=%.1f" % core.player.hp)
	# archer: keeps range, telegraphs 0.4s, fires an aimed bolt
	core.debug_sandbox(14978)
	var aid = core.debug_spawn("archer", core.player.pos + Vector2(170, 0), true)
	_secs_alive(core, 1.6, {})
	var arc_dist: float = core.enemies[0].pos.distance_to(core.player.pos)
	ok(arc_dist > 235.0, "archer backs off from close range", "dist=%.0f" % arc_dist)
	var aimed_ok := false
	var prev_es = 0
	for i in range(240):
		core.player.hp = 100.0
		core.step(DT, {})
		if int(core.stats.enemy_shots) > prev_es:
			for b in core.ebullets:
				var to_p: Vector2 = core.player.pos - b.pos
				if b.vel.length() > 1.0 and to_p.length() > 1.0 and b.vel.normalized().dot(to_p.normalized()) > 0.94:
					aimed_ok = true
			prev_es = int(core.stats.enemy_shots)
		if aimed_ok:
			break
	ok(int(core.stats.enemy_shots) >= 1, "archer fires after its wind-up")
	ok(aimed_ok, "archer bolt is aimed at the player")
	# bulwark: slow and telegraphs a 10-bolt radial slam
	core.debug_sandbox(14978)
	core.debug_spawn("bulwark", core.player.pos + Vector2(420, 0), true)
	_secs_alive(core, 2.0, {})
	ok(core.enemies[0].pos.distance_to(core.player.pos) > 300.0, "bulwark advances slowly (<=~110px in 2s)", "dist=%.0f" % core.enemies[0].pos.distance_to(core.player.pos))
	core.debug_sandbox(14978)
	core.debug_spawn("bulwark", core.player.pos + Vector2(110, 0), true)
	_secs_alive(core, 2.0, {})
	ok(int(core.stats.enemy_shots) >= 10, "bulwark slam emits a 10-bullet ring", "shots=%d" % int(core.stats.enemy_shots))
	var dirs: Dictionary = {}
	for b in core.ebullets:
		if b.vel.length() > 1.0:
			dirs[snappedf(b.vel.angle(), 0.05)] = true
	ok(dirs.size() >= 8, "bulwark ring bullets fan out in distinct directions", "dirs=%d" % dirs.size())
	# weaver: frost zone at the player's position that slows movement
	core.debug_sandbox(14978)
	core.debug_spawn("weaver", core.player.pos + Vector2(255, 0), true)
	_secs_alive(core, 1.6, {})
	ok(core.zones.size() >= 1 and core.zones[0].pos.distance_to(core.player.pos) < 130.0, "weaver drops a frost zone at the player", "zones=%d" % core.zones.size())
	var wx: float = core.player.pos.x
	_secs_alive(core, 0.3, {"move": Vector2(1, 0)})
	var moved: float = core.player.pos.x - wx
	ok(moved > 15.0 and moved < 252.0 * 0.3 * 0.8, "frost zone slows the player (speed x0.55)", "moved=%.1f in 0.3s" % moved)
	ok(int(core.stats.enemy_shots) >= 3, "weaver fires its 3-bolt fan", "shots=%d" % int(core.stats.enemy_shots))
	# drifter: fuse explosion (not a kill), and killing it early cancels the explosion
	core.debug_sandbox(14978)
	core.debug_spawn("drifter", core.player.pos + Vector2(250, 0), true)
	_secs_alive(core, 3.2, {})
	ok(core.enemies.is_empty() and int(core.kills) == 0 and int(core.stats.enemy_shots) >= 10, "drifter self-destructs into a 10-bolt ring (no kill score)", "enemies=%d kills=%d shots=%d" % [core.enemies.size(), int(core.kills), int(core.stats.enemy_shots)])
	core.debug_sandbox(14978)
	core.debug_spawn("drifter", core.player.pos + Vector2(100, 0), false, 20.0)
	_secs_alive(core, 0.6, {"aim": core.player.pos + Vector2(100, 0), "fire": true})
	ok(core.kills == 1 and int(core.stats.enemy_shots) == 0, "killing a drifter before its fuse cancels the explosion")
	# stalker: teleports, then lunges
	core.debug_sandbox(14978)
	core.debug_spawn("stalker", core.player.pos + Vector2(300, 0), true)
	var max_jump := 0.0
	var prev_pos: Vector2 = core.enemies[0].pos
	var teleported := false
	var lunged := false
	for i in range(240):
		core.player.hp = 100.0
		core.step(DT, {})
		if core.enemies.is_empty():
			break
		var pnow: Vector2 = core.enemies[0].pos
		var jmp: float = pnow.distance_to(prev_pos)
		max_jump = maxf(max_jump, jmp)
		if jmp > 45.0:
			teleported = true
		if jmp > 6.0 and jmp <= 45.0:
			lunged = true
		prev_pos = pnow
	ok(teleported, "stalker teleports (single-step jump >45px)", "max_jump=%.1f" % max_jump)
	ok(lunged, "stalker lunges (fast straight-line burst)")
	ok(int(core.stats.enemy_shots) == 0, "stalker is melee-only")
	# six regular archetypes + boss exist with distinct data
	var kinds := ["skitter", "archer", "bulwark", "weaver", "drifter", "stalker"]
	var all_present := true
	for knd in kinds:
		if not CoreScript.ENEMY_BASE.has(knd):
			all_present = false
	ok(all_present and CoreScript.ENEMY_BASE.has("hoarfrost"), "6 frostborn archetypes + hoarfrost are defined")

	# ------------------------------------------------------------ J. boss
	core.debug_sandbox(14978)
	var bid = core.debug_spawn("hoarfrost", Vector2(640, 240), true)
	ok(bid > 0 and not core.boss.is_empty() and int(core.boss.phase) == 1, "hoarfrost spawns as wave/phase-1 boss")
	ok(near(float(core.boss.hp), 2500.0, 0.01) and near(float(core.boss.max_hp), 2500.0, 0.01), "boss HP is 2500", str(core.boss.hp))
	_secs_alive(core, 4.0, {})
	ok(int(core.stats.enemy_shots) >= 5, "boss phase 1 fires its aimed fan", "shots=%d" % int(core.stats.enemy_shots))
	_secs_alive(core, 8.0, {})
	ok(core.enemies.size() >= 3, "boss phase 1 summons skitter adds", "enemies=%d" % core.enemies.size())
	# phase 2 trigger
	core.debug_sandbox(14978)
	core.debug_spawn("hoarfrost", Vector2(640, 240), true)
	core.boss.hp = float(core.boss.max_hp) * 0.65
	core.step(DT, {})
	ok(int(core.boss.phase) == 2 and float(core.boss.shift_inv) > 0.8 and int(core.stats.boss_phases) == 1, "boss enters phase 2 at <=66% HP with a 0.95s shift shield")
	ok(core.ebullets.size() >= 14, "phase shift emits a radial ring", "ebullets=%d" % core.ebullets.size())
	_secs_alive(core, 1.2, {})
	var s2_a: int = int(core.stats.enemy_shots)
	_secs_alive(core, 2.0, {})
	var s2: int = int(core.stats.enemy_shots) - s2_a
	ok(s2 > 22, "phase 2 sustains its double spiral + ring barrage", "2s shots=%d" % s2)
	core.boss.hp = float(core.boss.max_hp) * 0.32
	core.step(DT, {})
	ok(int(core.boss.phase) == 3 and int(core.stats.boss_phases) == 2 and float(core.boss.shift_inv) > 0.8, "boss enters phase 3 at <=33% HP")
	ok(core.ebullets.size() >= 20, "phase 3 shift emits a 20-bolt ring", "ebullets=%d" % core.ebullets.size())
	_secs_alive(core, 1.2, {})
	var s3_a: int = int(core.stats.enemy_shots)
	_secs_alive(core, 2.0, {})
	var s3: int = int(core.stats.enemy_shots) - s3_a
	ok(s3 > s2, "phase 3 fires faster than phase 2", "p2=%d p3=%d per 2s" % [s2, s3])
	ok(s3 > 50, "phase 3 barrage volume (>25 bolts/s)", "p3=%d per 2s" % s3)
	# killing the boss ends the run in VICTORY (not in sandbox)
	core.start_run(14978)
	core.enemies.clear()
	core.spawn_queue.clear()
	core.debug_spawn("hoarfrost", core.player.pos + Vector2(120, 0), true, 1.0)
	ok(not core.boss.is_empty(), "boss registered for the victory probe")
	_secs_alive(core, 0.6, {"aim": core.boss.pos if not core.boss.is_empty() else core.player.pos + Vector2(120, 0), "fire": true})
	ok(core.state == "victory", "killing the boss switches the run to victory", "state=%s hp=%.1f" % [core.state, core.player.hp])
	ok(core.compute_grade() != "-", "victory exposes a letter grade", core.compute_grade())
	ok(int(core.stats.kills_by_kind.get("hoarfrost", 0)) == 1, "boss kill recorded in stats")
	var vic = core.result_summary()
	ok(vic.state == "victory" and vic.score > 1000 and int(vic.wave) == 1, "victory result summary is populated")
	core.start_run(14978)
	ok(core.state == "combat" and core.wave == 1 and core.player.hp == 100.0 and core.score == 0 and core.kills == 0 and core.upgrades.is_empty(), "start_run after victory resets the run")
	# sandbox: boss death does not end the run
	core.debug_sandbox(14978)
	core.debug_spawn("hoarfrost", core.player.pos + Vector2(120, 0), true, 1.0)
	_secs_alive(core, 0.6, {"aim": core.player.pos + Vector2(120, 0), "fire": true})
	ok(core.state == "combat" and core.kills == 1, "sandbox boss kill stays in sandbox combat")

	# ------------------------------------------------------------ K. waves / upgrades / full run
	var bot = AutoScript.new()
	core.start_run(14978)
	bot.reset()
	var steps := 0
	while core.state == "combat" and steps < 60 * 90:
		var inp = bot.think(core, DT)
		core.step(DT, inp)
		steps += 1
	ok(core.state == "upgrade" and core.wave == 1, "autopilot clears wave 1 -> upgrade state", "state=%s wave=%d steps=%d" % [core.state, core.wave, steps])
	ok(core.upgrade_offer.size() == 3, "upgrade screen offers 3 cards")
	var uniq: Dictionary = {}
	for o in core.upgrade_offer:
		uniq[o] = true
	ok(uniq.size() == 3, "offered cards are distinct")
	var all_valid := true
	for o in core.upgrade_offer:
		if core.upgrade_info(String(o)).is_empty():
			all_valid = false
	ok(all_valid, "offered cards are valid upgrade ids")
	ok(int(core.stats.wave_clears) == 1 and core.score >= 100, "wave clear grants stats + bonus score", "score=%d" % core.score)
	var chosen = bot.choose_offer(core)
	ok(chosen >= 0 and chosen < 3, "bot picks a valid card index", str(chosen))
	var chosen_id = String(core.upgrade_offer[chosen])
	ok(core.choose_upgrade(chosen), "choose_upgrade succeeds")
	ok(core.state == "combat" and core.wave == 2 and core.upgrade_offer.is_empty(), "after choosing: combat, wave 2, offer cleared")
	ok(core.upgrades.has(chosen_id) and int(core.upgrade_counts.get(chosen_id, 0)) == 1 and core.upgrades.size() == 1, "chosen upgrade recorded")
	ok(not core.choose_upgrade(0), "choose_upgrade refused outside the upgrade state")
	# full run to victory with the deterministic autopilot
	var total_steps := steps
	var guard2 := 0
	while core.state == "combat" and guard2 < 60 * 700:
		var inp2 = bot.think(core, DT)
		core.step(DT, inp2)
		guard2 += 1
		total_steps += 1
	while core.state == "upgrade" and guard2 < 60 * 760:
		var ix = bot.choose_offer(core)
		core.choose_upgrade(ix)
		var g3 := 0
		while core.state == "combat" and g3 < 60 * 700:
			var inp3 = bot.think(core, DT)
			core.step(DT, inp3)
			g3 += 1
			guard2 += 1
			total_steps += 1
	ok(core.state == "victory", "autopilot plays the full run to VICTORY", "state=%s wave=%d hp=%.1f t=%.1f" % [core.state, core.wave, core.player.hp, core.run_time])
	ok(core.wave == 9, "victory happens on wave 9", str(core.wave))
	ok(int(core.stats.kills_by_kind.get("hoarfrost", 0)) == 1, "the Hoarfrost died in the full run")
	ok(int(core.stats.wave_clears) == 8 and core.upgrades.size() == 8, "8 wave clears -> 8 upgrades taken", "clears=%d upgrades=%d" % [int(core.stats.wave_clears), core.upgrades.size()])
	ok(int(core.stats.boss_phases) == 2, "both boss phase shifts happened in the full run", str(core.stats.boss_phases))
	ok(core.player.hp > 0.0 and core.score > 0 and core.kills > 50, "full-run summary has HP, score and kills", "hp=%.1f score=%d kills=%d" % [core.player.hp, core.score, core.kills])
	ok(core.compute_grade() != "-" and String(core.result_summary().grade) == core.compute_grade(), "full-run grade matches result summary", core.compute_grade())
	print("FULL_RUN %s" % JSON.stringify(core.result_summary()))
	print("FULL_RUN_DIGEST %s" % core.digest())
	# determinism: identical 20s prefix on a fresh run gives the identical digest
	core.start_run(14978)
	bot.reset()
	var d_a := ""
	for i in range(60 * 20):
		core.step(DT, bot.think(core, DT))
		if core.state == "upgrade":
			core.choose_upgrade(bot.choose_offer(core))
	d_a = core.digest()
	core.start_run(14978)
	bot.reset()
	for i in range(60 * 20):
		core.step(DT, bot.think(core, DT))
		if core.state == "upgrade":
			core.choose_upgrade(bot.choose_offer(core))
	var d_b: String = core.digest()
	ok(d_a == d_b and d_a.length() == 64, "same seed + same inputs => identical 20s digest", "%s vs %s" % [d_a.substr(0, 10), d_b.substr(0, 10)])
	# restart after the full run replays the same prefix
	core.start_run(14978)
	bot.reset()
	for i in range(60 * 20):
		core.step(DT, bot.think(core, DT))
		if core.state == "upgrade":
			core.choose_upgrade(bot.choose_offer(core))
	ok(core.digest() == d_a, "start_run after victory resets the RNG and replays identically")
	# idle defeat path
	core.start_run(14978)
	var idle_steps := 0
	while core.state == "combat" and idle_steps < 60 * 90:
		core.step(DT, {})
		idle_steps += 1
	ok(core.state == "defeat", "idle player (no input) is defeated", "state=%s t=%.1f" % [core.state, core.run_time])
	ok(core.kills == 0 and core.wave == 1 and core.run_time < 65.0, "idle defeat: no kills, still wave 1, under 65s", "t=%.1f" % core.run_time)
	ok(core.player.hp <= 0.0, "defeat leaves HP at 0")
	core.start_run(14978)
	ok(core.state == "combat" and core.player.hp == 100.0 and core.kills == 0 and core.score == 0 and core.upgrades.is_empty(), "start_run after defeat resets HP/kills/score/upgrades")
	# snapshot / digest / events helpers
	var snap = core.snapshot()
	ok(snap.has("state") and snap.has("wave") and snap.has("kills") and snap.has("enemies") and snap.has("hp"), "snapshot exposes the public summary keys")
	ok(core.digest() == core.digest() and core.digest().length() == 64, "digest is a stable 64-hex string")
	core.start_run(14978)
	core.step(DT, {})
	core.step(DT, {"aim": Vector2(700, 410), "fire": true})
	var evs = core.take_events()
	ok(evs.size() > 0 and core.events.is_empty(), "take_events drains the event queue")
	ok(core.result_summary().has("grade") and core.result_summary().has("stats"), "result_summary has grade and stats")
	ok(core.goto_title() == null and core.state == "title", "goto_title returns to title")

	print("# pass %d / # fail %d" % [passed, failed])
	if failed > 0:
		print("FAILED: %s" % str(fails))
	print("CORE_TESTS_DONE passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)
