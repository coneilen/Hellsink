extends Node3D

# These stay attached to the attacker. Ground marks have their own lifetime
# in the world once the cast completes. All timing comes from the rig clock.
var _light := StandardMaterial3D.new()
var _spark: MeshInstance3D
var _rails: Array[MeshInstance3D] = []
var _beam: MeshInstance3D
var _ring: MeshInstance3D
var _blades: MeshInstance3D
var _height := 0.0


func _piece(shape: Mesh) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = shape
	piece.material_override = _light
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	return piece


func begin(tint: Color, height: float, lane: float, width: float, wave: bool, blades: bool) -> void:
	if _spark == null:
		_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_light.cull_mode = BaseMaterial3D.CULL_DISABLED
		_light.emission_enabled = true
		var gem := SphereMesh.new()
		gem.radial_segments = 8
		gem.rings = 4
		_spark = _piece(gem)
		_light.albedo_color = Color(tint, 0.65)
		_light.emission = tint
	_height = height
	_spark.position = Vector3(0.0, height, -height * 0.55 - 0.28)
	if lane > 0.0 and _rails.is_empty():
		for side in [-1.0, 1.0]:
			var rail := _piece(BoxMesh.new())
			rail.position.x = side * width
			_rails.append(rail)
	for rail in _rails:
		rail.visible = lane > 0.0
		if rail.visible:
			rail.scale = Vector3(0.037, 0.022, lane)
			rail.position.y = 0.055
			rail.position.z = -lane * 0.5
	if wave and _ring == null:
		var band := TorusMesh.new()
		band.inner_radius = 1.0
		band.outer_radius = 1.05
		band.rings = 48
		band.ring_segments = 6
		_ring = _piece(band)
		_ring.position.y = 0.9
	if _ring != null:
		_ring.visible = wave
	if blades and _blades == null:
		_blades = _piece(_arcs())
	if _blades != null:
		_blades.visible = blades
	if _beam != null:
		_beam.hide()
	charge(0.0)
	show()


func sight(length: float, rise: float) -> void:
	if _beam == null:
		_beam = _piece(BoxMesh.new())
	_beam.show()
	_beam.rotation.x = asin(clampf(rise, -1.0, 1.0))
	_beam.scale = Vector3(0.016, 0.016, maxf(length, 0.01))
	_beam.position = Vector3.UP * _height - _beam.basis.z * 0.5


func charge(progress: float) -> void:
	_light.emission_energy_multiplier = 0.45 + 2.2 * progress * progress
	_spark.scale = Vector3(1.0, 1.8, 1.0) * (0.06 + 0.17 * progress) * _height
	if _ring != null and _ring.visible:
		_ring.scale = Vector3.ONE * (1.6 + 1.3 * progress)
	if _blades != null and _blades.visible:
		_blades.scale.x = 0.6 + 0.4 * progress


func launch(phase_rush: bool) -> void:
	visible = phase_rush
	for rail in _rails:
		rail.hide()


func _arcs() -> ImmediateMesh:
	# A pair of tapered, swept crescents spanning the Wraith's contact lane.
	var arcs := ImmediateMesh.new()
	for side in [-1.0, 1.0]:
		arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 13:
			var t := i / 12.0
			var edge := sin(PI * t)
			var p := Vector3(side * (0.45 + 0.83 * edge), 1.85 - 1.18 * t, 0.12 - 1.25 * t)
			arcs.surface_add_vertex(p)
			arcs.surface_add_vertex(p + Vector3(-side * 0.12, 0.03, 0.16) * edge)
		arcs.surface_end()
	return arcs
