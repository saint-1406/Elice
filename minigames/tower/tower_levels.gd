class_name TowerLevels
extends RefCounted
## Procedural levels for "Пушистый штурм". Level n (1-based) is fully determined by n and
## data/levels/tower_gen.json.
##
## Layout: 1–4 rows of gates built from patterns (wide, pair, triple, mover, offset), ink
## walls from level 4, moving parts more often as n grows, two towers from `two_towers_from`.
## Tower HP is not hand-tuned: the generator asks TowerSim how much a good column multiplies
## a shot on average and sizes the towers so the fight lasts `target_time(n)` seconds.

const ADJ := ["Тихая", "Липкая", "Чернильная", "Ветреная", "Звёздная", "Хитрая", "Шумная", "Туманная", "Пёстрая", "Лунная"]
const NOUN := ["тропа", "переправа", "площадь", "крепость", "застава", "долина", "лестница", "арка", "пристань", "башенка"]
const BOSS := ["Логово клякс", "Чернильный бастион", "Замок кляксы-короля", "Последний рубеж", "Клякс-цитадель"]


static func make(n: int, cfg: Dictionary) -> Dictionary:
	var rng := Rewards.level_rng("tower", n)
	var boss: bool = n % int(cfg.get("boss_every", 5)) == 0
	var two: bool = n >= int(cfg.get("two_towers_from", 4)) and (boss or rng.randf() < 0.5)
	var gates: Array = []
	var walls: Array = []
	for attempt in 12:
		gates = _gates(n, rng)
		walls = _walls(n, rng, gates)
		if _avg_value(gates, walls) >= 2.0:
			break
	if _avg_value(gates, walls) < 2.0:
		walls = []
		gates.append({"op": "mul", "value": 2, "x": 84, "y": 200, "w": 60})
	var value := _avg_value(gates, walls)
	var target_t := Rewards.curve(cfg.get("target_time", {}), n)
	var eff := float(cfg.get("efficiency", 0.55))
	# Budget: the crowd produces `power` fluffies per second; a share of it is spent on
	# blob waves, the rest reaches the towers.
	var power := minf(value / TowerSim.FIRE_CD, float(cfg.get("dps_cap", 130)))
	var share := minf(0.32, 0.15 + 0.01 * n) + (0.02 if boss else 0.0)
	# Blobs that slip past the gates meet the raw, not yet multiplied stream (5/s), so the
	# flow is capped near the launcher's own rate.
	var enemy_flow := minf(power * share, minf(4.2, 2.6 + 0.08 * n))
	var tower_dps := maxf(2.0, power * eff - enemy_flow)
	# hp_scale: a good player beats the static estimate more and more as layouts get richer
	var k := Rewards.curve(cfg.get("hp_scale", {"start": 1.0}), n)
	var total := int(round(tower_dps * target_t * k * (1.12 if boss else 1.0) / 10.0)) * 10
	total = maxi(total, 60)
	var tw: Array = []
	if two:
		tw = [{"x": 50, "hp": total / 2}, {"x": 118, "hp": total - total / 2}]
	else:
		tw = [{"x": 84, "hp": total}]
	var time_limit := int(Rewards.curve(cfg.get("time_limit", {}), n))
	var title: String = BOSS[(n / 5 - 1) % BOSS.size()] if boss else "%s %s" % [ADJ[rng.randi() % ADJ.size()], NOUN[rng.randi() % NOUN.size()]]
	return {
		"id": "%s%d" % [cfg.get("id_prefix", "tw_"), n],
		"name": "Уровень %d" % n,
		"title": title,
		"subtitle": "«%s» · %s %d · %d с" % [title, "башни" if two else "башня", total, time_limit],
		"goal": {"type": "destroy", "target": total},
		"towers": tw,
		"base_hp": int(Rewards.curve(cfg.get("base_hp", {}), n)),
		"time_limit": time_limit,
		"gates": gates,
		"walls": walls,
		"waves": _waves(n, boss, time_limit, enemy_flow),
		"boss": boss,
		"reward": Rewards.level_reward(cfg.get("reward", {}), n, boss, 1.5 if boss else 1.0),
	}


static func _gates(n: int, rng: RandomNumberGenerator) -> Array:
	var rows := clampi(1 + n / 3, 1, 4)
	var out: Array = []
	var patterns := ["wide", "pair", "offset"]
	if n >= 2: patterns.append("triple")
	if n >= 3: patterns.append("mover")
	for r in rows:
		var y := 150.0 if rows == 1 else lerpf(196.0, 96.0, float(r) / (rows - 1))
		var pat: String = patterns[rng.randi() % patterns.size()]
		if r == 0 and n <= 2:
			pat = "wide"
		var move_p := minf(0.65, 0.07 * n)
		match pat:
			"wide":
				out.append(_gate(rng, n, 84, y, rng.randf_range(48, 62), move_p * 0.5, false))
			"pair":
				out.append(_gate(rng, n, 44, y, 40, 0.0, false))
				out.append(_gate(rng, n, 124, y, 40, 0.0, true))
			"triple":
				out.append(_gate(rng, n, 30, y, 34, 0.0, true))
				out.append(_gate(rng, n, 84, y, 34, 0.0, false))
				out.append(_gate(rng, n, 138, y, 34, 0.0, true))
			"mover":
				out.append(_gate(rng, n, 84, y, rng.randf_range(30, 38), 1.0, false))
			"offset":
				out.append(_gate(rng, n, rng.randf_range(34, 134), y, 40, move_p, false))
	return out


static func _gate(rng: RandomNumberGenerator, n: int, x: float, y: float, w: float, move_p: float, prefer_add: bool) -> Dictionary:
	var g := {"x": snappedf(x, 1), "y": snappedf(y, 1), "w": snappedf(w, 1)}
	var r := rng.randf()
	if prefer_add and r < 0.6:
		g.op = "add"
		g.value = rng.randi_range(2, 3 + mini(n / 2, 7))
	elif n >= 4 and r > 0.82:
		g.op = "mul"
		g.value = 4 if n >= 9 and rng.randf() < 0.3 else 3
	else:
		g.op = "mul"
		g.value = 2
	if rng.randf() < move_p:
		g.range = snappedf(rng.randf_range(24, minf(56, 80 - w * 0.5)), 1)
		g.speed = snappedf(rng.randf_range(0.8, 1.2 + 0.03 * n), 0.05)
		g.phase = snappedf(rng.randf_range(0, TAU), 0.01)
	return g


static func _walls(n: int, rng: RandomNumberGenerator, gates: Array) -> Array:
	if n < 4:
		return []
	var out: Array = []
	var count := mini(3, (n - 1) / 3)
	var ys: Array = []
	for g in gates:
		if not ys.has(g.y):
			ys.append(g.y)
	for i in count:
		var y: float = ys[rng.randi() % ys.size()] - rng.randf_range(16, 24)
		if y < TowerSim.STEER_Y + 8:
			continue
		var w := {"x": snappedf(rng.randf_range(34, 134), 1), "y": snappedf(y, 1), "w": snappedf(rng.randf_range(26, 56), 1), "h": 6}
		if rng.randf() < minf(0.6, 0.06 * n):
			w.range = snappedf(rng.randf_range(18, 44), 1)
			w.speed = snappedf(rng.randf_range(0.8, 1.6), 0.05)
			w.phase = snappedf(rng.randf_range(0, TAU), 0.01)
		out.append(w)
	return out


## How many fluffies one shot becomes for a player who picks the best column and mostly
## stays there: the best over x of the time-average value of column x. Moving gates and
## walls lower it, which is what a real player feels.
static func _avg_value(gates: Array, walls: Array) -> float:
	var sim := TowerSim.new({"goal": {"target": 1}, "gates": gates, "walls": walls, "waves": []}, 1)
	var cols := []
	var x := 10.0
	while x <= TowerSim.FIELD.x - 10.0:
		cols.append(0.0)
		x += 4.0
	var samples := 0
	var t := 0.0
	while t < 12.0:
		sim.time = t
		sim._move_obstacles()
		for i in cols.size():
			cols[i] += sim.column_value(10.0 + i * 4.0)
		samples += 1
		t += 0.5
	var best := 0.0
	for v in cols:
		best = maxf(best, v / samples)
	return best


## Waves spend an enemy-HP budget of `flow` per second, ramping from 60% to 120% over
## the level. From level 6 a fifth of it comes as big blobs (12 HP each).
static func _waves(n: int, boss: bool, duration: int, flow: float) -> Array:
	var out: Array = []
	var every := maxf(3.6, 5.2 - 0.08 * n)
	var big_part := 0.0 if n < 6 else 0.2
	var t := 4.0
	var carry := 0.0
	while t < duration:
		var ramp := lerpf(0.6, 1.2, clampf(t / float(duration), 0.0, 1.0))
		var hp := flow * every * ramp + carry
		var big := int(floor(hp * big_part / 12.0)) if t >= 10.0 else 0
		var small := int(floor(hp - big * 12))
		carry = hp - big * 12 - small
		out.append({"t": snappedf(t, 0.1), "n": maxi(1, small), "big": big})
		t += every
	return out
