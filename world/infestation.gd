extends Node3D

# All geometry is baked in room coordinates. Alpha carries the finish, not opacity:
# wet tissue, dry deposits, exposed steel, then the few hot pinholes in the rind.
const HIDE := Color("39131849")
const MUSCLE := Color("731b2040")
const FIBRE := Color("983e383a")
const CLOT := Color("300e1328")
const OXIDE := Color("65271ab2")
const BONE := Color("c4a47b87")
const IRON := Color("505158da")
const EDGE := Color("ae9986da")
const EMBER := Color("ed4117ff")
const LEFT_WALL := Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
const DECK := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
const SKIN := """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

void fragment() {
    float finish = COLOR.a;
    vec4 knots = texture(grain, UV * vec2(0.14, 0.065));
    vec4 threads = texture(grain, UV * vec2(1.38, 0.21) + knots.rb * 0.034);
    vec4 pores = texture(grain, UV * 2.63);
    float stria = 0.49*threads.g + 0.34*knots.r + 0.17*pores.b;
    float wet = 1.0 - smoothstep(0.32, 0.49, finish);
    ALBEDO = COLOR.rgb * COLOR.rgb * (0.38 + 1.26*stria);
    METALLIC = step(0.8,finish)*0.67;
    ROUGHNESS = clamp(min(finish,0.71) + 0.33*(stria-0.5) - METALLIC*0.5, 0.12, 0.86);
    NORMAL = normalize(NORMAL + (threads.rgb-0.5)*0.125 + (pores.rgb-0.5)*0.047);
    float rim = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0), 3.0);
    EMISSION = wet*rim*vec3(0.036,0.004,0.002)*stria + step(0.95,finish)*vec3(1.9,0.067,0.009);
}
"""

var _rng := RandomNumberGenerator.new()
var _mesh := SurfaceTool.new()
var _count := 0


func build(zone: int) -> void:
	_rng.seed = 60139 + zone * 743
	var pixels := PackedByteArray()
	pixels.resize(64 * 64 * 4)
	for i in 64 * 64:
		pixels.encode_u32(i * 4, _rng.randi())
	var tile := Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, pixels)
	tile.generate_mipmaps()
	var skin := ShaderMaterial.new()
	skin.shader = Shader.new()
	skin.shader.code = SKIN
	skin.set_shader_parameter("grain", ImageTexture.create_from_image(tile))
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_mesh.set_material(skin)
	_count = 0
	match zone:
		0: _arrival()
		1: _processing()
		2: _vault()
		_: return
	var growth := MeshInstance3D.new()
	growth.name = "The graft"
	growth.mesh = _mesh.commit()
	_mesh.clear()
	add_child(growth)


func _vertex(p: Vector3, n: Vector3, uv: Vector2, color: Color) -> void:
	_mesh.set_normal(n)
	_mesh.set_uv(uv)
	_mesh.set_color(color)
	_mesh.add_vertex(p)
	_count += 1


func _tri(a: int, b: int, c: int) -> void:
	_mesh.add_index(a)
	_mesh.add_index(b)
	_mesh.add_index(c)


# Transport the section along the spine. The two smaller vessels share its bends
# but wind in opposite directions, sinking back under the skin at intervals.
func _sweep(points: Array[Vector3], radii: Array[float], tint: Color, sides := 6, braid := false) -> void:
	var u := Vector3.ZERO
	var distance := 0.0
	var phase := _rng.randf_range(0.0, TAU)
	var vein: Array[Vector3] = []
	var seam: Array[Vector3] = []
	var widths: Array[float] = []
	for i in points.size():
		var a := maxi(0, i - 1)
		var b := mini(i + 1, points.size() - 1)
		var axis := points[b] - points[a]
		var slope := (radii[b] - radii[a]) / maxf(axis.length(), 0.0001)
		axis = axis.normalized()
		if i == 0:
			u = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		else:
			distance += points[i].distance_to(points[a])
		var v := axis.cross(u).normalized()
		u = v.cross(axis)
		var twist := phase + distance * 2.4
		var r := radii[i]
		if braid:
			vein.append(points[i] + (u*cos(twist) + v*sin(twist)) * r * 0.95)
			seam.append(points[i] + (u*sin(twist) + v*cos(twist)) * r)
			widths.append(r * 0.23)
		var row := _count
		for j in sides + 1:
			var t := float(j) / sides
			var angle := TAU * t
			var normal := u*cos(angle) + v*sin(angle)
			var bulge := 1.0 + 0.089*sin(3.0*angle + twist) + 0.056*cos(5.0*angle - twist)
			var color := tint * (0.91 + 0.17*cos(angle*4.0 + twist))
			color.a = tint.a
			_vertex(points[i] + normal*r*bulge, (normal - axis*slope).normalized(), Vector2(t, distance), color)
			if i > 0 and j > 0:
				var k := row + j - 1
				_tri(k-sides-1, k, k+1)
				_tri(k-sides-1, k+1, k-sides)
	if braid:
		_sweep(vein, widths, FIBRE, 5)
		_sweep(seam, widths, HIDE, 5)


func _root(knots: Array[Vector3], radius: float) -> void:
	var path: Array[Vector3] = []
	var widths: Array[float] = []
	var last := knots.size() - 1
	for i in last:
		var steps := clampi(ceili(knots[i].distance_to(knots[i+1]) * 4.0), 3, 10)
		for j in steps:
			var t := float(j) / steps
			var p := knots[i].cubic_interpolate(knots[i+1], knots[maxi(i-1, 0)], knots[mini(i+2, last)], t)
			var progress := (i + t) / last
			var taper := 1.0 - pow(progress, 2.4)
			path.append(p)
			widths.append(radius * taper * _rng.randf_range(0.82, 1.15))
	path.append(knots[last])
	widths.append(0.001)
	_sweep(path, widths, MUSCLE if radius > 0.09 else HIDE, 9 if radius > 0.09 else 6, radius > 0.09)


func _thorn(base: Vector3, reach: Vector3) -> void:
	var r := reach.length() * 0.22
	_sweep([base, base + reach*0.46, base + reach*0.82 + Vector3.UP*r, base + reach + Vector3.UP*r*2.1],
		[r, r*0.7, r*0.32, 0.001], BONE)


func _nodule(p: Vector3, radius: float, color: Color) -> void:
	var h := Vector3.UP * radius
	_sweep([p-h*1.31, p-h*0.46, p+h*0.59, p+h*1.25], [0.001, radius, radius*0.81, 0.001], color, 7)


# Fold a ring of sheared, dissimilar sheet-metal tabs away from the wound.
func _rupture(p: Vector3, frame: Basis, size: float) -> void:
	var out := frame.z * size
	var hub := _count
	_vertex(p, frame.z, Vector2.ZERO, CLOT)
	for i in 15:
		var angle := TAU*i/14.0
		var ray := frame.x*cos(angle) + frame.y*sin(angle)
		_vertex(p + ray*size, frame.z, Vector2(cos(angle), sin(angle)), CLOT)
		if i > 0:
			_tri(hub, hub+i+1, hub+i)
	for i in 14:
		var angle := TAU*i/14.0
		var ray := frame.x*cos(angle) + frame.y*sin(angle)
		var across := frame.z.cross(ray)
		var hinge := p + ray*size*0.95 - out*0.26
		var lip := hinge + out*_rng.randf_range(0.53, 1.2) + ray*size*_rng.randf_range(0.07, 0.63)
		var n := across.cross(lip-hinge).normalized()
		var k := _count
		_vertex(hinge - across*size*0.23, n, Vector2.ZERO, IRON)
		_vertex(hinge + across*size*0.23, n, Vector2.RIGHT, IRON)
		_vertex(lip + across*size*0.14, n, Vector2.ONE, EDGE)
		_vertex(lip - across*size*0.09 - out*0.19, n, Vector2.UP, IRON)
		_tri(k, k+2, k+1)
		_tri(k, k+3, k+2)
		_tri(k, k+1, k+2)
		_tri(k, k+2, k+3)
		var bud := p + ray*size*0.54 + out*0.34
		_nodule(bud, size*_rng.randf_range(0.23, 0.42), MUSCLE if i%3 else HIDE)
		if i in [1, 2, 8, 11]:
			_thorn(bud, out*_rng.randf_range(0.62, 1.02) + ray*size*0.31)
		if i in [4, 5, 12]:
			_nodule(bud + out*0.35, size*0.061, EMBER)
	_nodule(p + out*0.24, size*0.57, HIDE)


# A constricted neck, swollen lower chamber and a ragged open seam facing the approach.
func _cocoon(anchor: Vector3, drop: float, scale_factor: float) -> void:
	var s := scale_factor
	var neck := anchor + Vector3.DOWN*drop
	var drift := _rng.randf_range(-0.16, 0.16)
	for i in 3:
		var offset := Vector3(i-1.0, 0, sin(i*3.8))*s
		_sweep([anchor + offset*0.064, anchor.lerp(neck, 0.32) + offset*0.17,
			neck + offset*0.055, neck + Vector3.DOWN*0.37*s], [0.12*s, 0.041*s, 0.093*s, 0.051*s], HIDE)
	var spine: Array[Vector3] = []
	var girth: Array[float] = []
	for r: float in [0.08, 0.15, 0.19, 0.31, 0.37, 0.34, 0.42, 0.46, 0.39, 0.32, 0.17, 0.046, 0.001]:
		var i := spine.size()
		spine.append(neck + Vector3(drift*sin(i*0.54), -i*0.151, 0.058*sin(i*0.88))*s)
		girth.append(r*s)
	_sweep(spine, girth, MUSCLE, 14)
	for j in 9:
		var ribs: Array[Vector3] = []
		var widths: Array[float] = []
		var phase := TAU * j/9.0
		for i in spine.size():
			var angle := phase + 0.43*sin(phase + i*0.52) + i*0.082
			ribs.append(spine[i] + Vector3(cos(angle), 0, sin(angle))*girth[i]*0.96)
			widths.append(girth[i]*_rng.randf_range(0.09, 0.27))
		_sweep(ribs, widths, FIBRE if j%4 == 0 else HIDE)
	for i in range(4, 10):
		var bud := spine[i] + Vector3(0.052*sin(i*2.0), 0, girth[i]/s)*s
		_nodule(bud, 0.108*s, CLOT)
		if i in [5, 6, 9]:
			_nodule(bud + Vector3.BACK*0.1*s, 0.023*s, EMBER)
		else:
			_thorn(bud, Vector3(0.15 if i%2 else -0.18, -0.21, 0.12)*s)
	for i in 3:
		var a := spine[10] + Vector3(i-1, 0, 0.4)*s*0.107
		var b := a + Vector3.DOWN*_rng.randf_range(0.4, 0.94)*s
		_sweep([a, a.lerp(b, 0.48) + Vector3.LEFT*0.036*s, b], [0.046*s, 0.013*s, 0.004*s], CLOT, 5)
		_nodule(b, 0.017*s, MUSCLE)


# Stains are shallow, irregular fans and tapered strips, with no transparent quads.
func _blot(p: Vector3, frame: Basis, w: float, h: float, color: Color) -> void:
	var hub := _count
	var segments := 19 if w > 0.04 else 7
	_vertex(p + frame.z*minf(w*0.09, 0.004), frame.z, Vector2.ZERO, color)
	for i in segments:
		var angle := TAU*i/segments
		var uv := Vector2(w*cos(angle), h*sin(angle))*_rng.randf_range(0.72, 1.19)
		var edge := frame.x*uv.x + frame.y*uv.y
		_vertex(p + edge, (frame.z + edge.normalized()*0.11).normalized(), uv, color)
	for i in segments:
		_tri(hub, hub+1+(i+1)%segments, hub+1+i)


func _drag(a: Vector3, b: Vector3, normal: Vector3, width: float, color: Color) -> void:
	var across := normal.cross(b-a).normalized()
	var bend := _rng.randf_range(-0.7, 0.7)*width
	for i in 10:
		var t := i/9.0
		var mid := a.lerp(b, t) + across*bend*sin(t*PI)
		var half_span := across*width*(1.03-t)*_rng.randf_range(0.47, 1.23)
		var k := _count
		_vertex(mid-half_span, normal, Vector2(0, t), color)
		_vertex(mid+half_span, normal, Vector2(width*2, t), color)
		if i > 0:
			_tri(k-2, k-1, k)
			_tri(k, k-1, k+1)


func _hand(p: Vector3, wall: Basis, tilt: float) -> void:
	var hand := wall * Basis(Vector3.BACK, tilt)
	_blot(p, hand, 0.064, 0.078, OXIDE)
	for i in 5:
		var x := (i-2)*0.03
		var h := 0.177 - absf(x)*0.77
		var tip := p + hand.x*x*1.43 + hand.y*h
		if i == 0:
			tip = p - hand.x*0.119 + hand.y*0.047
		_blot(tip, hand, 0.013, 0.021, OXIDE)
		_drag(tip, p + hand.x*x, wall.z, 0.012, OXIDE)
		var heel := p + hand.x*x
		_drag(heel, heel - wall.y*_rng.randf_range(0.15, 0.36) - wall.x*0.042, wall.z, 0.013, OXIDE)
	for i in 4:
		var start := p + wall.x*(0.24 + i*0.047) + wall.y*_rng.randf_range(0.14, 0.2)
		var end := start - wall.y*_rng.randf_range(0.33, 0.55) - wall.x*0.148
		_drag(start, end, wall.z, 0.012, CLOT)
		_drag(start + wall.x*0.008 + wall.z*0.001, end + wall.x*0.004 + wall.z*0.001, wall.z, 0.004, EDGE)


func _trail(from: Vector3, to: Vector3, width: float) -> void:
	var across := Vector3.UP.cross(to-from).normalized()
	for i in 9:
		var offset := across*width*_rng.randf_range(-1.0, 1.0)
		var start := from + offset + Vector3.UP*i*0.00037
		var end := from.lerp(to, _rng.randf_range(0.55, 1.0)) + offset*0.57 + Vector3.UP*i*0.00037
		_drag(start, end, Vector3.UP, width*_rng.randf_range(0.08, 0.39), OXIDE if i < 3 else CLOT)
	_blot(from, DECK, width*1.27, width*1.15, CLOT)
	# Hair roots fork out of one side of the clot, flush with the deck.
	var along := (to-from).normalized()
	for i in 4:
		var start := from + along*width*i*0.39
		var turn := across*width*_rng.randf_range(-1.41, 0.71)
		var fork := start + turn + along*width
		_root([start, fork, fork + along*width*1.3 + turn*0.34, fork + along*width*2.8 + turn], width*0.056)
		_root([fork, fork + turn*0.68 + along*width*0.5, fork + turn + along*width*1.8], width*0.029)
	for i in 38:
		var t := _rng.randf()
		var spot := from.lerp(to, t) + across*width*_rng.randf_range(-1.67, 1.67)
		var r := width*_rng.randf_range(0.017, 0.28)*(1.18-t)
		_blot(spot, DECK, r, r*_rng.randf_range(0.51, 1.59), MUSCLE if i%5 == 0 else CLOT)


func _arrival() -> void:
	# One locker has split at its louvres. Follow the drag across the drain,
	# past the handprint on the sector plate and up into the cable tray.
	var p := Vector3(-2.645, 2.13, 0.756)
	_rupture(p, LEFT_WALL, 0.34)
	_root([p, Vector3(-2.29, 1.96, 0.85), Vector3(-2.48, 1.38, 1.24),
		Vector3(-2.43, 0.54, 1.03), Vector3(-2.29, 0.12, 0.61), Vector3(-1.73, 0.055, 0.35),
		Vector3(-1.52, 0.024, -0.29), Vector3(-1.06, 0.008, -0.52)], 0.176)
	_root([p, Vector3(-2.27, 2.37, 0.51), Vector3(-2.51, 2.94, -0.16),
		Vector3(-2.36, 3.38, -0.64), Vector3(-1.88, 3.59, -1.18), Vector3(-1.57, 3.75, -2.31)], 0.128)
	_root([p, Vector3(-2.32, 1.77, 0.36), Vector3(-2.56, 1.31, -0.19),
		Vector3(-2.63, 0.76, -0.36), Vector3(-2.73, 0.89, -1.06)], 0.083)
	_root([Vector3(-2.39, 0.24, 0.88), Vector3(-2.21, 0.047, 1.42),
		Vector3(-1.84, 0.035, 1.69), Vector3(-1.69, 0.008, 2.34)], 0.069)
	_hand(Vector3(-2.741, 1.86, -1.42), LEFT_WALL, -0.29)
	_cocoon(Vector3(-1.91, 3.93, -1.28), 0.49, 0.61)
	_trail(Vector3(-2.15, 0.006, 0.71), Vector3(-1.63, 0.005, -1.72), 0.34)
	_trail(Vector3(-0.81, 0.005, 0.14), Vector3(0.51, 0.005, -2.58), 0.205)


func _processing() -> void:
	# The fan has hauled a bundle up through the rear deck. It trails off
	# beneath the walkway, clear of the relay on top and the portal below.
	var fan := Vector3(-7.45, 6.31, -29.29)
	_rupture(fan, Basis.IDENTITY, 0.69)
	_root([fan, Vector3(-8.14, 5.95, -28.89), Vector3(-8.55, 4.91, -29.22),
		Vector3(-9.37, 4.28, -29.38), Vector3(-9.79, 4.06, -28.58), Vector3(-10.62, 4.015, -28.03)], 0.31)
	_root([fan, Vector3(-6.71, 6.97, -28.98), Vector3(-6.56, 7.82, -29.41),
		Vector3(-5.26, 8.63, -29.37), Vector3(-4.57, 8.92, -28.8)], 0.2)
	var vent := Vector3(-7.7, 2.46, -29.828)
	_rupture(vent, Basis.IDENTITY, 0.47)
	for i in 13:
		var drip := Vector3(-8.15 + i*0.073, 2.25, -29.884)
		_drag(drip, drip + Vector3.DOWN*_rng.randf_range(0.39, 1.65), Vector3.BACK,
			_rng.randf_range(0.009, 0.036), OXIDE if i%3 else CLOT)
	_root([vent, Vector3(-8.22, 2.89, -29.27), Vector3(-9.25, 3.51, -29.23),
		Vector3(-9.43, 3.41, -27.86), Vector3(-8.38, 3.5, -26.2)], 0.24)
	_root([vent, Vector3(-7.36, 1.99, -29.43), Vector3(-6.66, 1.35, -29.69),
		Vector3(-6.47, 0.26, -29.52), Vector3(-5.81, 0.072, -29.02), Vector3(-4.68, 0.008, -29.24)], 0.19)
	_hand(Vector3(-5.83, 1.72, -29.883), Basis.IDENTITY, 0.23)
	_cocoon(Vector3(-8.54, 3.71, -28.94), 0.52, 0.94)
	_cocoon(Vector3(-7.14, 3.71, -27.53), 0.34, 0.49)
	_trail(Vector3(-6.55, 0.006, -28.86), Vector3(-3.25, 0.006, -24.27), 0.53)
	_trail(Vector3(-8.45, 0.005, -28.48), Vector3(-7.94, 0.005, -26.27), 0.37)
	var intake := Vector3(-10.79, 2.58, -15.28)
	_rupture(intake, LEFT_WALL, 0.45)
	_root([intake, Vector3(-10.37, 2.19, -14.55), Vector3(-10.71, 1.17, -14.23),
		Vector3(-10.55, 0.19, -13.31), Vector3(-9.66, 0.062, -13.17), Vector3(-8.91, 0.01, -13.67)], 0.21)
	_root([intake, Vector3(-10.42, 2.87, -16.58), Vector3(-10.7, 2.31, -17.43),
		Vector3(-10.84, 2.47, -19.31)], 0.126)
	_trail(Vector3(-10.18, 0.004, -13.21), Vector3(-7.96, 0.004, -15.87), 0.33)
	var grille := Vector3(10.75, 4.72, -11.4)
	_rupture(grille, Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), 0.51)
	_root([grille, Vector3(10.29, 5.15, -12.4), Vector3(10.56, 6.22, -12.95),
		Vector3(9.76, 7.15, -13.77), Vector3(8.42, 7.86, -14.37)], 0.26)
	_cocoon(Vector3(8.36, 8.11, -14.23), 1.58, 1.19)


func _vault() -> void:
	# Climb the inside corners, then break away from the masonry into the vault.
	for side: float in [-1.0, 1.0]:
		var z := -41.0 if side < 0 else -51.0
		var foot := Vector3(5.14*side, 0.08, z+0.79)
		var crown := Vector3(5.03*side, 11.61, z+0.65)
		_root([foot, Vector3(5.48*side, 1.5, z+1.03), Vector3(5.11*side, 3.61, z+0.98),
			Vector3(4.89*side, 5.2, z+0.29), Vector3(4.97*side, 6.91, z-0.65),
			Vector3(4.64*side, 8.61, z-0.41), Vector3(4.69*side, 10.52, z+0.77), crown,
			Vector3(4.24*side, 12.78, z+1.12), Vector3(2.57*side, 13.52, z+1.52)], 0.345)
		_root([crown, Vector3(5.0*side, 10.39, z+1.12), Vector3(6.23*side, 8.2, z+1.16),
			Vector3(6.53*side, 6.45, z+0.97), Vector3(5.82*side, 4.38, z+1.02),
			Vector3(5.12*side, 3.56, z+0.87)], 0.247)
		for i in 5:
			var base := Vector3(4.95*side, 4.72+i*0.39, z+0.54-i*0.25)
			_thorn(base, Vector3(-side*_rng.randf_range(0.46, 0.93), 0.28, 0.23))
		_root([foot, Vector3(4.79*side, 0.11, z+1.56), Vector3(4.13*side, 0.057, z+1.83),
			Vector3(3.22*side, 0.02, z+2.98), Vector3(3.55*side, 0.005, z+3.79)], 0.12)
		_trail(Vector3(4.96*side, 0.006, z+1.21), Vector3(3.09*side, 0.006, z+4.2), 0.52)
		var other := -92.0-z
		_root([Vector3(6.8*side, 3.1, other+0.75), Vector3(6.91*side, 4.47, other+0.99),
			Vector3(6.27*side, 6.18, other+1.01), Vector3(5.21*side, 7.93, other+0.99),
			Vector3(4.84*side, 9.31, other+0.28), Vector3(5.13*side, 10.8, other-0.57)], 0.216)
	_root([Vector3(-5.1, 11.42, -40.46), Vector3(-4.09, 12.21, -41.16),
		Vector3(-3.19, 12.13, -43.53), Vector3(-3.63, 11.54, -45.08), Vector3(-4.92, 12.21, -47.63),
		Vector3(-5.38, 12.72, -50.41)], 0.32)
	_root([Vector3(5.23, 10.81, -50.19), Vector3(3.91, 11.69, -49.61),
		Vector3(3.17, 12.52, -48.48), Vector3(1.06, 13.36, -47.09), Vector3(-0.37, 13.53, -46.3)], 0.29)
	_cocoon(Vector3(-3.61, 11.66, -45.12), 2.79, 1.64)
	_cocoon(Vector3(-3.15, 12.21, -43.48), 1.47, 0.87)
	_cocoon(Vector3(3.93, 11.79, -49.64), 3.71, 1.42)
