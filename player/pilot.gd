extends CharacterBody3D

signal sound(id: String)

var camera: Camera3D
var sensitivity: float = 0.002
var dash_ready: float = 1.0

const SPEED := 8.6
const DASH_TIME := 0.15
const DASH_COOLDOWN := 0.88
const EYE_HEIGHT := 1.65
const VIEW_SCALE := 0.32
const IRON := Color("2c2928")
const STEEL := Color("736c5c")
const RUBBER := Color("171a20")
const COPPER := Color("b45a31")
const ENAMEL := Color("854226")
const FIRE := Color("f34510")

var _pad: int = -1
var _capture_frame := 0
var _jump_buffer: float = 0.0
var _coyote: float = 0.0
var _dash_queued: bool = false
var _dash_left: float = 0.0
var _dash_dir := Vector3.ZERO
var _stride: float = 0.0
var _bob: float = 0.0
var _land: float = 0.0
var _sway := Vector2.ZERO
var _time: float = 0.0
var _flash: float = 0.0
var _kick: float = 0.0

var _wrist: Node3D
var _knuckles: Array[Node3D] = []
var _joints: Array[Node3D] = []
var _tips: Array[Node3D] = []
var _core: MeshInstance3D
var _orbit: Node3D
var _light: OmniLight3D
var _spill := OmniLight3D.new()
var _beam := SpotLight3D.new()
var _arcs := ImmediateMesh.new()
var _arc_tick: int = -1
var _metal := StandardMaterial3D.new()
var _glow := StandardMaterial3D.new()
var _solid := SurfaceTool.new()
var _wire := SurfaceTool.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rotation = Vector3.ZERO
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.24
	floor_constant_speed = true
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.85
	collider.shape = capsule
	collider.position.y = capsule.height * 0.5
	add_child(collider)
	camera = Camera3D.new()
	camera.name = "Eyes"
	camera.position.y = EYE_HEIGHT
	camera.fov = 76.0
	camera.near = 0.025
	add_child(camera)
	camera.make_current()
	_select_pad()
	Input.joy_connection_changed.connect(_select_pad)
	_build_gauntlet()
	_build_lamp()
	_animate_hand(0.0, 0.0)


func _select_pad(_device: int = -1, _connected: bool = false) -> void:
	var devices: Array[int] = Input.get_connected_joypads()
	_pad = devices[0] if not devices.is_empty() else -1


func trigger_down(axis: JoyAxis) -> bool:
	return _pad >= 0 and Input.get_joy_axis(_pad, axis) > 0.4


func map_held() -> bool:
	return _pad >= 0 and Input.is_joy_button_pressed(_pad, JOY_BUTTON_BACK)


func pulse_origin() -> Vector3:
	return _core.global_position


func _stick(x_axis: JoyAxis, y_axis: JoyAxis, deadzone: float) -> Vector2:
	if _pad < 0:
		return Vector2.ZERO
	var raw := Vector2(Input.get_joy_axis(_pad, x_axis), Input.get_joy_axis(_pad, y_axis))
	var strength: float = clampf((raw.length() - deadzone) / (1.0 - deadzone), 0.0, 1.0)
	return raw.normalized() * strength


func _look(delta_angle: Vector2) -> void:
	rotation.y -= delta_angle.x
	camera.rotation.x = clampf(camera.rotation.x - delta_angle.y, -1.54, 1.54)
	_sway = (_sway + delta_angle * 0.16).limit_length(0.032)


func capture_pointer() -> void:
	# Ignore the synthetic motion macOS sends when the cursor is recentered.
	_capture_frame = Engine.get_process_frames()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Engine.get_process_frames() > _capture_frame + 1:
			_look(event.screen_relative * sensitivity)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE:
			_jump_buffer = 0.12
		elif event.physical_keycode == KEY_SHIFT:
			_dash_queued = true
	elif event is InputEventJoypadButton and event.device == _pad and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			_jump_buffer = 0.12
		elif event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_dash_queued = true


func _physics_process(delta: float) -> void:
	var axes := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	)
	axes = (axes + _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, 0.17)).limit_length()
	var wish: Vector3 = basis * Vector3(axes.x, 0.0, axes.y)
	var grounded: bool = is_on_floor()
	_coyote = 0.105 if grounded else maxf(0.0, _coyote - delta)
	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = 7.45
		_coyote = 0.0
		_jump_buffer = 0.0
	elif not grounded:
		velocity.y = maxf(-45.0, velocity.y - 23.0 * delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)

	dash_ready = minf(1.0, dash_ready + delta / DASH_COOLDOWN)
	if _dash_queued and dash_ready >= 1.0:
		_dash_dir = wish.normalized() if axes.length() > 0.1 else -basis.z
		_dash_left = DASH_TIME
		dash_ready = 0.0
		velocity.y = maxf(0.0, velocity.y)
		sound.emit("dash")
	_dash_queued = false
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if _dash_left > 0.0:
		horizontal = _dash_dir * (14.0 + 12.0 * _dash_left / DASH_TIME)
		_dash_left = maxf(0.0, _dash_left - delta)
	else:
		var accel: float = 88.0 if grounded else 30.0
		horizontal = horizontal.move_toward(wish * SPEED, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	var fall_speed: float = -velocity.y
	move_and_slide()
	if is_on_floor() and not grounded and fall_speed > 3.0:
		_land = minf(fall_speed * 0.009, 0.135)
		_stride = 0.0
		sound.emit("step")
	elif is_on_floor() and _dash_left <= 0.0:
		var travel: Vector3 = get_position_delta()
		var last_step: int = floori(_stride / PI)
		_stride += Vector2(travel.x, travel.z).length() * PI / 2.25
		if floori(_stride / PI) != last_step:
			sound.emit("step")


func _process(delta: float) -> void:
	var stick: Vector2 = _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, 0.13)
	if not stick.is_zero_approx():
		_look(stick * Vector2(4.2, 3.25) * (0.32 + 0.68 * stick.length()) * delta)
	var local_speed: Vector3 = basis.inverse() * velocity
	var run: float = minf(1.0, Vector2(local_speed.x, local_speed.z).length() / SPEED)
	var dash: float = _dash_left / DASH_TIME
	var follow: float = 1.0 - exp(-14.0 * delta)
	_bob = lerpf(_bob, run if is_on_floor() and dash <= 0.0 else 0.0, follow)
	var side: float = sin(_stride) * _bob
	var lift: float = sin(_stride * 2.0) * _bob
	camera.position = Vector3(side * 0.018, EYE_HEIGHT + lift * 0.023 - _land, 0.0)
	camera.rotation.z = lerpf(camera.rotation.z, -local_speed.x * 0.0034 - side * 0.004, follow)
	camera.fov = lerpf(camera.fov, 76.0 + dash * 10.0, follow)
	_time += delta
	_animate_hand(side, lift)
	_land *= exp(-13.0 * delta)
	_sway *= exp(-13.0 * delta)
	_kick *= exp(-12.0 * delta)
	_flash *= exp(-8.5 * delta)


func pulse(strong: bool) -> void:
	_flash = 1.0 if strong else maxf(_flash, 0.48)
	_kick = 1.0 if strong else maxf(_kick, 0.44)


func _build_lamp() -> void:
	# A weak, tight inspection lamp reveals the surface directly in front of you.
	# Its origin is ahead of the wrist so the casing doesn't catch the beam.
	_beam.position = Vector3(-0.07, 0.02, -0.26)
	_beam.light_color = Color("d3cfac")
	_beam.light_energy = 2.05
	_beam.spot_angle = 25.0
	_beam.spot_angle_attenuation = 1.9
	_beam.spot_range = 10.6
	_beam.spot_attenuation = 0.58
	_beam.light_volumetric_fog_energy = 0.075
	_beam.shadow_enabled = true
	_beam.shadow_bias = 0.025
	camera.add_child(_beam)
	_spill.position = Vector3(0.16, -0.07, -0.33)
	_spill.light_color = Color("ff6031")
	_spill.omni_range = 5.5
	_spill.light_volumetric_fog_energy = 0.25
	camera.add_child(_spill)


# Keep the entire hand inside the collision radius, including the fingertips.
func _animate_hand(side: float, lift: float) -> void:
	var dash: float = _dash_left / DASH_TIME
	var breath: float = sin(_time * 2.4)
	var offset := Vector3(-side * 0.016 - _sway.x, -lift * 0.012 + _sway.y, 0.0)
	offset.y += breath * 0.005 - _land * 0.38 - clampf(velocity.y * 0.002, -0.02, 0.02)
	offset += Vector3(0.018, -0.056, 0.048) * dash + Vector3(0.013, 0.012, 0.074) * _kick
	_wrist.position = (Vector3(0.342, -0.231, -0.53) + offset) * VIEW_SCALE
	_wrist.rotation = Vector3(0.205 + _kick * 0.21 - dash * 0.24, 0.47 + side * 0.026, 0.91 + breath * 0.028 - _kick * 0.17)
	for i in _knuckles.size():
		var flex: float = sin(_time * 3.1 + i * 1.17) * 0.055 - _flash * 0.38 + dash * 0.24
		_knuckles[i].rotation.x = (0.87 if i == 4 else 0.15) + flex
		_joints[i].rotation.x = (0.37 if i == 4 else 0.48) + flex * 0.8
	var flicker: float = sin(_time * 7.2) * 0.06 + sin(_time * 23.0) * 0.025
	_core.position = Vector3(0.0, 0.137 + breath * 0.006, -0.124 - _flash * 0.056)
	_core.scale = Vector3.ONE * (1.0 + flicker + _flash * 0.85)
	_orbit.rotation = Vector3(_time * 1.8, _time * 2.1, -_time * 1.2)
	_light.position = _core.position
	_light.light_energy = 0.18 + flicker * 0.5 + _flash * 1.8
	_glow.emission_energy_multiplier = 0.73 + flicker * 1.3 + _flash * 3.2
	_beam.rotation = Vector3(-0.09 + lift * 0.018, 0.022 + side * 0.013, 0.0)
	_spill.light_energy = 4.8 * _flash * _flash
	var tick: int = floori(_time * 36.0)
	if tick != _arc_tick:
		_arc_tick = tick
		_draw_arcs()


func _draw_arcs() -> void:
	_arcs.clear_surfaces()
	_arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _glow)
	for i in _tips.size():
		if _flash < 0.2 and (i + (_arc_tick >> 2)) % 3 != 0:
			continue
		var origin: Vector3 = _wrist.to_local(_tips[i].global_position)
		var prev: Vector3 = origin
		var width := Vector3(0.00085 + _flash * 0.001, 0.0, 0.0)
		for j in range(1, 8):
			var next: Vector3 = origin.lerp(_core.position, j / 7.0)
			var phase: float = _arc_tick * 7.1 + i * 31.0 + j * 13.7
			next += Vector3(sin(phase), cos(phase * 1.7), sin(phase * 3.7)) * 0.007
			_arcs.surface_add_vertex(prev - width)
			_arcs.surface_add_vertex(prev + width)
			_arcs.surface_add_vertex(next + width)
			_arcs.surface_add_vertex(prev - width)
			_arcs.surface_add_vertex(next + width)
			_arcs.surface_add_vertex(next - width)
			prev = next
	_arcs.surface_end()


func _build_gauntlet() -> void:
	_metal.vertex_color_use_as_albedo = true
	_metal.vertex_color_is_srgb = true
	_metal.metallic = 0.42
	_metal.roughness = 0.46
	_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glow.albedo_color = Color.BLACK
	_glow.metallic_specular = 0.0
	_glow.emission_enabled = true
	_glow.emission = FIRE
	_wrist = Node3D.new()
	_wrist.name = "InductionGauntlet"
	_wrist.scale = Vector3.ONE * VIEW_SCALE
	camera.add_child(_wrist)
	_begin_part()
	_build_cuff()
	_build_palm()
	_finish_part(_wrist)
	for i in 5:
		_build_digit(i)

	var sphere := SphereMesh.new()
	sphere.radius = 0.021
	sphere.height = 0.042
	var heart := StandardMaterial3D.new()
	heart.albedo_color = Color.BLACK
	heart.metallic_specular = 0.0
	heart.emission_enabled = true
	heart.emission = Color("ff7023")
	heart.emission_energy_multiplier = 1.7
	sphere.material = heart
	_core = _instance(_wrist, sphere)
	_orbit = Node3D.new()
	_core.add_child(_orbit)
	_begin_part()
	for ring in 2:
		var axis := Basis(Vector3.RIGHT, ring * 1.45)
		for i in 24:
			if i % 12 >= 9:
				continue
			var a: float = TAU * i / 24.0
			var b: float = TAU * (i + 1) / 24.0
			var radius: float = 0.032 + ring * 0.009
			_rod(axis * Vector3(cos(a), sin(a), 0) * radius, axis * Vector3(cos(b), sin(b), 0) * radius, 0.0012, FIRE)
	_finish_part(_orbit, true)
	_light = OmniLight3D.new()
	_light.light_color = Color("ff772e")
	_light.omni_range = 0.14
	_light.omni_attenuation = 0.7
	_wrist.add_child(_light)
	_instance(_wrist, _arcs)


func _build_cuff() -> void:
	_disc(Vector3(0, 0, 0.132), 0.084, 0.31, RUBBER)
	for z: float in [-0.012, 0.013, 0.119, 0.143, 0.232]:
		_disc(Vector3(0, 0, z), 0.104, 0.019, IRON)
		_disc(Vector3(0, 0, z - 0.008), 0.105, 0.003, STEEL)
	for i in 7:
		var z: float = 0.031 + i * 0.012
		_disc(Vector3(0, 0, z), 0.095, 0.009, COPPER)
		_disc(Vector3(0, 0, z + 0.005), 0.092, 0.003, FIRE)
	# Insulated rails bridge the winding. The wider rear shell has inset cooling slots.
	for i in 8:
		var around := Basis(Vector3.BACK, (i + 0.5) * TAU / 8.0)
		_block(around * Vector3(0, 0.099, 0.065), Vector3(0.023, 0.017, 0.125), IRON, around)
		_block(around * Vector3(0, 0.108, 0.065), Vector3(0.011, 0.004, 0.077), STEEL, around)
		for z: float in [0.014, 0.116]:
			_disc(around * Vector3(0, 0.11, z), 0.006, 0.005, COPPER, around * Basis(Vector3.RIGHT, PI / 2), 6)
		_block(around * Vector3(0, 0.09, 0.22), Vector3(0.071, 0.028, 0.14), ENAMEL if i % 3 == 0 else IRON, around)
		for j in 4:
			_block(around * Vector3(0, 0.104, 0.172 + j * 0.014), Vector3(0.045, 0.004, 0.007), RUBBER, around)
	for sign_x: float in [-1.0, 1.0]:
		var a := Vector3(0.064 * sign_x, 0.065, -0.08)
		var b := Vector3(0.071 * sign_x, 0.088, -0.021)
		var c := Vector3(0.063 * sign_x, 0.097, 0.064)
		_rod(a, b, 0.008, COPPER)
		_rod(b, c, 0.008, COPPER)
		_rod(c, Vector3(0.06 * sign_x, 0.081, 0.141), 0.008, COPPER)


func _build_palm() -> void:
	_block(Vector3(0, 0, -0.072), Vector3(0.162, 0.069, 0.139), RUBBER)
	_block(Vector3(0, -0.024, -0.079), Vector3(0.173, 0.046, 0.113), IRON)
	var up := Basis(Vector3.RIGHT, PI / 2)
	var hub := Vector3(0, 0.037, -0.081)
	_disc(hub, 0.059, 0.015, STEEL, up, 12)
	_disc(hub + Vector3.UP * 0.009, 0.052, 0.013, IRON, up, 12)
	_disc(hub + Vector3.UP * 0.016, 0.041, 0.006, FIRE, up)
	_disc(hub + Vector3.UP * 0.019, 0.034, 0.007, COPPER, up)
	_disc(hub + Vector3.UP * 0.023, 0.025, 0.006, RUBBER, up)
	_disc(hub + Vector3.UP * 0.027, 0.018, 0.005, FIRE, up, 8)
	for i in 8:
		var radial := Basis(Vector3.UP, i * PI / 4.0)
		_block(hub + radial * Vector3(0, 0.02, 0.046), Vector3(0.013, 0.01, 0.024), IRON, radial)
		_disc(hub + radial * Vector3(0, 0.026, 0.05), 0.004, 0.003, STEEL, up, 6)


func _build_digit(i: int) -> void:
	var thumb: bool = i == 4
	var lengths: Array[float] = [0.115, 0.144, 0.158, 0.144, 0.137]
	var length: float = lengths[i]
	var width: float = 0.044 if thumb else 0.036
	var root := Node3D.new()
	_wrist.add_child(root)
	_knuckles.append(root)
	root.position = Vector3((i - 1.5) * 0.041, 0.0, -0.132)
	root.rotation.y = (1.5 - i) * 0.145
	if thumb:
		root.position = Vector3(0.072, 0.011, -0.048)
		root.rotation.y = -0.64
	var joint := Node3D.new()
	root.add_child(joint)
	_joints.append(joint)
	joint.position.z = -length * 0.44
	_begin_part()
	_phalanx(Vector3.ZERO, Basis.IDENTITY, length * 0.44, width, true)
	_finish_part(root)
	_begin_part()
	_phalanx(Vector3.ZERO, Basis.IDENTITY, length * 0.31, width * 0.94, false)
	var bend := Basis(Vector3.RIGHT, 0.44) * Basis(Vector3.UP, 0.72 if thumb else 0.0)
	var end := Vector3.FORWARD * length * 0.31
	_phalanx(end, bend, length * 0.25, width * 0.83, false)
	var tip := Node3D.new()
	joint.add_child(tip)
	_tips.append(tip)
	tip.position = end + bend * Vector3(0, width * 0.35, -length * 0.24)
	_block(tip.position, Vector3(width * 0.57, 0.006, 0.01), FIRE, bend)
	_finish_part(joint)


func _phalanx(at: Vector3, axis: Basis, length: float, width: float, base: bool) -> void:
	var middle: Vector3 = at + axis * Vector3(0, 0, -length * 0.52)
	var hinge: Basis = axis * Basis(Vector3.UP, PI / 2)
	_disc(at, width * 0.42, width * 1.04, RUBBER, hinge, 10)
	_disc(at, width * 0.26, width * 1.09, COPPER, hinge, 8)
	_block(middle, Vector3(width, width * 0.8, length * 0.9), IRON, axis)
	_block(middle + axis.y * width * 0.39, Vector3(width * 0.88, 0.008, length * 0.66), ENAMEL if base else STEEL, axis)
	_block(middle + axis.y * (width * 0.39 + 0.004), Vector3(width * 0.59, 0.003, length * 0.35), RUBBER, axis)
	_block(middle + axis.y * (width * 0.39 + 0.006), Vector3(width * 0.42, 0.002, 0.004), FIRE, axis)


# Batch each rigid part into a painted metal surface and a shared luminous surface.
func _begin_part() -> void:
	_solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	_solid.set_material(_metal)
	_wire.begin(Mesh.PRIMITIVE_TRIANGLES)
	_wire.set_material(_glow)


func _finish_part(parent: Node3D, wire_only: bool = false) -> void:
	var mesh := ArrayMesh.new()
	if not wire_only:
		_solid.commit(mesh)
	_wire.commit(mesh)
	_instance(parent, mesh)


func _instance(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _rod(a: Vector3, b: Vector3, radius: float, tint: Color) -> void:
	var direction: Vector3 = (b - a).normalized()
	var up: Vector3 = Vector3.RIGHT if absf(direction.y) > 0.98 else Vector3.UP
	_disc((a + b) * 0.5, radius, a.distance_to(b), tint, Basis.looking_at(direction, up), 8)


func _disc(at: Vector3, radius: float, depth: float, tint: Color, axis: Basis = Basis.IDENTITY, sides: int = 24) -> void:
	var outline := PackedVector2Array()
	for i in sides:
		outline.append(Vector2.from_angle(TAU * i / sides) * radius)
	_extrude(at, axis, outline, depth, tint)


func _block(at: Vector3, size: Vector3, tint: Color, axis: Basis = Basis.IDENTITY) -> void:
	var x: float = size.x * 0.5
	var y: float = size.y * 0.5
	var cut: float = minf(x, y) * 0.44
	var outline := PackedVector2Array([
		Vector2(x, y - cut), Vector2(x - cut, y), Vector2(-x + cut, y), Vector2(-x, y - cut),
		Vector2(-x, -y + cut), Vector2(-x + cut, -y), Vector2(x - cut, -y), Vector2(x, -y + cut)
	])
	_extrude(at, axis, outline, size.z, tint)


func _extrude(at: Vector3, axis: Basis, outline: PackedVector2Array, depth: float, tint: Color) -> void:
	var surface: SurfaceTool = _wire if tint == FIRE else _solid
	surface.set_color(tint)
	var half_depth: Vector3 = axis.z * depth * 0.5
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		var p: Vector3 = axis.x * a.x + axis.y * a.y
		var q: Vector3 = axis.x * b.x + axis.y * b.y
		var front: Vector3 = at + half_depth
		var back: Vector3 = at - half_depth
		surface.set_normal(axis.z)
		_triangle(surface, front, front + q, front + p)
		surface.set_normal(-axis.z)
		_triangle(surface, back, back + p, back + q)
		surface.set_normal((q - p).cross(axis.z).normalized())
		_triangle(surface, back + p, front + p, front + q)
		_triangle(surface, back + p, front + q, back + q)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
