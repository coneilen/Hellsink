extends Node3D

const FIRE := Color(1.0, 0.24, 0.035)
const ICE := Color(0.06, 0.66, 1.0)
const BLOOD := Color(1.0, 0.025, 0.065)
const ION := Color(0.035, 0.94, 1.0)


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
	var defer_upload := false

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
			if not defer_upload:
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
		# Physics-driven traces get their first upload and age zero together.
		p.age = -1.0 if defer_upload else 0.0
		p.velocity = Vector3.ZERO
		p.gravity = 0.0
		p.spin = 0.0
		if not defer_upload:
			_draw_slot(slot, p)
		return p

	func _process(delta: float) -> void:
		var i := 0
		while i < live:
			var p := pool[i]
			p.age = 0.0 if p.age < 0.0 else p.age + delta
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


# The ion shaders use alpha as a shot-local clock, including during slow motion.
# Keep the full bounds for the lifetime of the discharge; the GPU shapes the fade.
class IonBatch:
	extends Batch

	func _init(shape: Mesh, surface: Material, capacity: int) -> void:
		super(shape, surface, capacity)

	func _draw_slot(i: int, p: Mote) -> void:
		multimesh.set_instance_transform(i, Transform3D(p.axes * Basis.from_scale(p.size), p.origin))
		multimesh.set_instance_color(i, Color(p.tint, p.age / p.life))


var _streaks: Batch
var _traces: Batch
var _rays: IonBatch
var _lances: IonBatch
var _bolts: IonBatch
var _plasma: IonBatch
var _needles: Batch
var _crystals: Batch
var _chips: Batch
var _cinders: Batch
var _shells: Batch
var _rings: Batch
var _flashes: Batch
var _quad := QuadMesh.new()
var _ball := SphereMesh.new()
var _thorn := ImmediateMesh.new()
var _blade := ImmediateMesh.new()
var _comet := ImmediateMesh.new()
var _flak := ImmediateMesh.new()
var _splinter := ImmediateMesh.new()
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
	# A separate draw batch for high-frequency traces: 60 shards x 90 Hz x ~40 ms.
	_traces = Batch.new(_trace_mesh(), light, 320)
	_traces.defer_upload = true
	add_child(_traces)
	var grit := light.duplicate() as StandardMaterial3D
	grit.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_chips = Batch.new(BoxMesh.new(), grit, 192)
	add_child(_chips)
	_setup_bursts()
	_setup_ions(light)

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
	_setup_metal()
	_setup_splinter()
	_setup_wake()
	_setup_fence()
	_setup_corona()
	_setup_marker()


func _setup_bursts() -> void:
	# The fragments pick up the impact lights and cool to dark, tumbling facets.
	var ember := ShaderMaterial.new()
	ember.shader = Shader.new()
	ember.shader.code = """
		shader_type spatial;
		void fragment() {
			ALBEDO = COLOR.rgb * 0.28;
			ROUGHNESS = 0.58;
			EMISSION = COLOR.rgb * (1.65 * pow(COLOR.a, 6.0));
			ALPHA = COLOR.a;
		}
	"""
	_cinders = Batch.new(BoxMesh.new(), ember, 128)
	add_child(_cinders)

	# A folding, hollow shell gives the fire a continuous edge between lobes.
	var plasma := ShaderMaterial.new()
	plasma.shader = Shader.new()
	plasma.shader.code = """
		shader_type spatial;
		render_mode unshaded, blend_add, depth_draw_never;
		varying float visibility;
		void vertex() {
			vec4 center = MODELVIEW_MATRIX[3];
			float width = length(MODEL_MATRIX[0].xyz);
			visibility = smoothstep(0.08, 0.65, -center.z / max(width, 0.001));
			center.xy += VERTEX.xy * width;
			POSITION = PROJECTION_MATRIX * center;
		}
		void fragment() {
			vec2 p = UV * 2.0 - 1.0;
			float r = length(p);
			float t = TIME * 8.0;
			vec2 q = p * 9.0 + 1.3 * sin(p.yx * 6.0 + vec2(t, -t));
			float eddy = sin(q.x + t) * cos(q.y - t) + 0.4 * sin(2.7 * q.x + q.y + t);
			float d = r + 0.12 * eddy;
			float fold = 1.0 - smoothstep(0.01, 0.19, abs(d - 0.68));
			float fire = smoothstep(0.08, 0.5, r) * (1.0 - smoothstep(0.55, 0.83, d));
			ALBEDO = COLOR.rgb * (0.45 + fold) + vec3(0.34 * fold * fold);
			ALPHA = (0.48 * fire + 0.54 * fold) * (1.0 - smoothstep(0.93, 1.0, r)) * visibility * COLOR.a;
		}
	"""
	_shells = Batch.new(_quad, plasma, 12)
	add_child(_shells)


func _setup_ions(light: StandardMaterial3D) -> void:
	var ribbon := ShaderMaterial.new()
	ribbon.shader = preload("res://player/ion_ribbon.gdshader")
	_rays = IonBatch.new(_ion_mesh([1]), ribbon, 48)
	_lances = IonBatch.new(_ion_mesh([1, 96, 96]), ribbon, 8)
	_bolts = IonBatch.new(_ion_mesh([48, 48, 12, 12, 12, 12], true), ribbon, 96)
	for batch: IonBatch in [_rays, _lances, _bolts]:
		batch.extra_cull_margin = 2.5
		add_child(batch)
	var shell := ShaderMaterial.new()
	shell.shader = preload("res://player/ion_plasma.gdshader")
	_plasma = IonBatch.new(_quad, shell, 12)
	_plasma.extra_cull_margin = 10.0
	add_child(_plasma)
	_needles = Batch.new(_traces.multimesh.mesh, light, 384)
	add_child(_needles)
	var crystal := ImmediateMesh.new()
	crystal.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_shard(crystal, Vector3.FORWARD * 0.65, Vector3.BACK * 0.35, Vector3.ZERO,
		0.38, 0.5, Color(0.6, 0.74, 1.0))
	crystal.surface_end()
	var facets := light.duplicate() as StandardMaterial3D
	facets.cull_mode = BaseMaterial3D.CULL_DISABLED
	_crystals = Batch.new(crystal, facets, 128)
	add_child(_crystals)


# Each segment faces the eye independently, even when looking along the bolt.
# UV holds both stations; UV2.x selects spine (0), coils (-), or lightning (+).
func _ion_mesh(segments: Array[int], electric := false) -> Mesh:
	var mesh := ImmediateMesh.new()
	var corners := [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1),
		Vector2(-1, 1), Vector2(1, 0), Vector2(1, 1)]
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in segments.size():
		var layer := strand + 1 if electric else -strand
		for i in segments[strand]:
			var stations := Vector2(i, i + 1) / float(segments[strand])
			for corner: Vector2 in corners:
				mesh.surface_set_uv(stations)
				mesh.surface_set_uv2(Vector2(layer, 0.0))
				mesh.surface_add_vertex(Vector3(corner.x, corner.y,
					0.5 - lerpf(stations.x, stations.y, corner.y)))
	mesh.surface_end()
	return mesh


# One tapered, feathered dash per trace. Local -Z is the bright leading edge.
func _trace_mesh() -> Mesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 5:
		var side := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 4.0)
		mesh.surface_set_color(Color.WHITE)
		mesh.surface_add_vertex(Vector3.FORWARD * 0.5 + side * 0.5)
		mesh.surface_set_color(Color(Color.WHITE, 0.0))
		mesh.surface_add_vertex(Vector3.BACK * 0.5 + side * 0.09)
	mesh.surface_end()
	return mesh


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


# Faceted paint bands, built once. Profile points are (local Z, radius).
# Inset panel ends expose strips of the underlying material between plates.
func _band(mesh: ImmediateMesh, p: Vector2, q: Vector2, paint: Color,
		heat := 0.0, inset := 0.0) -> void:
	for i in 10:
		var left := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 10.0)
		var right := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 1) / 10.0)
		var u := left.lerp(right, inset)
		var v := right.lerp(left, inset)
		var a := u * p.y + Vector3.BACK * p.x
		var b := v * p.y + Vector3.BACK * p.x
		var c := v * q.y + Vector3.BACK * q.x
		var d := u * q.y + Vector3.BACK * q.x
		mesh.surface_set_normal((c - a).cross(d - b).normalized())
		mesh.surface_set_color(paint.darkened(0.38) if inset > 0.0 and i % 3 == 0 else paint)
		mesh.surface_set_uv(Vector2(heat, 0.0))
		if q.y > 0.0:
			mesh.surface_add_vertex(a)
			mesh.surface_add_vertex(d)
			mesh.surface_add_vertex(c)
		if p.y > 0.0:
			mesh.surface_add_vertex(a)
			mesh.surface_add_vertex(c)
			mesh.surface_add_vertex(b)


func _setup_metal() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
		shader_type spatial;
		instance uniform float spin = 0.0;
		void vertex() {
			float a = TIME * spin;
			mat2 roll = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
			VERTEX.xy = roll * VERTEX.xy;
			NORMAL.xy = roll * NORMAL.xy;
		}
		void fragment() {
			ALBEDO = COLOR.rgb;
			METALLIC = 0.63;
			ROUGHNESS = 0.34;
			EMISSION = COLOR.rgb * 0.42 + vec3(3.8, 0.88, 0.055) * UV.x;
		}
	"""
	var steel := Color(0.39, 0.44, 0.46)
	var iron := Color(0.095, 0.11, 0.135)
	var orange := Color(1.0, 0.29, 0.027)
	var ivory := Color(0.85, 0.79, 0.61)
	_comet.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	_band(_comet, Vector2(-0.325, 0.0), Vector2(-0.325, 0.038), steel)
	_band(_comet, Vector2(-0.325, 0.038), Vector2(-0.18, 0.088), orange)
	_band(_comet, Vector2(-0.18, 0.088), Vector2(-0.15, 0.091), iron)
	_band(_comet, Vector2(-0.15, 0.091), Vector2(-0.115, 0.091), ivory)
	_band(_comet, Vector2(-0.115, 0.091), Vector2(0.22, 0.091), iron)
	_band(_comet, Vector2(-0.11, 0.094), Vector2(0.13, 0.098), steel, 0.0, 0.09)
	_band(_comet, Vector2(0.13, 0.098), Vector2(0.21, 0.114), orange, 0.0, 0.09)
	_band(_comet, Vector2(0.21, 0.114), Vector2(0.23, 0.091), steel, 0.0, 0.09)
	_band(_comet, Vector2(0.22, 0.091), Vector2(0.29, 0.075), iron)
	_band(_comet, Vector2(0.29, 0.075), Vector2(0.325, 0.082), steel)
	_band(_comet, Vector2(0.325, 0.082), Vector2(0.325, 0.055), iron)
	_band(_comet, Vector2(0.325, 0.055), Vector2(0.325, 0.0), ivory, 1.0)
	_comet.surface_end()

	_flak.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	_band(_flak, Vector2(-0.18, 0.0), Vector2(-0.18, 0.083), iron)
	_band(_flak, Vector2(-0.18, 0.083), Vector2(-0.1, 0.15), steel)
	_band(_flak, Vector2(-0.1, 0.15), Vector2(0.105, 0.15), orange, 0.92)
	_band(_flak, Vector2(-0.1, 0.15), Vector2(-0.064, 0.169), orange, 0.0, 0.055)
	_band(_flak, Vector2(-0.064, 0.169), Vector2(0.073, 0.169), orange, 0.0, 0.055)
	_band(_flak, Vector2(0.073, 0.169), Vector2(0.105, 0.15), iron, 0.0, 0.055)
	_band(_flak, Vector2(0.105, 0.15), Vector2(0.17, 0.064), orange, 0.87)
	_band(_flak, Vector2(0.106, 0.151), Vector2(0.174, 0.064), orange, 0.0, 0.07)
	_band(_flak, Vector2(0.174, 0.064), Vector2(0.174, 0.0), steel)
	_flak.surface_end()


func _setup_splinter() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
		shader_type spatial;
		render_mode unshaded, cull_disabled;
		instance uniform float tumble = 0.0;
		void vertex() {
			float a = TIME * (18.0 + tumble) + tumble;
			float b = TIME * 12.0 - tumble;
			VERTEX.yz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.yz;
			VERTEX.xy = mat2(vec2(cos(b), sin(b)), vec2(-sin(b), cos(b))) * VERTEX.xy;
		}
		void fragment() {
			ALBEDO = COLOR.rgb * vec3(3.3, 1.7, 0.84);
		}
	"""
	var rim: Array[Vector3] = [Vector3(-0.021, 0.0, -0.127), Vector3(0.058, 0.0, -0.027),
		Vector3(0.022, 0.005, -0.008), Vector3(0.045, -0.008, 0.086),
		Vector3(-0.022, 0.0, 0.055), Vector3(-0.06, 0.0, 0.078), Vector3(-0.036, 0.0, -0.018)]
	_splinter.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for i in rim.size():
		for side in [-1.0, 1.0]:
			_splinter.surface_set_color(Color(0.19, 0.075, 0.032) if i % 2 == 0 else FIRE)
			_splinter.surface_add_vertex(Vector3(0.0, 0.034 * side, 0.0))
			_splinter.surface_set_color(Color(1.0, 0.47, 0.035))
			_splinter.surface_add_vertex(rim[i])
			_splinter.surface_set_color(Color(1.0, 0.92, 0.6))
			_splinter.surface_add_vertex(rim[(i + 1) % rim.size()])
	_splinter.surface_end()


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
			// Local +Z points aft. Only the short, hot jet is attached to Comet.
			along = VERTEX.y + 0.5;
			phase = UV.x * 6.283185;
			if (stellar) {
				float flow = along * 13.0 - TIME * 17.0;
				float strand = sin(phase * 5.0 + flow);
				vec2 width = VERTEX.xz * 0.36;
				width *= 1.0 + 0.29 * strand + 0.12 * sin(phase * 8.0 - TIME * 11.0);
				width += vec2(cos(flow), sin(flow)) * along * 0.16;
				VERTEX = vec3(width, along * 3.7);
			} else {
				float jitter = 0.061 * sin(TIME * 93.0) + 0.035 * cos(TIME * 157.0);
				vec2 drift = vec2(sin(TIME * 71.0), cos(TIME * 109.0)) * along * 0.016;
				VERTEX = vec3(VERTEX.xz * 0.056 + drift, along * (0.43 + jitter));
			}
		}
		void fragment() {
			if (stellar) {
				float coil = sin(phase * 5.0 + along * 13.0 - TIME * 17.0);
				float surge = smoothstep(0.25, 0.95, coil);
				ALBEDO = mix(vec3(0.008, 0.34, 1.35), vec3(0.29, 1.65, 2.0), surge);
				ALPHA = (1.0 - along) * (0.28 + 0.53 * surge) * smoothstep(0.4, 1.6, -VERTEX.z);
			} else {
				ALBEDO = mix(vec3(4.5, 2.2, 0.56), vec3(2.7, 0.31, 0.008), smoothstep(0.0, 0.65, along));
				ALPHA = (1.0 - along) * smoothstep(0.15, 0.5, -VERTEX.z);
			}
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
				if (kind == 4) { ALBEDO = vec3(2.0, 0.13, 0.008); }
				if (kind == 8) { ALBEDO = vec3(0.055, 1.56, 2.5); }
				ALPHA = glow * (0.76 + 0.12 * sin(TIME * 13.0));
			}
		}
	"""


func _axes(direction: Vector3) -> Basis:
	return Basis.looking_at(direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)


func scatter_line(start: Vector3, end: Vector3) -> void:
	var distance := start.distance_to(end)
	if distance < 0.12:
		return
	var dir := (end - start) / distance
	var length := minf(distance * 0.17, _rng.randf_range(0.36, 1.26))
	var offset := distance * _rng.randf_range(0.12, 0.58)
	var travel := minf(distance - offset - length, 4.5)
	var life := _rng.randf_range(0.043, 0.068)
	var dash := _traces.emit(start + dir * (offset + length * 0.5), Color(1.0, 0.82, 0.55, 0.24),
		life, Vector3(0.016, 0.016, length), Vector3(0.006, 0.006, length * 0.5), _axes(dir))
	dash.velocity = dir * (travel / life)


func shard_streak(start: Vector3, end: Vector3, hot: float) -> void:
	var distance := start.distance_to(end)
	if distance < 0.001:
		return
	var dir := (end - start) / distance
	var length := minf(distance, 0.78)
	var heat := clampf(hot, 0.0, 1.0)
	var width := 0.026 + 0.024 * heat
	var tint := Color(1.0, 0.32, 0.055, 0.68).lerp(Color(1.0, 0.92, 0.55), heat)
	_traces.emit(end - dir * (length * 0.5), tint, 0.076, Vector3(width, width, length),
		Vector3(0.008, 0.008, length), _axes(dir))


func fleck(at: Vector3, normal: Vector3, heavy: bool) -> void:
	var n := normal.normalized() if not normal.is_zero_approx() else Vector3.UP
	var frame := _axes(n).rotated(n, _rng.randf() * TAU)
	if not normal.is_zero_approx():
		var size := Vector3(0.086, 0.041, 0.003) * (1.65 if heavy else 1.0)
		_chips.emit(at + n * 0.004, Color(0.042, 0.029, 0.02, 0.88),
			_rng.randf_range(1.3, 2.4), size, size, frame)
	var origin := at + n * 0.026
	_impact_spray(origin, frame, 10 if heavy else 5, 3 if heavy else 1, 1.35 if heavy else 1.0)


func blast_sparks(at: Vector3, normal: Vector3) -> void:
	var airburst := normal.is_zero_approx()
	var frame := Basis.IDENTITY if airburst else _axes(normal.normalized())
	var center := at if airburst else at - frame.z * 0.12
	var plane := Basis.IDENTITY if airburst else Basis(frame.x, -frame.z, frame.y)
	_rings.emit(center, Color(1.0, 0.77, 0.46, 0.86), 0.23,
		Vector3(0.38, 0.56, 0.38), Vector3(6.4, 0.16, 6.4), plane)
	_rings.emit(center, Color(FIRE, 0.57), 0.34,
		Vector3(0.25, 0.32, 0.25), Vector3(5.7, 0.09, 5.7), plane)
	_shells.emit(center, Color(FIRE, 0.84), 0.32, Vector3.ONE * 0.82, Vector3.ONE * 6.8)
	_impact_spray(center, frame, 68, 28, 3.8, airburst, true)


# The local -Z axis is the contact normal. Airbursts use the full sphere.
func _impact_spray(at: Vector3, frame: Basis, sparks: int, chips: int, power: float,
		airburst := false, incandescent := false) -> void:
	var duration := sqrt(power)
	for i in sparks + chips:
		var angle := _rng.randf() * TAU
		var lift := _rng.randf_range(-1.0 if airburst else 0.09, 1.0)
		var radial := sqrt(1.0 - lift * lift)
		var dir := frame * Vector3(cos(angle) * radial, sin(angle) * radial, -lift)
		if i < sparks:
			var tint := Color(1.0, 0.38, 0.043).lerp(Color(1.0, 0.96, 0.69), _rng.randf())
			var width := _rng.randf_range(0.011, 0.024) * (1.65 if incandescent else 1.0)
			var spark := _streaks.emit(at, tint, _rng.randf_range(0.07, 0.19) * duration,
				Vector3(width, width, _rng.randf_range(0.065, 0.22) * power),
				Vector3(0.003, 0.003, 0.018), _axes(dir))
			spark.velocity = dir * _rng.randf_range(3.2, 9.6) * power
			spark.gravity = 17.0
		else:
			var size := Vector3(0.027, 0.052, 0.014) * _rng.randf_range(0.55, 1.3) * power
			var tint := Color(0.12, 0.105, 0.092).lerp(Color(0.72, 0.51, 0.31), _rng.randf())
			var batch := _chips
			if incandescent and i % 2 == 1:
				batch = _cinders
				tint = FIRE.lerp(Color(1.0, 0.78, 0.25), _rng.randf())
			var chip := batch.emit(at, tint, _rng.randf_range(0.19, 0.41) * duration,
				size, size * 0.48, _axes(dir))
			chip.velocity = dir * _rng.randf_range(1.4, 4.3) * power
			chip.gravity = 14.0
			chip.spin = _rng.randf_range(-25.0, 25.0)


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
	var distance := a.distance_to(b)
	if power <= 0.0 or distance < 0.001:
		return
	var axis := (b - a) / distance
	var strength := minf(power, 3.0)
	var width := 0.065 + 0.166 * strength
	var life := 0.14 + 0.071 * strength
	var batch := _lances if power > 2.0 else _rays
	batch.emit((a + b) * 0.5, tint, life, Vector3(width, width, distance), Vector3.ZERO, _axes(axis))
	var impact := b - axis * 0.055
	var bloom := 0.28 + 1.28 * strength
	_flashes.emit(impact, Color(tint, 0.72), life, Vector3.ONE * bloom)
	if power > 2.0:
		_flashes.emit(impact, tint, 0.15, Vector3(bloom * 2.1, 0.25, 1.0))
		var plane := _axes(axis)
		_rings.emit(impact, Color(tint, 0.8), 0.23, Vector3(0.16, 0.18, 0.16),
			Vector3(1.65, 0.04, 1.65), Basis(plane.x, -plane.z, plane.y))
	_sparks(impact, -axis, tint, mini(16, roundi(8.0 * strength)))


func arc_fx(a: Vector3, b: Vector3, tint: Color) -> void:
	var distance := a.distance_to(b)
	if distance < 0.001:
		return
	var axis := (b - a) / distance
	_discharge(a, axis, distance, tint, clampf(distance * 0.056, 0.085, 0.235), 0.265)
	var impact := b - axis * 0.055
	_flashes.emit(impact, Color(tint, 0.68), 0.24, Vector3.ONE * 1.8)
	_flashes.emit(impact, tint.lerp(Color.WHITE, 0.48), 0.105, Vector3.ONE * 0.55)


func _discharge(at: Vector3, axis: Vector3, distance: float, tint: Color,
		width: float, life: float) -> void:
	var frame := _axes(axis).rotated(axis, _rng.randf() * TAU)
	_bolts.emit(at + axis * distance * 0.5, tint, life,
		Vector3(width, width, distance), Vector3.ZERO, frame)


func energy_burst(at: Vector3, radius: float, tint: Color) -> void:
	if radius <= 0.0:
		return
	var size := clampf(radius / 6.0, 0.5, 1.7)
	var hot := tint.lerp(Color.WHITE, 0.46)
	_plasma.emit(at, tint, 0.62, Vector3.ONE * radius * 2.16)
	# The pressure front escapes the shell, followed by a thin returning wave.
	var edge := Vector3(radius, 0.16 * size, radius)
	_rings.emit(at, Color(hot, 0.74), 0.34, Vector3(0.18, 0.86, 0.18) * size, edge * 1.18)
	_rings.emit(at, Color(tint, 0.55), 0.54, edge, Vector3(0.04, 0.37, 0.04) * size)
	var turn := _rng.randf() * TAU
	for i in 10:
		var angle := turn + TAU * (i + _rng.randf() * 0.64) / 10.0
		var dir := Vector3(cos(angle), _rng.randf_range(-0.38, 0.88), sin(angle)).normalized()
		var length := radius * _rng.randf_range(0.55, 1.06)
		_discharge(at + dir * radius * 0.09, dir, length, tint,
			0.16 * size, _rng.randf_range(0.26, 0.46))
	# The last third of the spray pulls back in as the central field collapses.
	for i in 72:
		var angle := turn + i * 2.39996
		var lift := _rng.randf_range(-0.82, 1.0)
		var radial := sqrt(1.0 - lift * lift)
		var dir := Vector3(cos(angle) * radial, lift, sin(angle) * radial)
		var inward := i >= 48
		var life := _rng.randf_range(0.48, 0.64) if inward else _rng.randf_range(0.21, 0.47)
		var reach := radius * _rng.randf_range(0.56, 1.26)
		var start := at + dir * (reach if inward else radius * 0.08)
		var axis := -dir if inward else dir
		var width := _rng.randf_range(0.028, 0.069) * size
		var color := tint.lerp(hot, _rng.randf())
		var spark := _needles.emit(start, color, life,
			Vector3(width, width, _rng.randf_range(0.36, 1.16) * size),
			Vector3(0.008, 0.008, 0.075), _axes(axis))
		spark.velocity = axis * (reach / life)
		if i % 4 == 0:
			var shard_size := Vector3(0.17, 0.095, 0.48) * size * _rng.randf_range(0.52, 1.3)
			var shard := _crystals.emit(start, color, life, shard_size, shard_size * 0.24, _axes(axis))
			shard.velocity = spark.velocity
			shard.spin = _rng.randf_range(-19.0, 19.0)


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
	var radius := 13.0 * 1.75
	_flashes.emit(at, white_hot, 0.11, Vector3.ONE * 11.0)
	_flashes.emit(at, Color(ION, 0.65), 0.29, Vector3(28.0, 3.4, 1.0))
	_flashes.emit(at, Color(ICE, 0.32), 0.46, Vector3.ONE * 15.0)
	_shells.emit(at, ION, 0.37, Vector3.ONE * 1.8, Vector3.ONE * radius)
	_shells.emit(at, Color(0.21, 0.28, 1.0, 0.74), 0.53,
		Vector3.ONE, Vector3.ONE * (radius * 0.74))
	# The white front outruns two intersecting blue arcs and a slower equatorial echo.
	var edge := Vector3(radius, 0.32, radius)
	_rings.emit(at, white_hot, 0.31, Vector3(0.72, 2.0, 0.72), edge)
	_rings.emit(at, ION, 0.51, Vector3(0.36, 1.2, 0.36), edge * 0.95)
	for tilt in [-0.56, 0.56]:
		_rings.emit(at, Color(ICE, 0.69), 0.43, Vector3(0.32, 0.7, 0.32), edge * 0.92,
			Basis(Vector3.RIGHT, tilt))
	for i in 112:
		var angle := TAU * (i + _rng.randf()) / 112.0
		var dir := Vector3.FORWARD.rotated(Vector3.UP, angle)
		dir.y = _rng.randf_range(-0.65, 1.2) if i % 3 == 0 else _rng.randf_range(-0.09, 0.16)
		dir = dir.normalized()
		var life := _rng.randf_range(0.29, 0.58)
		var tint := ION.lerp(white_hot, _rng.randf())
		var origin := at + dir * 0.7
		var ion := _streaks.emit(origin, tint, life,
			Vector3(0.061, 0.061, _rng.randf_range(1.1, 3.6)), Vector3.ZERO, _axes(dir))
		ion.velocity = dir * (radius * _rng.randf_range(0.55, 0.97) / life)
		ion.gravity = 8.0
		if i % 7 == 0:
			var flare := _flashes.emit(origin, tint, life, Vector3.ONE * 2.3)
			flare.velocity = ion.velocity
			flare.gravity = ion.gravity
			var size := Vector3(0.16, 0.094, 0.44) * _rng.randf_range(0.65, 1.35)
			var shard := _cinders.emit(origin, ICE.lerp(ION, _rng.randf()), life,
				size, size * 0.4, _axes(dir))
			shard.velocity = ion.velocity
			shard.gravity = ion.gravity
			shard.spin = _rng.randf_range(-22.0, 22.0)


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
	if style == 7:
		var comet := _visual(_comet)
		var jet := _visual(_wake)
		jet.position.z = 0.325
		comet.add_child(jet)
		add_child(comet)
		return comet
	if style == 9:
		var fragment := _visual(_splinter)
		fragment.set_instance_shader_parameter(&"tumble", _rng.randf_range(0.0, TAU))
		fragment.extra_cull_margin = 0.14
		add_child(fragment)
		return fragment
	if style == 10:
		var core := _visual(_flak)
		core.set_instance_shader_parameter(&"spin", 11.0)
		add_child(core)
		return core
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
		2, 4, 8:
			var shell := _visual(_ball)
			shell.set_instance_shader_parameter(&"kind", style)
			shell.extra_cull_margin = 1.7 if style == 4 else 0.2
			missile.add_child(shell)
		3:
			missile.add_child(_visual(_blade))
	if style == 8:
		var trail := _visual(_wake)
		trail.set_instance_shader_parameter(&"stellar", true)
		trail.extra_cull_margin = 3.0
		missile.add_child(trail)
		var shards := _visual(_satellites)
		shards.extra_cull_margin = 0.65
		missile.add_child(shards)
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
