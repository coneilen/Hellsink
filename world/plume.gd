extends Node3D

## A whole vent is one static batch. Only the shader advances the flow, so a
## room coming back into view already has a fully developed plume.
const COUNTS := [42, 26, 21]
const TINTS := [Color(0.49, 0.59, 0.61, 0.51), Color(0.047, 0.042, 0.039, 0.58),
		Color(0.32, 0.49, 0.61, 0.29)]
const TILE := 256

static var _surface: ShaderMaterial
static var _quad: QuadMesh
var _batch: MultiMeshInstance3D


# R: fBm density. GB: signed slope of its low frequencies. A: the same
# low-pass field. Turning the slope sideways gives a circulating flow around
# each billow without differentiating high-frequency noise every frame.
static func _field() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 73191
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.027
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.54
	noise.fractal_lacunarity = 2.07
	var tile := noise.get_seamless_image(TILE, TILE, false, false, 0.25)
	tile.convert(Image.FORMAT_L8)
	var density := tile.get_data()
	tile.resize(64, 64, Image.INTERPOLATE_TRILINEAR)
	tile.resize(TILE, TILE, Image.INTERPOLATE_CUBIC)
	var low := tile.get_data()
	var pixels := PackedByteArray()
	pixels.resize(TILE * TILE * 4)
	for y in TILE:
		var row := y * TILE
		var prev := ((y - 3) & (TILE - 1)) * TILE
		var next := ((y + 3) & (TILE - 1)) * TILE
		for x in TILE:
			var i := row + x
			var dx := low[row + ((x + 3) & (TILE - 1))] - low[row + ((x - 3) & (TILE - 1))]
			var dy := low[next + x] - low[prev + x]
			pixels[4*i] = density[i]
			pixels[4*i+1] = clampi(128 + dx, 0, 255)
			pixels[4*i+2] = clampi(128 + dy, 0, 255)
			pixels[4*i+3] = low[i]
	var image := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGBA8, pixels)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## For transient unit quads: XY basis lengths are diameters, color is linear
## tint/opacity, custom data is (normalized age, spin, random, mode).
## Mode 3 is a transient flame; its reference tint is linear (1, 0.42, 0.09).
static func puff_material() -> ShaderMaterial:
	if _surface == null:
		_surface = ShaderMaterial.new()
		_surface.shader = preload("res://world/plume.gdshader")
		_surface.set_shader_parameter(&"field_map", _field())
	return _surface


## Direction is in world space; the node's origin is the mouth of the vent.
func build(mode: int, direction: Vector3, size: float, seed_value: int) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
	if _batch == null:
		_batch = MultiMeshInstance3D.new()
		_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_batch.material_override = puff_material()
		add_child(_batch)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase := rng.randf()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = COUNTS[mode]
	for i in mm.instance_count:
		var start := (i + rng.randf_range(-0.16, 0.16)) / mm.instance_count
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, TINTS[mode])
		mm.set_instance_custom_data(i, Color(start, phase, rng.randf(), float(mode)))
	# GPU offsets are world-aligned even under a rotated room. Bound the travel,
	# buoyancy and outermost billow in every possible local orientation.
	mm.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(1.62 * size)
	_batch.multimesh = mm
	var axis := Vector3.UP if direction.is_zero_approx() else direction.normalized()
	_batch.set_instance_shader_parameter(&"vent", Vector4(axis.x, axis.y, axis.z, size))
