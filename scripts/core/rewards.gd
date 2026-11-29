class_name Rewards
extends RefCounted
## Pure reward rules shared by every mini-game: XP curve and item drops.
## A level config carries {"reward": {"xp": int, "drop_chance": float, "items": [ids]}}.

const DEFAULT_DROP_CHANCE := 0.5


## XP needed to go from `level` to `level + 1`.
static func xp_for_next(level: int) -> int:
	return 60 + 40 * (level - 1)


## Returns {level, into, need} for a total XP amount.
static func level_info(total_xp: int) -> Dictionary:
	var level := 1
	var rest := total_xp
	while rest >= xp_for_next(level):
		rest -= xp_for_next(level)
		level += 1
	return {"level": level, "into": rest, "need": xp_for_next(level)}


## Rolls the reward for a won level.
## override: "" (normal), "always" or "never" — used for QA builds only.
static func roll(level_cfg: Dictionary, owned: Array, rng: RandomNumberGenerator, override := "") -> Dictionary:
	var reward: Dictionary = level_cfg.get("reward", {})
	var chance: float = float(reward.get("drop_chance", DEFAULT_DROP_CHANCE))
	var candidates: Array = []
	for id in reward.get("items", []):
		if not owned.has(id) and not candidates.has(id):
			candidates.append(id)
	var roll_value := rng.randf()
	var hit := roll_value < chance
	if override == "always":
		hit = true
	elif override == "never":
		hit = false
	var item := ""
	if hit and not candidates.is_empty():
		item = candidates[rng.randi_range(0, candidates.size() - 1)]
	return {
		"xp": int(reward.get("xp", 0)),
		"item": item,
		"drop_chance": chance,
		"drop_hit": hit,
		"pool_exhausted": candidates.is_empty(),
	}


## Reward block for procedurally generated level `n` (1-based) from a generator config:
## {xp_base, xp_per_level, xp_max, drop_chance, boss_drop_chance, pools: [{from_level, items}]}.
## Every pool unlocked by level n is offered; Rewards.roll() then prefers unowned items.
static func level_reward(rcfg: Dictionary, n: int, boss := false, xp_mult := 1.0) -> Dictionary:
	var xp := mini(int(rcfg.get("xp_base", 40)) + int(rcfg.get("xp_per_level", 5)) * (n - 1), int(rcfg.get("xp_max", 200)))
	var items: Array = []
	for pool in rcfg.get("pools", []):
		if n >= int(pool.get("from_level", 1)):
			for id in pool.get("items", []):
				if not items.has(id):
					items.append(id)
	return {
		"xp": int(round(xp * xp_mult)),
		"drop_chance": float(rcfg.get("boss_drop_chance", 0.7) if boss else rcfg.get("drop_chance", DEFAULT_DROP_CHANCE)),
		"items": items,
	}


## Stable per-level RNG so level N is always the same level.
static func level_rng(game_id: String, n: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s:%d:elice" % [game_id, n])
	return r


static func curve(c: Dictionary, n: int) -> float:
	var v := float(c.get("start", 0)) + float(c.get("step", 0)) * (n - 1)
	if c.has("max"):
		v = minf(v, float(c.max))
	if c.has("min"):
		v = maxf(v, float(c.min))
	return v
