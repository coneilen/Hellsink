extends Node3D

const FIRE := Color(1.0, 0.24, 0.035)
const ICE := Color(0.06, 0.66, 1.0)
const BLOOD := Color(1.0, 0.025, 0.065)


class Mote:
	var origin: Vector3
	var axes: Basis
	var size: Vector3
	var target: Vector3
	var tint: Color
	var life: float
	var age: float
	var velocity: Vector3
	var gravity: float
	var spin: float


# Each mesh has one draw batch. Live slots stay packed at the front of the pool.
class Batch:
	extends MultiMeshInstance3D

	var pool: Array[Mote] = []
	var live := 0
	var recycle := 0

	func _init(shape: Mesh, surface: Material, capacity: int) -> void:
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		material_override = surface
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = shape
		multimesh.instance_count = capacity
		multimesh.visible_instance_count = 0
		set_process(false)

	func emit(at: Vector3, tint: Color, life: float, size: Vector3,
			target := Vector3.ZERO, axes := Basis.IDENTITY) -> Mote:
		var slot := live
		if live == multimesh.instance_count:
			slot = recycle
			recycle = (recycle + 1) % live
		else:
			if live == pool.size():
				pool.append(Mote.new())
			live += 1
			multimesh.visible_instance_count = live
			if live == 1:
				set_process(true)
		var p := pool[slot]
		p.origin = at
		p.tint = tint
		p.life = life
		p.size = size
		p.target = target
		p.axes = axes
		p.age = 0.0
		p.velocity = Vector3.ZERO
		p.gravity = 0.0
		p.spin = 0.0
		_draw_slot(slot, p)
		return p

	func _process(delta: float) -> void:
		var i := 0
		while i < live:
			var p := pool[i]
			p.age += delta
			if p.age >= p.life:
				live -= 1
				pool[i] = pool[live]
				pool[live] = p
				continue
			_draw_slot(i, p)
			i += 1
		multimesh.visible_instance_count = live
		if live == 0:
			set_process(false)

	func _draw_slot(i: int, p: Mote) -> void:
		var t := p.age / p.life
		var pos := p.origin + p.velocity * p.age
		pos.y -= 0.5 * p.gravity * p.age * p.age
		var axes := p.axes
		if p.spin != 0.0:
			axes = axes.rotated(Vector3(0.6, 0.8, 0.0), p.spin * p.age)
		var scale_now := p.size.lerp(p.target, t * (2.0 - t))
		var color := p.tint
		color.a *= 1.0 - t * t * t
		multimesh.set_instance_transform(i, Transform3D(axes * Basis.from_scale(scale_now), pos))
		multimesh.set_instance_color(i, color)


var _streaks: Batch
var _rings: Batch
var _flashes: Batch
var _quad := QuadMesh.new()
var _ball := SphereMesh.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.vertex_color_use_as_albedo = true
	_streaks = Batch.new(BoxMesh.new(), light, 512)
	add_child(_streaks)

	var wave := light.duplicate() as StandardMaterial3D
	wave.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rings = Batch.new(_wave_mesh(), wave, 24)
	add_child(_rings)

	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.14, 0.4, 0.7, 1.0])
	falloff.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.78),
		Color(Color.WHITE, 0.26), Color(Color.WHITE, 0.055), Color(Color.WHITE, 0.0)])
	var glow := GradientTexture2D.new()
	glow.width = 96
	glow.height = 96
	glow.gradient = falloff
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	var flare := light.duplicate() as StandardMaterial3D
	flare.albedo_texture = glow
	flare.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flare.billboard_keep_scale = true
	_flashes = Batch.new(_quad, flare, 64)
	add_child(_flashes)
	var halo := flare.duplicate() as StandardMaterial3D
	halo.albedo_color = BLOOD
	_quad.material = halo
	_setup_ball()


# A feathered trailing edge and a short vertical lip keep the wave visible edge-on.
func _wave_mesh() -> Mesh:
	var mesh := ImmediateMesh.new()
	for edge: Vector2 in [Vector2(0.86, 0.0), Vector2(1.0, 1.0), Vector2(1.0, -1.0)]:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 97:
			var angle := TAU * i / 96.0
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			mesh.surface_set_color(Color.WHITE)
			mesh.surface_add_vertex(radial)
			mesh.surface_set_color(Color(Color.WHITE, 0.0))
			mesh.surface_add_vertex(radial * edge.x + Vector3.UP * edge.y)
		mesh.surface_end()
	return mesh


func _setup_ball() -> void:
	_ball.radius = 0.2
	_ball.height = 0.4
	_ball.radial_segments = 24
	_ball.rings = 12
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
		shader_type spatial;
		render_mode unshaded;
		varying vec3 local;
		void vertex() { local = VERTEX * 5.0; }
		void fragment() {
			float t = TIME * 5.0;
			float vein = sin(12.0 * local.y + t + 2.2 * sin(local.x * 6.0 - t)
				+ 1.6 * sin(local.z * 7.0 + 0.6 * t));
			float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			float heat = smoothstep(0.67, 1.0, vein) + 1.8 * rim;
			ALBEDO = vec3(1.1 + 0.22 * sin(t), 0.003, 0.027) + vec3(1.7, 0.16, 0.1) * heat;
		}
	"""
	_ball.material = mat


func _axes(direction: Vector3) -> Basis:
	return Basis.looking_at(direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)


func _line(a: Vector3, b: Vector3, width: float, tint: Color, life: float) -> void:
	var length := a.distance_to(b)
	if length < 0.0001:
		return
	_streaks.emit((a + b) * 0.5, tint, life, Vector3(width, width, length),
		Vector3(0.001, 0.001, length), _axes((b - a) / length))


func beam(origin: Vector3, end: Vector3, strong: bool) -> void:
	var tint := ICE if strong else FIRE
	var width := 0.044 if strong else 0.019
	var life := 0.14 if strong else 0.085
	_line(origin, end, width * 3.8, Color(tint, 0.12), life * 1.25)
	_line(origin, end, width, tint, life)
	_line(origin, end, width * 0.4, tint.lerp(Color.WHITE, 0.78), life * 0.75)
	var back := end.direction_to(origin)
	var impact := end + back * 0.05
	_flashes.emit(impact, tint, life * 1.6, Vector3.ONE * (2.1 if strong else 1.05))
	for i in (18 if strong else 8):
		var dir := (back + Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.0, 1.5),
			_rng.randf_range(-1.2, 1.2))).normalized()
		if dir.is_zero_approx():
			continue
		var spark := _streaks.emit(impact, tint.lerp(Color.WHITE, _rng.randf() * 0.55),
			_rng.randf_range(0.12, 0.32), Vector3(0.018, 0.018, _rng.randf_range(0.08, 0.3)),
			Vector3.ZERO, _axes(dir))
		spark.velocity = dir * _rng.randf_range(2.5, 8.0)
		spark.gravity = 12.0


func nova(at: Vector3) -> void:
	_rings.emit(at, ICE, 0.35, Vector3(0.2, 0.7, 0.2), Vector3(7.0, 0.24, 7.0))
	_rings.emit(at, Color(0.22, 0.44, 1.0, 0.55), 0.35,
		Vector3(0.1, 0.22, 0.1), Vector3(6.4, 0.07, 6.4))
	_flashes.emit(at, ICE, 0.23, Vector3.ONE * 4.0)
	for i in 32:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + _rng.randf()) / 32.0)
		var ray := _streaks.emit(at + dir * 0.55, ICE, _rng.randf_range(0.17, 0.33),
			Vector3(0.022, 0.022, 0.85), Vector3.ZERO, _axes(dir))
		ray.velocity = dir * _rng.randf_range(12.0, 19.0) + Vector3.UP * _rng.randf_range(-1.5, 1.5)


func dissolve(at: Vector3) -> void:
	_flashes.emit(at, Color(FIRE, 0.65), 0.28, Vector3.ONE * 1.8)
	for i in 26:
		var offset := Vector3(_rng.randf_range(-0.38, 0.38), _rng.randf_range(-0.55, 0.55),
			_rng.randf_range(-0.38, 0.38))
		var flake := _streaks.emit(at + offset, BLOOD.lerp(Color(1.0, 0.57, 0.08), _rng.randf()),
			_rng.randf_range(0.4, 0.94), Vector3(0.046, 0.08, 0.016) * _rng.randf_range(0.5, 1.35))
		flake.velocity = offset * 1.8 + Vector3.UP * _rng.randf_range(0.55, 1.9)
		flake.spin = _rng.randf_range(-14.0, 14.0)
		flake.gravity = 1.7


func orb() -> Node3D:
	var ball := MeshInstance3D.new()
	ball.mesh = _ball
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := MeshInstance3D.new()
	halo.mesh = _quad
	halo.scale = Vector3.ONE * 1.6
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.add_child(halo)
	add_child(ball)
	return ball


func rift(at: Vector3) -> void:
	_flashes.emit(at, BLOOD, 0.32, Vector3(2.8, 4.0, 1.0))
	_line(at - Vector3.UP * 1.3, at + Vector3.UP * 1.6, 0.11, Color(1.0, 0.45, 0.32), 0.19)
	_rings.emit(at, BLOOD, 0.26, Vector3(1.45, 0.14, 1.45), Vector3(0.04, 1.1, 0.04))
	for i in 18:
		var edge := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 18.0) * _rng.randf_range(0.35, 0.85)
		var shard := _streaks.emit(at + edge - Vector3.UP * _rng.randf(), BLOOD.lerp(FIRE, _rng.randf()),
			_rng.randf_range(0.2, 0.43), Vector3(0.023, _rng.randf_range(0.25, 0.95), 0.023))
		shard.velocity = Vector3.UP * _rng.randf_range(2.0, 5.0) - edge * 2.5
