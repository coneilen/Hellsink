extends Node3D

## The sculpt and the part drawings use millimetres. Mesh vertices, pivots and
## the emission point cross into Godot in metres; carry belongs to the parent.
const FINISH = preload("res://player/gear.gdshader")
const RAIL := Transform3D(Basis(Vector3.UP, 0.235), Vector3(0.086, -0.135, -0.615))
const NAMES := ["Vector", "Prism", "Arc Loom", "Null Star", "Rime", "Medlink",
	"Shardstorm", "Tripline", "Comet", "Aphelion"]
const FLUX := [Color("14efff"), Color("ff8619"), Color("ba65ff"),
	Color("ff2435"), Color("439fff"), Color("36ff97"), Color("ffbd14"),
	Color("a5ff25"), Color("ff4c19"), Color("63faff")]
const PORTS := [Vector3(0, 12, -306), Vector3(0, 4, -252), Vector3(0, 28, -279),
	Vector3(0, 0, -267), Vector3(0, 8, -288), Vector3(0, -2, -234),
	Vector3(0, 14, -240), Vector3(0, 12, -266), Vector3(0, 0, -299), Vector3(-9, 10, -302)]

# Palette indices also identify specialty finishes in the shader.
enum { BONE, ASH, CARBON, RUBBER, ALLOY, BRASS, AMBER, INK, LIGHT, PLASMA,
	ARC, VOID, ICE, DISPLAY, ORANGE, INDIGO, GREEN, OXBLOOD, SHARD, SCAN, SUN, TARGET, LIME }
const PALETTE := [Color("e5e3d6"), Color("98a4aa"), Color("333e49"), Color("171e26"),
	Color("76818a"), Color("be7245"), Color("ffae23"), Color("11161a"), Color.WHITE,
	Color.WHITE, Color.WHITE, Color.BLACK, Color("bceaff"), Color.WHITE, Color("e45318"),
	Color("34578a"), Color("138867"), Color("802839"), Color("ffb425"), Color.WHITE,
	Color.WHITE, Color.WHITE, Color("93be25")]
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const SIDES: Array[float] = [-1.0, 1.0]
const LEFT_FACE := Basis(Vector3.UP, -PI * 0.5)
const TOP_FACE := Basis(Vector3.RIGHT, -PI * 0.5)

var _material := ShaderMaterial.new()
var _devices: Array[Node3D] = []
var _selected := 0
var _wheel: MeshInstance3D
var _wings: Array[MeshInstance3D] = []
var _spark: MeshInstance3D
var _cages: Array[MeshInstance3D] = []
var _crystal: MeshInstance3D
var _pads: Array[MeshInstance3D] = []
var _shards: Array[MeshInstance3D] = []
var _sweeps: Array[MeshInstance3D] = []
var _drives: Array[MeshInstance3D] = []
var _orbits: Array[MeshInstance3D] = []

var _mount: Node3D
var _surface := SurfaceTool.new()

func build() -> void:
	if not _devices.is_empty():
		return
	_material.shader = FINISH
	var rng := RandomNumberGenerator.new()
	rng.seed = 57172
	var pixels := PackedByteArray()
	pixels.resize(128 * 128 * 4)
	for i in 128 * 128:
		pixels.encode_u32(i * 4, rng.randi())
	var grain := Image.create_from_data(128, 128, false, Image.FORMAT_RGBA8, pixels)
	grain.generate_mipmaps()
	_material.set_shader_parameter(&"grain", ImageTexture.create_from_image(grain))
	_mount = self
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grip(Vector3(190, -190, -385), Vector3(-0.145396, 0.924634, -0.352011).normalized(), 71)
	_grip(Vector3(65, -215, -615), Vector3(0.31, 0, 1).normalized(), 87)
	_finish()
	_chassis()
	_finish().transform = RAIL
	for i in NAMES.size():
		_mount = Node3D.new()
		_mount.name = NAMES[i]
		_mount.transform = RAIL
		_mount.visible = false
		add_child(_mount)
		_devices.append(_mount)
		match i:
			0: _vector()
			1: _prism()
			2: _loom()
			3: _null_star()
			4: _rime()
			5: _medlink()
			6: _shardstorm()
			7: _tripline()
			8: _comet()
			9: _aphelion()
	_mount = null
	select(_selected)

func select(index: int) -> void:
	if index < 0 or index >= NAMES.size():
		return
	if not _devices.is_empty():
		_devices[_selected].hide()
		_devices[index].show()
		_material.set_shader_parameter(&"flux", FLUX[index])
	_selected = index

func origin() -> Vector3:
	return RAIL * (PORTS[_selected] * 0.001)

func pose(t: float, flare: float, charge: float) -> void:
	if _devices.is_empty():
		return
	_material.set_shader_parameter(&"clock", t)
	_material.set_shader_parameter(&"flare", flare)
	_material.set_shader_parameter(&"charge", charge)
	var lift := 0.45 * charge + flare
	match _selected:
		0:
			_wheel.rotation.z = t * 1.8 + lift * 1.4
			_wheel.position.z = -0.158 - charge * 0.052
		1:
			for i in 2:
				_wings[i].rotation.y = (1 - i * 2) * (0.035 * charge + 0.14 * flare)
		2:
			_spark.rotation = Vector3(t * 2.0, t * 1.3 + lift, t * 0.6)
			_spark.scale = Vector3.ONE * (1.0 + 0.24 * charge + 0.48 * flare)
		3:
			_cages[0].rotation = Vector3(0.17, -0.26, t * 0.48 + lift)
			_cages[1].rotation = Vector3(-0.34, 0.24, -t * 0.87 - lift * 1.5)
			_cages[2].rotation = Vector3(0.0, 0.0, t * 1.6 + lift * 2.0)
		4:
			_crystal.rotation.z = -t * 0.38 - lift * 0.72
		5:
			for i in 2:
				_pads[i].position.x = (2 * i - 1) * (0.044 + 0.004 * sin(t * 2.8) - 0.016 * charge + 0.012 * flare)
		6:
			for i in _shards.size():
				var phase := t * 2.5 + i * 2.4
				_shards[i].rotation = Vector3(0.14 * cos(phase), phase * 0.42, (3-i)*0.18)
				_shards[i].position.y = 0.020 + 0.007*sin(phase) + lift*0.009
		7:
			for i in 2:
				_sweeps[i].rotation.x = (1-i*2) * (0.32*sin(t*2.2) + lift*0.4)
		8:
			for i in 2:
				_drives[i].rotation.z = (1-i*2) * (t * 1.65 + lift * 1.7)
		9:
			_orbits[0].basis = Basis(Z, t*0.53) * Basis(Y, 0.95+0.32*sin(t*1.7))
			_orbits[1].basis = Basis(Z, -t*0.91) * Basis(X, 1.13+lift*0.57)
			_orbits[2].rotation = Vector3(t*0.4, t*0.8, t*0.57)
			_orbits[2].scale = Vector3.ONE * (1.0 + 0.08*sin(t*4.4) + 0.38*lift)

# Each rigid group is a single surface, including trim, decals and lights.
func _finish(pivot := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	_surface.index()
	part.mesh = _surface.commit()
	part.material_override = _material
	part.layers = 16
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = pivot * 0.001
	_mount.add_child(part)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return part

func _paint(id: int) -> void:
	var tint: Color = PALETTE[id]
	tint.a = float(id) / 255.0
	_surface.set_color(tint)

func _point(p: Vector3, u: float, v: float) -> void:
	_surface.set_uv(Vector2(u, v))
	_surface.add_vertex(p * 0.001)

# Drawings are counterclockwise as viewed from outside. Godot fronts are clockwise.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_surface.set_normal((b - a).cross(d - a).normalized())
	_point(a, 0, 0)
	_point(c, 1, 1)
	_point(b, 1, 0)
	_point(a, 0, 0)
	_point(d, 0, 1)
	_point(c, 1, 1)

func _frame(axis: Vector3) -> Basis:
	var z := axis.normalized()
	var x := (Y if absf(z.y) < 0.98 else -Z).cross(z).normalized()
	return Basis(x, z.cross(x), z)

func _join(lo: PackedVector3Array, hi: PackedVector3Array) -> void:
	for i in lo.size():
		var j := (i + 1) % lo.size()
		_quad(lo[i], lo[j], hi[j], hi[i])

func _cap(row: PackedVector3Array, normal: Vector3, reverse: bool) -> void:
	_surface.set_normal(normal)
	for i in range(1, row.size() - 1):
		_point(row[0], 0, 0)
		_point(row[i if reverse else i + 1], 0, 0)
		_point(row[i + 1 if reverse else i], 0, 0)

# Loft an eight-sided inset shell with rolled end lips, or a turned polygon.
func _solid(p: Vector3, size: Vector3, id: int, cut: float, axes: Basis, taper: float, sides: int) -> void:
	_paint(id)
	var half := size * 0.5
	var narrow := minf(half.x, half.y) * minf(1.0, taper)
	var lip := minf(cut * 0.38, minf(half.z * 0.38, narrow * 0.18))
	var rows := 4 if lip > 0.45 else 2
	var last := PackedVector3Array()
	for k in rows:
		var end := k == 0 or k == rows - 1
		var sign_z := -1.0 if k < rows / 2.0 else 1.0
		var z := sign_z * (half.z - (lip if not end else 0.0))
		var scale_xy := lerpf(1.0, taper, (z + half.z) / size.z)
		var inset := lip if end and rows == 4 else 0.0
		var w := half.x * scale_xy - inset
		var h := half.y * scale_xy - inset
		var row := PackedVector3Array()
		if sides == 0:
			var c := clampf(cut * scale_xy, 0.05, minf(w, h) * 0.88)
			for xy: Vector2 in [Vector2(-w+c,-h), Vector2(w-c,-h), Vector2(w,-h+c), Vector2(w,h-c),
				Vector2(w-c,h), Vector2(-w+c,h), Vector2(-w,h-c), Vector2(-w,-h+c)]:
				row.append(p + axes * Vector3(xy.x, xy.y, z))
		else:
			for i in sides:
				var a := TAU * i / sides
				row.append(p + axes * Vector3(w * cos(a), h * sin(a), z))
		if k == 0:
			_cap(row, -axes.z, true)
		else:
			_join(last, row)
		last = row
	_cap(last, axes.z, false)

func _shell(p: Vector3, size: Vector3, id: int, cut := 5.0, axes := Basis.IDENTITY) -> void:
	_solid(p, size, id, cut, axes, 1.0, 0)

func _span(a: Vector3, b: Vector3, w: float, h: float, id: int, cut := 4.0, taper := 1.0) -> void:
	_solid((a+b)*0.5, Vector3(w,h,a.distance_to(b)), id, cut, _frame(b-a), taper, 0)

func _rod(a: Vector3, b: Vector3, radius: float, id: int, sides := 12, taper := 1.0) -> void:
	_solid((a+b)*0.5, Vector3(radius*2,radius*2,a.distance_to(b)), id,
		minf(radius*0.28, 5.0), _frame(b-a), taper, sides)

func _disc(p: Vector3, axis: Vector3, radius: float, depth: float, id: int, sides := 16) -> void:
	_rod(p - axis*depth*0.5, p + axis*depth*0.5, radius, id, sides)

func _ring(p: Vector3, radius: float, width: float, depth: float, id: int,
		start := 0.0, sweep := TAU, axes := Basis.IDENTITY) -> void:
	_paint(id)
	var steps := maxi(2, ceili(sweep * 7.5))
	var last := PackedVector3Array()
	var z := axes.z * (0.5 * depth)
	for i in steps + 1:
		var a := start + sweep * i / steps
		var r := axes.x * cos(a) + axes.y * sin(a)
		var inside := p + r * (radius - width)
		var outside := p + r * radius
		var row := PackedVector3Array([inside-z, inside+z, outside+z, outside-z])
		if i > 0:
			_join(last, row)
		if sweep < TAU and i == 0:
			_quad(row[3], row[2], row[1], row[0])
		elif sweep < TAU and i == steps:
			_quad(row[0], row[1], row[2], row[3])
		last = row

func _tile(p: Vector3, w: float, h: float, id: int, axes := Basis.IDENTITY) -> void:
	_paint(id)
	var x := axes.x * (w * 0.5)
	var y := axes.y * (h * 0.5)
	_quad(p-x-y, p+x-y, p+x+y, p-x+y)

func _bolt(p: Vector3, axis: Vector3, r := 4.0) -> void:
	_disc(p, axis, r, 1.8, ALLOY, 10)
	_disc(p + axis, axis, r * 0.55, 0.6, INK, 6)

func _warning(p: Vector3, axes: Basis, count: int) -> void:
	_paint(AMBER)
	for i in count:
		var a := p + axes.x * (8.0*i - 4.0*count) - axes.y*4.0
		var d := axes.x*4.0 + axes.y*8.0
		_quad(a, a+axes.x*4.0, a+axes.x*4.0+d, a+d)

# Die-cut serials use a tiny 3 x 5 stencil, independent of font resources.
const GLYPHS := {
	"V": [5,5,5,5,2], "P": [6,5,6,4,4], "A": [2,5,7,5,5], "N": [5,7,7,7,5],
	"R": [6,5,6,5,5], "M": [5,7,7,5,5], "-": [0,0,7,0,0], "0": [7,5,5,5,7],
	"1": [2,6,2,2,7], "2": [7,1,7,4,7], "3": [7,1,7,1,7], "4": [5,5,7,1,1],
	"5": [7,4,7,1,7], "6": [7,4,7,5,7], "7": [7,1,2,2,2], "8": [7,5,7,5,7],
	"9": [7,5,7,1,7], "S": [7,4,7,1,7], "T": [7,2,2,2,2], "C": [7,4,4,4,7]
}

func _stamp(p: Vector3, text: String, unit: float, id: int, axes := Basis.IDENTITY) -> void:
	for i in text.length():
		var glyph: Array = GLYPHS[text[i]]
		for y in 5:
			for x in 3:
				if int(glyph[y]) & (4 >> x):
					var offset := Vector3(i*4 + x - text.length()*2 + 1, 2-y, 0) * unit
					_tile(p + axes*offset, unit, unit, id, axes)

func _grip(p: Vector3, axis: Vector3, extent: float) -> void:
	_disc(p, axis, 24, extent*2, RUBBER)
	for i in range(-5, 6):
		_disc(p + axis*(extent*i/6.0), axis, 24.4, 2.4, CARBON, 12)
	for s in SIDES:
		var end := p + axis*extent*s
		_disc(end, axis, 27, 13, CARBON)
		_disc(end + axis*s*4.0, axis, 27.5, 2, AMBER)
		_disc(end + axis*s*7.0, axis, 21, 3, ALLOY)
		_bolt(end + axis*s*9.0, axis*s, 9)

func _chassis() -> void:
	_shell(Vector3(0,-17,67), Vector3(55,30,345), RUBBER, 8)
	for s in SIDES:
		_span(Vector3(-20+s*6,-80,s*87), Vector3(0,-18,s*103), 35,32, CARBON, 6)
	_span(Vector3(36,-80,181), Vector3(9,-17,145), 34,40, CARBON, 7)
	# Keep the back of the housing clear for the slot readout above the glove.
	_span(Vector3(32,-61,251), Vector3(6,-29,167), 42,36, CARBON, 9)
	_span(Vector3(36,-52,246), Vector3(12,-25,175), 36,19, ALLOY, 6)
	_span(Vector3(26,-46,239), Vector3(10,-25,183), 6,5, LIGHT, 2)
	for i in 9:
		_shell(Vector3(-29,-16,49+i*9), Vector3(10,26,5), ALLOY, 2)

func _vector() -> void:
	# A long open shuttle. The luminous ribbon hangs between two swept vanes.
	_span(Vector3(0,-6,246), Vector3(0,2,-104), 83,68, CARBON, 15, 0.69)
	_span(Vector3(0,18,239), Vector3(0,22,87), 86,48, BONE, 12, 0.87)
	_shell(Vector3(0,14,241), Vector3(73,45,13), RUBBER, 10)
	_shell(Vector3(0,14,248), Vector3(63,36,4), ALLOY, 6)
	_tile(Vector3(0,14,250.3), 48,27, INK)
	_stamp(Vector3(0,17,250.7), "V-01", 2.35, BONE)
	for i in 7:
		_tile(Vector3(-18+i*6,6,251), 4,3, LIGHT if i < 5 else CARBON)
	for s in SIDES:
		_bolt(Vector3(s*27,15,250), Z, 2.8)
		_span(Vector3(s*35,3,223), Vector3(s*31,6,-60), 23,36, BONE, 7, 0.64)
		_span(Vector3(s*37,25,101), Vector3(s*30,24,-88), 12,14, CARBON, 3, 0.68)
		_span(Vector3(s*36,32,95), Vector3(s*30,29,-82), 5,4, LIGHT, 1)
		_span(Vector3(s*32,1,-51), Vector3(s*49,9,-184), 18,43, ASH, 6, 0.83)
		_span(Vector3(s*49,9,-177), Vector3(s*14,12,-306), 20,38, BONE, 6, 0.42)
		_span(Vector3(s*48,29,-179), Vector3(s*27,24,-256), 8,6, AMBER, 2, 0.7)
		_span(Vector3(s*39,8,-172), Vector3(s*9,12,-299), 7,18, LIGHT, 2, 0.45)
		_span(Vector3(s*47,6,202), Vector3(s*43,7,118), 3,6, CARBON, 1)
		for z in [110, 218]:
			_bolt(Vector3(s*45,5,z), X*s)
	_shell(Vector3(0,26,3), Vector3(48,16,184), INK, 5)
	_span(Vector3(0,35,82), Vector3(0,35,-88), 22,5, PLASMA, 1, 0.5)
	for i in 8:
		_shell(Vector3(0,36,70-i*18), Vector3(46,6,6), ALLOY, 1.5, Basis(X,-0.35))
	_tile(Vector3(0,43,164), 32,72, CARBON, TOP_FACE)
	for i in 3:
		for s in SIDES:
			_span(Vector3(0,43.5,134+i*19), Vector3(s*12,43.5,145+i*19), 4,1, LIGHT, 0.2)
	_warning(Vector3(0,43,215), TOP_FACE, 5)
	_span(Vector3(0,12,-80), Vector3(0,12,-306), 18,21, PLASMA, 6, 0.15)
	_finish()
	for i in 3:
		var a := TAU*i/3
		_ring(Vector3.ZERO, 33,10,34, CARBON, a,1.65)
		_ring(Z*18, 32,6,3, ALLOY, a,1.65)
		_ring(Z*20, 31,3,2, LIGHT, a+0.08,1.45)
		_ring(Vector3.ZERO, 23,3,33, LIGHT, a,1.65)
	_wheel = _finish(Vector3(0,12,-158))

func _prism() -> void:
	# Folding sectors form a broad, scalloped fan of hot amber glass.
	_shell(Vector3(0,-1,106), Vector3(110,78,245), CARBON, 16)
	_shell(Vector3(0,7,192), Vector3(123,79,95), ORANGE, 18)
	_shell(Vector3(0,5,239), Vector3(109,68,14), RUBBER, 14)
	_shell(Vector3(0,8,247), Vector3(93,50,8), BONE, 8)
	_stamp(Vector3(-10,13,251.4), "P-02", 3.1, INK)
	_warning(Vector3(-11,-5,251.4), Basis.IDENTITY, 6)
	for i in 3:
		_tile(Vector3(28,20-i*12,251.6), 14,7, INK)
		_tile(Vector3(28,20-i*12,252), 11,4, LIGHT)
	_shell(Vector3(0,26,74), Vector3(117,33,133), INK, 10)
	for i in 7:
		_shell(Vector3(0,43,25+i*16), Vector3(106,10,8), ALLOY, 2, Basis(X,0.35))
		_shell(Vector3(0,43,32+i*16), Vector3(65,3,3), LIGHT, 0.6)
	for s in SIDES:
		_span(Vector3(50*s,4,172), Vector3(73*s,0,-58), 28,63, BONE, 9, 1.23)
		_disc(Vector3(64*s,3,188), X*s, 25,12, CARBON)
		_disc(Vector3(71*s,3,188), X*s, 20,4, ALLOY)
		_bolt(Vector3(74*s,3,188), X*s, 10)
		for i in 6:
			_shell(Vector3((62+i*1.8)*s,38,111-i*18), Vector3(17,6,9), ORANGE, 1.5)
		_bolt(Vector3(40*s,-6,251), Z, 3.3)
	_shell(Vector3(0,-5,-86), Vector3(156,64,89), RUBBER, 10)
	_disc(Vector3(0,25,-54), Y, 66,19, ORANGE, 24)
	_disc(Vector3(0,38,-54), Y, 55,12, CARBON, 24)
	_ring(Vector3(0,45,-54), 46,7,3, LIGHT, 0,TAU,TOP_FACE)
	_bolt(Vector3(0,45,-54), Y, 21)
	_span(Vector3(0,3,-104), Vector3(0,4,-247), 27,54, ORANGE, 5, 1.58)
	_span(Vector3(0,31,-110), Vector3(0,45,-249), 13,6, PLASMA, 1, 1.5)
	_finish()
	for s in SIDES:
		for i in range(1, 5):
			var dir := Vector3(s*sin(i*0.217), 0, -cos(i*0.217))
			var tip := dir * (211-i*5)
			_span(dir*65, tip, 16,36, CARBON, 4, 2.03)
			_span(dir*76+Y*12, tip+Y*19, 15,24, ORANGE if i < 4 else BONE, 4, 1.84)
			_span(dir*86+Y*27, tip+Y*43, 8,4, PLASMA, 1, 1.95)
			_span(tip-dir*25, tip+dir*8, 37,88, BONE if i == 4 else CARBON, 8)
			_span(tip-dir*16+Y*44, tip-dir*5+Y*44, 32,4, LIGHT, 1)
			_bolt(tip-dir*36+Y*34, Y, 5)
		_wings.append(_finish(Vector3(0,0,-42)))

func _coil(a: Vector3, b: Vector3, radius: float, count: int) -> void:
	var axis := (b-a).normalized()
	_rod(a,b,radius*0.73, LIGHT)
	for i in count:
		var p := a.lerp(b, (i+0.5)/count)
		_disc(p, axis, radius, a.distance_to(b)*0.64/count, BRASS if i%3 else CARBON)
	_disc(a,axis,radius*1.09,8, ALLOY)
	_disc(b,axis,radius*1.09,8, ALLOY)

func _filament(a: Vector3, b: Vector3, seed_angle: float) -> void:
	var last := a
	for i in range(1, 12):
		var u := i/11.0
		var p := a.lerp(b,u) + Vector3(sin(i*2.6),cos(i*4.1+seed_angle),sin(i+seed_angle))*sin(u*PI)*9.0
		_rod(last,p,1.6, ARC, 5)
		last = p

func _loom() -> void:
	# Ceramic wishbone with a pair of bifurcating, wound conductor trees.
	_span(Vector3(0,-4,247), Vector3(0,-4,-97), 75,61, CARBON, 14, 0.8)
	_span(Vector3(0,13,231), Vector3(0,21,100), 72,53, BONE, 11, 1.18)
	_disc(Vector3(0,12,235), Z, 35,21, BRASS, 12)
	_disc(Vector3(0,12,246), Z, 29,8, INK)
	_ring(Vector3(0,12,251), 25,3,2, LIGHT, -0.85,4.84)
	_stamp(Vector3(0,12,251), "A-03", 2, BONE)
	_coil(Vector3(0,27,100), Vector3(0,27,-49), 26, 12)
	for s in SIDES:
		var root := Vector3(32*s,0,-51)
		var elbow := Vector3(99*s,11,-135)
		var knuckle := Vector3(83*s,32,-224)
		var tip := Vector3(48*s,32,-285)
		var spur := Vector3(145*s,52,-199)
		_span(Vector3(26*s,0,12), elbow, 41,58, BONE, 9, 0.86)
		_span(root+Y*29, elbow+Y*24, 15,6, AMBER, 1)
		_disc(elbow,Y,27,58, CARBON, 10)
		_bolt(elbow+Y*30,Y,14)
		_coil(elbow, knuckle, 19, 7)
		_rod(knuckle, tip, 16, BONE, 8, 0.33)
		_disc(knuckle,(tip-knuckle).normalized(),21,14, BRASS, 8)
		_rod(tip,tip+(tip-knuckle).normalized()*15,7, PLASMA, 8, 0.15)
		_rod(elbow,spur,12, ALLOY, 8, 0.38)
		_rod(spur,spur+(spur-elbow).normalized()*17,6, LIGHT, 8, 0.2)
		_filament(spur,tip,s)
		_filament(tip,PORTS[2],s*4.0)
		var side := Vector3(51*s,10,119)
		_coil(side, Vector3(43*s,0,28), 15, 8)
		_rod(side,Vector3(32*s,14,199),12, CARBON)
		_rod(Vector3(34*s,11,36),root,9, BRASS)
		_shell(Vector3(s*25,46,126), Vector3(16,9,37), CARBON, 2)
		_bolt(Vector3(s*25,51,126),Y)
	_finish()
	for i in 3:
		_ring(Vector3.ZERO, 17,2.4,2.5, LIGHT, 0,TAU,Basis(Y,i*PI/3))
	_rod(-Y*14,Y*2,1, PLASMA, 6, 10)
	_rod(Y*2,Y*14,10, PLASMA, 6, 0.1)
	_spark = _finish(PORTS[2])

func _null_star() -> void:
	# Low-slung cradle leaves the eclipse visible through the two moving cages.
	_shell(Vector3(4,-10,115), Vector3(119,65,260), RUBBER, 17)
	_shell(Vector3(4,3,191), Vector3(131,67,91), CARBON, 14)
	_shell(Vector3(4,4,236), Vector3(115,56,17), OXBLOOD, 12)
	_shell(Vector3(4,4,245), Vector3(107,50,9), INK, 10)
	_stamp(Vector3(19,6,250), "N-04", 3.3, ASH)
	_warning(Vector3(19,-11,250), Basis.IDENTITY, 6)
	for i in 3:
		_ring(Vector3(-26,5,250), 18-i*5,2.5,2, LIGHT, i*1.6,4.7)
	for s in SIDES:
		_span(Vector3(42*s,0,213), Vector3(66*s,-25,-95), 38,77, CARBON, 10, 0.9)
		_span(Vector3(48*s,39,199), Vector3(65*s,10,-91), 14,4, OXBLOOD, 1)
		_span(Vector3(49*s,42,153), Vector3(63*s,17,-62), 5,4, LIGHT, 1)
		_span(Vector3(66*s,-24,-82), Vector3(97*s,-48,-209), 33,63, RUBBER, 7, 1.24)
		_span(Vector3(66*s,5,-85), Vector3(98*s,-11,-216), 34,19, ALLOY, 5, 0.95)
		_span(Vector3(59*s,13,-87), Vector3(90*s,-2,-210), 9,5, LIGHT, 1)
		_disc(Vector3(98*s,-37,-195), X*s, 32,41, CARBON, 12)
		_disc(Vector3(119*s,-37,-195), X*s, 25,3, OXBLOOD, 12)
		_bolt(Vector3(121*s,-37,-195), X*s, 14)
		for i in 9:
			_shell(Vector3((65+i*2)*s,-5-i*2,137-i*21), Vector3(15,58,9), ALLOY, 3, Basis(X,-0.26))
	for i in 6:
		_shell(Vector3(0,20,126-i*25), Vector3(74,19,18), CARBON, 5)
		_shell(Vector3(0,30,126-i*25), Vector3(53-i*6,3,5), LIGHT, 1)
	var core: Vector3 = PORTS[3]
	_ring(core, 109,17,35, CARBON, PI+0.26, PI-0.52)
	_ring(core+Z*19, 105,5,4, OXBLOOD, PI+0.26, PI-0.52)
	for i in 9:
		var a := PI+0.35+i*0.305
		_bolt(core + Z*22 + Vector3(cos(a),sin(a),0)*101, Z, 4.5)
	_finish()
	for k in 2:
		var r := 91.0 - 22*k
		var n := 8-k*3
		for i in n:
			var a := i*TAU/n
			var sweep := TAU/n-0.085
			_ring(Vector3.ZERO,r,16,19, CARBON if k == 0 else OXBLOOD, a,sweep)
			_ring(Z*10,r-1,4,2, ALLOY, a,sweep)
			_ring(Z*11,r-10,4,3, LIGHT, a+0.04,sweep-0.08)
			_ring(Vector3.ZERO,r-15,3,21, LIGHT, a,sweep)
			_ring(Vector3.ZERO,r+2,19,25, ASH if i%3 == 0 else INK, a,0.12)
		_cages.append(_finish(core))
	for i in 3:
		var axes := Basis(Z, TAU*i/3) * Basis(X, 0.42)
		_ring(Vector3.ZERO, 47,3,3, PLASMA, 0,2.9,axes)
		_ring(Vector3.ZERO, 42,1.3,2, LIGHT, 0.5,3.7,axes)
	_ring(Vector3.ZERO, 37,6,3, PLASMA)
	_orb(34, VOID)
	_cages.append(_finish(core))

func _orb(radius: float, id: int) -> void:
	_paint(id)
	var last := PackedVector3Array()
	for j in 15:
		var row := PackedVector3Array()
		var lat := (j/14.0 - 0.5) * (PI-0.004)
		for i in 28:
			var a := TAU*i/28
			row.append(Vector3(cos(a)*cos(lat),sin(a)*cos(lat),sin(lat))*radius)
		if j > 0:
			_join(last,row)
		last = row

func _snow(p: Vector3, axes: Basis, radius: float) -> void:
	for i in 6:
		var turn := axes * Basis(Z, i*PI/3)
		_tile(p+turn.y*radius*0.5, 2,radius, BONE, turn)
		for s in SIDES:
			var twig := turn * Basis(Z,s*0.85)
			_tile(p+turn.y*radius*0.53+twig.y*radius*0.17, 1.8,radius*0.34, BONE, twig)

func _rime() -> void:
	# Twin Dewars, a bank of exposed cold plates and a rotating crown of ice.
	_shell(Vector3(0,-1,121), Vector3(105,77,221), INDIGO, 18)
	_shell(Vector3(0,4,192), Vector3(112,88,84), BONE, 18)
	_shell(Vector3(0,6,234), Vector3(96,73,15), CARBON, 16)
	_disc(Vector3(-13,7,243),Z,29,7, ALLOY, 12)
	_disc(Vector3(-13,7,247),Z,25,4, INDIGO, 12)
	_ring(Vector3(-13,7,250),22,2,1, LIGHT)
	_snow(Vector3(-13,7,250.8), Basis.IDENTITY,17)
	for i in 5:
		_tile(Vector3(27,24-9*i,242.2), 14,5, LIGHT if i != 4 else ALLOY)
	_tile(Vector3(0,48.5,195), 67,36, INDIGO, TOP_FACE)
	_stamp(Vector3(0,49,195), "R-05", 3.5, BONE, TOP_FACE)
	_span(Vector3(0,1,100), Vector3(0,-10,-219), 71,68, CARBON, 12, 1.35)
	for s in SIDES:
		var p := Vector3(61*s,-13,52+s*22)
		_shell(p-Y*20, Vector3(76,64,78), BONE, 14)
		_disc(p+Y*32,Y,32,101, ICE, 16)
		for h in [-10, 1, 66, 79]:
			_disc(p+Y*h,Y,37,10, INDIGO if h == 1 or h == 66 else ALLOY)
		for i in 6:
			var a := i*TAU/6
			_disc(p+Y*32+Vector3(cos(a),0,sin(a))*32, Y,3,63, CARBON, 6)
		_disc(p+Y*87,Y,31,10, BONE, 12)
		_disc(p+Y*94,Y,20,7, RUBBER, 10)
		_disc(p+Y*99,Y,13,5, LIGHT, 10)
		var pipe := p + Vector3(0,61,-66)
		_rod(p+Y*51,pipe,9, ALLOY)
		_rod(pipe,Vector3(39*s,20,-110),9, ALLOY)
		_disc(pipe,Y,13,21, INDIGO, 8)
		_span(Vector3(47*s,-10,-91), Vector3(51*s,-10,-194), 21,64, BONE, 6)
		_span(Vector3(45*s,23,-95), Vector3(50*s,23,-187), 12,3, INDIGO, 1)
		_bolt(Vector3(48*s,25,-114), Y)
	for i in 11:
		_shell(Vector3(0,27,-58-i*12), Vector3(73,24,6), ASH, 2)
		_shell(Vector3(0,30,-64-i*12), Vector3(65,6,5), LIGHT, 1)
	_disc(Vector3(0,7,-208),Z,61,29, INDIGO, 12)
	_disc(Vector3(0,7,-224),Z,58,9, BONE, 12)
	_finish()
	_ring(Vector3.ZERO, 59,12,23, CARBON)
	_ring(Z*12, 56,5,2, LIGHT)
	for i in 6:
		var r := Vector3(cos(i*PI/3),sin(i*PI/3),0)
		_rod(r*49, r*79-Z*30, 14, ICE, 5, 0.06)
		_rod(r*50-Z*9, r*23-Z*48, 13, BONE, 6, 0.16)
		_rod(r*47-Z*12, r*20-Z*49, 7, LIGHT, 5, 0.16)
	_rod(Z*21, -Z*50, 25, PLASMA, 6, 0.06)
	_crystal = _finish(Vector3(0,8,-238))

func _medlink() -> void:
	# A cantilevered vital-sign monitor and two floating tissue-seal pads.
	_shell(Vector3(0,-4,123), Vector3(96,68,224), GREEN, 15)
	_shell(Vector3(0,-2,211), Vector3(104,71,58), BONE, 14)
	_shell(Vector3(0,-2,241), Vector3(77,46,7), GREEN, 8)
	_stamp(Vector3(0,0,245), "M-06", 3.2, BONE)
	for s in SIDES:
		_bolt(Vector3(s*31,0,245),Z,3)
		_disc(Vector3(49*s,8,63), Z,28,141, CARBON, 12)
		_disc(Vector3(49*s,8,51), Z,30,94, BONE, 12)
		_disc(Vector3(49*s,8,37), Z,31,42, GREEN, 12)
		_disc(Vector3(49*s,8,126), Z,29,9, LIGHT, 12)
		var a := Vector3(52*s,8,-9)
		var b := Vector3(70*s,31,-58)
		var c := Vector3(55*s,29,-113)
		_rod(a,b,8, RUBBER)
		_rod(b,c,8, RUBBER)
		_rod(c,Vector3(35*s,6,-149),8, RUBBER)
		_disc(b,(c-a).normalized(),10,13, AMBER, 8)
	_shell(Vector3(0,0,-79), Vector3(90,64,156), BONE, 13)
	_shell(Vector3(0,2,-149), Vector3(121,73,44), GREEN, 13)
	_tile(Vector3(0,32.5,-76), 60,69, GREEN, TOP_FACE)
	_tile(Vector3(0,33,-76), 41,14, BONE, TOP_FACE)
	_tile(Vector3(0,33.2,-76), 14,41, BONE, TOP_FACE)
	_rod(Vector3(0,-2,-170), Vector3(0,-2,-234), 17, PLASMA, 8, 0.31)
	var panel := Basis(Y,-0.46) * Basis(X,-0.41)
	var p := Vector3(-32,48,152)
	_span(Vector3(0,8,135), p, 45,47, ALLOY, 7)
	_shell(p, Vector3(149,93,32), BONE, 11, panel)
	_shell(p+panel.z*15, Vector3(140,85,10), CARBON, 8, panel)
	_tile(p+panel.z*20.5, 122,67, DISPLAY, panel)
	for s in SIDES:
		_bolt(p+panel*Vector3(s*64,34,20), panel.z,2.5)
		_bolt(p+panel*Vector3(s*64,-34,20), panel.z,2.5)
	_finish()
	for s in SIDES:
		_span(Z*40, -Z*34, 33,66, CARBON, 8, 0.79)
		_span(Vector3(s*5,0,26), Vector3(s*5,0,-43), 31,61, BONE, 7, 0.68)
		_span(Vector3(-s*15,0,25), Vector3(-s*13,0,-42), 9,54, LIGHT, 3, 0.73)
		_disc(Vector3(0,31,14),Y,12,8, GREEN, 8)
		_bolt(Vector3(0,36,14),Y,6)
		_pads.append(_finish(Vector3(s*44,0,-197)))

func _shardstorm() -> void:
	# An obsidian geode split along a gold seam. Rotating shards float above
	# the transverse vent, with smaller facets still embedded in the shell.
	var diamond := Basis(Z, PI*0.25)
	_span(Vector3(0,-6,235), Vector3(0,-3,-144), 101,68, RUBBER, 16, 1.28)
	_solid(Vector3(0,12,170),Vector3(88,88,137), CARBON, 9,diamond,0.8,0)
	_shell(Vector3(0,12,237), Vector3(69,69,18), BRASS, 7,diamond)
	_shell(Vector3(0,12,246), Vector3(56,56,8), INK, 4,diamond)
	_tile(Vector3(0,12,250.5), 44,44, AMBER, diamond)
	_tile(Vector3(0,12,251), 39,39, CARBON, diamond)
	_stamp(Vector3(0,12,251.6), "S-07", 2.5, BONE)
	for s in SIDES:
		_span(Vector3(38*s,4,211), Vector3(81*s,3,-57), 33,69, BRASS, 9, 1.45)
		_span(Vector3(43*s,23,202), Vector3(69*s,34,15), 29,39, BONE, 7, 1.3)
		_span(Vector3(42*s,42,180), Vector3(64*s,55,23), 11,7, AMBER, 2)
		_span(Vector3(51*s,0,30), Vector3(132*s,1,-139), 64,88, CARBON, 17, 0.96)
		_span(Vector3(124*s,-4,-118),Vector3(94*s,-12,-238), 61,77, BRASS, 14, 0.56)
		_span(Vector3(130*s,26,-126),Vector3(98*s,10,-242), 33,26, INK, 5, 0.53)
		for i in 5:
			var p := Vector3(s*(69+i*13),42,-18-i*26)
			_rod(p-Y*9,p+Vector3(s*(26+i*3),28-i*3,-12),15, SHARD, 5,0.08)
			_bolt(p-X*s*15,Y,5)
		for i in 7:
			_span(Vector3(s*(23+i*4),30,154-i*22),Vector3(s*(41+i*4),45,148-i*22), 8,17,CARBON,2)
	_shell(Vector3(0,-15,-120), Vector3(194,40,176), INK, 13)
	_shell(Vector3(0,5,-148), Vector3(183,11,113), PLASMA, 5)
	for i in range(-4,5):
		_span(Vector3(i*19,16,-79), Vector3(i*22,6,-229), 10,19, ALLOY, 3, 0.55)
	_span(Vector3(0,16,-185), Vector3(0,14,-240), 39,37, SHARD, 8, 0.21)
	_finish()
	for i in 7:
		var size := 1.0 - absf(i-3)*0.12
		var length := (53 + (i%2)*9) * size
		_rod(-Y*27,Y*8,1.4, SHARD, 5,11*size)
		_rod(Y*8,Y*length,15.4*size, SHARD, 5,0.055)
		_rod(Y*7+X*9*size,Y*length,3, PLASMA, 5,0.16)
		_shards.append(_finish(Vector3((i-3)*25,20,-165+absf(i-3)*15)))

func _tripline() -> void:
	# A survey instrument with a sparse wire silhouette. The two scan bows
	# pivot on the line through the whisker tips, never detaching at the ends.
	_span(Vector3(0,0,231),Vector3(0,-9,-135), 76,49, CARBON, 10,0.59)
	_shell(Vector3(0,8,174),Vector3(86,59,118), BONE, 12)
	_shell(Vector3(0,5,232),Vector3(80,55,17), LIME, 9)
	_tile(Vector3(0,9,241), 60,26, CARBON)
	_stamp(Vector3(0,10,241.6),"T-08", 3, BONE)
	_warning(Vector3(0,-11,241), Basis.IDENTITY,6)
	var dial := Vector3(-24,38,125)
	var axes := Basis(Y,-0.35) * Basis(X,-0.94)
	_disc(dial,axes.z,56,23, RUBBER,24)
	_disc(dial+axes.z*13,axes.z,52,8, ALLOY,24)
	_disc(dial+axes.z*17,axes.z,46,3, INK,24)
	_ring(dial+axes.z*20,42,2,1, LIGHT,0,TAU,axes)
	for i in 24:
		var face := axes * Basis(Z, i*TAU/24)
		_tile(dial+face.z*19+face.y*35,2,10 if i%3==0 else 4, ASH, face)
	for i in 3:
		_ring(dial+axes.z*20,10+i*8,1.4,1, SCAN,0,TAU,axes)
	_tile(dial+axes*Vector3(0,12,21),2,37,LIGHT,axes)
	for s in SIDES:
		_span(Vector3(26*s,2,120),Vector3(40*s,12,-63), 25,37, LIME, 6,0.74)
		_span(Vector3(40*s,11,-45),Vector3(112*s,0,-152), 26,43, BONE, 7,0.54)
		_span(Vector3(43*s,33,-56),Vector3(110*s,12,-147), 12,4, CARBON, 1,0.5)
		var tip := Vector3(137*s,12,-266)
		var joint := Vector3(110*s,0,-148)
		_disc(joint,Y,17,34, CARBON,10)
		_bolt(joint+Y*18,Y,10)
		_rod(joint,tip,7, ALLOY,8,0.33)
		_rod(joint+Y*8,tip+Y*3,2, LIGHT,6)
		_disc(tip,X,8,16, LIME,8)
		_disc(tip-X*8*s,X,6,5, PLASMA,8)
		for i in 3:
			var root := Vector3((43+19*i)*s,10,-64-27*i)
			var end := root + Vector3((94-12*i)*s,24+i*6,-18-12*i)
			_rod(root,end,4, CARBON,6,0.42)
			_rod(end,end+(end-root).normalized()*16,2.8, LIGHT,6,0.51)
		for i in 6:
			_shell(Vector3((38+i*2)*s,11,99-i*20),Vector3(13,31,6), RUBBER,2)
	_finish()
	for s in SIDES:
		# Circular segments share the same chord, one above and one below it.
		var radius := 186.0
		var angle := asin(137.0/radius)
		var center := -Y*s*radius*cos(angle)
		var start := s*PI*0.5-angle
		_ring(center,radius+1.6,3.2,3.2, SCAN,start,2*angle)
		for i in 11:
			var a := start+(i+1)*angle/6.0
			var r := Vector3(cos(a),sin(a),0)
			_disc(center+r*radius,r,1.45,13 if i%5==0 else 7,LIGHT,5)
		_sweeps.append(_finish(PORTS[7]))

func _comet() -> void:
	# Blocky orbital tug proportions. Long exposed plasma drums are suspended
	# in polygonal, ceramic-lined yokes either side of the heat spine.
	_span(Vector3(0,-6,237),Vector3(0,-6,-286), 92,87, CARBON, 11, 0.89)
	_shell(Vector3(0,3,166),Vector3(132,87,120), ORANGE, 13)
	_shell(Vector3(0,0,229),Vector3(122,79,24), RUBBER, 11)
	_shell(Vector3(0,4,242),Vector3(102,58,8), ALLOY, 7)
	_tile(Vector3(0,7,246.5),86,34, INK)
	_stamp(Vector3(-10,9,247),"C-09",3.5,BONE)
	_warning(Vector3(-7,-18,246.5),Basis.IDENTITY,8)
	for i in 3:
		_tile(Vector3(29,17-10*i,247),16,5, PLASMA)
	_shell(Vector3(0,40,-44),Vector3(74,25,291), RUBBER, 5)
	for i in 12:
		_shell(Vector3(0,53,85-i*23),Vector3(68,8,10), ALLOY, 2, Basis(X,-0.28))
		_shell(Vector3(0,53,74-i*23),Vector3(58,4,7), PLASMA, 1)
	for s in SIDES:
		var axle := X*s*72
		_shell(axle+Z*103,Vector3(88,107,87), CARBON, 14)
		_shell(axle+Z*110,Vector3(92,110,55), ORANGE, 14)
		_shell(axle-Z*209,Vector3(95,109,107), ORANGE, 15)
		_shell(axle-Z*189,Vector3(98,112,18), ALLOY, 13)
		_shell(axle-Z*239,Vector3(98,112,18), RUBBER, 13)
		_disc(axle-Z*49,Z,43,251, PLASMA, 20)
		_disc(axle+Z*152,Z,41,20, ALLOY, 12)
		_disc(axle+Z*164,Z,37,9, INK, 12)
		_disc(axle+Z*169,Z,17,8, PLASMA, 12)
		_disc(axle-Z*258,Z,42,36, CARBON, 12)
		_disc(axle-Z*276,Z,39,9, LIGHT, 12)
		_disc(axle-Z*286,Z,36,17, ALLOY, 12)
		for z in [95,126,-208]:
			_bolt(axle+Vector3(s*16,55,z),Y,6)
		_warning(axle+Vector3(0,56,111),TOP_FACE,6)
		_stamp(axle+Vector3(s*46.5,0,108),"09",4, INK, LEFT_FACE if s<0 else Basis(Y,PI/2))
		for i in 4:
			_disc(axle-Z*(i*62-43),Z,49,9, RUBBER,16)
	_shell(Vector3(0,0,-250),Vector3(105,103,74), CARBON, 18)
	_shell(Vector3(0,0,-288),Vector3(86,86,22), PLASMA, 17)
	_finish()
	for s in SIDES:
		for i in 6:
			var turn := Basis(Z, TAU*i/6)
			_shell(turn.y*44,Vector3(25,6,215),CARBON,2,turn)
			_shell(turn.y*47,Vector3(14,3,181),BRASS,1,turn)
			_ring(Z*220,34,10,5, ORANGE, i*TAU/6,0.83)
			_ring(Z*223,32,4,3, LIGHT, i*TAU/6,0.63)
		_drives.append(_finish(Vector3(72*s,0,-49)))

func _aphelion() -> void:
	# A suit umbilical splits around the telemetry deck into two white fins.
	# Opposed gyroscopes roll in depth around a sun, clear of the deck.
	_shell(Vector3(0,-8,89),Vector3(137,85,292), BONE, 19)
	_shell(Vector3(0,4,217),Vector3(146,96,61), CARBON, 21)
	_shell(Vector3(0,8,247),Vector3(134,82,16), BONE, 18)
	_tile(Vector3(0,9,255.5), 107,49, INK)
	_stamp(Vector3(8,13,256),"A-10",3.7,BONE)
	for i in 11:
		_tile(Vector3(-42+i*8.5,-6,256),6,4,LIGHT if i<9 else ASH)
	for s in SIDES:
		_bolt(Vector3(52*s,34,255),Z,4)
		var root := Vector3(50*s,-16,222)
		var link := Vector3(91*s,-6,136)
		var node := Vector3(82*s,31,28)
		_rod(root,link,19, RUBBER)
		_rod(link,node,18, ALLOY)
		_rod(link+Y*13,node+Y*14,7, LIGHT)
		_disc(link,(node-root).normalized(),23,22, CARBON,10)
		_disc(link,(node-root).normalized(),24,6, AMBER,10)
		_span(Vector3(56*s,-5,67),Vector3(107*s,1,-97), 74,104, BONE,16,0.87)
		_span(Vector3(107*s,1,-87),Vector3(109*s-9,-19,-257),65,93,BONE,16,0.47)
		_span(Vector3(81*s,46,8),Vector3(111*s,47,-107), 33,11, CARBON, 4)
		_span(Vector3(108*s,48,-89),Vector3(109*s-9,3,-257),29,12, CARBON, 4,0.48)
		_span(Vector3(81*s,53,8),Vector3(111*s,53,-107), 12,5, LIGHT, 1)
		_span(Vector3(108*s,55,-89),Vector3(109*s-9,6,-257),12,5,LIGHT,1,0.48)
		for i in 7:
			_shell(Vector3((103+i*2.6)*s,16,11-i*14), Vector3(29,47,7), ALLOY, 2, Basis(Y,-s*0.31))
		_disc(Vector3(102*s-9,-3,-215), X,31,40, CARBON, 12)
		_disc(Vector3(102*s-9,-3,-215), X,25,45, LIGHT, 12)
		_bolt(Vector3(126*s-9,-3,-215), X*s, 16)
	_shell(Vector3(0,-9,-67), Vector3(123,55,122), CARBON, 11)
	for i in 6:
		_shell(Vector3(0,21,-17-i*17), Vector3(99-i*8,9,8), BONE, 2)
		_shell(Vector3(0,22,-25-i*17), Vector3(81-i*8,5,4), LIGHT, 1)
	var panel := Basis(Y,-0.39)*Basis(X,-0.49)
	var p := Vector3(-3,55,130)
	_shell(p,Vector3(167,87,34),CARBON,12,panel)
	_shell(p+panel.z*17, Vector3(158,80,9),BONE,9,panel)
	_tile(p+panel.z*22,139,64,TARGET,panel)
	for s in SIDES:
		_bolt(p+panel*Vector3(s*74,0,22),panel.z,3)
	_finish()
	var heart := Vector3(-9,10,-217)
	for i in 2:
		var radius := 81.0-17*i
		_ring(Vector3.ZERO,radius,9,10, BONE)
		_ring(Vector3.ZERO,radius-9,4,9, LIGHT)
		for j in 6:
			var a := TAU*j/6
			_ring(Vector3.ZERO,radius+2,13,14, CARBON, a,0.33)
			_ring(Vector3.ZERO,radius+3,6,16, AMBER if j%3==0 else ALLOY, a+0.12,0.09)
		_orbits.append(_finish(heart))
	_orb(28, SUN)
	for i in 8:
		var axes := Basis(Z,i*TAU/8)*Basis(X,i*1.12)
		_ring(axes.y*26,10+i%4,1.8,2, PLASMA, -0.2,PI+0.4,axes)
	_orbits.append(_finish(heart))
