class_name CharacterView
extends Control
## Draws the layered 48x64 hero. The sprite is scaled by a whole number of *physical*
## screen pixels and snapped to the pixel grid, so it stays crisp on any phone.
##
## Layer order: item backs, hair back, body, face, shoes, bottom, top, hair front,
## hair top, head item. A head item lists the hair parts it hides in "hides_hair".

const SPRITE_W := 48
const SPRITE_H := 64
const PEDESTAL_H := 5   # extra rows below the feet for the stand
const LAYER_ORDER := ["shoes", "bottom", "top"]

static var _cache: Dictionary = {}

var appearance: Dictionary = {}:
	set(v):
		appearance = v.duplicate()
		queue_redraw()
var equipped: Dictionary = {}:
	set(v):
		equipped = v.duplicate()
		queue_redraw()
var hide_head_item := false:
	set(v):
		hide_head_item = v
		queue_redraw()
var show_pedestal := true
var max_scale := 0             # 0 = as large as fits

var _face := "open"
var _hop := 0
var _sparkles: Array = []      # [{pos: Vector2i, t: float}]
var _blink_timer: Timer
var _anim_t := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blink_timer = Timer.new()
	_blink_timer.one_shot = true
	add_child(_blink_timer)
	_blink_timer.timeout.connect(_blink)
	_blink_timer.start(randf_range(2.0, 5.0))
	resized.connect(queue_redraw)
	get_viewport().size_changed.connect(queue_redraw)


static func tex(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


func _blink() -> void:
	if _face == "open":
		_face = "blink"
		queue_redraw()
		await get_tree().create_timer(0.12).timeout
		if _face == "blink":
			_face = "open"
			queue_redraw()
	# occasional double blink keeps it lively but rare
	_blink_timer.start(0.25 if randf() < 0.15 else randf_range(2.5, 6.0))


## Short "try-on" reaction: happy face, a two-pixel hop and a few sparkles.
func react() -> void:
	_face = "happy"
	_sparkles = [
		{"pos": Vector2i(6, 18), "t": 0.0}, {"pos": Vector2i(41, 12), "t": -0.08},
		{"pos": Vector2i(40, 40), "t": -0.16}, {"pos": Vector2i(5, 44), "t": -0.24},
	]
	for h in [1, 2, 2, 1, 0]:
		_hop = h
		queue_redraw()
		await get_tree().create_timer(0.05).timeout
	await get_tree().create_timer(0.45).timeout
	_face = "open"
	queue_redraw()


func _process(delta: float) -> void:
	if _sparkles.is_empty():
		return
	for s in _sparkles:
		s.t += delta
	_sparkles = _sparkles.filter(func(s): return s.t < 0.6)
	queue_redraw()


func layer_paths() -> Array[String]:
	var out: Array[String] = []
	var a := appearance if not appearance.is_empty() else {"skin": 1, "hair_style": "bob", "hair_color": "brown"}
	var hides: Array = []
	var items := {}
	for slot in ["head", "top", "bottom", "shoes"]:
		var id := String(equipped.get(slot, ""))
		if id == "" or (slot == "head" and hide_head_item):
			continue
		var it: Dictionary = GameData.get_item(id)
		if it.is_empty():
			continue
		items[slot] = it
		hides.append_array(it.get("hides_hair", []))
	for slot in ["top", "head"]:
		if items.has(slot) and items[slot].has("sprite_back"):
			out.append(items[slot].sprite_back)
	var hair_base := "res://assets/char/hair_%s_%%s_%s.png" % [a.hair_style, a.hair_color]
	if not hides.has("back"):
		out.append(hair_base % "back")
	out.append("res://assets/char/body_%d.png" % int(a.skin))
	out.append("res://assets/char/face_%s.png" % _face)
	for slot in LAYER_ORDER:
		if items.has(slot):
			out.append(items[slot].sprite)
	if not hides.has("front"):
		out.append(hair_base % "front")
	if not hides.has("top"):
		out.append(hair_base % "top")
	if items.has("head"):
		out.append(items.head.sprite)
	return out


## Integer scale in physical pixels and the matching local-space geometry.
func _layout() -> Dictionary:
	var xf: Transform2D = get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var phys: float = maxf(xf.get_scale().x, 0.0001)
	var logical_h := SPRITE_H + (PEDESTAL_H if show_pedestal else 0)
	var k := int(floor(minf(size.x * phys / SPRITE_W, size.y * phys / logical_h)))
	if max_scale > 0:
		k = mini(k, max_scale)
	k = maxi(k, 1)
	var unit := k / phys
	var full := Vector2(SPRITE_W, logical_h) * unit
	var origin := Vector2((size.x - full.x) * 0.5, size.y - full.y)
	var snapped: Vector2 = (xf * origin).round()
	origin = xf.affine_inverse() * snapped
	return {"unit": unit, "origin": origin}


func _draw() -> void:
	var lay := _layout()
	var unit: float = lay.unit
	var origin: Vector2 = lay.origin
	if show_pedestal:
		var ped := tex("res://assets/char/pedestal.png")
		if ped:
			draw_texture_rect(ped, Rect2(origin + Vector2(4, 58) * unit, Vector2(ped.get_width(), ped.get_height()) * unit), false)
	var body_origin := origin + Vector2(0, -_hop) * unit
	for p in layer_paths():
		var t := tex(p)
		if t:
			draw_texture_rect(t, Rect2(body_origin, Vector2(SPRITE_W, SPRITE_H) * unit), false)
	for s in _sparkles:
		if s.t < 0:
			continue
		var c := Color(1, 0.92, 0.5, 1.0 - s.t / 0.6)
		var r := 1 if s.t < 0.3 else 2
		var p: Vector2 = origin + Vector2(s.pos) * unit
		draw_rect(Rect2(p, Vector2.ONE * unit), Color(1, 1, 1, c.a))
		for i in range(1, r + 1):
			for d in [Vector2(i, 0), Vector2(-i, 0), Vector2(0, i), Vector2(0, -i)]:
				draw_rect(Rect2(p + d * unit, Vector2.ONE * unit), c)
