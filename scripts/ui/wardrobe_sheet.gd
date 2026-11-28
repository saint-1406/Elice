extends PanelContainer
## Wardrobe: owned items for one slot. Tap an item to put it on, tap again (or "Снять")
## to take it off. Every change is saved immediately and the hero reacts.

signal changed_outfit
signal closed

var slot := "head"
var _tabs := {}
var _grid: GridContainer
var _take_off: Button
var _title: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.box(UI.CARD, 28, 0, UI.LINE, 20))
	var v := UI.vbox(14)
	add_child(v)
	var head := UI.hbox()
	v.add_child(head)
	_title = UI.label("Гардероб", 34)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var done := UI.button("Готово", false, 68)
	done.pressed.connect(func(): closed.emit())
	head.add_child(done)

	var tabs := UI.hbox(8)
	v.add_child(tabs)
	for s in GameData.SLOTS:
		var b := UI.button(GameData.SLOT_NAMES[s], false, 64)
		b.add_theme_font_size_override("font_size", 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(select_slot.bind(s))
		tabs.add_child(b)
		_tabs[s] = b

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)

	_take_off = UI.button("Снять", false, 72)
	_take_off.pressed.connect(func():
		Progress.unequip(slot)
		_rebuild()
		changed_outfit.emit())
	v.add_child(_take_off)
	select_slot(slot)


func select_slot(s: String) -> void:
	slot = s
	for key in _tabs:
		var b: Button = _tabs[key]
		var on: bool = key == s
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UI.box(UI.ACCENT if on else UI.CARD_ALT, 18, 0, UI.LINE, 10))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE if on else UI.ACCENT_DARK)
	_rebuild()


func _rebuild() -> void:
	UI.clear(_grid)
	var owned := Progress.owned_for_slot(slot)
	var current := String(Progress.get_equipped().get(slot, ""))
	_take_off.disabled = current == ""
	var total := GameData.items_for_slot(slot).size()
	_title.text = "Гардероб · %s %d/%d" % [GameData.SLOT_NAMES[slot], owned.size(), total]
	if owned.is_empty():
		var l := UI.label("Пока пусто. Проходи мини-игры — вещи выпадают за победы.", 24, UI.MUTED)
		l.custom_minimum_size.x = 600
		_grid.add_child(l)
		return
	for id in owned:
		_grid.add_child(_item_card(id, id == current))


func _item_card(id: String, worn: bool) -> Button:
	var it := GameData.get_item(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(190, 184)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, UI.box(Color("f1ecfa") if worn else UI.CARD, 20, 4 if worn else 2, UI.ACCENT if worn else UI.LINE, 8))
	var v := UI.vbox(2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(UI.full_rect(v))
	v.add_child(UI.pixel_icon(it.icon, 104))
	var name := UI.label(it.name, 20, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name)
	var tag := ""
	if worn:
		tag = "надето"
	elif Progress.is_new(id):
		tag = "новое!"
	if tag != "":
		var t := UI.label(tag, 18, UI.ACCENT if worn else UI.WARM, HORIZONTAL_ALIGNMENT_CENTER)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
	b.pressed.connect(func():
		if worn:
			Progress.unequip(slot)
		else:
			Progress.equip(id)
		_rebuild()
		changed_outfit.emit())
	return b
