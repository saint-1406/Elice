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
