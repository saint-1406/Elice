extends Control
## Screen for "Пушистый штурм". Rules live in TowerSim; this node draws the field at an
## integer pixel scale and turns touch into launcher movement. Same host contract as every
## mini-game: setup(level_cfg, run), signals finished(result) and exit_requested.

signal finished(result: Dictionary)
signal exit_requested

const STEP := 1.0 / 60.0
const C_FIELD := Color("cfe9d6")
const C_FIELD2 := Color("c2e1cb")
const C_BASE := Color("a7764a")
const C_MUL := Color("5b8def")
const C_ADD := Color("3fb57a")
const C_WALL := Color("6c3fa0")

var level: Dictionary = {}
var run: Dictionary = {}
var sim: TowerSim
var _acc := 0.0
var _ended := false
var _area: Control
var _tower_label: Label
var _base_label: Label
var _time_label: Label
var _tower_bar: ProgressBar
var _charge_bar: ProgressBar
var _charge_label: Label
var _banner: Label
var _effects: Array = []    # {kind, p, t}
var _gate_flash := {}       # gate id -> t
var _confirm: Control
var _unit := 4.0
var _origin := Vector2.ZERO
var _hint_shown := true
var autoplay := false       # QA: dev tools drive the launcher


func setup(level_cfg: Dictionary, run_info: Dictionary) -> void:
	level = level_cfg
	run = run_info


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	sim = TowerSim.new(level)
	var bg := ColorRect.new()
	bg.color = UI.BG
	add_child(UI.full_rect(bg))
	var col := UI.vbox(14)
	add_child(UI.full_rect(UI.margin(col, 24, 24, 24, 20)))

	var hud := UI.card()
	col.add_child(hud)
	var hv := UI.vbox(8)
	hud.add_child(hv)
	var top := UI.hbox()
	hv.add_child(top)
	var title := UI.label("Пушистый штурм · %s" % level.get("name", ""), 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var exit := UI.button("Выйти", false, 60)
	exit.pressed.connect(_ask_exit)
	top.add_child(exit)
	var row := UI.hbox()
	hv.add_child(row)
	_tower_label = UI.label("", 26)
	_tower_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_tower_label)
	_base_label = UI.label("", 26, UI.BAD)
	_base_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(_base_label)
	_time_label = UI.label("", 26, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	_time_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_time_label.custom_minimum_size.x = 96
	row.add_child(_time_label)
	_tower_bar = ProgressBar.new()
	_tower_bar.show_percentage = false
	_tower_bar.custom_minimum_size.y = 18
	_tower_bar.max_value = sim.tower_max
	_tower_bar.add_theme_stylebox_override("fill", UI.box(Color("8f5fd0"), 10, 0, UI.LINE, 0))
	hv.add_child(_tower_bar)

	var card := UI.card(C_FIELD2, 24, 8)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(card)
	_area = Control.new()
	_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_area.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_area.gui_input.connect(_on_input)
	_area.draw.connect(_draw_field)
	card.add_child(_area)
	_banner = UI.label("", 38, UI.ACCENT_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.add_theme_constant_override("outline_size", 12)
	_banner.add_theme_color_override("font_outline_color", Color.WHITE)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area.add_child(_banner)

	var bottom := UI.hbox(12)
	col.add_child(bottom)
	_charge_label = UI.label("Заряд", 22, UI.MUTED)
	_charge_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	bottom.add_child(_charge_label)
	_charge_bar = ProgressBar.new()
	_charge_bar.show_percentage = false
	_charge_bar.custom_minimum_size.y = 22
	_charge_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_charge_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_charge_bar.max_value = TowerSim.CHARGE_MAX
	bottom.add_child(_charge_bar)
	col.add_child(UI.label("Держи палец на поле и веди пушку. Отпусти полный заряд — вылетит большой пушистик.", 21, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	_update_hud()


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	if sim == null:
		return
	if autoplay and sim.state == "play":
		sim.holding = true
		sim.set_launcher(move_toward(sim.launcher_x, sim.suggest_x(), 220.0 * delta))
		if sim.charge >= TowerSim.CHARGE_MAX:
			sim.release()
	_acc = minf(_acc + delta, 0.25)
	while _acc >= STEP:
		sim.step(STEP)
		_acc -= STEP
	for ev in sim.events:
		if ev.kind == "gate":
			_gate_flash[ev.id] = 0.25
		else:
			_effects.append({"kind": ev.kind, "p": ev.p, "t": 0.0})
	sim.events.clear()
	for e in _effects:
		e.t += delta
	_effects = _effects.filter(func(e): return e.t < 0.3)
	for id in _gate_flash.keys():
		_gate_flash[id] -= delta
		if _gate_flash[id] <= 0:
			_gate_flash.erase(id)
	_update_hud()
	_area.queue_redraw()
	if sim.state != "play" and not _ended:
		_end()


func _update_hud() -> void:
	_tower_label.text = "Башня: %d" % sim.tower_hp
	_base_label.text = "База: %d" % sim.base_hp
	var tl := int(ceil(sim.time_left()))
	_time_label.text = "%d:%02d" % [tl / 60, tl % 60]
	_tower_bar.value = sim.tower_hp
	_charge_bar.value = sim.charge
	var full := sim.charge >= TowerSim.CHARGE_MAX
	_charge_bar.add_theme_stylebox_override("fill", UI.box(UI.WARM if full else C_MUL, 10, 0, UI.LINE, 0))
	_charge_label.text = "Готово!" if full else "Заряд"


func _end() -> void:
	_ended = true
	set_process(false)
	var won := sim.state == "won"
	var summary := ""
	if won:
		summary = "Башня разрушена за %d с" % int(sim.time)
	elif sim.base_hp <= 0:
		summary = "Кляксы прорвались к базе · урон башне %d из %d" % [sim.tower_damage, sim.tower_max]
	else:
		summary = "Время вышло · урон башне %d из %d" % [sim.tower_damage, sim.tower_max]
	_banner.text = "Башня пала!" if won else ("База разрушена" if sim.base_hp <= 0 else "Время вышло")
	_banner.size = Vector2(_area.size.x, 60)
	_banner.position = Vector2(0, _area.size.y * 0.45)
	await get_tree().create_timer(1.1).timeout
	finished.emit({"run_id": run.get("run_id", ""), "won": won, "score": sim.tower_damage, "summary": summary})


# ------------------------------------------------------------------ input
func _field_x(local: Vector2) -> float:
	return (local.x - _origin.x) / _unit


func _on_input(ev: InputEvent) -> void:
	if _ended or autoplay:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			sim.holding = true
			_hint_shown = false
			sim.set_launcher(_field_x(ev.position))
		else:
			sim.release()
	elif ev is InputEventMouseMotion and sim.holding:
		sim.set_launcher(_field_x(ev.position))


# ------------------------------------------------------------------ drawing
func _layout() -> void:
	var xf: Transform2D = get_viewport().get_final_transform() * _area.get_global_transform_with_canvas()
	var phys: float = maxf(xf.get_scale().x, 0.0001)
	var k := maxi(1, int(floor(minf(_area.size.x * phys / TowerSim.FIELD.x, _area.size.y * phys / TowerSim.FIELD.y))))
	_unit = k / phys
	var full := TowerSim.FIELD * _unit
	var o := (_area.size - full) * 0.5
	_origin = xf.affine_inverse() * (xf * o).round()


func _px(p: Vector2) -> Vector2:
	return _origin + p.floor() * _unit


func _sprite(path: String, center: Vector2, anchor_bottom := false) -> void:
	var t := CharacterView.tex(path)
	if t == null:
		return
	var s := Vector2(t.get_width(), t.get_height())
	var tl := center - Vector2(s.x * 0.5, s.y if anchor_bottom else s.y * 0.5)
	_area.draw_texture_rect(t, Rect2(_px(tl), s * _unit), false)


func _rect(r: Rect2, c: Color, filled := true) -> void:
	var a := _px(r.position)
	var b := _px(r.end)
	_area.draw_rect(Rect2(a, b - a), c, filled, -1.0 if filled else maxf(1.0, _unit))


func _draw_field() -> void:
	_layout()
	var F := TowerSim.FIELD
	_rect(Rect2(Vector2.ZERO, F), C_FIELD)
	for y in range(0, int(F.y), 24):   # soft stripes
		_rect(Rect2(0, y, F.x, 12), C_FIELD2)
	_rect(Rect2(0, TowerSim.BASE_Y, F.x, F.y - TowerSim.BASE_Y), C_BASE)
	for x in range(0, int(F.x), 8):
		_rect(Rect2(x + 1, TowerSim.BASE_Y - 3, 5, 3), C_BASE.lightened(0.2))
	_sprite("res://assets/tower/tower.png", Vector2(84, TowerSim.TOWER_RECT.end.y), true)
	var font := get_theme_default_font()
	for w in sim.walls:
		var r := Rect2(w.x - w.w * 0.5, w.y - w.h * 0.5, w.w, w.h)
		_rect(r, C_WALL)
		_rect(Rect2(r.position, Vector2(r.size.x, 1)), C_WALL.lightened(0.3))
		_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), C_WALL.darkened(0.35))
	for g in sim.gates:
		var col: Color = C_MUL if g.op == "mul" else C_ADD
		var r := Rect2(g.x - g.w * 0.5, g.y - 5, g.w, 10)
		var flash: float = _gate_flash.get(g.id, 0.0)
		_rect(r, Color(col, 0.45 + flash))
		_rect(Rect2(r.position.x, r.position.y, 2, r.size.y), col.darkened(0.3))
		_rect(Rect2(r.end.x - 2, r.position.y, 2, r.size.y), col.darkened(0.3))
		_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), col.lightened(0.4))
	for e in sim.enemies:
		_sprite("res://assets/tower/blob_big.png" if e.big else "res://assets/tower/blob.png", e.p)
	for u in sim.units:
		_sprite("res://assets/tower/fluff_big.png" if u.big else "res://assets/tower/fluff.png", u.p)
	for ef in _effects:
		var k: float = ef.t / 0.3
		var c := Color(1, 1, 1, 1.0 - k)
		if ef.kind == "base_hit":
			c = Color(UI.BAD, 1.0 - k)
		elif ef.kind == "tower_hit":
			c = Color("ffe28a", 1.0 - k)
		var r := 2.0 + 4.0 * k
		for d in [Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
			_rect(Rect2(ef.p + d, Vector2.ONE), c)
	for g in sim.gates:   # labels on top of the crowd so the choice stays readable
		var col: Color = C_MUL if g.op == "mul" else C_ADD
		var r := Rect2(g.x - g.w * 0.5, g.y - 5, g.w, 10)
		var txt: String = ("×%d" if g.op == "mul" else "+%d") % g.value
		var fs := int(8 * _unit)
		var pos := _px(Vector2(r.position.x, g.y)) + Vector2(0, fs * 0.36)
		_area.draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x * _unit, fs, int(maxf(4, _unit * 1.5)), col.darkened(0.45))
		_area.draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x * _unit, fs, Color.WHITE)
	_sprite("res://assets/tower/launcher.png", Vector2(sim.launcher_x, TowerSim.LAUNCHER_Y + 9), true)
	if _hint_shown and not autoplay:
		var fs2 := int(7 * _unit)
		var p2 := _px(Vector2(0, 150))
		_area.draw_string_outline(font, p2, "Зажми и веди", HORIZONTAL_ALIGNMENT_CENTER, F.x * _unit, fs2, 8, Color.WHITE)
		_area.draw_string(font, p2, "Зажми и веди", HORIZONTAL_ALIGNMENT_CENTER, F.x * _unit, fs2, UI.ACCENT_DARK)


# ------------------------------------------------------------------ leaving
func _ask_exit() -> void:
	if _ended or is_instance_valid(_confirm):
		return
	sim.holding = false
	set_process(false)
	_confirm = ColorRect.new()
	_confirm.color = Color(0.1, 0.08, 0.15, 0.55)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(UI.full_rect(_confirm))
	var center := CenterContainer.new()
	_confirm.add_child(UI.full_rect(center))
	var card := UI.card()
	card.custom_minimum_size.x = 600
	center.add_child(card)
	var v := UI.vbox(18)
	card.add_child(v)
	v.add_child(UI.label("Выйти из уровня?", 36))
	v.add_child(UI.label("Игра на паузе. Награда за незавершённый уровень не выдаётся.", 26, UI.MUTED))
	var row := UI.hbox()
	v.add_child(row)
	var stay := UI.button("Остаться", false)
	stay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay.pressed.connect(func():
		_confirm.queue_free()
		set_process(true))
	row.add_child(stay)
	var leave := UI.button("Выйти")
	leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave.pressed.connect(func(): exit_requested.emit())
	row.add_child(leave)


func handle_back() -> void:
	if is_instance_valid(_confirm):
		_confirm.queue_free()
		set_process(true)
	else:
		_ask_exit()


func _notification(what: int) -> void:
	# pause when the app goes to background so the player doesn't lose the base
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not _ended and sim != null and sim.state == "play" and not autoplay:
			_ask_exit()
