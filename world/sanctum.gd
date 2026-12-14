extends Node3D

const SIDES := [-1.0, 1.0]
const BAYS := [-30.0, -36.0, -41.0, -46.0, -51.0, -56.0, -62.0]
const SUN := Vector3(0, 8.65, -61.54)

# Planar projection keeps the grain in metres even on stretched instances. The
# bronze and glass marquetry is part of the paving, including across tile seams.
const STONE := """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform float metal;
uniform float finish;
uniform bool paving;
uniform vec3 chamber;
varying vec3 pos;
varying vec3 axis;

void vertex() {
    pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz - chamber;
    axis = abs(MODEL_NORMAL_MATRIX * NORMAL);
}

float stroke(float d, float w, float aa) {
    return 1.0 - smoothstep(w-aa, w+aa, abs(d));
}

void fragment() {
    vec2 uv = axis.y > max(axis.x,axis.z) ? pos.xz : (axis.x > axis.z ? pos.zy : pos.xy);
    vec4 coal = texture(grain,uv*0.004);
    vec4 ash = texture(grain,uv*0.024 + coal.rg*0.012);
    vec4 chips = texture(grain,uv*0.19);
    vec4 dust = texture(grain,uv*0.95);
    float drag = texture(grain,uv*vec2(0.51,0.022)).g;
    float graininess = dot(vec4(coal.r,ash.b,chips.g,drag),vec4(0.38,0.31,0.19,0.12));
    float pits = smoothstep(0.68,0.85,0.55*chips.b + 0.45*dust.b);
    float scorch = smoothstep(0.27,0.56,graininess);
    ALBEDO = tint.rgb * mix(vec3(0.28,0.21,0.18),vec3(1.26),scorch) * (0.72+0.52*dust.g);
    ALBEDO += vec3(0.085,0.055,0.028)*pits*metal;
    METALLIC = metal;
    ROUGHNESS = clamp(finish + 0.34*(graininess-0.5) + 0.22*pits,0.12,0.91);

    if (paving && axis.y > 0.5) {
        vec2 p = vec2(abs(pos.x),abs(pos.z+46.0));
        float r = length(p);
        float a = atan(p.x,p.y+0.0001);
        float aa = clamp(length(fwidth(pos.xz))*0.48,0.002,0.055);
        float sector = abs(fract(a*3.81972+0.5)-0.5);
        float diamond = 0.92*p.x + 0.39*p.y;
        float rim = min(abs(r-3.24),abs(r-4.28));
        float etch = min(abs(rim-0.105),abs(r-3.84));
        etch = min(etch,abs(diamond-1.10));
        etch = min(etch,abs(p.x-2.48)+max(0.0,4.28-r));
        float ticks = max(abs(r-4.01)-0.09,0.25*abs(sin(48.0*a)));
        float rail = abs(p.x-2.27)+max(0.0,4.28-r);
        float rune = min(abs(diamond-0.82),max(p.x,p.y-3.19));
        float aisle = abs(p.x-10.34);
        float brass = stroke(min(min(etch,ticks),min(min(rail,rim),rune)),0.046,aa);
        brass = max(brass,stroke(aisle,0.068,aa));
        ALBEDO = mix(ALBEDO,vec3(0.31,0.15,0.052)*(0.55+chips.g),brass);
        METALLIC = mix(metal,0.73,brass);
        float gold = stroke(min(rail,rune),0.016,aa);
        gold = max(gold,stroke(rim,0.021,aa)*step(0.075,sector));
        gold = max(gold,stroke(r-3.58,0.034,aa)*step(sector,0.073));
        float blue = stroke(aisle,0.022,aa)*step(0.38,fract(p.y*0.5));
        EMISSION = (vec3(1.3,0.065,0.008)*gold + vec3(0.08,0.23,0.21)*blue)*(0.31+ash.g);

        // Distorted reflection of the solar limb on the wet stone, also at low quality.
        vec2 bump = (chips.rg-0.5)*0.023 + (dust.ba-0.5)*0.016;
        NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(bump.x,0.0,bump.y));
        vec3 ray = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
        vec2 hit = pos.xy + ray.xy*((pos.z+61.54)/max(0.06,-ray.z));
        float limb = length(hit-vec2(0.0,8.65))-3.17 + (ash.b-0.5)*0.85;
        float film = smoothstep(0.27,0.64,coal.g*0.54+ash.a*0.29+drag*0.17);
        ROUGHNESS = mix(ROUGHNESS,0.145+0.08*dust.a,film);
        EMISSION += vec3(0.84,0.046,0.01)*exp(-abs(limb)*1.42)*film*step(ray.z,-0.06);
    }
}
"""

# A black photosphere surrounded by a flowing, wind-torn corona. Two different
# noise scales move in opposite directions along the limb, behind the ironwork.
const ECLIPSE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

void fragment() {
    vec2 p = (UV-0.5)*9.78;
    float r = length(p);
    vec2 dir = p / max(r,0.001);
    float t = TIME*0.029;
    vec2 flow = vec2(-dir.y,dir.x);
    vec2 drift = texture(grain,p*0.006+vec2(t*0.07,0.0)).rg - 0.5;
    vec4 mist = texture(grain,dir*0.083 + p*0.012 + drift*0.007 - vec2(t*0.13,t*0.23));
    vec4 flame = texture(grain,dir*0.32 + p*0.027 + drift*0.016 + vec2(t*0.61,0.0));
    float filaments = texture(grain,dir*1.02 + p*0.048 + flow*mist.r*0.025 - vec2(0.0,t)).b;
    float turbulent = 0.56*mist.r + 0.31*flame.b + 0.13*filaments;
    float edge = r-3.13 - (turbulent-0.5)*0.095 - drift.x*0.063;
    float falloff = max(0.0,edge)/(0.068+pow(turbulent,3.0)*1.91);
    float plasma = exp(-falloff)*smoothstep(-0.055,0.03,edge);
    float limb = exp(-abs(edge)*13.5);
    float glint = exp(-abs(edge+0.015)*61.0);
    float flare = 0.90 + 0.10*sin(TIME*1.7 + dir.x*4.0);
    vec3 fire = vec3(3.9,0.045,0.011)*plasma*(0.18+1.42*filaments);
    fire += vec3(4.2,0.42,0.032)*limb + vec3(6.4,2.2,0.75)*glint;
    fire += vec3(0.29,0.015,0.005)*exp(-abs(edge)*1.85)*mist.g;
    if (r>4.78 || (edge>0.5 && plasma<0.034)) { discard; }
    ALBEDO = vec3(0.002,0.001,0.004) + fire*flare*(0.30 + 0.91 * turbulent);
}
"""

const ASH := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
varying float heat;
uniform float floor_y;

void vertex() {
    float id = float(INSTANCE_ID);
    float t = TIME*(0.35+0.34*fract(id*0.772));
    vec3 p = MODEL_MATRIX[3].xyz;
    p.y = floor_y + 0.25 + mod(p.y-floor_y+t*0.33,12.6);
    p.xz += vec2(sin(t+id),cos(t*0.62+id))*0.43;
    heat = (0.64+0.36*sin(id+t*3.1))*smoothstep(0.25,1.2,p.y)*(1.0-smoothstep(11.1,12.8,p.y));
    vec2 extent = vec2(0.018,0.044)*(0.47+fract(id*0.637));
    POSITION = PROJECTION_MATRIX * (VIEW_MATRIX*vec4(p,1.0)+vec4(VERTEX.xy*extent,0.0,0.0));
}

void fragment() {
    ALBEDO = vec3(5.6,1.38,0.093);
    ALPHA = heat*(1.0-smoothstep(0.04,0.52,length(UV-0.5)));
}
"""

var _rng := RandomNumberGenerator.new()
var _grain: ImageTexture
var _stone := Shader.new()
var _palette: Dictionary = {}
var _cube := BoxMesh.new()
var _tube := CylinderMesh.new()
var _link: ArrayMesh
var _batches: Dictionary = {}
var _frame := Transform3D.IDENTITY


func build() -> void:
	_rng.seed = 61146
	_materials()
	_tube.top_radius = 0.5
	_tube.bottom_radius = 0.5
	_tube.height = 1.0
	_tube.radial_segments = 10
	_link = _forge_link()
	_deck_and_vault()
	_return_wall()
	for side: float in SIDES:
		_frame = Transform3D(Basis(Vector3.BACK * side, Vector3.UP, Vector3.LEFT * side), Vector3(side * 13.0, 0, 0))
		_gallery(side)
		_frame = Transform3D.IDENTITY
		for z: float in [-41.0, -51.0]:
			_buttress(Vector3(side * 6.0, 0, z))
		_suspension(side)
	_aperture()
	_reliquary()
	_flush()
	_atmosphere()


func _materials() -> void:
	var bytes := PackedByteArray()
	bytes.resize(128 * 128 * 4)
	for i in 128 * 128:
		bytes.encode_u32(i * 4, _rng.randi())
	var tile := Image.create_from_data(128, 128, false, Image.FORMAT_RGBA8, bytes)
	tile.generate_mipmaps()
	_grain = ImageTexture.create_from_image(tile)
	_stone.code = STONE
	_surface("paving", "35333a", 0.24, 0.32)
	_surface("cinder", "18191e", 0.16, 0.62)
	_surface("basalt", "383842", 0.21, 0.43)
	_surface("iron", "43454e", 0.71, 0.38)
	_surface("nickel", "84818a", 0.76, 0.32)
	_surface("bronze", "a56939", 0.72, 0.35)
	_glass("amber", "fd320e", 1.49)
	_glass("whitehot", "ff7940", 4.3)
	_glass("coal", "9c1c0d", 0.8)
	_glass("cyan", "71988f", 0.59)


func _surface(key: String, tint: String, metal: float, finish: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _stone
	mat.set_shader_parameter("grain", _grain)
	mat.set_shader_parameter("tint", Color(tint))
	mat.set_shader_parameter("metal", metal)
	mat.set_shader_parameter("finish", finish)
	mat.set_shader_parameter("paving", key == "paving")
	mat.set_shader_parameter("chamber", global_position)
	_palette[key] = mat


func _glass(key: String, tint: String, strength: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(tint)
	mat.emission_enabled = true
	mat.emission = Color(tint)
	mat.emission_energy_multiplier = strength
	_palette[key] = mat


func _stamp(mesh: Mesh, key: String, pose: Transform3D) -> void:
	if not _batches.has(mesh):
		_batches[mesh] = {}
	if not _batches[mesh].has(key):
		_batches[mesh][key] = []
	_batches[mesh][key].append(_frame * pose)


func _flush() -> void:
	for mesh: Mesh in _batches:
		for key: String in _batches[mesh]:
			var poses: Array = _batches[mesh][key]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = mesh
			batch.instance_count = poses.size()
			for i in poses.size():
				batch.set_instance_transform(i, poses[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = batch
			node.material_override = _palette[key]
			if _palette[key] is StandardMaterial3D:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
	_batches.clear()


func _box(p: Vector3, size: Vector3, key: String) -> void:
	_stamp(_cube, key, Transform3D(Basis.from_scale(size), p))


func _along(direction: Vector3, face: Vector3 = Vector3.BACK) -> Basis:
	var y := direction.normalized()
	var x := y.cross(face if absf(y.dot(face)) < 0.999 else Vector3.RIGHT).normalized()
	return Basis(x, y, x.cross(y))


func _bar(a: Vector3, b: Vector3, width: float, depth: float, key: String, face: Vector3 = Vector3.BACK) -> void:
	var axes := _along(b - a, face) * Basis.from_scale(Vector3(width, a.distance_to(b), depth))
	_stamp(_cube, key, Transform3D(axes, (a + b) * 0.5))


func _pipe(a: Vector3, b: Vector3, diameter: float, key: String) -> void:
	var axes := _along(b - a) * Basis.from_scale(Vector3(diameter, a.distance_to(b), diameter))
	_stamp(_tube, key, Transform3D(axes, (a + b) * 0.5))


func _deck_and_vault() -> void:
	_box(Vector3(0, -0.29, -46), Vector3(26, 0.2, 32), "cinder")
	for x in range(-6, 7):
		for j in 16:
			_box(Vector3(x * 2, -0.1, -31 - j * 2), Vector3(1.983, 0.2, 1.983), "paving")
	_box(Vector3(0, 14.15, -46), Vector3(26, 0.3, 32), "cinder")
	for side: float in SIDES:
		for x: float in [1.16, 5.94, 10.85]:
			_box(Vector3(x * side, 13.78, -46), Vector3(0.34, 0.44, 32), "iron")
		for x: float in [2.52, 2.87, 9.58]:
			_pipe(Vector3(x * side, 13.54, -30), Vector3(x * side, 13.54, -62), 0.27, "iron")
		for i in BAYS.size() - 1:
			var span: float = BAYS[i] - BAYS[i + 1]
			var z: float = BAYS[i] - span * 0.5
			for x: float in [3.48, 8.49]:
				_box(Vector3(side * x, 13.91, z), Vector3(4.42, 0.18, span - 0.18), "basalt")
				_bar(Vector3(side * (x - 2), 13.72, z - 2), Vector3(side * (x + 2), 13.72, z + 2), 0.17, 0.19, "iron", Vector3.DOWN)
			_box(Vector3(side * 0.74, 13.87, z), Vector3(0.105, 0.18, span - 0.68), "coal")
		for z: float in [-36.0, -41.0, -46.0, -51.0, -56.0, -60.8]:
			# A heavy springing rib and two narrow parallel brass tendons.
			var path := [Vector3(side * 12.75, 6.7, z), Vector3(side * 11.83, 9.87, z),
				Vector3(side * 9.43, 11.88, z), Vector3(side * 5.94, 12.64, z), Vector3(0, 13.38, z)]
			for j in path.size() - 1:
				var a: Vector3 = path[j]
				var b: Vector3 = path[j + 1]
				_bar(a, b, 0.55, 0.62, "basalt")
				for edge: float in SIDES:
					var offset := Vector3(0, -0.11, edge * 0.34)
					_bar(a + offset, b + offset, 0.16, 0.085, "bronze")
				_box(a, Vector3(0.62, 0.78, 0.8), "iron")
				_pipe(a + Vector3.FORWARD * 0.43, a + Vector3.BACK * 0.43, 0.26, "nickel")
	for i in 32:
		_box(Vector3(0, 13.67, -30.5 - i), Vector3(2.12, 0.26, 0.15), "iron")
	for z: float in [-39.0, -51.0]:
		_pipe(Vector3(0, 12.92, z), Vector3(0, 13.95, z), 1.66, "iron")
		_pipe(Vector3(0, 12.81, z), Vector3(0, 12.95, z), 1.37, "bronze")
		_pipe(Vector3(0, 12.78, z), Vector3(0, 12.84, z), 1.18, "cyan" if z > -40 else "amber")
		for i in range(-2, 3):
			_box(Vector3(i * 0.21, 12.75, z), Vector3(0.045, 0.065, 1.03), "cinder")


# In the side-wall frame X runs along the room and Z is relief into the room.
func _gallery(side: float) -> void:
	_box(Vector3(-46 * side, 7, -0.16), Vector3(32, 14, 0.32), "cinder")
	for i in BAYS.size() - 1:
		var span: float = BAYS[i] - BAYS[i + 1]
		var x: float = (BAYS[i] - span * 0.5) * side
		var half := span * 0.5
		for s: float in SIDES:
			_box(Vector3(x + s * half * 0.5, 2.32, 0.042), Vector3(half - 0.037, 4.64, 0.084), "basalt")
			_box(Vector3(x + s * (half - 0.21), 2.26, 0.097), Vector3(0.31, 4.5, 0.088), "iron")
			_box(Vector3(x + s * 0.78, 2.93, 0.11), Vector3(0.068, 2.39, 0.065), "bronze")
			_box(Vector3(x + s * 0.79, 8.87, 0.12), Vector3(0.22, 7.6, 0.23), "iron")
			_pipe(Vector3(x + s * 0.52, 5.15, 0.25), Vector3(x + s * 0.52, 12.2, 0.25), 0.18, "nickel")
			var foot := Vector3(x + s * (half - 0.38), 4.97, 0.28)
			var joint := Vector3(x + s * 1.46, 9.49, 0.28)
			var peak := Vector3(x + s * 0.12, 12.49, 0.28)
			_bar(foot, joint, 0.5, 0.5, "basalt")
			_bar(joint, peak, 0.46, 0.5, "basalt")
			_bar(foot + Vector3.BACK * 0.27, joint + Vector3.BACK * 0.27, 0.092, 0.069, "bronze")
			_bar(joint + Vector3.BACK * 0.27, peak + Vector3.BACK * 0.27, 0.092, 0.069, "bronze")
		_box(Vector3(x, 2.7, 0.105), Vector3(1.27, 2.68, 0.065), "cinder")
		_box(Vector3(x, 2.92, 0.144), Vector3(0.78, 1.64, 0.025), "iron")
		for j in 8:
			_box(Vector3(x, 2.23 + j * 0.185, 0.173), Vector3(0.91, 0.082, 0.072), "cinder")
		_box(Vector3(x, 3.87, 0.175), Vector3(1.07, 0.075, 0.062), "cyan")
		_box(Vector3(x, 8.46, 0.071), Vector3(0.25, 5.04, 0.14), "cyan" if i % 2 == 0 else "coal")
		for j in 9:
			_box(Vector3(x, 5.83 + j * 0.64, 0.37), Vector3(1.67, 0.108, 0.11), "iron")
		# Interrupted maintenance walks, with web bracing, kickplates and guard pipes.
		if i == 2 or i == 5:
			continue
		_box(Vector3(x, 4.84, 0.77), Vector3(span - 0.05, 0.18, 1.54), "iron")
		_box(Vector3(x, 4.94, 1.51), Vector3(span - 0.05, 0.29, 0.09), "bronze")
		for j in 5:
			var u := x + (j - 2) * (span - 0.24) * 0.25
			_box(Vector3(u, 5.46, 1.48), Vector3(0.075, 1.16, 0.079), "nickel")
			if j % 2 == 0:
				_bar(Vector3(u, 3.47, 0.14), Vector3(u, 4.8, 1.45), 0.15, 0.13, "iron", Vector3.RIGHT)
		for h: float in [5.51, 6.01]:
			_pipe(Vector3(x - half + 0.09, h, 1.48), Vector3(x + half - 0.09, h, 1.48), 0.062, "nickel")
	for y: float in [0.24, 1.0, 4.51]:
		_box(Vector3(-46 * side, y, 0.111), Vector3(32, 0.135, 0.114), "iron")
	for y: float in [6.52, 6.78, 11.97]:
		_pipe(Vector3(-30 * side, y, 0.69), Vector3(-62 * side, y, 0.69), 0.17, "iron")


func _buttress(base: Vector3) -> void:
	_box(base + Vector3.UP * 7, Vector3(1.75, 14, 1.75), "basalt")
	for h: float in [0.28, 1.29, 4.63, 9.55, 11.65, 13.5]:
		var height := 0.56 if h < 0.3 else 0.36
		var breadth := 2.0 if h < 0.3 else 1.982
		_box(base + Vector3.UP * h, Vector3(breadth, height, breadth), "iron")
		for s: float in SIDES:
			if h > 0.3 or s > 0.0:
				_box(base + Vector3.UP * (h + height * 0.5 * s), Vector3(1.996, 0.067, 1.996), "bronze")
	for i in 4:
		_frame = Transform3D(Basis(Vector3.UP, i * PI * 0.5), base)
		_box(Vector3(0, 7.0, 0.887), Vector3(0.81, 13.91, 0.024), "cinder")
		for s: float in SIDES:
			_box(Vector3(0.78 * s, 7.0, 0.912), Vector3(0.19, 14, 0.144), "iron")
			_box(Vector3(0.58 * s, 7.0, 0.898), Vector3(0.045, 14, 0.048), "bronze")
			for h: float in [1.29, 4.63, 9.55, 11.65]:
				_pipe(Vector3(0.62 * s, h, 0.97), Vector3(0.62 * s, h, 1), 0.135, "nickel")
			for h: float in [1.64, 2.05, 5.18, 10.13, 10.54]:
				_bar(Vector3(0, h, 0.935), Vector3(s * 0.59, h + 0.31, 0.935), 0.085, 0.067, "bronze")
			_bar(Vector3(0.1 * s, 5.61, 0.931), Vector3(0.44 * s, 9.31, 0.931), 0.091, 0.058, "iron")
			_bar(Vector3(0.1 * s, 5.61, 0.959), Vector3(0.44 * s, 9.31, 0.959), 0.029, 0.018, "coal")
		_box(Vector3(0, 3.32, 0.921), Vector3(0.26, 1.6, 0.052), "bronze")
		_box(Vector3(0, 3.32, 0.951), Vector3(0.087, 1.39, 0.029), "amber")
		_box(Vector3(0, 7.47, 0.914), Vector3(0.053, 3.64, 0.04), "amber")
		for j in 6:
			_box(Vector3(0, 0.62 + j * 0.083, 0.94), Vector3(1.04, 0.046, 0.094), "iron")
	_frame = Transform3D.IDENTITY


# Sweep a hexagonal iron bar around a stadium. Every chain uses this same mesh.
func _forge_link() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 7
	const PROFILE := 6
	const LOOPS := 2 * (STEPS + 1)
	for i in LOOPS:
		var top := i <= STEPS
		var angle := PI * (float(i % (STEPS + 1)) / STEPS + (0.0 if top else 1.0))
		var radial := Vector3(cos(angle), sin(angle), 0)
		var center := radial * 0.146 + Vector3.UP * (0.109 if top else -0.109)
		for j in PROFILE:
			var theta := TAU * j / PROFILE
			var normal := radial * cos(theta) + Vector3.BACK * sin(theta)
			st.set_normal(normal)
			st.add_vertex(center + normal * 0.041)
	for i in LOOPS:
		for j in PROFILE:
			var row := PROFILE * i
			var next := PROFILE * ((i + 1) % LOOPS)
			var k := (j + 1) % PROFILE
			for index: int in [row + j, row + k, next + j, next + j, row + k, next + k]:
				st.add_index(index)
	return st.commit()


func _chain(a: Vector3, b: Vector3, sag: float, weight: float) -> void:
	# Re-sample by arc length so the links stay interlocked on the steep ends.
	var curve := Curve3D.new()
	var delta := (b - a) / 3.0
	curve.add_point(a, Vector3.ZERO, delta + Vector3.DOWN * (sag * 4.0 / 3.0))
	curve.add_point(b, -delta + Vector3.DOWN * (sag * 4.0 / 3.0))
	var length := curve.get_baked_length()
	var count := maxi(2, roundi(length / (0.43 * weight)))
	var pitch := length / count
	var face := Vector3.RIGHT if absf(delta.z) > absf(delta.x) else Vector3.BACK
	for i in count:
		var start := curve.sample_baked(i * pitch)
		var end := curve.sample_baked((i + 1) * pitch)
		var twist := i * PI * 0.5 + 0.32 + _rng.randf_range(-0.12, 0.12)
		var axes := _along(end - start, face) * Basis(Vector3.UP, twist)
		_stamp(_link, "iron", Transform3D(axes.scaled(Vector3.ONE * weight), (start + end) * 0.5))


func _suspension(side: float) -> void:
	var x := side * 6.0
	_chain(Vector3(x, 9.55, -42), Vector3(x, 11.65, -50), 3.4, 1.15)
	_chain(Vector3(x, 11.65, -52), Vector3(side * 3.87, 10.51, -60.89), 2.11, 1.31)
	_chain(Vector3(side * 11.85, 9.87, -56), Vector3(side * 4.18, 7.69, -60.89), 2.64, 1.0)
	_chain(Vector3(side * 9.43, 11.88, -36), Vector3(x, 9.55, -40), 2.41, 0.92)
	_chain(Vector3(side * 9.43, 11.88, -46), Vector3(side * 12.4, 6.75, -51), 1.64, 0.68)
	if side < 0:
		_chain(Vector3(-5.1, 11.65, -41), Vector3(5.1, 11.65, -41), 2.31, 1.12)


func _return_wall() -> void:
	# Finish the chamber side of the bulkhead even when starting at the checkpoint.
	_box(Vector3(0, 8.75, -30.12), Vector3(26, 10.5, 0.22), "basalt")
	for side: float in SIDES:
		_box(Vector3(side * 7.5, 1.75, -30.12), Vector3(11, 3.5, 0.22), "iron")
		for index in 6:
			var x := side * (2.8 + index * 1.84)
			_box(Vector3(x, 6.5, -30.29), Vector3(1.67, 12.8, 0.18), "cinder")
			_box(Vector3(x, 6.5, -30.415), Vector3(1.48, 11.4, 0.09), "basalt")
			_box(Vector3(x, 6.5, -30.515), Vector3(0.11, 12.4, 0.11), "bronze")
			_box(Vector3(x, 3.0, -30.6), Vector3(0.045, 4.6, 0.08), "cyan" if index % 2 == 0 else "coal")
		for y in [0.4, 5.8, 12.0]:
			_box(Vector3(side * 7.6, y, -30.52), Vector3(10.7, 0.22, 0.2), "iron")
		_box(Vector3(side * 1.45, 8.5, -30.4), Vector3(0.24, 9.1, 0.25), "bronze")
		_box(Vector3(side * 1.45, 8.5, -30.54), Vector3(0.06, 8.8, 0.02), "amber")
	_box(Vector3(0, 3.83, -30.49), Vector3(4.32, 0.5, 0.39), "iron")
	_box(Vector3(0, 3.8, -30.71), Vector3(3.85, 0.066, 0.045), "cyan")


func _aperture() -> void:
	_box(Vector3(0, 8.75, -62.16), Vector3(4, 10.5, 0.32), "cinder")
	for side: float in SIDES:
		_box(Vector3(side * 7.5, 7, -62.16), Vector3(11, 14, 0.32), "cinder")
		for i in 7:
			var x := side * (4.75 + i * 1.21)
			var h := 4.17 + 0.96 * i
			_box(Vector3(x, 7, -61.93), Vector3(1.17, 13.93, 0.14), "basalt")
			_box(Vector3(x, h * 0.5, -61.78), Vector3(0.64, h, 0.16), "iron")
			_box(Vector3(x, h * 0.5 + 0.32, -61.69), Vector3(0.41, h - 0.66, 0.044), "cinder")
			_box(Vector3(x, h - 1.19, -61.65), Vector3(0.052, 2.3, 0.041), "coal")
			for j in 4:
				_box(Vector3(x, 0.62 + 0.25 * j, -61.62), Vector3(0.78, 0.1, 0.13), "bronze")
		# Fanning ribs converge on the broken circumference of the sun.
		for i in 6:
			var root := Vector3(side * (3.04 + 0.24 * i), 5.49 + i * 0.84, -61.52)
			var elbow := Vector3(side * (6.39 + 0.42 * i), 4.78 + i * 1.34, -61.52)
			var tip := Vector3(12.78 * side, 3.03 + 2.03 * i, -61.52)
			_bar(root, elbow, 0.41, 0.48, "iron")
			_bar(elbow, tip, 0.41, 0.48, "iron")
			_bar(root + Vector3.BACK * 0.25, elbow + Vector3.BACK * 0.25, 0.058, 0.047, "bronze")
			_bar(elbow + Vector3.BACK * 0.25, tip + Vector3.BACK * 0.25, 0.058, 0.047, "bronze")
			_pipe(elbow, elbow + Vector3.BACK * 0.36, 0.28, "nickel")
		_box(Vector3(side * 3.27, 2.02, -61.83), Vector3(1.78, 4.04, 0.34), "basalt")
		_box(Vector3(side * 2.73, 2.02, -61.64), Vector3(0.7, 4.04, 0.44), "iron")
		_box(Vector3(side * 2.48, 1.95, -61.39), Vector3(0.11, 3.76, 0.083), "cyan")
		for j in 6:
			_box(Vector3(side * 2.85, 0.35 + 0.55 * j, -61.36), Vector3(0.38, 0.4, 0.17), "bronze")
			_pipe(Vector3(side * 2.85, 0.35 + 0.55 * j, -61.34), Vector3(side * 2.85, 0.35 + 0.55 * j, -61.23), 0.13, "iron")
		_bar(Vector3(side * 2.85, 3.61, -61.48), Vector3(side * 4.63, 4.91, -61.48), 0.39, 0.42, "bronze")
	_box(Vector3(0, 4.12, -61.73), Vector3(6.16, 0.24, 0.54), "iron")
	_box(Vector3(0, 4.18, -61.4), Vector3(6.24, 0.13, 0.21), "bronze")


func _radial(angle: float) -> Vector3:
	return Vector3(cos(angle), sin(angle), 0)


func _splinter() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var waist := [Vector3(0.48,-0.15,0.04), Vector3(0.13,0.12,0.5),
		Vector3(-0.52,-0.07,0.14), Vector3(-0.24,0.02,-0.52), Vector3(0.35,-0.16,-0.33)]
	for i in waist.size():
		var a: Vector3 = waist[i]
		var b: Vector3 = waist[(i + 1) % waist.size()]
		for point: Vector3 in [Vector3(0.18,0.71,-0.16), a, b, Vector3(-0.1,-0.38,0.03), b, a]:
			st.add_vertex(point)
	st.generate_normals()
	return st.commit()


func _arc(radius: float, start: float, end: float, width: float, depth: float, relief: float, key: String) -> void:
	var steps := ceili((end - start) * 18.0)
	var pivot := SUN + Vector3.BACK * relief
	var a := pivot + _radial(start) * radius
	for i in steps:
		var b := pivot + _radial(lerpf(start, end, (i + 1.0) / steps)) * radius
		_bar(a, b, width, depth, key)
		a = b


func _reliquary() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(9.78, 9.78)
	var corona := ShaderMaterial.new()
	corona.shader = Shader.new()
	corona.shader.code = ECLIPSE
	corona.set_shader_parameter("grain", _grain)
	var sun := MeshInstance3D.new()
	sun.name = "The Fracture"
	sun.mesh = quad
	sun.material_override = corona
	sun.position = SUN
	sun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sun)

	# A broken astrolabe: gaps in the armature, displaced segments and scorched teeth.
	for i in 16:
		if i == 3 or i == 10:
			continue
		var a := TAU * i / 16.0 + 0.014
		var b := a + TAU / 16.0 - 0.028
		var displacement := _rng.randf_range(-0.042, 0.042)
		_arc(4.08 + displacement, a, b, 0.38, 0.46, 0.35, "iron")
		_arc(4.22 + displacement, a, b, 0.054, 0.079, 0.61, "bronze")
		_arc(3.93 + displacement, a, b, 0.035, 0.048, 0.605, "amber" if i % 3 != 0 else "coal")
		if i % 4 != 1:
			_arc(3.59, a + 0.014, b - 0.09, 0.045, 0.06, 0.44, "bronze")
		var stud := SUN + _radial(a + 0.055) * (4.08 + displacement)
		_pipe(stud + Vector3.BACK * 0.54, stud + Vector3.BACK * 0.68, 0.12, "nickel")
	for i in 96:
		var a := TAU * i / 96.0
		var radial := _radial(a)
		var pivot := SUN + Vector3.BACK * 0.32
		var tooth := i % 4 != 0
		var reach := 4.51 if tooth else 5.04
		if radial.y > -0.9:
			_bar(pivot + radial * 4.18, pivot + radial * reach, 0.148 if tooth else 0.26, 0.31, "bronze" if tooth else "iron")
		if i % 3 != 0:
			_bar(pivot + radial * 3.73, pivot + radial * 3.85, 0.032, 0.08, "amber")
	for s: float in SIDES:
		for pin: Vector3 in [Vector3(s * 3.87, 10.51, -61.2), Vector3(s * 4.18, 7.69, -61.2)]:
			_pipe(pin, pin + Vector3.BACK * 0.49, 0.82, "bronze")
			_pipe(pin, pin + Vector3.BACK * 0.57, 0.54, "cinder")
			_pipe(pin, pin + Vector3.BACK * 0.64, 0.28, "nickel")

	# Branches split off from the same points on the main fault. Each fissure
	# has a hot hairline lifted slightly above a broader orange seam.
	_fault([Vector2(1.37,2.87), Vector2(0.89,2.15), Vector2(1.01,1.97), Vector2(0.26,1.27),
		Vector2(0.39,0.94), Vector2(-0.23,0.06), Vector2(0.05,-0.19), Vector2(-0.48,-0.81),
		Vector2(-0.41,-1.37), Vector2(-1.12,-1.95), Vector2(-0.94,-2.16), Vector2(-1.29,-2.94)], 0.076)
	_fault([Vector2(-0.23,0.06), Vector2(-0.82,0.38), Vector2(-1.18,0.34), Vector2(-1.7,0.98),
		Vector2(-2.06,1.0), Vector2(-2.63,1.77)], 0.039)
	_fault([Vector2(0.05,-0.19), Vector2(0.87,-0.41), Vector2(1.21,-0.91), Vector2(1.67,-0.85),
		Vector2(2.18,-1.23), Vector2(2.65,-1.69)], 0.045)
	_fault([Vector2(0.39,0.94), Vector2(1.37,1.12), Vector2(1.57,1.46), Vector2(2.2,1.58)], 0.026)
	_fault([Vector2(-0.41,-1.37), Vector2(-1.29,-1.02), Vector2(-1.68,-1.26), Vector2(-2.54,-1.1)], 0.023)
	_fault([Vector2(-1.7,0.98), Vector2(-1.59,1.64), Vector2(-1.86,2.1)], 0.017)
	_fault([Vector2(1.21,-0.91), Vector2(1.44,-1.76), Vector2(1.36,-1.92), Vector2(1.63,-2.69)], 0.021)
	# Floating chips of the black disc silhouetted against the hottest filaments.
	var shard := _splinter()
	for i in 74:
		var angle := _rng.randf_range(0.0, TAU)
		var r := _rng.randf_range(2.92, 3.74)
		var center := SUN + _radial(angle) * r + Vector3.BACK * _rng.randf_range(0.2, 1.22)
		var size := _rng.randf_range(0.065, 0.28)
		var axes := Basis.from_euler(Vector3(0.57, angle * 3.0, angle - 0.35))
		var shape := Basis.from_scale(Vector3(size, size * _rng.randf_range(1.3, 2.6), size * 0.71))
		_stamp(shard, "cinder" if i % 6 != 0 else "bronze", Transform3D(axes * shape, center))


func _fault(points: Array[Vector2], width: float) -> void:
	for i in points.size() - 1:
		var a := SUN + Vector3(points[i].x, points[i].y, 0.027)
		var b := SUN + Vector3(points[i + 1].x, points[i + 1].y, 0.027)
		var w := width * _rng.randf_range(0.65, 1.55)
		_bar(a, b, w, 0.034, "amber")
		_bar(a + Vector3.BACK * 0.02, b + Vector3.BACK * 0.02, w * 0.32, 0.01, "whitehot")


func _atmosphere() -> void:
	var flecks := MultiMesh.new()
	flecks.transform_format = MultiMesh.TRANSFORM_3D
	flecks.mesh = QuadMesh.new()
	flecks.instance_count = 640
	for i in flecks.instance_count:
		var p := Vector3(_rng.randf_range(-12, 12), _rng.randf_range(0, 12.6), _rng.randf_range(-60.8, -31))
		if i % 3 == 0:
			p.x *= 0.46
			p.z = _rng.randf_range(-60.8, -54)
		flecks.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	var motes := MultiMeshInstance3D.new()
	var sparks := ShaderMaterial.new()
	sparks.shader = Shader.new()
	sparks.shader.code = ASH
	sparks.set_shader_parameter("floor_y", global_position.y)
	motes.multimesh = flecks
	motes.material_override = sparks
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.custom_aabb = AABB(Vector3(-13, 0, -62), Vector3(26, 14, 32))
	add_child(motes)

	_spill(Vector3(0, 8.4, -58.56), "ff2c12", 14.5, 15.0, true)
	_spill(Vector3(0, 3.16, -60.33), "a7bfab", 2.1, 5.0)
	for side: float in SIDES:
		for z: float in [-41.0, -51.0]:
			_spill(Vector3(side * 4.61, 1.22, z), "ff3610", 1.95, 4.35)
		for z: float in [-36.0, -51.5]:
			_spill(Vector3(side * 11.24, 4.03, z), "93afa2", 2.15, 6.0)
	for z: float in [-39.0, -51.0]:
		var shaft := SpotLight3D.new()
		shaft.position = Vector3(0, 12.62, z)
		shaft.rotation.x = -PI * 0.5
		shaft.light_color = Color("acc5ad") if z > -40 else Color("ff6433")
		shaft.light_energy = 15.0
		shaft.light_volumetric_fog_energy = 0.95
		shaft.spot_range = 19.5
		shaft.spot_angle = 17.0
		shaft.spot_angle_attenuation = 0.86
		shaft.spot_attenuation = 1.04
		shaft.shadow_enabled = true
		shaft.shadow_bias = 0.042
		add_child(shaft)


func _spill(at: Vector3, tint: String, energy: float, reach: float, shadows: bool = false) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color(tint)
	light.light_energy = energy
	light.light_volumetric_fog_energy = 0.54 if shadows else 0.27
	light.omni_range = reach
	light.omni_attenuation = 1.21
	light.shadow_enabled = shadows
	add_child(light)
