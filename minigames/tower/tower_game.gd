extends Control
## Screen for "Пушистый штурм": HUD + 3D view (TowerView3D) of a TowerSim.
## Slide a finger left/right to move the launcher; it fires while the finger is down.
## Same host contract as every mini-game: setup(level_cfg, run), finished(result), exit_requested.

signal finished(result: Dictionary)
signal exit_requested

const STEP := 1.0 / 60.0
const SLIDE_GAIN := 1.25     # finger travel across the view = 1.25 x lane width

var level: Dictionary = {}
var run: Dictionary = {}
var sim: TowerSim
var view: TowerView3D
var autoplay := false        # QA: dev tools drive the launcher

var _acc := 0.0
var _ended := false
var _container: SubViewportContainer
var _tower_label: Label
var _base_label: Label
var _time_label: Label
var _tower_bar: ProgressBar
var _charge_bar: ProgressBar
var _charge_label: Label
var _banner: Label
var _hint: Label
var _confirm: Control
var _aim := 84.0


func setup(level_cfg: Dictionary, run_info: Dictionary) -> void:
	level = level_cfg
	run = run_info


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	sim = TowerSim.new(level)
	var bg := ColorRect.new()
	bg.color = UI.BG
	add_child(UI.full_rect(bg))
	var col := UI.vbox(12)
	add_child(UI.full_rect(UI.margin(col, 20, 20, 20, 16)))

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

	# 3D view
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_container.gui_input.connect(_on_input)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# The Compatibility renderer already writes sRGB into the SubViewport and the canvas
		# converts it again, which washes colours out. Undo one conversion here.
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 lo = c.rgb / 12.92;
	vec3 hi = pow((c.rgb + 0.055) / 1.055, vec3(2.4));
	COLOR = vec4(mix(hi, lo, step(c.rgb, vec3(0.04045))), c.a);
}"
		var sm := ShaderMaterial.new()
		sm.shader = sh
		_container.material = sm
	col.add_child(_container)
	var vp := SubViewport.new()
	vp.msaa_3d = Viewport.MSAA_2X
	vp.handle_input_locally = false
	_container.add_child(vp)
	view = TowerView3D.new()
	vp.add_child(view)
	view.build(sim)

	_banner = UI.label("", 44, UI.ACCENT_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.add_theme_constant_override("outline_size", 14)
	_banner.add_theme_color_override("font_outline_color", Color.WHITE)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.add_child(_banner)
	_hint = UI.label("Зажми и веди пальцем", 34, UI.ACCENT_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.add_theme_constant_override("outline_size", 12)
	_hint.add_theme_color_override("font_outline_color", Color.WHITE)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.add_child(_hint)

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
	col.add_child(UI.label("Веди пальцем влево-вправо. Отпусти полный заряд — выйдет большой пушистик.", 21, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	_container.resized.connect(_place_overlays)
	_update_hud()


func _place_overlays() -> void:
	var s := _container.size
	_banner.position = Vector2(0, s.y * 0.38)
	_banner.size = Vector2(s.x, 70)
	_hint.position = Vector2(0, s.y * 0.62)
	_hint.size = Vector2(s.x, 60)


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	if sim == null:
		return
	if autoplay and sim.state == "play":
		sim.holding = true
		_hint.visible = false
		if Engine.get_process_frames() % 6 == 0:
			_aim = sim.suggest_x()
		sim.set_launcher(move_toward(sim.launcher_x, _aim, 220.0 * delta))
		if sim.charge >= TowerSim.CHARGE_MAX:
			sim.release()
			sim.holding = true
	_acc = minf(_acc + delta, 0.25)
	while _acc >= STEP:
		sim.step(STEP)
		_acc -= STEP
	for ev in sim.events:
		view.on_event(ev)
	sim.events.clear()
	view.update_view(delta)
	_update_hud()
	if sim.state != "play" and not _ended:
		_end()


func _update_hud() -> void:
	_tower_label.text = ("Башни: %d" if sim.towers.size() > 1 else "Башня: %d") % sim.tower_hp
	_base_label.text = "База: %d" % sim.base_hp
	var tl := int(ceil(sim.time_left()))
	_time_label.text = "%d:%02d" % [tl / 60, tl % 60]
	_tower_bar.value = sim.tower_hp
	_charge_bar.value = sim.charge
	var full := sim.charge >= TowerSim.CHARGE_MAX
	_charge_bar.add_theme_stylebox_override("fill", UI.box(UI.WARM if full else Color("4f86f7"), 10, 0, UI.LINE, 0))
	_charge_label.text = "Готово!" if full else "Заряд"


func _end() -> void:
	_ended = true
	sim.holding = false
	var won := sim.state == "won"
	var summary := ""
	if won:
		summary = ("Башни разрушены за %d с" if sim.towers.size() > 1 else "Башня разрушена за %d с") % int(sim.time)
	elif sim.base_hp <= 0:
		summary = "Кляксы прорвались к базе · урон %d из %d" % [sim.tower_damage, sim.tower_max]
	else:
		summary = "Время вышло · урон %d из %d" % [sim.tower_damage, sim.tower_max]
	_banner.text = "Победа!" if won else ("База разрушена" if sim.base_hp <= 0 else "Время вышло")
	_hint.visible = false
	await get_tree().create_timer(1.3).timeout
	finished.emit({"run_id": run.get("run_id", ""), "won": won, "score": sim.tower_damage, "summary": summary})


# ------------------------------------------------------------------ input
func _on_input(ev: InputEvent) -> void:
	if _ended or autoplay:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			sim.holding = true
			_hint.visible = false
		else:
			sim.release()
	elif ev is InputEventMouseMotion and sim.holding:
		var w := maxf(1.0, _container.size.x)
		sim.set_launcher(sim.launcher_x + ev.relative.x / w * TowerSim.FIELD.x * SLIDE_GAIN)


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
	v.add_child(UI.label("Пауза", 36))
	v.add_child(UI.label("Если выйти, награда за незавершённый уровень не выдаётся.", 26, UI.MUTED))
	var row := UI.hbox()
	v.add_child(row)
	var stay := UI.button("Продолжить", false)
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
