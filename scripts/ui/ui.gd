class_name UI
extends RefCounted
## Theme and small widget helpers. Interface text stays a regular readable font;
## pixel art is reserved for the hero, items and game pieces.

const BG := Color("f3eee7")
const CARD := Color("ffffff")
const CARD_ALT := Color("ece6f6")
const STAGE := Color("e4dcf2")
const TEXT := Color("2e2a36")
const MUTED := Color("7b7385")
const ACCENT := Color("6b5bd6")
const ACCENT_DARK := Color("5546b8")
const WARM := Color("f2a65a")
const GOOD := Color("3fa672")
const BAD := Color("d9576b")
const LINE := Color("ddd5e6")


static func box(color: Color, radius := 18, border := 0, border_color := LINE, pad := 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.75
	s.content_margin_bottom = pad * 0.75
	s.anti_aliasing = true
	return s


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 28
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.7))
	t.set_stylebox("normal", "Button", box(ACCENT, 22, 0, LINE, 22))
	t.set_stylebox("hover", "Button", box(ACCENT_DARK, 22, 0, LINE, 22))
	t.set_stylebox("pressed", "Button", box(ACCENT_DARK, 22, 0, LINE, 22))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", box(Color("b9b2c4"), 22, 0, LINE, 22))
	t.set_stylebox("panel", "Panel", box(CARD, 24))
	t.set_stylebox("panel", "PanelContainer", box(CARD, 24, 0, LINE, 20))
	t.set_stylebox("normal", "LineEdit", box(CARD, 16, 2, LINE, 18))
	t.set_stylebox("focus", "LineEdit", box(CARD, 16, 3, ACCENT, 18))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_stylebox("background", "ProgressBar", box(Color("e2dbe9"), 10, 0, LINE, 0))
	t.set_stylebox("fill", "ProgressBar", box(WARM, 10, 0, LINE, 0))
	t.set_constant("separation", "VBoxContainer", 16)
	t.set_constant("separation", "HBoxContainer", 14)
	t.set_constant("h_separation", "GridContainer", 14)
	t.set_constant("v_separation", "GridContainer", 14)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	return t


static func label(text: String, size := 28, color := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, primary := true, min_h := 88) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = min_h
	if not primary:
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, box(CARD_ALT if st == "normal" else Color("ddd3f0"), 22, 0, LINE, 22))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, ACCENT_DARK)
	return b


static func card(color := CARD, radius := 24, pad := 20) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, radius, 0, LINE, pad))
	return p


static func margin(child: Control, l := 24, t := 24, r := 24, b := 24) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	m.add_child(child)
	return m


static func vbox(sep := 16) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 14) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


## Pixel icon shown at an integer zoom that fits `box_size`.
static func pixel_icon(path: String, box_size: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = CharacterView.tex(path)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size = Vector2(box_size, box_size)
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	if r.texture:
		var k := maxi(1, int(floor(float(box_size) / maxf(r.texture.get_width(), r.texture.get_height()))))
		var img := r.texture.get_image()
		img.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
		r.texture = ImageTexture.create_from_image(img)
	return r


static func full_rect(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
