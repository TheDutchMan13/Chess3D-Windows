class_name BoardView
extends Node3D
## Everything you see in 3D: board, pieces, lights, camera and the two styles.

const NAMES := ["", "pawn", "knight", "bishop", "rook", "queen", "king"]
const HEIGHT := [0.0, 0.93, 1.31, 1.35, 1.02, 1.55, 1.80]
const STYLES := {
	wood = {
		label = "Classic wood",
		light_a = Color("b0854f"), light_b = Color("cfa972"), dark_a = Color("3a2014"), dark_b = Color("643c24"),
		glow = Color("ffb300"), dot = Color("9c4a00"), last = Color("d39a12"),
		frame = [Color("2c1208"), Color("5a2a14")], table = [Color("1c0f08"), Color("3a2112")],
		sky = [Color("120a06"), Color("3a2618"), Color("ffdcae")], far = Color("0d0805"),
		key = Color("ffe6c4"), label_color = Color("e8c48c"), ambient = 0.55,
	},
	glass = {
		label = "Glass and marble",
		light_a = Color("c3c9cf"), light_b = Color("808b95"), dark_a = Color("1c2a36"), dark_b = Color("7f97a8"),
		glow = Color("27d9ff"), dot = Color("006f94"), last = Color("3aa6c4"),
		frame = [Color("0b1016"), Color("1a242e")], table = [Color("06090d"), Color("10161c")],
		sky = [Color("060a10"), Color("1c2c3c"), Color("e4f1ff")], far = Color("05080c"),
		key = Color("f2f7ff"), label_color = Color("a9d4e6"), ambient = 0.75,
	},
}

signal settled

var style := "wood"
var pieces := {}          # square -> MeshInstance3D
var yaw := 0.0
var pitch := 0.86
var distance := 19.0
var panel_fraction := 0.0 # part of the window covered by the side panel
var busy := false
var generation := 0       # goes up each time the pieces are rebuilt

var _taken := {1: [], -1: []}
var _meshes := {}
var _materials := {}
var _board_mat := ShaderMaterial.new()
var _frame_mat := ShaderMaterial.new()
var _table_mat := ShaderMaterial.new()
var _sky_mat := ShaderMaterial.new()
var _env := Environment.new()
var _camera := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _fill := OmniLight3D.new()
var _labels: Array[Label3D] = []
var _holder := Node3D.new()
var _target := {yaw = 0.0, pitch = 0.86, distance = 19.0}
var _marks := PackedInt32Array()


func _ready() -> void:
	for i in range(1, 7):
		_meshes[i] = load("res://models/%s.obj" % NAMES[i])
	_marks.resize(64)
	_board_mat.shader = load("res://shaders/board.gdshader")
	_frame_mat.shader = load("res://shaders/wood.gdshader")
	_table_mat.shader = load("res://shaders/table.gdshader")
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	_make_piece_materials()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	_add_mesh(plane, _board_mat, Vector3.ZERO)
	_add_mesh(load("res://models/frame.obj"), _frame_mat, Vector3.ZERO)
	var table := PlaneMesh.new()
	table.size = Vector2(120, 120)
	_add_mesh(table, _table_mat, Vector3(0, -0.45, 0))
	add_child(_holder)
	_make_labels()

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_512
	_env.background_mode = Environment.BG_COLOR
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_white = 6.0
	var world := WorldEnvironment.new()
	world.environment = _env
	add_child(world)

	_sun.rotation_degrees = Vector3(-52, -58, 0)
	_sun.shadow_enabled = true
	_sun.light_angular_distance = 2.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 44.0
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 1.0
	add_child(_sun)
	_fill.position = Vector3(6, 5, 5)
	_fill.omni_range = 22.0
	add_child(_fill)

	_camera.fov = 30.0
	add_child(_camera)
	set_quality(true)
	set_style(style)


func _add_mesh(mesh: Mesh, mat: Material, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)


func _make_piece_materials() -> void:
	var wood: Shader = load("res://shaders/wood.gdshader")
	var glass: Shader = load("res://shaders/glass.gdshader")
	for side in [1, -1]:
		var w := ShaderMaterial.new()
		w.shader = wood
		w.set_shader_parameter("col_a", Color("d9ab68") if side == 1 else Color("2a130a"))
		w.set_shader_parameter("col_b", Color("f2d49c") if side == 1 else Color("4d2614"))
		w.set_shader_parameter("rings", 11.0)
		w.set_shader_parameter("rough", 0.34 if side == 1 else 0.28)
		var g := ShaderMaterial.new()
		g.shader = glass
		g.set_shader_parameter("tint", Color("eefaff") if side == 1 else Color("1d5470"))
		g.set_shader_parameter("body", Color("e8f4fa") if side == 1 else Color("0e3a52"))
		g.set_shader_parameter("milk", 0.26 if side == 1 else 0.45)
		g.set_shader_parameter("edge", 0.9 if side == 1 else 1.2)
		g.set_shader_parameter("opacity", 0.9)
		_materials[side] = {wood = w, glass = g}


func _make_labels() -> void:
	for i in 8:
		for k in 4:
			var l := Label3D.new()
			l.text = "abcdefgh"[i] if k < 2 else str(i + 1)
			l.font_size = 72
			l.pixel_size = 0.0036
			l.outline_size = 0
			l.shaded = false
			var a := i - 3.5
			l.position = [Vector3(a, 0.043, 4.27), Vector3(a, 0.043, -4.27), Vector3(-4.27, 0.043, -a), Vector3(4.27, 0.043, -a)][k]
			l.rotation = Vector3(-PI / 2, 0, 0)
			add_child(l)
			_labels.append(l)


func set_quality(high: bool) -> void:
	_env.ssao_enabled = high
	_env.ssao_radius = 0.7
	_env.ssao_intensity = 2.2
	_env.ssr_enabled = high
	_env.ssr_max_steps = 72
	_env.ssr_fade_in = 0.05
	_env.ssr_depth_tolerance = 0.15
	_env.glow_enabled = high
	_env.glow_intensity = 0.35
	_env.glow_hdr_threshold = 1.1
	get_viewport().msaa_3d = Viewport.MSAA_4X if high else Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if high else Viewport.SCREEN_SPACE_AA_FXAA


func set_style(id: String) -> void:
	style = id
	var s: Dictionary = STYLES[id]
	var stone := 0 if id == "wood" else 1
	for k in ["light_a", "light_b", "dark_a", "dark_b", "glow"]:
		_board_mat.set_shader_parameter(k, s[k])
	_board_mat.set_shader_parameter("dot_col", s.dot)
	_board_mat.set_shader_parameter("last_tint", s.last)
	_board_mat.set_shader_parameter("style", stone)
	_frame_mat.set_shader_parameter("col_a", s.frame[0])
	_frame_mat.set_shader_parameter("col_b", s.frame[1])
	_frame_mat.set_shader_parameter("flat_grain", true)
	_frame_mat.set_shader_parameter("coat", 0.08)
	_frame_mat.set_shader_parameter("rings", 6.0 if stone == 0 else 0.4)
	_frame_mat.set_shader_parameter("rough", 0.3 if stone == 0 else 0.08)
	_table_mat.set_shader_parameter("style", stone)
	_table_mat.set_shader_parameter("col_a", s.table[0])
	_table_mat.set_shader_parameter("col_b", s.table[1])
	_table_mat.set_shader_parameter("far", s.far)
	_sky_mat.set_shader_parameter("low", s.sky[0])
	_sky_mat.set_shader_parameter("high", s.sky[1])
	_sky_mat.set_shader_parameter("lamp", s.sky[2])
	_env.background_color = s.far
	_env.ambient_light_energy = s.ambient
	_sun.light_color = s.key
	_sun.light_energy = 1.45 if stone == 0 else 1.15
	_fill.light_color = s.sky[2]
	_fill.light_energy = 0.9
	for l in _labels:
		l.modulate = s.label_color
	for p in _holder.get_children():
		p.material_override = _materials[p.get_meta("side")][id]


static func square_pos(s: int) -> Vector3:
	return Vector3(s % 8 - 3.5, 0.002, 3.5 - s / 8)


func _spawn(p: int, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var side := signi(p)
	node.mesh = _meshes[absi(p)]
	node.set_meta("side", side)
	node.set_meta("kind", absi(p))
	node.material_override = _materials[side][style]
	# Knights and bishops face the other army; round pieces get a random turn
	# so the grain differs from piece to piece.
	node.rotation.y = side * PI / 2 if absi(p) != 5 and absi(p) != 1 and absi(p) != 4 else randf() * TAU
	if absi(p) == 6:
		node.rotation.y = 0.0
	elif absi(p) == 2:
		node.rotation.y = 0.65 if side == 1 else PI + 0.65
	node.position = at
	_holder.add_child(node)
	return node


## Puts every piece where the rules say it is (new game, undo, load).
func sync(rules: Rules) -> void:
	generation += 1
	busy = false
	for c in _holder.get_children():
		_holder.remove_child(c)
		c.queue_free()
	pieces.clear()
	_taken = {1: [], -1: []}
	for s in 64:
		if rules.board[s]:
			pieces[s] = _spawn(rules.board[s], square_pos(s))
	var count := {}
	for s in 64:
		count[rules.board[s]] = count.get(rules.board[s], 0) + 1
	var full := [0, 8, 2, 2, 2, 1, 1]
	for side in [1, -1]:
		var extra := 0     # promoted pieces mean that many pawns were not captured
		for k in range(2, 6):
			extra += maxi(0, count.get(k * side, 0) - full[k])
		for k in range(1, 6):
			var gone: int = full[k] - count.get(k * side, 0) - (extra if k == 1 else 0)
			for i in gone:
				var node := _spawn(k * side, Vector3.ZERO)
				_taken[side].append(node)
				node.position = _tray(side, _taken[side].size() - 1)


## Captured pieces stand in two rows beside the board.
func _tray(side: int, i: int) -> Vector3:
	var x := 5.2 + 0.8 * (i / 8)
	return Vector3(x if side == -1 else -x, -0.45, (3.4 - 0.88 * (i % 8)) * side * -1.0)


func animate(m: int, rules_before: Rules) -> void:
	busy = true
	var s := Rules.from_sq(m)
	var t := Rules.to_sq(m)
	var p := rules_before.board[s]
	var cap_sq := t
	if absi(p) == 1 and t == rules_before.ep:
		cap_sq = t - 8 * signi(p)
	var victim: MeshInstance3D = pieces.get(cap_sq)
	var node: MeshInstance3D = pieces[s]
	pieces.erase(s)
	pieces.erase(cap_sq)
	pieces[t] = node
	var lift := 1.5 if absi(p) == 2 else 0.22
	var time := 0.30 + 0.035 * node.position.distance_to(square_pos(t))
	var tw := _hop(node, square_pos(t), lift, time)
	if absi(p) == 6 and absi(t - s) == 2:
		var a := t + 1 if t > s else t - 2
		var b := t - 1 if t > s else t + 1
		var rook: MeshInstance3D = pieces[a]
		pieces.erase(a)
		pieces[b] = rook
		_hop(rook, square_pos(b), 1.4, time)
	if victim:
		var side: int = victim.get_meta("side")
		_taken[side].append(victim)
		var spot := _tray(side, _taken[side].size() - 1)
		get_tree().create_timer(time * 0.55).timeout.connect(func():
			if is_instance_valid(victim):
				_hop(victim, spot, 1.7, 0.55))
	await tw.finished
	if Rules.promo(m) and is_instance_valid(node):
		node.queue_free()
		pieces[t] = _spawn(Rules.promo(m) * signi(p), square_pos(t))
	busy = false
	settled.emit()


func _hop(node: Node3D, to: Vector3, lift: float, time: float) -> Tween:
	var from := node.position
	var tw := node.create_tween()
	tw.tween_method(func(k: float):
		node.position = from.lerp(to, k) + Vector3.UP * lift * 4.0 * k * (1.0 - k)
	, 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw


func set_marks(marks: PackedInt32Array) -> void:
	_marks = marks
	_board_mat.set_shader_parameter("marks", _marks)


func pixel_square(at: Vector2, accept: Callable) -> int:
	## The square under the pointer. Pieces are tall, so a piece in front wins
	## over the square behind it whenever it is something you can act on.
	var o := _camera.project_ray_origin(at)
	var d := _camera.project_ray_normal(at)
	var hits := []
	if d.y > -0.01:
		return -1
	for s in pieces:
		var c: Vector3 = square_pos(s)
		var a := Vector2(d.x, d.z)
		var q := Vector2(o.x - c.x, o.z - c.z)
		var b := q.dot(a)
		var kind: int = pieces[s].get_meta("kind")
		# A wide foot and a slim body, close to the real outline.
		for part in [[0.36, 0.0, 0.24], [0.30 if kind == 2 else 0.20, 0.24, HEIGHT[kind]]]:
			var disc: float = b * b - a.dot(a) * (q.dot(q) - part[0] * part[0])
			if disc >= 0.0:
				# Overlap of the ray with the round side and with the height range.
				var enter := maxf((-b - sqrt(disc)) / a.dot(a), (part[2] - o.y) / d.y)
				var leave := minf((-b + sqrt(disc)) / a.dot(a), (part[1] - o.y) / d.y)
				if enter <= leave:
					hits.append([enter, s])
	hits.sort()
	var flat := plane_square(at)
	for h in hits:
		if accept.call(h[1]):
			return h[1]
	return flat


func plane_point(at: Vector2, height := 0.0) -> Vector3:
	var o := _camera.project_ray_origin(at)
	var d := _camera.project_ray_normal(at)
	if d.y > -0.01:
		return Vector3.INF
	return o + d * ((height - o.y) / d.y)


func plane_square(at: Vector2) -> int:
	var p := plane_point(at)
	if absf(p.x) >= 4.0 or absf(p.z) >= 4.0:
		return -1
	return floori(4.0 - p.z) * 8 + floori(p.x + 4.0)


func orbit(by: Vector2) -> void:
	_target.yaw -= by.x * 0.006
	_target.pitch = clampf(_target.pitch + by.y * 0.005, 0.22, 1.55)


func zoom(by: float) -> void:
	_target.distance = clampf(_target.distance * by, 8.0, 30.0)


func view_from(side: int, top := false) -> void:
	var goal := 0.0 if side == 1 else PI
	_target.yaw = goal + roundf((_target.yaw - goal) / TAU) * TAU
	_target.pitch = 1.55 if top else 0.86
	_target.distance = 18.8 if top else 19.0


func is_top() -> bool:
	return _target.pitch > 1.5


func snap_camera() -> void:
	yaw = _target.yaw
	pitch = _target.pitch
	distance = _target.distance
	_process(0.0)


func _process(delta: float) -> void:
	var k := 1.0 - exp(-delta * 9.0)
	yaw = lerpf(yaw, _target.yaw, k)
	pitch = lerpf(pitch, _target.pitch, k)
	distance = lerpf(distance, _target.distance, k)
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x * (1.0 - panel_fraction) / maxf(size.y, 1.0)
	var far := distance * maxf(1.0, 1.225 / aspect)
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_camera.position = dir * far + Vector3(0, 0.1, 0) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.35 * cos(pitch))
	_camera.basis = Basis.from_euler(Vector3(-pitch, yaw, 0))
	# Keep the board centred in the part of the window beside the panel.
	_camera.h_offset = panel_fraction * tan(deg_to_rad(_camera.fov / 2.0)) * far * size.x / size.y
	for i in _labels.size():
		_labels[i].rotation.y = 0.0 if cos(yaw) >= 0.0 else PI
