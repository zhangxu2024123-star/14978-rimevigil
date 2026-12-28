extends RefCounted
## RIMEVIGIL (order 14978) - deterministic arena simulation core.
##
## This file owns ALL game rules. scripts/main.gd only reads the public state
## (player / weapons / enemies / pbullets / ebullets / zones / boss ...) and
## draws it; it never mutates rule state.
##
## Public entry points (the acceptance contract, see PROBLEM.md):
##   start_run(seed := 14978) -> void      new run from wave 1
##   step(dt, input := {}) -> void         advance one slice of the simulation
##   choose_upgrade(index) -> bool         pick a card while state == "upgrade"
##   apply_upgrade(id) -> bool             apply one upgrade by id (test helper)
##   debug_sandbox(seed := 14978) -> void  clear slate for contract probes
##   debug_spawn(kind, pos, ai := true, hp := -1.0) -> int
##   debug_clear() -> void
##   snapshot() -> Dictionary ; digest() -> String ; result_summary() -> Dictionary
##   take_events() -> Array
##
## Input dictionary keys (all optional):
##   move: Vector2 (x right / y down, length clamped to 1)
##   aim: Vector2  world point the crosshair sits on
##   fire: bool    hold-to-fire
##   reload: bool  edge (true for one step)
##   dash: bool    edge
##   surge: bool   edge
##   switch_to: int (-1 or 0..2)
##
## state values: "title" | "combat" | "upgrade" | "victory" | "defeat".

const VERSION := "1.0.0"
const SEED_DEFAULT := 14978

const ARENA := Rect2(18.0, 18.0, 1244.0, 684.0)
const PLAYER_START := Vector2(640.0, 410.0)
const PLAYER_RADIUS := 11.0
const PLAYER_BASE_HP := 100.0
const PLAYER_BASE_SPEED := 252.0
const DASH_TIME := 0.16
const DASH_SPEED := 860.0
const DASH_CD := 1.25
const HIT_IFRAMES := 0.50

const HEAT_MAX := 100.0
const OVERHEAT_TIME := 2.0
const COOL_DELAY := 0.3
const COOL_RATE := 24.0

const SURGE_COST := 100.0
const SURGE_RADIUS := 200.0
const SURGE_DAMAGE := 70.0
const SURGE_BULLET_CLEAR := 260.0
const FLARE_TIME := 4.0
const FLARE_DAMAGE_MULT := 1.5
const FLARE_CD_MULT := 0.8

const COMBO_WINDOW := 3.0
const COMBO_MAX_MULT := 20
const KILL_ENERGY := 4.0
const HIT_ENERGY := [1.6, 0.7, 3.0]

const WAVE_COUNT := 9
const BOSS_WAVE := 9
const BOSS_HP := 2500.0
const WAVE_CLEAR_HEAL := 8.0
const WAVE_CLEAR_BONUS := 100
const VICTORY_BONUS := 500
const UPGRADE_MAX_STACKS := 2
const UPGRADE_CHOICES := 3

const GRADE_S_SCORE := 11500
const GRADE_A_SCORE := 8000
const GRADE_B_SCORE := 4500
const GRADE_S_HP := 45.0

const TITLE_TEXT := "RIMEVIGIL"
const SUBTITLE_TEXT := "THE LAST HEARTH"

# ---------------------------------------------------------------- weapons
const WEAPON_BASE := [
	{
		"id": "pulse", "name": "PULSE CARBINE", "short": "PULSE",
		"cd": 0.12, "dmg": 9.0, "pellets": 1, "spread": 0.035, "speed": 940.0,
		"life": 1.0, "r": 3.0, "pierce": 0, "heat": 3.2, "mag": 24, "reload": 1.10,
	},
	{
		"id": "scatter", "name": "SCATTER COIL", "short": "SCATTER",
		"cd": 0.56, "dmg": 7.0, "pellets": 5, "spread": 0.36, "speed": 780.0,
		"life": 0.52, "r": 4.0, "pierce": 0, "heat": 17.0, "mag": 6, "reload": 1.50,
	},
	{
		"id": "lance", "name": "LANCE RAIL", "short": "LANCE",
		"cd": 0.80, "dmg": 46.0, "pellets": 1, "spread": 0.006, "speed": 1500.0,
		"life": 1.4, "r": 4.0, "pierce": 3, "heat": 21.0, "mag": 4, "reload": 1.90,
	},
]

# ---------------------------------------------------------------- enemies
# hp/speed/radius/touch/score are the base (wave 1) values.
const ENEMY_BASE := {
	"skitter": {"name": "FROST SKITTER", "hp": 24.0, "speed": 124.0, "radius": 11.0, "touch": 9.0, "score": 10},
	"archer": {"name": "RIME ARCHER", "hp": 36.0, "speed": 92.0, "radius": 13.0, "touch": 0.0, "score": 15},
	"bulwark": {"name": "GLACIAL BULWARK", "hp": 175.0, "speed": 52.0, "radius": 23.0, "touch": 14.0, "score": 30},
	"weaver": {"name": "FROSTWEAVER", "hp": 54.0, "speed": 78.0, "radius": 16.0, "touch": 6.0, "score": 20},
	"drifter": {"name": "SHARD DRIFTER", "hp": 30.0, "speed": 128.0, "radius": 12.0, "touch": 0.0, "score": 15},
	"stalker": {"name": "RIME STALKER", "hp": 58.0, "speed": 84.0, "radius": 12.0, "touch": 14.0, "score": 25},
	"hoarfrost": {"name": "THE HOARFATHER", "hp": 2500.0, "speed": 54.0, "radius": 46.0, "touch": 18.0, "score": 1000},
}

# ---------------------------------------------------------------- upgrades
const UPGRADES := [
	{"id": "reinforced_plating", "name": "REINFORCED PLATING", "tag": "VITAL", "desc": "+25 max HP, repair 25 HP."},
	{"id": "overclocked_chamber", "name": "OVERCLOCKED CHAMBER", "tag": "OFFENSE", "desc": "All weapon damage +16%."},
	{"id": "cryo_lattice", "name": "CRYO LATTICE", "tag": "HEAT", "desc": "Weapon heat per shot -20%."},
	{"id": "quickhands", "name": "QUICKHANDS", "tag": "TEMPO", "desc": "Reload time -24%."},
	{"id": "servo_kick", "name": "SERVO KICK", "tag": "MOBILITY", "desc": "Move speed +12%."},
	{"id": "phase_coil", "name": "PHASE COIL", "tag": "MOBILITY", "desc": "Dash cooldown -22%."},
	{"id": "ember_well", "name": "EMBER WELL", "tag": "SURGE", "desc": "Energy gain +35%."},
	{"id": "flare_core", "name": "FLARE CORE", "tag": "SURGE", "desc": "Surge radius & damage +25%, flare +1.0s."},
	{"id": "glass_cannon", "name": "GLASS CANNON", "tag": "RISK", "desc": "Damage +40%, but -20 max HP."},
	{"id": "combo_engine", "name": "COMBO ENGINE", "tag": "TEMPO", "desc": "Combo window +0.8s."},
	{"id": "rail_affinity", "name": "RAIL AFFINITY", "tag": "ARSENAL", "desc": "LANCE RAIL damage +30%."},
	{"id": "scatter_affinity", "name": "SCATTER AFFINITY", "tag": "ARSENAL", "desc": "SCATTER COIL fires +2 pellets."},
	{"id": "siphon_rime", "name": "SIPHON RIME", "tag": "SUSTAIN", "desc": "Each kill restores 1.5 HP."},
]
const UPGRADE_ORDER := [
	"reinforced_plating", "overclocked_chamber", "cryo_lattice", "quickhands",
	"servo_kick", "phase_coil", "ember_well", "flare_core", "glass_cannon",
	"combo_engine", "rail_affinity", "scatter_affinity", "siphon_rime",
]

# ---------------------------------------------------------------- waves
const WAVE_NAMES := [
	"FIRST FROST", "COLD ARITHMETIC", "PRESSURE RIDGE", "WHITE NOISE",
	"GLASS TIDE", "LANTERN LOSS", "HOARLOCK", "LAST LIGHT", "THE HOARFATHER",
]
const WAVES := [
	[{"t": 0.0, "kind": "skitter", "count": 4}, {"t": 1.5, "kind": "skitter", "count": 4}, {"t": 4.5, "kind": "archer", "count": 1}],
	[{"t": 0.0, "kind": "skitter", "count": 5}, {"t": 0.5, "kind": "archer", "count": 2}, {"t": 4.0, "kind": "skitter", "count": 5}, {"t": 8.0, "kind": "drifter", "count": 2}],
	[{"t": 0.0, "kind": "archer", "count": 2}, {"t": 0.5, "kind": "skitter", "count": 4}, {"t": 3.0, "kind": "bulwark", "count": 1}, {"t": 6.5, "kind": "drifter", "count": 2}, {"t": 10.0, "kind": "skitter", "count": 5}, {"t": 13.5, "kind": "stalker", "count": 1}],
	[{"t": 0.0, "kind": "weaver", "count": 1}, {"t": 0.5, "kind": "skitter", "count": 6}, {"t": 3.5, "kind": "archer", "count": 2}, {"t": 6.5, "kind": "drifter", "count": 3}, {"t": 11.0, "kind": "stalker", "count": 2}, {"t": 14.0, "kind": "bulwark", "count": 1}],
	[{"t": 0.0, "kind": "skitter", "count": 8}, {"t": 0.5, "kind": "archer", "count": 2}, {"t": 3.5, "kind": "drifter", "count": 3}, {"t": 6.5, "kind": "weaver", "count": 2}, {"t": 10.0, "kind": "stalker", "count": 2}, {"t": 13.0, "kind": "bulwark", "count": 1}, {"t": 16.0, "kind": "archer", "count": 2}],
	[{"t": 0.0, "kind": "archer", "count": 3}, {"t": 0.5, "kind": "weaver", "count": 2}, {"t": 3.5, "kind": "skitter", "count": 8}, {"t": 7.0, "kind": "bulwark", "count": 2}, {"t": 10.5, "kind": "drifter", "count": 4}, {"t": 14.0, "kind": "stalker", "count": 2}],
	[{"t": 0.0, "kind": "skitter", "count": 8}, {"t": 0.5, "kind": "stalker", "count": 2}, {"t": 3.5, "kind": "archer", "count": 3}, {"t": 6.5, "kind": "weaver", "count": 2}, {"t": 7.0, "kind": "drifter", "count": 3}, {"t": 11.0, "kind": "bulwark", "count": 2}, {"t": 15.0, "kind": "stalker", "count": 3}, {"t": 18.0, "kind": "skitter", "count": 6}],
	[{"t": 0.0, "kind": "skitter", "count": 8}, {"t": 0.5, "kind": "archer", "count": 3}, {"t": 3.5, "kind": "drifter", "count": 4}, {"t": 4.0, "kind": "weaver", "count": 2}, {"t": 7.5, "kind": "bulwark", "count": 2}, {"t": 8.0, "kind": "stalker", "count": 2}, {"t": 11.5, "kind": "archer", "count": 3}, {"t": 12.0, "kind": "skitter", "count": 6}, {"t": 16.0, "kind": "stalker", "count": 3}, {"t": 17.0, "kind": "drifter", "count": 3}, {"t": 20.0, "kind": "bulwark", "count": 2}, {"t": 21.0, "kind": "weaver", "count": 2}],
]

# ---------------------------------------------------------------- state
var state := "title"
var sandbox := false
var seed_value_used := SEED_DEFAULT
var wave := 0
var wave_name := ""
var wave_time := 0.0
var run_time := 0.0

var player: Dictionary = {}
var weapons: Array = []
var current_weapon := 0
var switch_cd := 0.0

var heat := 0.0
var heat_time := 0.0
var overheated := false
var overheat_t := 0.0
var energy := 0.0
var flare_t := 0.0

var combo := 0
var combo_t := 0.0
var best_combo := 0
var score := 0
var kills := 0

var enemies: Array = []
var pbullets: Array = []
var ebullets: Array = []
var zones: Array = []
var spawn_queue: Array = []
var boss: Dictionary = {}

var upgrades: Array = []
var upgrade_counts: Dictionary = {}
var upgrade_offer: Array = []
var mods: Dictionary = {}

var stats: Dictionary = {}
var events: Array = []

var rng := RandomNumberGenerator.new()
var next_id := 1


func _init() -> void:
	state = "title"
	_reset_mods()
	player = _make_player()
	weapons = _make_weapons()
	stats = _make_stats()


# ================================================================ setup
func _reset_mods() -> void:
	mods = {
		"dmg_mult": 1.0, "heat_mult": 1.0, "reload_mult": 1.0, "speed_mult": 1.0,
		"dashcd_mult": 1.0, "energy_mult": 1.0, "surge_radius_mult": 1.0,
		"surge_dmg_mult": 1.0, "flare_bonus": 0.0, "max_hp_bonus": 0.0,
		"combo_window_bonus": 0.0, "rail_mult": 1.0, "scatter_bonus": 0,
		"siphon": 0.0,
	}


func _make_player() -> Dictionary:
	return {
		"pos": PLAYER_START, "vel": Vector2.ZERO, "aim": PLAYER_START + Vector2(0, -120),
		"facing": Vector2.RIGHT, "radius": PLAYER_RADIUS, "hp": PLAYER_BASE_HP,
		"max_hp": PLAYER_BASE_HP, "speed": PLAYER_BASE_SPEED, "invuln_t": 0.0,
		"dash_t": 0.0, "dash_cd": 0.0, "dash_dir": Vector2.RIGHT,
	}


func _make_weapons() -> Array:
	var out = []
	for i in range(WEAPON_BASE.size()):
		var w: Dictionary = WEAPON_BASE[i].duplicate()
		w["mag"] = int(WEAPON_BASE[i].mag)
		w["mag_size"] = int(WEAPON_BASE[i].mag)
		w["reload_t"] = 0.0
		w["fire_cd"] = 0.0
		out.append(w)
	return out


func _make_stats() -> Dictionary:
	return {
		"shots": 0, "hits": 0, "enemy_shots": 0, "damage_taken": 0.0,
		"dashes": 0, "surges": 0, "reloads": 0, "wave_clears": 0,
		"boss_phases": 0, "kills_by_kind": {}, "switch_count": 0,
	}


func start_run(seed_value: int = SEED_DEFAULT) -> void:
	seed_value_used = seed_value
	rng.seed = seed_value
	state = "combat"
	sandbox = false
	wave = 1
	wave_name = ""
	wave_time = 0.0
	run_time = 0.0
	_reset_mods()
	upgrades.clear()
	upgrade_counts.clear()
	upgrade_offer.clear()
	player = _make_player()
	weapons = _make_weapons()
	current_weapon = 0
	switch_cd = 0.0
	heat = 0.0
	heat_time = 0.0
	overheated = false
	overheat_t = 0.0
	energy = 0.0
	flare_t = 0.0
	combo = 0
	combo_t = 0.0
	best_combo = 0
	score = 0
	kills = 0
	enemies.clear()
	pbullets.clear()
	ebullets.clear()
	zones.clear()
	spawn_queue.clear()
	boss = {}
	events.clear()
	stats = _make_stats()
	next_id = 1
	_recalc_stats()
	player.hp = player.max_hp
	_begin_wave()


func debug_sandbox(seed_value: int = SEED_DEFAULT) -> void:
	start_run(seed_value)
	sandbox = true
	wave = 0
	wave_name = "SANDBOX"
	wave_time = 0.0
	run_time = 0.0
	enemies.clear()
	pbullets.clear()
	ebullets.clear()
	zones.clear()
	spawn_queue.clear()
	boss = {}
	state = "combat"
	events.clear()


func debug_clear() -> void:
	enemies.clear()
	pbullets.clear()
	ebullets.clear()
	zones.clear()
	spawn_queue.clear()
	boss = {}


func goto_title() -> void:
	state = "title"
	events.clear()


func _begin_wave() -> void:
	wave_time = 0.0
	pbullets.clear()
	ebullets.clear()
	zones.clear()
	heat = 0.0
	heat_time = 0.0
	overheated = false
	overheat_t = 0.0
	combo = 0
	combo_t = 0.0
	flare_t = 0.0
	switch_cd = 0.0
	for w in weapons:
		w.reload_t = 0.0
		w.fire_cd = 0.0
	wave_name = String(WAVE_NAMES[clampi(wave - 1, 0, WAVE_NAMES.size() - 1)])
	spawn_queue.clear()
	if wave >= BOSS_WAVE:
		spawn_queue.append({"t": 0.9, "kind": "hoarfrost"})
	else:
		for g in WAVES[wave - 1]:
			var c = int(g.count)
			for _k in range(c):
				spawn_queue.append({"t": float(g.t), "kind": String(g.kind)})
	spawn_queue.sort_custom(func(a, b): return float(a.t) < float(b.t))


func _recalc_stats() -> void:
	if player.is_empty():
		return
	player.max_hp = maxf(50.0, PLAYER_BASE_HP + float(mods.max_hp_bonus))
	player.hp = minf(float(player.hp), float(player.max_hp))
	player.speed = PLAYER_BASE_SPEED * float(mods.speed_mult)
	for i in range(3):
		var w = weapons[i]
		var b = WEAPON_BASE[i]
		w.dmg = float(b.dmg) * float(mods.dmg_mult) * (float(mods.rail_mult) if i == 2 else 1.0)
		w.pellets = int(b.pellets) + (int(mods.scatter_bonus) if i == 1 else 0)
		w.heat = float(b.heat) * float(mods.heat_mult)
		w.reload = float(b.reload) * float(mods.reload_mult)
		w.mag_size = int(b.mag)
		if int(w.mag) > int(w.mag_size):
			w.mag = int(w.mag_size)


func upgrade_info(id: String) -> Dictionary:
	for u in UPGRADES:
		if String(u.id) == id:
			return u
	return {}


# ================================================================ upgrades
func apply_upgrade(id: String) -> bool:
	if upgrade_info(id).is_empty():
		return false
	if int(upgrade_counts.get(id, 0)) >= UPGRADE_MAX_STACKS:
		return false
	upgrade_counts[id] = int(upgrade_counts.get(id, 0)) + 1
	upgrades.append(id)
	match id:
		"reinforced_plating":
			mods.max_hp_bonus = float(mods.max_hp_bonus) + 25.0
		"overclocked_chamber":
			mods.dmg_mult = float(mods.dmg_mult) * 1.16
		"cryo_lattice":
			mods.heat_mult = float(mods.heat_mult) * 0.80
		"quickhands":
			mods.reload_mult = float(mods.reload_mult) * 0.76
		"servo_kick":
			mods.speed_mult = float(mods.speed_mult) * 1.12
		"phase_coil":
			mods.dashcd_mult = float(mods.dashcd_mult) * 0.78
		"ember_well":
			mods.energy_mult = float(mods.energy_mult) * 1.35
		"flare_core":
			mods.surge_radius_mult = float(mods.surge_radius_mult) * 1.25
			mods.surge_dmg_mult = float(mods.surge_dmg_mult) * 1.25
			mods.flare_bonus = float(mods.flare_bonus) + 1.0
		"glass_cannon":
			mods.dmg_mult = float(mods.dmg_mult) * 1.40
			mods.max_hp_bonus = float(mods.max_hp_bonus) - 20.0
		"combo_engine":
			mods.combo_window_bonus = float(mods.combo_window_bonus) + 0.8
		"rail_affinity":
			mods.rail_mult = float(mods.rail_mult) * 1.30
		"scatter_affinity":
			mods.scatter_bonus = int(mods.scatter_bonus) + 2
		"siphon_rime":
			mods.siphon = float(mods.siphon) + 1.5
	_recalc_stats()
	if id == "reinforced_plating":
		player.hp = minf(float(player.max_hp), float(player.hp) + 25.0)
	events.append({"type": "upgrade", "id": id})
	return true


func _roll_upgrade_offer() -> void:
	var cands: Array = []
	for id in UPGRADE_ORDER:
		if int(upgrade_counts.get(id, 0)) < UPGRADE_MAX_STACKS:
			cands.append(id)
	for i in range(cands.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var tmp = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	upgrade_offer = cands.slice(0, mini(UPGRADE_CHOICES, cands.size()))


func choose_upgrade(index: int) -> bool:
	if state != "upgrade":
		return false
	if index < 0 or index >= upgrade_offer.size():
		return false
	var id = String(upgrade_offer[index])
	if not apply_upgrade(id):
		return false
	state = "combat"
	wave += 1
	upgrade_offer.clear()
	_begin_wave()
	return true


# ================================================================ step
func step(dt: float, input: Dictionary = {}) -> void:
	if state != "combat":
		return
	dt = clampf(dt, 0.0, 0.05)
	if dt <= 0.0:
		return
	if not sandbox:
		run_time += dt
		wave_time += dt
	_tick_player(dt, input)
	if state == "combat":
		_tick_zones(dt)
	if state == "combat":
		_tick_player_bullets(dt)
	if state == "combat":
		_tick_enemies(dt)
	if state == "combat":
		_tick_enemy_bullets(dt)
	_cleanup_dead()
	if state != "combat":
		return
	if not sandbox:
		_tick_wave_director()
		if state != "combat":
			return


func take_events() -> Array:
	var out = events.duplicate()
	events.clear()
	return out


# ================================================================ player
func _add_energy(amount: float) -> void:
	var combo_boost = 1.0 + 0.02 * float(mini(combo, 25))
	energy = clampf(energy + amount * float(mods.energy_mult) * combo_boost, 0.0, SURGE_COST)


func _start_reload() -> bool:
	var w = weapons[current_weapon]
	if float(w.reload_t) > 0.0 or int(w.mag) >= int(w.mag_size):
		return false
	w.reload_t = float(w.reload)
	stats.reloads += 1
	events.append({"type": "reload", "weapon": current_weapon})
	return true


func _do_surge() -> void:
	energy = 0.0
	flare_t = FLARE_TIME + float(mods.flare_bonus)
	stats.surges += 1
	heat = 0.0
	heat_time = 0.0
	overheated = false
	overheat_t = 0.0
	var radius = SURGE_RADIUS * float(mods.surge_radius_mult)
	var dmg = SURGE_DAMAGE * float(mods.surge_dmg_mult)
	var center = player.pos
	for e in enemies:
		if e.dead or float(e.spawn_t) > 0.0:
			continue
		if String(e.kind) == "hoarfrost" and float(e.shift_inv) > 0.0:
			continue
		if e.pos.distance_to(center) <= radius + float(e.radius):
			e.hp = float(e.hp) - dmg
			e.hit_flash = 0.2
			if float(e.hp) <= 0.0:
				_kill_enemy(e)
		if state != "combat":
			break
	if state == "combat":
		var clear_r = SURGE_BULLET_CLEAR * float(mods.surge_radius_mult)
		var kept: Array = []
		for b in ebullets:
			if b.pos.distance_to(center) > clear_r:
				kept.append(b)
		ebullets = kept
	events.append({"type": "surge", "pos": center, "radius": radius})


func _fire_current() -> void:
	var wi = current_weapon
	var w = weapons[wi]
	var p = player
	w.mag = int(w.mag) - 1
	w.fire_cd = float(w.cd) * (FLARE_CD_MULT if flare_t > 0.0 else 1.0)
	heat += float(w.heat)
	heat_time = 0.0
	stats.shots += 1
	var dir: Vector2 = p.facing
	if dir.length() < 0.5:
		dir = Vector2.RIGHT
	var base_ang = dir.angle()
	var pellets = int(w.pellets)
	for k in range(pellets):
		var ang = base_ang
		if pellets > 1:
			ang = base_ang + (float(k) / float(pellets - 1) - 0.5) * float(w.spread) \
				+ rng.randf_range(-float(w.spread) * 0.10, float(w.spread) * 0.10)
		else:
			ang = base_ang + rng.randf_range(-float(w.spread), float(w.spread))
		var d = Vector2.from_angle(ang)
		pbullets.append({
			"pos": p.pos + d * 16.0, "vel": d * float(w.speed), "dmg": float(w.dmg),
			"r": float(w.r), "t": float(w.life), "pierce": int(w.pierce),
			"hit": [], "wi": wi,
		})
	events.append({"type": "fire", "wi": wi, "pos": p.pos})
	if heat >= HEAT_MAX:
		heat = HEAT_MAX
		overheated = true
		overheat_t = OVERHEAT_TIME
		events.append({"type": "overheat", "pos": p.pos})
	if int(w.mag) <= 0:
		_start_reload()


func _tick_player(dt: float, input: Dictionary) -> void:
	var p = player
	p.dash_cd = maxf(0.0, float(p.dash_cd) - dt)
	p.invuln_t = maxf(0.0, float(p.invuln_t) - dt)
	switch_cd = maxf(0.0, switch_cd - dt)

	var mv = input.get("move", Vector2.ZERO)
	if not (mv is Vector2):
		mv = Vector2.ZERO
	if mv.length() > 1.0:
		mv = mv.normalized()
	var aim = input.get("aim", Vector2.ZERO)
	if (aim is Vector2) and aim.length() > 0.001:
		p.aim = aim
	var to_aim: Vector2 = p.aim - p.pos
	if to_aim.length() > 4.0:
		p.facing = to_aim.normalized()

	var slow := 1.0
	for z in zones:
		if float(z.t) > 0.0 and z.pos.distance_to(p.pos) <= float(z.r):
			slow = 0.55
			break

	if float(p.dash_t) > 0.0:
		p.dash_t = maxf(0.0, float(p.dash_t) - dt)
		p.pos = p.pos + p.dash_dir * DASH_SPEED * dt
		p.vel = p.dash_dir * DASH_SPEED
	else:
		p.vel = mv * float(p.speed) * slow
		p.pos = p.pos + p.vel * dt
		if bool(input.get("dash", false)) and float(p.dash_cd) <= 0.0:
			var dd: Vector2 = mv
			if dd.length() < 0.1:
				dd = p.facing
			p.dash_dir = dd.normalized()
			p.dash_t = DASH_TIME
			p.dash_cd = DASH_CD * float(mods.dashcd_mult)
			p.invuln_t = maxf(float(p.invuln_t), DASH_TIME + 0.08)
			stats.dashes += 1
			events.append({"type": "dash", "pos": p.pos})
			p.pos = p.pos + p.dash_dir * DASH_SPEED * dt

	var lo = ARENA.position + Vector2(PLAYER_RADIUS + 4.0, PLAYER_RADIUS + 4.0)
	var hi = ARENA.end - Vector2(PLAYER_RADIUS + 4.0, PLAYER_RADIUS + 4.0)
	p.pos = p.pos.clamp(lo, hi)

	if bool(input.get("surge", false)) and energy >= SURGE_COST:
		_do_surge()
		if state != "combat":
			return

	var sw = int(input.get("switch_to", -1))
	if sw >= 0 and sw < 3 and sw != current_weapon and switch_cd <= 0.0:
		current_weapon = sw
		switch_cd = 0.16
		stats.switch_count += 1
		events.append({"type": "switch", "weapon": sw})

	if bool(input.get("reload", false)):
		_start_reload()

	var w = weapons[current_weapon]
	if bool(input.get("fire", false)) and float(p.dash_t) <= 0.0 and not overheated \
			and switch_cd <= 0.0 and float(w.fire_cd) <= 0.0 and float(w.reload_t) <= 0.0 and int(w.mag) > 0:
		_fire_current()

	# weapon cooldowns / reloads tick for all three so a stowed reload still finishes
	for i in range(3):
		var ww = weapons[i]
		ww.fire_cd = maxf(0.0, float(ww.fire_cd) - dt)
		if float(ww.reload_t) > 0.0:
			ww.reload_t = maxf(0.0, float(ww.reload_t) - dt)
			if float(ww.reload_t) <= 0.0:
				ww.reload_t = 0.0
				ww.mag = int(ww.mag_size)
				events.append({"type": "reloaded", "weapon": i})

	heat_time += dt
	if overheated:
		overheat_t = maxf(0.0, overheat_t - dt)
		heat = HEAT_MAX * overheat_t / OVERHEAT_TIME
		if overheat_t <= 0.0:
			overheated = false
			heat = 0.0
			events.append({"type": "cooled"})
	elif heat_time >= COOL_DELAY:
		heat = maxf(0.0, heat - COOL_RATE * dt)

	if flare_t > 0.0:
		flare_t = maxf(0.0, flare_t - dt)
		if flare_t <= 0.0:
			events.append({"type": "flare_end"})

	if combo > 0 and combo_t > 0.0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 0
			combo_t = 0.0
			events.append({"type": "combo_end"})
	energy = clampf(energy, 0.0, SURGE_COST)


func _hurt_player(amount: float, _from_pos: Vector2 = Vector2.ZERO) -> void:
	if state != "combat":
		return
	if float(player.dash_t) > 0.0 or float(player.invuln_t) > 0.0:
		return
	player.hp = float(player.hp) - amount
	player.invuln_t = HIT_IFRAMES
	stats.damage_taken = float(stats.damage_taken) + amount
	events.append({"type": "hurt", "amount": amount, "pos": player.pos})
	if float(player.hp) <= 0.0:
		player.hp = 0.0
		if state == "combat":
			state = "defeat"
			events.append({"type": "defeat"})


func _victory() -> void:
	if state != "combat":
		return
	score += VICTORY_BONUS
	ebullets.clear()
	state = "victory"
	events.append({"type": "victory"})


# ================================================================ bullets
func _add_energy_for_weapon(wi: int) -> void:
	_add_energy(float(HIT_ENERGY[clampi(wi, 0, 2)]))


func _out_of_arena(pos: Vector2, margin: float) -> bool:
	return pos.x < ARENA.position.x - margin or pos.x > ARENA.end.x + margin \
		or pos.y < ARENA.position.y - margin or pos.y > ARENA.end.y + margin


func _tick_player_bullets(dt: float) -> void:
	var i = pbullets.size() - 1
	while i >= 0:
		if state != "combat":
			return
		var b = pbullets[i]
		b.pos = b.pos + b.vel * dt
		b.t = float(b.t) - dt
		var kill_bullet := false
		if float(b.t) <= 0.0 or _out_of_arena(b.pos, 30.0):
			kill_bullet = true
		else:
			for j in range(enemies.size()):
				var e = enemies[j]
				if e.dead or float(e.spawn_t) > 0.0:
					continue
				if String(e.kind) == "hoarfrost" and float(e.shift_inv) > 0.0:
					continue
				if b.pos.distance_to(e.pos) > float(b.r) + float(e.radius):
					continue
				if b.hit.has(e.id):
					continue
				b.hit.append(e.id)
				var dmg = float(b.dmg) * (FLARE_DAMAGE_MULT if flare_t > 0.0 else 1.0)
				e.hp = float(e.hp) - dmg
				e.hit_flash = 0.12
				stats.hits += 1
				_add_energy_for_weapon(int(b.wi))
				if float(e.hp) <= 0.0:
					_kill_enemy(e)
					if state != "combat":
						kill_bullet = true
						break
				b.pierce = int(b.pierce) - 1
				if int(b.pierce) < 0:
					kill_bullet = true
					break
		if kill_bullet:
			pbullets.remove_at(i)
		i -= 1


func _tick_enemy_bullets(dt: float) -> void:
	var i = ebullets.size() - 1
	while i >= 0:
		if state != "combat":
			return
		var b = ebullets[i]
		b.pos = b.pos + b.vel * dt
		b.t = float(b.t) - dt
		if float(b.t) <= 0.0 or _out_of_arena(b.pos, 70.0):
			ebullets.remove_at(i)
			i -= 1
			continue
		if b.pos.distance_to(player.pos) <= float(b.r) + PLAYER_RADIUS:
			if float(player.dash_t) <= 0.0 and float(player.invuln_t) <= 0.0:
				ebullets.remove_at(i)
				_hurt_player(float(b.dmg), b.pos)
				i -= 1
				continue
		i -= 1


func _tick_zones(dt: float) -> void:
	var i = zones.size() - 1
	while i >= 0:
		var z = zones[i]
		z.t = float(z.t) - dt
		if float(z.t) <= 0.0:
			zones.remove_at(i)
		i -= 1


# ================================================================ spawning
func _spawn_pos(min_dist: float = 250.0) -> Vector2:
	var x0 = ARENA.position.x + 34.0
	var x1 = ARENA.end.x - 34.0
	var y0 = ARENA.position.y + 34.0
	var y1 = ARENA.end.y - 34.0
	for _attempt in range(20):
		var edge = rng.randi_range(0, 3)
		var p = Vector2.ZERO
		match edge:
			0: p = Vector2(rng.randf_range(x0, x1), y0)
			1: p = Vector2(rng.randf_range(x0, x1), y1)
			2: p = Vector2(x0, rng.randf_range(y0, y1))
			_: p = Vector2(x1, rng.randf_range(y0, y1))
		if p.distance_to(player.pos) >= min_dist:
			return p
	return Vector2(x1, y0)


func _spawn_enemy(kind: String, pos: Vector2, ai: bool = true, hp_override: float = -1.0, telegraph: float = 0.0) -> Dictionary:
	if not ENEMY_BASE.has(kind):
		return {}
	var base: Dictionary = ENEMY_BASE[kind]
	var hp_mult := 1.0
	var dmg_mult := 1.0
	if not sandbox and wave >= 1 and kind != "hoarfrost":
		hp_mult = 1.0 + 0.055 * float(wave - 1)
		dmg_mult = 1.0 + 0.030 * float(wave - 1)
	var max_hp = float(base.hp) * hp_mult
	if kind == "hoarfrost":
		max_hp = BOSS_HP
		hp_mult = 1.0
		dmg_mult = 1.0
	if hp_override > 0.0:
		max_hp = hp_override
	var e := {
		"id": next_id, "kind": kind, "pos": pos, "vel": Vector2.ZERO,
		"hp": max_hp, "max_hp": max_hp, "radius": float(base.radius),
		"speed": float(base.speed), "touch": float(base.touch) * dmg_mult,
		"dmg_mult": dmg_mult, "ai": ai, "age": 0.0, "spawn_t": maxf(0.0, telegraph),
		"touch_cd": 0.0, "hit_flash": 0.0, "dead": false, "windup": 0.0,
		"attack_t": 0.7 + rng.randf_range(0.0, 0.5), "lat": 0.0,
	}
	next_id += 1
	match kind:
		"archer":
			e.attack_t = 0.8 + rng.randf_range(0.0, 0.5)
		"bulwark":
			e.attack_t = 0.6
		"weaver":
			e.zone_t = 1.4
			e.shot_t = 1.1
		"drifter":
			e.windup = 0.0
		"stalker":
			e.tp_t = 0.9 + rng.randf_range(0.0, 0.8)
			e.lunge_t = 0.0
			e.lunge_dir = Vector2.ZERO
		"hoarfrost":
			e.phase = 1
			e.shift_inv = 0.0
			e.t_fan = 0.9
			e.t_spiral = 0.6
			e.t_ring = 3.0
			e.t_summon = 4.5
			e.spiral_angle = 0.0
	enemies.append(e)
	if kind == "hoarfrost":
		boss = e
	return e


func debug_spawn(kind: String, pos: Vector2, ai: bool = true, hp_override: float = -1.0) -> int:
	if not ENEMY_BASE.has(kind):
		return -1
	var e = _spawn_enemy(kind, pos, ai, hp_override, 0.0)
	if e.is_empty():
		return -1
	return int(e.id)


func _spawn_wave_group(kind: String) -> void:
	if kind == "hoarfrost":
		_spawn_enemy(kind, Vector2(640.0, 240.0), true, -1.0, 1.1)
		events.append({"type": "boss_spawn"})
	else:
		_spawn_enemy(kind, _spawn_pos(), true, -1.0, 0.75)


func _boss_add(kind: String) -> void:
	if not ENEMY_BASE.has(kind) or kind == "hoarfrost":
		return
	_spawn_enemy(kind, _spawn_pos(220.0), true, -1.0, 0.7)


func _cleanup_dead() -> void:
	var i = enemies.size() - 1
	while i >= 0:
		var e = enemies[i]
		if e.dead:
			if not boss.is_empty() and int(boss.id) == int(e.id):
				boss = {}
			enemies.remove_at(i)
		elif float(e.hp) <= 0.0:
			_kill_enemy(e)
			if not boss.is_empty() and int(boss.id) == int(e.id):
				boss = {}
			enemies.remove_at(i)
		i -= 1


func _kill_enemy(e: Dictionary) -> void:
	if e.dead:
		return
	e.dead = true
	var kind = String(e.kind)
	kills += 1
	stats.kills_by_kind[kind] = int(stats.kills_by_kind.get(kind, 0)) + 1
	combo += 1
	combo_t = COMBO_WINDOW + float(mods.combo_window_bonus)
	best_combo = maxi(best_combo, combo)
	var mult = 1.0 + 0.1 * float(mini(combo, COMBO_MAX_MULT))
	var gain = float(ENEMY_BASE[kind].score) * mult
	score += int(round(gain))
	_add_energy(KILL_ENERGY)
	if float(mods.siphon) > 0.0:
		player.hp = minf(float(player.max_hp), float(player.hp) + float(mods.siphon))
	events.append({"type": "kill", "pos": e.pos, "kind": kind, "gain": int(round(gain)), "combo": combo})
	if kind == "hoarfrost":
		if not sandbox:
			_victory()


# ================================================================ wave director
func _tick_wave_director() -> void:
	while not spawn_queue.is_empty() and float(spawn_queue[0].t) <= wave_time:
		var g = spawn_queue.pop_front()
		_spawn_wave_group(String(g.kind))
		if state != "combat":
			return
	if spawn_queue.is_empty() and enemies.is_empty():
		if wave >= BOSS_WAVE:
			return
		_wave_cleared()


func _wave_cleared() -> void:
	stats.wave_clears += 1
	score += WAVE_CLEAR_BONUS * wave
	player.hp = minf(float(player.max_hp), float(player.hp) + WAVE_CLEAR_HEAL)
	combo = 0
	combo_t = 0.0
	flare_t = 0.0
	heat = 0.0
	heat_time = 0.0
	overheated = false
	overheat_t = 0.0
	switch_cd = 0.0
	ebullets.clear()
	pbullets.clear()
	zones.clear()
	for w in weapons:
		w.reload_t = 0.0
		w.fire_cd = 0.0
		w.mag = int(w.mag_size)
	_roll_upgrade_offer()
	state = "upgrade"
	events.append({"type": "wave_clear", "wave": wave, "bonus": WAVE_CLEAR_BONUS * wave})


# ================================================================ enemy bullets
func _ebullet(pos: Vector2, vel: Vector2, dmg: float, r: float = 6.0, life: float = 3.2) -> void:
	ebullets.append({"pos": pos, "vel": vel, "dmg": dmg, "r": r, "t": life})
	stats.enemy_shots += 1


func _radial(center: Vector2, count: int, speed: float, dmg: float, offset: float = 0.0, r: float = 6.0, life: float = 3.2, spawn_r: float = 10.0) -> void:
	for k in range(count):
		var a = offset + TAU * float(k) / float(count)
		var d = Vector2.from_angle(a)
		_ebullet(center + d * spawn_r, d * speed, dmg, r, life)


func _fan(center: Vector2, aim_dir: Vector2, count: int, spread: float, speed: float, dmg: float, r: float = 6.0) -> void:
	var base = aim_dir.angle()
	if aim_dir.length() < 0.01:
		base = 0.0
	for k in range(count):
		var a = base
		if count > 1:
			a = base + (float(k) / float(count - 1) - 0.5) * spread
		var d = Vector2.from_angle(a)
		_ebullet(center + d * 22.0, d * speed, dmg, r, 3.2)


# ================================================================ enemies
func _clamp_enemy(e: Dictionary) -> void:
	var inset = float(e.radius) + 4.0
	e.pos = e.pos.clamp(ARENA.position + Vector2(inset, inset), ARENA.end - Vector2(inset, inset))


func _touch_player(e: Dictionary, dmg: float) -> void:
	if dmg <= 0.0 or float(e.touch_cd) > 0.0:
		return
	if e.pos.distance_to(player.pos) <= float(e.radius) + PLAYER_RADIUS + 2.0:
		e.touch_cd = 0.7
		_hurt_player(dmg, e.pos)


func _tick_enemies(dt: float) -> void:
	var i = 0
	while i < enemies.size():
		if state != "combat":
			break
		var e = enemies[i]
		i += 1
		if e.dead:
			continue
		e.age = float(e.age) + dt
		if float(e.spawn_t) > 0.0:
			e.spawn_t = maxf(0.0, float(e.spawn_t) - dt)
			continue
		e.touch_cd = maxf(0.0, float(e.touch_cd) - dt)
		e.hit_flash = maxf(0.0, float(e.hit_flash) - dt)
		if not bool(e.ai):
			continue
		match String(e.kind):
			"skitter": _ai_skitter(e, dt)
			"archer": _ai_archer(e, dt)
			"bulwark": _ai_bulwark(e, dt)
			"weaver": _ai_weaver(e, dt)
			"drifter": _ai_drifter(e, dt)
			"stalker": _ai_stalker(e, dt)
			"hoarfrost": _ai_hoarfrost(e, dt)


func _ai_skitter(e: Dictionary, dt: float) -> void:
	var d: Vector2 = player.pos - e.pos
	var dist = maxf(d.length(), 0.001)
	var dir = d / dist
	var wob = dir.orthogonal() * sin(float(e.age) * 6.0 + float(e.id) * 1.7) * 0.35
	e.vel = (dir + wob).normalized() * float(e.speed)
	e.pos = e.pos + e.vel * dt
	_clamp_enemy(e)
	_touch_player(e, float(e.touch))


func _ai_archer(e: Dictionary, dt: float) -> void:
	if float(e.windup) > 0.0:
		e.windup = float(e.windup) - dt
		e.vel = Vector2.ZERO
		if float(e.windup) <= 0.0:
			var aim: Vector2 = player.pos - e.pos
			if aim.length() < 0.01:
				aim = Vector2.RIGHT
			var fan = 3 if (not sandbox and wave >= 5) else 1
			_fan(e.pos, aim.normalized(), fan, 0.22, 340.0, 10.0 * float(e.dmg_mult), 6.0)
			e.attack_t = 1.35 + rng.randf_range(0.0, 0.25)
		return
	var d: Vector2 = player.pos - e.pos
	var dist = maxf(d.length(), 0.001)
	var dir = d / dist
	var side = dir.orthogonal() * (1.0 if int(e.id) % 2 == 0 else -1.0)
	var radial := 0.0
	if dist < 250.0:
		radial = -1.0
	elif dist > 370.0:
		radial = 1.0
	e.vel = (dir * radial + side * 0.55) * float(e.speed)
	e.pos = e.pos + e.vel * dt
	_clamp_enemy(e)
	e.attack_t = float(e.attack_t) - dt
	if float(e.attack_t) <= 0.0:
		e.windup = 0.40


func _ai_bulwark(e: Dictionary, dt: float) -> void:
	var d: Vector2 = player.pos - e.pos
	var dist = maxf(d.length(), 0.001)
	var dir = d / dist
	if float(e.windup) > 0.0:
		e.windup = float(e.windup) - dt
		e.vel = Vector2.ZERO
		if float(e.windup) <= 0.0:
			_radial(e.pos, 10, 240.0, 10.0 * float(e.dmg_mult), 0.0, 6.5, 3.0, 16.0)
			events.append({"type": "slam", "pos": e.pos})
			e.attack_t = 2.5
	else:
		e.vel = dir * float(e.speed)
		e.pos = e.pos + e.vel * dt
		_clamp_enemy(e)
		e.attack_t = float(e.attack_t) - dt
		if dist < 125.0 and float(e.attack_t) <= 0.0:
			e.windup = 0.55
		elif dist >= 125.0:
			e.attack_t = maxf(float(e.attack_t), 0.5)
	_touch_player(e, float(e.touch))


func _ai_weaver(e: Dictionary, dt: float) -> void:
	var d: Vector2 = player.pos - e.pos
	var dist = maxf(d.length(), 0.001)
	var dir = d / dist
	var side = dir.orthogonal() * (1.0 if int(e.id) % 2 == 0 else -1.0)
	var radial := 0.0
	if dist < 270.0:
		radial = -1.0
	elif dist > 390.0:
		radial = 1.0
	e.vel = (dir * radial + side * 0.6) * float(e.speed)
	e.pos = e.pos + e.vel * dt
	_clamp_enemy(e)
	e.zone_t = float(e.zone_t) - dt
	if float(e.zone_t) <= 0.0:
		zones.append({"pos": player.pos, "r": 80.0, "radius": 80.0, "t": 3.6, "life": 3.6})
		e.zone_t = 4.2
		events.append({"type": "zone", "pos": player.pos})
	e.shot_t = float(e.shot_t) - dt
	if float(e.shot_t) <= 0.0:
		var aim: Vector2 = player.pos - e.pos
		_fan(e.pos, aim.normalized() if aim.length() > 0.01 else Vector2.RIGHT, 3, 0.30, 235.0, 8.0 * float(e.dmg_mult), 6.0)
		e.shot_t = 2.4
	_touch_player(e, float(e.touch))


func _ai_drifter(e: Dictionary, dt: float) -> void:
	var d: Vector2 = player.pos - e.pos
	var dist = maxf(d.length(), 0.001)
	var dir = d / dist
	if float(e.windup) > 0.0:
		e.windup = float(e.windup) - dt
		e.vel = Vector2.ZERO
		if float(e.windup) <= 0.0:
			_radial(e.pos, 10, 255.0, 10.0 * float(e.dmg_mult), 0.0, 6.5, 3.0, 14.0)
			if e.pos.distance_to(player.pos) < 92.0:
				_hurt_player(16.0 * float(e.dmg_mult), e.pos)
			events.append({"type": "explode", "pos": e.pos})
			e.dead = true
		return
	var boost = 1.0 + minf(float(e.age), 2.0) / 2.0 * 0.5
	e.vel = dir * float(e.speed) * boost
	e.pos = e.pos + e.vel * dt
	_clamp_enemy(e)
	if float(e.age) >= 2.0:
		e.windup = 0.6


func _ai_stalker(e: Dictionary, dt: float) -> void:
	if float(e.windup) > 0.0:
		e.windup = float(e.windup) - dt
		e.vel = Vector2.ZERO
		if float(e.windup) <= 0.0:
			var ang = rng.randf_range(0.0, TAU)
			var dest = player.pos + Vector2.from_angle(ang) * 170.0
			dest = dest.clamp(ARENA.position + Vector2(30.0, 30.0), ARENA.end - Vector2(30.0, 30.0))
			events.append({"type": "blink", "pos": e.pos, "to": dest})
			e.pos = dest
			var ldir: Vector2 = player.pos - e.pos
			e.lunge_dir = ldir.normalized() if ldir.length() > 0.01 else Vector2.RIGHT
			e.lunge_t = 0.5
			e.tp_t = 3.0
		return
	if float(e.lunge_t) > 0.0:
		e.lunge_t = float(e.lunge_t) - dt
		e.vel = e.lunge_dir * 450.0
		e.pos = e.pos + e.vel * dt
		_clamp_enemy(e)
		if float(e.lunge_t) <= 0.0:
			e.tp_t = maxf(float(e.tp_t), 1.2)
	else:
		var d: Vector2 = player.pos - e.pos
		var dist = maxf(d.length(), 0.001)
		e.vel = (d / dist) * float(e.speed)
		e.pos = e.pos + e.vel * dt
		_clamp_enemy(e)
		e.tp_t = float(e.tp_t) - dt
		if float(e.tp_t) <= 0.0:
			e.windup = 0.35
	_touch_player(e, float(e.touch))


func _boss_shift(e: Dictionary, new_phase: int) -> void:
	e.phase = new_phase
	e.shift_inv = 0.95
	stats.boss_phases = new_phase - 1
	ebullets.clear()
	var count = 14 if new_phase == 2 else 20
	_radial(e.pos, count, 235.0, 10.0 * float(e.dmg_mult), 0.2, 7.0, 3.2, float(e.radius) + 8.0)
	e.t_fan = 1.2
	e.t_spiral = 0.8
	e.t_ring = 2.6
	e.t_summon = 4.0
	if new_phase == 2:
		_boss_add("skitter")
		_boss_add("skitter")
	else:
		_boss_add("drifter")
		_boss_add("drifter")
	events.append({"type": "boss_phase", "phase": new_phase})


func _ai_hoarfrost(e: Dictionary, dt: float) -> void:
	if int(e.phase) == 1 and float(e.hp) <= float(e.max_hp) * 0.66:
		_boss_shift(e, 2)
	elif int(e.phase) == 2 and float(e.hp) <= float(e.max_hp) * 0.33:
		_boss_shift(e, 3)
	var d: Vector2 = player.pos - e.pos
	var dist = maxf(d.length(), 0.001)
	var dir = d / dist
	if float(e.shift_inv) > 0.0:
		e.shift_inv = float(e.shift_inv) - dt
		e.vel = Vector2.ZERO
		_touch_player(e, float(e.touch))
		return
	var radial := 0.0
	if dist < 250.0:
		radial = -0.7
	elif dist > 380.0:
		radial = 1.0
	e.vel = dir * float(e.speed) * radial + dir.orthogonal() * float(e.speed) * 0.45 * sin(float(e.age) * 0.6)
	e.pos = e.pos + e.vel * dt
	_clamp_enemy(e)
	var dmgm = float(e.dmg_mult)
	var aim: Vector2 = player.pos - e.pos
	if aim.length() < 0.01:
		aim = Vector2.RIGHT
	aim = aim.normalized()
	var ph = int(e.phase)
	if ph == 1:
		e.t_fan = float(e.t_fan) - dt
		if float(e.t_fan) <= 0.0:
			_fan(e.pos, aim, 5, 0.5, 315.0, 12.0 * dmgm, 7.0)
			e.t_fan = 1.20
		e.t_summon = float(e.t_summon) - dt
		if float(e.t_summon) <= 0.0:
			e.t_summon = 6.5
			_boss_add("skitter")
			_boss_add("skitter")
	elif ph == 2:
		e.t_spiral = float(e.t_spiral) - dt
		if float(e.t_spiral) <= 0.0:
			var a = float(e.spiral_angle)
			for k in range(2):
				var aa = a + PI * float(k)
				_ebullet(e.pos + Vector2.from_angle(aa) * (float(e.radius) + 8.0), Vector2.from_angle(aa) * 275.0, 10.0 * dmgm, 6.5, 3.4)
			e.spiral_angle = a + 0.24
			e.t_spiral = 0.125
		e.t_ring = float(e.t_ring) - dt
		if float(e.t_ring) <= 0.0:
			_radial(e.pos, 18, 255.0, 11.0 * dmgm, float(e.id) * 0.37, 7.0, 3.4, float(e.radius) + 8.0)
			e.t_ring = 4.8
		e.t_fan = float(e.t_fan) - dt
		if float(e.t_fan) <= 0.0:
			_fan(e.pos, aim, 3, 0.30, 325.0, 11.0 * dmgm, 6.5)
			e.t_fan = 2.5
		e.t_summon = float(e.t_summon) - dt
		if float(e.t_summon) <= 0.0:
			e.t_summon = 8.0
			_boss_add("archer")
			_boss_add("skitter")
			_boss_add("skitter")
	else:
		e.t_spiral = float(e.t_spiral) - dt
		if float(e.t_spiral) <= 0.0:
			var a = float(e.spiral_angle)
			for k in range(3):
				var aa = a + TAU * float(k) / 3.0
				_ebullet(e.pos + Vector2.from_angle(aa) * (float(e.radius) + 8.0), Vector2.from_angle(aa) * 300.0, 11.0 * dmgm, 6.5, 3.2)
			e.spiral_angle = a + 0.31
			e.t_spiral = 0.11
		e.t_ring = float(e.t_ring) - dt
		if float(e.t_ring) <= 0.0:
			_radial(e.pos, 22, 275.0, 12.0 * dmgm, 0.4, 7.0, 3.4, float(e.radius) + 8.0)
			e.t_ring = 4.2
		e.t_fan = float(e.t_fan) - dt
		if float(e.t_fan) <= 0.0:
			_fan(e.pos, aim, 7, 1.05, 335.0, 12.0 * dmgm, 6.5)
			e.t_fan = 2.2
		e.t_summon = float(e.t_summon) - dt
		if float(e.t_summon) <= 0.0:
			e.t_summon = 9.0
			_boss_add("drifter")
			_boss_add("drifter")
			_boss_add("archer")
	_touch_player(e, float(e.touch))


# ================================================================ summaries
func compute_grade() -> String:
	if state != "victory":
		return "-"
	if score >= GRADE_S_SCORE and float(player.hp) >= GRADE_S_HP:
		return "S"
	if score >= GRADE_A_SCORE:
		return "A"
	if score >= GRADE_B_SCORE:
		return "B"
	return "C"


func wave_total() -> int:
	return WAVE_COUNT


func active_enemy_count() -> int:
	var n = 0
	for e in enemies:
		if not e.dead and float(e.spawn_t) <= 0.0:
			n += 1
	return n


func snapshot() -> Dictionary:
	var es: Array = []
	for e in enemies:
		es.append([
			String(e.kind), snappedf(float(e.pos.x), 0.01), snappedf(float(e.pos.y), 0.01),
			snappedf(float(e.hp), 0.01), int(e.phase) if e.has("phase") else 0,
		])
	var boss_hp := -1.0
	if not boss.is_empty():
		boss_hp = snappedf(float(boss.hp), 0.01)
	return {
		"state": state, "wave": wave, "wave_time": snappedf(wave_time, 0.001),
		"run_time": snappedf(run_time, 0.001), "kills": kills, "score": score,
		"combo": combo, "combo_t": snappedf(combo_t, 0.01), "energy": snappedf(energy, 0.01),
		"heat": snappedf(heat, 0.01), "hp": snappedf(float(player.hp), 0.01),
		"px": snappedf(float(player.pos.x), 0.01), "py": snappedf(float(player.pos.y), 0.01),
		"weapon": current_weapon, "enemies": es, "ebullets": ebullets.size(),
		"pbullets": pbullets.size(), "upgrades": upgrades.duplicate(),
		"mag": int(weapons[current_weapon].mag), "boss_hp": boss_hp,
	}


func digest() -> String:
	return JSON.stringify(snapshot()).sha256_text()


func result_summary() -> Dictionary:
	return {
		"state": state, "wave": wave, "wave_name": wave_name, "kills": kills, "score": score,
		"best_combo": best_combo, "hp": snappedf(float(player.hp), 0.1),
		"max_hp": snappedf(float(player.max_hp), 0.1),
		"time": snappedf(run_time, 0.01), "grade": compute_grade(),
		"upgrades": upgrades.duplicate(), "seed": seed_value_used,
		"stats": stats.duplicate(true),
	}
