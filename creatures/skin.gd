extends Node3D

const MODELS := [
	preload("res://creatures/models/hollow.glb"), preload("res://creatures/models/skitter.glb"),
	preload("res://creatures/models/cantor.glb"), preload("res://creatures/models/lancer.glb"),
	preload("res://creatures/models/brood.glb"), preload("res://creatures/models/wraith.glb"),
	preload("res://creatures/models/regent.glb")]
const SIZES := [1.0, 1.0, 1.0, 1.10, 1.18, 1.0, 3.0]
const TEMPO := [1.0, 1.0, 1.0, 0.83, 0.64, 1.37, 0.51]
const MOTIONS := [preload("res://creatures/hollow.gd"), preload("res://creatures/skitter.gd"), preload("res://creatures/cantor.gd")]
const FLESH := preload("res://creatures/flesh.gdshader")
# Outer eye in bind space (mirror X), then the slope of the eye slit.
const ORBITS := [
	Vector4(0.073, 1.650, -0.459, 0.30),
	Vector4(0.135, 0.619, -0.672, 0.0),
	Vector4(0.096, 1.962, -0.325, 0.38),
	Vector4(0.064, 1.650, -0.455, 0.18),
	Vector4(0.151, 0.598, -0.716, 0.0),
	Vector4(0.089, 2.061, -0.352, 0.08),
	Vector4(0.085, 1.689, -0.497, 0.36),
]

static var _noise: ImageTexture
var _bones: Skeleton3D
var _joint: Dictionary[StringName, int] = {}
var _motion: RefCounted
var _material := ShaderMaterial.new()
var _kind: int
var _variant: int
var _phase: float
var _fire: OmniLight3D

func build(kind: int) -> void:
	_variant = kind
	_kind = kind % 3
	scale = Vector3.ONE * float(SIZES[kind])
	_phase = float(get_instance_id() % 113) * (TAU / 113.0)
	var model := (MODELS[kind] as PackedScene).instantiate()
	add_child(model)
	_bones = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for index in _bones.get_bone_count():
		_joint[_bones.get_bone_name(index)] = index
	if _noise == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 82073
		var pixels := PackedByteArray()
		pixels.resize(256 * 256 * 4)
		for i in 256 * 256:
			pixels.encode_u32(i * 4, rng.randi())
		var field := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, pixels)
		field.generate_mipmaps()
		_noise = ImageTexture.create_from_image(field)
	_material.shader = FLESH
	_material.set_shader_parameter(&"grain", _noise)
	_material.set_shader_parameter(&"species", _kind)
	_material.set_shader_parameter(&"variant_id", kind)
	_material.set_shader_parameter(&"orbit", ORBITS[kind])
	for piece: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		piece.material_override = _material
		piece.lod_bias = 0.65
		piece.extra_cull_margin = 0.45
	_motion = MOTIONS[_kind].new()
	if kind == 6:
		_fire = OmniLight3D.new()
		_fire.position = Vector3(0, 1.32, -0.52)
		_fire.light_color = Color("ff4012")
		_fire.omni_range = 6.3
		_fire.light_volumetric_fog_energy = 0.25
		add_child(_fire)
	animate(0, 0, 0, 0)

func bend(joint: StringName, angles: Vector3) -> void:
	_bones.set_bone_pose_rotation(_joint[joint], Quaternion.from_euler(angles))

func slide(joint: StringName, delta: Vector3) -> void:
	var index := _joint[joint]
	_bones.set_bone_pose_position(index, _bones.get_bone_rest(index).origin + delta)

func animate(t: float, moving: float, windup: float, hurt: float) -> void:
	t *= TEMPO[_variant]
	_motion.animate(self, t, moving, windup, hurt)
	if _variant == 6:
		_fire.light_energy = 2.2 + 0.6 * sin(t * 4.5) + 6.4 * windup * windup
		for s: float in [-1.0, 1.0]:
			var suffix := "l" if s > 0 else "r"
			var sway := sin(t * 4.8 + s * 1.4)
			bend("lower_arm_" + suffix, Vector3(0.25 * sway + windup * 0.88, s * 0.2, s * (0.24 + 0.43 * windup)))
			bend("lower_forearm_" + suffix, Vector3(0.23 + 0.13 * sway + 0.68 * windup, s * 0.31, -s * 0.18))
			bend("lower_hand_" + suffix, Vector3(-windup * 0.65, s * 0.21 * sway, 0.27 * s))
	elif _variant == 3:
		bend("arm_l", Vector3(0.07 + windup * 0.66, 0.23, 0.17))
		bend("forearm_l", Vector3(0.12 + 0.12 * sin(t * 3.7), 0.15, -0.11))
		bend("hand_l", Vector3(0.08 * windup, -0.06, 0.02))
	# The renderer skins before vertex(). Rotate the small bind-space offsets
	# with the head, and drive lip tension from the actual mandible rotation.
	_material.set_shader_parameter(&"head_frame", _bones.get_bone_global_pose(_joint[&"head"]).basis)
	var gape: float
	var breath: float
	if _kind == 2:
		var left := _bones.get_bone_pose_rotation(_joint[&"jaw_l"])
		var right := _bones.get_bone_pose_rotation(_joint[&"jaw_r"])
		gape = (right.z - left.z) * 3.2
		breath = sin(t * 2.81 - 0.7)
	else:
		gape = -4.2 * _bones.get_bone_pose_rotation(_joint[&"jaw"]).x
		breath = sin(t * 3.15)
		if _kind == 1:
			var sniff := smoothstep(0.77, 1.0, cos(t * 3.7)) * (1.0 - moving)
			breath = 0.64 * sin(t * 4.1 + 0.31 * sin(t * 2.4)) + sniff
	var flare := 0.16 + 0.14 * breath + 0.13 * moving + 0.62 * windup
	_material.set_shader_parameter(&"response", Vector4(windup * windup, hurt, clampf(gape, 0.0, 1.0), flare))

	# Use the rig clock so the lids, too, obey time dilation. One side leads
	# on a blink; the small secondary spasm is strongest on impact.
	var cycle := t * 1.87 + _phase + 0.35 * sin(t * 1.14)
	var blink := (1.0 - windup) * (1.0 - hurt)
	var tremor := sin(t * 36.0 + _phase) * (0.035 + 0.12 * windup + 0.24 * hurt)
	var twitch := smoothstep(0.95, 1.0, sin(t * 5.4 + _phase)) * 0.23
	_material.set_shader_parameter(&"expression", Vector4(
		blink * smoothstep(0.983, 1.0, cos(cycle)) + twitch,
		blink * smoothstep(0.983, 1.0, cos(cycle - 0.045)),
		tremor, 0.09 * sin(t * 2.37 + _phase) + 0.16 * moving + 0.78 * windup
	))

func expire(amount: float) -> void:
	set_frost(0)
	_material.set_shader_parameter(&"death", clampf(amount, 0.0, 1.0))
	if _fire: _fire.light_energy = 2.0 * (1.0 - amount)

func set_frost(value: float) -> void:
	_material.set_shader_parameter(&"frost", value)
