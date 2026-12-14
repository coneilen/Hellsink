extends Node3D

# Each rigid part is one indexed surface. UV identifies eyes, bone and metal.
const VOID := Color("0b0809")
const SOOT := Color("201c1e")
const IRON := Color("353436")
const EDGE := Color("565052")
const SINEW := Color("681424")
const CLOT := Color("380e16")
const BRASS := Color("77533b")
const BONE := Color("b4aa8e")
const CHIP := Color("857764")
const EYE := Color("c30716")
const BEVEL := [Vector2(1, 0.64), Vector2(0.74, 1), Vector2(-0.74, 1),
	Vector2(-1, 0.64), Vector2(-1, -0.64), Vector2(-0.74, -1),
	Vector2(0.74, -1), Vector2(1, -0.64)]
const SHADER_SOURCE := """
shader_type spatial;
uniform vec2 response;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

float grit(vec3 p) {
	vec3 q = fract(p * vec3(0.1031, 0.11369, 0.13787));
	q += vec3(dot(q, q.yzx + vec3(19.19)));
	return fract((q.x + q.y) * q.z);
}

// Object-space so the discoloration follows the skin through a pose.
float stain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	vec3 x = vec3(1.0, 0.0, 0.0);
	vec3 y = x.zxy;
	vec3 z = x.yzx;
	vec2 a = mix(vec2(grit(i), grit(i + z)), vec2(grit(i + x), grit(i + x + z)), f.x);
	vec2 b = mix(vec2(grit(i + y), grit(i + y + z)), vec2(grit(i + x + y), grit(i + vec3(1.0))), f.x);
	vec2 c = mix(a, b, f.y);
	return mix(c.x, c.y, f.z);
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float bone = max(-UV.x, 0.0);
	float eye = max(UV.x, 0.0);
	float dirt = stain(local_point * vec3(26.0, 14.0, 24.0));
	float grain = grit(floor(local_point * 234.0));
	float pit = smoothstep(0.52, 0.88, dirt * 0.75 + grain * 0.25);
	paint *= mix(1.0 - 0.26 * dirt, 1.0, eye);
	paint *= mix(vec3(1.0), vec3(0.58, 0.38, 0.32), pit * bone);
	if (!OUTPUT_IS_SRGB) {
		paint = pow(paint, vec3(2.2));
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = paint;
	METALLIC = UV.y;
	ROUGHNESS = clamp(0.47 + 0.26 * bone + 0.19 * dirt + 0.08 * grain - 0.28 * UV.y, 0.2, 0.98);
	EMISSION = vec3(0.86, 0.001, 0.009) * eye * (1.0 + 1.65 * response.x);
	EMISSION += vec3(0.16, 0.005, 0.009) * response.x * rim;
	EMISSION += vec3(0.37, 0.039, 0.028) * response.y * (0.24 + rim + paint.r);
}
"""

static var _shader: Shader
static var _meshes: Dictionary[String, ArrayMesh] = {}
var _material: ShaderMaterial
var _tool: SurfaceTool
var _kind: int
var _body: Node3D
var _head: Node3D
var _upper: Array[Node3D] = []
var _lower: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _rings: Array[Node3D] = []
var _tails: Array[Node3D] = []


func build(kind: int) -> void:
	_kind = kind
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_SOURCE
	_material = ShaderMaterial.new()
	_material.shader = _shader
	match kind:
		0:
			_body = _part(self, "Hollow", Vector3.ZERO, _hollow)
			_head = _part(_body, "Visor", Vector3(-0.033, 0.765, -0.318), _visor)
			for s: float in [-1.0, 1.0]:
				_upper.append(_part(self, "Femur", Vector3.ZERO, _femur))
				_lower.append(_part(self, "Shin", Vector3.ZERO, _shin))
				_feet.append(_part(self, "Boot", Vector3.ZERO, _boot))
				var arm := _part(_body, "Socket" + str(s), Vector3(s * 0.286, 0.632 + s * 0.055, -0.053), _socket.bind(s))
				_arms.append(arm)
				_hands.append(_part(arm, "Tongs" + str(s), Vector3(s * 0.08, -0.385, 0.07), _tongs.bind(s)))
		1:
			_body = _part(self, "Skitter", Vector3.ZERO, _skitter)
			_head = _part(_body, "Prow", Vector3(0, -0.089, -0.259), _prow)
			for s: float in [-1.0, 1.0]:
				_hands.append(_part(_head, "Fang" + str(s), Vector3(0.108 * s, -0.065, -0.086), _fang.bind(s)))
				for _row: int in 3:
					_upper.append(_part(self, "Strut", Vector3.ZERO, _strut))
					_lower.append(_part(self, "Stilt", Vector3.ZERO, _stilt))
		2:
			_body = _part(self, "Cantor", Vector3.ZERO, _cantor)
			_head = _part(_body, "Reliquary", Vector3(0, 0.41, -0.125), _reliquary)
			for i: int in 2:
				_rings.append(_part(_body, "Halo" + str(i), Vector3(0, 0.27, 0.183 - 0.045 * i), _halo.bind(i)))
			for s: float in [-1.0, 1.0]:
				var arm := _part(_body, "Sleeve" + str(s), Vector3(s * 0.239, 0.13, 0), _sleeve.bind(s))
				_arms.append(arm)
				_hands.append(_part(arm, "Claw" + str(s), Vector3(s * 0.087, -0.43, 0.05), _claw.bind(s)))
			for i: int in 7:
				var angle := TAU * i / 7.0
				var anchor := Vector3(sin(angle) * 0.137, -0.29, -cos(angle) * 0.115)
				_tails.append(_part(_body, "Pennant" + str(i % 3), anchor, _pennant.bind(i % 3)))
	animate(0.0, 0.0, 0.0, 0.0)


func animate(time: float, moving: float, windup: float, hurt: float) -> void:
	var charge := windup * windup
	_material.set_shader_parameter(&"response", Vector2(charge, hurt))
	match _kind:
		0: _lumber(time, moving, windup, hurt)
		1: _scuttle(time, moving, windup, hurt)
		2: _levitate(time, moving, windup, hurt)


func _part(parent: Node3D, key: String, at: Vector3, sculpt: Callable) -> MeshInstance3D:
	if not _meshes.has(key):
		_tool = SurfaceTool.new()
		_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		sculpt.call()
		_tool.index()
		_meshes[key] = _tool.commit()
		_tool = null
	var piece := MeshInstance3D.new()
	piece.name = key.validate_node_name()
	piece.mesh = _meshes[key]
	piece.material_override = _material
	parent.add_child(piece)
	piece.position = at
	return piece


# Local Y runs along a link. Keep the wide face toward the viewer on diagonal links.
func _frame(axis: Vector3) -> Basis:
	var y := axis.normalized()
	var guide := Vector3.BACK if absf(y.z) < 0.94 else Vector3.UP
	var x := y.cross(guide).normalized()
	return Basis(x, y, x.cross(y))


func _link(piece: Node3D, a: Vector3, b: Vector3) -> void:
	var frame := _frame(b - a)
	frame.y = b - a
	piece.transform = Transform3D(frame, a)


func _pigment(tint: Color) -> void:
	var surface := 0.0
	var metal := 0.0
	if tint == EYE:
		surface = 1.0
	elif tint == BONE or tint == CHIP:
		surface = -1.0
	elif tint == IRON or tint == EDGE or tint == BRASS:
		metal = 0.47
	_tool.set_color(tint)
	_tool.set_uv(Vector2(surface, metal))


# Bevelled tapered plates or octagonal turned stock. Clockwise fronts, flat normals.
func _solid(a: Vector3, b: Vector3, wa: float, wb: float, da: float, db: float, tint: Color, lathe: bool = false) -> void:
	var frame := _frame(b - a)
	_pigment(tint)
	var prev_a := Vector3.ZERO
	var prev_b := Vector3.ZERO
	for i: int in 9:
		var v: Vector2 = Vector2.from_angle((i % 8) * TAU / 8.0) if lathe else BEVEL[i % 8]
		var next_a := a + frame.x * v.x * wa + frame.z * v.y * da
		var next_b := b + frame.x * v.x * wb + frame.z * v.y * db
		if i > 0:
			_tool.set_normal((prev_b - prev_a).cross(next_a - prev_a).normalized())
			for point: Vector3 in [prev_a, next_a, next_b, prev_a, next_b, prev_b]:
				_tool.add_vertex(point)
			_tool.set_normal(-frame.y)
			_tool.add_vertex(a)
			_tool.add_vertex(next_a)
			_tool.add_vertex(prev_a)
			_tool.set_normal(frame.y)
			_tool.add_vertex(b)
			_tool.add_vertex(prev_b)
			_tool.add_vertex(next_b)
		prev_a = next_a
		prev_b = next_b


func _rod(a: Vector3, b: Vector3, r: float, end_r: float, tint: Color) -> void:
	_solid(a, b, r, end_r, r, end_r, tint, true)


func _plate(a: Vector3, b: Vector3, wa: float, wb: float, depth: float, tint: Color) -> void:
	_solid(a, b, wa, wb, depth, depth, tint)


func _hook(root: Vector3, joint: Vector3, tip: Vector3, radius: float, tint: Color) -> void:
	_rod(root, joint, radius, radius * 0.59, tint)
	_rod(joint.lerp(root, 0.06), tip, radius * 0.61, 0.0015, tint)


# Closed triangular splinters leave actual gaps through the porcelain.
func _facet(a: Vector3, b: Vector3, c: Vector3, opposite: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	var flip := n.dot(opposite - a) > 0.0
	_tool.set_normal(-n if flip else n)
	_tool.add_vertex(a)
	_tool.add_vertex(c if flip else b)
	_tool.add_vertex(b if flip else c)


func _shard(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var d := (a + b + c) / 3.0 + Vector3.BACK * 0.077
	_pigment(tint)
	_facet(a, b, c, d)
	_facet(d, b, a, c)
	_facet(d, c, b, a)
	_facet(d, a, c, b)


func _eye(p: Vector3, r: float) -> void:
	_rod(p + Vector3.BACK * 0.036, p, r * 2.34, r * 1.72, VOID)
	_rod(p, p + Vector3.FORWARD * 0.006, r, r * 0.85, EYE)


# Brief involuntary double-take with long stretches of stillness.
func _tic(t: float) -> float:
	var pulse := maxf(0.0, sin(t * 2.23 + 0.57 * sin(t * 3.08)))
	return pow(pulse, 26.0) * sin(29.0 * t)


# Hollow: a crooked rib cage pulled forward under a comb of vertebrae.
func _hollow() -> void:
	_solid(Vector3(0, -0.069, 0), Vector3(0, 0.087, 0), 0.128, 0.166, 0.092, 0.109, IRON)
	_rod(Vector3.ZERO, Vector3(0.032, 0.51, 0.055), 0.071, 0.085, CLOT)
	_solid(Vector3(0.03, 0.306, 0.024), Vector3(0, 0.638, -0.025), 0.083, 0.207, 0.08, 0.152, SOOT, true)
	_solid(Vector3(0, 0.607, -0.039), Vector3(0.039, 0.841, -0.012), 0.239, 0.103, 0.162, 0.13, IRON, true)
	_rod(Vector3(0, 0.79, -0.03), Vector3(-0.033, 0.775, -0.329), 0.132, 0.075, SOOT)
	_rod(Vector3(0.03, 0.29, -0.05), Vector3(-0.021, 0.637, -0.202), 0.02, 0.045, SINEW)
	for i: int in 9:
		var f := i / 8.0
		var p := Vector3(0.033 * sin(f * 4.2), 0.088 + 0.748 * f, 0.076 + 0.096 * sin(f * PI))
		_plate(p, p + Vector3(0, 0.07, -0.01), 0.049, 0.069, 0.058, EDGE if i % 3 == 0 else IRON)
		_rod(p + Vector3(0, 0.053, 0), p + Vector3(0, 0.105, -0.005), 0.044, 0.039, CLOT)
		var sweep := Vector3(0.046 * sin(i * 2.4), 0.045 + 0.235 * f * f, 0.126 + 0.099 * f)
		_hook(p, p + sweep * 0.51 + Vector3.BACK * 0.042, p + sweep, 0.039, CHIP if i > 5 else EDGE)
	for s: float in [-1.0, 1.0]:
		_rod(Vector3(s * 0.11, 0.043, 0.04), Vector3(s * 0.082, 0.59, 0.121), 0.014, 0.032, SINEW)
		_rod(Vector3(0, 0.704, -0.079), Vector3(s * 0.287, 0.632 + s * 0.055, -0.053), 0.091, 0.064, IRON)
		_rod(Vector3(s * 0.206, 0.61, -0.091), Vector3(-0.033, 0.738, -0.297), 0.033, 0.022, CLOT)
		for j: int in 5:
			var y := 0.293 + j * 0.078 + 0.023 * s
			var flank := Vector3(s * (0.128 + j * 0.03), y + 0.065, -0.076 - j * 0.009)
			var rib_tip := Vector3(s * (0.124 if j == 2 and s < 0 else 0.028), y - 0.023, -0.098 - j * 0.035)
			_rod(Vector3(s * 0.05, y + 0.112, 0.091), flank, 0.028, 0.037, IRON)
			_hook(flank, flank.lerp(rib_tip, 0.49) + Vector3(0, -0.048, -0.039), rib_tip, 0.033, CHIP if j % 3 == 0 else EDGE)
		_rod(Vector3(s * 0.109, 0.06, -0.061), Vector3(s * 0.056, 0.383, -0.065), 0.033, 0.013, SINEW)


func _visor() -> void:
	_solid(Vector3(0.014, -0.199, 0), Vector3(0, 0.128, 0), 0.054, 0.142, 0.111, 0.134, VOID)
	_solid(Vector3(0, 0.104, 0), Vector3(-0.023, 0.209, 0.035), 0.144, 0.073, 0.145, 0.086, IRON)
	_shard(Vector3(-0.156, 0.032, -0.119), Vector3(-0.074, 0.207, -0.092), Vector3(-0.002, 0.113, -0.169), BONE)
	_shard(Vector3(-0.155, 0.029, -0.119), Vector3(-0.009, 0.105, -0.17), Vector3(0.012, 0.034, -0.177), BONE)
	_shard(Vector3(-0.058, 0.21, -0.091), Vector3(0.12, 0.17, -0.118), Vector3(0.006, 0.116, -0.166), CHIP)
	_shard(Vector3(0.002, 0.105, -0.17), Vector3(0.128, 0.16, -0.119), Vector3(0.151, 0.065, -0.137), BONE)
	_shard(Vector3(0.006, 0.098, -0.17), Vector3(0.105, 0.067, -0.155), Vector3(0.029, 0.029, -0.175), BONE)
	_shard(Vector3(-0.139, 0.042, -0.119), Vector3(-0.123, -0.052, -0.139), Vector3(-0.051, -0.187, -0.149), CHIP)
	_shard(Vector3(-0.113, -0.041, -0.14), Vector3(-0.025, -0.016, -0.162), Vector3(-0.046, -0.193, -0.155), BONE)
	_shard(Vector3(0.034, -0.027, -0.16), Vector3(0.137, -0.003, -0.129), Vector3(0.079, -0.093, -0.147), BONE)
	_shard(Vector3(-0.017, 0.044, -0.174), Vector3(0.018, 0.047, -0.175), Vector3(0.009, -0.075, -0.192), CHIP)
	_eye(Vector3(-0.061, 0.004, -0.145), 0.014)
	_eye(Vector3(0.065, 0.017, -0.146), 0.011)
	for s: float in [-1.0, 1.0]:
		_rod(Vector3(0.124 * s, 0.04, -0.065), Vector3(0.051 * s, -0.192, -0.093), 0.024, 0.009, SINEW)
		for j: int in 3:
			var p := Vector3(s * (0.009 + j * 0.017), -0.066 - j * 0.007, -0.119)
			_rod(p, p + Vector3(s * 0.006, -0.056 - j * 0.012 + s * 0.009, -0.034), 0.011, 0.002, CHIP)


func _femur() -> void:
	_rod(Vector3.ZERO, Vector3.UP, 0.081, 0.043, SOOT)
	_rod(Vector3(0, 0.04, -0.018), Vector3(0, 0.76, -0.023), 0.089, 0.036, IRON)
	_rod(Vector3(-0.039, 0.18, 0.061), Vector3(0.016, 0.99, 0.038), 0.029, 0.012, SINEW)


func _shin() -> void:
	_rod(Vector3.ZERO, Vector3.UP, 0.064, 0.032, SOOT)
	_solid(Vector3(0, -0.11, -0.033), Vector3(0, 0.79, -0.042), 0.074, 0.017, 0.055, 0.019, IRON)
	_hook(Vector3(0, 0.19, -0.04), Vector3(0, 0, -0.092), Vector3(0, -0.21, -0.114), 0.049, CHIP)
	_rod(Vector3(0, 0.18, 0.061), Vector3(0, 0.95, 0.039), 0.031, 0.009, CLOT)


func _boot() -> void:
	_solid(Vector3(0, 0, -0.039), Vector3(0, 0.112, -0.013), 0.079, 0.044, 0.109, 0.053, SOOT)
	for j: int in range(-1, 2):
		_hook(Vector3(0.039 * j, 0.05, -0.079), Vector3(0.057 * j, 0.041, -0.161), Vector3(0.078 * j, 0.004, -0.231 + 0.034 * absf(j)), 0.03, EDGE)


func _socket(s: float) -> void:
	var elbow := Vector3(s * 0.08, -0.385, 0.07)
	_rod(Vector3.ZERO, elbow, 0.068, 0.04, SOOT)
	_rod(Vector3(s * 0.045, 0, -0.068), elbow - Vector3(0, 0, 0.039), 0.029, 0.012, SINEW)
	_solid(Vector3(0.03 * s, -0.11, 0), Vector3(-0.018 * s, 0.081, 0.018), 0.07, 0.099, 0.084, 0.092, IRON, true)
	_hook(Vector3.ZERO, Vector3(s * 0.07, 0.098, 0.048), Vector3(s * 0.14, 0.215 + s * 0.086, 0.178), 0.062, CHIP)
	if s > 0:
		_hook(Vector3.ZERO, Vector3(0.118, 0.037, 0), Vector3(0.197, 0.156, 0.111), 0.041, EDGE)


func _tongs(s: float) -> void:
	_hook(Vector3(0, -0.21, -0.043), Vector3(s * 0.051, 0, 0.052), Vector3(s * 0.094, 0.103, 0.18), 0.049, EDGE)
	_rod(Vector3.ZERO, Vector3(0, -0.402, -0.086), 0.059, 0.035, IRON)
	_rod(Vector3(s * 0.034, -0.026, -0.056), Vector3(s * 0.021, -0.373, -0.122), 0.023, 0.012, SINEW)
	_plate(Vector3(0, -0.367, -0.091), Vector3(0, -0.46, -0.129), 0.038, 0.076, 0.042, SOOT)
	for i: int in 4:
		var side := i - 1.5
		var knuckle := Vector3(side * 0.066, -0.578 + 0.037 * absf(side) + s * 0.038, -0.151)
		_rod(Vector3(side * 0.038, -0.443, -0.127), knuckle, 0.022, 0.017, CLOT)
		_hook(knuckle, knuckle + Vector3(-side * 0.005, -0.09, -0.049), knuckle + Vector3(-s * 0.047, -0.112, -0.161), 0.019, CHIP)
	_hook(Vector3(-s * 0.042, -0.411, -0.111), Vector3(-s * 0.119, -0.466, -0.191), Vector3(-s * 0.081, -0.537, -0.278), 0.029, EDGE)


func _lumber(t: float, move: float, w: float, h: float) -> void:
	var phase := t * 7.7 + 0.36 * sin(t * 7.7)
	var sway := sin(phase) * move
	var breath := sin(t * 2.8 + 0.54 * sin(t * 1.71))
	var tic := _tic(t) * (1.0 - w)
	_body.position = Vector3(sway * 0.04, 0.838 + 0.014 * breath - 0.047 * move * absf(cos(phase)) - 0.103 * w, 0.04)
	_body.rotation = Vector3(-0.061 - 0.071 * move + 0.17 * w + 0.21 * h, 0.159 * sway - 0.47 * w, 0.045 - 0.069 * sway + 0.12 * h)
	_head.rotation = Vector3(0.043 + 0.043 * breath - 0.16 * w + 0.34 * h + 0.093 * tic, -0.137 * sway + 0.42 * w + 0.16 * tic, -0.26 * (1.0 - w) + 0.19 * tic - 0.22 * h)
	for i: int in 2:
		var s := i * 2.0 - 1.0
		var hip := _body.transform * Vector3(s * 0.123, 0, 0)
		var step_z := -s * sway * 0.235
		var foot := Vector3(s * (0.16 + w * 0.047), maxf(0, cos(phase) * s) * move * 0.127, 0.024 + s * 0.068 + step_z)
		_feet[i].position = foot
		_feet[i].rotation.y = -s * 0.156
		var ankle := foot + Vector3.UP * 0.105
		var bend := sqrt(maxf(0.005, 0.159 - 0.25 * hip.distance_squared_to(ankle)))
		var knee := hip.lerp(ankle, 0.5) + Vector3(s * 0.046, 0, -bend)
		_link(_upper[i], hip, knee)
		_link(_lower[i], knee, ankle)
		_arms[i].rotation = Vector3(-s * 0.47 * sway - 0.16 - s * 0.119 + w * (0.52 - 1.13 * s), 0, s * (0.092 + 0.031 * breath + w * 0.48 + 0.25 * h))
		_hands[i].rotation = Vector3(0.32 + 0.19 * s + w * 0.83 + 0.105 * sin(phase + 0.7) * move, s * 0.22 + 0.131 * tic, -s * 0.163)


# Skitter: cracked chitin, backwards knee spurs and interlocking mouthparts.
func _skitter() -> void:
	_solid(Vector3(0, -0.155, -0.059), Vector3(0, 0.078, 0.015), 0.122, 0.192, 0.179, 0.245, SOOT, true)
	_solid(Vector3(0, 0.037, 0.07), Vector3(0.019, 0.301, 0.217), 0.198, 0.134, 0.231, 0.169, IRON, true)
	_rod(Vector3(0, 0.003, -0.191), Vector3(0.013, 0.338, 0.116), 0.053, 0.032, SINEW)
	_hook(Vector3(0.024, 0.234, 0.19), Vector3(0.039, 0.396, 0.287), Vector3(-0.033, 0.528, 0.447), 0.112, SOOT)
	for s: float in [-1.0, 1.0]:
		for j: int in 4:
			var p := Vector3(s * (0.165 - 0.014 * j), 0.022 + 0.071 * j, -0.046 + 0.062 * j)
			var barb := Vector3(s * (0.149 - 0.021 * j), 0.167 + 0.025 * j + 0.037 * s, 0.205)
			_rod(p, p + Vector3(s * 0.012, 0.038, 0.137), 0.034, 0.009, CLOT)
			_hook(p, p + barb * 0.51 + Vector3(s * 0.048, 0, 0), p + barb, 0.051, EDGE if j == 2 else IRON)
		_solid(Vector3(s * 0.099, 0.003, -0.111), Vector3(s * 0.07, 0.332, 0.091), 0.091, 0.048, 0.111, 0.068, IRON, true)
		_rod(Vector3(s * 0.08, -0.078, -0.017), Vector3(s * 0.138, -0.061, -0.247), 0.047, 0.028, SINEW)


func _prow() -> void:
	_solid(Vector3(0, -0.129, -0.039), Vector3(0, 0.117, 0), 0.067, 0.171, 0.11, 0.151, VOID)
	_solid(Vector3(0, 0.098, 0.012), Vector3(-0.031, 0.237, 0.099), 0.174, 0.103, 0.141, 0.121, SOOT, true)
	_shard(Vector3(-0.131, 0.084, -0.147), Vector3(-0.048, 0.235, 0.003), Vector3(0.029, 0.097, -0.169), CHIP)
	_shard(Vector3(-0.035, 0.23, 0.004), Vector3(0.049, 0.093, -0.162), Vector3(0.139, 0.156, -0.072), BONE)
	_eye(Vector3(-0.039, 0.021, -0.164), 0.013)
	_eye(Vector3(0.041, 0.012, -0.164), 0.013)
	_eye(Vector3(0.086, 0.046, -0.154), 0.008)
	for s: float in [-1.0, 1.0]:
		_shard(Vector3(s * 0.016, 0.084, -0.17), Vector3(s * 0.178, 0.113, -0.101), Vector3(s * 0.132, -0.057, -0.127), CHIP)
		_hook(Vector3(s * 0.114, 0.119, 0), Vector3(s * 0.193, 0.174, 0.012), Vector3(s * 0.252, 0.339 + s * 0.092, 0.147), 0.024, EDGE)
		_hook(Vector3(s * 0.054, -0.038, -0.124), Vector3(s * 0.084, -0.107, -0.181), Vector3(s * 0.018, -0.162, -0.224), 0.026, CHIP)
		_rod(Vector3(s * 0.027, -0.046, -0.124), Vector3(s * 0.02, -0.129, -0.176), 0.021, 0.006, SINEW)


func _fang(s: float) -> void:
	var corner := Vector3(0.057 * s, -0.121, -0.097)
	var bend := Vector3(0.026 * s, -0.208, -0.151)
	_rod(Vector3.ZERO, corner, 0.052, 0.042, IRON)
	_rod(Vector3(0, -0.016, -0.04), bend, 0.021, 0.008, SINEW)
	_hook(corner, bend, Vector3(-s * 0.091, -0.245 + 0.031 * s, -0.206), 0.043, CHIP)
	for j: int in 3:
		var tooth := corner.lerp(bend, j * 0.39)
		_rod(tooth, tooth + Vector3(-s * (0.092 - 0.012 * j), 0.017, -0.041), 0.016, 0.001, BONE)


func _strut() -> void:
	_rod(Vector3.ZERO, Vector3.UP, 0.055, 0.03, SOOT)
	_rod(Vector3(0, 0.02, 0), Vector3(0, 0.57, -0.021), 0.063, 0.028, IRON)
	_rod(Vector3(0, 0.25, -0.059), Vector3(0, 0.975, -0.031), 0.018, 0.008, SINEW)
	_rod(Vector3(0, 0.74, 0), Vector3(0, 1.02, 0), 0.032, 0.049, IRON)


func _stilt() -> void:
	_hook(Vector3(0, 0.116, 0), Vector3(0, -0.048, 0.013), Vector3(0, -0.206, 0.097), 0.052, EDGE)
	_hook(Vector3.ZERO, Vector3(0, 0.342, -0.044), Vector3.UP, 0.061, IRON)
	_rod(Vector3(0, 0.067, -0.039), Vector3(0, 0.365, -0.073), 0.021, 0.005, CLOT)
	_rod(Vector3(0, 0.21, -0.034), Vector3(0, 0.128, -0.131), 0.024, 0.001, CHIP)
	_rod(Vector3(0, 0.664, -0.018), Vector3.UP, 0.021, 0.002, SOOT)


func _scuttle(t: float, move: float, w: float, h: float) -> void:
	var phase := t * 15.5 + 0.57 * sin(t * 7.75)
	var tic := _tic(t * 1.63) * (1.0 - w)
	var bob := sin(phase * 2.0) * move
	var sway := sin(phase) * move
	_body.position = Vector3(0.022 * sway, 0.573 + 0.017 * sin(t * 4.3) + bob * 0.023 - 0.131 * w + h * 0.07, 0.027 + 0.108 * w)
	_body.rotation = Vector3(-0.084 * move + 0.29 * w + 0.22 * h, 0.083 * sway, 0.064 * sway - 0.29 * h)
	_head.rotation = Vector3(0.06 + 0.091 * tic + 0.041 * bob + 0.25 * w, -0.049 * sway + 0.189 * tic, 0.094 * sin(t * 3.2) - 0.123 * tic)
	for i: int in 6:
		var s := -1.0 if i < 3 else 1.0
		var row := float(i % 3 - 1)
		var gait := 1.0 if i % 2 == 0 else -1.0
		var lift := maxf(0.0, gait * cos(phase)) * move
		var pivot := _body.transform * Vector3(s * 0.142, -0.03, row * 0.167)
		var knee := Vector3(s * (0.492 - absf(row) * 0.098 + 0.061 * w), 0.84 + 0.069 * row, row * 0.322)
		knee += Vector3(0.017 * sway, 0.071 * lift - 0.098 * w + 0.012 * bob + 0.033 * gait, -0.078 * sway * gait)
		var toe := Vector3(s * (0.578 - absf(row) * 0.152 + 0.058 * w), 0.172 * lift, row * 0.415 - 0.154 * sway * gait)
		_link(_upper[i], pivot, knee)
		_link(_lower[i], knee, toe)
	for i: int in 2:
		var s := i * 2.0 - 1.0
		_hands[i].rotation = Vector3(-0.17 * w, -s * (0.023 + 0.71 * w), s * (0.06 + 0.15 * tic + 0.047 * sin(13.0 * t + s) + 0.49 * w))


# Cantor: exposed throat, empty sternum, splintered mitre and trailing shroud.
func _cantor() -> void:
	_rod(Vector3(0, -0.61, 0), Vector3(0, 0.26, 0.068), 0.038, 0.054, CLOT)
	_solid(Vector3(0, -0.281, 0), Vector3(0, 0.146, 0.034), 0.059, 0.158, 0.062, 0.097, VOID, true)
	_solid(Vector3(0, -0.43, 0), Vector3(0, -0.195, 0), 0.157, 0.069, 0.144, 0.062, SOOT, true)
	_rod(Vector3(0, 0.118, 0.028), Vector3(0, 0.394, -0.103), 0.069, 0.048, SINEW)
	for j: int in 6:
		var p := Vector3(0.012 * sin(j * 1.4), -0.317 + j * 0.11, 0.05 + 0.01 * j)
		_hook(p, p + Vector3(0, 0.05, 0.081), p + Vector3(0, 0.13 + j * 0.036, 0.159), 0.036, IRON)
	for s: float in [-1.0, 1.0]:
		_rod(Vector3(s * 0.04, -0.34, -0.066), Vector3(s * 0.13, 0.132, -0.036), 0.013, 0.034, SINEW)
		_rod(Vector3(0, 0.081, 0), Vector3(s * 0.248, 0.14, 0), 0.081, 0.048, IRON)
		for j: int in 4:
			var flank := Vector3(s * (0.102 + j * 0.028), -0.153 + 0.087 * j + 0.013 * s, -0.026)
			var tip := Vector3(s * (0.018 + 0.009 * j), flank.y - 0.121 + 0.026 * s, -0.148)
			_hook(flank, flank + Vector3(-s * 0.021, -0.059, -0.091), tip, 0.029, CHIP if j % 2 == 0 else BRASS)
		_hook(Vector3(s * 0.1, 0.124, 0), Vector3(s * 0.237, 0.198, 0.038), Vector3(s * 0.309, 0.387 + 0.092 * s, 0.114), 0.061, IRON)
		_rod(Vector3(s * 0.159, 0.081, -0.032), Vector3(s * 0.045, 0.343, -0.115), 0.02, 0.013, CLOT)


func _reliquary() -> void:
	_solid(Vector3(0, -0.198, 0), Vector3(0, 0.141, 0), 0.032, 0.123, 0.078, 0.112, VOID)
	_solid(Vector3(0, 0.139, 0), Vector3(0.016, 0.273, 0), 0.123, 0.036, 0.112, 0.078, SOOT)
	_shard(Vector3(-0.131, 0.049, -0.097), Vector3(-0.002, 0.292, -0.093), Vector3(0.026, 0.103, -0.163), BONE)
	_shard(Vector3(-0.129, 0.044, -0.098), Vector3(0.022, 0.094, -0.163), Vector3(-0.006, 0.008, -0.158), CHIP)
	_shard(Vector3(0.009, 0.263, -0.103), Vector3(0.139, 0.076, -0.096), Vector3(0.029, 0.058, -0.161), BONE)
	_shard(Vector3(-0.108, -0.009, -0.098), Vector3(-0.012, -0.038, -0.155), Vector3(-0.016, -0.251, -0.142), BONE)
	_shard(Vector3(0.014, -0.034, -0.155), Vector3(0.133, 0.023, -0.097), Vector3(0.066, -0.12, -0.132), BONE)
	_shard(Vector3(0.014, -0.052, -0.152), Vector3(0.06, -0.128, -0.134), Vector3(0.019, -0.204, -0.156), CHIP)
	_eye(Vector3(-0.049, 0.001, -0.135), 0.011)
	_eye(Vector3(0.055, 0.02, -0.135), 0.013)
	for s: float in [-1.0, 1.0]:
		_hook(Vector3(s * 0.079, 0.036, -0.034), Vector3(s * 0.164, 0.16, -0.01), Vector3(s * 0.115, 0.302 + 0.059 * s, 0.064), 0.044, BRASS)
		_rod(Vector3(s * 0.105, 0.026, -0.054), Vector3(s * 0.088, -0.183 + 0.061 * s, -0.087), 0.012, 0.004, SINEW)


func _halo(index: int) -> void:
	var r := 0.479 if index == 0 else 0.364
	var width := 0.015 if index == 0 else 0.009
	var count := 40 if index == 0 else 32
	var step := TAU / count
	for i: int in count:
		if i % 10 == 0 or i == 1 or i == 21 or (i > 11 and i < 16):
			continue
		var a := Vector3(cos(i * step), sin(i * step), 0)
		var b := Vector3(cos((i + 1) * step), sin((i + 1) * step), 0)
		_plate(a * r, b * r, width, width * (0.18 if i % 10 == 9 else 1.0), 0.012, BRASS if index == 0 else IRON)
		if i % 4 == 3:
			var reach := 0.104 + 0.057 * sin(i * 1.79)
			_hook(a * (r + 0.036), a * (r - 0.03), b * (r - reach), 0.019, CHIP if i % 3 == 0 else BRASS)


func _sleeve(s: float) -> void:
	var joint := Vector3(s * 0.087, -0.43, 0.05)
	_rod(Vector3.ZERO, joint, 0.049, 0.026, SOOT)
	_rod(Vector3(s * 0.047, 0, -0.037), joint - Vector3(0, 0, 0.032), 0.019, 0.01, SINEW)
	_hook(Vector3(-s * 0.028, 0.048, 0), Vector3(s * 0.047, -0.046, 0), Vector3(s * 0.104, -0.239, 0.067), 0.072, IRON)
	_hook(Vector3(0, 0.017, -0.041), Vector3(s * 0.039, -0.039, -0.046), Vector3(s * 0.055, -0.149, -0.055), 0.023, CHIP)


func _claw(s: float) -> void:
	_rod(Vector3.ZERO, Vector3(0, -0.347, 0), 0.042, 0.026, IRON)
	_hook(Vector3(0, -0.173, 0), Vector3(s * 0.032, 0.01, 0.02), Vector3(s * 0.067, 0.13, 0.104), 0.026, CHIP)
	_rod(Vector3(0, -0.022, -0.043), Vector3(0, -0.337, -0.027), 0.016, 0.007, SINEW)
	_plate(Vector3(0, -0.326, 0), Vector3(0, -0.421, -0.02), 0.031, 0.061, 0.034, SOOT)
	for j: int in 4:
		var side := j - 1.5
		var knuckle := Vector3(side * 0.066, -0.557 + absf(side) * 0.039, -0.041)
		_rod(Vector3(side * 0.034, -0.403, -0.021), knuckle, 0.017, 0.012, EDGE)
		_hook(knuckle, knuckle + Vector3(side * 0.021, -0.102, -0.057), knuckle + Vector3(-s * 0.053, -0.144, -0.132), 0.015, BONE)
	_hook(Vector3(-s * 0.033, -0.361, 0), Vector3(-s * 0.107, -0.411, -0.059), Vector3(-s * 0.097, -0.515, -0.115), 0.019, CHIP)


func _pennant(index: int) -> void:
	var length := 1.037 - 0.146 * index
	var fold := Vector3(0.058 - 0.052 * index, -0.382, -0.065)
	var tip := Vector3(-0.109 + 0.061 * index, -length, -0.048 - 0.046 * index)
	_solid(Vector3.ZERO, fold, 0.063, 0.074, 0.042, 0.028, SOOT)
	_solid(fold, tip, 0.074, 0.004, 0.028, 0.003, SOOT if index == 0 else IRON)
	_hook(Vector3(0, -0.045, -0.04), fold + Vector3.FORWARD * 0.029, tip, 0.016, CLOT)
	_hook(fold, fold + Vector3(0.087, -0.165, 0.036), tip + Vector3(0.125, 0.121, 0.024), 0.024, IRON)


func _levitate(t: float, move: float, w: float, h: float) -> void:
	var drift := sin(t * 1.76 + 0.41 * sin(t * 2.35))
	var surge := w * w
	var tic := _tic(t * 0.81) * (1.0 - w)
	_body.position = Vector3(0.029 * sin(1.5 * t), 1.49 + drift * 0.058 + 0.117 * surge, 0.024)
	_body.rotation = Vector3(-0.184 * move + 0.14 * h, sin(t * 1.4) * 0.082, 0.035 * cos(t * 2.35) + h * 0.143)
	_head.rotation = Vector3(-0.152 + 0.051 * drift + 0.14 * move + 0.31 * w + h * 0.19, -0.082 * sin(t * 1.4) + 0.223 * tic, 0.318 * (1.0 - w) - 0.131 * tic)
	_rings[0].rotation = Vector3(-0.17 + 0.09 * drift, 0.17 * sin(t * 1.7), t * 0.108 + surge * 1.72)
	_rings[1].rotation = Vector3(0.27 + 0.28 * w, -0.197 * sin(t * 1.7), -t * 0.203 - surge * 2.67)
	for i: int in 2:
		var s := i * 2.0 - 1.0
		var crook := s * (1.0 - w)
		_arms[i].rotation = Vector3(0.044 + s * drift * 0.071 + w * 0.57, 0, s * (0.169 + crook * 0.115 + 0.039 * drift + w * 0.66))
		_hands[i].rotation = Vector3(0.52 + 0.36 * crook + 0.094 * cos(t * 2.35) + 1.34 * w, -s * 0.168 + 0.174 * tic, -s * (0.39 + 0.46 * w))
	for i: int in _tails.size():
		var angle := TAU * i / _tails.size()
		var flutter := sin(t * (1.63 + 0.14 * i) + angle)
		var flare := 0.039 + 0.105 * flutter + 0.234 * surge
		var trail := -move * (0.39 + 0.076 * flutter)
		_tails[i].basis = Basis(Vector3.RIGHT, trail) * Basis(Vector3.UP, -angle) * Basis(Vector3.RIGHT, flare)
