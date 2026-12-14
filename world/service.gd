extends Node3D

# The return line runs down the left wall. In either wall frame +Z faces the aisle.
const SIDES := [-1.0, 1.0]
const BLACK := Color("101618")
const SEAL := Color("242b2c")
const IRON := Color("414b4e")
const STEEL := Color("697576")
const EDGE := Color("99a4a2")
const COPPER := Color("975738")
const OXIDE := Color("8e3323")
const IVORY := Color("c4c1a9")
const SCRUB := Color("537876")
const RED := Color("ff260d")
const TUBE := Color("c4e5ce")
const ARC := Vector3(1.015, 1.435, -41.07)

var _frame := Transform3D.IDENTITY
var _cube := BoxMesh.new()
var _tube := CylinderMesh.new()
var _drum := CylinderMesh.new()
var _batches := {}
var _finish := ShaderMaterial.new()
var _grain := NoiseTexture2D.new()
var _flash: OmniLight3D
var _sparks: MultiMesh
var _clock := 0.0


func build(solid: Callable) -> void:
	# The full thickness of the jambs and header also closes the 4 x 3.5 gate surround.
	solid.call(Vector3(0, -0.12, -40), Vector3(2.8, 0.24, 20))
	solid.call(Vector3(0, 3.025, -40), Vector3(4, 0.95, 20))
	for s: float in SIDES:
		solid.call(Vector3(s*1.7, 1.275, -40), Vector3(0.6, 2.55, 20))
	_palette()
	_deck()
	_thresholds()
	for i in 8:
		var z := -31.25 - i*2.5
		for s: float in SIDES:
			_frame = Transform3D(Basis(Vector3.BACK*s, Vector3.UP, Vector3.LEFT*s), Vector3(1.4*s, 0, z))
			_wall(i, s)
		_frame = Transform3D.IDENTITY
		_ceiling(i, z)
		if i > 0:
			_rib(z + 1.25)
	_services()
	_flush()
	_fault()


func _palette() -> void:
	for mesh: CylinderMesh in [_tube, _drum]:
		mesh.height = 1.0
		mesh.top_radius = 0.5
		mesh.bottom_radius = 0.5
		mesh.rings = 0
		mesh.radial_segments = 10 if mesh == _tube else 32
	var noise := FastNoiseLite.new()
	noise.seed = 4931
	noise.frequency = 0.058
	_grain.noise = noise
	_grain.seamless = true
	_finish.shader = Shader.new()
	_finish.shader.code = """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 face;
varying vec3 inset;
varying vec3 extent;
varying vec3 finish;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = abs(normalize(MODEL_NORMAL_MATRIX * NORMAL));
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	extent = size * 0.5;
	inset = VERTEX * size;
	finish = INSTANCE_CUSTOM.xyz;
}
void fragment() {
	vec2 uv = face.y > max(face.x,face.z) ? p.xz : (face.x > face.z ? p.zy : p.xy);
	float dirt = texture(grain,uv*0.054).r;
	float drip = texture(grain,uv*vec2(0.51,0.023)).r;
	float scale = texture(grain,uv*0.34).r;
	float pit = texture(grain,uv*1.65).r;
	float rust = smoothstep(0.57,0.72,dirt*0.33+drip*0.31+scale*0.22+pit*0.14);
	vec3 coat = COLOR.rgb*(0.24+0.72*dirt+0.34*scale+0.31*pit);
	coat *= 1.0-0.42*smoothstep(0.53,0.75,drip)*(1.0-face.y);
	coat = mix(coat,vec3(0.126,0.036,0.012)*(0.28+pit),rust);
	// Exposed edges lose paint first. The deck stays wet around the relief valve.
	vec3 d = extent - abs(inset);
	float lip = max(min(d.x,d.y),min(max(d.x,d.y),d.z));
	float edge = finish.z*(1.0-smoothstep(0.0,0.004,lip))*smoothstep(0.34,0.66,pit);
	float wet = 0.0;
	vec3 sheen = vec3(0.0);
	if (p.y < 0.012 && face.y > 0.94) {
		float leak = 1.0-smoothstep(0.0,2.8,length((p.xz+vec2(0.95,36.76))*vec2(1.7,1.0)));
		wet = smoothstep(0.48,0.69,0.38*dirt+0.4*scale+0.22*drip+0.21*leak);
		// Broken reflections of the three live fixtures on the wet tread plates.
		vec3 ray = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		vec2 hit = p.xz+ray.xz*(2.36/max(ray.y,0.08))+vec2(pit-0.5,scale-0.5)*0.19;
		float lengthwise = min(abs(hit.y+31.455),min(abs(hit.y+36.25),abs(hit.y+46.25)));
		float tube = abs(hit.x+0.111);
		if (abs(hit.y+36.25) < 1.4) tube = min(tube,abs(hit.x-0.111));
		float reflection = (1.0-smoothstep(0.0,0.32,tube))*(1.0-smoothstep(0.55,1.21,lengthwise));
		sheen = vec3(0.13,0.21,0.17)*reflection*wet*pow(1.0-clamp(ray.y,0.0,1.0),2.0);
	}
	ALBEDO = mix(coat,vec3(0.24,0.265,0.26),edge)*(1.0-0.37*wet);
	ROUGHNESS = clamp(0.65-0.33*finish.x+0.19*rust+0.22*(pit-0.5)-0.28*wet-0.16*edge,0.12,0.91);
	METALLIC = mix(finish.x*(1.0-rust),0.78,edge);
	EMISSION = COLOR.rgb*finish.y+sheen;
}
"""
	_finish.set_shader_parameter("grain", _grain)


func _part(mesh: Mesh, tint: Color, at: Vector3, size: Vector3, rot: Basis) -> void:
	if not _batches.has(mesh):
		_batches[mesh] = []
	var metal := 0.58
	if tint in [BLACK, SEAL, SCRUB, IVORY, OXIDE]: metal = 0.24
	if tint == EDGE: metal = 0.81
	var glow := 1.9 if tint == TUBE else (2.4 if tint == RED else 0.0)
	var data := Color(metal, glow, 1.0 if mesh == _cube else 0.0, 0.0)
	_batches[mesh].append([_frame * Transform3D(rot * Basis.from_scale(size), at), tint.srgb_to_linear(), data])


func _flush() -> void:
	for mesh: Mesh in _batches:
		var parts: Array = _batches[mesh]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.use_custom_data = true
		batch.mesh = mesh
		batch.instance_count = parts.size()
		for i in parts.size():
			batch.set_instance_transform(i, parts[i][0])
			batch.set_instance_color(i, parts[i][1])
			batch.set_instance_custom_data(i, parts[i][2])
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch
		node.material_override = _finish
		add_child(node)
	_batches.clear()


func _b(tint: Color, x: float, y: float, z: float, w: float, h: float, d: float, rot := Basis.IDENTITY) -> void:
	_part(_cube, tint, Vector3(x,y,z), Vector3(w,h,d), rot)


func _pipe(tint: Color, a: Vector3, b: Vector3, radius: float) -> void:
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
	_part(_drum if radius >= 0.085 else _tube, tint, (a+b)*0.5,
		Vector3(radius*2, a.distance_to(b), radius*2), Basis(u, axis, u.cross(axis)))


func _run(tint: Color, points: PackedVector3Array, radius: float) -> void:
	for i in range(1, points.size()):
		var overlap := points[i-1].direction_to(points[i]) * radius * 0.18
		_pipe(tint, points[i-1]-overlap, points[i]+overlap, radius)


func _stamp(text: String, at: Vector3, height: float, tint := IVORY) -> void:
	var label := Label3D.new()
	label.transform = _frame * Transform3D(Basis.IDENTITY, at)
	label.text = text
	label.font_size = 80
	label.pixel_size = height / 58.0
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.modulate = tint
	add_child(label)


func _deck() -> void:
	_b(BLACK, 0,-0.112,-40, 2.8,0.1,20)
	for s: float in SIDES:
		for x: float in [0.873, 1.235]:
			_b(IRON, s*x,-0.04,-40, 0.061,0.08,20)
			_b(EDGE, s*x,-0.001,-40, 0.012,0.005,20)
		_b(IRON, s*1.333,-0.035,-40, 0.134,0.07,20)
		for j in 3:
			_b(IRON, s*(0.954+j*0.1),-0.039,-40, 0.016,0.038,20)
		for j in 200:
			_b(STEEL, s*1.054,-0.014,-30.05-j*0.1, 0.3,0.026,0.029 if j%5 else 0.052)
	for i in 16:
		var z := -30.625-i*1.25
		_b(STEEL if i%4 == 2 else IRON, 0,-0.034,z, 1.666,0.068,1.234)
		for s: float in SIDES:
			_b(IVORY if i >= 12 else OXIDE, s*0.733,0.001,z, 0.041,0.002,1.186)
			for t: float in SIDES:
				_b(BLACK, s*0.569,0.001,z+t*0.518, 0.202,0.002,0.049)
				_b(STEEL, s*0.569,0.002,z+t*0.518, 0.126,0.003,0.015)
			if i in [1, 6, 12, 14]:
				for j in 2:
					_b(IVORY, s*0.166,0.001,z+j*0.165, 0.323,0.002,0.056, Basis(Vector3.UP,-s*0.47))


func _thresholds() -> void:
	# Leave the moving gate leaf its own slot. The lab supplies the last 30 cm of liner.
	_b(IRON, 0,3.025,-30.275, 4,0.95,0.28)
	_b(SEAL, 0,2.976,-30.128, 3.81,0.705,0.018)
	_b(STEEL, 0,2.604,-30.123, 2.99,0.108,0.024)
	_stamp("M  /  02     RETURN   DUCT", Vector3(0,2.97,-30.113), 0.154)
	for s: float in SIDES:
		_b(IRON, s*1.7,1.275,-30.275, 0.6,2.55,0.28)
		_b(STEEL, s*1.48,1.275,-30.128, 0.16,2.55,0.024)
		_b(SEAL, s*1.779,1.275,-30.128, 0.321,2.38,0.021)
		for i in 12:
			_b(OXIDE if i%3 else IVORY, s*1.779,0.218+i*0.192,-30.112, 0.256,0.078,0.014, Basis(Vector3.BACK,s*0.49))
	for z: float in [-30.065, -49.935]:
		_b(STEEL, 0,-0.009,z, 2.798,0.028,0.432)
		for i in 5:
			_b(SEAL, 0,0.006,z-0.148+i*0.074, 2.68,0.003,0.026)
	for z: float in [-30.45, -49.55]:
		_b(EDGE, 0,2.52,z, 2.8,0.062,0.125)
		for s: float in SIDES:
			_b(STEEL, s*1.369,1.245,z, 0.062,2.49,0.125)


func _wall(i: int, side: float) -> void:
	var lab := i >= 6
	var paint := IVORY if lab else (STEEL if (i == 1 or i == 4) else IRON)
	var width := 2.5
	var x := 0.0
	if i == 0:
		width -= 0.41
		x = -side*0.205
	elif i == 7:
		width -= 0.3
		x = side*0.15
	_b(BLACK, x,1.275,-0.05, width,2.55,0.1)
	_b(IRON, x,0.336,0.044, width-0.133,0.647,0.088)
	_b(SEAL, x,0.128,0.107, width,0.185,0.064)
	_b(STEEL, x,0.057,0.143, width,0.06,0.048)
	_b(STEEL, x,0.667,0.091, width,0.065,0.091)
	for t: float in SIDES:
		var u := x + t*(width*0.25-0.036)
		_b(BLACK, u,0.427,0.09, width*0.5-0.22,0.322,0.025)
		for j in 5:
			_b(IRON, u,0.303+j*0.061,0.113, width*0.5-0.245,0.025,0.048, Basis(Vector3.RIGHT,-0.49))
		_b(STEEL, u,0.422,0.136, 0.033,0.348,0.032)
		_b(paint, u,1.416,0.029, width*0.5-0.108,1.393,0.058)
		_b(SCRUB if lab else SEAL, u,1.146,0.06, width*0.5-0.111,0.178,0.005)
		_b(SCRUB if lab else OXIDE, u,1.274,0.06, width*0.5-0.111,0.026,0.005)
		for f: float in SIDES:
			for y: float in [0.802, 2.017]:
				var a := Vector3(u+f*(width*0.25-0.121),y,0.057)
				_pipe(SEAL, a,a+Vector3.BACK*0.013,0.024)
	_b(IRON, x,2.191,0.07, width,0.119,0.14)
	_b(EDGE, x,2.147,0.143, width,0.019,0.016)
	if side < 0:
		if i == 0:
			_stamp("R E A C T O R     /     02", Vector3(x,1.679,0.069), 0.106)
		elif i == 2:
			_relief()
		elif i in [3, 5]:
			_filter(i == 5)
		elif i == 6:
			_pressure_monitor()
	else:
		if i in [1, 4]:
			_breakers(i == 4)
		elif i == 3:
			_stamp("M  /  02", Vector3(0,1.61,0.069), 0.246)
		elif i == 6:
			_stamp("01    /    DISSECTION", Vector3(0,1.69,0.068), 0.126, SEAL)
		elif i == 7:
			_stamp("RESTRICTED", Vector3(x,1.573,0.068), 0.105, OXIDE)
	if (side < 0 and i in [1, 7]) or (side > 0 and i in [3, 5]):
		_emergency()


func _rib(z: float) -> void:
	_b(IRON, 0,2.48,z, 2.8,0.14,0.157)
	_b(STEEL, 0,2.403,z, 0.885,0.043,0.208)
	for s: float in SIDES:
		_b(SEAL, s*1.311,1.221,z, 0.178,2.442,0.153)
		_b(STEEL, s*1.205,1.219,z, 0.041,2.438,0.188)
		_b(IRON, s*1.174,1.215,z, 0.026,1.981,0.106)
		_b(IRON, s*1.253,0.156,z, 0.294,0.31,0.232)
		_b(STEEL, s*1.053,2.106,z, 0.135,0.595,0.166, Basis(Vector3.BACK,s*0.77))
		_b(SEAL, s*1.004,2.051,z, 0.039,0.49,0.119, Basis(Vector3.BACK,s*0.77))
		for y: float in [0.431, 1.764]:
			_b(STEEL, s*1.165,y,z, 0.061,0.226,0.169)
			for t: float in SIDES:
				_pipe(SEAL, Vector3(s*1.14,y+t*0.071,z), Vector3(s*1.121,y+t*0.071,z), 0.024)


func _relief() -> void:
	_b(SEAL, 0,1.403,0.076, 1.967,1.36,0.048)
	for j in 15:
		_b(IRON, -0.91+j*0.13,1.411,0.104, 0.042,1.272,0.036)
	for x: float in [-0.52, 0.51]:
		_pipe(COPPER, Vector3(x,0.69,0.211),Vector3(x,2.31,0.211),0.089)
		for y: float in [0.809, 1.288, 1.711, 2.043]:
			_pipe(STEEL, Vector3(x,y-0.05,0.211),Vector3(x,y+0.05,0.211),0.125)
			_pipe(SEAL, Vector3(x,y-0.014,0.211),Vector3(x,y+0.014,0.211),0.13)
	_pipe(IRON, Vector3(-0.52,1.499,0.211),Vector3(0.51,1.499,0.211),0.12)
	var hub := Vector3(-0.52,1.499,0.366)
	_pipe(STEEL, hub-Vector3.BACK*0.18,hub,0.17)
	_pipe(IRON, hub,hub+Vector3.BACK*0.051,0.055)
	for i in 24:
		var a := Vector3(cos(TAU*i/24.0),sin(TAU*i/24.0),0)
		var b := Vector3(cos(TAU*(i+1)/24.0),sin(TAU*(i+1)/24.0),0)
		_pipe(OXIDE, hub+a*0.273,hub+b*0.273,0.024)
		if i%4 == 0:
			_pipe(OXIDE, hub,hub+a*0.27,0.017)
	_b(IRON, 0.413,1.894,0.327, 0.846,0.191,0.037)
	_stamp("RELIEF   /   8 BAR", Vector3(0.413,1.894,0.35), 0.066)
	_pipe(STEEL, Vector3(0.51,1.07,0.211),Vector3(0.51,1.07,0.387),0.066)
	_pipe(BLACK, Vector3(0.51,1.07,0.387),Vector3(0.51,1.07,0.391),0.044)
	_steam(_frame * Vector3(0.51,1.07,0.391))


func _filter(damaged: bool) -> void:
	_b(IRON, 0,1.405,0.092, 1.897,1.217,0.084)
	_b(BLACK, 0,1.405,0.141, 1.746,1.089,0.021)
	for j in 14:
		_b(SEAL, -0.806+j*0.124,1.403,0.155, 0.025,1.061,0.026)
	for j in 11:
		if damaged and j in [4, 6]: continue
		var twist := 0.0
		if damaged and j in [3, 5, 7]: twist = 0.128 if j == 5 else -0.06
		_b(STEEL, 0,0.935+j*0.094,0.195, 1.706,0.045,0.079, Basis(Vector3.BACK,twist)*Basis(Vector3.RIGHT,-0.47))
	for x: float in [-0.79, 0.0, 0.79]:
		_b(IRON, x,1.41,0.245, 0.047,1.141,0.045)


func _breakers(failed: bool) -> void:
	_b(SEAL, 0,1.402,0.102, 1.756,1.187,0.097)
	for t: float in SIDES:
		var x := t*0.424
		_b(IRON, x,1.411,0.154, 0.808,1.096,0.082)
		_b(BLACK, x,1.505,0.2, 0.665,0.673,0.035)
		for j in 6:
			var u := x-0.261+j*0.104
			_b(SEAL, u,1.517,0.225, 0.083,0.573,0.039)
			_b(STEEL, u,1.451,0.258, 0.058,0.213,0.052)
			_b(OXIDE if failed else IVORY, u,1.463,0.293, 0.071,0.053,0.028)
			_b(RED if (not failed and j == 4) else IRON, u,1.725,0.253, 0.048,0.032,0.023)
		_b(IVORY, x,1.019,0.201, 0.609,0.106,0.017)
		_stamp("BUS   /   A" if t < 0 else "BUS   /   B", Vector3(x,1.019,0.215), 0.055, BLACK)
	if failed:
		_b(BLACK, 0.152,1.671,0.302, 0.526,0.571,0.022, Basis(Vector3.BACK,0.115))
		for i in 4:
			_b(IRON, 0.101+i*0.089,1.818,0.325, 0.041,0.202,0.032, Basis(Vector3.BACK,0.24))


func _pressure_monitor() -> void:
	_b(STEEL, 0,1.441,0.127, 1.597,0.948,0.188)
	_b(SEAL, 0,1.441,0.225, 1.511,0.835,0.04)
	var dial := Vector3(-0.388,1.442,0.293)
	_pipe(EDGE, dial-Vector3.BACK*0.056,dial,0.29)
	_pipe(IVORY, dial,dial+Vector3.BACK*0.009,0.249)
	for i in 21:
		var angle := (i-10)*0.219
		var p := dial+Vector3(sin(angle),cos(angle),0)*0.204
		_b(OXIDE if i < 5 else BLACK, p.x,p.y,0.306, 0.012,0.058 if i%5 == 0 else 0.028,0.006, Basis(Vector3.BACK,-angle))
	_b(OXIDE, -0.477,1.423,0.316, 0.223,0.014,0.011, Basis(Vector3.BACK,0.211))
	_pipe(IRON, dial,dial+Vector3.BACK*0.039,0.034)
	_stamp("Pa", dial+Vector3(0,-0.114,0.021), 0.054, BLACK)
	_stamp("ROOM PRESSURE", Vector3(0.301,1.652,0.25), 0.064)
	_b(RED, 0.302,1.493,0.252, 0.533,0.045,0.017)
	_stamp("SEAL FAULT", Vector3(0.301,1.29,0.25), 0.084)


func _ceiling(i: int, z: float) -> void:
	var width := 2.5
	if i == 0:
		width -= 0.41
		z -= 0.205
	elif i == 7:
		width -= 0.3
		z += 0.15
	_b(SEAL, 0,2.61,z, 2.8,0.12,width)
	_b(IRON, 0,2.495,z, 0.792,0.11,width-0.195)
	_b(BLACK, 0,2.427,z, 0.623,0.035,width-0.284)
	for s: float in SIDES:
		_b(STEEL, s*0.366,2.431,z, 0.041,0.068,width-0.26)
	if i in [1, 3, 5, 7]:
		for j in 15:
			_b(IRON, 0,2.397,z+(j-7)*0.111, 0.603,0.032,0.053, Basis(Vector3.RIGHT,0.34))
		return
	# The housing over the broken feeder has gone dark.
	for s: float in SIDES:
		var lamp := TUBE if i != 4 and (s < 0 or i == 2) else SEAL
		_pipe(lamp, Vector3(s*0.111,2.357,z-0.726),Vector3(s*0.111,2.357,z+0.726),0.044)
		_b(STEEL, 0,2.365,z+s*0.752, 0.532,0.123,0.101)
		_b(IRON, s*0.235,2.329,z, 0.017,0.039,1.513)
	for j in 5:
		_b(STEEL, 0,2.302,z+(j-2)*0.277, 0.491,0.018,0.021)
	if i == 2:
		var key := SpotLight3D.new()
		key.position = Vector3(0.09,2.25,z+0.19)
		key.basis = Basis.looking_at(Vector3(-0.68,-1.86,-0.64), Vector3.UP)
		key.light_color = Color("b7d7c8")
		key.light_energy = 3.65
		key.spot_range = 4.85
		key.spot_angle = 49.0
		key.spot_attenuation = 0.86
		key.shadow_enabled = true
		key.shadow_bias = 0.026
		key.light_size = 0.091
		add_child(key)
		_spill(Vector3(-0.2,2.19,z), TUBE, 0.54, 2.71)
	elif i != 4:
		_spill(Vector3(-0.115,2.18,z), Color("b0cbbd"), 1.66 if i == 0 else 2.07, 3.89)


func _emergency() -> void:
	_b(IRON, 0,0.424,0.141, 0.466,0.195,0.081)
	_b(BLACK, 0,0.424,0.186, 0.407,0.136,0.026)
	_b(RED, 0,0.424,0.208, 0.351,0.075,0.038)
	for j in 4:
		_b(STEEL, (j-1.5)*0.086,0.424,0.232, 0.012,0.113,0.014)
	_spill(_frame * Vector3(0,0.427,0.328), Color("fc240c"), 0.87, 2.36)


func _spill(at: Vector3, tint: Color, power: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = power
	light.omni_range = reach
	light.omni_attenuation = 1.24
	light.light_volumetric_fog_energy = 0.47
	add_child(light)
	return light


func _services() -> void:
	# Offset the supply and return around the vent trunk. Stagger the elbows.
	for j in 3:
		var x := -0.562-j*0.216
		var z := -37.98-j*0.162
		var r := 0.098 if j == 1 else 0.065
		var y := 2.308-j*0.014
		var drop := Vector3(-0.089,-0.153,0)
		var a := Vector3(x,y,z)
		var b := Vector3(x,y,z-4.87)
		_run(COPPER if j == 1 else STEEL, PackedVector3Array([
			Vector3(x,y,-30.427), a, a+drop*0.15+Vector3.FORWARD*0.111,
			a+drop*0.85+Vector3.FORWARD*0.297, a+drop+Vector3.FORWARD*0.411,
			b+drop, b+drop*0.85+Vector3.FORWARD*0.111,
			b+drop*0.15+Vector3.FORWARD*0.297, b+Vector3.FORWARD*0.411, Vector3(x,y,-49.556)
		]), r)
		for k in 9:
			var p := Vector3(x,y,-30.532-k*2.366)
			if k in [4, 5]: p += drop
			_pipe(IRON, p+Vector3.BACK*0.081,p+Vector3.FORWARD*0.081,r+0.021)
			_pipe(EDGE, p+Vector3.BACK*0.025,p+Vector3.FORWARD*0.025,r+0.028)
			if j == 1:
				_b(IRON, p.x,p.y-0.136,p.z, 0.731,0.04,0.083)
				for s: float in SIDES:
					_b(STEEL, p.x+s*0.346,(2.55+p.y-0.136)*0.5,p.z, 0.023,2.55-p.y+0.136,0.062)
	for z: float in [-35.73, -36.76]:
		_pipe(COPPER, Vector3(-1.19,2.29,z),Vector3(-0.778,2.29,z),0.081)
	for z: float in [-30.54, -49.46]:
		for s: float in SIDES:
			_b(IRON, s*0.848,2.35,z, 0.817,0.4,0.146)
	# Cable ladder, with two missing straps over the dead light.
	for x: float in [0.491, 1.023]:
		_b(IRON, x,2.355,-40, 0.048,0.205,18.98)
	for i in 77:
		if i in [42, 43]: continue
		_b(STEEL, 0.757,2.256,-30.5-i*0.25, 0.571,0.037,0.048)
	for j in 6:
		var x := 0.56+j*0.078
		var tint := OXIDE if j == 1 else (SEAL if j%2 else BLACK)
		_pipe(tint, Vector3(x,2.323,-30.54), Vector3(x,2.323,-49.46), 0.037)
	for i in 8:
		var z := -30.55-i*2.36
		for j in 3:
			var points := PackedVector3Array()
			var sag := 0.107 + 0.031*j + 0.031*sin(i*3.7+j) + (0.089 if i == 4 else 0.0)
			for k in 11:
				var t := k*0.1
				var bow := 4.0*t*(1.0-t)
				points.append(Vector3(0.747+j*0.045+sin(t*PI+i)*bow*0.101,2.243-bow*sag,z-t*2.36))
			_run(BLACK if j != 1 else SEAL, points, 0.021)
		_b(IRON, 0.798,2.231,z, 0.251,0.078,0.085)
	_run(SEAL, PackedVector3Array([Vector3(0.9,2.333,-40.963), Vector3(0.944,2.084,-40.878),
		Vector3(0.989,1.876,-40.882),Vector3(1.018,1.658,-40.941),Vector3(1.023,1.512,-41.049)]),0.033)
	_pipe(COPPER, Vector3(1.023,1.512,-41.049),ARC,0.012)


func _steam(at: Vector3) -> void:
	# Camera-facing wisps keep the jet visible even with volumetric fog disabled.
	var vapor := ShaderMaterial.new()
	vapor.shader = Shader.new()
	vapor.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying float age;
varying float seed;
void vertex() {
	seed = float(INSTANCE_ID)/19.0;
	age = fract(TIME*0.59+seed);
	float gust = 0.75+0.25*sin(2.2*TIME-2.0*age);
	vec3 drift = vec3(gust*age*(2.1-age),age*age*0.78,age*0.17*sin(seed*51.0+age*5.0));
	float radius = 0.104+age*0.96;
	vec3 world = MODEL_MATRIX[3].xyz+drift+mat3(INV_VIEW_MATRIX)*VERTEX*radius;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world,1.0);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float billow = texture(grain,UV*0.21+vec2(seed*6.0,age*0.18)).r;
	float shape = 1.0-smoothstep(0.08,0.97,length(p)+0.57*(billow-0.5));
	ALBEDO = vec3(0.41,0.5,0.48);
	ALPHA = 0.19*shape*smoothstep(0.0,0.065,age)*(1.0-smoothstep(0.23,1.0,age));
}
"""
	vapor.set_shader_parameter("grain", _grain)
	var mist := MultiMesh.new()
	mist.transform_format = MultiMesh.TRANSFORM_3D
	mist.mesh = QuadMesh.new()
	mist.instance_count = 19
	for i in mist.instance_count:
		mist.set_instance_transform(i, Transform3D.IDENTITY)
	mist.custom_aabb = AABB(Vector3(-0.2,-0.6,-0.8),Vector3(2,2,1.6))
	var plume := MultiMeshInstance3D.new()
	plume.position = at
	plume.multimesh = mist
	plume.material_override = vapor
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plume)


func _fault() -> void:
	_flash = _spill(ARC+Vector3.LEFT*0.108, Color("c2dfff"), 0, 2.68)
	_sparks = MultiMesh.new()
	_sparks.transform_format = MultiMesh.TRANSFORM_3D
	_sparks.mesh = _cube
	_sparks.instance_count = 18
	_sparks.visible_instance_count = 0
	var hot := StandardMaterial3D.new()
	hot.emission_enabled = true
	hot.emission = Color("ffac53")
	hot.emission_energy_multiplier = 6.2
	var burst := MultiMeshInstance3D.new()
	burst.multimesh = _sparks
	burst.material_override = hot
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(burst)


func _process(delta: float) -> void:
	if not visible or not _flash: return
	_clock += delta
	var t := fmod(_clock+1.23, 5.63)
	if t > 3.91: t -= 3.91
	if t > 0.78:
		if _sparks.visible_instance_count > 0:
			_sparks.visible_instance_count = 0
			_flash.light_energy = 0
		return
	_flash.light_energy = 3.8 * (1.0-smoothstep(0.012,0.079,t)) + 2.2 * (1.0-smoothstep(0.014,0.054,absf(t-0.151)))
	var count := 0
	for i in _sparks.instance_count:
		var age := t - (0.134 if i%3 == 0 else 0.0) - 0.024*absf(sin(i*6.79))
		if age < 0.0: continue
		var v := Vector3(-0.71-0.66*cos(i*2.73),0.92*sin(i*2.31)-0.348,1.19*sin(i*4.42))
		var p := ARC + v*age + Vector3.DOWN*4.9*age*age
		if p.y < 0.027: continue
		v.y -= 9.8*age
		var axes := Basis.looking_at(v, Vector3.UP) * Basis.from_scale(Vector3(0.006,0.006,0.014+v.length()*0.017))
		_sparks.set_instance_transform(count, Transform3D(axes,p))
		count += 1
	_sparks.visible_instance_count = count
