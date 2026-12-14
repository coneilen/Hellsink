extends CharacterBody3D

signal sound(id: String)

var camera: Camera3D
var sensitivity: float = 0.002
var dash_ready: float = 1.0
var dread := 0.0

const SPEED := 8.6
const WALK_SPEED := 2.45
const DASH_TIME := 0.15
const DASH_COOLDOWN := 0.88
const EYE_HEIGHT := 1.65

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
var _flash := 0.0
var _impact := 0.0
var _shock_time := 0.0
var _lift := 0.0
var _flash_decay := 14.0
var _slot := 0
var _breath := 0.0
var _recover := 0.0
var _survivor := preload("res://player/survivor.gd").new()
var _body := preload("res://player/body.gd").new()
var _spill := OmniLight3D.new()
var _beam := SpotLight3D.new()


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
	add_child(_body)
	camera.add_child(_survivor)
	_build_lamp()


func _select_pad(_device: int = -1, _connected: bool = false) -> void:
	var devices: Array[int] = Input.get_connected_joypads()
	_pad = devices[0] if not devices.is_empty() else -1


func trigger_down(axis: JoyAxis) -> bool:
	return _pad >= 0 and Input.get_joy_axis(_pad, axis) > 0.4


func map_held() -> bool:
	return _pad >= 0 and Input.is_joy_button_pressed(_pad, JOY_BUTTON_BACK)


func pulse_origin() -> Vector3:
	return _survivor.origin()


func equip(index: int, tint: Color) -> void:
	_slot = index
	_survivor.equip(index, tint)
	_spill.light_color = tint


func module_pose(lowering: float, charge: float) -> void:
	_survivor.lowering = lowering
	_survivor.charge = charge


func module_state(stored: float, alternate: float) -> void:
	_survivor.gear.state(stored, alternate)


func view_visible(enabled: bool) -> void:
	_survivor.visible = enabled
	_beam.visible = enabled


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
	if Input.is_physical_key_pressed(KEY_C):
		wish *= WALK_SPEED / SPEED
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
		_recover = 1.0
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
		sound.emit("cloth")
	elif is_on_floor() and _dash_left <= 0.0:
		var travel: Vector3 = get_position_delta()
		var last_step: int = floori(_stride / PI)
		_stride += Vector2(travel.x, travel.z).length() * PI / 2.25
		if floori(_stride / PI) != last_step:
			sound.emit("step")
	if _recover > 0.0:
		_recover = maxf(0.0, _recover - delta)
		if _recover == 0.0: sound.emit("pant")


func _process(delta: float) -> void:
	var stick: Vector2 = _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, 0.13)
	if not stick.is_zero_approx():
		_look(stick * Vector2(4.2, 3.25) * (0.32 + 0.68 * stick.length()) * delta)
	var local_speed: Vector3 = basis.inverse() * velocity
	var run: float = minf(1.0, Vector2(local_speed.x, local_speed.z).length() / SPEED)
	var dash: float = _dash_left / DASH_TIME
	var follow: float = 1.0 - exp(-14.0 * delta)
	_bob = lerpf(_bob, run if is_on_floor() and dash <= 0.0 else 0.0, follow)
	_breath += delta * (1.75 + 1.26 * dread + 1.9 * _bob)
	var side := sin(_stride) * _bob
	var lift := sin(_stride * 2.0) * _bob
	var height := EYE_HEIGHT + lift * 0.018 - _land + sin(_breath) * 0.004
	camera.position = Vector3(side * 0.016, height, -0.055 * smoothstep(0.55, 1.5, -camera.rotation.x))
	camera.rotation.z = lerpf(camera.rotation.z, -local_speed.x * 0.0034 - side * 0.004, follow)
	_shock_time += delta
	camera.v_offset = _lift * 0.022 + _impact * 0.018 * sin(_shock_time * 74.0)
	camera.h_offset = _impact * 0.012 * sin(_shock_time * 57.0)
	camera.fov = lerpf(camera.fov, 76.0 + dash * 10.0 + 2.3 * _lift + 1.9 * _impact, follow)
	_lift *= exp(-14.0 * delta)
	_impact *= exp(-8.0 * delta)
	_body.pose(delta, _stride, local_speed, is_on_floor(), dash, camera.rotation.x, _land)
	_survivor.pose(delta, _stride, _bob, local_speed, _sway, dash, _land, camera.rotation.x, dread, _flash)
	_beam.rotation = Vector3(-0.09 + lift * 0.018, 0.022 + side * 0.013, 0.0)
	_spill.light_energy = 2.75 * _flash * _flash
	_land *= exp(-13.0 * delta)
	_sway *= exp(-13.0 * delta)
	_flash *= exp(-_flash_decay * delta)


func shock(at: Vector3, magnitude: float) -> void:
	var intensity := magnitude * (1.0 - smoothstep(0.0, 17.0, at.distance_to(global_position)))
	_impact = maxf(_impact, intensity)


func discharge(index: int, alt: bool) -> void:
	const LIGHT := [0.37, 1.0, 0.56, 0.75, 0.26, 0.20, 0.97, 0.27, 1.0, 0.91]
	const WEIGHT := [0.13, 1.35, 0.15, 0.43, 0.03, 0.0, 0.87, 0.06, 1.16, 0.65]
	const FADE := [19.0, 18.0, 9.0, 7.0, 8.0, 6.0, 16.0, 9.0, 11.0, 6.0]
	_flash = maxf(_flash, LIGHT[index])
	_flash_decay = FADE[index]
	_lift = maxf(_lift, float(WEIGHT[index]) * (1.27 if alt else 1.0))
	if index == 0 and alt:
		_lift = 0.96
		_flash = 1.0
	_survivor.release(alt)


func pulse(strong: bool) -> void:
	discharge(_slot, strong)


func reach() -> void:
	_survivor.reach()
	sound.emit("cloth")


func flinch() -> void:
	_survivor.hurt()


func _build_lamp() -> void:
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
