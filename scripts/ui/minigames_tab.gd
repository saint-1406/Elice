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
	_levels.add_child(_next_level_card(selected))
	var replay := _replay_row(selected)
	if replay:
		_levels.add_child(replay)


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
	var total: int = GameData.level_count(mg.id)
	var line := "Уровень %d" % (Progress.current_level(mg.id) + 1)
	if total > 0:
		line = "Пройдено %d из %d" % [Progress.completed_count(mg.id), total]
	v.add_child(UI.label(line, 22, UI.ACCENT if on else UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	for c in [v] + v.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.get_parent().mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func():
		selected = mg.id
		Progress.set_pref("last_game", selected)
		refresh())
	return b


## The single "next level" card: levels go on forever, each new one is generated.
func _next_level_card(game_id: String) -> Control:
	var idx := Progress.current_level(game_id)
	var lvl := GameData.get_level(game_id, idx)
	var card := UI.card(UI.CARD, 26, 22)
	var v := UI.vbox(10)
	card.add_child(v)
	var head := UI.hbox()
	v.add_child(head)
	var num := UI.label("Уровень %d" % (idx + 1), 44, UI.ACCENT_DARK)
	num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(num)
	if lvl.get("boss", false):
		var tag := UI.label("испытание", 24, UI.WARM, HORIZONTAL_ALIGNMENT_RIGHT)
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		head.add_child(tag)
	v.add_child(UI.label(lvl.get("subtitle", ""), 26))
	var rw: Dictionary = lvl.get("reward", {})
	v.add_child(UI.label("+%d опыта · шанс вещи %d%%" % [int(rw.get("xp", 0)), roundi(float(rw.get("drop_chance", 0.5)) * 100.0)], 22, UI.MUTED))
	var play := UI.button("Играть", true, 100)
	play.add_theme_font_size_override("font_size", 34)
	play.pressed.connect(func(): main.start_level(game_id, idx))
	v.add_child(play)
	var done := Progress.completed_count(game_id)
	v.add_child(UI.label("Пройдено уровней: %d" % done if done > 0 else "Каждый следующий уровень создаётся заново и чуть сложнее предыдущего.", 22, UI.MUTED))
	return card


## Recently beaten levels can be replayed.
func _replay_row(game_id: String) -> Control:
	var idx := Progress.current_level(game_id)
	if idx <= 0:
		return null
	var box := UI.vbox(8)
	box.add_child(UI.label("Переиграть", 26, UI.MUTED))
	var row := UI.hbox(10)
	box.add_child(row)
	for i in range(maxi(0, idx - 5), idx):
		var lvl := GameData.get_level(game_id, i)
		var b := UI.button(str(i + 1), false, 76)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = lvl.get("subtitle", "")
		if Progress.is_level_completed(game_id, lvl.id):
			b.add_theme_color_override("font_color", UI.GOOD)
		b.pressed.connect(func(): main.start_level(game_id, i))
		row.add_child(b)
	return box
