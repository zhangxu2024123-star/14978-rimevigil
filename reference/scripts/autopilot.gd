extends RefCounted
## RIMEVIGIL - built-in AUTO-PILOT (not a human player).
##
## Reads only the public simulation state and produces the same input
## dictionary a human would produce. Used by:
##   * capture mode  (--capture-dir=... --scenario=full) to make real frames
##   * tests/test_core.gd full-run checks
## It never calls private mutation helpers, never writes to core state.

const PRIORITY := [
	"overclocked_chamber", "cryo_lattice", "quickhands", "reinforced_plating",
	"flare_core", "ember_well", "servo_kick", "rail_affinity",
	"scatter_affinity", "siphon_rime", "phase_coil", "combo_engine", "glass_cannon",
]

var time := 0.0
var last_switch := -10.0
var last_reload := -10.0
var strafe_sign := 1.0
var strafe_t := 0.0
var surge_count := 0
var dash_count := 0
var switch_count := 0


func reset() -> void:
	time = 0.0
	last_switch = -10.0
	last_reload = -10.0
	strafe_sign = 1.0
	strafe_t = 0.0
	surge_count = 0
	dash_count = 0
	switch_count = 0


func choose_offer(core) -> int:
	var best := 0
	var best_rank := 1.0e9
	var hp_frac: float = float(core.player.hp) / maxf(1.0, float(core.player.max_hp))
	for i in range(core.upgrade_offer.size()):
		var id = String(core.upgrade_offer[i])
		var rank := float(PRIORITY.find(id))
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


func _pick_target(core) -> Dictionary:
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


func think(core, dt: float = 0.0166667) -> Dictionary:
	time += dt
	strafe_t += dt
	if strafe_t > 5.0:
		strafe_t = 0.0
		strafe_sign = -strafe_sign

	var p = core.player
	var inp := {
		"move": Vector2.ZERO, "aim": p.aim, "fire": false, "reload": false,
		"dash": false, "surge": false, "switch_to": -1,
	}
	var target = _pick_target(core)
	if not target.is_empty():
		inp.aim = target.pos

	# ---------------- movement: kite away from threats, dodge bullet lanes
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
	inp.move = move

	# ---------------- weapon choice (conservative: PULSE is the workhorse)
	var cur: int = int(core.current_weapon)
	var desire: int = cur
	var avail: Array = [
		int(core.weapons[0].mag), int(core.weapons[1].mag), int(core.weapons[2].mag),
	]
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
	if desire != cur and float(core.switch_cd) <= 0.0 and time - last_switch > 0.6:
		inp.switch_to = desire
		last_switch = time
		switch_count += 1

	# ---------------- fire / reload
	var wcur = core.weapons[cur]
	var mag_ok = int(wcur.mag) > 0 and float(wcur.reload_t) <= 0.0
	if int(wcur.mag) <= 0 and float(wcur.reload_t) <= 0.0:
		inp.reload = true
	if not target.is_empty() and mag_ok and float(core.heat) + float(wcur.heat) <= 99.2:
		inp.fire = true
	if mag_ok and int(wcur.mag) <= int(wcur.mag_size) / 3 and nearest_d > 330.0 \
			and time - last_reload > 0.7 and float(wcur.reload_t) <= 0.0:
		inp.reload = true
		last_reload = time

	# ---------------- dash out of bullet lanes / melee contact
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
		inp.dash = true
		dash_count += 1

	# ---------------- thermal surge whenever charged and something is near
	if float(core.energy) >= 100.0 and not target.is_empty() and nearest_d < 260.0:
		inp.surge = true
		surge_count += 1

	return inp
