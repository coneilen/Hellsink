extends Node3D

## Rooms use a 3D density field. Player effects keep their batched material.
const Combustion = preload("res://world/combustion.gd")
const VOLUME = preload("res://world/vapor.gdshader")
const TILE := 256

static var _surface: ShaderMaterial
var _material := ShaderMaterial.new()
var _clock := 0.0
var _rate := 1.0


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
	var axis := Vector3.UP if direction.is_zero_approx() else direction.normalized()
	var reference := Vector3.UP if absf(axis.y) < 0.94 else Vector3.BACK
	var side := axis.cross(reference).normalized()
	var frame := Basis(side, side.cross(axis), -axis)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_clock = rng.randf_range(2.0, 61.0)
	_rate = rng.randf_range(0.89, 1.12) * sqrt(2.25 / size)
	var up := sqrt(maxf(0.0, 1.0 - axis.y * axis.y))
	var center := Vector3(0, 0.13 * up if mode == 0 else 0.0, -0.5)
	var bounds := Vector3(0.81, 1.09, 1.0) if mode == 0 else Vector3(1.0, 1.0, 1.0)
	var box := BoxMesh.new()
	box.size = bounds
	_material.shader = VOLUME
	_material.set_shader_parameter(&"eddies", Combustion.noise_volume())
	_material.set_shader_parameter(&"kind", mode)
	_material.set_shader_parameter(&"clock", _clock)
	_material.set_shader_parameter(&"upward", up)
	_material.set_shader_parameter(&"offset", center)
	_material.set_shader_parameter(&"extent", bounds * 0.5)
	var volume := MeshInstance3D.new()
	volume.mesh = box
	volume.material_override = _material
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var local := global_basis.inverse() * frame
	volume.transform = Transform3D(local.scaled_local(Vector3.ONE * size), (local * center) * size)
	add_child(volume)

func quality(grade: int) -> void:
	_material.set_shader_parameter(&"steps", [16.0, 30.0, 42.0][grade])

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	_clock += dt * _rate
	_material.set_shader_parameter(&"clock", _clock)
