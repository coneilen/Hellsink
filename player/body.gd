extends Node3D

# Independent bones in pilot space. The trousers are one continuous skin per
# leg, with the cloth over the kneecap shared by the femur and tibia.
const HIP := 0
const THIGH := 1
const SHIN := 2
const BOOT := 3
const CHEST := 7
const FEMUR := 0.445
const TIBIA := 0.430
const ANKLE := 0.085
const STEP := 2.25
const SIDES := 32
const CANVAS := Color("59543d")
const JACKET := Color("423e2d")
const HIDE := Color("442e23")
const WELT := Color("76513a")
const IRON := Color("948065")

var _rig := Skeleton3D.new()
var _surface := SurfaceTool.new()
var _vertices := 0
var _drive := Vector3.ZERO
var _air := 0.0
var _brace := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _floor_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _normals: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _heights: Array[float] = [0.0, 0.0]
var _ankles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _foot_axes: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]


func _ready() -> void:
	_ray.collision_mask = 1
	add_child(_rig)
	_bone("Pelvis", 0.0)
	for side: String in ["Left", "Right"]:
		_bone(side + "Thigh", 0.0)
		_bone(side + "Shin", -FEMUR)
		_bone(side + "Boot", -FEMUR - TIBIA)
	_bone("Chest", 0.0)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_material(_workwear())
	_waist()
	for i in 2:
		_trousers(THIGH + i * 3)
		_boot(BOOT + i * 3)
	_finish_mesh("Workwear", false)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shadow_silhouette()
	_finish_mesh("UpperBodyShadow", true)
	pose(0.0, 0.0, Vector3.ZERO, true, 0.0, 0.0, 0.0)


func _bone(label: String, y: float) -> void:
	var index := _rig.get_bone_count()
	_rig.add_bone(label)
	_rig.set_bone_rest(index, Transform3D(Basis.IDENTITY, Vector3.UP * y))


func _finish_mesh(label: String, shadow_only: bool) -> void:
	_surface.generate_normals()
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = _surface.commit()
	part.skin = _rig.create_skin_from_rest_transforms()
	part.skeleton = NodePath("..")
	if shadow_only:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_rig.add_child(part)
	_surface.clear()
	_vertices = 0


# The last render pose supplies the sample positions. Only touch the direct
# space state here, then evaluate each cached plane at the new foot location.
func _physics_process(_delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in 2:
		var origin := to_global(_targets[i])
		_ray.from = origin + Vector3.UP * 0.35
		_ray.to = origin - Vector3.UP * 0.55
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty() and hit.normal.y > 0.65:
			_floor_points[i] = to_local(hit.position)
			_normals[i] = global_basis.inverse() * hit.normal
		else:
			_floor_points[i] = Vector3.DOWN
			_normals[i] = Vector3.UP


func pose(delta: float, stride: float, motion: Vector3, grounded: bool, dash: float,
		look: float, landing: float) -> void:
	var horizontal := Vector3(motion.x, 0, motion.z)
	_drive = _drive.lerp((horizontal / 8.6).limit_length(), 1.0 - exp(-22.0 * delta))
	_air = lerpf(_air, 0.0 if grounded else 1.0, 1.0 - exp(-19.0 * delta))
	_brace = lerpf(_brace, dash, 1.0 - exp(-32.0 * delta))
	var run := sqrt(_drive.length()) * (1.0 - _air) * (1.0 - _brace)
	var weight := sin(stride) * run
	var down := smoothstep(0.55, 1.50, -look)
	var anticipate := 0.0
	if not grounded and motion.y < -2.0:
		anticipate = smoothstep(-0.55, 0.0, maxf(_floor_points[0].y, _floor_points[1].y))
	var pelvis := Vector3(-0.019 * weight, 0.924, 0.116 + 0.058 * down)
	pelvis.y -= run * (0.062 + 0.015 * cos(2.0 * stride))
	pelvis.y -= landing * 0.94 + _brace * 0.095 + anticipate * 0.036
	pelvis.z -= run * 0.046
	var twist := cos(stride) * run * _drive.z * 0.115
	var hips := Basis(Vector3.UP, twist)
	hips *= Basis(Vector3.BACK, weight * 0.043)
	for i in 2:
		var side := i * 2.0 - 1.0
		_foot(i, side, stride + i * PI, run, anticipate, delta)
		# Lower the pelvis when the downhill leg would otherwise overextend.
		var socket := hips.x * (0.096 * side)
		var span: Vector3 = pelvis + socket - _ankles[i]
		var reach := FEMUR + TIBIA - 0.003
		var height := sqrt(maxf(0.0, reach * reach - span.x * span.x - span.z * span.z))
		pelvis.y = minf(pelvis.y, _ankles[i].y + height - socket.y)
	_pose_bone(HIP, pelvis, hips)
	# Counterturn the shoulders. Anchor the collar to eye height so the upper
	# edge stays behind the view even when the pelvis drops on uneven ground.
	var chest := Vector3(-0.012 * weight, 0.924 - landing - 0.038 * _brace, 0.091)
	_pose_bone(CHEST, chest, Basis(Vector3.UP, -twist * 0.55))
	for i in 2:
		var side := i * 2.0 - 1.0
		_solve(i, side, pelvis + hips.x * (0.096 * side))


func _foot(i: int, side: float, phase: float, run: float, anticipate: float, delta: float) -> void:
	# The pilot advances STEP metres per PI. During stance subtract that exact
	# distance from the strike position. Shorten the inside reach on side steps.
	var direction := _drive.normalized()
	var across := direction.x * side
	var strike := (0.20 + 0.13 * minf(across, 0.0)) * run
	var push := (0.20 - 0.13 * maxf(across, 0.0)) * run
	var travel := fposmod(phase, TAU) * STEP / PI
	var elapsed := maxf(0.0, travel - strike - push)
	var remaining := 2.0 * STEP - travel
	var swing := elapsed / (2.0 * STEP - strike - push)
	var offset := strike - travel
	if elapsed > 0.0:
		offset = lerpf(-push, strike, smoothstep(0.19, 0.91, swing))
		offset -= push * 0.61 * (1.0 - exp(-8.2 * elapsed)) * (1.0 - smoothstep(0.5, 2.6, elapsed))
		offset += strike * 0.47 * (1.0 - exp(-11.0 * remaining)) * (1.0 - smoothstep(0.2, 1.4, remaining))
	var target := Vector3(side * (0.149 + 0.023 * absf(_drive.x)), 0, -0.012 + side * 0.019)
	target += direction * offset
	target.z += side * (_air * 0.11 + _brace * 0.12) + _air * 0.026
	target -= direction * _brace * 0.065
	target.x = side * maxf(side * target.x, 0.092)
	_targets[i] = target
	var normal: Vector3 = _normals[i]
	var floor_point: Vector3 = _floor_points[i]
	var floor_y := normal.dot(floor_point - target) / normal.y
	if floor_point.y < -0.30:
		floor_y = 0.0
	var lift := sin(PI * swing) * run
	var rise := lift * (0.158 + 0.067 * cos(PI * swing))
	rise += _air * (0.134 - side * 0.043) * (1.0 - anticipate * 0.74) + _brace * 0.036
	var roll := -lift * (0.22 + 0.38 * cos(PI * swing)) - _air * 0.24
	var yaw := -side * 0.125 - _drive.x * 0.18
	var up := Vector3.UP.lerp(normal, (1.0 - _air) * (1.0 - lift)).normalized()
	var right := up.cross(Vector3(sin(yaw), 0, cos(yaw))).normalized()
	var axes := Basis(right, up, right.cross(up)) * Basis(Vector3.RIGHT, roll)
	_foot_axes[i] = _foot_axes[i].slerp(axes, 1.0 - exp(-30.0 * delta)) if delta > 0.0 else axes
	# A sample crossing a ledge should not snap the pelvis up or down in one frame.
	var ground := clampf(floor_y, -0.16, 0.19) * (1.0 - _air)
	_heights[i] = move_toward(_heights[i], ground, 3.8 * delta)
	target.y = _heights[i] + rise
	_ankles[i] = target + up * ANKLE


func _solve(i: int, side: float, hip: Vector3) -> void:
	var ankle: Vector3 = _ankles[i]
	var axis := (ankle - hip).normalized()
	var length := hip.distance_to(ankle)
	var along := (FEMUR * FEMUR - TIBIA * TIBIA + length * length) / (2.0 * length)
	var pole := Vector3(side * 0.19 + _drive.x * 0.20, 0, -1)
	var bend := pole.slide(axis).normalized()
	var knee := hip + axis * along + bend * sqrt(maxf(0.0, FEMUR * FEMUR - along * along))
	var right := axis.cross(bend).normalized()
	var upper := (hip - knee).normalized()
	var lower := (knee - ankle).normalized()
	_pose_bone(THIGH + i * 3, hip, Basis(right, upper, right.cross(upper)))
	_pose_bone(SHIN + i * 3, knee, Basis(right, lower, right.cross(lower)))
	_pose_bone(BOOT + i * 3, ankle, _foot_axes[i])


func _pose_bone(index: int, at: Vector3, axes: Basis) -> void:
	_rig.set_bone_pose_position(index, at)
	_rig.set_bone_pose_rotation(index, axes.get_rotation_quaternion())


# Horizontal tailoring patterns, bottom to top. Each row is height, half
# width, half depth and fore/aft centre, in millimetres from the bone.
func _trousers(bone: int) -> void:
	_loft(bone, CANVAS, [
		Vector4(-795, 54, 58, 0), Vector4(-771, 66, 67, 1), Vector4(-750, 75, 74, 4),
		Vector4(-740, 71, 69, 6), Vector4(-716, 81, 82, 8), Vector4(-700, 76, 77, 9),
		Vector4(-644, 82, 89, 12), Vector4(-592, 85, 93, 14), Vector4(-550, 81, 84, 7),
		Vector4(-531, 85, 88, 5), Vector4(-516, 79, 82, 1), Vector4(-480, 83, 89, -4),
		Vector4(-451, 86, 94, -8), Vector4(-427, 87, 95, -7), Vector4(-394, 85, 88, -4),
		Vector4(-368, 87, 91, 0), Vector4(-355, 92, 97, -2), Vector4(-341, 87, 91, 0),
		Vector4(-309, 96, 105, 0), Vector4(-291, 93, 99, 1), Vector4(-246, 99, 109, 0),
		Vector4(-188, 106, 119, 0), Vector4(-148, 109, 122, 2), Vector4(-128, 104, 117, 5),
		Vector4(-106, 111, 126, 8), Vector4(-63, 109, 127, 11), Vector4(-12, 104, 122, 9),
		Vector4(36, 86, 102, 8), Vector4(66, 49, 66, 8), Vector4(75, 12, 18, 8)
	], true)


func _boot(bone: int) -> void:
	_loft(bone, Color("231f1b"), [
		Vector4(-85, 1, 1, -72), Vector4(-85, 65, 141, -72), Vector4(-80, 72, 151, -74),
		Vector4(-61, 74, 154, -75), Vector4(-54, 74, 154, -75)
	], false, 0.68)
	_loft(bone, WELT, [Vector4(-57, 75, 155, -75), Vector4(-51, 76, 156, -75),
		Vector4(-47, 73, 153, -75)], false, 0.68)
	_loft(bone, HIDE, [
		Vector4(-51, 72, 152, -75), Vector4(-34, 73, 150, -75), Vector4(-17, 72, 145, -73),
		Vector4(-5, 69, 136, -66), Vector4(3, 65, 122, -53), Vector4(14, 61, 108, -40),
		Vector4(28, 59, 93, -25), Vector4(47, 58, 81, -13), Vector4(70, 61, 72, -5),
		Vector4(94, 64, 69, 0), Vector4(108, 66, 71, 0), Vector4(116, 65, 70, 0)
	], false, 0.76)
	_loft(bone, Color("30251e"), [Vector4(96, 66, 71, 0), Vector4(101, 69, 74, 0),
		Vector4(117, 69, 74, 0), Vector4(121, 66, 71, 0), Vector4(119, 51, 55, 0)])
	# Crossed laces follow the instep rather than floating on a flat tongue.
	var rows := [Vector2(14, -148), Vector2(28, -118), Vector2(47, -94),
		Vector2(64, -81), Vector2(81, -73), Vector2(96, -69)]
	for side: float in [-1.0, 1.0]:
		for j in rows.size() - 1:
			var a: Vector2 = rows[j]
			var b: Vector2 = rows[j + 1]
			var end := Vector3(side * 29, a.x, a.y + 6)
			var mid := Vector3(0, (a.x + b.x) * 0.5, (a.y + b.y) * 0.5 - 2)
			_cord(bone, end, mid, 2.7, Color("938164"))
			_cord(bone, mid, Vector3(-side * 29, b.x, b.y + 6), 2.7, Color("938164"))
			_cord(bone, end, end + Vector3.FORWARD * 4, 5, IRON)


func _waist() -> void:
	_loft(HIP, CANVAS, [Vector4(-100, 110, 83, 13), Vector4(-65, 166, 118, 10),
		Vector4(-24, 190, 137, 9), Vector4(40, 194, 139, 8), Vector4(89, 178, 126, 3)])
	_loft(HIP, HIDE, [Vector4(39, 196, 141, 6), Vector4(44, 199, 144, 6),
		Vector4(82, 192, 139, 4), Vector4(86, 188, 136, 4)])
	for side: float in [-1.0, 1.0]:
		_cord(HIP, Vector3(37 * side, 44, -139), Vector3(37 * side, 80, -139), 5, IRON)
		var y := 62 + 18 * side
		_cord(HIP, Vector3(-37, y, -139), Vector3(37, y, -139), 5, IRON)
		_cord(HIP, Vector3(99 * side, 34, -119), Vector3(99 * side, 91, -114), 10, CANVAS)
	_cord(HIP, Vector3(-37, 62, -144), Vector3(8, 62, -144), 3, IRON)
	# The jacket recedes behind the eye line. Its upper end is outside even
	# the steepest downward view, while its folded hem overhangs the belt.
	_loft(HIP, JACKET, [Vector4(78, 191, 136, 9), Vector4(84, 203, 149, 8),
		Vector4(97, 204, 150, 8), Vector4(102, 198, 144, 9), Vector4(126, 208, 151, 13),
		Vector4(157, 205, 144, 20), Vector4(188, 190, 132, 32), Vector4(237, 180, 118, 62),
		Vector4(311, 173, 100, 99), Vector4(412, 151, 80, 122), Vector4(501, 130, 47, 132),
		Vector4(605, 92, 31, 136)])


func _shadow_silhouette() -> void:
	_loft(HIP, JACKET, [Vector4(117, 171, 116, 6), Vector4(256, 196, 136, -1),
		Vector4(393, 229, 151, -8), Vector4(494, 246, 144, -11), Vector4(547, 231, 126, -16),
		Vector4(585, 169, 106, -19), Vector4(609, 89, 86, -24), Vector4(671, 72, 76, -24)])
	_loft(HIP, JACKET, [Vector4(634, 51, 70, -66), Vector4(666, 82, 105, -65),
		Vector4(748, 105, 122, -60), Vector4(820, 103, 116, -55), Vector4(866, 79, 87, -51),
		Vector4(886, 44, 51, -49), Vector4(893, 1, 1, -49)])


func _loft(bone: int, tint: Color, rows: Array[Vector4], cloth := false, power := 1.0) -> void:
	for j in rows.size():
		var row := rows[j] * 0.001
		for k in SIDES + 1:
			var angle := (float(k) / SIDES - 0.5) * TAU
			var x := sin(angle)
			var z := -cos(angle)
			var p := Vector3(signf(x) * pow(absf(x), power) * row.y, row.x,
				signf(z) * pow(absf(z), power) * row.z + row.w)
			var dye := tint
			var pattern := Vector2.ZERO
			if cloth:
				var fold := sin(angle * 3.0 + row.x * 23.0) + 0.55 * cos(angle * 5.0 - row.x * 13.0)
				p.y += 0.009 * x * sin(row.x * 17.0) + 0.004 * fold
				p.z += 0.0035 * fold
				p.x *= 1.0 + 0.028 * fold
				dye = tint.darkened(0.06 + 0.058 * fold)
				pattern = Vector2(angle, row.x + FEMUR)
			elif bone == HIP:
				p.y += 0.006 * sin(angle * 3.0 + row.x * 6.0)
				p.z += 0.004 * sin(angle * 7.0 + row.x * 18.0)
				if tint == JACKET:
					pattern = Vector2(angle, 2.0 + row.x)
			elif p.z < -0.155 and tint == HIDE:
				dye = HIDE.lerp(WELT, smoothstep(-0.155, -0.22, p.z) * 0.68)
			_vertex(bone, p, dye, Vector2(angle / TAU, p.y - p.z * 0.5), pattern, cloth)
		if j > 0:
			_join(SIDES)


func _cord(bone: int, a: Vector3, b: Vector3, radius: float, tint: Color) -> void:
	var along := (b - a).normalized()
	var right := along.cross(Vector3.BACK if absf(along.z) < 0.98 else Vector3.UP).normalized()
	var back := right.cross(along)
	for end: Vector3 in [a, b]:
		for k in 7:
			var angle := k * TAU / 6.0
			var p := end + (right * sin(angle) - back * cos(angle)) * radius
			_vertex(bone, p * 0.001, tint, Vector2(p.x, p.y) * 0.001, Vector2.ZERO, false)
	_join(6)


func _vertex(bone: int, p: Vector3, tint: Color, uv: Vector2, pattern: Vector2, cloth: bool) -> void:
	var next := bone + 1 if cloth else bone
	var weight := 1.0 - smoothstep(-0.077, 0.077, pattern.y) if cloth else 0.0
	if bone == HIP:
		next = CHEST
		weight = smoothstep(0.13, 0.54, p.y)
	elif bone == BOOT or bone == BOOT + 3:
		# Bend the shaft with the calf, leaving the sole rigid on the floor.
		next = bone - 1
		weight = smoothstep(0.029, 0.119, p.y)
	_surface.set_bones(PackedInt32Array([bone, next, 0, 0]))
	_surface.set_weights(PackedFloat32Array([1.0 - weight, weight, 0, 0]))
	_surface.set_color(Color(tint, 0.38 if tint == IRON else (0.65 if tint == HIDE else 0.94)))
	_surface.set_uv(uv)
	_surface.set_uv2(pattern)
	_surface.add_vertex(p + _rig.get_bone_rest(bone).origin)
	_vertices += 1


func _join(count: int) -> void:
	var start := _vertices - (count + 1) * 2
	for i in count:
		var a := start + i
		var b := a + count + 1
		_surface.add_index(a)
		_surface.add_index(a + 1)
		_surface.add_index(b + 1)
		_surface.add_index(a)
		_surface.add_index(b + 1)
		_surface.add_index(b)


# UV2 is the unbent trouser pattern. The reinforcement and its stitching stay
# registered to the cloth even at full flexion. All visible parts batch together.
func _workwear() -> ShaderMaterial:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.068
	var grain := noise.get_image(128, 128)
	grain.generate_mipmaps()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
		shader_type spatial;
		uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
		void fragment() {
			float dirt = texture(grime, UV * vec2(2.0, 3.0)).r;
			float grit = texture(grime, UV * vec2(13.0, 21.0)).r;
			vec3 dye = COLOR.rgb * (0.72 + 0.38 * dirt + 0.18 * grit);
			if (UV2.y > 2.0) {
				float placket = abs(UV2.x) * 0.19;
				dye *= 0.59 + 0.41 * smoothstep(0.009, 0.016, placket);
				float zip = 1.0 - smoothstep(0.002, 0.004, placket);
				dye += vec3(0.31, 0.24, 0.16) * zip * (0.72 + 0.28 * sin(UV2.y * 1040.0));
				dye *= 0.76 + 0.24 * smoothstep(0.001, 0.004, abs(UV2.y - 2.098));
			} else if (dot(UV2, UV2) > 0.0) {
				vec2 cut = vec2(abs(UV2.x) * 0.09, UV2.y);
				vec2 q = abs(cut) - vec2(0.064, 0.086);
				float panel = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.025;
				dye *= mix(vec3(0.67, 0.64, 0.61), vec3(1.0), smoothstep(-0.002, 0.001, panel));
				float edge = min(abs(panel + 0.006), abs(cut.x - 0.111));
				float aa = max(fwidth(edge), 0.0005);
				dye *= 0.68 + 0.32 * smoothstep(0.002, 0.005 + aa, edge);
				float stitch = 1.0 - smoothstep(0.0006, 0.0014 + aa, edge);
				dye += vec3(0.21, 0.17, 0.12) * stitch * (0.7 + 0.3 * sin(660.0 * (cut.x + cut.y)));
			}
			ALBEDO = pow(dye, vec3(2.2));
			ROUGHNESS = clamp(COLOR.a + 0.14 * (dirt - 0.5), 0.0, 1.0);
			METALLIC = 1.0 - smoothstep(0.4, 0.55, COLOR.a);
		}
	"""
	mat.set_shader_parameter("grime", ImageTexture.create_from_image(grain))
	return mat
