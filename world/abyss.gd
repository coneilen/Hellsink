extends Node3D

const SIDES := [-1.0, 1.0]
const NADIR := -176.0
const VAULT := 88.0
const ANCHOR := Vector3(0, -0.65, -139)

# The fourth component identifies the finish. Linear HDR colours with a negative
# finish are lamp filaments, molten seams and other self-lit details.
const SHALE := Color(0.016, 0.018, 0.023, 0)
const BASALT := Color(0.043, 0.039, 0.046, 0)
const BONE := Color(0.116, 0.092, 0.078, 0)
const IRON := Color(0.067, 0.075, 0.082, 1)
const STEEL := Color(0.194, 0.205, 0.201, 1)
const BRASS := Color(0.31, 0.128, 0.042, 1)
const PLATE := Color(0.124, 0.137, 0.144, 2)
const SLAB := Color(0.075, 0.065, 0.069, 3)
const OBSIDIAN := Color(0.038, 0.023, 0.026, 4)
const COAL := Color(0.66, 0.026, 0.006, -1)
const FIRE := Color(3.7, 0.155, 0.021, -1)
const GOLD := Color(7.7, 1.42, 0.22, -1)
const ARC := Color(2.38, 4.25, 4.04, -1)

const ROCK := """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec4 finish;
varying vec3 world;
varying vec3 surface;
varying vec3 axis;

void vertex() {
    finish = INSTANCE_CUSTOM;
    world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
    // Keep the striations attached to the moving mass.
    surface = world;
    if (finish.a > 3.5) {
        surface = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
        axis = NORMAL;
    }
}

float line(float d, float w, float aa) {
    return 1.0-smoothstep(w-aa,w+aa,abs(d));
}

float cut(vec2 p, vec2 a, vec2 b) {
    vec2 v = b-a;
    return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.0,1.0));
}

// A spine, two forked ascenders and a broken lozenge. Vary the cut itself,
// rather than just the brightness, from one character to the next.
float inscription(vec2 p) {
    float cell = floor(p.y);
    p.y = fract(p.y)-0.5;
    float k = fract(sin(cell*78.17+0.84)*4531.14);
    if (k < 0.42) { p.y = -p.y; }
    float d = cut(p,vec2(0.0,-0.4),vec2(0.0,0.29));
    d = min(d,cut(p,vec2(-0.25,0.39),vec2(0.0,0.08)));
    d = min(d,cut(p,vec2(0.0,0.08),vec2(0.26,k>0.6 ? -0.16 : 0.39)));
    vec2 q = vec2(abs(p.x),p.y);
    if (k > 0.27) { d = min(d,cut(q,vec2(0.0,-0.1),vec2(0.21,-0.27))); }
    if (k < 0.64) { d = min(d,cut(q,vec2(0.0,-0.4),vec2(0.21,-0.27))); }
    if (k > 0.68) { d = min(d,cut(q,vec2(0.17,0.06),vec2(0.17,0.31))); }
    return min(d,length(q-vec2(0.3,-0.01))-0.018);
}

void fragment() {
    vec3 n = abs(axis);
    vec2 uv = n.y > max(n.x,n.z) ? surface.xz : (n.z>n.x ? surface.xy : surface.zy);
    vec4 vein = texture(grain,uv*0.0031);
    vec4 scale = texture(grain,uv*0.021 + vein.rg*0.014);
    vec4 grit = texture(grain,uv*0.173 + scale.ba*0.009);
    vec4 sand = texture(grain,uv*1.17);
    float streak = texture(grain,uv*vec2(0.27,0.016)+vein.gb*0.013).g;
    float metal = step(0.5,finish.a)*(1.0-step(2.5,finish.a));
    float dirt = dot(vec4(vein.b,scale.r,grit.b,streak),vec4(0.28,0.33,0.18,0.21));
    float crust = smoothstep(0.43,0.72,dirt+0.14*(sand.r-0.5));
    float wet = smoothstep(0.47,0.68,scale.g*0.39+vein.g*0.44+streak*0.17);
    vec3 skin = finish.rgb * (0.35+1.4*crust) * (0.63+0.67*sand.b);
    float rust = metal*smoothstep(0.55,0.68,0.42*scale.a+0.25*grit.g+0.33*streak);
    skin = mix(skin,vec3(0.112,0.038,0.014)*(0.43+sand.r),rust);
    ALBEDO = skin;
    ROUGHNESS = clamp(0.79-0.31*metal-0.29*wet+0.21*(sand.a-0.5)+0.24*rust,0.16,0.94);
    METALLIC = mix(0.09,0.73,metal*(1.0-rust));
    vec3 wn = mat3(INV_VIEW_MATRIX)*NORMAL;
    NORMAL = normalize(NORMAL+mat3(VIEW_MATRIX)*((grit.xyz-0.5)*0.095+(sand.xyz-0.5)*0.052));

    // Reflected light from the distant furnaces. Fade the wall into the same
    // blood mist as the shaft bottoms without revealing a horizontal floor.
    float down = smoothstep(3.0,69.0,-world.y);
    float grazing = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
    float rim = max(0.0,-wn.y)+0.32*grazing;
    float bank = smoothstep(4.0,31.0,abs(world.x));
    vec3 bounce = vec3(0.46,0.025,0.009)*(0.06+down*1.6+0.85*rim);
    bounce += vec3(0.052,0.134,0.155)*bank*max(0.0,wn.y+0.43)*(1.0-down);
    float furnace = exp(-length(vec3(world.x*0.095,(world.y-7.7)*0.084,(world.z+154.0)*0.14)));
    bounce += vec3(1.45,0.134,0.028)*furnace*(0.5+rim);
    EMISSION = skin*(bounce+vec3(0.049,0.06,0.072));
    EMISSION += vec3(0.077,0.003,0.002)*down*down*(0.55+vein.r);

    if (finish.a>1.5 && finish.a<3.5 && axis.y>0.8) {
        vec2 p = vec2(abs(world.x),-world.z);
        float aa = clamp(0.5*length(fwidth(p)),0.0015,0.055);
        float x = p.x;
        if (finish.a<2.5) {
            vec2 tread = fract(vec2(p.y+x,p.y-x)*7.5)-0.5;
            float check = line(min(abs(tread.x),abs(tread.y)),0.056,aa*7.5);
            ALBEDO *= 0.79+check*0.49;
            ROUGHNESS = mix(ROUGHNESS,0.31,check*0.7);
            float hazard = line(x-1.486,0.128,aa)*step(0.46,fract((p.y-x)*2.1));
            hazard = max(hazard,line(x-1.31,0.014,aa));
            hazard *= smoothstep(0.32,0.59,0.52*grit.r+0.26*sand.r+0.22*scale.b);
            ALBEDO = mix(ALBEDO,vec3(0.49,0.244,0.045),hazard);
            METALLIC *= 1.0-hazard;
        } else {
            float glyph = inscription(vec2((x-1.06)*1.78,p.y*1.64+step(world.x,0.0)*13.0))*0.57;
            float border = min(abs(x-0.787),abs(x-1.338));
            float inlay = min(abs(border-0.04),border);
            float r = length(vec2(x,p.y-139.0));
            float seal = min(abs(r-0.655),abs(r-0.529));
            seal = min(seal,abs(x*0.87+abs(p.y-139.0)*0.5-0.226));
            float carving = min(min(glyph,inlay),seal);
            float fresh = smoothstep(121.0,144.0,p.y);
            float fire = fresh*(0.38+0.89*grit.r+0.38*sin(p.y*0.61-TIME*0.42));
            ALBEDO *= 1.0-0.84*line(carving,0.024,aa);
            ALBEDO += vec3(0.25,0.084,0.018)*line(inlay,0.011,aa);
            float script = line(min(glyph,seal),0.0095,aa)+0.19*line(border,0.006,aa);
            EMISSION += vec3(2.1,0.135,0.019)*fire*(script+0.11*exp(-carving*32.0));
            // Broken vertical reflection beneath the hovering point.
            EMISSION += vec3(0.48,0.027,0.004)*wet*exp(-abs(x+0.29*(scale.b-0.5))*3.7-abs(p.y-139.0)*0.18);
        }
    }
}
"""

const FILAMENT := """
shader_type spatial;
render_mode unshaded;
varying vec3 radiance;
void vertex() { radiance = INSTANCE_CUSTOM.rgb; }
void fragment() { ALBEDO = radiance; }
"""

# Sparse curtains of drifting vapour. The red one sits behind the altar so the
# stone cuts a hard silhouette out of the light, even without volumetric fog.
const VEIL := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec4 tint;
void vertex() { tint = INSTANCE_CUSTOM; }
void fragment() {
    vec2 p = UV*2.0-1.0;
    float r = length(p);
    vec2 drift = vec2(0.00044,0.00173)*TIME;
    vec4 a = texture(grain,p*0.033-drift);
    vec4 b = texture(grain,p*0.106+a.rg*0.023+drift*1.7);
    float smoke = 0.23 + 0.91*a.g*a.g+0.51*b.r;
    float glow = exp(-r*3.8)*(1.0-smoothstep(0.59,1.0,r));
    ALBEDO = tint.rgb;
    ALPHA = glow*mix(1.0,smoke,tint.a)*smoothstep(0.0,2.4,-VERTEX.z);
}
"""

const CINDERS := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
varying float heat;
void vertex() {
    float id = float(INSTANCE_ID);
    float phase = fract(id*0.61803);
    float t = TIME*(0.32+phase*0.55);
    vec3 p = MODEL_MATRIX[3].xyz;
    float h = fract((p.y+t)*0.0125);
    p.y = h*80.0-70.0;
    p.xz += vec2(sin(t*0.45+id),cos(t*0.37+id))*1.47;
    heat = smoothstep(0.0,0.12,h)*(1.0-smoothstep(0.71,1.0,h))*(0.56+0.43*sin(t*2.2+id));
    vec2 size = vec2(0.031,0.087)*(0.45+phase);
    POSITION = PROJECTION_MATRIX*(VIEW_MATRIX*vec4(p,1.0)+vec4(VERTEX.xy*size,0.0,0.0));
}
void fragment() {
    ALBEDO = vec3(5.3,0.25,0.018);
    ALPHA = heat*(1.0-smoothstep(0.04,0.51,length(UV-0.5)));
}
"""

var _rng := RandomNumberGenerator.new()
var _box_mesh := BoxMesh.new()
var _tube := CylinderMesh.new()
var _quad := QuadMesh.new()
var _tip: ArrayMesh
var _tier: ArrayMesh
var _rock: ShaderMaterial
var _fire: ShaderMaterial
var _veil: ShaderMaterial
var _batches: Dictionary = {}
var _altar := Node3D.new()
var _orbit := Node3D.new()
var _time := 0.0


func build(solid: Callable) -> void:
	_rng.seed = 812713
	_tube.height = 1.0
	_tube.radial_segments = 8
	_tube.rings = 0
	_tip = _taper(0.014)
	_tier = _taper(0.72)
	var bytes := PackedByteArray()
	bytes.resize(128 * 128 * 4)
	for i in 128 * 128:
		bytes.encode_u32(i * 4, _rng.randi())
	var image := Image.create_from_data(128, 128, false, Image.FORMAT_RGBA8, bytes)
	image.generate_mipmaps()
	var grain := ImageTexture.create_from_image(image)
	_rock = _shader(ROCK)
	_rock.set_shader_parameter("grain", grain)
	_fire = _shader(FILAMENT)
	_veil = _shader(VEIL)
	_veil.set_shader_parameter("grain", grain)
	_bridge(solid)
	_flush(self, true)
	_enclosure()
	for side: float in SIDES:
		_cliff(side)
		_mine(side)
		_rib(side, -117, 10.5, 15.0)
		_rib(side, -131, 17.5, 25.0)
		_rib(side, -151, 13.0, 17.5)
	_flush(self)
	_hanging_altar()
	_atmosphere()


func _process(delta: float) -> void:
	if not visible: return
	_time += delta
	_altar.position.y = ANCHOR.y + 0.24 * sin(_time * 0.32)
	_altar.rotation.y = 0.11 * sin(_time * 0.153)
	_orbit.rotation.y = _time * -0.039
	_orbit.position.y = 0.31 * sin(_time * 0.41)


func _shader(code: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = code
	return material


# A square frustum with hard arrises, wide end uppermost.
func _taper(foot: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var corners := [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5),
		Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]
	var up := Vector3.UP * 0.5
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var lo := a * foot - up
		var hi := b * foot - up
		for v: Vector3 in [lo, hi, b + up, lo, b + up, a + up, up, a + up, b + up, -up, hi, lo]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _stamp(mesh: Mesh, p: Vector3, size: Vector3, tint: Color, axes: Basis = Basis.IDENTITY) -> void:
	var material := _veil if mesh == _quad else (_fire if tint.a < 0 else _rock)
	if not _batches.has(mesh):
		_batches[mesh] = {}
	if not _batches[mesh].has(material):
		_batches[mesh][material] = []
	var batch: Array = _batches[mesh][material]
	batch.append(Transform3D(axes * Basis.from_scale(size), p))
	batch.append(tint)


func _flush(parent: Node3D, shadows: bool = false) -> void:
	for mesh: Mesh in _batches:
		for material: ShaderMaterial in _batches[mesh]:
			var data: Array = _batches[mesh][material]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_custom_data = true
			batch.mesh = mesh
			batch.instance_count = data.size() >> 1
			for i in batch.instance_count:
				batch.set_instance_transform(i, data[2 * i])
				batch.set_instance_custom_data(i, data[2 * i + 1])
			var node := MultiMeshInstance3D.new()
			node.multimesh = batch
			node.material_override = material
			if not shadows or material != _rock:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(node)
	_batches.clear()


func _box(p: Vector3, size: Vector3, tint: Color, axes: Basis = Basis.IDENTITY) -> void:
	_stamp(_box_mesh, p, size, tint, axes)


func _bar(a: Vector3, b: Vector3, width: float, tint: Color, depth: float = 0.0) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.99 else Vector3.UP).normalized()
	var size := Vector3(width, a.distance_to(b) + width * 0.08, depth if depth > 0.0 else width)
	_stamp(_box_mesh, (a + b) * 0.5, size, tint, Basis(x, y, x.cross(y)))


func _pipe(a: Vector3, b: Vector3, diameter: float, tint: Color) -> void:
	var size := Vector3(diameter, a.distance_to(b) + diameter * 0.06, diameter)
	_stamp(_tube, (a + b) * 0.5, size, tint, Basis(Quaternion(Vector3.UP, (b - a).normalized())))


func _cable(a: Vector3, b: Vector3, sag: float, diameter: float) -> void:
	var start := a
	for i in 18:
		var t := (i + 1.0) / 18.0
		var end := a.lerp(b, t) + Vector3.DOWN * (4.0 * sag * t * (1.0 - t))
		_pipe(start, end, diameter, IRON)
		if i % 4 == 1:
			_pipe(end.lerp(start, 0.14), end, diameter * 1.42, STEEL)
		start = end


func _level(z: float) -> float:
	return clampf((z + 110.0) * 0.2, -8.0, 0.0)


func _bridge(solid: Callable) -> void:
	# Centre each box down its local normal so its top, including both break
	# lines, coincides exactly with the tread. Forward is negative Z.
	for span: Vector2 in [Vector2(-104, -110), Vector2(-110, -150), Vector2(-150, -158)]:
		var near := Vector3(0, _level(span.x), span.x)
		var far := Vector3(0, _level(span.y), span.y)
		var middle := (near + far) * 0.5
		var angle := -atan(0.2) if near.y != far.y else 0.0
		var axes := Basis(Vector3.RIGHT, angle)
		var length := near.distance_to(far)
		var center := middle - axes.y * 0.26
		var floor_shape: CollisionShape3D = solid.call(center, Vector3(4, 0.52, length))
		floor_shape.rotation.x = angle
		_box(center - axes.y * 0.075, Vector3(3.98, 0.49, length), SHALE, axes)
		for side: float in SIDES:
			var edge := Vector3(side * 1.875, 0, 0)
			var guard: CollisionShape3D = solid.call(middle + edge + Vector3.UP * 1.29,
				Vector3(0.25, 2.92, length + (0.61 if angle != 0 else 0.0)))
			guard.rotation.x = angle
			_box(middle + edge - axes.y * 0.45, Vector3(0.24, 0.77, length), IRON, axes)
			_box(middle + edge - axes.y * 0.83, Vector3(0.37, 0.09, length), STEEL, axes)

	# Slabs invade the bolted steel deck at different rates across its width.
	for i in 54:
		var z := -104.5 - i
		var axes := Basis(Vector3.RIGHT, -atan(0.2) if z < -110 and z > -150 else 0.0)
		var length := 1.0 / axes.z.z
		var center := Vector3(0, _level(z), z)
		for column in 4:
			var x := column - 1.5
			var ancient := i >= 27 + int(sin(column * 4.9 + i * 1.2) * 7.0) - absf(x) * 3.0
			var p := center + Vector3.RIGHT * x
			_box(p - axes.y * 0.08, Vector3(0.988, 0.16, length - 0.012), SLAB if ancient else PLATE, axes)
			if not ancient:
				for s: float in SIDES:
					var bolt := p + axes * Vector3(0.421 * s, 0, 0.412)
					_pipe(bolt - axes.y * 0.01, bolt + axes.y * 0.012, 0.047, STEEL)
		if i % 2 == 0:
			_box(center - axes.y * 0.68, Vector3(4.46, 0.36, 0.29), IRON if i < 26 else BASALT, axes)
	for side: float in SIDES:
		for i in 27:
			var z := -104.0 - i * 2.0
			var a := Vector3(side * 1.89, _level(z), z)
			var b := Vector3(a.x, _level(z - 2), z - 2)
			var stone := i >= (12 if side > 0 else 15)
			var foot := a.lerp(b, 0.055)
			if stone:
				_box(foot + Vector3.UP * 0.47, Vector3(0.31, 1.08, 0.33), BASALT)
				_box(foot + Vector3.UP * 0.94, Vector3(0.34, 0.12, 0.38), BRASS)
				_stamp(_tip, foot + Vector3.UP * 1.16, Vector3(0.31, 0.35, 0.33), SHALE, Basis(Vector3.RIGHT, PI))
				_bar(a + Vector3.UP * 0.13, b + Vector3.UP * 0.13, 0.26, BASALT, 0.32)
				_bar(a + Vector3.UP * 0.85, b + Vector3.UP * 0.85, 0.23, BASALT, 0.16)
				_bar(a + Vector3.UP * 0.94, b + Vector3.UP * 0.94, 0.19, BRASS, 0.036)
				for s: float in SIDES:
					var base := a.lerp(b, 0.5 + s * 0.35) + Vector3.UP * 0.24
					var apex := a.lerp(b, 0.5) + Vector3.UP * 0.82
					_bar(base, apex, 0.108, BASALT)
					_bar(base + Vector3.LEFT * side * 0.06, apex + Vector3.LEFT * side * 0.06, 0.022, COAL)
			else:
				_box(foot + Vector3.UP * 0.45, Vector3(0.13, 1.16, 0.13), IRON)
				_box(foot + Vector3.UP * 0.12, Vector3(0.22, 0.31, 0.25), STEEL)
				_bar(a + Vector3.UP * 0.09, b + Vector3.UP * 0.09, 0.078, IRON, 0.19)
				for h: float in [0.51, 1.02]:
					_pipe(a + Vector3.UP * h, b + Vector3.UP * h, 0.075, STEEL)
					_pipe(foot + Vector3.UP * h, foot + Vector3.UP * h + Vector3.FORWARD * 0.16, 0.113, IRON)
			if i % 3 == 1:
				var lamp := foot + Vector3(0, 0.69, 0.185)
				_box(lamp, Vector3(0.23, 0.4, 0.16), BRASS if stone else IRON)
				_box(lamp + Vector3.BACK * 0.088, Vector3(0.106, 0.26, 0.024), FIRE if stone else ARC)
				for k in 3:
					_box(lamp + Vector3(0, (k - 1) * 0.082, 0.11), Vector3(0.17, 0.019, 0.026), IRON)
				var color := Color(0.91, 0.079, 0.012, 0) if stone else Color(0.18, 0.42, 0.46, 0)
				_stamp(_quad, lamp + Vector3.BACK * 0.13, Vector3(1.02, 1.23, 1), color)
				if i % 6 == (1 if side > 0 else 4):
					_light(lamp + Vector3(-side * 0.3, 0.05, 0.28), "ff481d" if stone else "a1d2d5", 1.55, 4.45)


func _enclosure() -> void:
	var middle := (VAULT + NADIR) * 0.5
	var height := VAULT - NADIR
	for side: float in SIDES:
		_box(Vector3(48 * side, middle, -131), Vector3(1, height, 54), SHALE)
	for y: float in [NADIR, VAULT]:
		_box(Vector3(0, y, -131), Vector3(96, 1, 54), SHALE)
	for entry: bool in [true, false]:
		var z := -104.0 if entry else -158.0
		var y := _level(z)
		var inward := Vector3.FORWARD if entry else Vector3.BACK
		var base := Vector3(0, y, z) + inward * 0.23
		# Continuous reveals extend all the way to the parent bulkheads. Only
		# the four-metre-wide gate itself is open, from sill to lintel.
		_box(base + Vector3.DOWN * ((y - NADIR) * 0.5), Vector3(96, y - NADIR, 0.46), SHALE)
		_box(base + Vector3.UP * ((VAULT - y + 3.5) * 0.5), Vector3(96, VAULT - y - 3.5, 0.46), SHALE)
		for side: float in SIDES:
			_box(base + Vector3(side * 25, 1.75, 0), Vector3(46, 3.5, 0.46), SHALE)
			for i in 16:
				var x := side * (3.44 + i * 2.83)
				var depth := _rng.randf_range(0.5, 1.2 if i < 4 else 5.2)
				var p := Vector3(x, middle, z) + inward * (depth * 0.5 + 0.29)
				_box(p, Vector3(2.68, height, depth), BASALT if i % 3 else SHALE)
				if i > 2:
					var offset := inward * (depth * 0.5 + 0.01)
					var seam := Vector3(x, _rng.randf_range(-47, 19), z) + offset + inward * (depth * 0.5 + 0.29)
					_box(seam, Vector3(0.09, _rng.randf_range(5, 39), 0.065), COAL)
			var jamb := base + Vector3.RIGHT * (side * 2.52) + inward * 1.08
			_box(jamb + Vector3.UP * 2.12, Vector3(1.02, 4.24, 0.81), IRON if entry else BASALT)
			_box(jamb + Vector3.UP * 1.87 + inward * 0.43, Vector3(0.42, 3.74, 0.15), BRASS)
			_box(jamb + Vector3.UP * 1.86 + inward * 0.53, Vector3(0.071, 3.33, 0.055), ARC if entry else FIRE)
			for j in 5:
				_box(jamb + Vector3.UP * (0.22 + j * 0.79) + inward * 0.61, Vector3(0.65, 0.088, 0.17), IRON)
			if not entry:
				# Receding lancets fold down around the human-scale door.
				for j in 6:
					var x := side * (2.6 + 0.91 * j)
					var start := base + Vector3(x, 0, 1.81 - j * 0.16)
					var knee := start + Vector3.UP * (4.3 + 1.37 * j)
					var peak := base + Vector3(0, 6.68 + 2.43 * j, 1.81 - j * 0.16)
					_bar(start, knee, 0.62, BASALT, 0.68)
					_bar(knee, peak, 0.62, BASALT, 0.68)
					var offset := Vector3.BACK * 0.36
					_bar(knee + offset, peak + offset, 0.065, FIRE if j == 0 else BRASS)
					_bar(start + offset, knee + offset, 0.056, COAL if j % 2 else BRASS)
					_stamp(_tip, knee + Vector3.UP * (2.0 + j * 0.32), Vector3(0.6, 4.1 + j * 0.64, 0.76), BASALT, Basis(Vector3.RIGHT, PI))
			for i in 3:
				var p := base + Vector3(side * (2.79 + i * 0.92), -40, 0) + inward * 1.27
				_box(p, Vector3(0.84, 80, 2.1), BASALT)
				_box(p + inward * 1.08, Vector3(0.065, 76, 0.13), COAL)
		_box(base + Vector3.UP * 3.87 + inward * 1.16, Vector3(6.24, 0.72, 1.39), IRON)
		_box(base + Vector3.UP * 3.69 + inward * 1.89, Vector3(4.58, 0.082, 0.11), ARC if entry else GOLD)
		_light(base + Vector3.UP * 3.25 + inward * 2.32, "a8d2da" if entry else "ff6636", 4.8, 7.4)


func _cliff(side: float) -> void:
	# Serrated basalt organ pipes emerge from both ends of the void. Keeping
	# the long axes nearly parallel makes the smaller mine cuts read to scale.
	for i in 68:
		var x := side * _rng.randf_range(32, 47)
		var z := _rng.randf_range(-152.5, -109.5)
		var width := _rng.randf_range(2.3, 7.5)
		var axes := Basis(Vector3.UP, _rng.randf_range(-0.46, 0.46))
		var top := _rng.randf_range(-27.0, 48.0)
		var shade := SHALE if i % 3 else BASALT
		_box(Vector3(x, (NADIR + top) * 0.5, z), Vector3(width, top - NADIR, width), shade, axes)
		_stamp(_tier, Vector3(x, top + 2.4, z), Vector3(width, 4.8, width), shade, axes * Basis(Vector3.RIGHT, PI))
		var hang := _rng.randf_range(29.0, 80.0)
		_stamp(_tip, Vector3(x * 0.81, (hang + VAULT) * 0.5, z), Vector3(width, VAULT - hang, width), shade, axes)
	for i in 17:
		var x := side * _rng.randf_range(5.8, 29.0)
		var z := _rng.randf_range(-153, -109)
		var top := _rng.randf_range(-64, -15) if i > 3 else _rng.randf_range(1, 22)
		if i < 4:
			x = side * (18.1 + 2.8 * (i % 2))
			z = -112.0 - i * 13.4
		var w := _rng.randf_range(1.85, 4.38)
		var crown := Vector3(x, top, z)
		var height := top - NADIR
		var yaw := Basis(Vector3.UP, 0.54 * side)
		_box(crown - Vector3.UP * (height * 0.5), Vector3(w, height, w), BASALT, yaw)
		_stamp(_tip, crown + Vector3.UP * (w * 1.67), Vector3(w, w * 3.34, w), SHALE, yaw * Basis(Vector3.RIGHT, PI))
		for j in 4:
			var frame := yaw * Basis(Vector3.UP, j * PI * 0.5)
			var face := crown + frame.z * (w * 0.5)
			var offset := frame.x * (w * 0.39)
			_box(face - Vector3.UP * 20, Vector3(w * 0.45, 40, 0.24), SHALE, frame)
			_box(face + frame.z * 0.15 - Vector3.UP * 9, Vector3(0.073, 17, 0.085), COAL, frame)
			_box(face + offset - Vector3.UP * 26, Vector3(0.27, 54, 0.32), BASALT, frame)
			_stamp(_tip, face + offset + Vector3.UP * w, Vector3(0.31, 2.3 * w, 0.35), BRASS, frame * Basis(Vector3.RIGHT, PI))
			for k in 3:
				var center := face + frame.z * 0.22 - Vector3.UP * (1.4 + k * 0.51)
				_bar(center, center + offset + Vector3.UP * 0.97, 0.107, BRASS)
				_bar(center, center - offset + Vector3.UP * 0.97, 0.107, BRASS)


func _rib(side: float, z: float, span: float, height: float) -> void:
	var root := Vector3(side * span * 1.18, -34, z)
	var shoulder := Vector3(side * span, height * 0.12, z)
	var crown := Vector3(0, height, z)
	var a := root
	var outer := root + Vector3.RIGHT * side * 3.7
	var weight := span / 13.0
	for i in 24:
		var t := (i + 1.0) / 24.0
		var b := root.bezier_interpolate(shoulder, Vector3(side * span, height * 0.69, z), crown, t)
		var normal := Vector3(side * (b.y - a.y), -side * (b.x - a.x), 0).normalized()
		var next := b + normal * (weight * lerpf(3.22, 1.06, t))
		var thickness := weight * lerpf(1.9, 0.52, t)
		_bar(a, b, thickness, BONE, thickness * 1.54)
		_bar(outer, next, thickness * 0.52, BASALT, thickness * 1.05)
		_bar(a, next, thickness * 0.28, BASALT)
		_bar(b, next, thickness * 0.36, BONE)
		for s: float in SIDES:
			var offset := Vector3.BACK * (s * thickness * 0.78)
			_bar(a + offset, b + offset, thickness * 0.21, BASALT)
			_bar(a + offset * 1.14, b + offset * 1.14, thickness * 0.049, BRASS)
		if i % 2 == 1 and i < 22:
			var axis := Basis(Vector3.BACK, atan2(-normal.x, normal.y))
			var fang := (1.35 + 0.74 * sin(t * PI)) * weight
			_stamp(_tip, b - normal * (fang * 0.5), Vector3(thickness, fang, thickness * 1.04), BONE, axis)
			_pipe(b + Vector3.BACK * thickness, b + Vector3.FORWARD * thickness, 0.53 * thickness, BRASS)
		a = b
		outer = next
	if side > 0:
		_box(crown, Vector3(1.12, 1.92, 1.46), SHALE)
		_stamp(_tip, crown - Vector3.UP * 1.8, Vector3(0.64, 2.5, 0.76), BRASS)
	_bar(root, Vector3(side * (span * 1.18 + 5), NADIR, z), 2.25, BASALT, 3.3)
	var joint := root.bezier_interpolate(shoulder, Vector3(side * span, height * 0.69, z), crown, 0.5)
	for i in 3:
		var knee := joint + Vector3(side * 5.7, 4.8 + i * 2.42, 0)
		var end := Vector3(side * 43, height * 0.84 + i * 7.2, z)
		_bar(joint, knee, 0.86, BASALT, 1.5)
		_bar(knee, end, 0.71, BONE, 1.21)
		_stamp(_tip, knee + Vector3.DOWN * 1.53, Vector3(1, 3.1, 1.48), BASALT)


func _mine(side: float) -> void:
	var x := side * (25.0 if side > 0 else 27.5)
	var z := -137.0 if side > 0 else -121.0
	var tower := Vector3(x, 0, z)
	for s: float in SIDES:
		for t: float in SIDES:
			_box(tower + Vector3(s * 2.14, -44, t * 2.14), Vector3(0.37, 264, 0.37), IRON)
		for i in 30:
			var y := 76.0 - i * 6.5
			for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
				var p := tower + Vector3.UP * y + axis * (s * 2.14)
				var offset := axis.cross(Vector3.UP) * 2.14
				_bar(p - offset, p + offset, 0.24, IRON)
				_bar(p - offset, p + offset - Vector3.UP * 6.5, 0.19, STEEL)
				_bar(p + offset, p - offset - Vector3.UP * 6.5, 0.19, IRON)
			if i % 3 == 0:
				if s > 0:
					_box(tower + Vector3(0, y, 0), Vector3(5.74, 0.29, 5.74), IRON)
				_work_lamp(tower + Vector3(-side * 2.82, y + 0.51, s * 2.72), side)
	for i in 4:
		var y := 17.5 - i * 19.5
		var p := Vector3(x + side * 2.4, y, -131)
		_box(p, Vector3(1.8, 0.26, 54), IRON)
		for h: float in [-1.49, 0.61, 1.1]:
			_box(p + Vector3(-side * 0.85, h, 0), Vector3(0.104, 0.095, 54), STEEL)
		for j in 24:
			var post := p + Vector3(-side * 0.85, 0, 26.8 - j * 2.25)
			_box(post + Vector3.UP * 0.55, Vector3(0.082, 1.1, 0.082), STEEL)
			_bar(post, post + Vector3(0, -1.49, -2.25), 0.13, IRON)
			if (i + j) % 5 == 0:
				_work_lamp(post + Vector3.UP * 1.26, side)
	for i in 7:
		var offset := i * 0.64
		var a := Vector3(side * (6.5 + offset), 20 + 1.8 * offset, -104.8)
		var b := tower + Vector3(0, 17.5 + offset, 0)
		var c := Vector3(side * (11 + offset), 24.0 - offset, -157.3)
		var weight := 0.46 if i % 3 == 0 else 0.134
		_cable(a, b, 11.5 + i * 0.69, weight)
		_cable(b, c, 8.76 + i * 0.93, weight)
		_cable(a - Vector3.UP * 26, b - Vector3.UP * 32, 17 + i * 0.51, weight * 0.8)
	for i in 3:
		var first := Vector3(side * (4.6 + i * 1.6), 0, -111.0 - side * 1.6)
		var last := Vector3(side * (7.1 + i * 2.8), 0, -149.0 + side)
		_cable(first + Vector3.UP * 46, last + Vector3.UP * 34, 26.0 - i * 2.7, 0.28 + i * 0.13)
		_pipe(first + Vector3.UP * 46, first + Vector3.UP * VAULT, 0.39, IRON)
		_pipe(last + Vector3.UP * 34, last + Vector3.UP * VAULT, 0.48, IRON)
	_lift(Vector3(side * 12.8, -5.7 + side * 6.8, -134 - side * 8.7), side)
	_lift(Vector3(side * 19.6, -26.4 - side * 8.3, -127 + side * 9.4), side)


func _work_lamp(p: Vector3, side: float) -> void:
	_box(p, Vector3(0.23, 0.32, 0.54), IRON)
	_box(p + Vector3.LEFT * side * 0.14, Vector3(0.108, 0.19, 0.39), ARC)
	_stamp(_quad, p + Vector3.LEFT * side * 0.25, Vector3(3.4, 2.26, 1), Color(0.26, 0.53, 0.62, 0), Basis(Vector3.UP, -side * PI * 0.5))


func _lift(base: Vector3, side: float) -> void:
	for h: float in [0.0, 2.52]:
		_box(base + Vector3.UP * h, Vector3(2.28, 0.18, 2.32), IRON)
		_box(base + Vector3.UP * (h + 0.084), Vector3(2.31, 0.057, 2.35), BRASS)
	for s: float in SIDES:
		for t: float in SIDES:
			var foot := base + Vector3(s * 1.04, 0, t * 1.04)
			_box(foot + Vector3.UP * 1.25, Vector3(0.117, 2.5, 0.117), STEEL)
			_bar(foot + Vector3.UP * 2.52, base + Vector3.UP * 3.57, 0.082, STEEL)
		for i in 9:
			var post := base + Vector3((i - 4) * 0.21, 1.25, s * 1.04)
			_box(post, Vector3(0.042, 2.5, 0.042), IRON)
		_bar(base + Vector3(-1, 0, s), base + Vector3(1, 2.52, s), 0.076, BRASS)
		var cable := base + Vector3(0, 3.47, s * 0.125)
		_pipe(cable, Vector3(cable.x, VAULT, cable.z), 0.085, STEEL)
		_box(base + Vector3(s, 1.12, 0), Vector3(0.085, 0.075, 2.1), STEEL)
	_box(base + Vector3.UP * 2.37, Vector3(1.24, 0.09, 0.23), ARC)
	_work_lamp(base + Vector3(-side * 1.03, 2.73, 0), side)
	_light(base + Vector3.UP * 2.02, "a0d6df", 2.66, 5.8)


func _hanging_altar() -> void:
	_altar.name = "The Unmoored Altar"
	_altar.position = ANCHOR
	add_child(_altar)
	_altar.add_child(_orbit)
	# The point is four metres over the deck. Hairline gaps between the
	# inverted steps expose the much hotter, narrower pyramid inside.
	_stamp(_tip, Vector3.UP * 1.51, Vector3(3.02, 3.23, 3.02), OBSIDIAN)
	_stamp(_tip, Vector3.UP * 0.13, Vector3(0.65, 2.31, 0.65), GOLD)
	for i in 6:
		var y := 1.32 + i * 1.41
		var w := 4.18 + i * 2.41
		var p := Vector3.UP * (y + 0.66)
		_stamp(_tier, p, Vector3(w, 1.32, w), OBSIDIAN)
		_box(Vector3.UP * (y + 1.36), Vector3(w * 0.89, 0.103, w * 0.89), FIRE if i % 2 == 0 else COAL)
		_box(Vector3.UP * (y + 1.24), Vector3(w + 0.14, 0.18, w + 0.14), BRASS)
		for face in 4:
			var axes := Basis(Vector3.UP, face * PI * 0.5)
			for j in range(-i - 1, i + 2):
				var a := axes * Vector3(j * 0.87, y + 0.02, w * 0.36)
				var b := axes * Vector3(j * 1.21, y + 1.28, w * 0.5)
				_bar(a, b, 0.21, OBSIDIAN)
				if (i + j) % 3 == 0:
					var offset := axes.z * 0.15
					_bar(a.lerp(b, 0.36) + offset, b + offset, 0.041, FIRE)
	_box(Vector3.UP * 9.96, Vector3(17.6, 0.49, 17.6), OBSIDIAN)
	_box(Vector3.UP * 10.26, Vector3(17.19, 0.11, 17.19), GOLD)
	_box(Vector3.UP * 10.61, Vector3(18.42, 0.58, 18.42), OBSIDIAN)
	for face in 4:
		var axes := Basis(Vector3.UP, face * PI * 0.5)
		# Four deeply cut faces, each carrying a broken incandescent sigil.
		var point := axes * Vector3(0, 1.18, 1.88)
		var high := axes * Vector3(0, 10.82, 9.63)
		_bar(point, high, 0.66, OBSIDIAN)
		_bar(point + axes.z * 0.49, high + axes.z * 0.49, 0.108, GOLD)
		for side: float in SIDES:
			var tip := axes * Vector3(side * 8.79, 10.84, 8.79)
			var low := axes * Vector3(side * 0.75, 0.4, 0.75)
			_bar(low, tip, 0.57, OBSIDIAN)
			_bar(low + axes.z * 0.34, tip + axes.z * 0.34, 0.073, BRASS)
			for j in 3:
				var a := point.lerp(high, 0.39 + j * 0.14) + axes.z * 0.39
				var b := point.lerp(high, 0.68 + j * 0.11) + axes.x * side * (2.36 + 0.71 * j)
				_bar(a, b, 0.31, OBSIDIAN)
				_bar(a + axes.z * 0.24, b + axes.z * 0.24, 0.072, FIRE)
		for i in 13:
			var x := (i - 6) * 1.4
			var p := axes * Vector3(x, 10.87, 8.37)
			var height := 1.13 + 3.17 * pow(absf(x) / 8.4, 4.0) + (1.56 if i % 3 == 0 else 0.0)
			var lean := axes * Basis(Vector3.RIGHT, PI - 0.23)
			_stamp(_tip, p - lean.y * (height * 0.5), Vector3(0.73, height, 0.73), OBSIDIAN, lean)
			_stamp(_tip, p - Vector3.UP * 1.72, Vector3(0.59, 3.35, 0.59), OBSIDIAN, axes)
			_box(p + axes.z * 0.89 - Vector3.UP * 0.24, Vector3(0.082, 0.34, 0.09), FIRE, axes)
	_stamp(_quad, Vector3(0, -0.83, 0.42), Vector3(5.7, 5.7, 1), Color(2.1, 0.18, 0.012, 0))
	_flush(_altar)

	# A slowly precessing, fractured orbit. The gaps are large enough to see
	# the moving fragments in silhouette against the stationary cliff lights.
	for i in 64:
		var angle := i * TAU / 64.0
		var axes := Basis(Vector3.UP, angle)
		var radius := 7.29 + _rng.randf_range(-0.43, 0.69)
		var p := axes.z * radius + Vector3.UP * (4.4 + 1.45 * sin(angle + 0.66))
		if i % 9 < 6:
			var tangent := axes * Basis(Vector3.BACK, -0.19 * cos(angle + 0.66))
			_box(p, Vector3(0.58, 0.17, 0.23), BRASS, tangent)
			_box(p + axes.z * 0.138, Vector3(0.48, 0.046, 0.06), FIRE, tangent)
		var h := _rng.randf_range(0.42, 2.41) if i % 5 == 0 else _rng.randf_range(0.09, 0.67)
		var shard := p + axes.z * _rng.randf_range(0.45, 1.67) + Vector3.UP * _rng.randf_range(-1.7, 0.93)
		var twist := axes * Basis.from_euler(Vector3(-0.33, angle, sin(angle * 7.0) * 0.47))
		_stamp(_tier, shard, Vector3(h * 0.32, h, h * 0.42), OBSIDIAN, twist)
		if i % 5 == 0:
			_box(shard + twist.z * (h * 0.22), Vector3(0.043, h * 0.76, 0.05), COAL, twist)
	_flush(_orbit)


func _atmosphere() -> void:
	var inspection := Vector3(-2.1, 10.2, -115.8)
	for side: float in SIDES:
		var hook := inspection + Vector3(side * 0.58, 0.71, 0)
		_pipe(hook, hook + Vector3.UP * 11.08, 0.069, STEEL)
		_bar(hook + Vector3.UP * 11, hook + Vector3(-side * 0.58, 15, 0), 0.12, IRON)
	_pipe(inspection + Vector3.UP * 14.94, Vector3(inspection.x, VAULT, inspection.z), 0.21, IRON)
	_box(inspection + Vector3.UP * 0.62, Vector3(1.6, 0.41, 0.87), IRON)
	_box(inspection + Vector3.UP * 0.39, Vector3(1.32, 0.079, 0.59), ARC)
	for i in 7:
		_box(inspection + Vector3((i - 3) * 0.2, 0.34, 0), Vector3(0.04, 0.046, 0.69), STEEL)
	_stamp(_quad, inspection, Vector3(6, 5, 1), Color(0.29, 0.53, 0.57, 0), Basis(Vector3.RIGHT, PI * 0.5))
	_stamp(_quad, Vector3(0, 8.1, -154.5), Vector3(61, 55, 1), Color(1.28, 0.09, 0.016, 1))
	_stamp(_quad, Vector3(0, 5, -154.1), Vector3(9, 81, 1), Color(0.63, 0.047, 0.008, 1))
	for side: float in SIDES:
		var axes := Basis(Vector3.UP, -side * PI * 0.5)
		_stamp(_quad, Vector3(side * 31, 13, -131), Vector3(52, 84, 1), Color(0.077, 0.21, 0.25, 1), axes)
		_stamp(_quad, Vector3(side * 21, -34, -131), Vector3(54, 85, 1), Color(0.55, 0.022, 0.004, 1), axes)
		for i in 3:
			var p := Vector3(side * (10.0 + 4.7 * i), -24.0 - 21.0 * i, -131.0 + side * (i - 1) * 7.4)
			_stamp(_quad, p, Vector3(58, 63, 1), Color(0.32, 0.012, 0.004, 1), Basis(Vector3.RIGHT, -PI * 0.5))
	_flush(self)
	var sparks := MultiMesh.new()
	sparks.transform_format = MultiMesh.TRANSFORM_3D
	sparks.mesh = _quad
	sparks.instance_count = 2150
	for i in sparks.instance_count:
		var side := -1.0 if i % 2 else 1.0
		var p := Vector3(side * _rng.randf_range(3.6, 31.0), _rng.randf_range(0, 80), _rng.randf_range(-155, -107))
		sparks.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	var embers := MultiMeshInstance3D.new()
	embers.multimesh = sparks
	embers.material_override = _shader(CINDERS)
	embers.custom_aabb = AABB(Vector3(-34, -71, -158), Vector3(68, 82, 54))
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(embers)

	# A cold inspection light and the furnace point are the only shadow maps.
	_spot(inspection, Vector3(0, -1.6, -118), "a9d2db", 27, 21, 23)
	_spot(ANCHOR + Vector3.DOWN * 1.43, Vector3(0, -5.8, -139), "ff5626", 12, 10, 48)
	_light(Vector3(0, 0.5, -133.7), "ff3b12", 8.6, 12.7)
	_light(Vector3(0, 8.4, -151.1), "ff3417", 21.0, 20.5)
	_light(Vector3(0, -1.3, -153), "ff411c", 8.0, 10.6)
	for side: float in SIDES:
		_light(Vector3(side * 8.4, 2.87, -132.4), "ff6131", 9.8, 14.5)
		_light(Vector3(side * 15.2, 8.0, -118.8), "87c7d5", 18.0, 19.5)
		_light(Vector3(side * 6.1, -10.7, -126.8), "e83117", 6.5, 13.0)
		_light(Vector3(side * 12, -13.4, -149.3), "ec2912", 14.0, 20.0)


func _light(p: Vector3, tint: String, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = p
	lamp.light_color = Color(tint)
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.17
	lamp.light_volumetric_fog_energy = 0.31
	add_child(lamp)


func _spot(p: Vector3, target: Vector3, tint: String, energy: float, reach: float, angle: float) -> void:
	var lamp := SpotLight3D.new()
	lamp.position = p
	lamp.basis = Basis.looking_at(target - p, Vector3.BACK)
	lamp.light_color = Color(tint)
	lamp.light_energy = energy
	lamp.spot_range = reach
	lamp.spot_angle = angle
	lamp.spot_attenuation = 1.05
	lamp.spot_angle_attenuation = 0.86
	lamp.light_volumetric_fog_energy = 0.82
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.037
	add_child(lamp)
