extends Node3D

const MODELS := [preload("res://creatures/models/hollow.glb"), preload("res://creatures/models/skitter.glb"), preload("res://creatures/models/cantor.glb")]
const MOTIONS := [preload("res://creatures/hollow.gd"), preload("res://creatures/skitter.gd"), preload("res://creatures/cantor.gd")]
const FLESH := preload("res://creatures/flesh.gdshader")
# Outer eye in bind space (mirror X), then the slope of the eye slit.
const ORBITS := [
	Vector4(0.073, 1.650, -0.459, 0.30),
	Vector4(0.135, 0.619, -0.672, 0.0),
	Vector4(0.096, 1.962, -0.325, 0.38),
]

static var _noise: ImageTexture
var _bones: Skeleton3D
var _joint: Dictionary[StringName, int] = {}
var _motion: RefCounted
var _material := ShaderMaterial.new()
var _kind: int
var _phase: float

func build(kind: int) -> void:
	_kind = kind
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
	_material.set_shader_parameter(&"species", kind)
	_material.set_shader_parameter(&"orbit", ORBITS[kind])
	for piece: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		piece.material_override = _material
		piece.lod_bias = 0.65
		piece.extra_cull_margin = 0.45
	_motion = MOTIONS[kind].new()
	animate(0, 0, 0, 0)

func bend(joint: StringName, angles: Vector3) -> void:
	_bones.set_bone_pose_rotation(_joint[joint], Quaternion.from_euler(angles))

func slide(joint: StringName, delta: Vector3) -> void:
	var index := _joint[joint]
	_bones.set_bone_pose_position(index, _bones.get_bone_rest(index).origin + delta)

func animate(t: float, moving: float, windup: float, hurt: float) -> void:
	_motion.animate(self, t, moving, windup, hurt)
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
	_material.set_shader_parameter(&"death", clampf(amount, 0.0, 1.0))
