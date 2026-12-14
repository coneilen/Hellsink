extends Node3D

# Local +Z points out of a wall, or downhill on the inclined deck.
var _frame := Transform3D.IDENTITY
var _cube := BoxMesh.new()
var _tube := CylinderMesh.new()
var _drum := CylinderMesh.new()
var _materials := {}
var _batches := {}
var _rotor: Node3D
var _core_light: OmniLight3D
var _clock := 0.0
var _power := 0.0
var _corrosion := Shader.new()
var _scale_map := NoiseTexture2D.new()

const COLD := Color("9cb6ae")
const FIRE := Color("ff3615")
const CENTER := Vector3(0, 0, -18)


func build() -> void:
	_tube.top_radius = 0.5
	_tube.bottom_radius = 0.5
	_tube.height = 1.0
	_tube.radial_segments = 12
	_drum.top_radius = 0.5
	_drum.bottom_radius = 0.5
	_drum.height = 1.0
	_drum.radial_segments = 80
	_palette()
	_floor()
	_decks()
	for side: int in [-1, 1]:
		_frame = Transform3D(Basis(Vector3.UP, -side * PI / 2.0), Vector3(side * 11, 0, -18))
		_side_wall(side)
	_frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, -30))
	_end_wall(true)
	_frame = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -6))
	_end_wall(false)
	_frame = Transform3D(Basis.IDENTITY, CENTER)
	_ceiling()
	_reactor()
	_flush(self)
	_rotor = Node3D.new()
	_rotor.name = "Impeller"
	_rotor.position = CENTER
	add_child(_rotor)
	_impeller()
	_flush(_rotor)
	_frame = Transform3D.IDENTITY


func wake_reactor() -> void:
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(self, "_power", 1.0, 2.3)


func _process(delta: float) -> void:
	if not visible or not _rotor:
		return
	_clock += delta
	_rotor.rotate_y(delta * (0.065 + 0.54 * _power))
	var beat := pow(maxf(0, cos(2.5 * _clock)), 9.0) + 0.42 * pow(maxf(0, cos(2.5 * _clock - 0.9)), 14.0)
	var pressure := 0.38 + 0.52 * _power + 0.26 * beat
	_core_light.light_energy = 5.5 * pressure
	_materials.hot.emission_energy_multiplier = 2.6 * pressure
	_materials.melt.set_shader_parameter("pressure", pressure)


func _metal(key: String, color: Color, metallic: float, roughness: float, glow: float = 0.0) -> void:
	if glow == 0:
		var worn := ShaderMaterial.new()
		worn.shader = _corrosion
		worn.set_shader_parameter("oxide", _scale_map)
		worn.set_shader_parameter("tint", color)
		worn.set_shader_parameter("finish", Vector2(metallic, roughness))
		_materials[key] = worn
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	_materials[key] = mat


func _palette() -> void:
	var corrosion_noise := FastNoiseLite.new()
	corrosion_noise.frequency = 0.055
	corrosion_noise.seed = 715
	_scale_map.noise = corrosion_noise
	_scale_map.seamless = true
	_corrosion.code = """
shader_type spatial;
uniform sampler2D oxide : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform vec2 finish;
varying vec3 location;
varying vec3 facing;
void vertex(){
    location = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    facing = abs(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment(){
    vec2 p = facing.y > max(facing.x,facing.z) ? location.xz : (facing.x > facing.z ? location.zy : location.xy);
    float stain = texture(oxide, p * vec2(0.19,0.026)).r;
    float grit = texture(oxide, p * 1.65).r;
    float pits = texture(oxide, p * vec2(0.57,0.93)).r;
    float rust = smoothstep(0.49,0.68,stain*0.52+grit*0.16+pits*0.32);
    vec3 enamel = tint.rgb * (0.44+0.56*grit) * (0.42+0.86*pits);
    ALBEDO = mix(enamel,vec3(0.076,0.018,0.009)*grit,rust);
    ROUGHNESS = clamp(finish.y + 0.34*(grit-0.45) + rust*0.29,0.14,0.95);
    METALLIC = finish.x*(1.0-rust*0.8);
}
"""
	_metal("void", Color("0a0e13"), 0.32, 0.62)
	_metal("iron", Color("202934"), 0.64, 0.37)
	_metal("blue", Color("403c37"), 0.52, 0.34)
	_metal("plate", Color("5b5950"), 0.65, 0.29)
	_metal("rim", Color("84919a"), 0.82, 0.24)
	_metal("bronze", Color("935032"), 0.76, 0.31)
	_metal("paint", Color("99421e"), 0.32, 0.39)
	_metal("gold", Color("b68639"), 0.28, 0.38)
	_metal("bone", Color("b0a686"), 0.18, 0.49)
	_metal("white", Color("b6cfc0"), 0.1, 0.18, 0.79)
	_metal("amber", Color("d33113"), 0.15, 0.23, 0.95)
	_metal("hot", Color("ff5614"), 0.1, 0.22, 1.15)
	var lava := ShaderMaterial.new()
	lava.shader = Shader.new()
	lava.shader.code = """
shader_type spatial;
uniform float pressure = 0.38;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float t = TIME * 1.8;
	float a = atan(p.x, p.z);
	float f = sin(17.0*a + 4.0*p.y - t) * 0.21 + sin(27.0*a - 6.0*p.y + t) * 0.13;
	float flare = 0.55 + f + 0.14*sin(59.0*a + 11.0*p.y - 2.0*t);
	float heat = clamp(flare - 1.45*p.y*p.y, 0.0, 1.0);
	ALBEDO = vec3(0.28, 0.008, 0.001);
	EMISSION = mix(vec3(0.26, 0.004, 0.001), vec3(8.3, 0.64, 0.032), heat*heat*heat) * pressure;
}
"""
	_materials["melt"] = lava


# One static draw batch per primitive and finish. The moving blades have their own origin.
func _part(mesh: Mesh, pos: Vector3, size: Vector3, finish: String, axes: Basis) -> void:
	if not _batches.has(mesh):
		_batches[mesh] = {}
	var finishes: Dictionary = _batches[mesh]
	if not finishes.has(finish):
		finishes[finish] = []
	var scaled := Basis(axes.x * size.x, axes.y * size.y, axes.z * size.z)
	finishes[finish].append(_frame * Transform3D(scaled, pos))


func _flush(parent: Node3D) -> void:
	for mesh in _batches:
		for finish in _batches[mesh]:
			var transforms: Array = _batches[mesh][finish]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = transforms.size()
			for i in transforms.size():
				mm.set_instance_transform(i, transforms[i])
			var batch := MultiMeshInstance3D.new()
			batch.multimesh = mm
			batch.material_override = _materials[finish]
			batch.name = "%s_%s" % [mesh.get_class(), finish]
			if finish in ["hot", "white", "amber", "melt"]:
				batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(batch)
	_batches.clear()


func _box(pos: Vector3, size: Vector3, finish: String, axes: Basis = Basis.IDENTITY) -> void:
	_part(_cube, pos, size, finish, axes)


func _cylinder(pos: Vector3, radius: float, height: float, finish: String, axes: Basis = Basis.IDENTITY) -> void:
	_part(_drum, pos, Vector3(radius * 2, height, radius * 2), finish, axes)


func _pipe(a: Vector3, b: Vector3, radius: float, finish: String) -> void:
	var along := (b - a).normalized()
	var across := Vector3.RIGHT if absf(along.x) < 0.95 else Vector3.UP
	var normal := across.cross(along).normalized()
	var axes := Basis(along.cross(normal), along, normal)
	_part(_tube, (a + b) * 0.5, Vector3(radius * 2, a.distance_to(b), radius * 2), finish, axes)


func _light(pos: Vector3, color: Color, power: float, reach: float, shadows: bool = false) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = _frame * pos
	lamp.light_color = color
	lamp.light_energy = power
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.35
	lamp.shadow_enabled = shadows
	if shadows:
		lamp.shadow_bias = 0.045
	add_child(lamp)
	return lamp


func _text(pos: Vector3, message: String, height: float) -> void:
	var label := Label3D.new()
	label.transform = _frame * Transform3D(Basis.IDENTITY, pos)
	label.text = message
	label.font_size = 96
	label.pixel_size = height / 72.0
	label.modulate = Color("efe4ca")
	label.outline_size = 0
	label.double_sided = false
	add_child(label)


func _floor() -> void:
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(22, 24)
	surface.name = "Sealed steel deck"
	surface.mesh = plane
	surface.position = CENTER
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = Shader.new()
	floor_mat.shader.code = """
shader_type spatial;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
varying vec2 p;
void vertex() { p = VERTEX.xz; }
float band(float d, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}
void fragment() {
	vec2 grid = p / vec2(2.0, 1.5) + vec2(0.5, 0.0);
	vec2 edge = (0.5 - abs(fract(grid) - 0.5)) * vec2(2.0, 1.5);
	float d = min(edge.x, edge.y);
	float aa = clamp(length(fwidth(p))*0.45, 0.001, 0.045);
	float seams = band(d, 0.011, aa);
	float studs = band(length(edge - vec2(0.077)), 0.024, aa);
	float n = texture(grime, p * 0.105).r;
	float scratches = texture(grime, p * vec2(0.32, 1.6)).r;
	float panel = fract(dot(floor(grid), vec2(0.3819, 0.7137)));
	vec3 steel = vec3(0.054, 0.076, 0.099) * (0.49 + 0.36*panel + n*0.65);
	float r = length(p);
	float angle = atan(p.x, p.y);
	float caution = step(0.45, fract(angle*11.459156 + 1.55*r));
	float ring = max(band(r-4.6, 0.052, aa), band(r-5.04, 0.022, aa));
	ring = max(ring, caution * band(r-4.83, 0.135, aa));
	float lane = band(abs(p.x)-1.8, 0.044, aa)*smoothstep(4.9, 5.0, abs(p.y));
	float dashes = band(abs(p.x)-2.03, 0.061, aa)*step(0.67, fract(p.y))*step(5.0, abs(p.y));
	float wear = smoothstep(0.19, 0.54, scratches*0.7 + n*0.3);
	vec3 paint = mix(vec3(0.97, 0.282, 0.021), vec3(0.73, 0.71, 0.58), lane);
	float mask = max(ring, max(lane, dashes)) * wear;
	ALBEDO = mix(steel, paint, mask) * (1.0-0.87*seams) * (1.0-0.72*studs);
	METALLIC = 0.68 - 0.39*mask;
	ROUGHNESS = clamp(0.14 + 0.2*smoothstep(0.34,0.63,n) + 0.13*scratches + 0.07*panel + 0.13*mask, 0.13, 0.65);
	vec2 bevel = sign(fract(grid)-0.5) * (1.0-smoothstep(vec2(0.009),vec2(0.032),edge));
	NORMAL_MAP = vec3(vec2(0.5) + bevel*0.22 + (scratches-0.5)*0.047, 1.0);
}
"""
	var noise := FastNoiseLite.new()
	noise.frequency = 0.039
	noise.fractal_octaves = 5
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.seamless = true
	floor_mat.set_shader_parameter("grime", texture)
	surface.material_override = floor_mat
	add_child(surface)
	# Flush marker lamps at the edges of the two approach lanes.
	for s: int in [-1, 1]:
		for z: int in [-29, -27, -25, -11, -9, -7]:
			_box(Vector3(s * 2.38, 0, z), Vector3(0.22, 0.013, 0.88), "void")
			_box(Vector3(s * 2.38, 0.008, z), Vector3(0.063, 0.009, 0.67), "amber")


func _decks() -> void:
	# The catwalk fascia stops above the 3.5 m portal lintel.
	_box(Vector3(0, 3.79, -28), Vector3(22, 0.34, 4), "iron")
	for i in 11:
		var x := -10.0 + 2.0 * i
		_box(Vector3(x, 3.98, -28), Vector3(1.984, 0.04, 4), "plate")
		_box(Vector3(x, 3.59, -28), Vector3(0.15, 0.14, 3.98), "blue")
		_box(Vector3(x, 3.76, -25.994), Vector3(1.91, 0.32, 0.035), "paint")
		_box(Vector3(x, 3.73, -25.96), Vector3(1.42, 0.14, 0.05), "void")
		if i % 2 == 1:
			_box(Vector3(x, 3.715, -25.926), Vector3(0.95, 0.058, 0.02), "white")
		if i < 10:
			_box(Vector3(x + 1, 3.588, -28), Vector3(0.35, 0.084, 3.68), "void")
			_box(Vector3(x + 1, 3.539, -28), Vector3(0.087, 0.026, 3.42), "amber" if absf(x + 1) > 2 else "white")
		for j in 16:
			_box(Vector3(x, 4.002, -29.88 + j * 0.245), Vector3(1.79, 0.005, 0.046), "iron")
	_box(Vector3(-1.5, 4.007, -26.18), Vector3(19, 0.01, 0.32), "gold")
	for i in 58:
		_box(Vector3(-10.8 + i * 0.326, 4.014, -26.18), Vector3(0.15, 0.006, 0.333), "iron", Basis(Vector3.UP, -0.52))
	var length := Vector2(12, 4).length()
	_frame = Transform3D(Basis(Vector3.RIGHT, atan2(4.0, 12.0)), Vector3(9.5, 2, -20))
	_box(Vector3(0, -0.13, 0), Vector3(3, 0.26, length), "iron")
	for i in 12:
		var z := length * ((i + 0.5) / 12.0 - 0.5)
		_box(Vector3(0, -0.014, z), Vector3(2.58, 0.04, 1.03), "plate")
		_box(Vector3(-1.498, -0.158, z), Vector3(0.024, 0.16, 0.98), "paint")
		for k in 4:
			_box(Vector3(0, 0.012, z + (k - 1.5) * 0.245), Vector3(2.38, 0.012, 0.035), "rim")
		for s: int in [-1, 1]:
			_box(Vector3(s * 1.385, 0.005, z), Vector3(0.13, 0.01, 1.02), "gold")
			if i % 3 == 2:
				_box(Vector3(s * 1.385, 0.014, z), Vector3(0.063, 0.014, 0.63), "amber")
				_box(Vector3(s * 0.34, 0.022, z), Vector3(0.78, 0.009, 0.13), "bone", Basis(Vector3.UP, -s * 0.48))
	_frame = Transform3D.IDENTITY


# Broken bridges through the numerals give the sector mark a cut-steel stencil silhouette.
func _sector(pos: Vector3, height: float) -> void:
	var saved := _frame
	_frame = _frame.translated_local(pos)
	for x: float in [-0.37, 0.37]:
		for s: int in [-1, 1]:
			_box(Vector3(x, s * 0.416, 0) * height, Vector3(0.59 * height, 0.168 * height, 0.011), "bone")
			var edge := x + s * 0.205
			_box(Vector3(edge, s * 0.18, 0) * height, Vector3(0.18 * height, 0.309 * height, 0.011), "bone")
			if x < 0:
				_box(Vector3(edge, -s * 0.18, 0) * height, Vector3(0.18 * height, 0.309 * height, 0.011), "bone")
			else:
				_box(Vector3(x + s * 0.16, 0, 0) * height, Vector3(0.268 * height, 0.16 * height, 0.014), "bone")
	_text(Vector3(0, height * 0.675, 0.01), "S E C T O R", 0.14 * height)
	_frame = saved


func _side_wall(side: int) -> void:
	_box(Vector3(0, 4.5, -0.1), Vector3(24, 9, 0.2), "void")
	for i in 6:
		var x := -10.0 + i * 4.0
		var base := 4.0 if i == (5 if side < 0 else 0) else 0.0
		if side > 0 and i in [1, 2, 3]:
			base = (4 - i) * 4.0 / 3.0
		_box(Vector3(x, 3.36, 0.014), Vector3(3.955, 6.72, 0.028), "blue")
		for j in 4:
			var u := x + (j - 1.5) * 0.96
			_box(Vector3(u, 1.48, 0.035), Vector3(0.93, 2.9, 0.021), "iron")
			_box(Vector3(u, 0.63, 0.054), Vector3(0.81, 0.86, 0.025), "blue")
			for k in 5:
				_box(Vector3(u, 1.24 + k * 0.073, 0.049), Vector3(0.64, 0.035, 0.017), "void")
		_box(Vector3(x, base + 0.22, 0.074), Vector3(3.95, 0.09, 0.032), "paint")
		if base == 0.0:
			_box(Vector3(x, 2.59, 0.066), Vector3(3.86, 0.51, 0.055), "void")
			for k in 3:
				var y := 2.448 + 0.14 * k
				_pipe(Vector3(x - 1.94, y, 0.105), Vector3(x + 1.94, y, 0.105), 0.055, "bronze" if k == 1 else "plate")
			for s: int in [-1, 1]:
				_box(Vector3(x + s * 1.38, 2.59, 0.122), Vector3(0.2, 0.67, 0.13), "blue")
				_box(Vector3(x + s * 1.38, 2.59, 0.194), Vector3(0.08, 0.185, 0.024), "amber")
		if i not in [2, 3]:
			var mid := 4.81 + base * 0.19
			_box(Vector3(x, mid, 0.058), Vector3(3.58, 2.22, 0.06), "void")
			for k in 11:
				_box(Vector3(x, mid - 0.91 + k * 0.18, 0.128), Vector3(3.32, 0.079, 0.11), "plate", Basis(Vector3.RIGHT, -0.33))
			for s: int in [-1, 1]:
				_box(Vector3(x + s * 1.14, mid, 0.19), Vector3(0.07, 2.27, 0.11), "iron")
			_box(Vector3(x, mid - 1.16, 0.13), Vector3(3.6, 0.115, 0.15), "paint")
		var rib_x := x - 1.94
		if i != 3:
			_box(Vector3(rib_x, 3.42, 0.077), Vector3(0.14, 6.84, 0.11), "plate")
			_box(Vector3(rib_x, 6.14, 0.26), Vector3(0.3, 1.54, 0.46), "iron")
			_box(Vector3(rib_x, 5.97, 0.503), Vector3(0.072, 0.8, 0.027), "amber")
		_box(Vector3(x, 6.96, 0.38), Vector3(3.97, 0.39, 0.84), "iron")
		_box(Vector3(x, 6.92, 0.808), Vector3(3.78, 0.11, 0.035), "rim")
		_box(Vector3(x, 6.71, 0.52), Vector3(2.52, 0.1, 0.41), "void")
		_box(Vector3(x, 6.646, 0.57), Vector3(2.28, 0.042, 0.16), "white" if i == 1 or i == 4 else "iron")
		_box(Vector3(x, 7.93, 0.86), Vector3(0.32, 2.38, 0.31), "plate", Basis(Vector3.RIGHT, 0.58))
	for j in 3:
		var y := 7.46 + j * 0.486
		_pipe(Vector3(-12, y, 0.32), Vector3(12, y, 0.32), 0.206, "bronze" if j == 1 else "plate")
		for i in 6:
			var x := i * 4.0 - 10.0
			_pipe(Vector3(x - 0.09, y, 0.32), Vector3(x + 0.09, y, 0.32), 0.243, "iron")
	_box(Vector3(0, 4.99, 0.092), Vector3(7.52, 3.29, 0.11), "iron")
	_box(Vector3(0, 3.45, 0.158), Vector3(7.46, 0.14, 0.04), "paint")
	_sector(Vector3(0, 4.79, 0.166), 2.0)
	for s: int in [-1, 1]:
		for k in 3:
			_box(Vector3(s * (2.07 + k * 0.44), 4.92, 0.16), Vector3(0.23, 1.39, 0.027), "paint", Basis(Vector3.BACK, -s * 0.38))
	for x: int in [-8, 0, 8]:
		var elevated := side * x <= 0
		if x != 0:
			_light(Vector3(x, 5.78 if elevated else 4.42, 1.93), COLD if elevated else FIRE, 2.65, 6.8, side * x == 8)


func _end_wall(back: bool) -> void:
	# Keep the center completely empty below the lintel, including the trim.
	_box(Vector3(0, 6.25, -0.108), Vector3(22, 5.5, 0.216), "blue")
	for s: int in [-1, 1]:
		_box(Vector3(6.5 * s, 1.75, -0.108), Vector3(9, 3.5, 0.216), "iron")
		_box(Vector3(2.19 * s, 1.75, 0.105), Vector3(0.38, 3.5, 0.21), "plate")
		_box(Vector3(2.05 * s, 1.75, 0.216), Vector3(0.073, 3.5, 0.02), "paint")
		for k in 7:
			_box(Vector3(2.24 * s, 0.24 + 0.5 * k, 0.221), Vector3(0.21, 0.25, 0.03), "iron")
		_box(Vector3(2.52 * s, 2.07, 0.099), Vector3(0.096, 2.63, 0.15), "white")
		for j in 4:
			var x := s * (3.66 + 2.02 * j)
			_box(Vector3(x, 1.745, 0.042), Vector3(1.98, 3.49, 0.084), "blue")
			_box(Vector3(x, 1.82, 0.091), Vector3(1.78, 2.54, 0.04), "iron")
			_box(Vector3(x, 0.54, 0.127), Vector3(2.01, 0.176, 0.032), "paint")
			for k in 6:
				_box(Vector3(x, 2.26 + k * 0.11, 0.13), Vector3(1.4, 0.048, 0.054), "void")
		_box(Vector3(6.7 * s, 6.29, 0.098), Vector3(7.92, 4.45, 0.196), "iron")
		for k in 3:
			var x := s * (3.33 + k * 0.525)
			_pipe(Vector3(x, 4.06, 0.417), Vector3(x, 8.94, 0.417), 0.2, "bronze" if k == 0 else "plate")
			for y: float in [4.51, 7.82]:
				_pipe(Vector3(x, y, 0.417), Vector3(x, y + 0.2, 0.417), 0.249, "rim")
		_fan(Vector3(7.45 * s, 6.31, 0.24))
		_box(Vector3(s * 7.45, 4.32, 0.29), Vector3(4.78, 0.09, 0.22), "paint")
		for k in 3:
			_box(Vector3(s * (9.71 + 0.26 * k), 6.22, 0.287), Vector3(0.088, 3.4, 0.124), "plate")
	_box(Vector3(0, 3.68, 0.075), Vector3(22, 0.36, 0.15), "plate")
	_box(Vector3(0, 3.554, 0.167), Vector3(4.0, 0.075, 0.09), "white")
	_box(Vector3(0, 6.24, 0.15), Vector3(5.6, 4.66, 0.3), "void")
	_box(Vector3(0, 6.24, 0.316), Vector3(5.38, 4.48, 0.04), "blue")
	_sector(Vector3(0, 6.11, 0.36), 2.45)
	_box(Vector3(0, 4.62, 0.36), Vector3(5.36, 0.19, 0.049), "paint")
	_box(Vector3(0, 8.24, 0.48), Vector3(4.94, 0.17, 0.56), "iron")
	_box(Vector3(0, 8.132, 0.62), Vector3(4.38, 0.05, 0.17), "white")
	_light(Vector3(0, 6.9, 2.06), COLD, 1.6, 4.5)
	_light(Vector3(0, 2.7, 1.44), COLD, 1.85, 4.0)
	if back:
		for s: int in [-1, 1]:
			_light(Vector3(s * 6.5, 2.96, 2.78), FIRE, 1.8, 4.0)


func _fan(pos: Vector3) -> void:
	var face := Basis(Vector3.RIGHT, PI / 2.0)
	_cylinder(pos, 1.91, 0.16, "plate", face)
	_cylinder(pos + Vector3.BACK * 0.099, 1.77, 0.06, "amber", face)
	_cylinder(pos + Vector3.BACK * 0.131, 1.728, 0.037, "void", face)
	for i in 12:
		var axes := Basis(Vector3.BACK, i * TAU / 12.0)
		_box(pos + axes * Vector3(0, 1.01, 0.19), Vector3(0.37, 1.3, 0.1), "blue", axes * Basis(Vector3.BACK, 0.23))
		_box(pos + axes * Vector3(0, 1.831, 0.096), Vector3(0.09, 0.081, 0.08), "rim", axes)
	_cylinder(pos + Vector3.BACK * 0.25, 0.48, 0.25, "iron", face)
	_cylinder(pos + Vector3.BACK * 0.39, 0.29, 0.066, "bronze", face)
	for i in 13:
		var y := (i - 6) * 0.259
		_box(pos + Vector3(0, y, 0.44), Vector3(sqrt(3.14 - y * y) * 2, 0.035, 0.037), "iron")


func _ceiling() -> void:
	_box(Vector3(0, 9.11, 0), Vector3(22, 0.22, 24), "iron")
	for i in 6:
		var z := i * 4.0 - 10.0
		for j in 6:
			_box(Vector3(j * 3.53 - 8.825, 8.971, z), Vector3(3.47, 0.058, 3.94), "blue")
		_box(Vector3(0, 8.63, z), Vector3(21.6, 0.58, 0.26), "iron")
		_box(Vector3(0, 8.34, z), Vector3(21.6, 0.08, 0.47), "plate")
		for s: int in [-1, 1]:
			_box(Vector3(s * 5.3, 8.18, z), Vector3(0.85, 0.25, 3.49), "void")
			for offset: float in [-0.21, 0.21]:
				_box(Vector3(s * 5.3 + offset, 8.017, z), Vector3(0.126, 0.08, 3.12), "white" if s * z == -6 else "iron")
			for k in 4:
				_box(Vector3(s * 5.3, 7.969, z + (k - 1.5) * 0.9), Vector3(0.87, 0.04, 0.044), "plate")
	for s: int in [-1, 1]:
		for j in 5:
			var x := s * (6.4 + 0.673 * j)
			var r := 0.285 if j % 2 == 0 else 0.182
			_pipe(Vector3(x, 7.975, -12), Vector3(x, 7.975, 12), r, "plate" if j % 2 == 0 else "bronze")
			for i in 6:
				var z := i * 4.0 - 10.0
				_pipe(Vector3(x, 7.975, z - 0.11), Vector3(x, 7.975, z + 0.11), r + 0.046, "iron")
		for j in 2:
			var x := s * (1.12 + j * 0.78)
			_pipe(Vector3(x, 8.57, -12), Vector3(x, 8.57, 12), 0.31, "bronze" if j == 0 else "plate")
		var shaft := SpotLight3D.new()
		shaft.position = CENTER + Vector3(s * 5.3, 7.62, -s * 6.0)
		shaft.basis = Basis.looking_at(Vector3(s * 0.25, -1, 0.1), Vector3.UP)
		shaft.light_color = COLD
		shaft.light_energy = 10.0
		shaft.light_volumetric_fog_energy = 1.4
		shaft.spot_angle = 19.0
		shaft.spot_range = 12.0
		add_child(shaft)


func _reactor() -> void:
	# Concentric bearing housings, hot bore and the exposed column of melt.
	_cylinder(Vector3(0, 8.62, 0), 3.86, 0.74, "void")
	_cylinder(Vector3(0, 8.18, 0), 3.58, 0.22, "plate")
	_cylinder(Vector3(0, 8.02, 0), 3.25, 0.11, "amber")
	_cylinder(Vector3(0, 7.78, 0), 3.11, 0.42, "iron")
	_cylinder(Vector3(0, 7.44, 0), 2.95, 0.28, "bronze")
	_cylinder(Vector3(0, 7.205, 0), 2.71, 0.21, "hot")
	_cylinder(Vector3(0, 7.02, 0), 2.78, 0.19, "iron")
	_cylinder(Vector3(0, 5.99, 0), 2.13, 2.04, "melt")
	_cylinder(Vector3(0, 5.06, 0), 2.59, 0.19, "hot")
	_cylinder(Vector3(0, 4.88, 0), 2.83, 0.23, "bronze")
	_cylinder(Vector3(0, 4.62, 0), 3.04, 0.33, "iron")
	_cylinder(Vector3(0, 4.409, 0), 2.93, 0.103, "amber")
	_cylinder(Vector3(0, 4.238, 0), 2.78, 0.25, "plate")
	_cylinder(Vector3(0, 4.095, 0), 2.635, 0.09, "void")
	_cylinder(Vector3(0, 4.04, 0), 2.32, 0.06, "melt")
	_cylinder(Vector3(0, 3.96, 0), 1.04, 0.18, "hot")
	_cylinder(Vector3(0, 3.83, 0), 0.897, 0.12, "iron")
	_cylinder(Vector3(0, 3.763, 0), 0.696, 0.066, "amber")
	_cylinder(Vector3(0, 3.73, 0), 0.52, 0.06, "hot")
	for i in 24:
		var axes := Basis(Vector3.UP, i * TAU / 24.0)
		_frame = Transform3D(axes, CENTER)
		_box(Vector3(0, 7.727, 3.06), Vector3(0.67, 0.49, 0.41), "plate")
		_box(Vector3(0, 4.697, 3.014), Vector3(0.71, 0.45, 0.37), "paint" if i % 3 == 0 else "blue")
		_box(Vector3(0, 4.698, 3.213), Vector3(0.44, 0.17, 0.04), "void")
		_box(Vector3(0, 4.698, 3.241), Vector3(0.32, 0.06, 0.035), "amber" if i % 3 == 0 else "rim")
		_box(Vector3(0, 4.05, 2.591), Vector3(0.43, 0.195, 0.32), "iron")
		_pipe(Vector3(0, 3.92, 2.59), Vector3(0, 3.97, 2.59), 0.073, "rim")
		_pipe(Vector3(0, 4.96, 2.242), Vector3(0, 7.05, 2.242), 0.079, "bronze")
		if i % 3 != 0:
			continue
		# Eight sprung clamps and their overhead supply hoses.
		_box(Vector3(0, 6.02, 2.65), Vector3(0.51, 1.98, 0.39), "iron")
		_box(Vector3(0, 6.03, 2.878), Vector3(0.41, 1.17, 0.106), "plate")
		_box(Vector3(0, 6.03, 2.939), Vector3(0.079, 0.86, 0.024), "hot")
		for s: int in [-1, 1]:
			_box(Vector3(0, 6.02 + s * 0.923, 2.808), Vector3(0.65, 0.582, 0.665), "blue", Basis(Vector3.RIGHT, s * 0.35))
			_box(Vector3(0, 6.02 + s * 0.923, 3.163), Vector3(0.55, 0.182, 0.062), "gold")
			_pipe(Vector3(s * 0.294, 5.26, 2.69), Vector3(s * 0.294, 6.78, 2.69), 0.057, "rim")
			var previous := Vector3(s * 0.19, 7.57, 3.1)
			for j in range(1, 9):
				var u := j / 8.0
				var point := Vector3(s * 0.19, 7.57 + u * 1.26 - sin(PI * u) * 1.22, 3.1 + u * 3.17)
				_pipe(previous, point, 0.116 if s < 0 else 0.072, "iron" if s < 0 else "bronze")
				previous = point
		_pipe(Vector3(0, 7.67, 3.12), Vector3(0, 8.92, 4.61), 0.146, "plate")
		if i % 6 == 0:
			_light(Vector3(0, 5.96, 3.44), FIRE, 1.75, 4.0)
	_frame = Transform3D(Basis.IDENTITY, CENTER)
	_core_light = _light(Vector3(0, 3.44, 0), FIRE, 2.3, 7.5, true)


func _impeller() -> void:
	for i in 28:
		_frame = Transform3D(Basis(Vector3.UP, i * TAU / 28.0), Vector3.ZERO)
		var pitch := Basis(Vector3.UP, 0.43) * Basis(Vector3.BACK, 0.25)
		_box(Vector3(0, 3.935, 1.686), Vector3(0.228, 0.111, 1.578), "iron", pitch)
		_box(Vector3(0, 3.87, 1.686), Vector3(0.038, 0.024, 1.55), "bronze", pitch)
