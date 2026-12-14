extends Node3D

# All dimensions are metres. In a wall frame, +Z points into the passage.
const BAYS := [-4.5, -1.5, 1.5, 4.5]
const RIBS := [-5.86, -3.0, 0.0, 3.0, 5.86]
const SIDES := [-1.0, 1.0]
const FLOOR := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
const STEEL_SHADER := """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 paint : source_color;
uniform float metal;
uniform float gloss_roughness;
uniform float erosion;
uniform float line_power = 1.0;
varying vec3 point_ws;
varying vec3 normal_ws;

void vertex() {
    point_ws = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    normal_ws = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
    vec3 n = abs(normalize(normal_ws));
    vec2 p = n.y > max(n.x,n.z) ? point_ws.xz : (n.x > n.z ? point_ws.zy : point_ws.xy);
    vec4 clouds = texture(grain, p * 0.0067);
    vec4 speck = texture(grain, p * 0.079);
    vec4 grit = texture(grain, p * 0.71);
    float drag = texture(grain, p * vec2(0.42,0.019)).g;
    float mill = texture(grain, p * vec2(0.027,1.35)).r;
    float stain = clouds.r * 0.52 + speck.g * 0.24 + drag * 0.24;
    float chips = smoothstep(0.73,0.86, 0.37*grit.r + 0.38*speck.r + 0.25*clouds.g + 0.19*COLOR.r);
    float scuff = smoothstep(0.78,0.92, mill*0.6 + speck.a*0.4);
    float worn = clamp(erosion * (chips + 0.47*scuff),0.0,1.0);
    vec3 base = paint.rgb * (0.34 + 0.85*stain + 0.18*grit.g);
    base *= mix(vec3(0.48,0.22,0.12), vec3(1.0), smoothstep(0.26,0.52,stain));
    float runoff = smoothstep(0.62,0.83,drag*0.5 + speck.b*0.25 + clouds.r*0.25);
    base *= 1.0 - runoff * 0.66 * (1.0 - n.y);
    ALBEDO = mix(base, vec3(0.115,0.125,0.13) + COLOR.r*0.15, worn);
    METALLIC = mix(metal,0.78,worn);
    float rough = gloss_roughness + 0.29*(stain-0.5) + 0.12*(mill-0.5) - COLOR.r*0.085;
    if (point_ws.y < 0.008 && normal_ws.y > 0.9) {
        // Broken wet films catch the two rows of ceiling diffusers even without SSR.
        float film = smoothstep(0.4,0.65,clouds.b*0.56 + drag*0.22 + speck.b*0.22);
        ALBEDO *= 1.0 - 0.31*film;
        rough = mix(rough,0.135 + 0.075*grit.b,film);
        vec2 ripple = (speck.rg-0.5)*0.026 + (grit.ra-0.5)*0.023;
        NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(ripple.x,0.0,ripple.y));
        vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW,NORMAL);
        vec2 hit = point_ws.xz + ray.xz * (3.72/max(0.08,ray.y));
        float width = 0.23 + rough*0.95;
        float bar = 1.0 - smoothstep(0.03,width,abs(abs(hit.x)-1.06));
        float span = 1.0 - smoothstep(0.98,1.42,abs(mod(hit.y,3.0)-1.5));
        float fresnel = pow(1.0-clamp(ray.y,0.0,1.0),2.0);
        float alive = (1.0 - step(1.5,abs(hit.y+1.5))) * step(hit.x,0.0);
        EMISSION = vec3(0.61,0.94,0.81)*bar*span*fresnel*(0.015+0.33*film)*alive*line_power;
    }
    ROUGHNESS = clamp(rough,0.1,0.94);
}
"""

var _frame := Transform3D.IDENTITY
var _shader := Shader.new()
var _noise: ImageTexture
var _batches: Dictionary = {}
var _tube: StandardMaterial3D
var _deck_finishes: Array[ShaderMaterial] = []
var _key_light: SpotLight3D
var _emergency: OmniLight3D
var _clock := 0.0
var _outage := -1.0


func trip() -> void:
	_outage = 0.0


func _process(dt: float) -> void:
	if not visible: return
	_clock += dt
	# A failing ballast: one long sag and an uneven recovery. Its wet reflection
	# and the shadow-casting source go out with the diffuser.
	var sag := pow(maxf(0, sin(1.14 * _clock - 1.4)), 30.0)
	var voltage := 0.98 - sag * 0.65 + sin(19.0 * _clock) * 0.02
	if _outage >= 0:
		_outage += dt
		voltage *= 0.03 + 0.22 * smoothstep(1.1, 1.75, _outage)
		_emergency.light_energy = 2.4 + 1.3 * sin(_clock * 1.9)
	_key_light.light_energy = 4.6 * voltage
	_tube.emission_energy_multiplier = 2.3 * voltage
	for finish in _deck_finishes:
		finish.set_shader_parameter("line_power", voltage)


func build() -> void:
	_palette()
	_deck()
	_overhead()
	for side: float in SIDES:
		_frame = Transform3D(Basis(Vector3.BACK * side, Vector3.UP, Vector3.LEFT * side), Vector3(3.0 * side, 0, 0))
		_wall(side)
	_frame = Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(0, 0, 6))
	_bulkhead()
	_frame = Transform3D.IDENTITY
	var shell := ArrayMesh.new()
	for key: String in _batches:
		var batch: SurfaceTool = _batches[key]
		batch.index()
		batch.commit(shell)
	_batches.clear()
	var structure := MeshInstance3D.new()
	structure.name = "Transfer gallery"
	structure.mesh = shell
	add_child(structure)
	_lighting()


func _palette() -> void:
	# One small, deterministic noise tile, with four independent channels.
	var rng := RandomNumberGenerator.new()
	rng.seed = 23071
	var bytes := PackedByteArray()
	bytes.resize(256 * 256 * 4)
	for i in range(0, bytes.size(), 4):
		bytes.encode_u32(i, rng.randi())
	var image := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, bytes)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)
	_shader.code = STEEL_SHADER
	_metal("void", "10151a", 0.18, 0.78)
	_metal("seal", "252b31", 0.23, 0.63)
	_metal("iron", "414c54", 0.62, 0.43)
	_metal("slate", "61707a", 0.47, 0.46)
	_metal("armor", "859299", 0.4, 0.4)
	_metal("ivory", "c5c6b6", 0.28, 0.43, 1.5)
	_metal("chrome", "a8b3b9", 0.81, 0.28)
	_metal("bronze", "a05c37", 0.64, 0.37)
	_metal("red", "9b3523", 0.33, 0.41, 1.4)
	_metal("safety", "a27840", 0.27, 0.44, 1.85)
	_metal("ink", "171d20", 0.1, 0.59, 1.3)
	_metal("deck", "59636a", 0.55, 0.36)
	_metal("hatch", "4b565f", 0.57, 0.39)
	_glow("strip", "c3e6ce", 2.3)
	_glow("amber", "cc3914", 0.66)
	_glow("alarm", "ff1908", 1.7)
	_glow("dial", "90afa0", 0.56)


func _batch(key: String, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	_batches[key] = st


func _metal(key: String, tint: String, metallic: float, rough: float, wear := 1.0) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("grain", _noise)
	mat.set_shader_parameter("paint", Color(tint))
	mat.set_shader_parameter("metal", metallic)
	mat.set_shader_parameter("gloss_roughness", rough)
	mat.set_shader_parameter("erosion", wear)
	if key in ["deck", "hatch"]: _deck_finishes.append(mat)
	_batch(key, mat)


func _glow(key: String, tint: String, power: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.emission_enabled = true
	mat.emission = Color(tint)
	mat.emission_energy_multiplier = power
	if key == "strip": _tube = mat
	_batch(key, mat)


# Baked world-space triangles; the red vertex channel marks exposed milled edges.
func _quad(st: SurfaceTool, n: Vector3, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_normal(n)
	if (b - a).cross(c - a).dot(n) > 0.0:
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(c)
		st.add_vertex(c)
		st.add_vertex(b)
		st.add_vertex(a)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
		st.add_vertex(c)
		st.add_vertex(d)
		st.add_vertex(a)


func _b(key: String, x: float, y: float, z: float, w: float, h: float, d: float, lip := 0.0, rot := Basis.IDENTITY) -> void:
	var st: SurfaceTool = _batches[key]
	var o := _frame * Vector3(x, y, z)
	var ax := _frame.basis * rot
	var half_size := Vector3(w, h, d) * 0.5
	var r := minf(lip, half_size[half_size.min_axis_index()] * 0.96)
	var inset := half_size - Vector3.ONE * r
	for i in 3:
		var j := (i + 1) % 3
		var k := (i + 2) % 3
		var u := ax[j] * inset[j]
		var v := ax[k] * inset[k]
		st.set_color(Color.BLACK)
		for s: float in SIDES:
			var n := ax[i] * s
			var m := o + n * half_size[i]
			_quad(st, n, m-u-v, m+u-v, m+u+v, m-u+v)
		if r == 0.0:
			continue
		st.set_color(Color.WHITE)
		var a := ax[i] * inset[i]
		for s: float in SIDES:
			for t: float in SIDES:
				var mid := o + u*s + v*t
				var p := mid + ax[j]*s*r
				var q := mid + ax[k]*t*r
				_quad(st, (ax[j]*s + ax[k]*t).normalized(), p-a, p+a, q+a, q-a)
	if r == 0.0:
		return
	for sx: float in SIDES:
		for sy: float in SIDES:
			for sz: float in SIDES:
				var corner := Vector3(sx, sy, sz)
				var center := o + ax * (corner * inset)
				st.set_normal(ax * corner.normalized())
				st.add_vertex(center + ax.x*sx*r)
				if sx*sy*sz < 0.0:
					st.add_vertex(center + ax.y*sy*r)
					st.add_vertex(center + ax.z*sz*r)
				else:
					st.add_vertex(center + ax.z*sz*r)
					st.add_vertex(center + ax.y*sy*r)


func _pipe(key: String, start: Vector3, end: Vector3, radius: float, sides := 12) -> void:
	var st: SurfaceTool = _batches[key]
	var a := _frame * start
	var b := _frame * end
	var n := (b-a).normalized()
	var u := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
	var v := n.cross(u)
	var p := u
	st.set_color(Color.BLACK)
	for i in range(1, sides+1):
		var angle := TAU * i / sides
		var q := u*cos(angle) + v*sin(angle)
		var pa := a+p*radius
		var pb := b+p*radius
		var qa := a+q*radius
		var qb := b+q*radius
		st.set_normal(-n)
		st.add_vertex(a)
		st.add_vertex(pa)
		st.add_vertex(qa)
		st.set_normal(n)
		st.add_vertex(b)
		st.add_vertex(qb)
		st.add_vertex(pb)
		st.set_normal(p)
		st.add_vertex(pa)
		st.add_vertex(pb)
		st.set_normal(q)
		st.add_vertex(qb)
		st.add_vertex(qb)
		st.add_vertex(qa)
		st.set_normal(p)
		st.add_vertex(pa)
		p = q


func _bolt(x: float, y: float, z: float, radius := 0.024) -> void:
	_pipe("seal", Vector3(x,y,z-0.003), Vector3(x,y,z+0.005), radius*1.42, 8)
	_pipe("chrome", Vector3(x,y,z+0.004), Vector3(x,y,z+0.014), radius, 6)


func _print(text: String, at: Vector3, height: float, tint := "161c20") -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 82
	label.pixel_size = height / 60.0
	label.outline_size = 0
	label.modulate = Color(tint)
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.transform = _frame * Transform3D(Basis.IDENTITY, at)
	add_child(label)


func _mark(key: String, a: Vector2, b: Vector2, c: Vector2, d: Vector2, z: float) -> void:
	var st: SurfaceTool = _batches[key]
	st.set_color(Color.BLACK)
	_quad(st, _frame.basis.z, _frame*Vector3(a.x,a.y,z), _frame*Vector3(b.x,b.y,z),
		_frame*Vector3(c.x,c.y,z), _frame*Vector3(d.x,d.y,z))


func _stripes(x: float, y: float, z: float, count: int, size: float, key := "ink") -> void:
	for i in count:
		var a := Vector2(x + (i - count*0.5)*size, y-size*0.5)
		var across := Vector2(size*0.49, 0.0)
		var rise := Vector2(size*0.51, size)
		_mark(key, a, a+across, a+across+rise, a+rise, z)


func _deck() -> void:
	_frame = Transform3D(FLOOR, Vector3.ZERO)
	_b("void", 0, 0, -0.123, 6, 12, 0.13)
	for i in 8:
		var y := -5.25 + i*1.5
		_b("deck" if i%3 else "hatch", 0, y, -0.041, 2.22, 1.484, 0.082, 0.014)
		for s: float in SIDES:
			_b("hatch" if i%3 else "deck", s*2.313, y, -0.04, 1.372, 1.483, 0.08, 0.013)
			_b("safety", s*1.738, y, 0.001, 0.076, 1.455, 0.002)
			_b("safety", s*1.815, y, 0.001, 0.014, 1.455, 0.002)
			_b("iron", s*2.465, y, 0.001, 0.025, 1.453, 0.002)
			for t: float in SIDES:
				var p := y+t*0.647
				_b("seal", s*0.94, p, 0.0005, 0.194, 0.054, 0.001)
				_b("iron", s*0.94, p, 0.0015, 0.12, 0.023, 0.001)
				_b("seal", s*2.065, p, 0.0005, 0.28, 0.029, 0.001)
				_b("seal", s*1.054, y+t*0.53, 0.001, 0.035, 0.035, 0.002)
			if i%2 == 0:
				_stripes(s*2.154, y+0.49, 0.0025, 5, 0.106, "safety")
	for s: float in SIDES:
		# Twin drainage channels: longitudinal stringers below the transverse teeth.
		for x: float in [1.148, 1.587]:
			_b("iron", s*x, 0, -0.037, 0.057, 12, 0.076, 0.007)
			_b("chrome", s*x, 0, 0.002, 0.013, 12, 0.002)
		for j in 3:
			_b("iron", s*(1.244+j*0.122), 0, -0.039, 0.014, 12, 0.038)
		for j in 120:
			_b("slate" if j%15 else "chrome", s*1.368, -5.95+j*0.1, -0.014, 0.386, 0.037 if j%15 else 0.067, 0.025)
		for y: float in BAYS:
			_b("seal", s*1.025, y, 0.001, 0.089, 0.36, 0.002)
			_b("amber", s*1.025, y, 0.003, 0.024, 0.228, 0.002)
	# Broken alignment chevrons painted onto the approach plates.
	for y: float in [-2.3, 2.15, 4.98]:
		for s: float in SIDES:
			_mark("ivory", Vector2(s*0.04,y), Vector2(s*0.36,y-0.18),
				Vector2(s*0.36,y-0.08), Vector2(s*0.04,y+0.1), 0.002)
	_frame = Transform3D.IDENTITY


func _overhead() -> void:
	_b("void", 0, 4.07, 0, 6, 0.14, 12)
	for z: float in BAYS:
		_b("iron", 0, 3.957, z, 1.55, 0.12, 2.825, 0.037)
		_b("seal", 0, 3.875, z, 1.315, 0.073, 2.49, 0.028)
		_b("hatch", 0, 3.831, z, 1.205, 0.073, 1.53, 0.022)
		_b("iron", 0, 3.788, z, 0.82, 0.027, 1.185, 0.011)
		for s: float in SIDES:
			for i in 6:
				_b("slate", 0, 3.814, z+s*(0.835+i*0.068), 1.105, 0.048, 0.023)
			_b("slate", s*0.67, 3.858, z, 0.046, 0.144, 2.52, 0.01)
			_b("seal", s*1.06, 3.877, z, 0.607, 0.244, 2.774, 0.035)
			_b("slate", s*1.06, 3.766, z, 0.524, 0.106, 2.57, 0.025)
			_b("void", s*1.06, 3.711, z, 0.395, 0.036, 2.39, 0.011)
			for t: float in SIDES:
				var x := s*1.06+t*0.088
				for f: float in SIDES:
					var tube_key := "seal"
					if z == -1.5 and s < 0 and (t < 0 or f > 0): tube_key = "strip"
					if z == 4.5 and s > 0 and t > 0: tube_key = "dial"
					_b(tube_key, x, 3.682, z+f*0.574, 0.136, 0.045, 1.09, 0.014)
				_b("iron", s*1.06, 3.694, z+t*1.158, 0.415, 0.08, 0.064, 0.009)
			_b("iron", s*1.06, 3.69, z, 0.433, 0.081, 0.043, 0.008)
			# Exposed utility runs and a perforated cable tray outside each light well.
			_b("iron", s*2.21, 3.937, z, 1.52, 0.136, 2.85, 0.028)
			for i in 4:
				var x := s*(1.487+i*0.142)
				var r := 0.06 if i == 1 else 0.043
				_pipe("bronze" if i == 1 else "slate", Vector3(x,3.756,z-1.41), Vector3(x,3.756,z+1.41), r)
				for t: float in SIDES:
					_pipe("seal", Vector3(x,3.756,z+t*0.91), Vector3(x,3.756,z+t*0.98), r+0.015)
			for t: float in SIDES:
				_b("slate", s*1.695, 3.672, z+t*0.946, 0.613, 0.048, 0.091, 0.009)
			_b("seal", s*2.231, 3.792, z, 0.411, 0.208, 2.74, 0.034)
			for i in 17:
				_b("iron", s*2.231, 3.667, z-1.2+i*0.15, 0.378, 0.056, 0.059)
	for z: float in RIBS:
		_b("seal", 0, 3.822, z, 5.91, 0.36, 0.27, 0.027)
		_b("slate", 0, 3.711, z, 4.46, 0.205, 0.218, 0.022)
		_b("iron", 0, 3.598, z, 3.91, 0.056, 0.142, 0.012)
		_b("armor", 0, 3.588, z, 0.539, 0.114, 0.195, 0.017)
		for s: float in SIDES:
			_b("safety", s*0.194, 3.528, z, 0.057, 0.009, 0.146)


func _wall(side: float) -> void:
	_b("seal", 0, 2, -0.07, 12, 4, 0.14)
	for i in BAYS.size():
		var bay: float = BAYS[i]
		var x := bay * side
		_b("void", x, 1.743, 0.018, 2.847, 2.24, 0.05)
		_b("iron", x, 2.814, 0.125, 2.824, 0.184, 0.268, 0.022)
		_b("armor", x, 2.798, 0.255, 2.588, 0.083, 0.052, 0.012)
		_b("seal", x, 2.764, 0.287, 1.607, 0.102, 0.085, 0.017)
		_b("alarm" if i == 0 and side > 0 else "seal", x, 2.727, 0.329, 1.419, 0.033, 0.032, 0.006)
		for t: float in SIDES:
			_b("slate", x+t*1.188, 2.805, 0.303, 0.175, 0.136, 0.081, 0.012)
			_b("iron", x+t*0.65, 3.393, 0.041, 1.269, 0.879, 0.094, 0.025)
			_b("seal", x+t*0.845, 3.29, 0.144, 0.136, 0.795, 0.144, 0.018)
		for j in 3:
			var y := 3.012+j*0.186
			var r := 0.082 if j == 1 else 0.054
			var line := "bronze" if j == 0 else ("iron" if j == 1 else "chrome")
			_pipe(line, Vector3(x-1.4,y,0.219), Vector3(x+1.4,y,0.219), r, 16)
			for t: float in SIDES:
				_pipe("slate", Vector3(x+t*0.773,y,0.219), Vector3(x+t*0.911,y,0.219), r+0.013)
				_pipe("seal", Vector3(x+t*0.812,y,0.219), Vector3(x+t*0.868,y,0.219), r+0.021)
		_b("slate", x, 3.611, 0.172, 2.76, 0.184, 0.307, 0.019)
		_b("seal", x, 3.596, 0.334, 2.34, 0.071, 0.035)
		_baseboard(x)
		if (side < 0 and i == 1) or (side > 0 and i == 0):
			_sector(x)
		elif (side > 0 and i == 1) or (side < 0 and i == 3):
			_pump_bank(x)
		else:
			_lockers(x, side)
	for z: float in RIBS:
		_rib(z*side)


func _baseboard(x: float) -> void:
	_b("iron", x, 0.367, 0.131, 2.85, 0.734, 0.274, 0.034)
	_b("seal", x, 0.115, 0.281, 2.756, 0.223, 0.124, 0.021)
	_b("slate", x, 0.063, 0.342, 2.726, 0.076, 0.081, 0.015)
	_b("seal", x, 0.44, 0.27, 2.563, 0.36, 0.047, 0.012)
	for s: float in SIDES:
		_b("void", x+s*0.762, 0.44, 0.295, 0.917, 0.283, 0.014)
		for j in 6:
			_b("slate", x+s*0.762, 0.327+j*0.045, 0.306, 0.912, 0.018, 0.041, 0.0, Basis(Vector3.RIGHT, -0.38))
		_b("iron", x+s*0.772, 0.44, 0.334, 0.04, 0.312, 0.031)
	_b("slate", x, 0.429, 0.317, 0.545, 0.346, 0.09, 0.025)
	_b("seal", x, 0.395, 0.364, 0.443, 0.221, 0.064, 0.013)
	_b("amber", x, 0.371, 0.396, 0.368, 0.081, 0.02, 0.005)
	for j in 4:
		_b("iron", x-0.146+0.097*j, 0.374, 0.406, 0.012, 0.114, 0.016)
	_b("iron", x, 0.684, 0.316, 2.611, 0.122, 0.097, 0.017)
	_b("chrome", x, 0.732, 0.365, 2.465, 0.022, 0.013)


func _rib(x: float) -> void:
	_b("seal", x, 1.905, 0.175, 0.28, 3.81, 0.35, 0.021)
	_b("slate", x, 1.674, 0.316, 0.235, 3.281, 0.181, 0.024)
	_b("iron", x, 1.668, 0.408, 0.136, 2.551, 0.047, 0.009)
	_b("seal", x, 1.67, 0.433, 0.052, 2.315, 0.009)
	for y: float in [0.417, 2.797]:
		_b("armor", x, y, 0.365, 0.258, 0.567, 0.201, 0.026)
		for s: float in SIDES:
			_bolt(x, y+s*0.19, 0.466)
		_b("safety", x, y-0.025, 0.469, 0.237, 0.134, 0.009)
		_stripes(x, y-0.025, 0.475, 2, 0.112)
	_b("iron", x, 0.104, 0.352, 0.279, 0.208, 0.283, 0.021)
	_b("slate", x, 1.517, 0.414, 0.174, 0.532, 0.086, 0.014)
	_b("seal", x, 1.517, 0.454, 0.115, 0.461, 0.025)
	for j in 3:
		_b("alarm", x, 1.386+j*0.126, 0.47, 0.046, 0.103, 0.013, 0.004)
	# Sloping haunch joins the column to the cross beam.
	var slope := Basis(Vector3.RIGHT, PI*0.25)
	_b("iron", x, 3.411, 0.554, 0.278, 1.135, 0.379, 0.029, slope)
	_b("armor", x, 3.272, 0.69, 0.215, 0.967, 0.093, 0.018, slope)
	_b("seal", x, 3.234, 0.728, 0.111, 0.602, 0.028, 0.009, slope)
	for j in 5:
		_b("slate", x, 3.068+j*0.074, 0.584+j*0.074, 0.112, 0.033, 0.043, 0.004, slope)


func _sector(x: float) -> void:
	_b("iron", x, 1.733, 0.097, 2.689, 1.967, 0.162, 0.039)
	_b("seal", x, 1.733, 0.175, 2.566, 1.859, 0.09, 0.027)
	_b("safety", x, 1.733, 0.22, 2.483, 1.781, 0.06, 0.022)
	_b("ink", x, 2.235, 0.251, 2.276, 0.022, 0.005)
	_b("ink", x, 1.002, 0.251, 2.276, 0.049, 0.005)
	_print("S E C T O R", Vector3(x-0.444,2.416,0.256), 0.171)
	_stripes(x+0.708, 2.412, 0.255, 4, 0.154)
	# The stencil's bridges, chopped corners and flag are actual painted polygons.
	var a := x-0.429
	var cy := 1.634
	for s: float in SIDES:
		for t: float in SIDES:
			_mark("ink", Vector2(a+s*0.488,cy+t*0.017), Vector2(a+s*0.244,cy+t*0.017),
				Vector2(a+s*0.244,cy+t*0.288), Vector2(a+s*0.488,cy+t*0.389), 0.254)
			_mark("ink", Vector2(a+s*0.488,cy+t*0.389), Vector2(a+s*0.244,cy+t*0.288),
				Vector2(a+s*0.193,cy+t*0.339), Vector2(a+s*0.345,cy+t*0.532), 0.254)
		_mark("ink", Vector2(a-0.345,cy+s*0.532), Vector2(a+0.345,cy+s*0.532),
			Vector2(a+0.193,cy+s*0.339), Vector2(a-0.193,cy+s*0.339), 0.254)
		for t: float in SIDES:
			_bolt(x+s*1.159, 1.733+t*0.796, 0.25, 0.016)
	_b("ink", x+0.675, 1.634, 0.252, 0.286, 1.064, 0.004)
	_mark("ink", Vector2(x+0.532,2.166), Vector2(x+0.532,1.862),
		Vector2(x+0.228,1.692), Vector2(x+0.228,1.957), 0.254)
	_b("ink", x+0.675, 1.189, 0.255, 0.644, 0.174, 0.003)


func _pump_bank(x: float) -> void:
	for i in 13:
		_b("iron", x-1.2+0.2*i, 1.722, 0.064, 0.054, 1.952, 0.051)
	for y: float in [0.886, 2.527]:
		_pipe("slate", Vector3(x-1.359,y,0.165), Vector3(x+1.359,y,0.165), 0.088)
		for j in 5:
			var c := x-1.12+0.56*j
			_pipe("iron", Vector3(c-0.043,y,0.165), Vector3(c+0.043,y,0.165), 0.115)
	for j in 3:
		var a := x-0.991+j*0.491
		_pipe("bronze", Vector3(a,0.881,0.185), Vector3(a,2.524,0.185), 0.081)
		_pipe("iron", Vector3(a,1.193,0.208), Vector3(a,2.236,0.208), 0.169, 20)
		_pipe("ivory" if j != 1 else "red", Vector3(a,1.367,0.208), Vector3(a,2.067,0.208), 0.172, 20)
		for s: float in SIDES:
			var y := 1.715+s*0.491
			_pipe("chrome", Vector3(a,y-0.039,0.208), Vector3(a,y+0.039,0.208), 0.185, 20)
			_pipe("slate", Vector3(a,y+s*0.041,0.208), Vector3(a,y+s*0.114,0.208), 0.133)
			_pipe("seal", Vector3(a,y+s*0.128,0.185), Vector3(a,y+s*0.177,0.185), 0.098)
			_pipe("seal", Vector3(a,1.718+s*0.283,0.208), Vector3(a,1.718+s*0.302,0.208), 0.174, 20)
		_b("iron", a, 1.725, 0.366, 0.134, 0.452, 0.077, 0.013)
		_b("void", a, 1.725, 0.405, 0.082, 0.366, 0.011)
		for k in 7-j*2:
			_b("alarm" if j == 1 else "dial", a, 1.592+k*0.044, 0.416, 0.048, 0.028, 0.009)
	for j in 4:
		var a := x+0.387+j*0.232
		_pipe("bronze" if j%2 else "slate", Vector3(a,0.771,0.185), Vector3(a,2.683,0.185), 0.054)
		for y: float in [1.076, 2.356]:
			_pipe("chrome", Vector3(a,y-0.048,0.185), Vector3(a,y+0.048,0.185), 0.069)
	_b("iron", x+0.791, 1.771, 0.218, 0.829, 1.033, 0.242, 0.025)
	_b("armor", x+0.791, 1.771, 0.333, 0.747, 0.939, 0.097, 0.021)
	_b("seal", x+0.791, 1.945, 0.385, 0.603, 0.397, 0.051, 0.014)
	_b("void", x+0.791, 1.945, 0.409, 0.52, 0.321, 0.012)
	for i in 12:
		var h := 0.06+0.091*absf(sin(i*1.25))
		_b("dial" if i < 9 else "alarm", x+0.594+0.036*i, 1.839+h*0.5, 0.417, 0.023, h, 0.005)
	_b("dial", x+0.713, 2.047, 0.418, 0.266, 0.013, 0.007)
	for j in 3:
		var a := x+0.59+0.201*j
		_pipe("iron", Vector3(a,1.555,0.375), Vector3(a,1.555,0.419), 0.075)
		_pipe("alarm" if j == 0 else "seal", Vector3(a,1.555,0.419), Vector3(a,1.555,0.441), 0.047)
	for y: float in [1.058, 2.407]:
		_pipe("safety", Vector3(x-1.187,y,0.449), Vector3(x+1.187,y,0.449), 0.028)
		for s: float in SIDES:
			_b("iron", x+s*1.208, y, 0.269, 0.073, 0.109, 0.412, 0.017)


func _lockers(x: float, side: float) -> void:
	# Inset filter doors with a black equipment spine and an interrupted datum stripe.
	for s: float in SIDES:
		var a := x+s*0.744
		_b("iron", a, 1.725, 0.103, 1.129, 1.941, 0.186, 0.037)
		_b("slate", a, 1.721, 0.183, 1.044, 1.824, 0.111, 0.035)
		_b("armor", a, 1.876, 0.239, 0.932, 1.367, 0.071, 0.024)
		_b("red", a, 1.521, 0.276, 0.923, 0.193, 0.006)
		_b("ivory", a, 1.389, 0.276, 0.923, 0.031, 0.006)
		_b("seal", a, 2.173, 0.279, 0.75, 0.514, 0.035, 0.016)
		_b("void", a, 2.173, 0.297, 0.68, 0.432, 0.011)
		for i in 7:
			_b("iron", a, 2.005+i*0.056, 0.311, 0.676, 0.025, 0.056, 0.0, Basis(Vector3.RIGHT, -0.47))
		for t: float in SIDES:
			_bolt(a+t*0.378, 1.289, 0.277, 0.017)
			_b("iron", a+s*0.504, 1.78+t*0.419, 0.268, 0.101, 0.173, 0.081, 0.009)
		_b("seal", a, 1.013, 0.237, 0.806, 0.159, 0.045, 0.011)
		_b("chrome", a, 1.036, 0.265, 0.448, 0.044, 0.038, 0.008)
		_b("seal", a-s*0.339, 1.765, 0.283, 0.083, 0.259, 0.031, 0.01)
		_b("chrome", a-s*0.339, 1.765, 0.315, 0.03, 0.183, 0.054, 0.007)
		for k in 3:
			var px := a+side*(k*0.133-0.14)
			var shift := -side*0.066
			_mark("ivory", Vector2(px,1.59), Vector2(px-shift,1.59), Vector2(px,1.521), Vector2(px+shift,1.521), 0.281)
			_mark("ivory", Vector2(px,1.452), Vector2(px-shift,1.452), Vector2(px,1.521), Vector2(px+shift,1.521), 0.281)
	_b("iron", x, 1.737, 0.143, 0.273, 1.912, 0.26, 0.02)
	_b("seal", x, 1.717, 0.275, 0.178, 1.646, 0.051, 0.011)
	for j in 3:
		_b("amber" if j == 0 else "red", x, 2.234-j*0.086, 0.309, 0.106, 0.052, 0.017)
	_b("safety", x, 1.556, 0.311, 0.156, 0.269, 0.029, 0.009)
	_b("iron", x, 1.556, 0.347, 0.065, 0.182, 0.078, 0.012)


func _bulkhead() -> void:
	_b("iron", 0, 2, -0.073, 6, 4, 0.146)
	_b("seal", 0, 1.871, 0.036, 2.845, 3.676, 0.089, 0.032)
	_b("slate", 0, 1.972, 0.078, 2.672, 2.867, 0.114, 0.033)
	_b("iron", 0, 1.955, 0.128, 2.489, 2.502, 0.077, 0.028)
	# Closed exhaust plenum, with impeller, guard rings and a fixed wire screen.
	_pipe("chrome", Vector3(0,1.956,0.161), Vector3(0,1.956,0.206), 1.181, 48)
	_pipe("seal", Vector3(0,1.956,0.204), Vector3(0,1.956,0.227), 1.143, 48)
	_pipe("safety", Vector3(0,1.956,0.224), Vector3(0,1.956,0.231), 1.076, 48)
	_pipe("void", Vector3(0,1.956,0.23), Vector3(0,1.956,0.235), 1.04, 48)
	for i in 12:
		var a := TAU*i/12.0
		var x := cos(a)
		var y := sin(a)
		_bolt(x*1.109, 1.956+y*1.109, 0.227)
		_b("iron", x*0.59, 1.956+y*0.59, 0.249, 0.797, 0.228, 0.037, 0.009, Basis(Vector3.BACK, a+0.299)*Basis(Vector3.RIGHT, 0.238))
	for i in range(-10,11):
		var offset := i*0.098
		var span := 2.0*sqrt(1.086-offset*offset)
		_b("iron", offset, 1.956, 0.31, 0.013, span, 0.017)
		_b("slate", 0, 1.956+offset, 0.322, span, 0.014, 0.017)
	for i in 4:
		_b("seal", 0, 1.956, 0.336+i*0.002, 2.129, 0.045, 0.024, 0.005, Basis(Vector3.BACK, (i+0.5)*PI/4.0))
	_pipe("slate", Vector3(0,1.956,0.279), Vector3(0,1.956,0.363), 0.305, 24)
	_pipe("iron", Vector3(0,1.956,0.362), Vector3(0,1.956,0.388), 0.249, 24)
	_pipe("safety", Vector3(0,1.956,0.387), Vector3(0,1.956,0.396), 0.147, 8)
	for s: float in SIDES:
		_b("slate", s*1.463, 1.781, 0.127, 0.128, 3.562, 0.256, 0.019)
		_b("void", s*2.031, 1.828, 0.031, 0.966, 3.419, 0.081, 0.019)
		for i in 4:
			var x := s*(1.666+i*0.235)
			var r := 0.097 if i%2 == 0 else 0.068
			_pipe("bronze" if i == 1 else "slate", Vector3(x,0.143,0.199), Vector3(x,3.572,0.199), r, 16)
			for y: float in [0.671, 1.278, 2.531, 3.178]:
				_pipe("seal", Vector3(x,y-0.047,0.199), Vector3(x,y+0.047,0.199), r+0.016)
		for y: float in [0.682, 3.166]:
			_b("iron", s*2.024, y, 0.323, 1.061, 0.116, 0.065, 0.015)
		_b("slate", s*2.021, 1.876, 0.324, 0.935, 0.756, 0.114, 0.022)
		_b("seal", s*2.021, 1.872, 0.386, 0.816, 0.633, 0.031, 0.011)
		_b("alarm", s*2.021, 2.058, 0.414, 0.617, 0.063, 0.025, 0.005)
		_print("EXHAUST", Vector3(s*2.021,1.847,0.41), 0.095, "e3e2ce")
		_stripes(s*2.021, 1.679, 0.41, 7, 0.087, "safety")
	_b("iron", 0, 0.23, 0.18, 5.143, 0.46, 0.367, 0.031)
	_b("safety", 0, 0.271, 0.368, 2.56, 0.177, 0.018, 0.007)
	_stripes(0, 0.271, 0.38, 16, 0.154)


func _lighting() -> void:
	# The offset keys cast across the ribs. Smaller practicals supply local spill.
	_key_light = _key(Vector3(-1.055,3.602,-1.72), Vector3(-0.54,0,-1.05), Color("b2d0c2"), 4.6)
	_key(Vector3(1.06,3.602,4.47), Vector3(-2.17,0.48,1.32), Color("77999a"), 2.8)
	_emergency = _spill(Vector3(1.65,2.5,-4.54), Color("ff1c09"), 2.2, 4.85)
	_spill(Vector3(-1.95,0.45,2.05), Color("b32b0f"), 1.12, 2.45)
	_spill(Vector3(-2.16,1.81,-1.68), Color("cfac88"), 0.58, 1.9)
	_spill(Vector3(-0.9,0.54,-5.53), Color("ec330b"), 0.8, 2.13)


func _key(at: Vector3, aim: Vector3, tint: Color, energy: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.position = at
	light.basis = Basis.looking_at(aim-at, Vector3.UP)
	light.light_color = tint
	light.light_energy = energy
	light.light_volumetric_fog_energy = 1.7
	light.light_size = 0.156
	light.spot_range = 6.9
	light.spot_angle = 36.0
	light.spot_angle_attenuation = 0.78
	light.spot_attenuation = 0.81
	light.shadow_enabled = true
	light.shadow_bias = 0.035
	light.shadow_normal_bias = 0.64
	add_child(light)
	return light


func _spill(at: Vector3, tint: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = energy
	light.light_volumetric_fog_energy = 0.39
	light.omni_range = reach
	light.omni_attenuation = 1.32
	light.light_specular = 0.64
	add_child(light)
	return light
