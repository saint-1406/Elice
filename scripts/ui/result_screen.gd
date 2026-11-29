extends Control
## Result of a mini-game run. It only *displays* the stored reward record returned by
## Progress.submit_result(); opening it again never grants anything.

signal action(kind: String)   # retry | next | levels | try_on

var record: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.BG
	add_child(UI.full_rect(bg))
	var col := UI.vbox(18)
	add_child(UI.full_rect(UI.margin(col, 28, 36, 28, 28)))
	var won := bool(record.get("won", false))
	var lvl := GameData.get_level(record.get("game_id", ""), int(record.get("level_index", 0)))
	var mg := GameData.get_minigame(record.get("game_id", ""))

	col.add_child(UI.label("Победа!" if won else "Не получилось", 56, UI.GOOD if won else UI.BAD, HORIZONTAL_ALIGNMENT_CENTER))
	var lvl_name: String = lvl.get("name", "")
	if String(lvl.get("title", "")) != "":
		lvl_name += " «%s»" % lvl.title
	col.add_child(UI.label("%s · %s" % [mg.get("title", ""), lvl_name], 26, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var target := int(lvl.get("goal", {}).get("target", 0))
	var summary := String(record.get("summary", ""))
	if summary == "":
		summary = "Очки: %d из %d" % [int(record.get("score", 0)), target]
	col.add_child(UI.label(summary, 30, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))

	var item_id := String(record.get("item", ""))
	if won:
		var xp_card := UI.card()
		col.add_child(xp_card)
		var xv := UI.vbox(8)
		xp_card.add_child(xv)
		xv.add_child(UI.label("+%d опыта" % int(record.xp), 36, UI.WARM))
		var info := Progress.level_info()
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 22
		bar.max_value = info.need
		bar.value = info.into
		xv.add_child(bar)
		var lvl_text := "Уровень %d · %d / %d" % [info.level, info.into, info.need]
		if int(record.level_after) > int(record.level_before):
			lvl_text = "Новый уровень героя: %d!" % int(record.level_after)
		xv.add_child(UI.label(lvl_text, 24, UI.MUTED))
		if record.get("unlocked_next", false):
			xv.add_child(UI.label("Открыт следующий уровень", 24, UI.ACCENT))

	var stage := UI.card(UI.STAGE, 28, 16)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(stage)
	var sv := UI.vbox(10)
	stage.add_child(sv)
	if item_id != "":
		var it := GameData.get_item(item_id)
		sv.add_child(UI.label("Новая вещь!", 34, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
		var row := UI.hbox(16)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sv.add_child(row)
		var iv := UI.vbox(8)
		iv.alignment = BoxContainer.ALIGNMENT_CENTER
		iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(iv)
		var icon := UI.pixel_icon(it.icon, 200)
		iv.add_child(icon)
		iv.add_child(UI.label(it.name, 30, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
		iv.add_child(UI.label(GameData.SLOT_NAMES[it.slot], 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
		var preview := CharacterView.new()
		preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview.appearance = Progress.get_character()
		var eq := Progress.get_equipped()
		eq[it.slot] = item_id
		preview.equipped = eq
		row.add_child(preview)
	else:
		var msg := ""
		if not won:
			msg = "За поражение награда не выдаётся. Попробуй ещё раз!"
		elif record.get("pool_exhausted", false):
			msg = "Все вещи этого уровня уже в гардеробе."
		else:
			msg = "В этот раз без вещи. Шанс выпадения — %d%%." % roundi(float(record.get("drop_chance", 0.5)) * 100.0)
		sv.alignment = BoxContainer.ALIGNMENT_CENTER
		var preview := CharacterView.new()
		preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview.appearance = Progress.get_character()
		preview.equipped = Progress.get_equipped()
		sv.add_child(preview)
		sv.add_child(UI.label(msg, 26, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	var buttons := UI.vbox(12)
	col.add_child(buttons)
	if item_id != "":
		_add(buttons, "Примерить", "try_on", true)
	var total: int = GameData.level_count(record.game_id)
	var has_next: bool = won and (total < 0 or int(record.level_index) + 1 < total)
	var row2 := UI.hbox(12)
	buttons.add_child(row2)
	if has_next:
		_add(row2, "Уровень %d" % (int(record.level_index) + 2), "next", item_id == "")
	_add(row2, "Ещё раз" if won else "Повторить", "retry", not won)
	_add(row2, "К уровням", "levels", false)


func _add(parent: Control, text: String, kind: String, primary: bool) -> void:
	var b := UI.button(text, primary)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func(): action.emit(kind))
	parent.add_child(b)


func handle_back() -> void:
	action.emit("levels")
