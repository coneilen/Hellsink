extends Node3D

## Ground-level fire. All dimensions are in flame heights until the final scale.
## A local clock drives the whole effect, including particles, through pauses.

const CINDERS := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
varying vec3 glow;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float life = clock * (0.48 + 0.65 * seed.x) + seed.y;
	float age = fract(life);
	float phase = seed.w * 31.0 + floor(life) * 2.4;
	float height = age * (1.32 - 0.32 * age) * (1.18 + 0.79 * seed.z + 0.13 * sin(phase));
	float curl = phase + age * (7.0 + 6.0 * seed.x);
	vec2 sway = vec2(sin(curl), cos(curl * 1.34));
	vec3 p = vec3(height * (0.11 + 0.045 * height), 0.06 + height, 0.0);
	p.xz += sway * (0.031 + 0.084 * age) + age * vec2(cos(phase), sin(phase)) * 0.155;
	vec3 tangent = vec3(0.19 + 0.48 * cos(curl), 1.0, -0.63 * sin(curl * 1.34));
	vec2 along = (mat3(MODELVIEW_MATRIX) * tangent).xy;
	along = normalize(along + vec2(0.0001));
	vec2 across = vec2(along.y, -along.x);
	float width = (0.009 + 0.016 * seed.w) * (1.0 - 0.51 * age) * length(MODEL_MATRIX[0].xyz);
	vec4 center = MODELVIEW_MATRIX * vec4(p, 1.0);
	center.xy += width * (across * VERTEX.x + along * VERTEX.y * (1.3 + 2.4 * seed.x));
	POSITION = PROJECTION_MATRIX * center;
	float heat = (1.0 - age) * (0.82 + 0.18 * sin(phase + age * 29.0));
	glow = vec3(9.0, 4.1 * heat, heat * heat) * smoothstep(0.0, 0.09, age) * smoothstep(0.0, 0.43, heat);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = glow;
	ALPHA = 1.0 - 0.91 * smoothstep(0.02, 0.56, r) - 0.09 * smoothstep(0.1, 1.0, r);
}
"""

const SCORCH := """
shader_type spatial;
render_mode depth_draw_never;
uniform sampler3D eddies : filter_linear, repeat_enable;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 soot = texture(eddies, vec3(p * 0.16, 0.13)).rg;
	float grit = texture(eddies, vec3(p * 1.78, 0.51)).b;
	float r = length(p) + 0.35 * (soot.r - 0.5) + 0.16 * (grit - 0.5);
	ALBEDO = vec3(0.011, 0.008, 0.007) * (0.22 + soot.g * grit * 3.4);
	EMISSION = vec3(2.8, 0.19, 0.012) * smoothstep(0.78, 0.96, grit) * (1.0 - smoothstep(0.38, 0.7, r));
	ROUGHNESS = 1.0;
	SPECULAR = 0.04;
	ALPHA = (1.0 - smoothstep(0.4, 0.89, r)) * (1.0 - smoothstep(0.87, 1.0, length(p)));
}
"""

static var _eddies: ImageTexture3D
var _flame := ShaderMaterial.new()
var _sparks := ShaderMaterial.new()
var _lamp := OmniLight3D.new()
var _time := 0.0
var _height := 1.0
var _speed := 1.0
var _draft := Vector3.RIGHT


func build(size: float, seed_value: int) -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_height = size
	_speed = 1.0 / sqrt(clampf(size, 0.4, 3.0))
	_time = rng.randf_range(8.0, 186.0)
	var yaw := rng.randf_range(-PI, PI)
	_draft = Vector3.RIGHT.rotated(Vector3.UP, yaw)
	noise_volume()
	var volume := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.24, 0.88)
	volume.mesh = box
	volume.scale = Vector3.ONE * size
	volume.rotation.y = yaw
	volume.position = (_draft * 0.07 + Vector3.UP * 0.62) * size
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.shader = preload("res://world/flame.gdshader")
	_flame.set_shader_parameter(&"eddies", _eddies)
	volume.material_override = _flame
	add_child(volume)
	_bed(rng)
	_cinders(rng, yaw)
	_lamp.shadow_enabled = false
	_lamp.omni_range = clampf(3.65 * size, 1.2, 6.5)
	_lamp.omni_attenuation = 1.32
	_lamp.light_volumetric_fog_energy = 0.24
	_lamp.light_specular = 0.64
	add_child(_lamp)
	_animate()
	visibility_changed.connect(_room_visibility)
	_room_visibility()


func _room_visibility() -> void:
	set_process(is_visible_in_tree())


func _process(delta: float) -> void:
	_time += delta * _speed
	_animate()


func _animate() -> void:
	var surge := 0.55 * sin(8.3 * _time + sin(_time * 4.1)) + 0.29 * sin(21.7 * _time) + 0.16 * sin(39.3 * _time)
	_flame.set_shader_parameter(&"clock", _time)
	_flame.set_shader_parameter(&"surge", surge)
	_sparks.set_shader_parameter(&"clock", _time)
	_lamp.position = (_draft * (0.048 + 0.031 * sin(_time * 7.7)) + Vector3.UP * (0.36 + 0.061 * surge)) * _height
	_lamp.light_color = Color(1.0, 0.47 + 0.054 * surge, 0.145 + 0.034 * surge)
	_lamp.light_energy = clampf(2.65 * _height, 0.6, 5.8) * (1.0 + 0.29 * surge)


# One shared 128 KiB lattice. Hardware trilinear filtering gives four independent
# continuous noise fields, ready on the first frame without a texture worker.
static func noise_volume() -> ImageTexture3D:
	if _eddies != null:
		return _eddies
	var rng := RandomNumberGenerator.new()
	rng.seed = 291791
	var slices: Array[Image] = []
	for z in 32:
		var bytes := PackedByteArray()
		bytes.resize(32 * 32 * 4)
		for i in 32 * 32:
			bytes.encode_u32(i * 4, rng.randi())
		slices.append(Image.create_from_data(32, 32, false, Image.FORMAT_RGBA8, bytes))
	var field := ImageTexture3D.new()
	field.create(Image.FORMAT_RGBA8, 32, 32, 32, false, slices)
	_eddies = field
	return field


# Staggered analytic lifetimes give a full column at startup and no CPU simulation.
func _cinders(rng: RandomNumberGenerator, yaw: float) -> void:
	var sparks := MultiMesh.new()
	sparks.transform_format = MultiMesh.TRANSFORM_3D
	sparks.use_custom_data = true
	sparks.mesh = QuadMesh.new()
	sparks.instance_count = 52
	for i in sparks.instance_count:
		var start := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.065, 0.255)
		sparks.set_instance_transform(i, Transform3D(Basis.IDENTITY, start))
		sparks.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = sparks
	batch.custom_aabb = AABB(Vector3(-0.58, 0.0, -0.58), Vector3(1.63, 2.23, 1.16))
	batch.rotation.y = yaw
	batch.scale = Vector3.ONE * _height
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks.shader = Shader.new()
	_sparks.shader.code = CINDERS
	batch.material_override = _sparks
	add_child(batch)


func _bed(rng: RandomNumberGenerator) -> void:
	var stain := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 1.08 * _height
	stain.mesh = plane
	stain.position.y = 0.005
	stain.rotation.y = rng.randf() * TAU
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var soot := ShaderMaterial.new()
	soot.shader = Shader.new()
	soot.shader.code = SCORCH
	soot.set_shader_parameter(&"eddies", _eddies)
	soot.render_priority = -2
	stain.material_override = soot
	add_child(stain)

	var chips := MultiMesh.new()
	chips.transform_format = MultiMesh.TRANSFORM_3D
	chips.use_colors = true
	var chip := PrismMesh.new()
	chip.left_to_right = 0.27
	chips.mesh = chip
	chips.instance_count = 39
	for i in chips.instance_count:
		var radius := rng.randf_range(0.065, 0.45)
		var at := Vector3.RIGHT.rotated(Vector3.UP, TAU * rng.randf()) * radius
		var extent := rng.randf_range(0.036, 0.154) * (1.0 - 1.36 * radius)
		var axes := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.47, 0.47))
		var dims := Vector3(1.0, rng.randf_range(0.23, 0.59), rng.randf_range(0.24, 0.74)) * extent
		at.y = dims.y * 0.28
		chips.set_instance_transform(i, Transform3D(axes.scaled_local(dims), at))
		var ash := Color("181517").lerp(Color("54463e"), rng.randf() * rng.randf())
		chips.set_instance_color(i, ash.srgb_to_linear())
	var charred := StandardMaterial3D.new()
	charred.vertex_color_use_as_albedo = true
	charred.roughness = 0.97
	charred.metallic_specular = 0.12
	var debris := MultiMeshInstance3D.new()
	debris.multimesh = chips
	debris.scale = Vector3.ONE * _height
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	debris.material_override = charred
	add_child(debris)
