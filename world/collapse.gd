extends Node3D

# The two failed bays share a casting pattern, but sheared in opposite directions.
const SIDES := [-1.0, 1.0]
const POUR := Color("85858124")
const SPALL := Color("a59f9124")
const AGGREGATE := Color("645f5624")
const DECK := Color("67696344")
const WALL := Color("898e8860")
const BLACK := Color("15191b80")
const STEEL := Color("48535a80")
const ZINC := Color("939d9c80")
const RUST := Color("9b563580")
const LEAD := Color("a23e2499")
const OCHRE := Color("d3984499")
const SALT := Color("bda883b2")
const BASALT := Color("422d2bb2")
const HEAT := Color("ff380ed0")
const SKY := Color("c9e9ecff")

# Vertex alpha selects the finish. UV.x is shared by all vertices of a suspended
# fragment so the whole piece lifts against gravity without deforming.
const SURFACE := """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 axis;
void vertex() {
    p = VERTEX;
    axis = abs(NORMAL);
    if (UV.x > 0.0) {
        float t = TIME*(0.38+0.3*fract(UV.x)) + UV.x;
        VERTEX += vec3(0.038*cos(t),0.116*sin(t),0.045*sin(t*0.67));
    }
}
float line(float d, float w, float aa) {
    return 1.0-smoothstep(w-aa,w+aa,abs(d));
}
void fragment() {
    float f = COLOR.a;
    vec2 q = axis.y > max(axis.x,axis.z) ? p.xz : (axis.x > axis.z ? p.zy : p.xy);
    vec4 bloom = texture(grain,q*0.0043);
    vec4 scale = texture(grain,q*0.027 + bloom.gb*0.009);
    vec4 chip = texture(grain,q*0.151);
    vec4 pore = texture(grain,q*1.11);
    float run = texture(grain,q*vec2(0.42,0.013)+scale.ra*0.002).b;
    float muck = dot(vec4(bloom.r,scale.b,chip.r,run),vec4(0.35,0.25,0.15,0.25));
    float leak = smoothstep(0.51,0.74,muck+0.12*(run-0.5));
    float loss = smoothstep(0.54,0.67,0.46*scale.g+0.33*chip.b+0.21*pore.g);
    float holes = smoothstep(0.71,0.87,chip.g*0.32+pore.a*0.68);
    vec3 base = COLOR.rgb*COLOR.rgb;
    float rough = 0.78;
    float metal = 0.0;
    float bump = 0.15;
    vec3 radiance = vec3(0.0);
    if (f > 0.2 && f < 0.32) {
        // Scored expansion joints and the remains of the trolley lane.
        vec2 grid = (p.xz+vec2(0.0,78.0))/vec2(2.0,2.6);
        vec2 edges = abs(fract(grid+0.5)-0.5)*vec2(2.0,2.6);
        float aa = clamp(length(fwidth(q))*0.45,0.001,0.05);
        float seam = line(min(edges.x,edges.y),0.008,aa);
        float lane = line(abs(p.x)-1.72,0.049,aa);
        lane += line(abs(p.x)-1.85,0.019,aa)*step(0.38,fract(p.z*1.5));
        base = mix(base,vec3(0.56,0.30,0.074),lane*(1.0-loss));
        base *= (1.0-0.82*seam)*smoothstep(0.0,0.46,4.1-abs(p.x));
        float film = smoothstep(0.46,0.55,bloom.b*0.51+scale.r*0.34+chip.g*0.15);
        base *= 1.0-0.38*film;
        rough = mix(0.61,0.14,film);
        bump = mix(0.084,0.018,film);
        // Blurred reflections of the two wells survive when SSR is disabled.
        vec3 ray = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
        vec2 hit = p.xz + ray.xz*(4.8/max(0.1,ray.y)) + (chip.rg-0.5)*0.72;
        float d = min(length(hit-vec2(-1.1,-85.5)),length(hit-vec2(1.1,-96.5)));
        radiance = vec3(0.12,0.18,0.19)*(1.0-smoothstep(0.1,2.6,d))*film;
        radiance += vec3(0.21,0.009,0.002)*smoothstep(96.0,104.0,-p.z)*film*(0.4+scale.b);
        // Dust collects at the toe of each pile, dulling the standing water.
        float side = p.z > -91.0 ? p.x : -p.x;
        float depth = min(abs(p.z+85.5),abs(p.z+96.5));
        float apron = length(max(vec2(side-0.26,depth-2.42),vec2(0.0)));
        float grit = 1.0-smoothstep(0.0,1.05,apron-0.42*scale.a);
        rough = mix(rough,0.86,grit);
        base = mix(base,vec3(0.27,0.24,0.21)*chip.r,grit)*(0.31+0.69*smoothstep(0.0,0.41,apron));
        radiance *= 1.0-grit;
    } else if (f > 0.32 && f < 0.43) {
        float paint = max(line(p.y-1.41,0.13,0.004),line(p.y-1.21,0.022,0.004));
        base = mix(base,vec3(0.32,0.052,0.022),paint*(1.0-loss));
        base *= 0.36+0.64*smoothstep(0.0,0.83,p.y-0.26*run);
    } else if (f > 0.43 && f < 0.65) {
        float oxide = smoothstep(0.54,0.7,0.64*muck+0.36*chip.a);
        base = mix(base,vec3(0.13,0.038,0.014)*(0.3+pore.r),oxide);
        if (f > 0.55) { base = mix(base,vec3(0.084,0.083,0.072),loss); }
        metal = (1.0-oxide)*(f < 0.55 ? 0.68 : 0.25);
        rough = 0.41+0.4*oxide;
        bump = 0.047;
    } else if (f > 0.65 && f < 0.76) {
        float strata = sin(89.0*(p.y+0.27*p.x+0.13*scale.r));
        base *= 0.78+0.22*strata;
        rough = 0.31;
    } else if (f > 0.76) {
        radiance = f > 0.9 ? base*2.6 : base*(1.37+0.36*sin(TIME*1.28+p.z*0.5)+chip.r);
    }
    base *= (0.69+0.59*pore.r)*(0.5+scale.r)*(1.0-0.61*holes);
    ALBEDO = base*mix(vec3(1.0),vec3(0.24,0.21,0.18),leak);
    METALLIC = metal;
    ROUGHNESS = clamp(rough-0.23*leak+0.19*(chip.b-0.5),0.11,0.96);
    NORMAL = normalize(NORMAL+mat3(VIEW_MATRIX)*((pore.rgb-0.5)+(chip.bgr-0.5)*0.63)*bump);
    EMISSION = radiance;
}
"""

var _rng := RandomNumberGenerator.new()
var _mesh := SurfaceTool.new()
var _solid: Callable


func build(solid: Callable) -> void:
	_solid = solid
	_rng.seed = 78413
	var bytes := PackedByteArray()
	bytes.resize(256 * 256 * 4)
	for i in range(0, bytes.size(), 4):
		bytes.encode_u32(i, _rng.randi())
	var grain := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, bytes)
	grain.generate_mipmaps()
	var finish := ShaderMaterial.new()
	finish.shader = Shader.new()
	finish.shader.code = SURFACE
	finish.set_shader_parameter("grain", ImageTexture.create_from_image(grain))
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_mesh.set_material(finish)
	_mesh.set_uv(Vector2.ZERO)
	_shell()
	for side: float in SIDES:
		var z := -85.5 if side < 0 else -96.5
		_well(side, z)
		_fall(side, z)
		_services(side, z)
	_duct()
	_threshold()
	var gallery := MeshInstance3D.new()
	gallery.name = "Subsidence gallery"
	_mesh.index()
	gallery.mesh = _mesh.commit()
	_mesh.clear()
	add_child(gallery)
	_dust()
	_solid = Callable()


func _rand(low: float, high: float) -> float:
	return _rng.randf_range(low, high)


func _tri(a: Vector3, b: Vector3, c: Vector3, facing: Vector3, tint: Color) -> void:
	var n := (b-a).cross(c-a).normalized()
	var reverse := n.dot(facing) > 0.0
	_mesh.set_normal(n if reverse else -n)
	_mesh.set_color(tint)
	_mesh.add_vertex(a)
	_mesh.add_vertex(c if reverse else b)
	_mesh.add_vertex(b if reverse else c)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, tint: Color) -> void:
	_tri(a, b, c, facing, tint)
	_tri(c, d, a, facing, tint)


func _box(p: Vector3, size: Vector3, tint: Color, axes := Basis.IDENTITY) -> void:
	for i in 3:
		var j := (i+1)%3
		var k := (i+2)%3
		var u := axes[j]*size[j]*0.5
		var v := axes[k]*size[k]*0.5
		for s: float in SIDES:
			var n := axes[i]*s
			var m := p+n*size[i]*0.5
			_quad(m-u-v, m+u-v, m+u+v, m-u+v, n, tint)


func _block(p: Vector3, size: Vector3, tint: Color) -> void:
	_box(p, size, tint)
	_solid.call(p, size)


func _rod(a: Vector3, b: Vector3, radius: float, tint: Color, count := 7, end_radius := -1.0) -> void:
	var n := (b-a).normalized()
	var u := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
	var v := n.cross(u)
	var r := radius if end_radius < 0 else end_radius
	var prev := u
	for i in range(1, count+1):
		var angle := TAU*i/count
		var next := u*cos(angle)+v*sin(angle)
		_quad(a+prev*radius, b+prev*r, b+next*r, a+next*radius, prev+next, tint)
		_tri(a, a+prev*radius, a+next*radius, -n, tint)
		_tri(b, b+next*r, b+prev*r, n, tint)
		prev = next


func _stencil(text: String, p: Vector3, height: float, side := 0.0) -> void:
	var signboard := Label3D.new()
	signboard.text = text
	signboard.font_size = 84
	signboard.pixel_size = height/62.0
	signboard.modulate = Color("d3c6a3")
	signboard.outline_size = 0
	signboard.shaded = true
	signboard.double_sided = false
	signboard.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	signboard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	signboard.position = p
	signboard.rotation.y = -side*PI*0.5
	add_child(signboard)


func _shell() -> void:
	_block(Vector3(0,-0.25,-91), Vector3(8,0.5,26), DECK)
	_solid.call(Vector3(0,5.05,-91), Vector3(8,0.5,26))
	for span: Vector2 in [Vector2(-78,-82.7), Vector2(-88.3,-93.7), Vector2(-99.3,-104)]:
		_box(Vector3(0,5.075,span.x*0.5+span.y*0.5), Vector3(8,0.55,span.x-span.y), POUR)
	for s: float in SIDES:
		_block(Vector3(s*4.25,2.4,-91), Vector3(0.5,4.8,26), WALL)
		_box(Vector3(s*3.95,0.17,-91), Vector3(0.1,0.34,26), STEEL)
		_box(Vector3(s*3.89,0.31,-91), Vector3(0.04,0.055,26), RUST)
		for i in 10:
			var z := -79.3-i*2.6
			_box(Vector3(s*3.995,2.4,z-1.29), Vector3(0.016,4.8,0.017), AGGREGATE)
			for h: float in [0.73,2.54,3.88]:
				for t: float in SIDES:
					var tie := Vector3(s*4,h,z+t*0.91)
					_rod(tie, tie-Vector3.RIGHT*s*0.008, 0.031, AGGREGATE)
					_rod(tie, tie-Vector3.RIGHT*s*0.01, 0.017, BLACK)
			# Flush drain traps. A few teeth have been levered out of their frames.
			var drain := Vector3(s*2.93,0.001,z)
			_box(drain, Vector3(0.38,0.002,1.12), BLACK)
			for j in 15:
				if _rng.randf() > 0.07:
					_box(drain+Vector3(0,0.003,j*0.073-0.51), Vector3(0.37,0.006,0.031), STEEL)
			for t: float in SIDES:
				_box(drain+Vector3(t*0.19,0.003,0), Vector3(0.022,0.007,1.12), ZINC)
	for z: float in [-79.1,-82.4,-88.7,-93.25,-99.6,-103.5]:
		_box(Vector3(0,4.59,z), Vector3(8,0.42,0.14), STEEL)
		_box(Vector3(0,4.37,z), Vector3(8,0.055,0.32), ZINC)
		for s: float in SIDES:
			_block(Vector3(s*3.88,2.2,z), Vector3(0.24,4.4,0.29), STEEL)
			_box(Vector3(s*3.745,2.2,z), Vector3(0.035,4.4,0.36), ZINC)
			_box(Vector3(s*3.71,1.4,z), Vector3(0.043,0.36,0.32), LEAD)
			_box(Vector3(s*3.45,4,z), Vector3(0.16,1.22,0.18), STEEL, Basis(Vector3.BACK,s*0.78))
			for h: float in [0.24,1.29,1.51,3.74]:
				_rod(Vector3(s*3.74,h,z),Vector3(s*3.67,h,z),0.038,BLACK,6)
	_stencil("EMERGENCY   /   EGRESS   04", Vector3(3.982,1.96,-85.6),0.19,1)
	_stencil("KEEP  CLEAR     //     DRAIN", Vector3(-3.982,1.94,-96.3),0.18,-1)
	for at: Vector3 in [Vector3(-3.63,2.48,-80.46),Vector3(3.63,2.48,-90.7)]:
		var s := signf(at.x)
		_box(at+Vector3(s*0.21,0,0),Vector3(0.33,0.31,1.11),STEEL)
		_box(at,Vector3(0.11,0.16,0.96),HEAT)
		for i in 8:
			_box(at+Vector3(-s*0.052,0,i*0.13-0.45),Vector3(0.027,0.22,0.019),BLACK)
		_spill(at-Vector3.RIGHT*s*0.37, Color("ff5c2a"), 2.1, 4.8)


func _well(s: float, z: float) -> void:
	var center := Vector3(s*1.1,4.8,z)
	_box(Vector3(-s*2.9,5.075,z),Vector3(2.2,0.55,5.6),POUR)
	# Stitch an irregular, double-lipped shear face to the rectangular roof bay.
	var outer: Array[Vector3] = []
	var inner: Array[Vector3] = []
	var rim: Array[Vector3] = []
	for i in 48:
		var a := TAU*i/48.0
		var radial := Vector3(cos(a),0,sin(a))
		outer.append(center+radial*Vector3(2.9,0,2.8)/maxf(absf(radial.x),absf(radial.z)))
		var lip := center+radial*_rand(1.68,2.61)
		inner.append(lip)
		rim.append(lip+radial*_rand(-0.28,0.21)+Vector3.UP*_rand(0.32,0.84))
		if i%2 == 0:
			var root := lip+radial*0.36+Vector3.UP*0.17
			var kink := root-radial*0.82
			var tip := kink-radial*_rand(0.08,0.72)+Vector3.DOWN*_rand(0.09,1.27)
			_rod(root,kink,0.021,RUST)
			_rod(kink,tip,0.019,RUST)
	for i in outer.size():
		_quad(outer[i-1],outer[i],inner[i],inner[i-1],Vector3.DOWN,POUR)
		_quad(inner[i-1],inner[i],rim[i],rim[i-1],center-inner[i],SPALL if i%3 else AGGREGATE)
		_quad(rim[i-1],rim[i],outer[i]+Vector3.UP*0.55,outer[i-1]+Vector3.UP*0.55,Vector3.UP,AGGREGATE)
	for t: float in SIDES:
		_box(center+Vector3(t*2.95,2.55,0),Vector3(0.1,4.6,5.6),AGGREGATE)
		_box(center+Vector3(0,2.55,t*2.85),Vector3(5.8,4.6,0.1),POUR)
	_box(center+Vector3.UP*4.8,Vector3(5.8,0.12,5.6),SKY)
	for i in 13:
		_box(center+Vector3(i*0.45-2.7,4.38,0),Vector3(0.24,0.31,5.6),STEEL)
	for i in 5:
		var a := center+Vector3(i*0.24-0.51,0.24,-2.8)
		var kink := a+Vector3(0,-0.54,1.64)
		_rod(a,kink,0.018,RUST)
		_rod(kink,kink+Vector3(0.17,-_rand(0.32,1.26),0.57),0.018,RUST)
	var key := SpotLight3D.new()
	key.position = center+Vector3(s*0.55,2.53,-0.69)
	key.basis = Basis.looking_at(Vector3(-s*3.26,-7.3,1.1),Vector3.UP)
	key.light_color = Color("b3dae1")
	key.light_energy = 12.0
	key.light_volumetric_fog_energy = 2.7
	key.spot_range = 11.9
	key.spot_attenuation = 0.78
	key.spot_angle = 20.0 if s < 0 else 17.0
	key.spot_angle_attenuation = 0.64
	key.shadow_enabled = s < 0
	key.shadow_bias = 0.029
	add_child(key)
	_spill(Vector3(-s*1.32,2.65,z+0.8),Color("96b9bb"),1.5,5.9)


# Broken aggregate has a sheared flat face and a smaller, offset second ring.
func _stone(p: Vector3, size: Vector3, axes: Basis, tint: Color) -> void:
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	var shift := axes*Vector3(size.x*_rand(-0.16,0.16),0,size.z*_rand(-0.19,0.19))
	var h := axes.y*size.y*0.5
	var count := 7 if size.x > 0.3 else 5
	for i in count:
		var a := TAU*(i+_rand(-0.23,0.23))/count
		var edge := axes*Vector3(cos(a)*size.x,0,sin(a)*size.z)
		top.append(p+shift+h+edge*_rand(0.23,0.49))
		bottom.append(p-h*_rand(0.76,1.3)+edge*_rand(0.37,0.6))
	for i in count:
		_tri(p+shift+h,top[i-1],top[i],axes.y,tint)
		_tri(p-h,bottom[i-1],bottom[i],-axes.y,tint)
		_quad(bottom[i-1],bottom[i],top[i],top[i-1],bottom[i]+bottom[i-1]-2.0*(p-h),tint)


func _slab(p: Vector3, size: Vector3, tilt: float, yaw: float) -> void:
	var axes := Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,tilt)
	var shape: CollisionShape3D = _solid.call(p,size)
	shape.basis = axes
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	var fracture: Array[Vector3] = []
	var h := axes.y*size.y*0.5
	# Walk the four edges in casting order; don't round off the short ends.
	for corner in 4:
		var start := Vector3(1 if corner in [0,3] else -1,0,1 if corner < 2 else -1)
		var travel := Vector3(-start.x*2,0,0) if corner%2 == 0 else Vector3(0,0,-start.z*2)
		var steps := ceili((size*travel).length()*2.2)
		for j in steps:
			var u := start+travel*(float(j)/steps)
			var edge := axes*(size*u*0.5)
			var ray := edge.normalized()
			top.append(p+h+edge+ray*_rand(-0.14,0.04))
			bottom.append(p-h+edge+ray*_rand(-0.14,0.09))
			fracture.append(p+edge+ray*_rand(-0.035,0.15)+h*_rand(-0.63,0.68))
	for i in top.size():
		var n := fracture[i]-p
		_tri(p+h,top[i-1],top[i],axes.y,POUR)
		_tri(p-h,bottom[i-1],bottom[i],-axes.y,POUR)
		_quad(top[i-1],top[i],fracture[i],fracture[i-1],n,SPALL)
		_quad(bottom[i-1],bottom[i],fracture[i],fracture[i-1],n,AGGREGATE if i%4 == 0 else POUR)
	for i in floori(size.x/0.24):
		var start := p+axes*Vector3(i*0.24-size.x*0.5+0.18,0.04,size.z*0.5-0.23)
		var kink := start+axes.z*_rand(0.36,0.61)
		_rod(start,kink,0.016,RUST,6)
		_rod(kink,kink+axes*Vector3(_rand(-0.11,0.11),_rand(-0.33,0.14),_rand(0.03,0.37)),0.014,RUST,6)


func _fall(s: float, z: float) -> void:
	# A low apron fills the footprint, with the high core recessed from the
	# walking side. Both lie inside the same 4.35 x 5 m envelope.
	_solid.call(Vector3(s*1.825,0.27,z),Vector3(4.35,0.54,5))
	_solid.call(Vector3(s*2.22,0.79,z),Vector3(3.56,1.58,3.52))
	if s < 0:
		_slab(Vector3(-1.92,1.87,z-0.34),Vector3(4.85,0.46,2.5),-0.81,0.16)
		_slab(Vector3(-1.63,0.74,z+1.53),Vector3(3.48,0.38,1.23),-0.32,-0.19)
	else:
		# One piece still hangs from the outer edge of the second breach.
		_slab(Vector3(2.63,4.08,z-0.95),Vector3(3.18,0.41,1.69),0.58,0.24)
		_slab(Vector3(1.63,2.04,z+0.28),Vector3(4.53,0.49,2.44),1.08,-0.27)
		_slab(Vector3(2.04,1.31,z-1.28),Vector3(3.92,0.43,1.81),0.59,0.11)
		_slab(Vector3(1.93,0.56,z+1.71),Vector3(3.49,0.34,1.02),0.23,0.14)
	for i in 8:
		for j in 9:
			var x := 0.12+i*0.51+_rand(-0.09,0.09)
			var d := -2.04+j*0.51+_rand(-0.11,0.11)
			var h := _rand(0.42,0.82)+minf(1.0,x*0.55)*(1.0-absf(d)*0.4)*_rand(0.9,1.72)
			var size := Vector3(_rand(0.67,1.21),h+0.13,_rand(0.72,1.37))
			if i == 0:
				size.x = 0.74
				size.z = 0.78
			var axes := Basis.from_euler(Vector3(_rand(-0.22,0.22),_rand(-0.8,0.8),_rand(-0.35,0.35)))
			_stone(Vector3(s*x,h*0.43,z+d),size,axes,AGGREGATE if i%3 == 0 else POUR)
	for i in 225:
		var r := 0.028+0.39*pow(_rng.randf(),3.0)
		var x := _rand(-1.63,3.8)
		var d := _rand(-3.79,3.79)
		if x < -0.51 or absf(d) > 2.86:
			r *= 0.27
		var axes := Basis.from_euler(Vector3(_rand(-0.4,0.4),_rand(0,TAU),_rand(-0.51,0.51)))
		_stone(Vector3(s*x,r*0.12,z+d),Vector3(r*1.8,r*0.89,r*1.42),axes,SPALL if i%3 else AGGREGATE)


func _services(s: float, z: float) -> void:
	# Two live-length runs with a missing section. The broken flanges peel down
	# into the fall, leaving a dark bore and the last row of studs visible.
	for i in 3:
		var r := 0.144 if i == 1 else 0.071
		var p := Vector3(s*3.51,2.84+0.33*i,z)
		var tint := LEAD if i == 0 else (STEEL if i == 1 else RUST)
		for t: float in SIDES:
			var elbow := p+Vector3.BACK*t*_rand(2.24,2.97)
			var end := Vector3(p.x,p.y,-78 if t > 0 else -104)
			_rod(end,elbow,r,tint,12)
			var step_count := floori(end.distance_to(elbow)/1.64)
			for j in step_count:
				var collar := end-Vector3.BACK*t*(0.76+j*1.64)
				_rod(collar,collar+Vector3.BACK*0.13,r+0.025,ZINC,12)
				_rod(collar+Vector3.BACK*0.04,collar+Vector3.BACK*0.088,r+0.031,BLACK,12)
				if i == 1:
					_box(collar+Vector3(s*0.24,0,0.06),Vector3(0.49,0.087,0.12),STEEL)
					_box(collar+Vector3(s*0.19,0,0.06),Vector3(0.06,0.88,0.11),STEEL)
			var torn := elbow+Vector3(-s*_rand(0.28,1.11),-_rand(0.21,1.32),-t*_rand(0.68,1.45))
			var n := (torn-elbow).normalized()
			_rod(elbow-n*0.08,torn,r,tint,12)
			_rod(torn-n*0.09,torn,r*1.37,ZINC,14)
			_rod(torn,torn+n*0.003,r*0.87,BLACK,14)
			var u := n.cross(Vector3.UP).normalized()
			for j in 8:
				var bolt := torn+u.rotated(n,TAU*j/8.0)*r*1.14
				_rod(bolt,bolt+n*0.024,0.012,RUST,6)
	# Sleeved penetrations in the opposing wall. The lower cable has pulled
	# through the gland and hangs in a long catenary to the next support.
	var socket := Vector3(-s*4,2.73,z+1.71)
	for i in 2:
		var port := socket+Vector3.FORWARD*0.43*i
		var n := Vector3.RIGHT*s
		_rod(port,port+n*0.084,0.21,STEEL,16)
		_rod(port,port+n*0.089,0.159,RUST,16)
		_rod(port,port+n*0.092,0.128,BLACK,16)
		for j in 4:
			var a := port+n*0.09+Vector3.UP*(j-1.5)*0.048
			var sag := _rand(0.22,0.79)
			for k in range(1,15):
				var f := k/14.0
				var b := port+Vector3(s*(0.1+sin(f*PI)*0.48+f*0.32),0.47*f-sag*sin(f*PI)+j*0.043,-4.6*f)
				_rod(a,b,0.016,BLACK if j != 2 else RUST,5)
				a = b


func _duct() -> void:
	# Rectangular air return, buckled into a folded mouth above the first fall.
	_block(Vector3(-1.58,4.01,-80.32),Vector3(1.06,0.62,4.64),STEEL)
	var fold_shape: CollisionShape3D = _solid.call(Vector3(-1.21,3.28,-83.62),Vector3(0.96,0.6,2.42))
	fold_shape.basis = Basis.looking_at(Vector3(0.86,-1.72,-1.76),Vector3.UP)
	for i in 5:
		_box(Vector3(-1.58,4.01,-78.32-i*1.02),Vector3(1.14,0.7,0.068),ZINC)
	var previous: Array[Vector3] = []
	var section := [Vector2(-1,1),Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(1,-1),Vector2(0,-1),Vector2(-1,-1),Vector2(-1,0)]
	for i in 7:
		var f := i/6.0
		var center := Vector3(-1.58+0.86*f*f,4.01-1.72*f*f,-82.59-1.76*f)
		var axes := Basis(Vector3.RIGHT,-1.1*f)*Basis(Vector3.BACK,0.62*f)
		var ring: Array[Vector3] = []
		for j in section.size():
			var corner: Vector2 = section[j]
			var fold := 0.51 if j%2 != 0 else 0.0
			var offset := Vector3(corner.x*0.53,corner.y*0.31,0)*(1.0-fold*f)
			offset.y += f*_rand(-0.12,0.09)
			offset.z = _rand(-0.22,0.1) if i == 6 else 0.0
			ring.append(center+axes*offset)
		for j in section.size():
			if i > 0:
				var n := ring[j]+ring[j-1]-center*2.0
				_quad(previous[j-1],previous[j],ring[j],ring[j-1],n,ZINC if j%3 else STEEL)
			if i%2 == 0:
				_rod(ring[j-1],ring[j],0.026,RUST,5)
			if i == 6:
				_tri(center+axes.z*0.15,ring[j-1],ring[j],-axes.z,BLACK)
		previous = ring


func _threshold() -> void:
	_block(Vector3(0,4.15,-104),Vector3(8,1.3,0.36),POUR)
	_box(Vector3(0,3.67,-103.73),Vector3(4.56,0.34,0.18),STEEL)
	_box(Vector3(0,3.55,-103.62),Vector3(4.49,0.072,0.055),RUST)
	_stencil("DANGER     /     OPEN SHAFT",Vector3(0,3.71,-103.63),0.16)
	for s: float in SIDES:
		_block(Vector3(s*3,1.75,-104),Vector3(2,3.5,0.36),WALL)
		_box(Vector3(s*2.14,1.75,-103.72),Vector3(0.28,3.5,0.2),STEEL)
		_box(Vector3(s*2.08,1.75,-103.6),Vector3(0.078,3.5,0.05),ZINC)
		for j in 12:
			var a := Vector3(s*2.02,0.14+j*0.265,-103.567)
			var across := Vector3(s*0.225,0.117,0)
			var up := Vector3.UP*0.112
			_quad(a,a+across,a+across+up,a+up,Vector3.BACK,OCHRE)
		# The first growths push out of the drains. The last pair curl up
		# over the header, retaining a central sightline through to the void.
		for j in 4:
			var z := -99.85-j*1.04+_rand(-0.16,0.16)
			var root := Vector3(s*_rand(2.83,3.22),-0.07,z)
			var height := 1.54+j*0.95+_rand(-0.25,0.21)
			var radius := 0.21+j*0.055
			_rib(root,height,radius,s)
			_solid.call(Vector3(s*3.2,1.02,z),Vector3(1.14,2.04,0.8))
			for i in 9:
				var shard := root+Vector3(_rand(-0.51,0.48),0,_rand(-0.52,0.52))
				var reach := Vector3(-s*_rand(-0.3,0.49),_rand(0.35,1.09),_rand(-0.31,0.31))
				_rod(shard,shard+reach,_rand(0.064,0.19),BASALT if i%3 else SALT,5,0.006)
			_crack(Vector3(root.x,0,z),Vector3(-s*(1.2+j*0.48),0,_rand(-0.41,0.41)),0.015+j*0.007)
		_spill(Vector3(s*2.29,0.28,-102.4+s*0.61),Color("ff270d"),3.7,4.64)
		for j in 31:
			var r := _rand(0.036,0.23) if j%4 else _rand(0.24,0.46)
			var p := Vector3(s*_rand(1.59,2.58),_rand(0.31,3.64),_rand(-103.27,-100.68))
			var axes := Basis.from_euler(Vector3(_rand(0,PI),_rand(0,TAU),_rand(0,PI)))
			_mesh.set_uv(Vector2(_rand(1.0,21.0),0))
			_stone(p,Vector3(r,r*0.6,r*1.16),axes,POUR if j%3 else BASALT)
		_mesh.set_uv(Vector2.ZERO)
	_crack(Vector3(1.75,0,-103.95),Vector3(-2.31,0,3.14),0.029)
	_crack(Vector3(-3.92,0,-98.25),Vector3(3.52,0,0.81),0.013)
	_spill(Vector3(-2.7,0.13,-98.64),Color("ff320e"),1.3,2.62)


func _rib(root: Vector3, height: float, radius: float, s: float) -> void:
	var previous: Array[Vector3] = []
	var bend := _rand(0.76,1.06)
	for i in 13:
		var f := i/12.0
		var bow := 0.43*sin(f*PI)-bend*height*0.46*pow(f,4.0)
		var center := root+Vector3(s*bow,height*f,-0.24*f)
		var tangent := Vector3(s*(1.35*cos(f*PI)-bend*height*1.84*pow(f,3.0)),height,-0.24).normalized()
		var u := tangent.cross(Vector3.BACK).normalized()
		var v := tangent.cross(u)
		var r := radius*(1.025-pow(f,1.45))*_rand(0.87,1.1)
		var ring: Array[Vector3] = []
		for j in 11:
			var angle := TAU*j/11.0+f*0.84
			var edge := u*cos(angle)+v*sin(angle)*0.81
			ring.append(center+edge*r*(1.13 if j%2 else 0.84))
		if i > 0:
			for j in ring.size():
				var n := ring[j]+ring[j-1]-center*2.0
				_quad(previous[j-1],previous[j],ring[j],ring[j-1],n,SALT if j in [2,3,7] else BASALT)
			if i%3 == 1:
				var spur := center+Vector3(-s*r*1.47,r*2.0,r*1.11)
				_rod(center,spur,r*0.41,SALT,5,0.008)
		previous = ring


# Two nested ribbons: a black broken lip with interrupted incandescent hairlines.
func _crack(start: Vector3, travel: Vector3, width: float, branch := true) -> void:
	var side := travel.cross(Vector3.UP).normalized()
	var count := ceili(travel.length()*8.0)
	var a := start+Vector3.UP*0.004
	var w := side*width
	for i in range(1,count+1):
		var f := float(i)/count
		var b := start+travel*f+side*_rand(-0.116,0.116)+Vector3.UP*0.004
		b.x = clampf(b.x,-3.95,3.95)
		b.z = clampf(b.z,-103.985,-78.01)
		var v := side*width*(1.04-f)*_rand(0.46,1.73)
		_quad(a-w,a+w,b+v,b-v,Vector3.UP,BLACK)
		var lift := Vector3.UP*0.002
		if i%7 != 0:
			_quad(a-w*0.48+lift,a+w*0.49+lift,b+v*0.47+lift,b-v*0.62+lift,Vector3.UP,HEAT)
		if branch and i%7 == 3:
			_crack(b-lift*2,travel*0.23+side*_rand(-0.82,0.82),width*0.41,false)
		w = v
		a = b


func _spill(p: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = p
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.32
	lamp.light_volumetric_fog_energy = 0.56
	add_child(lamp)


func _dust() -> void:
	var motes := MultiMesh.new()
	motes.transform_format = MultiMesh.TRANSFORM_3D
	motes.mesh = QuadMesh.new()
	motes.instance_count = 920
	for i in motes.instance_count:
		var z := -85.5 if i%2 else -96.5
		if i%5 == 0:
			z = -101.55
		var at := Vector3(_rand(-2.74,2.74),_rand(0,4.8),z+_rand(-1.98,1.98))
		motes.set_instance_transform(i,Transform3D(Basis.IDENTITY,at))
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
varying vec3 tint;
void vertex() {
    vec3 p = MODEL_MATRIX[3].xyz;
    float id = float(INSTANCE_ID);
    float t = TIME*(0.31+fract(id*0.582)*0.35);
    float lift = step(p.z,-99.5);
    p.y = mod(p.y + t*mix(-0.17,0.27,lift),4.8);
    p.xz += vec2(sin(id*1.8+t),cos(id+0.37*t))*0.32;
    float well = min(length(p.xz-vec2(1.62-0.44*p.y,-85.5)),length(p.xz-vec2(-1.62+0.44*p.y,-96.5)));
    float brightness = 0.061+0.63*(1.0-smoothstep(0.17,2.18,well));
    tint = mix(vec3(0.74,0.91,1.0)*brightness,vec3(0.59,0.057,0.018),lift);
    tint *= smoothstep(0.0,0.62,min(p.y,4.8-p.y));
    vec4 eye = VIEW_MATRIX*vec4(p,1.0);
    eye.xy += VERTEX.xy*(0.005+0.021*fract(id*0.83));
    POSITION = PROJECTION_MATRIX*eye;
}
void fragment() {
    ALBEDO = tint;
    ALPHA = 1.0-smoothstep(0.05,0.5,length(UV-0.5));
}
"""
	var dust := MultiMeshInstance3D.new()
	dust.name = "Inverted fallout"
	dust.multimesh = motes
	dust.material_override = material
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
