extends Node3D

const MODELS := [preload("res://creatures/models/hollow.glb"), preload("res://creatures/models/skitter.glb"), preload("res://creatures/models/cantor.glb")]
const MOTIONS := [preload("res://creatures/hollow.gd"), preload("res://creatures/skitter.gd"), preload("res://creatures/cantor.gd")]
const FLESH := preload("res://creatures/flesh.gdshader")

static var _noise: ImageTexture
var _bones: Skeleton3D
var _joint: Dictionary[StringName, int] = {}
var _motion: RefCounted
var _material := ShaderMaterial.new()

func build(kind: int) -> void:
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
	_material.set_shader_parameter(&"response", Vector2(windup * windup, hurt))
	_motion.animate(self, t, moving, windup, hurt)
