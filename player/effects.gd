extends Node3D

const FIRE := Color(1.0, 0.24, 0.035)
const ICE := Color(0.06, 0.66, 1.0)
const BLOOD := Color(1.0, 0.025, 0.065)
const ION := Color(0.035, 0.94, 1.0)


class StarLight:
	extends OmniLight3D

	var phase := 0.0

	func _init() -> void:
		light_color = ION
		light_volumetric_fog_energy = 0.16
		omni_range = 5.5
		light_energy = 3.0

	func _process(delta: float) -> void:
		phase += delta * 9.0
		light_energy = 3.0 + 0.85 * sin(phase) + 0.28 * sin(phase * 2.7)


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
var _thorn := ImmediateMesh.new()
var _blade := ImmediateMesh.new()
var _gold := ImmediateMesh.new()
var _satellites := ImmediateMesh.new()
var _wake := CylinderMesh.new()
var _fence := ShaderMaterial.new()
var _corona := ShaderMaterial.new()
var _marker := PlaneMesh.new()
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
	_setup_shards()
	_setup_wake()
	_setup_fence()
	_setup_corona()
	_setup_marker()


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
		instance uniform int kind = 0;
		varying vec3 local;
		varying float lobe;
		void vertex() {
			local = VERTEX * 5.0;
			lobe = 0.0;
			if (kind == 2) {
				vec3 bumps = sin(local * 6.5 + TIME * vec3(2.0, -2.7, 1.6));
				lobe = smoothstep(0.06, 0.85, bumps.x * bumps.y * bumps.z);
				VERTEX *= 1.04 + 0.39 * lobe;
			} else if (kind == 4) {
				float tail = max(local.z, 0.0);
				lobe = sin(local.x * 9.0 + TIME * 14.0) * sin(local.y * 8.0 - TIME * 9.0);
				VERTEX *= 2.05;
				VERTEX.z += tail * (0.92 + 0.54 * lobe);
			} else if (kind == 8) {
				VERTEX = local * 0.37;
			}
		}
		void fragment() {
			float t = TIME * 5.0;
			float vein = sin(12.0 * local.y + t + 2.2 * sin(local.x * 6.0 - t)
				+ 1.6 * sin(local.z * 7.0 + 0.6 * t));
			float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			float heat = smoothstep(0.67, 1.0, vein) + 1.8 * rim;
			if (kind == 2) {
				ALBEDO = vec3(0.07, 0.48, 0.008) + vec3(0.34, 1.1, 0.015) * heat
					+ vec3(1.2, 1.7, 0.12) * lobe;
			} else if (kind == 4) {
				float fire = clamp(0.65 - local.z + 0.3 * vein + 0.23 * lobe, 0.0, 1.0);
				ALBEDO = vec3(1.8, 0.045, 0.002) + vec3(2.0, 1.24, 0.29) * fire * fire
					+ vec3(1.0, 0.38, 0.01) * heat;
			} else if (kind == 7) {
				ALBEDO = vec3(2.2, 0.075, 0.006) + vec3(1.8, 0.81, 0.09) * (heat + 0.3 * (1.0 - local.z));
			} else if (kind == 8) {
				float fusion = 0.52 + 0.25 * sin(t * 1.8) + 0.32 * vein + heat;
				ALBEDO = vec3(0.08, 1.5, 2.8) + vec3(0.84, 1.1, 1.2) * fusion;
			} else {
				ALBEDO = vec3(1.1 + 0.22 * sin(t), 0.003, 0.027) + vec3(1.7, 0.16, 0.1) * heat;
			}
		}
	"""
	_ball.material = mat


# Each spear is a pair of pyramids sharing a diamond cross-section.
func _shard(mesh: ImmediateMesh, tip: Vector3, base: Vector3, center: Vector3,
		width: float, depth: float, tint: Color) -> void:
	var corners := [Vector3.RIGHT * width, Vector3.UP * depth,
		Vector3.LEFT * width, Vector3.DOWN * depth]
	for i in 4:
		var face := tint.lightened(0.42) if i % 2 == 0 else tint.darkened(0.42)
		for end: Vector3 in [tip, base]:
			mesh.surface_set_color(Color.WHITE if end == tip else tint)
			mesh.surface_add_vertex(end)
			mesh.surface_set_color(face)
			mesh.surface_add_vertex(center + corners[i])
			mesh.surface_set_color(tint)
			mesh.surface_add_vertex(center + corners[(i + 1) % 4])


func _setup_shards() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var violet := Color(0.66, 0.12, 1.0)
	_thorn.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	_shard(_thorn, Vector3.FORWARD * 0.59, Vector3.BACK * 0.34, Vector3.ZERO, 0.14, 0.14, violet)
	for i in 3:
		var side := Vector3.UP.rotated(Vector3.BACK, TAU * i / 3.0)
		_shard(_thorn, Vector3.FORWARD * 0.18, side * 0.27 + Vector3.BACK * 0.42,
			side * 0.17 + Vector3.BACK * 0.11, 0.07, 0.07, violet)
	_thorn.surface_end()
	var cyan := Color(0.025, 0.94, 1.0)
	_blade.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	_shard(_blade, Vector3.FORWARD * 0.47, Vector3.BACK * 0.2, Vector3.ZERO, 0.19, 0.083, cyan)
	for side in [-1.0, 1.0]:
		_shard(_blade, Vector3.FORWARD * 0.47, Vector3(0.55 * side, 0.0, 0.34),
			Vector3(0.26 * side, 0.0, -0.05), 0.18, 0.045, cyan)
	_blade.surface_end()
	var gold := mat.duplicate() as StandardMaterial3D
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.48, 0.015)
	gold.emission_energy_multiplier = 1.45
	_gold.surface_begin(Mesh.PRIMITIVE_TRIANGLES, gold)
	_shard(_gold, Vector3.FORWARD * 0.19, Vector3.BACK * 0.13, Vector3.ZERO,
		0.062, 0.05, Color(1.0, 0.72, 0.04))
	_gold.surface_end()

	# A single rotating mesh per star, with two staggered bands of crystals.
	var orbit := ShaderMaterial.new()
	orbit.shader = Shader.new()
	orbit.shader.code = """
		shader_type spatial;
		render_mode unshaded, cull_disabled;
		void vertex() {
			float a = TIME * 5.7;
			VERTEX.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
			float b = 0.66 * sin(TIME * 2.4);
			VERTEX.yz = mat2(vec2(cos(b), sin(b)), vec2(-sin(b), cos(b))) * VERTEX.yz;
		}
		void fragment() { ALBEDO = COLOR.rgb * vec3(1.25, 1.7, 2.4); }
	"""
	_satellites.surface_begin(Mesh.PRIMITIVE_TRIANGLES, orbit)
	for i in 8:
		var radial := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 8.0)
		var center := radial * (0.56 if i % 2 == 0 else 0.68)
		center.z = 0.14 if i % 2 == 0 else -0.14
		_shard(_satellites, center + Vector3.FORWARD * 0.17, center + Vector3.BACK * 0.12,
			center, 0.075, 0.063, ION)
	_satellites.surface_end()


func _setup_wake() -> void:
	_wake.top_radius = 0.0
	_wake.bottom_radius = 1.0
	_wake.height = 1.0
	_wake.radial_segments = 20
	_wake.rings = 16
	_wake.cap_bottom = false
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
		shader_type spatial;
		render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
		instance uniform bool stellar = false;
		varying float along;
		varying float phase;
		void vertex() {
			// Map the cone's taper onto local +Z, behind the moving sphere.
			along = VERTEX.y + 0.5;
			phase = UV.x * 6.283185;
			float flow = along * 13.0 - TIME * 17.0;
			float strand = sin(phase * 5.0 + flow);
			vec2 width = VERTEX.xz * (stellar ? 0.36 : 0.18);
			width *= 1.0 + 0.29 * strand + 0.12 * sin(phase * 8.0 - TIME * 11.0);
			width += vec2(cos(flow), sin(flow)) * along * (stellar ? 0.16 : 0.075);
			VERTEX = vec3(width, along * (stellar ? 3.7 : 1.65));
		}
		void fragment() {
			float coil = sin(phase * 5.0 + along * 13.0 - TIME * 17.0);
			float surge = smoothstep(0.25, 0.95, coil);
			vec3 base = stellar ? vec3(0.008, 0.34, 1.35) : vec3(1.6, 0.032, 0.002);
			vec3 hot = stellar ? vec3(0.29, 1.65, 2.0) : vec3(2.0, 0.87, 0.065);
			ALBEDO = mix(base, hot, surge);
			// Fade the wake where it passes the camera on launch.
			ALPHA = (1.0 - along) * (0.28 + 0.53 * surge) * smoothstep(0.4, 1.6, -VERTEX.z);
		}
	"""
	_wake.material = mat


func _setup_corona() -> void:
	_corona.shader = Shader.new()
	_corona.shader.code = """
		shader_type spatial;
		render_mode unshaded, cull_disabled, depth_draw_never;
		instance uniform int kind = 0;
		void vertex() {
			// Project the halo facing the eye, independent of the flight direction.
			float size = kind == 4 ? 3.4 : (kind == 5 ? 2.1 : 1.65);
			if (kind == 8) { size = 4.2; }
			POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX[3] + vec4(VERTEX.xy * size, 0.0, 0.0));
		}
		void fragment() {
			vec2 p = UV * 2.0 - 1.0;
			float r = length(p);
			float glow = pow(max(1.0 - r, 0.0), 3.0);
			if (kind == 5) {
				float a = atan(p.y, p.x + 0.00001);
				float arms = sin(a * 3.0 + r * 15.0 - TIME * 9.0 + 0.5 * sin(a * 5.0 + TIME * 4.0));
				float swirl = smoothstep(-0.2, 1.0, arms) * (1.0 - smoothstep(0.28, 0.9, r));
				float rim = 1.0 - smoothstep(0.005, 0.064, abs(r - 0.27));
				vec3 plasma = vec3(1.35, 0.003, 0.065) + vec3(1.5, 0.18, 0.65) * (rim + swirl);
				ALBEDO = mix(vec3(0.005, 0.0, 0.008), plasma, smoothstep(0.228, 0.266, r));
				ALPHA = clamp(1.0 - smoothstep(0.29, 0.45, r) + glow + swirl, 0.0, 1.0);
			} else if (kind == 6) {
				float a = atan(p.y, p.x + 0.00001);
				float jitter = sin(7.0 * a + TIME * 16.0) + 0.5 * sin(17.0 * a - TIME * 28.0);
				float arc = 1.0 - smoothstep(0.004, 0.042, abs(r - 0.34 - 0.085 * jitter));
				float spark = 1.0 - smoothstep(0.08, 0.22, r);
				ALBEDO = vec3(0.69, 0.045, 1.8) + vec3(1.1, 0.88, 1.0) * (arc + spark);
				ALPHA = min(1.0, glow * 1.5 + arc + spark);
			} else {
				ALBEDO = kind == 1 ? vec3(0.69, 0.035, 1.7) : vec3(0.23, 1.5, 0.015);
				if (kind == 3) { ALBEDO = vec3(0.01, 1.18, 1.65); }
				if (kind == 4 || kind == 7) { ALBEDO = vec3(2.0, 0.13, 0.008); }
				if (kind == 8) { ALBEDO = vec3(0.055, 1.56, 2.5); }
				ALPHA = glow * (0.76 + 0.12 * sin(TIME * 13.0));
			}
		}
	"""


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
	_sparks(impact, back, tint, 18 if strong else 8)


func _sparks(impact: Vector3, back: Vector3, tint: Color, count: int) -> void:
	for i in count:
		var dir := (back + Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.0, 1.5),
			_rng.randf_range(-1.2, 1.2))).normalized()
		if dir.is_zero_approx():
			continue
		var spark := _streaks.emit(impact, tint.lerp(Color.WHITE, _rng.randf() * 0.55),
			_rng.randf_range(0.12, 0.32), Vector3(0.018, 0.018, _rng.randf_range(0.08, 0.3)),
			Vector3.ZERO, _axes(dir))
		spark.velocity = dir * _rng.randf_range(2.5, 8.0)
		spark.gravity = 12.0


func ray_fx(a: Vector3, b: Vector3, tint: Color, power: float = 1.0) -> void:
	if power <= 0.0:
		return
	# Keep a fine coloured filament even for the seven low-power prism rays.
	var strength := minf(power, 3.0)
	var width := 0.008 + 0.032 * strength
	var life := 0.075 + 0.046 * strength
	_line(a, b, width * 4.5, Color(tint, 0.105 * strength), life * 1.35)
	_line(a, b, width, tint, life)
	_line(a, b, width * 0.36, tint.lerp(Color.WHITE, 0.68), life * 0.68)
	var back := b.direction_to(a)
	var impact := b + back * 0.05
	_flashes.emit(impact, tint, life * 1.7, Vector3.ONE * (0.34 + strength * 1.45))
	_sparks(impact, back, tint, mini(16, roundi(8.0 * strength)))


func arc_fx(a: Vector3, b: Vector3, tint: Color) -> void:
	var distance := a.distance_to(b)
	if distance < 0.001:
		return
	var axis := (b - a) / distance
	var frame := _axes(axis)
	var steps := clampi(ceili(distance * 1.65), 4, 16)
	var spread := minf(0.42, distance / steps * 0.53)
	var core := tint.lerp(Color.WHITE, 0.72)
	var prev := a
	for i in range(1, steps + 1):
		var side := frame.x.rotated(axis, _rng.randf() * TAU)
		var point := a.lerp(b, float(i) / steps)
		if i < steps:
			point += side * spread * _rng.randf_range(0.35, 1.0)
		_line(prev, point, 0.082, Color(tint, 0.58), 0.15)
		_line(prev, point, 0.031, core, _rng.randf_range(0.075, 0.12))
		if i % 5 == 2 and i < steps:
			var elbow := point + (side * 1.5 + axis) * spread
			var tip := elbow + (axis * 1.6 + side.rotated(axis, 1.2)) * spread
			_line(point, elbow, 0.028, tint, 0.12)
			_line(elbow, tip, 0.016, core, 0.085)
		prev = point
	_flashes.emit(b - axis * 0.04, tint, 0.21, Vector3.ONE * 1.65)


func ring_fx(at: Vector3, radius: float, tint: Color) -> void:
	if radius <= 0.0:
		return
	var height := minf(0.8, radius * 0.17)
	var edge := Vector3(radius, height * 0.3, radius)
	_rings.emit(at, tint, 0.4, Vector3(0.08, height, 0.08), edge)
	_rings.emit(at, Color(tint, 0.55), 0.55, Vector3(0.05, height * 0.3, 0.05), edge * 0.94)
	_flashes.emit(at, tint, 0.24, Vector3.ONE * minf(3.2, radius))
	# Infalling needles meet the outgoing wave near the perimeter.
	for i in 18:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 18.0)
		var needle := _streaks.emit(at + dir * radius, tint, _rng.randf_range(0.24, 0.4),
			Vector3(0.026, 0.026, height), Vector3.ZERO, _axes(dir))
		needle.velocity = -dir * radius * 1.4 + Vector3.UP * height * _rng.randf_range(0.3, 2.0)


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


func supernova(at: Vector3) -> void:
	var white_hot := ION.lerp(Color.WHITE, 0.77)
	_flashes.emit(at, white_hot, 0.14, Vector3.ONE * 7.5)
	_flashes.emit(at, Color(ION, 0.74), 0.39, Vector3(16.0, 3.0, 1.0))
	_flashes.emit(at, Color(ICE, 0.46), 0.52, Vector3.ONE * 9.0)
	var edge := Vector3(13.0, 0.24, 13.0)
	_rings.emit(at, white_hot, 0.34, Vector3(0.45, 1.6, 0.45), edge)
	_rings.emit(at, ION, 0.51, Vector3(0.2, 0.8, 0.2), edge)
	for tilt in [-0.38, 0.38]:
		_rings.emit(at, Color(ICE, 0.62), 0.43, Vector3(0.2, 0.4, 0.2), edge,
			Basis(Vector3.RIGHT, tilt))
	for i in 80:
		var angle := TAU * (i + _rng.randf()) / 80.0
		var dir := Vector3.FORWARD.rotated(Vector3.UP, angle)
		dir.y = _rng.randf_range(-0.34, 0.82) if i % 3 == 0 else _rng.randf_range(-0.09, 0.16)
		dir = dir.normalized()
		var life := _rng.randf_range(0.29, 0.58)
		var tint := ION.lerp(white_hot, _rng.randf())
		var ion := _streaks.emit(at + dir * 0.42, tint, life,
			Vector3(0.038, 0.038, _rng.randf_range(0.65, 2.1)), Vector3.ZERO, _axes(dir))
		ion.velocity = dir * (_rng.randf_range(7.2, 12.58) / life)
		ion.gravity = 8.0
		if i % 8 == 0:
			var flare := _flashes.emit(at + dir * 0.42, tint, life, Vector3.ONE * 1.35)
			flare.velocity = ion.velocity
			flare.gravity = ion.gravity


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
	var ball := _visual(_ball)
	var halo := _visual(_quad)
	halo.scale = Vector3.ONE * 1.6
	ball.add_child(halo)
	add_child(ball)
	return ball


func _visual(mesh: Mesh) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visual


func make_missile(style: int) -> Node3D:
	if style == 9:
		var fragment := _visual(_gold)
		add_child(fragment)
		return fragment
	if style < 1 or style > 8:
		return orb()
	var missile := _visual(_quad)
	missile.material_override = _corona
	missile.set_instance_shader_parameter(&"kind", style)
	missile.extra_cull_margin = 2.1 if style == 8 else 1.7
	# The Null Star and arc seed are entirely procedural, including their cores.
	match style:
		1:
			missile.add_child(_visual(_thorn))
		2, 4, 7, 8:
			var shell := _visual(_ball)
			shell.set_instance_shader_parameter(&"kind", style)
			shell.extra_cull_margin = 1.7 if style == 4 else 0.2
			missile.add_child(shell)
		3:
			missile.add_child(_visual(_blade))
	if style == 7 or style == 8:
		var trail := _visual(_wake)
		trail.set_instance_shader_parameter(&"stellar", style == 8)
		trail.extra_cull_margin = 3.0 if style == 8 else 0.8
		missile.add_child(trail)
	if style == 8:
		var shards := _visual(_satellites)
		shards.extra_cull_margin = 0.65
		missile.add_child(shards)
		missile.add_child(StarLight.new())
	add_child(missile)
	return missile


func _setup_fence() -> void:
	_fence.shader = Shader.new()
	_fence.shader.code = """
		shader_type spatial;
		render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
		instance uniform float span = 0.0;
		void vertex() {
			vec4 pos = MODELVIEW_MATRIX[3];
			if (span > 0.0) {
				// Turn the ribbon about its axis so it stays thin at every view angle.
				vec3 axis = -MODELVIEW_MATRIX[2].xyz;
				vec3 side = cross(axis, pos.xyz);
				side /= max(length(side), 0.00001);
				pos.xyz += axis * VERTEX.x * span + side * VERTEX.y * 0.24;
			} else {
				pos.xy += VERTEX.xy * 0.68;
			}
			POSITION = PROJECTION_MATRIX * pos;
		}
		void fragment() {
			vec3 lime = vec3(0.44, 1.65, 0.018);
			if (span > 0.0) {
				float d = abs(UV.y * 2.0 - 1.0);
				float wave = abs(fract(UV.x * span * 0.42 - TIME * 1.55) - 0.5);
				float pulse = 1.0 - smoothstep(0.0, 0.11, wave);
				float core = 1.0 - smoothstep(0.055, 0.13 + pulse * 0.14, d);
				ALBEDO = lime + vec3(0.73, 0.62, 0.42) * pulse;
				ALPHA = min(1.0, core + (0.32 + pulse * 0.44) * pow(1.0 - d, 3.0));
			} else {
				vec2 p = UV * 2.0 - 1.0;
				float r = length(p);
				float halo = abs(r - 0.44 - 0.055 * sin(TIME * 7.0));
				float ring = 1.0 - smoothstep(0.012, 0.05, halo);
				float core = 1.0 - smoothstep(0.12, 0.28, abs(p.x) + abs(p.y));
				ALBEDO = lime + vec3(0.9, 0.8, 0.46) * core;
				ALPHA = min(1.0, core + ring * 0.8 + pow(max(1.0 - r, 0.0), 2.5));
			}
		}
	"""


func filament(a: Vector3, b: Vector3) -> Node3D:
	var fence := _visual(_quad)
	fence.material_override = _fence
	add_child(fence)
	fence.top_level = true
	var length := a.distance_to(b)
	if length > 0.0001:
		fence.transform = Transform3D(_axes((b - a) / length), (a + b) * 0.5)
		fence.custom_aabb = AABB(Vector3(-0.13, -0.13, -length * 0.5), Vector3(0.26, 0.26, length))
		fence.set_instance_shader_parameter(&"span", length)
		for sign_z in [-1.0, 1.0]:
			var anchor := _visual(_quad)
			anchor.material_override = _fence
			anchor.position.z = sign_z * length * 0.5
			anchor.extra_cull_margin = 0.35
			fence.add_child(anchor)
	else:
		fence.position = a
	return fence


func _setup_marker() -> void:
	_marker.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
		shader_type spatial;
		render_mode unshaded, cull_disabled, depth_draw_never;
		instance uniform float reach = 1.0;
		instance uniform float progress = 0.0;
		instance uniform bool acid = false;
		void vertex() {
			VERTEX.xz *= reach;
			POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
			// Small reverse-Z depth bias keeps a coplanar telegraph on the floor.
			POSITION.z *= 1.0005;
		}
		void fragment() {
			vec2 p = UV * 2.0 - 1.0;
			float r = length(p);
			float aa = clamp(fwidth(r), 0.002, 0.045);
			float disc = 1.0 - smoothstep(1.0 - aa, 1.0, r);
			float rim = smoothstep(0.955 - aa, 0.965, r);
			vec3 danger = acid ? vec3(0.18, 0.92, 0.012) : vec3(1.24, 0.012, 0.025);
			vec3 hot = acid ? vec3(1.04, 1.72, 0.12) : vec3(2.0, 0.47, 0.04);
			if (acid && progress >= 1.0) {
				// Disturbed surface and bursting cells replace the countdown at impact.
				float age = progress - 1.0;
				vec2 q = p * 5.0 + 0.24 * sin(p.yx * 7.0 + TIME * 1.9);
				float phase = fract(dot(floor(q), vec2(0.37, 0.71)) + TIME * 0.64);
				float bubble = abs(length(fract(q) - 0.5) - 0.38 * phase);
				float foam = (1.0 - smoothstep(0.02, 0.085, bubble)) * (1.0 - phase);
				float churn = sin(q.x * 3.2 + TIME) * cos(q.y * 4.1 - TIME);
				float splash = 1.0 - smoothstep(0.0, 0.09, age);
				ALBEDO = danger * (0.52 + 0.26 * churn) + hot * (rim + foam + splash);
				ALPHA = disc * min(1.0, 0.67 + foam + rim + splash) * (1.0 - smoothstep(0.91, 1.0, age));
			} else {
				// Fixed boundary, advancing front and a brighter filled interior.
				float t = min(progress, 1.0);
				float front = 0.055 + 0.915 * t;
				float fill = 1.0 - smoothstep(front - aa, front + aa, r);
				float wave = 1.0 - smoothstep(0.012, 0.029 + aa, abs(r - front));
				float angle = atan(p.y, p.x + 0.00001);
				float ticks = smoothstep(0.72, 0.85, cos(angle * 24.0))
					* smoothstep(0.81, 0.83, r) * (1.0 - smoothstep(0.9, 0.92, r));
				float pulse = 0.5 + 0.5 * cos(6.283185 * t * (2.0 + 3.0 * t));
				float flash = smoothstep(0.88, 1.0, t);
				float lines = max(max(rim, wave), ticks);
				ALBEDO = mix(danger * (0.69 + 0.31 * fill), hot, lines) * (0.91 + 0.22 * pulse)
					+ hot * flash * 0.55;
				ALPHA = disc * min(1.0, 0.21 + 0.24 * fill + 0.14 * t + 0.75 * lines + 0.2 * flash);
			}
		}
	"""
	_marker.material = mat


func create_marker(radius: float, style: int) -> Node3D:
	var marker := _visual(_marker)
	# The caller can replace the entire transform without changing the hazard radius.
	marker.custom_aabb = AABB(Vector3(-radius, -0.05, -radius), Vector3(radius * 2.0, 0.1, radius * 2.0))
	marker.set_instance_shader_parameter(&"reach", radius)
	marker.set_instance_shader_parameter(&"acid", style == 2)
	add_child(marker)
	return marker


func marker_progress(marker: Node3D, fraction: float) -> void:
	(marker as MeshInstance3D).set_instance_shader_parameter(&"progress", clampf(fraction, 0.0, 2.0))


func rift(at: Vector3) -> void:
	_flashes.emit(at, BLOOD, 0.32, Vector3(2.8, 4.0, 1.0))
	_line(at - Vector3.UP * 1.3, at + Vector3.UP * 1.6, 0.11, Color(1.0, 0.45, 0.32), 0.19)
	_rings.emit(at, BLOOD, 0.26, Vector3(1.45, 0.14, 1.45), Vector3(0.04, 1.1, 0.04))
	for i in 18:
		var edge := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 18.0) * _rng.randf_range(0.35, 0.85)
		var shard := _streaks.emit(at + edge - Vector3.UP * _rng.randf(), BLOOD.lerp(FIRE, _rng.randf()),
			_rng.randf_range(0.2, 0.43), Vector3(0.023, _rng.randf_range(0.25, 0.95), 0.023))
		shard.velocity = Vector3.UP * _rng.randf_range(2.0, 5.0) - edge * 2.5
