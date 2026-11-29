class_name TowerSim
extends RefCounted
## Rules of "Пушистый штурм" (crowd shooter). Pure simulation in art-pixel units on a
## 168x240 field, stepped with a fixed dt, so it can be tested and balanced headless.
##
## The launcher at the bottom fires fluffies upward while the finger is held. Gates
## multiply or add fluffies that pass through them; ink walls absorb them. Fluffies fight
## ink blobs 1:1 and damage the tower at the top. Blobs that reach the bottom hurt the base.
## A full charge (released) fires one big fluffy.

const FIELD := Vector2(168, 240)
const LAUNCHER_Y := 226.0
const BASE_Y := 236.0
const TOWER_W := 40.0
const TOWER_BOTTOM := 40.0          # towers stand on y in [4, 40]
const STEER_Y := 62.0
const UNIT_SPEED := 62.0
const BIG_SPEED := 40.0
const ENEMY_SPEED := 20.0
const BIG_ENEMY_SPEED := 13.0
const FIRE_CD := 0.2
const CHARGE_MAX := 28
const MAX_UNITS := 260
const MAX_ENEMIES := 160

var level: Dictionary
var rng := RandomNumberGenerator.new()
var time := 0.0
var launcher_x := 84.0
var holding := false
var charge := 0
var fire_timer := 0.0
var towers: Array = []   # {id, x, hp, max, rect: Rect2, gate: Vector2}
var tower_hp := 0        # sum over towers (HUD and result)
var tower_max := 0
var base_hp := 0
var base_max := 0
var time_limit := 0.0
var units: Array = []     # {p: Vector2, hp, big, seen: {gate_id: true}}
var enemies: Array = []   # {p, hp, big}
var gates: Array = []     # {id, x0, x, y, w, op, value, range, speed, phase}
var walls: Array = []     # {x0, x, y, w, h, range, speed, phase}
var waves: Array = []     # [{t, n, big}] (sorted)
var _wave_i := 0
var _spawn_queue: Array = []   # [{at, big}]
var events: Array = []    # visual events for the screen: {kind, p}
var tower_damage := 0
var shots := 0
var state := "play"       # play | won | lost


func _init(level_cfg: Dictionary, seed_value := 0) -> void:
	level = level_cfg
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	var g: Dictionary = level.get("goal", {})
	var tlist: Array = level.get("towers", [])
	if tlist.is_empty():
		tlist = [{"x": 84, "hp": int(g.get("target", 50))}]
	for td in tlist:
		var x := float(td.x)
		towers.append({
			"id": towers.size(), "x": x, "hp": int(td.hp), "max": int(td.hp),
			"rect": Rect2(x - TOWER_W * 0.5, 4, TOWER_W, TOWER_BOTTOM - 4),
			"gate": Vector2(x, TOWER_BOTTOM),
		})
	_sum_towers()
	base_hp = int(level.get("base_hp", 10))
	base_max = base_hp
	time_limit = float(level.get("time_limit", 90))
	var i := 0
	for gd in level.get("gates", []):
		gates.append({
			"id": i, "x0": float(gd.x), "x": float(gd.x), "y": float(gd.y), "w": float(gd.get("w", 40)),
			"op": String(gd.op), "value": int(gd.value),
			"range": float(gd.get("range", 0)), "speed": float(gd.get("speed", 0)), "phase": float(gd.get("phase", 0)),
		})
		i += 1
	for wd in level.get("walls", []):
		walls.append({
			"x0": float(wd.x), "x": float(wd.x), "y": float(wd.y), "w": float(wd.w), "h": float(wd.get("h", 6)),
			"range": float(wd.get("range", 0)), "speed": float(wd.get("speed", 0)), "phase": float(wd.get("phase", 0)),
		})
	waves = level.get("waves", []).duplicate()
	waves.sort_custom(func(a, b): return float(a.t) < float(b.t))


var _ids := 0


func _next_id() -> int:
	_ids += 1
	return _ids


func _sum_towers() -> void:
	tower_hp = 0
	tower_max = 0
	for t in towers:
		tower_hp += maxi(0, int(t.hp))
		tower_max += int(t.max)


func alive_towers() -> Array:
	return towers.filter(func(t): return t.hp > 0)


func nearest_tower(x: float) -> Dictionary:
	var best: Dictionary = {}
	for t in towers:
		if t.hp > 0 and (best.is_empty() or absf(t.x - x) < absf(best.x - x)):
			best = t
	return best


func _spawn_gate() -> Vector2:
	var alive := alive_towers()
	if alive.is_empty():
		return Vector2(84, TOWER_BOTTOM)
	return alive[rng.randi_range(0, alive.size() - 1)].gate


func set_launcher(x: float) -> void:
	launcher_x = clampf(x, 10.0, FIELD.x - 10.0)


## Finger released: a full charge becomes one big fluffy.
func release() -> void:
	holding = false
	if charge >= CHARGE_MAX and state == "play":
		_spawn_unit(Vector2(launcher_x, LAUNCHER_Y - 8), true, {})
		charge = 0
		events.append({"kind": "big_shot", "p": Vector2(launcher_x, LAUNCHER_Y)})


func time_left() -> float:
	return maxf(0.0, time_limit - time)


func step(dt: float) -> void:
	if state != "play":
		return
	time += dt
	_move_obstacles()
	_spawn_enemies()
	if holding:
		fire_timer -= dt
		if fire_timer <= 0.0:
			fire_timer = FIRE_CD
			_spawn_unit(Vector2(launcher_x + rng.randf_range(-1.5, 1.5), LAUNCHER_Y - 8), false, {})
			shots += 1
			charge = mini(charge + 1, CHARGE_MAX)
	else:
		fire_timer = minf(fire_timer, 0.05)
	_move_units(dt)
	_move_enemies(dt)
	_fight()
	_sum_towers()
	if tower_hp <= 0:
		tower_hp = 0
		state = "won"
	elif base_hp <= 0:
		base_hp = 0
		state = "lost"
	elif time >= time_limit:
		state = "lost"


func _osc(o: Dictionary) -> float:
	if o.range <= 0.0:
		return o.x0
	return o.x0 + o.range * sin(time * o.speed + o.phase)


func _x_when_reached(o: Dictionary) -> float:
	if o.range <= 0.0:
		return o.x0
	var t: float = time + (LAUNCHER_Y - 8.0 - float(o.y)) / UNIT_SPEED
	return o.x0 + o.range * sin(t * o.speed + o.phase)


func _move_obstacles() -> void:
	for g in gates:
		g.x = _osc(g)
	for w in walls:
		w.x = _osc(w)


func _spawn_enemies() -> void:
	while _wave_i < waves.size() and float(waves[_wave_i].t) <= time:
		var wv: Dictionary = waves[_wave_i]
		for k in int(wv.get("n", 0)):
			_spawn_queue.append({"at": time + k * 0.22, "big": false})
		for k in int(wv.get("big", 0)):
			_spawn_queue.append({"at": time + 0.1 + k * 0.6, "big": true})
		_wave_i += 1
	var rest: Array = []
	for s in _spawn_queue:
		if s.at <= time and enemies.size() < MAX_ENEMIES:
			enemies.append({
				"p": _spawn_gate() + Vector2(rng.randf_range(-9, 9), rng.randf_range(0, 4)),
				"id": _next_id(),
				"hp": 12 if s.big else 1, "big": s.big,
			})
		else:
			rest.append(s)
	_spawn_queue = rest


func _spawn_unit(p: Vector2, big: bool, seen: Dictionary) -> bool:
	if units.size() >= MAX_UNITS:
		return false
	units.append({"p": p, "hp": 8 if big else 1, "big": big, "seen": seen.duplicate(), "prev_y": p.y, "id": _next_id()})
	return true


func _move_units(dt: float) -> void:
	var born: Array = []
	for u in units:
		if u.hp <= 0:
			continue
		var speed := BIG_SPEED if u.big else UNIT_SPEED
		var p: Vector2 = u.p
		var dir := Vector2(0, -1)
		if p.y < STEER_Y:
			var t := nearest_tower(p.x)
			if not t.is_empty():
				dir = (Vector2(t.x, TOWER_BOTTOM - 6) - p).normalized()
		u.prev_y = p.y
		p += dir * speed * dt
		p.x = clampf(p.x, 3, FIELD.x - 3)
		u.p = p
		for g in gates:
			if u.seen.has(g.id):
				continue
			if u.prev_y >= g.y and p.y < g.y and absf(p.x - g.x) <= g.w * 0.5:
				u.seen[g.id] = true
				var extra := 0
				if g.op == "mul":
					extra = (g.value - 1) * (3 if u.big else 1)
				elif g.op == "add":
					extra = g.value
				for k in extra:
					var off := Vector2(rng.randf_range(-g.w * 0.45, g.w * 0.45), rng.randf_range(-6, 0))
					var np := Vector2(clampf(g.x + off.x, 3, FIELD.x - 3), p.y + off.y)
					born.append({"p": np, "seen": u.seen})
				events.append({"kind": "gate", "p": Vector2(g.x, g.y), "id": g.id})
		for w in walls:
			var r := Rect2(w.x - w.w * 0.5, w.y - w.h * 0.5, w.w, w.h)
			if r.has_point(p):
				u.hp -= 1 if not u.big else 2
				if u.hp <= 0:
					events.append({"kind": "splat", "p": p})
				else:
					u.p.y = w.y + w.h * 0.5 + 1
		if u.hp > 0:
			for t in towers:
				if t.hp > 0 and t.rect.grow(-2).has_point(p):
					var dmg := mini(8 if u.big else 1, int(t.hp))
					t.hp -= dmg
					tower_damage += dmg
					u.hp = 0
					events.append({"kind": "tower_hit", "p": p, "tower": t.id})
					if t.hp <= 0:
						events.append({"kind": "tower_down", "p": t.gate, "tower": t.id})
					break
		if p.y < -4:
			u.hp = 0
	for b in born:
		_spawn_unit(b.p, false, b.seen)
	units = units.filter(func(u): return u.hp > 0)


func _move_enemies(dt: float) -> void:
	for e in enemies:
		var speed := BIG_ENEMY_SPEED if e.big else ENEMY_SPEED
		var p: Vector2 = e.p
		var target := Vector2(launcher_x, BASE_Y)
		var dir := (target - p)
		dir.x *= 0.8    # blobs head for the launcher, so they cross the fluffy stream
		p += dir.normalized() * speed * dt
		e.p = p
		if p.y >= BASE_Y:
			base_hp -= 3 if e.big else 1
			e.hp = 0
			events.append({"kind": "base_hit", "p": p})
	enemies = enemies.filter(func(e): return e.hp > 0)


func _fight() -> void:
	if units.is_empty() or enemies.is_empty():
		return
	for e in enemies:
		if e.hp <= 0:
			continue
		var er := 6.5 if e.big else 4.0
		for u in units:
			if u.hp <= 0:
				continue
			var ur := 6.5 if u.big else 4.0
			var d: Vector2 = u.p - e.p
			var rr := er + ur
			if absf(d.y) > rr or absf(d.x) > rr or d.length_squared() > rr * rr:
				continue
			var hit := mini(int(u.hp), int(e.hp))
			u.hp -= hit
			e.hp -= hit
			events.append({"kind": "pop", "p": (u.p + e.p) * 0.5})
			if e.hp <= 0:
				break
	units = units.filter(func(u): return u.hp > 0)
	enemies = enemies.filter(func(e): return e.hp > 0)


## Best x for the launcher right now: the column whose gates multiply the most and that
## no ink wall crosses (used by tests and QA autoplay).
func suggest_x() -> float:
	# defend first: blobs close to the base are met head-on
	var threat_x := 0.0
	var threat_w := 0.0
	for e in enemies:
		if e.p.y > 150.0:
			var w: float = (e.p.y - 150.0) * (3.0 if e.big else 1.0)
			threat_x += e.p.x * w
			threat_w += w
	if threat_w > 60.0:
		return threat_x / threat_w
	var best := FIELD.x * 0.5
	var best_v := -1.0
	var x := 10.0
	while x <= FIELD.x - 10.0:
		var v := column_value(x)
		if v > best_v + 0.01 or (absf(v - best_v) <= 0.01 and absf(x - launcher_x) < absf(best - launcher_x)):
			best_v = v
			best = x
		x += 4.0
	return best


## Value of shooting from column x, predicting where moving gates/walls will be when a
## fluffy fired now reaches them.
func column_value(x: float) -> float:
	for w in walls:
		if w.y > STEER_Y and absf(x - _x_when_reached(w)) <= w.w * 0.5 + 3.0:
			return 0.0
	var list := gates.filter(func(g): return absf(x - _x_when_reached(g)) <= g.w * 0.5 - 2.0)
	list.sort_custom(func(a, b): return a.y > b.y)
	var v := 1.0
	for g in list:
		if g.op == "mul":
			v *= g.value
		else:
			v += g.value
	return v
