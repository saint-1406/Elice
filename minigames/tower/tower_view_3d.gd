class_name TowerView3D
extends Node3D
## 3D presentation of a TowerSim: a path over an ink lake, gates, ink walls, towers,
## the launcher and hundreds of animated little people.
##
## People are drawn with MultiMesh (one torso mesh per team + one shared limb mesh), and
## their walk cycle (swinging legs and arms, bobbing body) is computed here every frame
## and uploaded as one buffer per MultiMesh, so a crowd of 400 stays cheap on phones.

const S := 0.06                       # metres per simulation pixel
const MAX_PEOPLE := 460
const C_US := Color("ff9f1c")         # fluffy people: warm orange-yellow
const C_THEM := Color("6d3fc4")       # ink people: purple
const C_LANE := Color("e8d3b4")
const C_LANE2 := Color("dcc29c")
const C_LAKE := Color("8f7fd9")
const C_WALL := Color("3d2b5c")
const C_MUL := Color("4f86f7")
const C_ADD := Color("38b77a")

var sim: TowerSim
var camera: Camera3D

var _mm_us: MultiMesh
var _mm_them: MultiMesh
var _mm_limbs: MultiMesh
var _buf_us := PackedFloat32Array()
var _buf_them := PackedFloat32Array()
var _buf_limbs := PackedFloat32Array()
var _gate_nodes: Array = []           # {root, panel_mat, label}
var _wall_nodes: Array = []
var _tower_nodes: Array = []          # {root, label, shake}
var _launcher: Node3D
var _barrel: Node3D
var _last_shots := 0
var _recoil := 0.0
var _puffs: Array = []                # pool of {node, mat, t}
var _time := 0.0


static func to3(p: Vector2, h := 0.0) -> Vector3:
	return Vector3((p.x - TowerSim.FIELD.x * 0.5) * S, h, (p.y - TowerSim.FIELD.y) * S)


func build(s: TowerSim) -> void:
	sim = s
	_build_world()
	_build_people()
	for g in sim.gates:
		_gate_nodes.append(_make_gate(g))
	for w in sim.walls:
		_wall_nodes.append(_make_wall(w))
	for t in sim.towers:
		_tower_nodes.append(_make_tower(t))
	_launcher = _make_launcher()
	for i in 48:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.height = 0.24
		sm.radial_segments = 8
		sm.rings = 4
		m.mesh = sm
		var mat := _mat(Color.WHITE)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.material_override = mat
		m.visible = false
		add_child(m)
		_puffs.append({"node": m, "mat": mat, "t": 1.0})


# ------------------------------------------------------------------ static scene
func _mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _box(size: Vector3, c: Color, pos: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = _mat(c)
	m.position = pos
	parent.add_child(m)
	return m


func _cyl(r: float, h: float, c: Color, pos: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 14
	m.mesh = cm
	m.material_override = _mat(c)
	m.position = pos
	parent.add_child(m)
	return m


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("bfe3f7")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("fff1e6")
	e.ambient_light_energy = 0.22
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.95
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -28, 0)
	sun.light_energy = 0.5
	sun.light_color = Color("fff6ea")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)

	var W := TowerSim.FIELD.x * S
	var L := TowerSim.FIELD.y * S
	# ink lake
	var lake := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	lake.mesh = pm
	lake.material_override = _mat(C_LAKE, 0.6)
	lake.position = Vector3(0, -0.6, -L * 0.5)
	add_child(lake)
	# path with tiles, rails and the base fence
	_box(Vector3(W + 0.4, 0.5, L + 1.4), C_LANE, Vector3(0, -0.25, -L * 0.5 + 0.5))
	var z := 0.0
	var i := 0
	while z > -L:
		if i % 2 == 0:
			_box(Vector3(W, 0.02, 0.7), C_LANE2, Vector3(0, 0.005, z - 0.35))
		z -= 0.7
		i += 1
	for side in [-1, 1]:
		_box(Vector3(0.22, 0.25, L + 1.4), Color("e8a7c4"), Vector3(side * (W * 0.5 + 0.1), 0.12, -L * 0.5 + 0.5))
	var base_z := to3(Vector2(0, TowerSim.BASE_Y)).z
	_box(Vector3(W, 0.06, 0.12), Color("d9576b"), Vector3(0, 0.03, base_z))
	for k in 14:
		_box(Vector3(0.12, 0.35, 0.12), Color("b07a4f"), Vector3(-W * 0.5 + 0.3 + k * (W - 0.6) / 13.0, 0.17, base_z + 0.25))
	# camera behind the launcher, looking down the path
	camera = Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH   # the whole path fits any phone width
	camera.fov = 58
	camera.position = Vector3(0, 10.2, 1.6)
	add_child(camera)
	camera.look_at(Vector3(0, 0, -7.9), Vector3.UP)


func _make_gate(g: Dictionary) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var w: float = g.w * S
	var col: Color = C_MUL if g.op == "mul" else C_ADD
	for side in [-1, 1]:
		_cyl(0.06, 0.9, col.darkened(0.25), Vector3(side * w * 0.5, 0.45, 0), root)
	var panel := _box(Vector3(w, 0.7, 0.06), col, Vector3(0, 0.45, 0), root)
	var pmat: StandardMaterial3D = panel.material_override
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(col, 0.45)
	pmat.emission_enabled = true
	pmat.emission = col
	pmat.emission_energy_multiplier = 0.0
	_box(Vector3(w + 0.1, 0.08, 0.1), col.darkened(0.2), Vector3(0, 0.92, 0), root)
	var label := Label3D.new()
	label.text = ("×%d" if g.op == "mul" else "+%d") % g.value
	label.font_size = 120
	label.outline_size = 28
	label.outline_modulate = col.darkened(0.5)
	label.pixel_size = 0.009
	label.position = Vector3(0, 1.35, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	root.add_child(label)
	return {"root": root, "mat": pmat, "label": label, "flash": 0.0}


func _make_wall(w: Dictionary) -> Node3D:
	var m := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = maxf(0.18, w.h * S * 0.9)
	cap.height = w.w * S
	m.mesh = cap
	m.rotation_degrees = Vector3(0, 0, 90)
	m.scale = Vector3(1.0, 1.0, 1.6)
	m.material_override = _mat(C_WALL, 0.3)
	add_child(m)
	return m


func _make_tower(t: Dictionary) -> Dictionary:
	var root := Node3D.new()
	var r: Rect2 = t.rect
	root.position = to3(Vector2(t.x, r.position.y + r.size.y * 0.5))
	add_child(root)
	var w := r.size.x * S
	var d := r.size.y * S
	var stone := Color("8a6fc4")
	_box(Vector3(w, 2.0, d), stone, Vector3(0, 1.0, 0), root)
	for k in 5:
		_box(Vector3(w / 7.0, 0.35, d / 7.0), stone.lightened(0.15), Vector3(-w * 0.5 + w / 14.0 + k * (w - w / 7.0) / 4.0, 2.17, d * 0.5 - d / 14.0), root)
	for side in [-1, 1]:
		_cyl(0.42, 2.7, stone.darkened(0.12), Vector3(side * w * 0.5, 1.35, d * 0.4), root)
		_cyl(0.5, 0.25, stone.lightened(0.1), Vector3(side * w * 0.5, 2.8, d * 0.4), root)
	_box(Vector3(0.8, 1.1, 0.1), Color("2a1f3d"), Vector3(0, 0.55, d * 0.5 + 0.01), root)
	_cyl(0.03, 1.2, Color("7a5a3a"), Vector3(0, 2.6, 0), root)
	_box(Vector3(0.5, 0.3, 0.03), C_THEM, Vector3(0.27, 3.0, 0), root)
	var label := Label3D.new()
	label.font_size = 110
	label.outline_size = 26
	label.outline_modulate = Color("2a1f3d")
	label.pixel_size = 0.007
	label.position = Vector3(0, 3.7, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	root.add_child(label)
	return {"root": root, "label": label, "shake": 0.0, "down": 0.0}


func _make_launcher() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	_box(Vector3(0.9, 0.25, 0.7), Color("b07a4f"), Vector3(0, 0.35, 0), root)
	for side in [-1, 1]:
		var wheel := _cyl(0.22, 0.12, Color("3a2d45"), Vector3(side * 0.5, 0.22, 0), root)
		wheel.rotation_degrees = Vector3(0, 0, 90)
	_barrel = Node3D.new()
	_barrel.position = Vector3(0, 0.55, 0)
	root.add_child(_barrel)
	var b := _cyl(0.2, 0.9, Color("f27fae"), Vector3(0, 0, -0.3), _barrel)
	b.rotation_degrees = Vector3(-70, 0, 0)
	var rim := _cyl(0.24, 0.12, Color("ffb3cf"), Vector3(0, 0.15, -0.72), _barrel)
	rim.rotation_degrees = Vector3(-70, 0, 0)
	return root


# ------------------------------------------------------------------ people meshes
func _sphere(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, seg := 10, rings := 6) -> void:
	for i in rings:
		var a0 := PI * i / rings
		var a1 := PI * (i + 1) / rings
		for j in seg:
			var b0 := TAU * j / seg
			var b1 := TAU * (j + 1) / seg
			var p := func(a: float, b: float) -> Vector3:
				return Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
			var q: Array = [p.call(a0, b0), p.call(a1, b0), p.call(a1, b1), p.call(a0, b1)]
			for idx in [0, 1, 2, 0, 2, 3]:
				var n: Vector3 = q[idx]
				st.set_color(col)
				st.set_normal(n)
				st.add_vertex(c + n * r)


## Torso + head (+ team decoration) in one mesh. Vertex colours are multiplied by the
## instance colour, so white parts take the team colour and black eyes stay black.
func _person_mesh(fluffy: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := Color(0.86, 0.86, 0.86)
	var head := Color(1.0, 1.0, 1.0)
	_sphere(st, Vector3(0, 0.33, 0), Vector3(0.12, 0.15, 0.1), body)
	_sphere(st, Vector3(0, 0.57, 0), Vector3(0.13, 0.12, 0.12), head)
	for side in [-1, 1]:
		_sphere(st, Vector3(side * 0.045, 0.585, -0.105), Vector3(0.022, 0.03, 0.015), Color(0.08, 0.06, 0.1), 6, 4)
	if fluffy:
		_sphere(st, Vector3(0, 0.7, 0.01), Vector3(0.07, 0.06, 0.07), Color(1.15, 1.1, 1.0), 8, 4)
		for side in [-1, 1]:
			_sphere(st, Vector3(side * 0.1, 0.66, 0.0), Vector3(0.04, 0.06, 0.035), head, 6, 4)
		_sphere(st, Vector3(0, 0.53, -0.115), Vector3(0.02, 0.01, 0.01), Color(0.95, 0.45, 0.45), 6, 3)
	else:
		for side in [-1, 1]:
			_sphere(st, Vector3(side * 0.07, 0.69, 0.0), Vector3(0.025, 0.06, 0.025), Color(0.55, 0.5, 0.6), 6, 4)
		_sphere(st, Vector3(0, 0.535, -0.112), Vector3(0.04, 0.008, 0.01), Color(0.1, 0.05, 0.1), 6, 3)
	return st.commit()


func _limb_mesh() -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = 0.04
	c.height = 0.2
	c.radial_segments = 8
	c.rings = 2
	return c


func _people_mm(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.7
	inst.material_override = mat
	add_child(inst)
	return mm


func _build_people() -> void:
	_mm_us = _people_mm(_person_mesh(true), MAX_PEOPLE)
	_mm_them = _people_mm(_person_mesh(false), MAX_PEOPLE)
	_mm_limbs = _people_mm(_limb_mesh(), MAX_PEOPLE * 4 * 2)
	_buf_us.resize(MAX_PEOPLE * 16)
	_buf_them.resize(MAX_PEOPLE * 16)
	_buf_limbs.resize(MAX_PEOPLE * 8 * 16)


static func _put(buf: PackedFloat32Array, i: int, xf: Transform3D, c: Color) -> void:
	var o := i * 16
	var b := xf.basis
	buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = xf.origin.x
	buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = xf.origin.y
	buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = xf.origin.z
	buf[o + 12] = c.r; buf[o + 13] = c.g; buf[o + 14] = c.b; buf[o + 15] = c.a


# ------------------------------------------------------------------ per frame
func update_view(delta: float) -> void:
	_time += delta
	_update_people()
	for i in _gate_nodes.size():
		var g: Dictionary = sim.gates[i]
		var gn: Dictionary = _gate_nodes[i]
		gn.root.position = to3(Vector2(g.x, g.y))
		gn.flash = maxf(0.0, gn.flash - delta * 4.0)
		gn.mat.emission_energy_multiplier = gn.flash * 1.5
	for i in _wall_nodes.size():
		var w: Dictionary = sim.walls[i]
		_wall_nodes[i].position = to3(Vector2(w.x, w.y), 0.2)
	for i in _tower_nodes.size():
		var t: Dictionary = sim.towers[i]
		var tn: Dictionary = _tower_nodes[i]
		tn.label.text = str(maxi(0, int(t.hp)))
		tn.shake = maxf(0.0, tn.shake - delta * 5.0)
		var base := to3(Vector2(t.x, t.rect.position.y + t.rect.size.y * 0.5))
		if t.hp <= 0:
			tn.down = minf(1.0, tn.down + delta * 1.5)
			tn.label.visible = false
		tn.root.position = base + Vector3(sin(_time * 70.0) * 0.05 * tn.shake, -2.6 * tn.down * tn.down, 0)
	_launcher.position = to3(Vector2(sim.launcher_x, TowerSim.LAUNCHER_Y + 4))
	if sim.shots != _last_shots:
		_last_shots = sim.shots
		_recoil = 1.0
	_recoil = maxf(0.0, _recoil - delta * 9.0)
	_barrel.position = Vector3(0, 0.55, 0.12 * _recoil)
	for p in _puffs:
		if p.node.visible:
			p.t += delta / 0.3
			if p.t >= 1.0:
				p.node.visible = false
			else:
				p.node.scale = Vector3.ONE * (0.6 + p.t * 1.6)
				p.mat.albedo_color.a = 1.0 - p.t


## Visual events from the simulation.
func on_event(ev: Dictionary) -> void:
	match ev.kind:
		"gate":
			if ev.id < _gate_nodes.size():
				_gate_nodes[ev.id].flash = 1.0
		"tower_hit":
			_tower_nodes[ev.tower].shake = 1.0
			_puff(ev.p, Color("ffe28a"), 0.9)
		"tower_down":
			_puff(ev.p, Color("8a5cd6"), 2.0)
		"pop":
			_puff(ev.p, Color.WHITE, 0.4)
		"base_hit":
			_puff(ev.p, Color("d9576b"), 0.6)
		"big_shot":
			_puff(ev.p, Color("ffb84d"), 0.6)


func _puff(p: Vector2, c: Color, h: float) -> void:
	for pf in _puffs:
		if not pf.node.visible:
			pf.node.visible = true
			pf.t = 0.0
			pf.node.position = to3(p, h)
			pf.mat.albedo_color = c
			return


func _walk_pose(buf_body: PackedFloat32Array, bi: int, li: int, pos: Vector3, yaw: float, scale: float, phase: float, col: Color) -> void:
	var swing := sin(phase)
	var bob := absf(cos(phase)) * 0.035
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
	var root := Transform3D(basis, pos)
	_put(buf_body, bi, root * Transform3D(Basis(), Vector3(0, bob, 0)), col)
	var limb_col := col.darkened(0.25)
	# legs: pivot at the hip, swing around X
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var a := swing * 0.7 * side
		var hip := Transform3D(Basis(), Vector3(side * 0.055, 0.21 + bob, 0))
		var leg := hip * Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, -0.1, 0))
		_put(_buf_limbs, li + k, root * leg, limb_col)
	# arms: opposite to legs
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var a := -swing * 0.8 * side
		var sh := Transform3D(Basis(), Vector3(side * 0.14, 0.43 + bob, 0))
		var arm := sh * Transform3D(Basis(Vector3.RIGHT, a) * Basis(Vector3.BACK, side * 0.25), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, -0.1, 0))
		_put(_buf_limbs, li + 2 + k, root * arm, col)


func _update_people() -> void:
	var nu := mini(sim.units.size(), MAX_PEOPLE)
	var ne := mini(sim.enemies.size(), MAX_PEOPLE)
	var li := 0
	for i in nu:
		var u: Dictionary = sim.units[i]
		var p: Vector2 = u.p
		var yaw := 0.0
		if p.y < TowerSim.STEER_Y:
			var t := sim.nearest_tower(p.x)
			if not t.is_empty():
				var d: Vector2 = Vector2(t.x, TowerSim.TOWER_BOTTOM) - p
				yaw = atan2(-d.x, -d.y)
		var sc := 2.6 if u.big else 1.6
		var col := C_US.lightened(0.15) if u.big else C_US
		_walk_pose(_buf_us, i, li, to3(p), yaw, sc, _time * 14.0 + u.id * 1.37, col)
		li += 4
	for i in ne:
		var e: Dictionary = sim.enemies[i]
		var p: Vector2 = e.p
		var d: Vector2 = Vector2(sim.launcher_x, TowerSim.BASE_Y) - p
		var yaw := atan2(-d.x, -d.y)
		var sc := 2.6 if e.big else 1.6
		_walk_pose(_buf_them, i, li, to3(p), yaw, sc, _time * 11.0 + e.id * 1.91, C_THEM)
		li += 4
	_mm_us.visible_instance_count = nu
	_mm_them.visible_instance_count = ne
	_mm_limbs.visible_instance_count = li
	RenderingServer.multimesh_set_buffer(_mm_us.get_rid(), _buf_us)
	RenderingServer.multimesh_set_buffer(_mm_them.get_rid(), _buf_them)
	RenderingServer.multimesh_set_buffer(_mm_limbs.get_rid(), _buf_limbs)
