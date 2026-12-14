extends Node3D

const RUBBER := Color("111619")
const IRON := Color("283138")
const STEEL := Color("48565e")
const EDGE := Color("84929a")
const PAINT := Color("eb5916")
const IVORY := Color("fff1d3")
const AMBER := Color("ff8a19")
const RED := Color("ff2035")
const CYAN := Color("29eaff")
const GOLD := Color("ffbd26")

# Batch the different finishes into a single opaque surface per moving part.
# Vertex color is linear albedo; UV carries metalness and lamp intensity.
const FINISH_SHADER := """
shader_type spatial;
varying vec3 local_pos;

void vertex() {
    local_pos = VERTEX;
}

void fragment() {
    vec3 cell = floor(local_pos * vec3(155.0, 410.0, 155.0));
    vec3 seed = fract(cell * vec3(0.1031, 0.1030, 0.0973));
    seed += dot(seed, seed.yzx + 33.33);
    float grain = fract((seed.x + seed.y) * seed.z) - 0.5;
    grain *= 1.0 - smoothstep(1.5, 5.0, length(VERTEX));
    ALBEDO = COLOR.rgb * (1.0 + grain * 0.14);
    METALLIC = UV.x;
    ROUGHNESS = 0.62 - UV.x * 0.31 + grain * 0.16;
    EMISSION = COLOR.rgb * UV.y;
}
"""

var _finish: ShaderMaterial
var _font: FontVariation
var _meshes: Dictionary[String, ArrayMesh] = {}
var _surface := SurfaceTool.new()
var _pose := Transform3D.IDENTITY


func gate(z: float, title: String) -> Node3D:
	var frame := _root_at(Vector3(0, 0, z))
	var panel := _root_at(frame.position)
	if not _meshes.has("jamb"):
		_begin()
		_build_jamb()
		_store("jamb")
		_begin()
		_plate(0, 1.75, 0, 4, 3.5, 0.1, RUBBER)
		for side in [0.0, PI]:
			_pose = Transform3D(Basis(Vector3.UP, side), Vector3.ZERO)
			_build_door_face()
		_store("panel")
	_instance(frame, "jamb")
	_instance(panel, "panel")
	_caption(frame, title, Vector3(0, 3.749, 0.405), 3.0, 0.295, IVORY)
	return panel


func console_at(at: Vector3, title: String) -> Node3D:
	var terminal := _root_at(at)
	var screen := Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(0, 1.053, 0.105))
	if not _meshes.has("terminal"):
		_begin()
		_plate(0, 0.065, 0, 0.85, 0.13, 0.55, IRON, 0.035)
		_plate(0, 0.15, 0, 0.68, 0.07, 0.45, STEEL, 0.02)
		_plate(0, 0.51, -0.045, 0.53, 0.69, 0.33, IRON, 0.06)
		_plate(0, 0.49, 0.125, 0.39, 0.51, 0.04, STEEL, 0.04)
		for i in 7:
			_plate(0, 0.334 + i * 0.036, 0.148, 0.28, 0.019, 0.012, RUBBER)
		_plate(0, 0.67, 0.149, 0.29, 0.06, 0.016, PAINT)
		for s in [-1.0, 1.0]:
			_plate(s * 0.257, 0.49, 0.073, 0.045, 0.64, 0.146, EDGE, 0.018)
			_plate(s * 0.257, 0.49, 0.15, 0.017, 0.45, 0.014, AMBER, 0, 2.5)
		_plate(0, 0.98, -0.095, 0.75, 0.55, 0.34, IRON, 0.085)
		_pose = screen
		_plate(0, 0, -0.035, 0.85, 0.5, 0.18, STEEL, 0.06)
		_plate(0, 0, 0.063, 0.793, 0.446, 0.035, RUBBER, 0.046)
		_plate(0, 0.05, 0.083, 0.71, 0.216, 0.014, AMBER, 0.015, 1.8)
		_plate(0, 0.05, 0.092, 0.697, 0.2, 0.01, Color("522005"), 0.012, 0.95)
		# Recessed control strip with a raised, guarded amber switch.
		_plate(0, -0.135, 0.091, 0.245, 0.108, 0.046, EDGE, 0.018)
		_plate(0, -0.135, 0.122, 0.198, 0.078, 0.04, AMBER, 0.013, 4.0)
		for s in [-1.0, 1.0]:
			_plate(s * 0.388, 0, 0.074, 0.035, 0.29, 0.047, PAINT)
			for i in 5:
				var x: float = s * (0.18 + i * 0.035)
				_bar(Vector2(x, -0.164), Vector2(x + s * 0.023, -0.107), 0.018, 0.085, 0.012, IVORY if i == 0 else PAINT)
			_plate(s * 0.211, 0.188, 0.083, 0.21, 0.013, 0.012, AMBER, 0, 3.0)
		_store("terminal")
	_instance(terminal, "terminal")
	var label := _caption(terminal, title, screen * Vector3(0, 0.05, 0.1), 0.638, 0.132, Color("ffdb83"))
	label.basis = screen.basis
	return terminal


func pickup(at: Vector3, kind: String) -> Node3D:
	var item := _root_at(at)
	var tint := RED if kind == "health" else (CYAN if kind == "armor" else GOLD)
	if not _meshes.has(kind):
		_begin()
		match kind:
			"health": _cross()
			"armor": _shield()
			_: _shard()
		_store(kind)
		_begin()
		_pose = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.UP * 0.014)
		for i in 24:
			if i % 6 < 4:
				var a := TAU * i / 24.0
				_bar(Vector2.from_angle(a) * 0.29, Vector2.from_angle(a + TAU / 24.0) * 0.29, 0.018, 0, 0.008, tint, 1.4)
		_store(kind + "_ring")
	_instance(item, kind + "_ring").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var icon := _instance(item, kind)
	icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	icon.position.y = 0.67
	var bob := item.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob.tween_property(icon, "position:y", 0.81, 1.1)
	bob.tween_property(icon, "position:y", 0.67, 1.1)
	var turn := item.create_tween().set_loops()
	turn.tween_property(icon, "rotation:y", TAU, 4.5 if kind == "secret" else 7.0).from(0.0)
	return item


func _build_jamb() -> void:
	for s in [-1.0, 1.0]:
		var x: float = s * 2.19
		_plate(x, 1.761, 0, 0.38, 3.522, 0.6, IRON)
		_plate(x, 1.74, 0.313, 0.304, 3.45, 0.067, STEEL, 0.06)
		_plate(x, 1.77, 0.35, 0.17, 2.78, 0.04, RUBBER, 0.05)
		for i in 3:
			_plate(x, 0.94 + i * 0.83, 0.374, 0.049, 0.76, 0.02, AMBER, 0.016, 4.0)
		for y in [0.175, 3.33]:
			_plate(x, y, 0.325, 0.38, 0.34, 0.16, STEEL, 0.044)
			_plate(x, y, 0.41, 0.27, 0.07, 0.019, PAINT)
	_plate(0, 3.746, 0.244, 4.76, 0.492, 0.188, STEEL, 0.046)
	_plate(0, 3.746, 0.354, 4.62, 0.408, 0.087, RUBBER, 0.08)
	for s in [-1.0, 1.0]:
		for i in 4:
			var x: float = (1.67 + i * 0.136) * s
			_bar(Vector2(x, 3.638), Vector2(x + 0.098 * s, 3.855), 0.062, 0.404, 0.018, AMBER, 2.6)
		_plate(0, 3.746 + s * 0.199, 0.398, 3.24, 0.014, 0.018, IVORY, 0, 2.2)


func _build_door_face() -> void:
	for s in [-1.0, 1.0]:
		var x: float = s * 0.996
		_plate(x, 1.75, 0.059, 1.964, 3.47, 0.022, STEEL, 0.105)
		_plate(x, 1.76, 0.074, 1.762, 2.69, 0.018, IRON, 0.21)
		_plate(x, 1.76, 0.085, 1.58, 2.51, 0.012, RUBBER, 0.195)
		for v in [-1.0, 1.0]:
			var y: float = 1.75 + v * 0.67
			_plate(x, y, 0.092, 1.51, 1.075, 0.012, STEEL, 0.171)
			_plate(x, y, 0.099, 1.403, 0.962, 0.005, IRON, 0.154)
			_bar(Vector2(s * 0.416, y - v * 0.282), Vector2(s * 1.574, y + v * 0.282), 0.119, 0.104, 0.012, STEEL)
			for i in 4:
				_plate(s * (1.19 + i * 0.088), y - v * 0.272, 0.104, 0.048, 0.147, 0.009, RUBBER, 0.014)
			for bx in [0.15, 1.845]:
				_plate(s * bx, 1.75 + v * 1.291, 0.084, 0.066, 0.066, 0.024, EDGE, 0.018)
			var stripe_y: float = 1.75 + v * 1.545
			_plate(x, stripe_y, 0.075, 1.82, 0.184, 0.016, RUBBER)
			for i in 9:
				var dx: float = s * (0.173 + i * 0.19)
				_bar(Vector2(dx, stripe_y - 0.064), Vector2(dx + s * 0.12, stripe_y + 0.064), 0.076, 0.086, 0.01, IVORY if i % 4 == 0 else PAINT, 0.12)
		_plate(x, 1.75, 0.096, 1.69, 0.21, 0.023, STEEL, 0.047)
		_plate(s * 1.278, 1.75, 0.106, 0.85, 0.051, 0.008, PAINT, 0, 1.5)
		_plate(s * 0.068, 1.75, 0.083, 0.043, 2.1, 0.029, AMBER, 0, 2.4)
	# Central lift marks span the joint; both leaves travel together.
	_plate(0, 1.75, 0.102, 0.67, 0.67, 0.012, RUBBER, 0.123)
	for y in [1.574, 1.742]:
		for s in [-1.0, 1.0]:
			_bar(Vector2(s * 0.213, y), Vector2(0, y + 0.124), 0.079, 0.109, 0.002, IVORY, 1.35)


func _cross() -> void:
	for layer in 2:
		var span := 0.168 - layer * 0.044
		var reach := 0.54 - layer * 0.044
		var depth := 0.141 + layer * 0.024
		var color := IRON if layer == 0 else RED
		_plate(0, 0, 0, span, reach, depth, color, 0.023, layer * 3.3)
		for s in [-1.0, 1.0]:
			_plate(s * (reach + span) * 0.25, 0, 0, (reach - span) * 0.5, span, depth, color, 0, layer * 3.3)
	for s in [-1.0, 1.0]:
		_plate(0, 0, s * 0.085, 0.064, 0.064, 0.01, IVORY, 0.01, 3.0)


func _shield() -> void:
	var crest := PackedVector2Array([Vector2(0, -0.315), Vector2(0.197, -0.137), Vector2(0.263, 0.18), Vector2(0, 0.269), Vector2(-0.263, 0.18), Vector2(-0.197, -0.137)])
	_extrude(crest, 0, 0.125, CYAN, 2.6)
	for i in crest.size():
		crest[i] *= 0.836
	_extrude(crest, 0, 0.142, IRON)
	for s in [-1.0, 1.0]:
		for y in [-0.139, -0.003]:
			_bar(Vector2(0, y), Vector2(s * 0.128, y + 0.092), 0.066, 0, 0.154, CYAN, 2.4)


func _shard() -> void:
	var top := Vector3(0, 0.32, 0)
	var tip := Vector3(0, -0.36, 0)
	for i in 6:
		var a := Vector3(0.117, 0.068, 0).rotated(Vector3.UP, TAU * i / 6.0)
		var b := a.rotated(Vector3.UP, TAU / 6.0)
		_coat(IVORY if i % 3 == 0 else GOLD, 2.6)
		_triangle(top, a, b)
		_coat(PAINT if i % 2 == 0 else GOLD, 1.8)
		_triangle(tip, b, a)
	for s in [-1.0, 1.0]:
		for v in [-1.0, 1.0]:
			_bar(Vector2(s * 0.058, v * 0.294), Vector2(s * 0.225, 0), 0.019, 0, 0.022, GOLD, 2.0)
		_plate(s * 0.225, 0, 0, 0.068, 0.092, 0.07, IVORY, 0.032, 2.4)
		_plate(0, s * 0.405, 0, 0.043, 0.043, 0.043, GOLD, 0.014, 3.0)


func _root_at(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	return root


func _caption(parent: Node3D, title: String, at: Vector3, width: float, height: float, tint: Color) -> Label3D:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.6
	var label := Label3D.new()
	label.font = _font
	label.font_size = 96
	label.text = title.to_upper()
	var size := _font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
	label.pixel_size = minf(width / maxf(1, size.x), height / label.font_size)
	label.position = at
	label.modulate = tint * Color(2.0, 2.0, 2.0, 1.0)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	parent.add_child(label)
	return label


func _begin() -> void:
	_pose = Transform3D.IDENTITY
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func _store(key: String) -> void:
	if _finish == null:
		_finish = ShaderMaterial.new()
		_finish.shader = Shader.new()
		_finish.shader.code = FINISH_SHADER
	_surface.set_material(_finish)
	_surface.index()
	_meshes[key] = _surface.commit()


func _instance(parent: Node3D, key: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _meshes[key]
	parent.add_child(part)
	return part


func _plate(x: float, y: float, z: float, w: float, h: float, depth: float, color: Color, cut := 0.0, glow := 0.0) -> void:
	var l := x - w * 0.5
	var r := x + w * 0.5
	var b := y - h * 0.5
	var t := y + h * 0.5
	if cut > 0:
		_extrude(PackedVector2Array([
			Vector2(l + cut, b), Vector2(r - cut, b), Vector2(r, b + cut), Vector2(r, t - cut),
			Vector2(r - cut, t), Vector2(l + cut, t), Vector2(l, t - cut), Vector2(l, b + cut)
		]), z, depth, color, glow)
	else:
		_extrude(PackedVector2Array([Vector2(l, b), Vector2(r, b), Vector2(r, t), Vector2(l, t)]), z, depth, color, glow)


func _bar(a: Vector2, b: Vector2, width: float, z: float, depth: float, color: Color, glow := 0.0) -> void:
	var offset := (b - a).normalized().orthogonal() * width * 0.5
	_extrude(PackedVector2Array([a + offset, b + offset, b - offset, a - offset]), z, depth, color, glow)


# Convex outlines are counterclockwise when viewed from +Z.
func _extrude(points: PackedVector2Array, z: float, depth: float, color: Color, glow := 0.0) -> void:
	_coat(color, glow)
	var dz := Vector3.BACK * depth
	var first := Vector3(points[0].x, points[0].y, z - depth * 0.5)
	var a := first
	for i in points.size():
		var p := points[(i + 1) % points.size()]
		var b := Vector3(p.x, p.y, first.z)
		if i > 0 and i < points.size() - 1:
			_triangle(first, b, a)
			_triangle(first + dz, a + dz, b + dz)
		_triangle(a, b, b + dz)
		_triangle(a, b + dz, a + dz)
		a = b


func _coat(color: Color, glow: float) -> void:
	var metal := 0.74 if color == STEEL or color == EDGE or color == IRON else 0.08
	_surface.set_uv(Vector2(metal, glow))
	_surface.set_color(color.srgb_to_linear())


func _triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	_surface.set_normal(_pose.basis * (b - a).cross(c - a).normalized())
	# Godot uses clockwise front faces.
	_surface.add_vertex(_pose * a)
	_surface.add_vertex(_pose * c)
	_surface.add_vertex(_pose * b)
