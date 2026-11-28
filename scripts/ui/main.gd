extends Control
## App shell: two tabs ("Персонаж", "Мини-игры") and an overlay stack for the
## character editor, a running mini-game and the result screen.
##
## The shell is also the mini-game host: it asks Progress for a run, instantiates the game
## scene from the registry, and forwards the game's `finished(result)` to Progress.

const CharacterTab := preload("res://scripts/ui/character_tab.gd")
const MinigamesTab := preload("res://scripts/ui/minigames_tab.gd")
const CharacterEditor := preload("res://scripts/ui/character_editor.gd")
const ResultScreen := preload("res://scripts/ui/result_screen.gd")

var character_tab: Control
var minigames_tab: Control
var overlay: Control
var _tab_buttons := {}
var _current_game: Control
var _current_run: Dictionary = {}


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	add_child(UI.full_rect(bg))

	var root := UI.vbox(0)
	var safe := MarginContainer.new()
	add_child(UI.full_rect(safe))
	safe.add_child(root)
	_apply_safe_area(safe)
	get_viewport().size_changed.connect(_apply_safe_area.bind(safe))

	var content := Control.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(content)
	character_tab = CharacterTab.new()
	character_tab.main = self
	content.add_child(UI.full_rect(character_tab))
	minigames_tab = MinigamesTab.new()
	minigames_tab.main = self
	content.add_child(UI.full_rect(minigames_tab))

	var bar := PanelContainer.new()
	var bar_style := UI.box(UI.CARD, 0, 0, UI.LINE, 14)
	bar_style.border_width_top = 2
	bar.add_theme_stylebox_override("panel", bar_style)
	var tabs := UI.hbox(14)
	bar.add_child(tabs)
	root.add_child(bar)
	for t in [["character", "Персонаж"], ["minigames", "Мини-игры"]]:
		var b := UI.button(t[1], true, 92)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(t[0]))
		tabs.add_child(b)
		_tab_buttons[t[0]] = b

	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.full_rect(overlay))

	show_tab("character")
	if not Progress.has_character():
		open_editor(true)


func _apply_safe_area(safe: MarginContainer) -> void:
	var win := DisplayServer.window_get_size()
	var area := DisplayServer.get_display_safe_area()
	var top := 0.0
	var bottom := 0.0
	if OS.has_feature("mobile") and win.y > 0:
		var k := get_viewport_rect().size.y / float(win.y)
		top = maxf(0.0, area.position.y) * k
		bottom = maxf(0.0, win.y - area.end.y) * k
	safe.add_theme_constant_override("margin_top", int(top))
	safe.add_theme_constant_override("margin_bottom", int(bottom))


func show_tab(name: String) -> void:
	character_tab.visible = name == "character"
	minigames_tab.visible = name == "minigames"
	for key in _tab_buttons:
		var b: Button = _tab_buttons[key]
		var active: bool = key == name
		var st := UI.box(UI.ACCENT if active else UI.CARD, 22, 0, UI.LINE, 22)
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, st)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE if active else UI.MUTED)
	if name == "character":
		character_tab.refresh()
	else:
		minigames_tab.refresh()


func _push_overlay(c: Control) -> void:
	overlay.add_child(UI.full_rect(c))


func open_editor(first_time := false) -> void:
	var ed := CharacterEditor.new()
	ed.first_time = first_time
	ed.closed.connect(func():
		ed.queue_free()
		show_tab("character"))
	_push_overlay(ed)


# ------------------------------------------------------------------ mini-game host
func start_level(game_id: String, level_index: int) -> void:
	var def: Dictionary = GameData.get_minigame(game_id)
	var run := Progress.start_run(game_id, level_index)
	if def.is_empty() or run.is_empty():
		return
	_close_game()
	UI.clear(overlay)
	var game: Control = load(def.scene).instantiate()
	_current_game = game
	_current_run = run
	game.setup(GameData.get_level(game_id, level_index), run)
	game.finished.connect(_on_game_finished)
	game.exit_requested.connect(_on_game_exit)
	_push_overlay(game)


func _close_game() -> void:
	if is_instance_valid(_current_game):
		_current_game.queue_free()
	_current_game = null


func _on_game_finished(result: Dictionary) -> void:
	var record := Progress.submit_result(result)
	_close_game()
	show_result(record)


func show_result(record: Dictionary) -> void:
	var rs := ResultScreen.new()
	rs.record = record
	rs.action.connect(_on_result_action.bind(rs))
	_push_overlay(rs)


func _on_result_action(kind: String, rs: Control) -> void:
	var rec: Dictionary = rs.record
	rs.queue_free()
	match kind:
		"retry":
			start_level(rec.game_id, rec.level_index)
		"next":
			start_level(rec.game_id, rec.level_index + 1)
		"try_on":
			Progress.equip(rec.item)
			show_tab("character")
			character_tab.play_reaction()
		_:
			show_tab("minigames")


func _on_game_exit() -> void:
	Progress.abandon_run(_current_run.get("run_id", ""))
	_close_game()
	show_tab("minigames")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if overlay.get_child_count() > 0:
			var top := overlay.get_child(overlay.get_child_count() - 1)
			if top.has_method("handle_back"):
				top.handle_back()
		elif character_tab.visible and character_tab.has_method("handle_back") and character_tab.handle_back():
			pass
		elif minigames_tab.visible:
			show_tab("character")
		else:
			get_tree().quit()
