extends Node3D

## The carrying joint drives the load, then the wrists follow with a small
## amount of compliance. Keeping it in camera space avoids steering the aim.
const MODEL = preload("res://creatures/models/survivor.glb")
const SURFACE = preload("res://player/relic.gdshader")
const HILT := Vector3(0.19, -0.19, -0.385)
const Gear = preload("res://player/gear.gd")
const VIEW_LAYER := 1 << 4

var rig: Skeleton3D
var material := ShaderMaterial.new()
var lowering := 0.0
var charge := 1.0
var gear := Gear.new()
var _device_light := OmniLight3D.new()
var _time := 0.0
var _mass := 1.0
var _slot := 0
var _action := 0.0
var _cycle_pose := 0.0
var _rest: Dictionary[StringName, Vector3] = {}
var _joint: Dictionary[StringName, int] = {}
var _lag := Vector2.ZERO
var _swing := Vector3.ZERO
var _swing_velocity := Vector3.ZERO
var _breath := 0.0
var _load := 0.0
var _recovery := 0.0
var _strong := false
var _flinch := 0.0
var _reach := 0.0
var _draw := 1.0
var _tension := 0.0
var _carry := Transform3D.IDENTITY

func _ready() -> void:
	scale = Vector3.ONE * 0.31
	var model := MODEL.instantiate()
	add_child(model)
	add_child(gear)
	gear.build()
	rig = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for i in rig.get_bone_count():
		var joint := rig.get_bone_name(i)
		_joint[joint] = i
		_rest[joint] = rig.get_bone_rest(i).origin
	var texture := PackedByteArray()
	texture.resize(256 * 256 * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4819
	for i in 256 * 256:
		texture.encode_u32(i * 4, rng.randi())
	var grain := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, texture)
	grain.generate_mipmaps()
	material.shader = SURFACE
	material.set_shader_parameter(&"grain", ImageTexture.create_from_image(grain))
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material
		mesh.layers = VIEW_LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.extra_cull_margin = 0.5
		mesh.lod_bias = 2.0
	# A soft return from the helmet lamp keeps human skin legible in a blackout.
	var bounce := OmniLight3D.new()
	bounce.light_cull_mask = VIEW_LAYER
	bounce.position = Vector3(-0.15, 0.15, -0.36)
	bounce.omni_range = 0.43
	bounce.light_energy = 0.42
	bounce.light_color = Color("c1d7e3")
	bounce.light_volumetric_fog_energy = 0
	add_child(bounce)
	_device_light.light_cull_mask = VIEW_LAYER
	_device_light.light_volumetric_fog_energy = 0
	_device_light.omni_range = 0.26
	add_child(_device_light)

func equip(index: int, tint: Color) -> void:
	_slot = index
	_action = 0.0
	_recovery = 0.0
	gear.select(index)
	_device_light.light_color = tint
	_mass = [0.8, 1.23, 0.98, 1.4, 0.92, 0.72, 1.28, 0.85, 1.32, 1.65][index]

func origin() -> Vector3:
	return gear.to_global(gear.origin())

func release(strong: bool) -> void:
	_strong = strong
	_recovery = 1.0
	const IMPULSE := [0.55, 4.9, 0.83, 1.74, 0.19, 0.12, 3.4, 0.4, 3.75, 2.32]
	_action = float(IMPULSE[_slot]) * (1.25 if strong else 1.0)
	if _slot == 0 and strong: _action = 3.0
	if _slot == 4 and strong: _action = 1.84
	_swing_velocity += Vector3(1, -0.11, 0.16) * _action

func reach() -> void:
	_reach = 1.0

func hurt() -> void:
	_flinch = 1.0

func _set_joint(id: StringName, angle: Vector3, shift := Vector3.ZERO) -> void:
	var index: int = _joint[id]
	rig.set_bone_pose_rotation(index, Quaternion.from_euler(angle))
	rig.set_bone_pose_position(index, _rest[id] + shift)

func pose(dt: float, stride: float, walk: float, velocity: Vector3, mouse: Vector2, dash: float, landing: float, look: float, dread: float, flash: float) -> void:
	var rapid := 1.0 - exp(-17.0 * dt)
	_lag = _lag.lerp(mouse, rapid)
	_tension = lerpf(_tension, dread, 1.0 - exp(-1.65 * dt))
	_breath += dt * (1.75 + 1.26 * _tension + 1.9 * walk)
	_load = lerpf(_load, walk, 1.0 - exp(-5.4 * dt))
	_draw = maxf(0.0, _draw - dt * 1.65)
	_reach = maxf(0.0, _reach - dt * 1.9)
	const RECOVER := [8.0, 1.48, 3.5, 1.5, 9.0, 1.35, 1.83, 3.1, 1.52, 0.93]
	_recovery = maxf(0.0, _recovery - dt * float(RECOVER[_slot]) * (0.82 if _strong else 1.0))
	_flinch *= exp(-7.5 * dt)
	var lift := sin(_breath) * (0.005 + _tension * 0.003)
	var weight := cos(stride - 0.27) * walk
	var step := sin(2.0 * stride - 0.5) * walk
	var phase := 1.0 - _recovery
	var recoil := _action * 0.38 * smoothstep(0.0,0.075,phase) * exp(-6.5*phase)
	_cycle_pose = 0.0
	if _slot == 1:
		_cycle_pose = smoothstep(0.28,0.50,phase) * (1.0 - smoothstep(0.53,0.78,phase))
	elif _slot == 6:
		_cycle_pose = 0.48 * sin(phase * PI) * (1.0 - phase)
	var release_grip := sin(_reach * PI)
	var settle := sin(_recovery * PI) * (1.0 - _recovery)
	var lower := dash * 0.82 + _draw * _draw + 0.62 * release_grip
	var drift := clampf(velocity.x / 9.0, -1.0, 1.0)
	var airborne := clampf(velocity.y * 0.003, -0.047, 0.038)
	var target := Vector3(-0.033 * step - airborne - 0.28 * lower + 0.18 * recoil,
		-0.047 * drift - 0.036 * weight + 2.1 * _lag.x + release_grip * 0.17,
		-0.063 * drift - 0.039 * weight + 0.18 * _flinch + 0.31 * lower)
	# Analytic critically damped response remains stable even on a long frame.
	var omega := 19.0 / sqrt(_mass)
	var decay := exp(-omega * dt)
	var displacement := _swing - target
	var temp := (_swing_velocity + omega * displacement) * dt
	_swing_velocity = (_swing_velocity - omega * temp) * decay
	_swing = target + (displacement + temp) * decay
	var down := smoothstep(0.73, 1.52, -look)
	var angles := _swing + Vector3(_lag.y * 1.7 + lift - 0.065 - 0.12 * down, -0.087, -0.025)
	angles.x += recoil * 0.12 - 0.085 * _cycle_pose
	angles.z -= 0.18 * _cycle_pose
	match _slot:
		2: angles.z += 0.026 * sin(_time * 34.0) * flash
		3: angles.z += 0.17 * sin(phase * PI)
		4: angles.y += 0.012 * flash * sin(_time * 12.0)
		5: angles.z += 0.26 * sin(phase * PI)
		7: angles.x -= 0.12 * sin(phase * PI)
		8: angles.z += 0.082 * sin(phase * PI)
		9: angles.x -= 0.125 * sin(phase * PI)
	angles += Vector3(-0.46, 0.055, -0.25) * lowering
	var offset := Vector3(-weight * 0.018 - _lag.x * 0.78 + 0.047 * lower,
		lift - _load * 0.014 - 0.011 * step - 0.52 * landing - lower * 0.077 - 0.04 * _flinch,
		0.057 * recoil + 0.037 * lower - 0.012 * settle + 0.014 * _flinch)
	# Pull the carried weight off-centre when looking down at the legs.
	offset += Vector3(0.021 + 0.165 * down, -0.018 - 0.041 * down, 0)
	offset += Vector3(0.039, -0.245, 0.067) * lowering
	var turn := Basis.from_euler(angles)
	_carry = Transform3D(turn, HILT + offset - turn * HILT)
	_set_joint(&"carry", angles, offset)
	var flex := 0.029 * sin(_breath + 0.5) + 0.052 * recoil
	var regrip := release_grip * 0.7 + settle * 0.38
	var slip := Vector3(-0.072, 0.04, -0.115) * release_grip + Vector3(0.027, -0.004, 0.09) * _cycle_pose
	_set_joint(&"left", Vector3(-flex - regrip * 0.25, -0.18 * release_grip, -0.11 * regrip), slip)
	_set_joint(&"right", Vector3(0.017 * step, -flex * 0.25, -flex * 0.32))
	_set_joint(&"fore_l", -0.52 * angles + Vector3(-0.13 * regrip, 0, -0.035 * weight), slip)
	_set_joint(&"fore_r", -0.62 * angles + Vector3(0.04 * recoil, 0, 0.028 * weight))
	_set_joint(&"fingers_l", Vector3(flex * 0.42, 0.0, -0.43 * regrip))
	_set_joint(&"fingers_r", Vector3(0, 0.045 * recoil + flex * 0.35, 0))
	material.set_shader_parameter(&"flare", flash)
	material.set_shader_parameter(&"dread", _tension)
	_time += dt
	gear.transform = _carry
	gear.pose(_time, flash, charge)
	_device_light.position = _carry * gear.origin() + Vector3(0.015, 0.06, 0.046)
	_device_light.light_energy = 0.13 + 0.06 * _tension + 1.34 * flash + lift * 3.0
