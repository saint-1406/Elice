extends Control
## "Персонаж" tab: hero on a stand, level and XP, four equipment slots.
## Tapping a slot (or "Гардероб") swaps the slot row for the wardrobe sheet, so the hero
## stays visible while trying things on.

const WardrobeSheet := preload("res://scripts/ui/wardrobe_sheet.gd")

var main: Control
var view: CharacterView
var _name_label: Label
var _level_label: Label
var _xp_bar: ProgressBar
var _xp_label: Label
var _bottom: Control
var _slots_panel: Control
var _slot_grid: HBoxContainer
var _wardrobe: Control


func _ready() -> void:
	var col := UI.vbox(18)
	add_child(UI.full_rect(UI.margin(col, 24, 24, 24, 18)))

	# header: name, level, xp, appearance button
	var head := UI.card()
	col.add_child(head)
	var hv := UI.vbox(10)
	head.add_child(hv)
	var row := UI.hbox()
	hv.add_child(row)
	var names := UI.vbox(2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(names)
	_name_label = UI.label("", 40)
	names.add_child(_name_label)
	_level_label = UI.label("", 26, UI.MUTED)
	names.add_child(_level_label)
	var edit := UI.button("Внешность", false, 76)
	edit.pressed.connect(func(): main.open_editor(false))
	row.add_child(edit)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size.y = 22
	_xp_bar.show_percentage = false
	hv.add_child(_xp_bar)
	_xp_label = UI.label("", 22, UI.MUTED)
	hv.add_child(_xp_label)

	# stage
	var stage := UI.card(UI.STAGE, 28, 12)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(stage)
	view = CharacterView.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_child(view)

	# bottom area: slots or wardrobe
	_bottom = UI.vbox(0)
	col.add_child(_bottom)
	_slots_panel = UI.vbox(14)
	_bottom.add_child(_slots_panel)
	_slot_grid = UI.hbox(12)
	_slots_panel.add_child(_slot_grid)
	var wb := UI.button("Гардероб")
	wb.pressed.connect(open_wardrobe.bind("head"))
	_slots_panel.add_child(wb)

	Progress.changed.connect(refresh)
	refresh()


func refresh() -> void:
	if not is_node_ready():
		return
	var ch := Progress.get_character()
	_name_label.text = ch.get("name", "Элис")
	var info := Progress.level_info()
	_level_label.text = "Уровень %d" % info.level
	_xp_bar.max_value = info.need
	_xp_bar.value = info.into
	_xp_label.text = "Опыт: %d / %d до уровня %d" % [info.into, info.need, info.level + 1]
	view.appearance = ch
	view.equipped = Progress.get_equipped()
	_build_slots()


func _build_slots() -> void:
	UI.clear(_slot_grid)
	var eq := Progress.get_equipped()
	for slot in GameData.SLOTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 168)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var filled: bool = eq.get(slot, "") != ""
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UI.box(UI.CARD, 20, 3 if filled else 2, UI.ACCENT if filled else UI.LINE, 8))
		var v := UI.vbox(4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		b.add_child(UI.full_rect(v))
		if filled:
			v.add_child(UI.pixel_icon(GameData.get_item(eq[slot]).icon, 104))
		else:
			var empty := UI.label("пусто", 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
			empty.custom_minimum_size.y = 104
			empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			v.add_child(empty)
		var cap := UI.label(GameData.SLOT_NAMES[slot], 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(cap)
		b.pressed.connect(open_wardrobe.bind(slot))
		_slot_grid.add_child(b)


func open_wardrobe(slot: String) -> void:
	if is_instance_valid(_wardrobe):
		_wardrobe.select_slot(slot)
		return
	_slots_panel.visible = false
	_wardrobe = WardrobeSheet.new()
	_wardrobe.slot = slot
	_wardrobe.custom_minimum_size.y = 520
	_wardrobe.changed_outfit.connect(func():
		view.equipped = Progress.get_equipped()
		view.react())
	_wardrobe.closed.connect(close_wardrobe)
	_bottom.add_child(_wardrobe)


func close_wardrobe() -> void:
	if is_instance_valid(_wardrobe):
		_wardrobe.queue_free()
	_wardrobe = null
	_slots_panel.visible = true
	refresh()


func handle_back() -> bool:
	if is_instance_valid(_wardrobe):
		close_wardrobe()
		return true
	return false


func play_reaction() -> void:
	refresh()
	view.react()
