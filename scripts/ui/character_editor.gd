extends Control
## Character editor: name, skin tone, hairstyle, hair colour with a large live preview.
## Opens on first launch (no cancel) and later from the "Персонаж" tab.

signal closed

var first_time := false
var _app := {}
var _view: CharacterView
var _name: LineEdit
var _rows := {}   # key -> {value: Button}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.BG
	add_child(UI.full_rect(bg))
	_app = Progress.get_character() if Progress.has_character() else GameData.default_appearance()
	if not _app.has("name"):
		_app["name"] = "Элис"

	var col := UI.vbox(16)
	add_child(UI.full_rect(UI.margin(col, 28, 28, 28, 28)))
	col.add_child(UI.label("Создай героя" if first_time else "Внешность", 44))

	var stage := UI.card(UI.STAGE, 28, 12)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(stage)
	_view = CharacterView.new()
	_view.hide_head_item = true   # keep the hairstyle visible while editing
	_view.equipped = Progress.get_equipped() if Progress.has_character() else _starter_outfit()
	stage.add_child(_view)

	col.add_child(UI.label("Имя", 24, UI.MUTED))
	_name = LineEdit.new()
	_name.text = _app.name
	_name.max_length = 16
	_name.placeholder_text = "Как зовут героя?"
	_name.custom_minimum_size.y = 80
	_name.text_changed.connect(func(t): _app.name = t)
	col.add_child(_name)

	col.add_child(UI.label("Кожа", 24, UI.MUTED))
	col.add_child(_swatches("skin", GameData.skins.map(func(s): return [int(s.id), Color(s.color)])))
	col.add_child(UI.label("Причёска", 24, UI.MUTED))
	var hs := UI.hbox(10)
	for s in GameData.hair_styles:
		var b := UI.button(s.name, false, 72)
		b.add_theme_font_size_override("font_size", 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_pick.bind("hair_style", s.id))
		hs.add_child(b)
		_rows[["hair_style", s.id]] = b
	col.add_child(hs)
	col.add_child(UI.label("Цвет волос", 24, UI.MUTED))
	col.add_child(_swatches("hair_color", GameData.hair_colors.map(func(c): return [c.id, Color(c.color)])))

	var buttons := UI.hbox(14)
	col.add_child(buttons)
	if not first_time:
		var cancel := UI.button("Отмена", false)
		cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cancel.pressed.connect(func(): closed.emit())
		buttons.add_child(cancel)
	var ok := UI.button("Готово" if first_time else "Сохранить")
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.pressed.connect(_save)
	buttons.add_child(ok)
	_refresh()


func _starter_outfit() -> Dictionary:
	var eq := {}
	for id in GameData.starter_items():
		eq[GameData.get_item(id).slot] = id
	return eq


func _swatches(key: String, values: Array) -> HBoxContainer:
	var h := UI.hbox(12)
	for v in values:
		var b := Button.new()
		b.custom_minimum_size = Vector2(80, 80)
		b.pressed.connect(_pick.bind(key, v[0]))
		b.set_meta("color", v[1])
		h.add_child(b)
		_rows[[key, v[0]]] = b
	return h


func _pick(key: String, value) -> void:
	_app[key] = value
	_refresh()


func _refresh() -> void:
	_view.appearance = _app
	for k in _rows:
		var b: Button = _rows[k]
		var on: bool = _app.get(k[0]) == k[1]
		if b.has_meta("color"):
			for st in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, UI.box(b.get_meta("color"), 40, 6 if on else 3, UI.ACCENT if on else Color.WHITE, 0))
		else:
			for st in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, UI.box(UI.ACCENT if on else UI.CARD_ALT, 20, 0, UI.LINE, 10))
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(c, Color.WHITE if on else UI.ACCENT_DARK)


func _save() -> void:
	_app.name = _name.text
	if Progress.has_character():
		Progress.update_appearance(_app)
	else:
		Progress.create_character(_app)
	closed.emit()


func handle_back() -> void:
	if not first_time:
		closed.emit()
