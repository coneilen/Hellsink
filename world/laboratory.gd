extends Node3D

# The lab kit uses metres and world coordinates. In a fixture frame +Z faces the aisle.
const SIDES := [-1.0, 1.0]
const PARTITION := -63.5
const SURGICAL := Color("b9d7bc")
const PAINT := {
	"seal": Color("12191b"), "iron": Color("374349"), "steel": Color("778481"),
	"chrome": Color("aeb9b7"), "enamel": Color("bdbfae"), "scrub": Color("537876"),
	"copper": Color("995437"), "ochre": Color("c28c42"), "rubber": Color("262b29"),
	"blood": Color("730e09"), "pad": Color("818575")
}

var _solid: Callable
var _frame := Transform3D.IDENTITY
var _rng := RandomNumberGenerator.new()
var _box := BoxMesh.new()
var _pipe_mesh := CylinderMesh.new()
var _tank_mesh := CylinderMesh.new()
var _sphere := SphereMesh.new()
var _quad := QuadMesh.new()
var _materials := {}
var _batches := {}
var _shards := SurfaceTool.new()
var _failing: SpotLight3D
var _clock := 0.0


func build(solid: Callable) -> void:
	_solid = solid
	_rng.seed = 81753
	for tube: CylinderMesh in [_pipe_mesh, _tank_mesh]:
		tube.top_radius = 0.5
		tube.bottom_radius = 0.5
		tube.height = 1.0
		tube.rings = 0
	_pipe_mesh.radial_segments = 10
	_tank_mesh.radial_segments = 40
	_sphere.radial_segments = 16
	_sphere.rings = 9
	_quad.size = Vector2.ONE
	_palette()
	_shell()
	_observation()
	_flush()

	# Receiving and dissection. The sight line through the broken window ends at 23.
	_bench(-1, -59.4)
	_bench(1, -54.1)
	_gurney(Vector3(-4.8, 0, -54.8), -0.22, false)
	_gurney(Vector3(3.8, 0, -58.7), 0.19, true)
	_stool(Vector3(5.23, 0, -58.1), 0.8)
	_stool(Vector3(-6.53, 0, -57.95), -0.4)
	_tank(Vector3(-3.85, 0, -61.0), 0.52, 21)
	_surgery_lamp(Vector3(3.63, 3.24, -58.4), Vector3(2.93, 0.65, -58.83), true)
	_spill(Vector3(0, 2.37, -50.91), Color("a6bdb3"), 1.25, 4.15)
	_spill(Vector3(-4.7, 2.8, -54.6), SURGICAL, 2.4, 5.1)
	_spill(Vector3(0, 3.08, -62.3), Color("91b8af"), 1.85, 4.6)
	_flush()

	# The empty transverse bay at -70 is reserved for the quarantine station.
	_bench(-1, -66.35)
	_bench(1, -74.45)
	_tank(Vector3(6.12, 0, -66.62), -0.97, 23)
	_tank(Vector3(3.95, 0, -74.45), -0.59, 24)
	_tank(Vector3(-3.95, 0, -74.45), 0.53, 25)
	_gurney(Vector3(-6.78, 0, -74.1), -0.32, true)
	_stool(Vector3(6.14, 0, -72.72), -1.04)
	_surgery_lamp(Vector3(-4.21, 3.69, -69.45), Vector3(-5.16, 0, -70.09), false)
	_spill(Vector3(0.62, 3.3, -68.4), Color("8ca79f"), 1.42, 5.5)
	_spill(Vector3(0, 2.81, -76.67), Color("c54929"), 2.35, 4.8)
	_flush()
	_solid = Callable()


func _process(delta: float) -> void:
	if not visible or not _failing:
		return
	_clock += delta
	var dip := pow(maxf(0.0, sin(1.07 * _clock - 1.4)), 24.0)
	var voltage := 0.97 + 0.03 * sin(36.0 * _clock) - dip * (0.62 + 0.29 * sin(51.0 * _clock))
	_failing.light_energy = 7.8 * voltage
	_materials.ballast.emission_energy_multiplier = 3.2 * voltage


func _shader(key: String, code: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	_materials[key] = mat
	return mat


func _glow(key: String, color: Color, energy: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	_materials[key] = mat


func _palette() -> void:
	_glow("ballast", SURGICAL, 3.2)
	_glow("tube", SURGICAL, 1.85)
	_glow("pilot", Color("fc4315"), 1.4)
	_glow("sodium", Color("ff9a34"), 2.1)
	var grain := NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.seed = 6142
	noise.frequency = 0.049
	grain.seamless = true
	grain.noise = noise
	var metal := _shader("metal", """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 face;
varying vec2 finish;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = abs(MODEL_NORMAL_MATRIX * NORMAL);
	finish = INSTANCE_CUSTOM.xy;
}
void fragment() {
	vec2 uv = face.y > max(face.x,face.z) ? p.xz : (face.x > face.z ? p.zy : p.xy);
	float pit = texture(grain,uv*0.94).r;
	float drip = texture(grain,uv*vec2(0.24,0.022)).r;
	float dirt = texture(grain,uv*0.061).r;
	float rot = smoothstep(0.59,0.72,drip*0.41+dirt*0.36+pit*0.23);
	vec3 coat = COLOR.rgb*(0.31+0.61*pit+0.44*dirt)*(0.65+0.35*smoothstep(0.0,0.67,p.y));
	ALBEDO = mix(coat,vec3(0.087,0.024,0.009)*pit,rot);
	ROUGHNESS = clamp(finish.y+0.3*(pit-0.5)+0.29*rot,0.105,0.94);
	METALLIC = finish.x*(1.0-rot);
}
""")
	metal.set_shader_parameter("grain", grain)
	# A wet, irregular drag trail runs off the table, through the lock and up to the gate.
	var deck := _shader("deck", """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec2 p;
void vertex(){ p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz; }
void fragment(){
	float grit = texture(grain,p*0.81).r;
	float cloud = texture(grain,p*0.074).r;
	float wipe = texture(grain,p*vec2(0.53,0.063)).r;
	vec2 edge = 0.5-abs(fract(p+0.5)-0.5);
	float joint = smoothstep(0.002,0.013,min(edge.x,edge.y));
	float line = abs(abs(p.x)-1.84);
	float cross_line = abs(abs(p.y+70.0)-1.12);
	float lane = min(max(line,1.12-abs(p.y+70.0)),max(cross_line,1.84-abs(p.x)));
	float paint = (1.0-smoothstep(0.037,0.048,lane))*smoothstep(0.27,0.57,grit);
	vec3 tile = mix(vec3(0.071,0.098,0.096),vec3(0.64,0.58,0.37),paint);
	tile *= 0.41+cloud*0.64+grit*0.4;
	float depth = -p.y;
	float track = 3.72*(1.0-smoothstep(58.2,63.2,depth))+0.51*sin(depth*0.98);
	float width = smoothstep(55.4,76.0,depth);
	float smear = abs(p.x-track+0.32*(cloud-0.5));
	float drag = (0.28+0.86*width-smear)*0.44+wipe*0.68+grit*0.32;
	float trail = smoothstep(0.72,0.8,drag)*smoothstep(57.3,58.7,depth);
	float pool = min(length((p-vec2(-5.1,-74.3))*vec2(0.54,0.76)),length((p-vec2(3.7,-58.6))*vec2(1.0,0.64)));
	float blood = max(trail,1.0-smoothstep(0.8,0.89,pool+0.75*(cloud-0.5)+0.4*(grit-0.5)));
	ALBEDO = mix(tile,vec3(0.17,0.005,0.003)*(0.19+wipe),blood)*(0.18+0.82*joint);
	METALLIC = 0.24*(1.0-blood);
	ROUGHNESS = mix(0.44-0.28*cloud+0.09*grit,0.105+grit*0.09,blood);
	NORMAL_MAP = vec3(vec2(0.5)+(grit-0.5)*0.047+sign(fract(p+0.5)-0.5)*0.18*(1.0-smoothstep(vec2(0.0),vec2(0.027),edge)),1.0);
}
""")
	deck.set_shader_parameter("grain", grain)
	_shader("trace", """
shader_type spatial;
render_mode unshaded;
varying float phase;
void vertex(){ phase = MODEL_MATRIX[3].z*3.21; }
void fragment(){
	float t = TIME+phase;
	vec2 q = UV-0.5;
	q *= 1.0+dot(q,q)*0.23;
	float fault = pow(max(0.0,sin(t*0.79)),15.0);
	float x = q.x+fault*0.12*sin(floor(q.y*78.0)*1.7+floor(t*23.0));
	float u = fract(x*2.4+0.21)-0.5;
	float y = (0.31*exp(-u*u*850.0)-0.11*exp(-pow(abs(u+0.059)*21.0,2.0))+0.04*sin(u*13.0))*(1.0-fault);
	float sweep = fract(t*0.44-x);
	float beam = exp(-abs(q.y+y)*110.0)*(0.19+2.6*exp(-sweep*3.9));
	float grid = step(0.945,max(fract(x*12.0),fract(q.y*9.0)));
	float raster = 0.8+0.2*sin(UV.y*295.0);
	ALBEDO = vec3(0.29,1.0,0.59)*(0.046+beam+0.08*grid)*raster*(1.0-fault*0.86);
}
""")
	# The far side of the jar is an opaque luminous backing. Only the near glass blends,
	# so limbs and umbilicals always silhouette correctly through the curved surface.
	var brine := _shader("brine", """
shader_type spatial;
render_mode cull_front, unshaded;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
void fragment(){
	float mote = texture(grain, UV*vec2(0.84,0.47)+vec2(0.0,TIME*0.012)).r;
	float radiance = 0.45+0.43*mote+0.95*pow(abs(UV.y-0.5)*2.0,4.0);
	ALBEDO = vec3(1.27,0.335,0.035)*radiance;
}
""")
	brine.set_shader_parameter("grain", grain)
	var glass := _shader("glass", """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
void fragment(){
	float f = pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),2.3);
	float film = texture(grain,UV*vec2(2.6,0.13)).r;
	vec2 q = UV*vec2(54.0,21.0);
	q.y += TIME*(0.64+0.44*sin(floor(q.x)*31.4));
	float bubble = (1.0-smoothstep(0.033,0.068,length(fract(q)-0.5)))*step(0.83,sin(dot(floor(q),vec2(43.2,113.1))));
	ALBEDO = vec3(0.4,0.27,0.09);
	EMISSION = vec3(1.0,0.56,0.18)*(0.19+f*0.72+bubble);
	ROUGHNESS = 0.14;
	ALPHA = clamp(0.066+0.66*f+0.25*smoothstep(0.55,0.83,film)+bubble,0.0,1.0);
}
""")
	glass.set_shader_parameter("grain", grain)
	_shader("tissue", """
shader_type spatial;
render_mode world_vertex_coords;
varying vec3 p;
void vertex(){
	p = VERTEX;
	float t = TIME*0.78+floor(-p.z/4.0);
	VERTEX.x += 0.052*sin(t+p.y*1.87);
	VERTEX.y += 0.043*cos(t*1.36+p.y);
	VERTEX.z += 0.032*sin(t*1.42+p.y*0.53);
}
void fragment(){
	float vein = sin(p.y*46.0+sin(p.z*33.0)+sin(p.x*23.0));
	float edge = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.4);
	ALBEDO = vec3(0.056,0.013,0.007)*(0.74+0.25*vein);
	EMISSION = vec3(0.42,0.079,0.005)*(0.051+edge*(0.54+0.17*vein));
	ROUGHNESS = 0.35;
}
""")
	_shards.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shards.set_material(_shader("shard", """
shader_type spatial;
render_mode cull_disabled;
void fragment(){
	float edge = 1.0-smoothstep(0.004,0.017,min(UV.x,min(UV.y,1.0-UV.x-UV.y)));
	ALBEDO = vec3(0.16,0.37,0.34);
	EMISSION = vec3(0.18,0.34,0.29)*edge;
	ROUGHNESS = 0.12;
	ALPHA = 0.2+0.64*edge+0.14*(1.0-abs(dot(NORMAL,VIEW)));
}
"""))


# Pack all the painted finishes into one draw per primitive, with per-instance
# pigment, metalness and roughness. Separate room batches keep culling local.
func _part(mesh: Mesh, key: String, at: Vector3, size: Vector3, axes := Basis.IDENTITY) -> void:
	var group := "metal" if PAINT.has(key) else key
	if not _batches.has(mesh):
		_batches[mesh] = {}
	if not _batches[mesh].has(group):
		_batches[mesh][group] = []
	var scaled := Basis(axes.x * size.x, axes.y * size.y, axes.z * size.z)
	_batches[mesh][group].append([_frame * Transform3D(scaled, at), key])


func _flush() -> void:
	for mesh: Mesh in _batches:
		for group: String in _batches[mesh]:
			var parts: Array = _batches[mesh][group]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = group == "metal"
			mm.use_custom_data = mm.use_colors
			mm.mesh = mesh
			mm.instance_count = parts.size()
			for i in parts.size():
				mm.set_instance_transform(i, parts[i][0])
				if mm.use_colors:
					var key: String = parts[i][1]
					var tint: Color = PAINT[key]
					var finish := Color(0.28, 0.45, 0.0)
					if key in ["iron", "steel", "chrome", "copper"]:
						finish = Color(0.68, 0.28, 0.0)
					elif key == "blood":
						finish = Color(0.02, 0.16, 0.0)
					mm.set_instance_color(i, tint.srgb_to_linear())
					mm.set_instance_custom_data(i, finish)
			var batch := MultiMeshInstance3D.new()
			batch.multimesh = mm
			batch.material_override = _materials[group]
			if group not in ["metal", "tissue"]:
				batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(batch)
	_batches.clear()


func _b(key: String, x: float, y: float, z: float, w: float, h: float, d: float, axes := Basis.IDENTITY) -> void:
	_part(_box, key, Vector3(x, y, z), Vector3(w, h, d), axes)


func _bounds(at: Vector3, size: Vector3) -> void:
	var axes := _frame.basis
	_solid.call(_frame * at, axes.x.abs() * size.x + axes.y.abs() * size.y + axes.z.abs() * size.z)


func _block(key: String, at: Vector3, size: Vector3) -> void:
	_part(_box, key, at, size)
	_bounds(at, size)


func _pipe(key: String, a: Vector3, b: Vector3, r: float) -> void:
	var y := (b - a).normalized()
	var z := (Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP).cross(y).normalized()
	_part(_pipe_mesh, key, (a+b)*0.5, Vector3(2*r, a.distance_to(b), 2*r), Basis(y.cross(z), y, z))


func _drum(key: String, y: float, radius: float, height: float) -> void:
	_part(_tank_mesh, key, Vector3(0, y, 0), Vector3(2*radius, height, 2*radius))


func _label(message: String, at: Vector3, height: float) -> void:
	var label := Label3D.new()
	label.transform = _frame * Transform3D(Basis.IDENTITY, at)
	label.text = message
	label.font_size = 90
	label.pixel_size = height / 67.0
	label.outline_size = 0
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.modulate = Color("bac1a9")
	add_child(label)


func _spill(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = _frame * at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.29
	light.light_volumetric_fog_energy = 0.46
	add_child(light)


func _shell() -> void:
	_block("deck", Vector3(0, -0.2, -64), Vector3(18, 0.4, 28))
	_block("seal", Vector3(0, 5.2, -64), Vector3(18, 0.4, 28))
	for s: float in SIDES:
		_block("iron", Vector3(s*9.16, 2.5, -64), Vector3(0.32, 5, 28))
		_frame = Transform3D(Basis(Vector3.UP, -s*PI/2.0), Vector3(s*9, 0, -64))
		for i in 7:
			_panels(i*4.0-12, 4.0)
		for i in 3:
			var y := 3.6+i*0.32
			_pipe("copper" if i == 1 else "steel", Vector3(-14,y,0.22), Vector3(14,y,0.22), 0.117)
		_frame = Transform3D.IDENTITY
		for j in 3:
			var x := s*(1.08+j*0.38)
			_pipe("steel" if j == 1 else "iron", Vector3(x,4.58,-50), Vector3(x,4.58,-78), 0.149)
		for i in 7:
			var z := -52.0-4*i
			_b("iron", s*4.5, 4.9, z, 8.94, 0.2, 3.94)
			_b("seal", s*4.5, 4.77, z, 3.8, 0.11, 3.24)
			_b("steel", s*4.5, 4.7, z, 3.68, 0.06, 3.12)
			for t: float in SIDES:
				var x := s*4.5+t*0.68
				_b("iron", x, 4.54, z, 0.42, 0.26, 2.81)
				var lit := (i == 1 and s < 0) or (i == 4 and s > 0) or (i == 6 and s < 0 and t > 0)
				_b("tube" if lit else "rubber", x, 4.39, z, 0.21, 0.049, 2.58)
				for k in 5:
					_b("steel", x, 4.356, z-1.2+k*0.6, 0.42, 0.027, 0.041)
	for i in 6:
		var z := -54.0-4*i
		_b("iron", 0, 4.56, z, 18, 0.87, 0.28)
		_b("steel", 0, 4.12, z, 17.88, 0.068, 0.43)
		for s: float in SIDES:
			_b("iron", s*8.17, 3.71, z, 0.32, 1.88, 0.34, Basis(Vector3.BACK, s*0.86))
	_frame = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -50))
	_end_wall(1.4, 2.55, "01    /    DISSECTION")
	_frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, -78))
	_end_wall(2.0, 3.5, "QUARANTINE")
	for s: float in SIDES:
		_spray(Vector3(s*3.74, 1.36, 0.114), 1.0, 36)
	_frame = Transform3D.IDENTITY


func _panels(x: float, width: float) -> void:
	for i in 4:
		var u := x+(i-1.5)*width*0.25
		_b("enamel", u, 1.97, 0.05, width*0.25-0.027, 2.52, 0.1)
		_b("scrub", u, 1.15, 0.102, width*0.25-0.028, 0.31, 0.006)
		_b("scrub", u, 1.38, 0.102, width*0.25-0.028, 0.035, 0.006)
		for t: float in SIDES:
			for y: float in [0.81, 2.12, 3.13]:
				var px := u+t*(width*0.125-0.074)
				_pipe("iron", Vector3(px,y,0.098), Vector3(px,y,0.114), 0.027)
	_b("steel", x, 0.35, 0.062, width-0.03, 0.7, 0.124)
	_b("seal", x, 0.14, 0.121, width-0.03, 0.27, 0.044)
	_b("chrome", x, 0.69, 0.129, width-0.04, 0.087, 0.085)
	_b("seal", x, 3.32, 0.1, width-0.01, 0.17, 0.2)
	_b("steel", x-width*0.5+0.055, 2.49, 0.135, 0.11, 4.98, 0.19)
	_b("iron", x-width*0.5+0.055, 3.86, 0.22, 0.21, 1.27, 0.4)


func _end_wall(half: float, height: float, title: String) -> void:
	_block("iron", Vector3(0, (5+height)*0.5, -0.15), Vector3(half*2, 5-height, 0.3))
	for s: float in SIDES:
		_block("iron", Vector3(s*(9+half)*0.5, 2.5, -0.15), Vector3(9-half, 5, 0.3))
		for i in 2:
			var width := (8.45-half)*0.5
			var x := s*(half+0.55+width*(i+0.5))
			_panels(x, width)
			_b("seal", x, 3.99, 0.052, width-0.29, 1.11, 0.107)
			for k in 8:
				_b("steel", x, 3.53+k*0.126, 0.124, width-0.34, 0.047, 0.15, Basis(Vector3.RIGHT, -0.34))
		_jamb(s, half, height)
	if height < 3.5: _sign(half, height, title) # North door carries its own lettering.


func _jamb(s: float, half: float, height: float) -> void:
	_b("steel", s*(half+0.25), height*0.5, 0.14, 0.5, height, 0.28)
	_b("seal", s*(half+0.22), height*0.5, 0.29, 0.29, height, 0.067)
	for j in 7:
		_b("pilot" if j > 4 else "ochre", s*(half+0.22), (j+0.5)*height/7, 0.332, 0.12, 0.19, 0.022, Basis(Vector3.BACK, s*0.34))


func _sign(half: float, height: float, title: String) -> void:
	_b("steel", 0, height+0.48, 0.129, 2*half+1.14, 0.96, 0.258)
	_b("seal", 0, height+0.48, 0.276, 2*half+0.94, 0.77, 0.066)
	_b("tube" if height < 3.5 else "pilot", 0, height+0.06, 0.283, 2*half, 0.09, 0.13)
	_label(title, Vector3(0,height+0.48,0.317), 0.258)


func _observation() -> void:
	_frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, PARTITION))
	_block("iron", Vector3(0,4.1,0), Vector3(18,1.8,0.42))
	for s: float in SIDES:
		_block("iron", Vector3(s*2.495,1.6,0), Vector3(0.59,3.2,0.42))
		_block("iron", Vector3(s*5.895,0.535,0), Vector3(6.21,1.07,0.42))
		for x: float in [5.83, 8.86]:
			_block("steel", Vector3(s*x,2.135,0), Vector3(0.15,2.13,0.36))
		for i in 2:
			_window(s*(4.27+3.04*i), s > 0 or i == 0)
	for s: float in SIDES:
		_frame = Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3(0,0,PARTITION+s*0.21))
		_sign(2.2, 3.2, "02    /    PRESERVATION" if s > 0 else "01    /    DISSECTION")
		for t: float in SIDES:
			_jamb(t, 2.2, 3.2)
			_b("steel", t*5.9, 1.075, 0.06, 6.19, 0.085, 0.24)
			_b("scrub", t*5.9, 0.73, 0.027, 6.12, 0.128, 0.054)
			_b("enamel", t*5.9, 3.71, 0.04, 6.21, 0.93, 0.08)
			for i in 6:
				var x := t*(3.29+i*1.03)
				_b("steel", x, 0.4, 0.023, 0.99, 0.47, 0.046)
				for j in 4:
					_b("seal", x, 0.27+j*0.079, 0.047, 0.71, 0.038, 0.012)
			for j in 2:
				var y := 3.52+0.31*j
				_pipe("copper" if j == 0 else "steel", Vector3(t*2.87,y,0.19), Vector3(t*8.9,y,0.19), 0.089)
		_spray(Vector3(4.27,0.87,0.065), 0.55, 21)
		# Loose instrument leads sag below the header on the broken side.
		for i in 3:
			var start := Vector3(s*2.84,3.7+i*0.08,0.21)
			var previous := start
			for j in range(1, 15):
				var u := j/14.0
				var point := start+Vector3(s*3.1*u, -sin(PI*u)*(0.8+i*0.37), sin(PI*u)*0.33)
				_pipe("rubber" if i != 1 else "copper", previous, point, 0.021+i*0.006)
				previous = point
	_frame = Transform3D.IDENTITY
	var broken := MeshInstance3D.new()
	broken.name = "Wireglass fragments"
	broken.mesh = _shards.commit()
	broken.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(broken)


func _triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	_shards.set_normal((c-a).cross(b-a).normalized())
	_shards.set_uv(Vector2.ZERO)
	_shards.add_vertex(_frame*a)
	_shards.set_uv(Vector2.RIGHT)
	_shards.add_vertex(_frame*b)
	_shards.set_uv(Vector2.DOWN)
	_shards.add_vertex(_frame*c)


func _window(x: float, broken: bool) -> void:
	if not broken:
		_bounds(Vector3(x,2.135,0), Vector3(2.94,2.13,0.039))
	for s: float in SIDES:
		var y := 2.135+s*1.064
		_b("seal", x, y, 0, 2.97, 0.075, 0.19)
		for i in 8:
			var u := x-1.46+i*0.365
			var reach := _rng.randf_range(0.09,0.92) if broken else 1.065
			var tip := Vector3(u+_rng.randf_range(0.05,0.34), y-s*reach, _rng.randf_range(-0.044,0.044))
			if not broken:
				tip = Vector3(x,2.135,0)
			_triangle(Vector3(u,y,0), Vector3(u+0.365,y,0), tip)
		var side := x+s*1.46
		_triangle(Vector3(side,1.07,0), Vector3(side,3.2,0), Vector3(x if not broken else side-s*0.35,2.135,0))
		if broken:
			for j in 11:
				var point := Vector3(x+_rng.randf_range(-1.21,1.21),0.009,s*_rng.randf_range(0.34,1.65))
				_triangle(point,point+Vector3(0.087,0,0.046),point+Vector3(_rng.randf_range(-0.2,0.2),0.014,s*0.22))


func _tank(at: Vector3, yaw: float, serial: int) -> void:
	# Three overlapping bounds follow the round plinth without trapping the player
	# on the invisible corners of an enclosing square.
	for offset: float in [-0.77, 0.0, 0.77]:
		var middle := offset == 0.0
		_solid.call(at+Vector3(0,2.02,offset), Vector3(2.03 if middle else 1.4,4.04,1.02 if middle else 0.52))
	_frame = Transform3D(Basis(Vector3.UP, yaw), at)
	_drum("iron", 0.19, 1.105, 0.38)
	_drum("steel", 0.395, 1.04, 0.09)
	_drum("scrub", 0.535, 0.987, 0.19)
	_drum("brine", 2.025, 0.893, 2.79)
	_drum("glass", 2.025, 0.904, 2.79)
	for s: float in SIDES:
		_drum("sodium", 2.025+s*1.31, 0.918, 0.076)
		_drum("chrome", 2.025+s*1.384, 0.976, 0.088)
		_drum("iron", 2.025+s*1.474, 1.052, 0.106)
		for t: float in SIDES:
			var p := Vector3(s*0.841,0,t*0.443)
			_pipe("iron", p+Vector3.UP*0.57, p+Vector3.UP*3.52, 0.078)
			_pipe("chrome", p*1.074+Vector3.UP*0.64, p*1.074+Vector3.UP*3.41, 0.028)
			for y: float in [0.82, 3.23]:
				_pipe("steel", p+Vector3.UP*(y-0.087), p+Vector3.UP*(y+0.087), 0.118)
		_pipe("copper", Vector3(s*0.36,3.9,0), Vector3(s*0.36,4.9,0), 0.117)
		_pipe("iron", Vector3(s*0.36,4.12,0), Vector3(s*0.36,4.27,0), 0.165)
	_drum("scrub", 3.715, 1.009, 0.34)
	_drum("steel", 3.95, 0.874, 0.13)
	_drum("seal", 4.05, 0.68, 0.08)
	for i in 20:
		var axis := Basis(Vector3.UP, TAU*i/20.0)
		for y: float in [0.245, 3.696]:
			var p := axis*Vector3(0,y,1.09 if y < 1 else 1.01)
			_part(_box, "steel", p, Vector3(0.12,0.24,0.071), axis)
			_pipe("seal", p+axis.z*0.032, p+axis.z*0.058, 0.037)
	_b("seal", 0, 3.725, 1.035, 0.93, 0.32, 0.194)
	_label("V  /  %02d" % serial, Vector3(0,3.725,1.14), 0.171)
	_b("iron", 0, 0.36, 1.082, 0.81, 0.29, 0.154)
	for j in 12:
		_b("pilot" if j < serial-16 else "seal", -0.31+j*0.056, 0.36, 1.165, 0.032, 0.12, 0.016)
	for j in 17:
		_b("enamel", 0.668, 1.08+j*0.119, 0.631, 0.155 if j%4 == 0 else 0.075, 0.012, 0.013, Basis(Vector3.UP, 0.81))
	_specimen(serial)
	_spill(Vector3(0,1.83,1.29), Color("ff902e"), 2.01, 3.8)
	_frame = Transform3D.IDENTITY


func _lobe(at: Vector3, size: Vector3, angle: float) -> void:
	_part(_sphere, "tissue", at, size, Basis(Vector3.BACK, angle))


func _specimen(serial: int) -> void:
	# A recoiled column of vertebrae, asymmetrical sacs, bony branch tips and a
	# folded caudal mass. All tissue shares the same world-space displacement.
	var handed := -1.0 if serial in [23, 25] else 1.0
	var lean := 0.16*handed
	var crown := Vector3(-lean, 2.61, 0.09)
	_lobe(crown, Vector3(0.76,0.85,0.67), -0.45*handed)
	_lobe(crown+Vector3(-lean,0.16,-0.08), Vector3(0.53,0.62,0.5), 0.5)
	_lobe(crown+Vector3(lean*1.18,-0.215,0.186), Vector3(0.44,0.36,0.4), -0.34)
	_lobe(Vector3(lean,2.015,-0.053), Vector3(0.61,1.03,0.53), 0.48*handed)
	for i in 11:
		var u := i/10.0
		var x := handed*(0.38*sin(3.45*u)-0.07)
		var joint := Vector3(x,2.47-u*1.21,-0.147)
		_lobe(joint, Vector3(0.31-u*0.12,0.21,0.31), u*handed)
		if i < 7:
			_lobe(joint+Vector3(-lean*0.58,0,0.245), Vector3(0.65-0.046*i,0.092,0.36), 0.28*handed)
	for i in 4+serial%3:
		var a := i*2.4+serial
		var joint := Vector3(lean,2.3-i*0.12,0)
		var elbow := Vector3(0.62*cos(a),1.86+0.19*sin(a),0.54*sin(a))
		var tip := Vector3(0.4*cos(a+0.78),1.04+0.11*i,0.46*sin(a+0.78))
		_pipe("tissue", joint, elbow, 0.087)
		_lobe(elbow, Vector3(0.204,0.23,0.194), a)
		_pipe("tissue", elbow, tip, 0.053)
		for j in 3:
			_pipe("tissue", tip, tip+Vector3((j-1)*0.084,-0.156,0.107*cos(a+j)), 0.019)
	for i in 3:
		var start := Vector3(-0.39+i*0.37,3.42,0)
		var prev := start
		for j in range(1,10):
			var u := j/9.0
			var next := start.lerp(crown,u)+Vector3(0.132*sin(u*TAU+i),0,0.23*sin(u*PI))
			_pipe("rubber", prev, next, 0.026 if i != 1 else 0.049)
			prev = next
	if serial == 25:
		_lobe(Vector3(0.39,2.11,0.14), Vector3(0.56,0.68,0.45), 0.76)


func _bench(side: float, z: float) -> void:
	_frame = Transform3D(Basis(Vector3.UP, -side*PI/2.0), Vector3(side*8.18,0,z))
	_block("iron", Vector3(0,0.46,0), Vector3(3.84,0.92,1.03))
	_b("enamel", 0,0.935,0, 3.95,0.115,1.16)
	for i in 5:
		var x := -1.52+i*0.76
		for j in 3:
			var y := 0.24+0.25*j
			var slide := 0.14 if i == 1 and j == 1 else 0.0
			_b("scrub", x,y,0.54+slide, 0.733,0.236,0.069+slide*2)
			_b("chrome", x,y+0.047,0.604+slide*2, 0.27,0.047,0.077)
	for i in 2:
		var x := -1.28+1.0*i
		_block("rubber", Vector3(x,1.38,-0.035), Vector3(0.94,0.78,0.72))
		_b("steel", x,1.42,0.303, 0.908,0.686,0.09)
		_b("seal", x-0.061,1.42,0.35, 0.726,0.59,0.08)
		_part(_quad, "trace", Vector3(x-0.061,1.42,0.393), Vector3(0.66,0.512,1))
		for j in 3:
			var knob := Vector3(x+0.372,1.25+j*0.142,0.345)
			_pipe("pilot" if j == 0 else "iron", knob, knob+Vector3.BACK*0.041, 0.042)
	_b("steel", 1.11,1.03,-0.06, 1.23,0.074,0.68)
	for i in 9:
		var x := 0.61+i*0.121
		var h := _rng.randf_range(0.16,0.35)
		_pipe("blood" if i%3 else "copper", Vector3(x,1.065,0), Vector3(x,1.06+h,0), 0.049)
		_pipe("enamel", Vector3(x,1.06+h,0), Vector3(x,1.11+h,0), 0.041)
	_b("chrome", 1.1,1.193,0.085, 1.19,0.033,0.042)
	_block("iron", Vector3(0,2.51,-0.29), Vector3(3.84,0.89,0.51))
	for i in 4:
		var x := -1.43+0.952*i
		_b("enamel", x,2.52,-0.028, 0.925,0.853,0.059)
		_b("iron", x+0.32,2.36,0.04, 0.053,0.26,0.08)
	_b("tube", -0.78,2.047,-0.12, 1.64,0.046,0.132)
	_spill(Vector3(-0.78,1.87,0.55), Color("88c5a7"), 0.84, 2.28)
	_frame = Transform3D.IDENTITY


func _spray(at: Vector3, radius: float, count: int) -> void:
	for i in count:
		var offset := Vector3(_rng.randfn(0,0.46), _rng.randfn(0,0.21), 0.0)*radius
		var w := _rng.randf_range(0.013,0.16)*radius
		var h := w*_rng.randf_range(0.73,2.4)
		_part(_sphere, "blood", at+offset, Vector3(w,h,0.012), Basis(Vector3.BACK, 0.47))
		if i%4 == 0:
			var length := _rng.randf_range(0.13,0.48)*radius
			_part(_sphere, "blood", at+offset-Vector3.UP*length*0.5, Vector3(w*0.25,length,0.015))


func _gurney(at: Vector3, yaw: float, stained: bool) -> void:
	_frame = Transform3D(Basis(Vector3.UP, yaw), at)
	for z: float in [-0.75, 0.0, 0.75]:
		_bounds(Vector3(0,0.54,z), Vector3(1.02,1.08,0.75))
	_b("chrome", 0,0.815,0, 1.04,0.103,2.27)
	_b("rubber", 0,0.897,0, 0.958,0.085,2.18)
	_b("pad", 0,0.974,0, 0.93,0.087,2.15)
	_b("enamel", 0,1.058,-0.819, 0.764,0.12,0.403, Basis(Vector3.RIGHT, 0.13))
	for s: float in SIDES:
		_b("iron", s*0.36,0.253,0, 0.067,0.087,1.95)
		_pipe("chrome", Vector3(s*0.495,1.16,-0.79), Vector3(s*0.495,1.16,0.79), 0.027)
		for t: float in SIDES:
			_pipe("chrome", Vector3(s*0.495,0.816,t*0.76), Vector3(s*0.495,1.16,t*0.76), 0.027)
			_pipe("steel", Vector3(s*0.354,0.254,t*0.78), Vector3(s*0.354,0.803,-t*0.73), 0.045)
			_pipe("iron", Vector3(s*0.36,0.097,t*0.87), Vector3(s*0.36,0.26,t*0.87), 0.038)
			var wheel := Vector3(s*0.39,0.098,t*0.87)
			_pipe("rubber", wheel-Vector3.RIGHT*0.047, wheel+Vector3.RIGHT*0.047, 0.098)
			_pipe("steel", wheel-Vector3.RIGHT*0.05, wheel+Vector3.RIGHT*0.05, 0.052)
		_b("rubber", 0,1.027,s*0.5, 0.98,0.019,0.087)
		_b("chrome", s*0.29,1.043,s*0.5, 0.11,0.024,0.104)
	if stained:
		_frame = _frame * Transform3D(Basis(Vector3.RIGHT,-PI/2.0),Vector3(0,1.02,0))
		_spray(Vector3.ZERO, 0.42, 61)
		_part(_sphere, "blood", Vector3.ZERO, Vector3(0.393,0.77,0.017), Basis(Vector3.BACK,0.25))
	_frame = Transform3D.IDENTITY


func _stool(at: Vector3, yaw: float) -> void:
	_frame = Transform3D(Basis(Vector3.UP,yaw),at)
	_bounds(Vector3(0,0.225,0), Vector3(0.51,0.45,0.71))
	_pipe("scrub", Vector3(0,0.246,-0.35), Vector3(0,0.246,-0.25), 0.246)
	_pipe("iron", Vector3(0,0.246,-0.25), Vector3(0,0.246,0.278), 0.044)
	for i in 5:
		var radial := Basis(Vector3.BACK, TAU*i/5.0)*Vector3.DOWN
		var hub := Vector3(0,0.246,0.252)
		_pipe("chrome", hub, hub+radial*0.214, 0.024)
		_pipe("rubber", hub+radial*0.214, hub+radial*0.214+Vector3.BACK*0.087, 0.032)
	_frame = Transform3D.IDENTITY


func _surgery_lamp(at: Vector3, target: Vector3, failing: bool) -> void:
	var arm := Vector3(1.42 if failing else -1.42,0,0.62)
	var base := Vector3(at.x,4.84,at.z)+arm
	var elbow := base-Vector3.UP*0.73
	var hinge := at+Vector3.UP*0.36
	_pipe("iron", base, elbow, 0.122)
	for s: float in SIDES:
		var offset := Vector3.BACK*s*0.103
		_pipe("enamel", elbow+offset, hinge+offset, 0.063)
	_pipe("steel", hinge, at, 0.094)
	_pipe("iron", elbow-Vector3.BACK*0.197, elbow+Vector3.BACK*0.197, 0.169)
	var down := (target-at).normalized()
	var rot := Basis(Quaternion(Vector3.DOWN, down))
	_frame = Transform3D(rot,at)
	_drum("iron", 0.15, 0.47, 0.19)
	_drum("enamel", 0.055, 0.72, 0.154)
	_drum("chrome", -0.041, 0.748, 0.076)
	_drum("seal", -0.088, 0.702, 0.03)
	_drum("steel", -0.138, 0.11, 0.12)
	for i in 8:
		var p := Basis(Vector3.UP, TAU*i/8.0)*Vector3(0.46,-0.115,0)
		_part(_tank_mesh, "steel", p, Vector3(0.33,0.04,0.33))
		_part(_tank_mesh, "ballast" if failing else "tube", p-Vector3.UP*0.024, Vector3(0.27,0.019,0.27))
	_frame = Transform3D.IDENTITY
	var light := SpotLight3D.new()
	light.position = at+down*0.24
	light.basis = Basis.looking_at(down, Vector3.UP)
	light.light_color = SURGICAL
	light.light_energy = 6.7
	light.spot_angle = 41.0
	light.spot_range = 6.7
	light.spot_attenuation = 0.87
	light.light_size = 0.13
	light.light_volumetric_fog_energy = 1.53
	light.shadow_enabled = true
	light.shadow_bias = 0.033
	add_child(light)
	if failing:
		_failing = light
