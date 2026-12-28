extends SceneTree
## RIMEVIGIL (14978) - headless scene / real-input-flow tests.
## Instantiates the real main.tscn and feeds the same InputEvent objects that
## the OS keyboard/mouse would deliver through _input(). The scene's own
## _process() is driven manually with a fixed 1/60 delta so the test is
## deterministic and does not depend on wall-clock frame pacing.
## Run:  godot --headless --path reference --script "$PWD/tests/test_scene.gd"

var passed: int = 0
var failed: int = 0
var scene = null
var DT := 1.0 / 60.0


func check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
		print("ok %d - %s" % [passed + failed, name])
	else:
		failed += 1
		print("not ok %d - %s%s" % [passed + failed, name, (" [" + detail + "]") if detail != "" else ""])


func _key(code: int, pressed: bool) -> InputEventKey:
	var ev = InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	return ev


func _move(pos: Vector2) -> InputEventMouseMotion:
	var ev = InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	return ev


func _click(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = pressed
	return ev


func _press(code: int) -> void:
	scene._input(_key(code, true))


func _release(code: int) -> void:
	scene._input(_key(code, false))


func _tap(code: int) -> void:
	_press(code)
	_release(code)


func _tick(n: int = 1) -> void:
	for i in range(n):
		scene._process(DT)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed = load("res://main.tscn")
	check(packed != null, "main.tscn loads")
	scene = packed.instantiate()
	root.add_child(scene)
	scene.set_process(false)
	await process_frame
	check(scene.core != null, "scene creates a simulation core")
	check(scene.core.state == "title", "scene boots on the title screen")
	check(scene.autopilot_off_by_default(), "auto pilot is OFF by default")
	check(scene.audio.size() >= 16, "16 original WAV streams loaded at boot", str(scene.audio.size()))
	check(scene.audio.has("music_hearth") and scene.audio.has("sfx_surge"), "music + surge streams present")

	# ---- title: ENTER starts a real run through _input
	_tap(KEY_ENTER)
	check(scene.core.state == "combat" and scene.core.wave == 1, "ENTER on title starts a run (state combat, wave 1)")
	check(scene.core.player.hp == 100.0 and scene.core.score == 0, "new run starts with 100 HP / 0 score")
	_tick(3)
	check(scene.core.enemies.size() >= 4, "scene _process steps the core and wave 1 spawns enemies")

	# ---- WASD via real key events
	var px0: float = scene.core.player.pos.x
	_press(KEY_D)
	_tick(20)
	_release(KEY_D)
	var dx: float = scene.core.player.pos.x - px0
	check(dx > 60.0, "holding D moves the player right through _input/_process", "dx=%.1f" % dx)
	_tick(3)

	# ---- mouse motion aims, left button fires
	scene._input(_move(Vector2(900, 300)))
	check(scene.mouse_world.is_equal_approx(Vector2(900, 300)), "mouse motion updates the aim point")
	scene._input(_click(Vector2(900, 300), true))
	check(scene.mouse_down, "left mouse button press sets fire=held")
	var shots0: int = int(scene.core.stats.shots)
	_tick(20)
	check(int(scene.core.stats.shots) > shots0, "holding LMB fires PULSE rounds", "shots=%d" % int(scene.core.stats.shots))
	check(scene.core.pbullets.size() > 0 or int(scene.core.stats.hits) > 0, "bullets exist / hit after firing")
	scene._input(_click(Vector2(900, 300), false))
	check(not scene.mouse_down, "mouse release stops fire")

	# ---- number keys switch weapons
	_press(KEY_2)
	_release(KEY_2)
	_tick(2)
	check(scene.core.current_weapon == 1, "key 2 switches to SCATTER COIL")
	_tick(12)  # let the 0.16s switch lock expire (requests during the lock are dropped)
	_press(KEY_1)
	_release(KEY_1)
	_tick(14)
	check(scene.core.current_weapon == 0, "key 1 switches back to PULSE CARBINE", "weapon=%d switch_cd=%.3f switches=%d state=%s hp=%.0f wave=%d" % [int(scene.core.current_weapon), float(scene.core.switch_cd), int(scene.core.stats.switch_count), scene.core.state, float(scene.core.player.hp), int(scene.core.wave)])
	_press(KEY_3)
	_release(KEY_3)
	_tick(14)
	check(scene.core.current_weapon == 2, "key 3 switches to LANCE RAIL")
	_press(KEY_1)
	_release(KEY_1)
	_tick(14)

	# ---- R reloads (need a partly empty magazine)
	scene.core.player.hp = 100.0
	scene._input(_click(Vector2(1000, 300), true))
	_tick(24)
	scene._input(_click(Vector2(1000, 300), false))
	_tick(2)
	var mag_now: int = int(scene.core.weapons[0].mag)
	var reloads0: int = int(scene.core.stats.reloads)
	_tap(KEY_R)
	_tick(1)
	check(mag_now < 24 and float(scene.core.weapons[0].reload_t) > 0.0 and int(scene.core.stats.reloads) == reloads0 + 1,
		"R starts a manual reload", "mag=%d reload_t=%.2f" % [mag_now, float(scene.core.weapons[0].reload_t)])
	_tick(70)
	check(int(scene.core.weapons[0].mag) == 24, "reload completes through scene ticks")

	# ---- SPACE dash
	var dashes0: int = int(scene.core.stats.dashes)
	_tap(KEY_SPACE)
	_tick(1)
	check(int(scene.core.stats.dashes) == dashes0 + 1 and float(scene.core.player.dash_cd) > 0.0, "SPACE triggers a dash with cooldown")
	_tick(20)

	# ---- SHIFT surge (energy preset by the test)
	scene.core.energy = 100.0
	_tap(KEY_SHIFT)
	_tick(1)
	check(int(scene.core.stats.surges) == 1 and scene.core.energy < 100.0 and float(scene.core.flare_t) > 0.0, "SHIFT spends 100 entropy on THERMAL SURGE and grants FLARE")
	_tick(15)

	# ---- ESC pause freezes the simulation, ESC resumes
	_tap(KEY_ESCAPE)
	check(scene.paused == true, "ESC pauses")
	var t_paused: float = scene.core.run_time
	_tick(40)
	check(nearf(scene.core.run_time, t_paused, 0.0001), "paused scene does not advance run_time")
	_tap(KEY_ESCAPE)
	check(scene.paused == false, "ESC resumes")
	_tick(10)
	check(scene.core.run_time > t_paused, "run_time advances after resuming")

	# ---- reach the upgrade screen legitimately: clear the wave, scene steps to upgrade
	scene.core.enemies.clear()
	scene.core.spawn_queue.clear()
	scene.core.player.invuln_t = 5.0
	_tick(2)
	check(scene.core.state == "upgrade" and scene.core.upgrade_offer.size() == 3, "clearing wave 1 opens the 3-card upgrade screen")
	var offer_first = String(scene.core.upgrade_offer[0])
	_tap(KEY_1)
	check(scene.core.state == "combat" and scene.core.wave == 2 and scene.core.upgrades.has(offer_first), "key 1 picks card 1, wave 2 starts")
	_tick(4)
	check(scene.core.upgrade_offer.is_empty(), "offer is cleared after picking")

	# ---- reach a second upgrade screen and pick card 2 with a mouse click
	scene.core.enemies.clear()
	scene.core.spawn_queue.clear()
	scene.core.player.invuln_t = 5.0
	_tick(2)
	check(scene.core.state == "upgrade" and scene.core.upgrade_offer.size() == 3, "second upgrade screen opens")
	var offer_second = String(scene.core.upgrade_offer[1])
	var card_rect: Rect2 = scene._card_rect(1, 3)
	scene._input(_click(card_rect.position + card_rect.size * 0.5, true))
	scene._input(_click(card_rect.position + card_rect.size * 0.5, false))
	check(scene.core.state == "combat" and scene.core.wave == 3 and scene.core.upgrades.has(offer_second), "clicking card 2 picks it and starts wave 3")
	_tick(3)

	# ---- defeat path through a real enemy-bullet hit
	scene.core.player.hp = 5.0
	scene.core.player.invuln_t = 0.0
	scene.core.player.dash_t = 0.0
	scene.core.ebullets.append({"pos": scene.core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 50.0, "t": 1.0})
	_tick(1)
	check(scene.core.state == "defeat" and scene.core.player.hp <= 0.0, "a lethal enemy bullet produces state=defeat")
	var def_log = scene.core.result_summary()
	check(def_log.state == "defeat" and def_log.grade == "-", "defeat result summary has no grade")
	_tick(5)
	_tap(KEY_R)
	check(scene.core.state == "combat" and scene.core.wave == 1 and scene.core.player.hp == 100.0 and scene.core.score == 0 and scene.core.kills == 0, "R on the defeat screen restarts a clean run")
	check(scene.core.upgrades.is_empty() and scene.core.enemies.size() == 0, "restart clears upgrades and enemies")
	_tick(4)

	# ---- victory path: spawn a 1-HP boss and really shoot it with the mouse
	_tick(2)
	scene.core.enemies.clear()
	scene.core.spawn_queue.clear()
	scene.core.player.invuln_t = 5.0
	var boss_pos: Vector2 = scene.core.player.pos + Vector2(110, -60)
	scene.core.debug_spawn("hoarfrost", boss_pos, true, 1.0)
	check(not scene.core.boss.is_empty(), "victory probe spawns the Hoarfrost")
	scene._input(_move(boss_pos))
	scene._input(_click(boss_pos, true))
	_tick(40)
	scene._input(_click(boss_pos, false))
	check(scene.core.state == "victory", "shooting the boss dead produces state=victory", "state=%s hp=%.1f" % [scene.core.state, scene.core.player.hp])
	var win_log = scene.core.result_summary()
	check(win_log.state == "victory" and String(win_log.grade) != "-", "victory has a letter grade", str(win_log.grade))
	check(int(scene.core.stats.kills_by_kind.get("hoarfrost", 0)) == 1, "victory kill recorded")
	_tick(5)
	_tap(KEY_R)
	check(scene.core.state == "combat" and scene.core.wave == 1 and scene.core.player.hp == 100.0 and scene.core.kills == 0, "R on the victory screen starts a fresh run")
	_tick(3)

	# ---- ENTER on a result screen returns to title; ENTER there starts again
	scene.core.player.hp = 5.0
	scene.core.player.invuln_t = 0.0
	scene.core.ebullets.append({"pos": scene.core.player.pos, "vel": Vector2.ZERO, "r": 8.0, "dmg": 50.0, "t": 1.0})
	_tick(1)
	check(scene.core.state == "defeat", "second run can also be defeated")
	_tap(KEY_ENTER)
	check(scene.core.state == "title", "ENTER on the defeat screen returns to title")
	_tick(2)
	_tap(KEY_ENTER)
	_tick(3)
	check(scene.core.state == "combat" and scene.core.wave == 1, "ENTER on title starts again after returning")
	check(scene.autopilot_off_by_default(), "human input path still keeps autopilot OFF")
	# ESC pause -> R restart while paused
	_tap(KEY_ESCAPE)
	check(scene.paused, "paused before restart")
	_tap(KEY_R)
	check(scene.paused == false and scene.core.state == "combat" and scene.core.wave == 1 and scene.core.player.hp == 100.0, "R while paused restarts the run and unpauses")

	print("# pass %d / # fail %d" % [passed, failed])
	print("SCENE_TESTS_DONE passed=%d failed=%d" % [passed, failed])
	scene.queue_free()
	quit(1 if failed > 0 else 0)


func nearf(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol
