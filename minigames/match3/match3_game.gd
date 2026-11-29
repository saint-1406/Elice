extends Control
## "Три в ряд" screen. Owns the board and rules only; rewards are handled by the host
## through the shared contract:
##   setup(level_cfg, run)  -> called by the host before the node enters the tree
##   finished(result)       -> {run_id, won, score, moves_left}
##   exit_requested         -> player left mid-level (no reward)

signal finished(result: Dictionary)
signal exit_requested

const TILE_PX := 18
const SWAP_T := 0.14
const POP_T := 0.16
const FALL_T := 0.22

var level: Dictionary = {}
var run: Dictionary = {}
var board: Match3Board
var score := 0
var moves_left := 0
var target := 0

var _busy := false
var _ended := false
var _selected := -1
var _press_cell := -1
var _press_pos := Vector2.ZERO
var _sprites: Array = []          # index -> Sprite2D
## Tiles live in "tile space" (one cell = TILE_PX units) inside _tiles, and only _tiles is
## scaled to the screen. Layout changes (rotation, late resize) never fight running tweens.
var _cell := float(TILE_PX)       # cell size in tile space
var _tile_scale := 5.0            # tile space -> area local

var _area: Control
var _tiles: Node2D
var _score_label: Label
var _moves_label: Label
var _bar: ProgressBar
var _banner: Label
var _hint_timer: Timer
var _confirm: Control


func setup(level_cfg: Dictionary, run_info: Dictionary) -> void:
	level = level_cfg
	run = run_info
	target = int(level.goal.target)
	moves_left = int(level.moves)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.BG
	add_child(UI.full_rect(bg))
	var col := UI.vbox(18)
	add_child(UI.full_rect(UI.margin(col, 24, 24, 24, 24)))

	var hud := UI.card()
	col.add_child(hud)
	var hv := UI.vbox(10)
	hud.add_child(hv)
	var top := UI.hbox()
	hv.add_child(top)
	var title := UI.label("Три в ряд · %s%s" % [level.get("name", ""), " · испытание" if level.get("boss", false) else ""], 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var exit := UI.button("Выйти", false, 64)
	exit.pressed.connect(_ask_exit)
	top.add_child(exit)
	var stats := UI.hbox()
	hv.add_child(stats)
	_score_label = UI.label("", 30)
	_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_score_label)
	_moves_label = UI.label("", 30, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	_moves_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	stats.add_child(_moves_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 22
	_bar.max_value = target
	hv.add_child(_bar)

	var area_card := UI.card(UI.STAGE, 28, 10)
	area_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(area_card)
	_area = Control.new()
	_area.clip_contents = false
	_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_area.gui_input.connect(_on_area_input)
	_area.draw.connect(_draw_area)
	_area.resized.connect(_layout)
	area_card.add_child(_area)
	_tiles = Node2D.new()
	_area.add_child(_tiles)

	_banner = UI.label("", 40, UI.ACCENT_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.add_theme_constant_override("outline_size", 12)
	_banner.add_theme_color_override("font_outline_color", Color.WHITE)
	_banner.visible = false
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area.add_child(_banner)

	col.add_child(UI.label("Меняй местами соседние фишки — собирай ряды из трёх и больше.", 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	_hint_timer = Timer.new()
	_hint_timer.wait_time = 6.0
	_hint_timer.one_shot = true
	_hint_timer.timeout.connect(_show_hint)
	add_child(_hint_timer)

	board = Match3Board.new(7, 7, 5, int(level.get("board_seed", 0)))
	board.fill_initial()      # the starting board is part of the level...
	board.rng.randomize()     # ...refills stay random
	_update_hud()
	await get_tree().process_frame
	while _area.size.x < 10.0 or _area.size.y < 10.0:
		await get_tree().process_frame
	_layout()
	_spawn_all()
	_hint_timer.start()


# ------------------------------------------------------------------ layout & drawing
func _layout() -> void:
	if _area == null or board == null:
		return
	var xf: Transform2D = get_viewport().get_final_transform() * _area.get_global_transform_with_canvas()
	var phys: float = maxf(xf.get_scale().x, 0.0001)
	var avail: float = minf(_area.size.x, _area.size.y)
	var k := maxi(1, int(floor(avail * phys / board.width / TILE_PX)))
	_tile_scale = k / phys
	var sc := _screen_cell()
	var origin := Vector2((_area.size.x - sc * board.width) * 0.5, (_area.size.y - sc * board.height) * 0.5)
	origin = xf.affine_inverse() * (xf * origin).round()
	_tiles.position = origin
	_tiles.scale = Vector2.ONE * _tile_scale
	_banner.size = Vector2(_area.size.x, 60)
	_banner.position = Vector2(0, _area.size.y * 0.5 - 30)
	_area.queue_redraw()


func _screen_cell() -> float:
	return TILE_PX * _tile_scale


func _cell_center(i: int) -> Vector2:
	var p := board.pos(i)
	return Vector2(p.x + 0.5, p.y + 0.5) * _cell


func _draw_area() -> void:
	var o := _tiles.position
	var sc := _screen_cell()
	for y in board.height:
		for x in board.width:
			var c := Color(1, 1, 1, 0.55) if (x + y) % 2 == 0 else Color(1, 1, 1, 0.32)
			_area.draw_rect(Rect2(o + Vector2(x, y) * sc, Vector2.ONE * sc), c)
	if _selected >= 0:
		var p := board.pos(_selected)
		_area.draw_rect(Rect2(o + Vector2(p) * sc, Vector2.ONE * sc), Color(UI.WARM, 0.85))
		_area.draw_rect(Rect2(o + Vector2(p) * sc, Vector2.ONE * sc), Color(UI.ACCENT_DARK), false, 4.0)


func _make_sprite(kind: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = CharacterView.tex("res://assets/tiles/tile_%d.png" % kind)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tiles.add_child(s)
	return s


func _spawn_all() -> void:
	for s in _sprites:
		if s:
			s.queue_free()
	_sprites = []
	_sprites.resize(board.cells.size())
	for i in board.cells.size():
		var s := _make_sprite(board.cells[i])
		var dest := _cell_center(i)
		s.position = dest - Vector2(0, _cell * (board.height + 1))
		_sprites[i] = s
		var tw := create_tween()
		tw.tween_interval(0.02 * (board.height - board.pos(i).y) + 0.01 * board.pos(i).x)
		tw.tween_property(s, "position", dest, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_hud() -> void:
	_score_label.text = "Очки: %d / %d" % [score, target]
	_moves_label.text = "Ходы: %d" % moves_left
	_bar.value = mini(score, target)


# ------------------------------------------------------------------ input
func _cell_at(local: Vector2) -> int:
	var p := (local - _tiles.position) / _screen_cell()
	if p.x < 0 or p.y < 0 or p.x >= board.width or p.y >= board.height:
		return -1
	return board.idx(int(p.x), int(p.y))


func _on_area_input(ev: InputEvent) -> void:
	if _busy or _ended:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_press_cell = _cell_at(ev.position)
			_press_pos = ev.position
		else:
			if _press_cell >= 0:
				_tap(_press_cell)
			_press_cell = -1
	elif ev is InputEventMouseMotion and _press_cell >= 0:
		var d: Vector2 = ev.position - _press_pos
		if d.length() > _screen_cell() * 0.35:
			var p := board.pos(_press_cell)
			var dir := Vector2i(signi(int(d.x)), 0) if absf(d.x) > absf(d.y) else Vector2i(0, signi(int(d.y)))
			var q := p + dir
			var from := _press_cell
			_press_cell = -1
			if q.x >= 0 and q.y >= 0 and q.x < board.width and q.y < board.height:
				_set_selected(-1)
				_try_swap(from, board.idx(q.x, q.y))


func _tap(i: int) -> void:
	if _selected == -1:
		_set_selected(i)
	elif _selected == i:
		_set_selected(-1)
	elif board.are_adjacent(_selected, i):
		var a := _selected
		_set_selected(-1)
		_try_swap(a, i)
	else:
		_set_selected(i)


func _set_selected(i: int) -> void:
	_selected = i
	_area.queue_redraw()


# ------------------------------------------------------------------ turn flow
func _try_swap(a: int, b: int) -> void:
	_busy = true
	_hint_timer.stop()
	await _animate_swap(a, b)
	board.swap(a, b)
	_swap_sprites(a, b)
	if not board.has_matches():
		await _animate_swap(a, b)
		board.swap(a, b)
		_swap_sprites(a, b)
		_busy = false
		_hint_timer.start()
		return
	moves_left -= 1
	_update_hud()
	await _resolve_cascade()
	await _check_end()
	_busy = false
	if not _ended:
		_hint_timer.start()


func _swap_sprites(a: int, b: int) -> void:
	var t = _sprites[a]
	_sprites[a] = _sprites[b]
	_sprites[b] = t


func _animate_swap(a: int, b: int) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_sprites[a], "position", _cell_center(b), SWAP_T)
	tw.tween_property(_sprites[b], "position", _cell_center(a), SWAP_T)
	await tw.finished


func _resolve_cascade() -> void:
	var chain := 1
	while true:
		var m := board.find_matches()
		if m.cells.is_empty():
			break
		var gained := Match3Board.score_for(m.cells.size(), m.runs, chain)
		score += gained
		_update_hud()
		_popup_score(gained, m.cells, chain)
		var tw := create_tween().set_parallel(true)
		for i in m.cells:
			tw.tween_property(_sprites[i], "scale", Vector2.ZERO, POP_T).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		await tw.finished
		for i in m.cells:
			_sprites[i].queue_free()
			_sprites[i] = null
		board.clear_cells(m.cells)
		var drops := board.collapse_and_refill()
		var fall := create_tween().set_parallel(true)
		var moved := []
		moved.resize(_sprites.size())
		for mv in drops:
			var s: Sprite2D
			if mv.spawned:
				s = _make_sprite(mv.kind)
				s.position = _cell_center(mv.to) - Vector2(0, (board.pos(mv.to).y - mv.from_y) * _cell)
			else:
				s = _sprites[board.idx(board.pos(mv.to).x, mv.from_y)]
			moved[mv.to] = s
			fall.tween_property(s, "position", _cell_center(mv.to), FALL_T).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		for i in moved.size():
			if moved[i] != null:
				_sprites[i] = moved[i]
		await fall.finished
		chain += 1


func _check_end() -> void:
	if score >= target:
		_ended = true
		await _show_banner("Цель достигнута!", 0.9)
		_finish(true)
	elif moves_left <= 0:
		_ended = true
		await _show_banner("Ходы закончились", 0.9)
		_finish(false)
	elif not board.has_move():
		await _show_banner("Ходов нет — перемешиваем", 0.7)
		board.shuffle()
		_spawn_all()
		await get_tree().create_timer(0.45).timeout


func _finish(won: bool) -> void:
	finished.emit({"run_id": run.get("run_id", ""), "won": won, "score": score, "moves_left": moves_left})


# ------------------------------------------------------------------ feedback
func _popup_score(amount: int, cells: Array, chain: int) -> void:
	var c := Vector2.ZERO
	for i in cells:
		c += _cell_center(i)
	c /= cells.size()
	var l := UI.label("+%d" % amount + (" x%d" % chain if chain > 1 else ""), 34, UI.ACCENT_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size = Vector2(200, 50)
	l.position = _tiles.position + c * _tile_scale - Vector2(100, 25)
	_area.add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 70, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.2)
	tw.chain().tween_callback(l.queue_free)


func _show_banner(text: String, secs: float) -> void:
	_banner.text = text
	_banner.visible = true
	_banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.15)
	tw.tween_interval(secs)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.15)
	await tw.finished
	_banner.visible = false


func _show_hint() -> void:
	if _busy or _ended:
		return
	var mv := board.find_move()
	for i in mv:
		var s: Sprite2D = _sprites[i]
		var tw := s.create_tween()
		for r in [0.18, -0.18, 0.12, -0.12, 0.0]:
			tw.tween_property(s, "rotation", r, 0.07)
	_hint_timer.start()


# ------------------------------------------------------------------ leaving
func _ask_exit() -> void:
	if _ended or is_instance_valid(_confirm):
		return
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
	v.add_child(UI.label("Награда за незавершённый уровень не выдаётся.", 26, UI.MUTED))
	var row := UI.hbox()
	v.add_child(row)
	var stay := UI.button("Остаться", false)
	stay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay.pressed.connect(func(): _confirm.queue_free())
	row.add_child(stay)
	var leave := UI.button("Выйти")
	leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave.pressed.connect(func(): exit_requested.emit())
	row.add_child(leave)


func handle_back() -> void:
	if is_instance_valid(_confirm):
		_confirm.queue_free()
	else:
		_ask_exit()
