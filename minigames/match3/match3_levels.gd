class_name Match3Levels
extends RefCounted
## Procedural levels for "Три в ряд". Level n (1-based) is fully determined by n and
## data/levels/match3_gen.json: points-per-move grows along a curve, move limits rotate,
## every `boss_every`-th level is longer, harder and pays more.


static func make(n: int, cfg: Dictionary) -> Dictionary:
	var rng := Rewards.level_rng("match3", n)
	var boss: bool = n % int(cfg.get("boss_every", 5)) == 0
	var moves_cycle: Array = cfg.get("moves", [20])
	var moves := int(moves_cycle[(n - 1) % moves_cycle.size()])
	var ppm := Rewards.curve(cfg.get("points_per_move", {}), n) * rng.randf_range(0.95, 1.05)
	var b: Dictionary = cfg.get("boss", {})
	if boss:
		moves += int(b.get("moves_bonus", 4))
		ppm *= 1.0 + float(b.get("ppm_bonus", 0.08))
	var target := int(round(ppm * moves / 50.0)) * 50
	return {
		"id": "%s%d" % [cfg.get("id_prefix", "m3_"), n],
		"name": "Уровень %d" % n,
		"title": "Испытание" if boss else "",
		"subtitle": ("Испытание · " if boss else "") + "%d очков за %d ходов" % [target, moves],
		"goal": {"type": "score", "target": target},
		"moves": moves,
		"board_seed": rng.randi() | 1,
		"boss": boss,
		"reward": Rewards.level_reward(cfg.get("reward", {}), n, boss, 1.0 + (float(b.get("xp_bonus", 0.5)) if boss else 0.0)),
	}
