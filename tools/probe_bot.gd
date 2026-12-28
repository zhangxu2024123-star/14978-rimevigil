extends SceneTree
## Dev probe (not part of acceptance): run the built-in autopilot over a full
## run and print a heartbeat every 10 simulated seconds.
## godot --headless --path reference --script "$PWD/tools/probe_bot.gd" -- [seed]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args = OS.get_cmdline_user_args()
	var seed_value := 14978
	for a in args:
		if String(a).begins_with("--seed="):
			seed_value = int(String(a).split("=")[1])
	var Core = load("res://scripts/arena_core.gd")
	var Auto = load("res://scripts/autopilot.gd")
	var core = Core.new()
	var bot = Auto.new()
	core.start_run(seed_value)
	bot.reset()
	var dt := 1.0 / 60.0
	var steps := 0
	var next_report := 0.0
	var report_dt := 10.0
	for a in args:
		if String(a).begins_with("--report="):
			report_dt = float(String(a).split("=")[1])
	while steps < 60 * 1200:
		if core.state == "combat":
			var inp = bot.think(core, dt)
			core.step(dt, inp)
		elif core.state == "upgrade":
			var idx = bot.choose_offer(core)
			print("UPGRADE t=%.1f wave=%d offer=%s choose=%d hp=%.1f score=%d" % [core.run_time, core.wave, str(core.upgrade_offer), idx, core.player.hp, core.score])
			core.choose_upgrade(idx)
		else:
			break
		steps += 1
		if core.run_time >= next_report:
			print("T %.1f wave=%d state=%s hp=%.1f kills=%d enemies=%d ebullets=%d pbullets=%d score=%d heat=%.1f energy=%.1f combo=%d pos=(%.0f,%.0f)" % [core.run_time, core.wave, core.state, core.player.hp, core.kills, core.enemies.size(), core.ebullets.size(), core.pbullets.size(), core.score, core.heat, core.energy, core.combo, core.player.pos.x, core.player.pos.y])
			next_report += report_dt
	print("RESULT ", JSON.stringify(core.result_summary()))
	print("DIGEST ", core.digest())
	quit(0)
