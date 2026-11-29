extends SceneTree
## Balance report for "Пушистый штурм": simulates every level with a "smart" bot
## (follows the best gate, uses charge) and a "lazy" bot (stands in the centre).
##   godot --headless --path . -s tests/balance_tower.gd

const SEEDS := 3


func _init() -> void:
	var data: Node = load("res://scripts/autoload/game_data.gd").new()
	var count := 30
	var from := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--levels="):
			count = int(a.get_slice("=", 1))
		elif a.begins_with("--from="):
			from = int(a.get_slice("=", 1))
	var levels: Array = []
	for i in range(from - 1, count):
		levels.append(data.get_level("tower", i))
	print("level            smart win  avg t   base left | lazy win")
	for i in levels.size():
		var lvl: Dictionary = levels[i]
		var s := _run(lvl, true)
		var l := _run(lvl, false)
		print("%2d %-18s %dT %d/%d   %5.1f   %4.1f  dps %4.1f | %d/%d" % [i + from, lvl.title.left(18), lvl.towers.size(), s.wins, SEEDS, s.t, s.base, s.dps, l.wins, SEEDS])
	data.free()
	quit()


func _run(lvl: Dictionary, smart: bool) -> Dictionary:
	var wins := 0
	var t := 0.0
	var base := 0.0
	var dps := 0.0
	for k in SEEDS:
		var sim := TowerSim.new(lvl, 1000 + k)
		sim.holding = true
		var dt := 1.0 / 60.0
		var aim := 84.0
		var frame := 0
		while sim.state == "play":
			frame += 1
			if smart:
				if frame % 6 == 0:
					aim = sim.suggest_x()
				sim.set_launcher(move_toward(sim.launcher_x, aim, 220.0 * dt))
				if sim.charge >= TowerSim.CHARGE_MAX:
					sim.release()
					sim.holding = true
			sim.step(dt)
		dps += sim.tower_damage / maxf(1.0, sim.time)
		if sim.state == "won":
			wins += 1
			t += sim.time
			base += sim.base_hp
	return {"wins": wins, "t": t / maxf(1, wins), "base": base / maxf(1, wins), "dps": dps / SEEDS}
