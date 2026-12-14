extends Node3D

## The same split lozenge is cast into the survivor's bell. The last two
## thresholds are slabs of black stone rather than facility bulkheads.
var _surface := ShaderMaterial.new()
var _heart := OmniLight3D.new()
var _dial := MeshInstance3D.new()

func _ready() -> void:
	_surface.shader = preload("res://world/seal.gdshader")
	var slab := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = Vector3(4.06, 3.54, 0.23)
	slab.position.y = 1.75
	slab.mesh = block
	slab.material_override = _surface
	add_child(slab)
	var ring := TorusMesh.new()
	ring.inner_radius = 1.11
	ring.outer_radius = 1.26
	ring.rings = 84
	ring.ring_segments = 10
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color("76452e")
	bronze.metallic = 0.78
	bronze.roughness = 0.36
	_dial.mesh = ring
	_dial.material_override = bronze
	_dial.position = Vector3(0, 1.75, 0.107)
	_dial.rotation.x = PI * 0.5
	add_child(_dial)
	var teeth := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	var tooth := BoxMesh.new()
	tooth.size = Vector3(0.047, 0.087, 0.17)
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tooth
	mm.instance_count = 72
	for i in mm.instance_count:
		var rot := Basis(Vector3.UP, i * TAU / mm.instance_count)
		mm.set_instance_transform(i, Transform3D(rot.scaled_local(Vector3(1,1,2.2 if i%6 == 0 else 1.0)), rot.z * 1.23 + Vector3.UP * 0.037))
	teeth.multimesh = mm
	teeth.material_override = bronze
	_dial.add_child(teeth)
	_heart.position = Vector3(0,1.75,0.67)
	_heart.omni_range = 3.2
	_heart.light_color = Color("f64117")
	_heart.light_energy = 0.34
	add_child(_heart)

func awaken() -> void:
	var response := create_tween().set_parallel()
	response.tween_method(_resonate, 0.0, 1.0, 0.34)
	response.tween_property(_dial, "rotation:y", PI / 3, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	response.tween_property(_heart, "light_energy", 5.3, 0.39)

func _resonate(value: float) -> void:
	_surface.set_shader_parameter(&"resonance", value)
