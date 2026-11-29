extends SceneTree
## Headless checks for the board rules and the reward/progress layer.
##   godot --headless --path . -s tests/run_tests.gd

var failures := 0
var checks := 0


func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", what)


func _init() -> void:
	test_board()
	test_progress()
	test_tower()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func test_board() -> void:
	for s in range(1, 301):
		var b := Match3Board.new(7, 7, 5, s)
		b.fill_initial()
		check(not b.has_matches(), "seed %d: initial board has no matches" % s)
		check(b.has_move(), "seed %d: initial board has a move" % s)
		# play a few moves with gravity and refill
		for turn in 15:
			var mv := b.find_move()
			if mv.is_empty():
				b.shuffle()
				check(b.has_move() and not b.has_matches(), "shuffle gives a playable board")
				continue
			b.swap(mv[0], mv[1])
			var guard := 0
			while b.has_matches() and guard < 50:
				var m := b.find_matches()
				b.clear_cells(m.cells)
				var moves := b.collapse_and_refill()
				check(not b.cells.has(Match3Board.EMPTY), "no holes after refill")
				for mvv in moves:
					check(mvv.from_y < board_pos_y(b, mvv.to) or not mvv.spawned, "spawn comes from above")
				guard += 1
	var b2 := Match3Board.new(3, 3, 5, 7)
	b2.cells = PackedInt32Array([0, 0, 0, 1, 2, 1, 2, 1, 2])
	var m2 := b2.find_matches()
	check(m2.cells.size() == 3 and m2.runs == [3], "horizontal run of three found")
	check(Match3Board.score_for(4, [4], 2) == (40 + 20) * 2, "score formula")
	b2.cells = PackedInt32Array([0, 1, 0, 2, 0, 3, 4, 2, 1])
	check(b2.swap_makes_match(1, 4) == true, "vertical swap completes 0,0,0 row")
	check(b2.swap_makes_match(6, 7) == false, "swap without match")


func board_pos_y(b: Match3Board, i: int) -> int:
	return b.pos(i).y


func test_progress() -> void:
	var data: Node = load("res://scripts/autoload/game_data.gd").new()
	var path := "user://test_progress.json"
	var p: Node = load("res://scripts/autoload/progress.gd").new()
	p.setup(data, path)
	p.reset_all()
	check(not p.has_character(), "fresh profile has no hero")
	p.create_character({"name": "  Тест  ", "skin": 3, "hair_style": "buns", "hair_color": "pink"})
	check(p.get_character().name == "Тест", "name trimmed")
	for slot in ["head", "top", "bottom", "shoes"]:
		check(p.get_equipped()[slot] != "", "starter item worn in %s" % slot)

	# win with item
	p.drop_override = "always"
	var run: Dictionary = p.start_run("match3", 0)
	check(not run.is_empty(), "level 1 can start")
	check(p.start_run("match3", 1).is_empty(), "level 2 locked at start")
	var rec: Dictionary = p.submit_result({"run_id": run.run_id, "won": true, "score": 600})
	check(rec.won and rec.xp == 40, "win grants level xp")
	check(rec.item in ["cat_ears", "sneakers", "denim_shorts"], "item from level pool")
	check(p.owns(rec.item), "item in wardrobe")
	check(p.is_level_unlocked("match3", 1), "next level unlocked")
	check(p.current_level("match3") == 1, "next level is level 2")
	var xp_after: int = p.get_xp()
	var inv_after: int = p.state.inventory.size()

	# repeat submit of the same run: nothing changes
	var again: Dictionary = p.submit_result({"run_id": run.run_id, "won": true, "score": 600})
	check(again.repeat and again.item == rec.item, "repeat returns stored record")
	check(p.get_xp() == xp_after and p.state.inventory.size() == inv_after, "no double reward")

	# win without item
	p.drop_override = "never"
	var r2: Dictionary = p.start_run("match3", 0)
	var rec2: Dictionary = p.submit_result({"run_id": r2.run_id, "won": true, "score": 520})
	check(rec2.item == "" and rec2.xp == 40, "win without item still gives xp")
	check(p.state.inventory.size() == inv_after, "no item added")

	# loss
	var r3: Dictionary = p.start_run("match3", 1)
	var rec3: Dictionary = p.submit_result({"run_id": r3.run_id, "won": false, "score": 100})
	check(rec3.xp == 0 and rec3.item == "", "loss gives nothing")
	check(not p.is_level_unlocked("match3", 2), "loss does not unlock")
	check(p.get_xp() == xp_after + 40, "xp unchanged by loss")

	# pool: only items not owned yet, then exhausted
	p.drop_override = "always"
	var got := {rec.item: true}
	for i in 2:
		var r: Dictionary = p.start_run("match3", 0)
		var rr: Dictionary = p.submit_result({"run_id": r.run_id, "won": true, "score": 600})
		check(rr.item != "" and not got.has(rr.item), "drop prefers unowned items")
		got[rr.item] = true
	var rx: Dictionary = p.start_run("match3", 0)
	var rrx: Dictionary = p.submit_result({"run_id": rx.run_id, "won": true, "score": 600})
	check(rrx.item == "" and rrx.pool_exhausted, "exhausted pool drops nothing")

	# wardrobe
	check(p.equip("sneakers"), "equip owned item")
	check(p.get_equipped().shoes == "sneakers", "shoes changed")
	check(not p.equip("knight_helmet"), "cannot equip unowned")
	p.unequip("head")
	check(p.get_equipped().head == "", "unequip head")

	# restart: reload from disk
	var snapshot: String = JSON.stringify(p._intify(p.state))
	var p2: Node = load("res://scripts/autoload/progress.gd").new()
	p2.setup(data, path)
	check(JSON.stringify(p2._intify(p2.state)) == snapshot, "state restored after restart")
	var old: Dictionary = p2.submit_result({"run_id": run.run_id, "won": true, "score": 600})
	check(old.get("repeat", false) and p2.get_xp() == p.get_xp(), "claimed run not re-granted after restart")
	check(p2.get_character().hair_style == "buns", "appearance restored")

	# xp curve
	check(Rewards.level_info(0).level == 1 and Rewards.level_info(60).level == 2, "xp curve")
	p.reset_all()
	p.free()
	p2.free()
	data.free()


func test_tower() -> void:
	var data: Node = load("res://scripts/autoload/game_data.gd").new()
	var levels: Array = []
	for i in 30:
		levels.append(data.get_level("tower", i))
	check(data.is_endless("tower") and data.is_endless("match3"), "both games are endless")
	check(JSON.stringify(data.get_level("tower", 7)) == JSON.stringify(TowerLevels.make(8, data.get_minigame("tower").generator_config)), "tower level 8 is deterministic")
	var two := 0
	for lvl in levels:
		two += 1 if lvl.towers.size() == 2 else 0
		check(lvl.gates.size() >= 1 and int(lvl.time_limit) >= 80, "%s has gates and time" % lvl.id)
	check(two > 3, "some generated levels have two towers")
	var prev_target := 0
	for i in 40:
		var m: Dictionary = data.get_level("match3", i)
		check(int(m.goal.target) > 0 and int(m.moves) >= 18 and not m.reward.items.is_empty(), "%s is valid" % m.id)
		if not m.boss and i < 15:
			check(int(m.goal.target) / int(m.moves) >= prev_target - 6, "%s difficulty does not drop" % m.id)
			prev_target = int(m.goal.target) / int(m.moves)
	for lvl in levels:
		for id in lvl.reward.items:
			check(not data.get_item(id).is_empty(), "%s: reward item %s exists" % [lvl.id, id])
		check(lvl.waves.size() > 0 and int(lvl.goal.target) > 0, "%s has waves and tower hp" % lvl.id)
	# two towers: units split to the nearest one, both must fall to win
	var cfg2t := {"goal": {"target": 4}, "towers": [{"x": 50, "hp": 2}, {"x": 118, "hp": 2}], "base_hp": 5,
		"time_limit": 60, "gates": [], "walls": [], "waves": []}
	var s2t := TowerSim.new(cfg2t, 9)
	s2t.holding = true
	s2t.set_launcher(50)
	var guard := 0
	while s2t.towers[0].hp > 0 and guard < 1200:
		s2t.step(1.0 / 60.0)
		guard += 1
	check(s2t.towers[0].hp == 0 and s2t.towers[1].hp > 0 and s2t.state == "play", "left tower falls first, game continues")
	s2t.set_launcher(118)
	while s2t.state == "play":
		s2t.step(1.0 / 60.0)
	check(s2t.state == "won", "both towers destroyed = win")
	# gate multiplies fluffies that pass through it
	var cfg := {"goal": {"target": 999}, "base_hp": 5, "time_limit": 60,
		"gates": [{"op": "mul", "value": 3, "x": 84, "y": 150, "w": 40}], "walls": [], "waves": []}
	var sim := TowerSim.new(cfg, 5)
	sim.set_launcher(84)
	sim._spawn_unit(Vector2(84, 200), false, {})
	for i in 90:
		sim.step(1.0 / 60.0)
	check(sim.units.size() == 3, "x3 gate turns 1 fluffy into 3 (got %d)" % sim.units.size())
	# fluffies reach the tower and damage it; blobs reaching the base hurt it
	for i in 400:
		sim.step(1.0 / 60.0)
	check(sim.tower_damage == 3, "3 fluffies deal 3 damage to the tower")
	var cfg2 := {"goal": {"target": 999}, "base_hp": 2, "time_limit": 60, "gates": [], "walls": [],
		"waves": [{"t": 0.0, "n": 3, "big": 0}]}
	var sim2 := TowerSim.new(cfg2, 6)
	while sim2.state == "play":
		sim2.step(1.0 / 60.0)
	check(sim2.state == "lost" and sim2.base_hp == 0, "blobs break an undefended base")
	# walls absorb fluffies
	var cfg3 := cfg.duplicate(true)
	cfg3.gates = []
	cfg3.walls = [{"x": 84, "y": 120, "w": 40}]
	var sim3 := TowerSim.new(cfg3, 7)
	sim3._spawn_unit(Vector2(84, 200), false, {})
	for i in 200:
		sim3.step(1.0 / 60.0)
	check(sim3.units.is_empty() and sim3.tower_damage == 0, "wall absorbs a fluffy")
	# level 1 is winnable by a simple player who follows the best gate
	var sim4 := TowerSim.new(levels[0], 11)
	sim4.holding = true
	while sim4.state == "play":
		sim4.set_launcher(move_toward(sim4.launcher_x, sim4.suggest_x(), 3.0))
		sim4.step(1.0 / 60.0)
	check(sim4.state == "won", "tower level 1 is winnable")
	data.free()
