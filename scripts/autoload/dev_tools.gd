extends Node
## QA helper. Inactive unless the app is launched with user args, e.g.
##   godot --path . -- --profile=shot --shots=docs/screenshots
## It plays through the real game flow (character creation, wins via the reward layer)
## and saves the three delivery screenshots, then quits.

var _out := ""
var _extra := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_out = arg.get_slice("=", 1)
		elif arg == "--extra":
			_extra = true
	if _out != "":
		_run_shots.call_deferred()


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := _out if _out.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(_out)
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join(name + ".png"))
	print("saved ", dir.path_join(name + ".png"))


func _win(level_index: int, drop: String, game := "match3") -> Dictionary:
	Progress.drop_override = drop
	var run := Progress.start_run(game, level_index)
	var target := int(GameData.get_level(game, level_index).goal.target)
	var rec := Progress.submit_result({"run_id": run.run_id, "won": true, "score": target + 140})
	Progress.drop_override = ""
	return rec


func _run_shots() -> void:
	var main := get_tree().current_scene
	await _wait(0.3)
	Progress.reset_all()
	Progress.rng.seed = 20261128   # reproducible drops for the screenshots
	UI.clear(main.overlay)
	Progress.create_character({"name": "Элис", "skin": 1, "hair_style": "long", "hair_color": "ginger"})
	# collect a few items through the normal reward path
	for lvl in [0, 0, 0, 1, 1, 1, 2, 2]:
		_win(lvl, "always")
	for id in ["hoodie", "pleated_skirt", "rain_boots"]:
		Progress.equip(id)

	# 1. hero with the wardrobe open
	main.show_tab("character")
	await _wait(0.2)
	main.character_tab.open_wardrobe("top")
	await _wait(0.8)
	await _capture("1_character_wardrobe")

	# 2. match-3 board
	main.character_tab.close_wardrobe()
	main.start_level("match3", 2)
	await _wait(1.4)
	await _capture("2_match3_board")

	# 3. victory with a dropped item
	main._close_game()
	UI.clear(main.overlay)
	var rec := _win(3, "always")
	main.show_result(rec)
	await _wait(0.6)
	await _capture("3_victory_item")

	# 4. game picker with the second game selected
	UI.clear(main.overlay)
	for lvl in [0, 1, 2]:
		_win(lvl, "never", "tower")
	Progress.set_pref("last_game", "tower")
	main.minigames_tab.selected = "tower"
	main.show_tab("minigames")
	await _wait(0.5)
	await _capture("4_game_picker")

	# 5. "Пушистый штурм" in action (bot holds the launcher)
	main.start_level("tower", 3)
	main._current_game.autoplay = true
	await _wait(9.0)
	await _capture("5_tower_field")
	main._close_game()
	UI.clear(main.overlay)
	main.show_tab("character")
	if _extra:
		await _extra_shots(main)
	get_tree().quit()


## Extra QA pass: other screens plus a level auto-played through the real game screen.
func _extra_shots(main: Node) -> void:
	UI.clear(main.overlay)
	main.show_tab("character")
	await _wait(0.4)
	await _capture("x_character_tab")
	main.show_tab("minigames")
	await _wait(0.3)
	await _capture("x_minigames_tab")
	main.open_editor(false)
	await _wait(0.4)
	await _capture("x_editor")
	UI.clear(main.overlay)
	for lvl in [0, 4]:
		main.start_level("match3", lvl)
		await _wait(0.8)
		var game: Node = main._current_game
		var xp_before := Progress.get_xp()
		var guard := 0
		while is_instance_valid(game) and not game._ended and guard < 60:
			var mv: Array = game.board.find_move()
			if mv.is_empty():
				await _wait(0.3)
			else:
				await game._try_swap(mv[0], mv[1])
			guard += 1
		await _wait(1.5)
		print("autoplay level %d: moves used %d, xp %d -> %d" % [lvl + 1, guard, xp_before, Progress.get_xp()])
		await _capture("x_autoplay_result_%d" % (lvl + 1))
		UI.clear(main.overlay)
	# a full tower level played by the bot through the real screen and host
	var xp0 := Progress.get_xp()
	main.start_level("tower", 3)
	main._current_game.autoplay = true
	var t := 0.0
	while is_instance_valid(main._current_game) and t < 150.0:
		await _wait(0.5)
		t += 0.5
	await _wait(0.8)
	print("tower autoplay level 4: %.1f s, xp %d -> %d" % [t, xp0, Progress.get_xp()])
	await _capture("x_tower_result")
