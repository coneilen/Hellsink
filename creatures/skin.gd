extends Node3D

# Each rigid part is one indexed surface. UV stores furnace intensity and metallicity.
const SOOT := Color("20212a")
const IRON := Color("41434b")
const EDGE := Color("747782")
const OXIDE := Color("81482f")
const BRASS := Color("c38b49")
const GOLD := Color("f6cc7e")
const BONE := Color("e3dbbd")
const CHIP := Color("a5967f")
const EMBER := Color("ff410d")
const FIRE := Color("ff9d36")
const BEVEL := [Vector2(1, 0.64), Vector2(0.74, 1), Vector2(-0.74, 1),
	Vector2(-1, 0.64), Vector2(-1, -0.64), Vector2(-0.74, -1),
	Vector2(0.74, -1), Vector2(1, -0.64)]
const SHADER_SOURCE := """
shader_type spatial;
uniform vec2 response;
void fragment() {
	vec3 paint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		paint = pow(paint, vec3(2.2));
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = paint;
	METALLIC = UV.y;
	ROUGHNESS = mix(0.79, 0.36, UV.y);
	EMISSION = paint * (0.085 + rim * 0.24 + UV.x * (2.5 + response.x * 4.0));
	EMISSION += vec3(1.0, 0.19, 0.035) * response.x * rim * 0.38;
	EMISSION += vec3(1.0, 0.48, 0.29) * response.y * (0.32 + rim + paint.r);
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
			_head = _part(_body, "Visor", Vector3(0, 0.86, -0.277), _visor)
			for s: float in [-1.0, 1.0]:
				_upper.append(_part(self, "Femur", Vector3.ZERO, _femur))
				_lower.append(_part(self, "Shin", Vector3.ZERO, _shin))
				_feet.append(_part(self, "Boot", Vector3.ZERO, _boot))
				var arm := _part(_body, "Socket" + str(s), Vector3(s * 0.315, 0.62, -0.026), _socket.bind(s))
				_arms.append(arm)
				_hands.append(_part(arm, "Tongs" + str(s), Vector3(s * 0.08, -0.385, 0.07), _tongs.bind(s)))
		1:
			_body = _part(self, "Skitter", Vector3.ZERO, _skitter)
			_head = _part(_body, "Prow", Vector3(0, -0.04, -0.265), _prow)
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
	_material.set_shader_parameter(&"response", Vector2(charge + 0.045 * (1.0 + sin(time * 5.7)), hurt))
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


# Bevelled tapered plates or octagonal turned stock. Clockwise fronts, flat normals.
func _solid(a: Vector3, b: Vector3, wa: float, wb: float, da: float, db: float, tint: Color, lathe: bool = false) -> void:
	var frame := _frame(b - a)
	var heat := 0.0
	var metal := 0.65
	if tint == FIRE or tint == EMBER:
		heat = 1.5 if tint == FIRE else 1.0
		metal = 0.0
	elif tint == BONE or tint == CHIP:
		metal = 0.05
	elif tint == SOOT:
		metal = 0.27
	_tool.set_color(tint)
	_tool.set_uv(Vector2(heat, metal))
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


# Hollow: bent boiler frame, exposed dorsal column, split kiln mask.
func _hollow() -> void:
	_solid(Vector3(0, -0.07, 0), Vector3(0, 0.105, 0), 0.142, 0.194, 0.105, 0.143, IRON)
	_rod(Vector3.ZERO, Vector3(0, 0.52, 0.018), 0.094, 0.12, SOOT)
	_solid(Vector3(0, 0.28, 0), Vector3(0, 0.64, -0.037), 0.121, 0.292, 0.105, 0.174, IRON)
	_solid(Vector3(0, 0.61, -0.037), Vector3(0, 0.795, -0.082), 0.294, 0.156, 0.18, 0.138, SOOT)
	_rod(Vector3(0, 0.665, -0.03), Vector3(0, 0.843, -0.258), 0.125, 0.1, EDGE)
	_rod(Vector3(0, 0.256, -0.098), Vector3(0, 0.641, -0.205), 0.028, 0.043, EMBER)
	for i: int in 9:
		var f := i / 8.0
		var p := Vector3(0, 0.095 + 0.733 * f, 0.108 + 0.086 * sin(f * PI) - 0.068 * pow(f, 4))
		_plate(p, p + Vector3(0, 0.071, -0.01), 0.056, 0.08, 0.062, EDGE if i % 3 == 0 else IRON)
		_rod(p + Vector3(0, 0.06, 0), p + Vector3(0, 0.098, -0.005), 0.049, 0.049, EMBER)
	for s: float in [-1.0, 1.0]:
		_rod(Vector3(s * 0.088, 0.077, 0.08), Vector3(s * 0.118, 0.56, 0.129), 0.019, 0.026, OXIDE)
		_rod(Vector3(s * 0.118, 0.56, 0.129), Vector3(s * 0.06, 0.812, 0.023), 0.026, 0.022, OXIDE)
		for j: int in 4:
			var y := 0.288 + j * 0.085
			_plate(Vector3(s * 0.048, y, -0.119 - j * 0.029), Vector3(s * (0.133 + j * 0.043), y + 0.089, -0.083 - j * 0.014), 0.023, 0.048, 0.047, EDGE if j == 3 else IRON)
		_plate(Vector3(s * 0.102, 0.076, -0.035), Vector3(s * 0.101, 0.316, -0.084), 0.042, 0.022, 0.033, OXIDE)


func _visor() -> void:
	_solid(Vector3(0, -0.153, 0), Vector3(0, 0.14, 0), 0.085, 0.159, 0.102, 0.14, SOOT)
	_solid(Vector3(0, 0.056, -0.015), Vector3(0, 0.157, -0.015), 0.163, 0.145, 0.143, 0.134, BONE)
	_solid(Vector3(0, 0.157, -0.015), Vector3(0, 0.211, -0.015), 0.145, 0.083, 0.134, 0.074, CHIP)
	_plate(Vector3(0, -0.176, -0.102), Vector3(0, 0.046, -0.102), 0.055, 0.129, 0.04, SOOT)
	for s: float in [-1.0, 1.0]:
		_plate(Vector3(0.016 * s, 0.003, -0.151), Vector3(0.124 * s, 0.036, -0.151), 0.016, 0.008, 0.01, EMBER)
		_plate(Vector3(0.014 * s, 0.046, -0.153), Vector3(0.14 * s, 0.081, -0.153), 0.021, 0.028, 0.017, BONE)
		_plate(Vector3(0.049 * s, -0.166, -0.137), Vector3(0.094 * s, -0.001, -0.137), 0.022, 0.047, 0.021, BONE)
		_plate(Vector3(0.012 * s, -0.132, -0.147), Vector3(0.024 * s, -0.048, -0.147), 0.004, 0.008, 0.006, EMBER)
		_rod(Vector3(0.126 * s, 0, 0), Vector3(0.174 * s, 0, 0), 0.066, 0.056, OXIDE)
		_rod(Vector3(0.171 * s, 0, 0), Vector3(0.183 * s, 0, 0), 0.03, 0.03, EDGE)


func _femur() -> void:
	_rod(Vector3.ZERO, Vector3.UP, 0.098, 0.061, SOOT)
	_plate(Vector3(0, 0.07, -0.024), Vector3(0, 0.66, -0.024), 0.104, 0.075, 0.075, IRON)
	_rod(Vector3(0, 0.48, 0.066), Vector3(0, 0.99, 0.066), 0.025, 0.021, EDGE)


func _shin() -> void:
	_rod(Vector3(-0.09, 0, 0), Vector3(0.09, 0, 0), 0.109, 0.109, EDGE)
	_rod(Vector3.ZERO, Vector3.UP, 0.066, 0.05, SOOT)
	_plate(Vector3(0, -0.1, -0.058), Vector3(0, 0.73, -0.058), 0.081, 0.048, 0.054, IRON)
	_plate(Vector3(0, 0.12, -0.115), Vector3(0, 0.16, -0.115), 0.054, 0.054, 0.004, OXIDE)


func _boot() -> void:
	_solid(Vector3(0, 0, -0.046), Vector3(0, 0.098, -0.046), 0.09, 0.082, 0.151, 0.122, SOOT)
	_plate(Vector3(0, 0.022, -0.131), Vector3(0, 0.101, -0.131), 0.087, 0.063, 0.074, EDGE)
	_rod(Vector3(0, 0.076, 0), Vector3(0, 0.168, 0), 0.079, 0.062, IRON)


func _socket(s: float) -> void:
	var elbow := Vector3(s * 0.08, -0.385, 0.07)
	_rod(Vector3.ZERO, elbow, 0.096, 0.056, SOOT)
	_rod(Vector3(s * 0.047, 0, -0.073), elbow - Vector3(0, 0, 0.046), 0.031, 0.016, EDGE)
	_solid(Vector3(0.03 * s, -0.127, 0), Vector3(0, 0.088, 0), 0.124, 0.099, 0.146, 0.12, CHIP if s > 0 else IRON)
	_rod(Vector3(0, 0, -0.131), Vector3(0, 0, -0.153), 0.046, 0.038, OXIDE)
	_rod(Vector3(0, 0, -0.154), Vector3(0, 0, -0.161), 0.018, 0.018, EMBER)


func _tongs(s: float) -> void:
	_rod(Vector3(-0.077, 0, 0), Vector3(0.077, 0, 0), 0.083, 0.083, EDGE)
	_solid(Vector3.ZERO, Vector3(0, -0.373, -0.091), 0.098, 0.053, 0.091, 0.058, IRON)
	_rod(Vector3(s * 0.063, -0.06, -0.066), Vector3(s * 0.04, -0.33, -0.133), 0.016, 0.01, OXIDE)
	_plate(Vector3(0, -0.34, -0.091), Vector3(0, -0.445, -0.129), 0.059, 0.08, 0.063, SOOT)
	for i: int in range(-1, 2):
		var tip := Vector3(i * 0.066, -0.574 + 0.028 * absf(i), -0.177)
		_rod(Vector3(i * 0.051, -0.418, -0.127), tip, 0.024, 0.016, EDGE)
		_rod(tip, tip + Vector3(-s * 0.024, -0.052, -0.059), 0.017, 0.002, CHIP)


func _lumber(t: float, move: float, w: float, h: float) -> void:
	var phase := t * 7.7
	var sway := sin(phase) * move
	var breath := sin(t * 2.8)
	_body.position = Vector3(sway * 0.04, 0.847 + 0.012 * breath - 0.047 * move * absf(cos(phase)) - 0.103 * w, 0.04)
	_body.rotation = Vector3(-0.05 * move + 0.13 * w + 0.21 * h, 0.135 * sway - 0.47 * w, -0.052 * sway + 0.12 * h)
	_head.rotation = Vector3(0.039 * breath - 0.22 * w + 0.34 * h, -0.11 * sway + 0.38 * w, 0.083 * sin(t * 1.6) - 0.22 * h)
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
		_arms[i].rotation = Vector3(-s * 0.64 * sway - 0.12 + w * (0.52 - 1.13 * s), 0, s * (0.058 + 0.05 * breath + w * 0.48 + 0.25 * h))
		_hands[i].rotation = Vector3(0.27 + w * 0.83 + 0.105 * sin(phase + 0.7) * move, s * 0.22, -s * 0.125)


# Skitter: sprung tripod gait, overlapping carapace and independently hinged jaws.
func _skitter() -> void:
	_solid(Vector3(0, -0.138, -0.059), Vector3(0, 0.087, 0.015), 0.145, 0.226, 0.188, 0.266, SOOT)
	_solid(Vector3(0, 0.039, 0.07), Vector3(0, 0.371, 0.217), 0.223, 0.164, 0.242, 0.184, IRON)
	_solid(Vector3(0, 0.33, 0.208), Vector3(0, 0.488, 0.286), 0.188, 0.055, 0.167, 0.082, SOOT)
	_rod(Vector3(0, 0.053, -0.192), Vector3(0, 0.421, 0.083), 0.052, 0.027, EMBER)
	for s: float in [-1.0, 1.0]:
		for j: int in 3:
			var p := Vector3(s * (0.212 - 0.018 * j), 0.08 + 0.1 * j, 0.032 + 0.05 * j)
			_plate(p, p + Vector3(-s * 0.021, 0.044, 0.133), 0.026, 0.009, 0.021, EMBER)
			_plate(p + Vector3(0, 0.03, -0.047), p + Vector3(s * 0.025, 0.125, 0.185), 0.047, 0.012, 0.063, EDGE if j == 2 else IRON)
		_solid(Vector3(s * 0.124, 0.057, -0.111), Vector3(s * 0.076, 0.382, 0.098), 0.091, 0.039, 0.111, 0.061, CHIP)
		_plate(Vector3(s * 0.149, 0.226, 0.256), Vector3(s * 0.105, 0.479, 0.354), 0.064, 0.014, 0.081, IRON)
		_rod(Vector3(s * 0.08, -0.078, -0.017), Vector3(s * 0.138, -0.017, -0.247), 0.06, 0.04, OXIDE)


func _prow() -> void:
	_solid(Vector3(0, -0.119, -0.039), Vector3(0, 0.109, 0), 0.09, 0.193, 0.112, 0.151, SOOT)
	_solid(Vector3(0, 0.098, 0.012), Vector3(0, 0.223, 0.084), 0.191, 0.12, 0.152, 0.112, BONE)
	_plate(Vector3(0, -0.087, -0.174), Vector3(0, 0.156, -0.14), 0.01, 0.043, 0.028, CHIP)
	for s: float in [-1.0, 1.0]:
		_plate(Vector3(s * 0.021, 0.076, -0.156), Vector3(s * 0.179, 0.142, -0.112), 0.023, 0.044, 0.035, BONE)
		for j: int in 3:
			var p := Vector3((0.056 + j * 0.049) * s, 0.001 + 0.028 * j, -0.148 + 0.006 * j)
			var radius := 0.033 - j * 0.005
			_rod(p + Vector3.BACK * 0.028, p + Vector3.FORWARD * 0.019, radius * 1.28, radius, OXIDE)
			_rod(p + Vector3.FORWARD * 0.019, p + Vector3.FORWARD * 0.032, radius * 0.87, radius * 0.76, FIRE if j == 0 else EMBER)
		_plate(Vector3(s * 0.123, 0.096, 0.039), Vector3(s * 0.266, 0.229, 0.16), 0.039, 0.003, 0.016, EDGE)


func _fang(s: float) -> void:
	var corner := Vector3(0.039 * s, -0.093, -0.103)
	_rod(Vector3.ZERO, corner, 0.058, 0.043, IRON)
	_solid(corner, Vector3(-s * 0.063, -0.197, -0.165), 0.049, 0.003, 0.043, 0.004, BONE)
	_rod(corner, Vector3(-s * 0.041, -0.077, -0.152), 0.02, 0.002, EMBER)


func _strut() -> void:
	_rod(Vector3.ZERO, Vector3.UP, 0.052, 0.037, SOOT)
	_plate(Vector3(0, 0.045, 0), Vector3(0, 0.64, 0), 0.079, 0.045, 0.072, IRON)
	_rod(Vector3(0, 0.25, -0.059), Vector3(0, 0.96, -0.031), 0.016, 0.014, BRASS)
	_plate(Vector3(0, 0.73, 0), Vector3(0, 1.0, 0), 0.051, 0.071, 0.062, EDGE)


func _stilt() -> void:
	_rod(Vector3(0, 0, -0.082), Vector3(0, 0, 0.082), 0.067, 0.067, SOOT)
	_rod(Vector3(0, 0, -0.081), Vector3(0, 0, -0.093), 0.031, 0.023, EMBER)
	_solid(Vector3(0, 0.018, 0), Vector3(0, 0.86, 0), 0.054, 0.018, 0.054, 0.023, IRON)
	_solid(Vector3(0, 0.083, 0), Vector3(0, 0.47, 0), 0.076, 0.042, 0.06, 0.037, EDGE)
	_rod(Vector3(0, 0.71, 0), Vector3.UP, 0.032, 0.003, SOOT)
	_rod(Vector3(0, 0.71, 0), Vector3(0, 0.766, 0), 0.035, 0.032, OXIDE)


func _scuttle(t: float, move: float, w: float, h: float) -> void:
	var phase := t * 15.5
	var bob := sin(phase * 2.0) * move
	var sway := sin(phase) * move
	_body.position = Vector3(0.022 * sway, 0.573 + 0.017 * sin(t * 4.3) + bob * 0.023 - 0.131 * w + h * 0.07, 0.027 + 0.108 * w)
	_body.rotation = Vector3(-0.084 * move + 0.29 * w + 0.22 * h, 0.083 * sway, 0.064 * sway - 0.29 * h)
	_head.rotation = Vector3(0.054 * sin(t * 6.0) + 0.041 * bob + 0.25 * w, -0.049 * sway, 0.067 * sin(t * 3.2))
	for i: int in 6:
		var s := -1.0 if i < 3 else 1.0
		var row := float(i % 3 - 1)
		var gait := 1.0 if i % 2 == 0 else -1.0
		var lift := maxf(0.0, gait * cos(phase)) * move
		var pivot := _body.transform * Vector3(s * 0.142, -0.03, row * 0.167)
		var knee := Vector3(s * (0.492 - absf(row) * 0.098 + 0.061 * w), 0.84 + 0.069 * row, row * 0.322)
		knee += Vector3(0.017 * sway, 0.079 * lift - 0.098 * w + 0.012 * bob, -0.078 * sway * gait)
		var toe := Vector3(s * (0.578 - absf(row) * 0.152 + 0.058 * w), 0.172 * lift, row * 0.415 - 0.154 * sway * gait)
		_link(_upper[i], pivot, knee)
		_link(_lower[i], knee, toe)
	for i: int in 2:
		var s := i * 2.0 - 1.0
		_hands[i].rotation = Vector3(-0.17 * w, -s * (0.045 + 0.67 * w), s * (0.11 + 0.068 * sin(9.0 * t) + 0.38 * w))


# Cantor: hanging iron vestments, a hot bell chamber and two fractured orrery rings.
func _cantor() -> void:
	_rod(Vector3(0, -0.58, 0), Vector3(0, 0.39, 0), 0.071, 0.055, EMBER)
	_solid(Vector3(0, -0.266, 0), Vector3(0, 0.171, 0), 0.084, 0.235, 0.098, 0.137, SOOT)
	_solid(Vector3(0, -0.445, 0), Vector3(0, -0.206, 0), 0.182, 0.088, 0.151, 0.085, IRON)
	for j: int in 5:
		var y := -0.444 + j * 0.053
		var r := 0.178 - j * 0.021
		_rod(Vector3(0, y, 0), Vector3(0, y + 0.023, 0), r, r + 0.008, BRASS if j % 2 == 0 else EDGE)
	_rod(Vector3(0, 0.137, 0), Vector3(0, 0.349, -0.081), 0.097, 0.053, IRON)
	_rod(Vector3(0, -0.012, -0.102), Vector3(0, -0.012, -0.173), 0.113, 0.099, BRASS)
	_rod(Vector3(0, -0.012, -0.172), Vector3(0, -0.012, -0.192), 0.085, 0.081, SOOT)
	_rod(Vector3(0, -0.012, -0.191), Vector3(0, -0.012, -0.214), 0.064, 0.053, EMBER)
	_plate(Vector3(0, -0.082, -0.216), Vector3(0, 0.058, -0.216), 0.008, 0.014, 0.005, FIRE)
	for s: float in [-1.0, 1.0]:
		_plate(Vector3(s * 0.046, -0.218, -0.063), Vector3(s * 0.202, 0.158, -0.081), 0.028, 0.061, 0.061, IRON)
		_plate(Vector3(s * 0.036, -0.221, -0.117), Vector3(s * 0.21, 0.183, -0.135), 0.008, 0.017, 0.012, BRASS)
		_plate(Vector3(s * 0.08, 0.087, -0.04), Vector3(s * 0.263, 0.246, 0.024), 0.061, 0.031, 0.102, EDGE)
		_rod(Vector3(s * 0.072, 0.081, 0.079), Vector3(s * 0.159, 0.362, 0.124), 0.038, 0.009, BRASS)


func _reliquary() -> void:
	_solid(Vector3(0, -0.202, 0), Vector3(0, 0.141, 0), 0.046, 0.132, 0.081, 0.119, SOOT)
	_solid(Vector3(0, 0.139, 0), Vector3(0, 0.254, 0), 0.132, 0.066, 0.12, 0.067, BRASS)
	_plate(Vector3(0, -0.168, -0.113), Vector3(0, 0.149, -0.113), 0.009, 0.018, 0.017, EMBER)
	_plate(Vector3(0, -0.013, -0.136), Vector3(0, 0.083, -0.136), 0.005, 0.008, 0.01, FIRE)
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(s * 0.024, -0.219, -0.115), Vector3(s * 0.079, 0.128, -0.115), 0.016, 0.061, 0.026, 0.053, BONE)
		_plate(Vector3(s * 0.078, 0.128, -0.107), Vector3(s * 0.041, 0.232, -0.08), 0.062, 0.031, 0.053, CHIP)
		_plate(Vector3(s * 0.119, 0.055, -0.043), Vector3(s * 0.196, 0.296, 0.017), 0.032, 0.004, 0.021, BRASS)
		_rod(Vector3(s * 0.118, 0.033, -0.041), Vector3(s * 0.136, -0.147, -0.067), 0.012, 0.005, GOLD)


func _halo(index: int) -> void:
	var r := 0.479 if index == 0 else 0.364
	var width := 0.022 if index == 0 else 0.013
	var count := 40 if index == 0 else 32
	var step := TAU / count
	for i: int in count:
		if i % 10 == 0 or i == 1 or i == 21:
			continue
		var a := Vector3(cos(i * step), sin(i * step), 0)
		var b := Vector3(cos((i + 1) * step), sin((i + 1) * step), 0)
		_plate(a * r, b * r, width, width, 0.016, GOLD if i % 10 == 9 else BRASS)
		if i % 5 == 3:
			_plate(a * (r - 0.047), a * (r + 0.052), 0.02, 0.005, 0.023, OXIDE)
			_rod(a * r + Vector3.FORWARD * 0.019, a * r + Vector3.FORWARD * 0.034, 0.012, 0.01, FIRE)
		elif i % 5 == 4:
			_plate(a * r + Vector3.FORWARD * 0.017, b * r + Vector3.FORWARD * 0.017, 0.005, 0.005, 0.002, EMBER)


func _sleeve(s: float) -> void:
	var joint := Vector3(s * 0.087, -0.43, 0.05)
	_rod(Vector3.ZERO, joint, 0.065, 0.04, SOOT)
	_rod(Vector3(s * 0.047, 0, -0.037), joint - Vector3(0, 0, 0.039), 0.019, 0.013, BRASS)
	_solid(Vector3(s * 0.038, -0.162, 0), Vector3(0, 0.071, 0), 0.099, 0.062, 0.093, 0.084, IRON)
	_plate(Vector3(s * 0.04, -0.17, 0), Vector3(s * 0.036, -0.136, 0), 0.103, 0.101, 0.096, BRASS)
	_plate(Vector3(s * 0.025, -0.102, -0.085), Vector3(0, 0.065, -0.085), 0.009, 0.024, 0.012, BONE)


func _claw(s: float) -> void:
	_rod(Vector3(-0.057, 0, 0), Vector3(0.057, 0, 0), 0.055, 0.055, BRASS)
	_solid(Vector3.ZERO, Vector3(0, -0.345, 0), 0.055, 0.035, 0.061, 0.037, EDGE)
	_plate(Vector3(0, -0.062, -0.057), Vector3(0, -0.28, -0.04), 0.009, 0.004, 0.006, EMBER)
	_plate(Vector3(0, -0.316, 0), Vector3(0, -0.429, -0.02), 0.047, 0.071, 0.048, IRON)
	_rod(Vector3(0, -0.38, -0.056), Vector3(0, -0.38, -0.073), 0.038, 0.03, EMBER)
	for j: int in range(-1, 2):
		var knuckle := Vector3(j * 0.074, -0.515 + absf(j) * 0.022, -0.062)
		_rod(Vector3(j * 0.046, -0.418, -0.021), knuckle, 0.018, 0.013, BRASS)
		_rod(knuckle, knuckle + Vector3(-s * 0.029, -0.086, -0.034), 0.013, 0.002, GOLD)


func _pennant(index: int) -> void:
	var length := 1.037 - 0.146 * index
	var fold := Vector3(0, -0.42, -0.074)
	var tip := Vector3(0, -length, -0.048 - 0.046 * index)
	_plate(Vector3.ZERO, fold, 0.049, 0.091, 0.046, IRON)
	_solid(fold, tip, 0.091, 0.009, 0.046, 0.012, SOOT if index == 0 else IRON)
	_plate(Vector3(0, -0.103, -0.067), fold + Vector3.FORWARD * 0.046, 0.007, 0.013, 0.006, BRASS)
	_plate(fold + Vector3.FORWARD * 0.046, tip + Vector3.FORWARD * 0.012, 0.013, 0.002, 0.006, OXIDE)
	_plate(fold, fold + Vector3.DOWN * 0.023, 0.094, 0.092, 0.052, BRASS)


func _levitate(t: float, move: float, w: float, h: float) -> void:
	var drift := sin(t * 2.35)
	var surge := w * w
	_body.position = Vector3(0.029 * sin(1.5 * t), 1.49 + drift * 0.058 + 0.117 * surge, 0.024)
	_body.rotation = Vector3(-0.184 * move + 0.14 * h, sin(t * 1.4) * 0.082, 0.035 * cos(t * 2.35) + h * 0.143)
	_head.rotation = Vector3(-0.077 + 0.083 * drift + 0.13 * move + 0.26 * w + h * 0.19, -0.056 * sin(t * 1.4), -0.1 + sin(t * 1.95) * 0.067)
	_rings[0].rotation = Vector3(-0.17 + 0.09 * drift, 0.17 * sin(t * 1.7), t * 0.28 + surge * 1.72)
	_rings[1].rotation = Vector3(0.27 + 0.28 * w, -0.197 * sin(t * 1.7), -t * 0.52 - surge * 2.67)
	for i: int in 2:
		var s := i * 2.0 - 1.0
		_arms[i].rotation = Vector3(0.136 + s * drift * 0.071 + w * 0.57, 0, s * (0.092 + 0.046 * drift + w * 0.714))
		_hands[i].rotation = Vector3(0.45 + 0.089 * cos(t * 2.35) + 1.41 * w, -s * 0.168, -s * (0.26 + 0.58 * w))
	for i: int in _tails.size():
		var angle := TAU * i / _tails.size()
		var flutter := sin(t * 2.9 + angle)
		var flare := 0.039 + 0.075 * flutter + 0.234 * surge
		var trail := -move * (0.39 + 0.076 * flutter)
		_tails[i].basis = Basis(Vector3.RIGHT, trail) * Basis(Vector3.UP, -angle) * Basis(Vector3.RIGHT, flare)
