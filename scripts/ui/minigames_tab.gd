extends Control
## "Мини-игры" tab: game picker (cards from the registry) and the level list of the
## selected game. The last chosen game is remembered in the save.

var main: Control
var selected := ""
var _games_row: GridContainer
var _about: Label
var _levels: VBoxContainer


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(UI.full_rect(scroll))
	var col := UI.vbox(18)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := UI.margin(col, 24, 24, 24, 24)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(m)
	col.add_child(UI.label("Мини-игры", 44))
	_games_row = GridContainer.new()
	_games_row.columns = 2
	_games_row.add_theme_constant_override("h_separation", 14)
	_games_row.add_theme_constant_override("v_separation", 14)
	col.add_child(_games_row)
	_about = UI.label("", 22, UI.MUTED)
	col.add_child(_about)
	_levels = UI.vbox(12)
	col.add_child(_levels)
	selected = Progress.get_pref("last_game", "")
	if GameData.get_minigame(selected).is_empty() and not GameData.minigames.is_empty():
		selected = GameData.minigames[0].id
	Progress.changed.connect(refresh)
	refresh()


func refresh() -> void:
	if not is_node_ready():
		return
	UI.clear(_games_row)
	for mg in GameData.minigames:
		_games_row.add_child(_game_card(mg))
	UI.clear(_levels)
	if selected == "":
		return
	var mg := GameData.get_minigame(selected)
	_about.text = mg.description
	_levels.add_child(UI.label("%s · уровни" % mg.title, 32))
	var levels := GameData.get_levels(selected)
	for i in levels.size():
		_levels.add_child(_level_row(i, levels[i]))


func _game_card(mg: Dictionary) -> Control:
	var on: bool = mg.id == selected
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 236)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, UI.box(Color("f1ecfa") if on else UI.CARD, 24, 4 if on else 2, UI.ACCENT if on else UI.LINE, 12))
	var v := UI.vbox(6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(UI.full_rect(UI.margin(v, 12, 12, 12, 12)))
	var icon := UI.pixel_icon(mg.icon, 104)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)
	v.add_child(UI.label(mg.title, 28, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var done := Progress.completed_count(mg.id)
	var total: int = mg.levels_data.size()
	v.add_child(UI.label("Пройдено %d из %d" % [done, total], 22, UI.ACCENT if on else UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	for c in [v] + v.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.get_parent().mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func():
		selected = mg.id
		Progress.set_pref("last_game", selected)
		refresh())
	return b


func _level_row(i: int, lvl: Dictionary) -> Control:
	var unlocked := Progress.is_level_unlocked(selected, i)
	var completed := Progress.is_level_completed(selected, lvl.id)
	var b := Button.new()
	b.custom_minimum_size.y = 120
	b.disabled = not unlocked
	var border := UI.GOOD if completed else (UI.ACCENT if unlocked else UI.LINE)
	for st in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, UI.box(UI.CARD if unlocked else Color("ebe6ef"), 22, 3, border, 16))
	var h := UI.hbox(16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(UI.full_rect(UI.margin(h, 22, 10, 22, 10)))
	var num := UI.label(str(i + 1), 44, UI.ACCENT if unlocked else UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	num.custom_minimum_size.x = 56
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(num)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var goal: Dictionary = lvl.goal
	var line: String = lvl.get("subtitle", "")
	if line == "":
		line = "%d очков за %d ходов" % [int(goal.target), int(lvl.get("moves", 0))]
	v.add_child(UI.label(line, 26, UI.TEXT if unlocked else UI.MUTED))
	var rw: Dictionary = lvl.reward
	v.add_child(UI.label("+%d опыта · шанс вещи %d%%" % [int(rw.xp), roundi(float(rw.drop_chance) * 100.0)], 22, UI.MUTED))
	var status := ""
	var status_color := UI.MUTED
	if not unlocked:
		status = "закрыт"
	elif completed:
		status = "✓ %d" % Progress.best_score(selected, lvl.id) if goal.get("type", "") == "score" else "✓"
		status_color = UI.GOOD
	else:
		status = "играть"
		status_color = UI.ACCENT
	var s := UI.label(status, 26, status_color, HORIZONTAL_ALIGNMENT_RIGHT)
	s.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	s.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(s)
	for c in v.get_children() + [num, s]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func(): main.start_level(selected, i))
	return b
