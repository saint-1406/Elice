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
