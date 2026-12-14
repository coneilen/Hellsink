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
const PORTS := [Vector3(0, 12, -306), Vector3(0, 10, -301), Vector3(0, 28, -279),
	Vector3(0, 0, -267), Vector3(0, 8, -288), Vector3(0, -2, -234),
	Vector3(0, 22, -263), Vector3(0, 12, -266), Vector3(12, 8, -299), Vector3(-9, 10, -302)]

# Palette indices also identify specialty finishes in the shader.
enum { BONE, ASH, CARBON, RUBBER, ALLOY, BRASS, AMBER, INK, LIGHT, PLASMA,
	ARC, VOID, ICE, DISPLAY, ORANGE, INDIGO, GREEN, OXBLOOD, FURNACE, SCAN, SUN, TARGET, LIME,
	STROBE, SULFUR, CORONA, METER, STERLING, WELL, PHASE }
const PALETTE := [Color("e5e3d6"), Color("98a4aa"), Color("333e49"), Color("171e26"),
	Color("76818a"), Color("be7245"), Color("ffae23"), Color("11161a"), Color.WHITE,
	Color.WHITE, Color.WHITE, Color.BLACK, Color("bceaff"), Color.WHITE, Color("e45318"),
	Color("34578a"), Color("138867"), Color("802839"), Color("ffb425"), Color.WHITE,
	Color.WHITE, Color.WHITE, Color("93be25"), Color.WHITE, Color("ffc213"), Color.WHITE, Color.WHITE,
	Color("6494c3"), Color.WHITE, Color.WHITE]
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const SIDES: Array[float] = [-1.0, 1.0]
const LEFT_FACE := Basis(Vector3.UP, -PI * 0.5)
const TOP_FACE := Basis(Vector3.RIGHT, -PI * 0.5)
const JAW_FACE := Basis(Vector3.UP,-0.51) * Basis(Vector3.RIGHT,-0.54)
const POD_FACE := Basis(Vector3.UP,-0.37) * Basis(Vector3.RIGHT,-0.24)
const POD_WELL := Vector3(-12,32,184)

var _material := ShaderMaterial.new()
var _devices: Array[Node3D] = []
var _selected := 0
var _stored := 0.0
var _alternate := 1.0
var _wheel: MeshInstance3D
var _turbines: Array[MeshInstance3D] = []
var _vents: Array[MeshInstance3D] = []
var _ion_echo: MeshInstance3D
var _prism_sled: MeshInstance3D
var _prism_echo: MeshInstance3D
var _spark: MeshInstance3D
var _seed: MeshInstance3D
var _cages: Array[MeshInstance3D] = []
var _satellites: Array[MeshInstance3D] = []
var _crystal: MeshInstance3D
var _frost: Array[MeshInstance3D] = []
var _caps: Array[MeshInstance3D] = []
var _pads: Array[MeshInstance3D] = []
var _shield: MeshInstance3D
var _jaws: Array[MeshInstance3D] = []
var _vanes: Array[MeshInstance3D] = []
var _sweeps: Array[MeshInstance3D] = []
var _reel: MeshInstance3D
var _brackets: Array[MeshInstance3D] = []
var _mantle: MeshInstance3D
var _eclipse: MeshInstance3D
var _ember: MeshInstance3D
var _orbits: Array[MeshInstance3D] = []
var _sight: MeshInstance3D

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
	var initial_slot := _selected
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
		# Place orbiters and articulated groups before the first rendered frame.
		_selected = i
		pose(0.0,0.0,1.0)
	_mount = null
	select(initial_slot)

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

## Optional resource and secondary-readiness input. Both are normalized.
func state(stored: float, alternate: float) -> void:
	_stored = clampf(stored,0.0,1.0)
	_alternate = clampf(alternate,0.0,1.0)
	_material.set_shader_parameter(&"stored",_stored)
	_material.set_shader_parameter(&"alternate",_alternate)

func pose(t: float, flare: float, charge: float) -> void:
	if _devices.is_empty():
		return
	_material.set_shader_parameter(&"clock", t)
	_material.set_shader_parameter(&"flare", flare)
	_material.set_shader_parameter(&"charge", charge)
	var lift := 0.45 * charge + flare
	var secondary := 1.0 - _alternate
	var cycle := 1.0 - charge
	match _selected:
		0:
			var vent := maxf(secondary, maxf(flare,cycle))
			_wheel.rotation.z = t * 2.7 + charge * TAU
			_wheel.position.z = -0.208 + 0.081*vent
			for i in 2:
				_turbines[i].rotation.z = SIDES[i]*(t*5.6 + charge*PI + secondary*TAU)
				_vents[i].rotation.z = -SIDES[i]*0.83*vent
			_ion_echo.visible = secondary > 0.025
			_ion_echo.position.z = -0.296 + 0.185*secondary
			_ion_echo.scale = Vector3.ONE * (0.5 + secondary*0.65)
		1:
			# A hard draw, a brief catch, then a quicker snap home. The bridge
			# alone moves; the common grip stays registered to the palm.
			var slide := smoothstep(0.25,0.46,charge) - smoothstep(0.55,0.75,charge)
			_prism_sled.position = Vector3(0,0.009*slide,-0.074 + 0.139*slide)
			_prism_sled.rotation.x = -0.085 * sin(PI*slide)
			_prism_echo.visible = flare > 0.035
			_prism_echo.scale = Vector3(1.0, 0.48 + flare*0.66, 0.2 + flare*0.8)
		2:
			_spark.rotation = Vector3(t * 2.0, t * 1.3 + lift, t * 0.6)
			_spark.scale = Vector3.ONE * (1.0 + 0.24 * charge + 0.48 * flare)
			_seed.rotation = Vector3(t*3.1,t*2.8,charge*TAU)
			_seed.position = PORTS[2]*0.001 + Vector3(0.066*cos(t*4.5),0.033*sin(t*4.5),0.054*sin(t*4.5))
			_seed.scale = Vector3.ONE * (0.33 + 0.62*maxf(secondary,_stored) + 0.33*flare)
		3:
			_cages[0].rotation = Vector3(0.17, -0.26, t * 0.48 + lift)
			_cages[1].rotation = Vector3(-0.34, 0.24, -t * 0.87 - lift * 1.5)
			_cages[2].rotation = Vector3(0.0, 0.0, t * 1.6 + lift * 2.0)
			var breath := _stored * (0.5 + 0.5*sin(t*4.8))
			_cages[2].scale = Vector3.ONE * (1.0 + 0.23*breath - 0.29*cycle)
			for i in 3:
				var a := t*1.25 + TAU*i/3 + secondary*1.8
				var orbit := Vector3(cos(a)*0.133,sin(a)*0.069,0.057+sin(a)*0.053)
				_satellites[i].position = PORTS[3]*0.001 + orbit*(0.97 + 0.11*breath + 0.12*flare)
				_satellites[i].rotation.z = a
				_satellites[i].scale = Vector3.ONE * (1.12 if _stored*3.0 > i+0.5 else 0.78)
		4:
			var freeze := maxf(flare,cycle*cycle)
			_crystal.rotation.z = -t * 0.38 - freeze * 1.6
			for i in 6:
				var radial := Basis(Z,TAU*i/6 - t*0.38)
				_frost[i].position = _crystal.position + radial.y*(0.047 + 0.021*freeze)
				_frost[i].basis = radial * Basis(X,0.43 - freeze*0.93)
			for i in 2:
				_caps[i].position.y = 0.072 + 0.019*freeze + 0.002*sin(t*4.0+i*PI)
		5:
			var spread := maxf(secondary,maxf(flare,cycle))
			for i in 2:
				_pads[i].rotation = Vector3(0.18+0.33*spread,-SIDES[i]*(0.21+0.69*spread),SIDES[i]*0.13*sin(t*3.0))
			_shield.visible = secondary > 0.03
			_shield.scale = Vector3.ONE * (0.66+0.34*secondary)
		6:
			var bloom := 1.0 - smoothstep(0.13,0.86,charge)
			var spin := smoothstep(0.0,0.92,charge)
			for i in 2:
				var side: float = SIDES[i]
				# Integral turns at both ends keep the charge reset seamless.
				_jaws[i].basis = JAW_FACE * Basis(Z,side * (t*(3.4+i*1.9) + TAU*spin*(1+i)))
				_vanes[i].rotation = Vector3(0.08*bloom,-side*(0.24*bloom+0.08*flare),side*0.10*bloom)
				_vanes[i].position.y = 0.012 + 0.009*bloom
		7:
			var shuttle := sin(t*2.9 + TAU*charge)
			_reel.position.x = -0.065 + 0.032*shuttle
			_reel.rotation.y = t*4.2 + TAU*charge + _stored*PI
			for i in 2:
				_sweeps[i].rotation.x = (1-i*2) * (0.32*sin(t*2.2) + lift*0.4)
				_brackets[i].position.x = SIDES[i]*(0.092 + 0.038*shuttle + 0.017*flare)
		8:
			var fill := smoothstep(0.12,0.95,charge)
			var thrum := sin(t*8.5) * (0.25 + 0.75*fill)
			_mantle.position.z = -0.163 + 0.074*(1.0-fill) + 0.012*flare
			_mantle.rotation.z = (1.0-fill)*1.05 + thrum*0.019
			_eclipse.basis = POD_FACE * Basis(Z, -t*0.38 - TAU*fill)
			_ember.position = (POD_WELL + POD_FACE.z*(7.0 + 19.0*fill))*0.001
			_ember.scale = Vector3.ONE * (0.28 + 0.64*fill + 0.05*thrum + 0.22*flare)
		9:
			_orbits[0].basis = Basis(Z, t*0.53 + cycle*PI) * Basis(Y, 0.7+0.32*sin(t*1.7)+0.67*cycle)
			_orbits[1].basis = Basis(Z, -t*0.91-secondary*TAU) * Basis(X, 0.78+lift*0.57)
			_orbits[2].rotation = Vector3(t*0.4, t*0.8, t*0.57)
			_orbits[2].scale = Vector3.ONE * (1.0 + 0.08*sin(t*4.4) + 0.38*lift)
			_sight.position.y = 0.041 + 0.017*secondary - 0.012*flare
			_sight.rotation.x = -0.1*secondary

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
	# Long, open twin rails. The two exposed helical light guides run in
	# opposite directions under banks of independent-looking vent leaves.
	_span(Vector3(0,-6,246), Vector3(0,2,-104), 83,68, CARBON, 15, 0.69)
	_span(Vector3(0,18,239), Vector3(0,22,87), 86,48, BONE, 12, 0.87)
	_shell(Vector3(0,14,241), Vector3(73,45,13), RUBBER, 10)
	_shell(Vector3(0,14,248), Vector3(63,36,4), ALLOY, 6)
	_tile(Vector3(0,14,250.3), 48,27, INK)
	_stamp(Vector3(0,17,250.7), "V-01", 2.35, BONE)
	_tile(Vector3(0,6,251),40,4,METER)
	for s in SIDES:
		_bolt(Vector3(s*27,15,250), Z, 2.8)
		_span(Vector3(s*35,3,223), Vector3(s*35,6,80), 23,36, BONE, 7)
		for z in [88,-86]:
			_disc(Vector3(s*39,13,z),Z,26,18,ALLOY,10)
			_disc(Vector3(s*39,13,z+4),Z,27,4,AMBER,10)
		_span(Vector3(s*41,10,-90), Vector3(s*47,12,-291), 21,43, STERLING, 6, 0.85)
		_span(Vector3(s*42,29,-96), Vector3(s*48,30,-300), 15,9, BONE, 3, 0.64)
		_span(Vector3(s*31,12,-94), Vector3(s*38,12,-299), 7,19, LIGHT, 2, 0.55)
		_shell(Vector3(s*45,12,-288),Vector3(27,54,31),CARBON,8)
		_shell(Vector3(s*45,12,-297),Vector3(28,55,5),LIGHT,3)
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
	for s in SIDES:
		_disc(Vector3.ZERO,Z,18,163,PLASMA)
		for i in 12:
			for a in [0.0,PI]:
				_ring(Z*(i*13-72),22,5,14,CARBON,a+i*s*0.28,1.89)
		_turbines.append(_finish(Vector3(s*39,13,0)))
		_rod(-Z*87,Z*87,5,CARBON,8)
		for i in 7:
			var base := Z*(i*21-64)
			_span(base,base+Vector3(-s*13,26,8),12,11,BONE,2,0.78)
			_shell(base+Vector3(-s*13,26,8),Vector3(12,4,10),ALLOY,1)
		_vents.append(_finish(Vector3(s*59,13,0)))
	_ring(Vector3.ZERO,44,3,7,PHASE)
	_ring(Z*15,38,2,4,PHASE)
	_ion_echo = _finish(Vector3(0,12,-300))
	_ion_echo.hide()

func _prism() -> void:
	# Two independent light guides all the way to the twin amber telltales.
	# Keep a deep valley between the lobes even at the near end of the body.
	_shell(Vector3(0,-11,168),Vector3(122,41,145),RUBBER,10)
	_shell(Vector3(0,2,208),Vector3(61,45,76),ALLOY,9)
	_shell(Vector3(0,1,244),Vector3(55,36,14),BONE,6)
	_stamp(Vector3(0,4,251.5),"P-02",2.7,INK)
	_tile(Vector3(0,-8,251.6),35,4,INK)
	_tile(Vector3(0,-8,252),31,2.5,STROBE)
	for s in SIDES:
		var p := Vector3(s*47,10,0)
		_disc(p-Z*49,Z,34,452,CARBON,16)
		_shell(p+Z*180,Vector3(74,68,115),ORANGE,17)
		_shell(p+Z*148,Vector3(77,71,14),RUBBER,18)
		_disc(p+Z*235,Z,34,17,RUBBER,16)
		_disc(p+Z*244,Z,28,7,ALLOY,16)
		_disc(p+Z*248,Z,23,4,INK,16)
		_ring(p+Z*251,18,4,2,STROBE)
		_tile(p+Z*251,18,6,STROBE)
		for i in 3:
			_shell(p+Vector3(36*s,0,167+i*19),Vector3(5,37,10),CARBON,2,Basis(X,-0.32))
		_warning(p+Vector3(0,34.6,195),TOP_FACE,4)
		# Continuous bright lines make the two parallel contours legible in shadow.
		_shell(p+Vector3(0,32,-58),Vector3(20,8,389),INK,3)
		_shell(p+Vector3(0,36,-58),Vector3(8,3,383),STROBE,1)
		_shell(p+Vector3(s*32,0,-64),Vector3(7,24,359),ALLOY,3)
		_shell(p+Vector3(s*36,0,-64),Vector3(2,7,350),INK,1)
		_disc(p-Z*214,Z,37,78,BONE,16)
		_disc(p-Z*180,Z,38,12,ALLOY,16)
		for i in 4:
			_disc(p-Z*(191+i*15),Z,37.8,6,RUBBER,16)
		_disc(p-Z*261,Z,39,25,RUBBER,16)
		_disc(p-Z*275,Z,38,8,STROBE,16)
		_disc(p-Z*287,Z,40,17,ORANGE,16)
		_ring(p-Z*296,38,10,8,ALLOY)
	_finish()
	# Overhanging pressure-white bridge with deep, contrasting transverse ribs.
	_shell(Vector3(0,29,0),Vector3(175,26,100),RUBBER,7)
	_shell(Vector3(0,42,0),Vector3(168,21,91),BONE,6)
	_shell(Vector3(0,53,0),Vector3(74,6,84),ORANGE,2)
	for i in 5:
		_shell(Vector3(0,56,-33+i*16),Vector3(63,6,7),RUBBER,2)
	for s in SIDES:
		_shell(Vector3(84*s,10,0),Vector3(23,74,103),BONE,8)
		_shell(Vector3(96*s,10,0),Vector3(5,50,89),RUBBER,2)
		for i in 5:
			_shell(Vector3(99*s,10,-32+i*16),Vector3(7,47,9),ORANGE,2,Basis(X,0.22))
		_tile(Vector3(58*s,53,0),10,70,INK,TOP_FACE)
		_tile(Vector3(58*s,53.4,0),5,64,STROBE,TOP_FACE)
		_bolt(Vector3(84*s,24,52),Z,5)
	_prism_sled = _finish(Vector3(0,0,-74))
	for s in SIDES:
		var center := X*s*47
		_ring(center,50,5,6,STROBE)
		for i in 6:
			var a := i*TAU/6
			var ray := Vector3(cos(a),sin(a),0)
			_rod(center+ray*32,center+ray*62-Z*32,6,STROBE,5,0.05)
	_prism_echo = _finish(PORTS[1])
	_prism_echo.hide()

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
		_rod(last,p,2.25, ARC, 5)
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
		var knuckle := Vector3(106*s,53,-209)
		var tip := Vector3(82*s,72,-277)
		var spur := Vector3(153*s,30,-231)
		_span(Vector3(26*s,0,12), elbow, 41,58, BONE, 9, 0.86)
		_span(root+Y*29, elbow+Y*24, 15,6, AMBER, 1)
		_disc(elbow,Y,27,58, CARBON, 10)
		_bolt(elbow+Y*30,Y,14)
		_coil(elbow, knuckle, 23, 7)
		_rod(knuckle, tip, 18, BONE, 8, 0.42)
		for i in 4:
			_disc(knuckle.lerp(tip,0.22+i*0.15),(tip-knuckle).normalized(),19-i*2,6,INDIGO,10)
		_disc(knuckle,(tip-knuckle).normalized(),21,14, BRASS, 8)
		_rod(tip,tip+(tip-knuckle).normalized()*15,7, PLASMA, 8, 0.15)
		_rod(elbow,spur,12, ALLOY, 8, 0.38)
		_rod(spur,spur+(spur-elbow).normalized()*17,6, LIGHT, 8, 0.2)
		_filament(spur,tip,s)
		_filament(tip,PORTS[2],s*4.0)
		var side := Vector3(63*s,26,122)
		_coil(side, Vector3(60*s,18,17), 21, 8)
		_rod(side,Vector3(32*s,14,199),14, CARBON)
		_rod(Vector3(60*s,18,17),root,12, BRASS)
		var terminal := Vector3(s*63,68,121)
		_disc(side+Y*16,Y,18,39,INDIGO,8)
		_disc(terminal,Y,15,18,BRASS,10)
		_disc(terminal+Y*9,Y,10,6,LIGHT,10)
		_filament(terminal+Y*12,Vector3(0,49,31),s*10.0)
		_shell(Vector3(s*25,46,126), Vector3(16,9,37), CARBON, 2)
		_bolt(Vector3(s*25,51,126),Y)
	_filament(Vector3(-82,72,-277),Vector3(82,72,-277),2.4)
	_finish()
	for i in 3:
		_ring(Vector3.ZERO, 21,3,3, LIGHT, 0,TAU,Basis(Y,i*PI/3))
	_rod(-Y*14,Y*2,1, PLASMA, 6, 10)
	_rod(Y*2,Y*14,10, PLASMA, 6, 0.1)
	_spark = _finish(PORTS[2])
	_orb(15,PLASMA)
	for i in 3:
		_ring(Vector3.ZERO,22,4,4,BRASS,0,TAU,Basis(X,i*PI/3))
	_seed = _finish(PORTS[2])

func _null_star() -> void:
	# Low-slung cradle leaves the eclipse visible through the two moving cages.
	_shell(Vector3(4,-10,115), Vector3(119,65,260), RUBBER, 17)
	_shell(Vector3(4,3,191), Vector3(131,67,91), CARBON, 14)
	_shell(Vector3(4,4,236), Vector3(115,56,17), OXBLOOD, 12)
	_shell(Vector3(4,4,245), Vector3(107,50,9), INK, 10)
	_stamp(Vector3(19,6,250), "N-04", 3.3, ASH)
	_warning(Vector3(19,-11,250), Basis.IDENTITY, 6)
	for i in 3:
		_ring(Vector3(-26,5,250), 18-i*5,2.5,2, WELL, i*1.6,4.7)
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
		# Three nested mass cells, each with a flared heat sink and a red slit.
		for i in 3:
			var cell := Vector3((67+i*7)*s,6-i*6,133-i*63)
			_shell(cell,Vector3(52,89,53),OXBLOOD,13,Basis(X,-0.26))
			_shell(cell+X*s*23,Vector3(18,80,48),RUBBER,6,Basis(X,-0.26))
			_shell(cell+X*s*32,Vector3(4,55,9),WELL,1,Basis(X,-0.26))
			for j in 3:
				_shell(cell+Vector3(0,42,j*10-17),Vector3(44,11,5),ALLOY,2)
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
	for i in 3:
		_shell(Vector3.ZERO,Vector3(42,39,63),RUBBER,11)
		_shell(-Z*11,Vector3(46,43,17),OXBLOOD,12)
		_shell(-Z*3,Vector3(47,44,5),WELL,10)
		_disc(Z*32,Z,18,7,ALLOY,10)
		_disc(Z*36,Z,14,5,INK,10)
		_ring(Z*39,12,5,2,WELL)
		_bolt(Z*39,Z,5)
		_span(-Y*16,Vector3(-9,-48,-19),16,11,CARBON,3,0.32)
		_span(-Y*18,Vector3(-9,-54,-14),6,6,WELL,1,0.18)
		_satellites.append(_finish(core))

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
		var p := Vector3(70*s,-13,50+s*34)
		_shell(p-Y*20, Vector3(83,61,85), BONE, 14)
		_disc(p+Y*32,Y,36,101, ICE, 20)
		for h in [-10, 1, 66, 79]:
			_disc(p+Y*h,Y,41,10, INDIGO if h == 1 or h == 66 else ALLOY)
		for i in 6:
			var a := i*TAU/6
			_disc(p+Y*32+Vector3(cos(a),0,sin(a))*36, Y,3,63, CARBON, 6)
		_disc(p+Y*86,Y,28,35,CARBON,12)
		_disc(p+Y*93,Y,29,6,LIGHT,12)
		var gauge := p+Vector3(0,31,38)
		_shell(gauge,Vector3(22,50,6),INDIGO,3)
		_tile(gauge+Z*3.5,39,9,METER,Basis(Z,PI/2))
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
	_disc(Vector3(0,7,-208),Z,69,29, INDIGO, 12)
	_disc(Vector3(0,7,-224),Z,68,9, BONE, 12)
	_finish()
	for s in SIDES:
		_disc(Vector3.ZERO,Y,39,14,BONE,12)
		_disc(Y*9,Y,31,7,INDIGO,12)
		_ring(Y*14,28,4,3,LIGHT,0,TAU,TOP_FACE)
		_snow(Y*14,TOP_FACE,20)
		_caps.append(_finish(Vector3(70*s,72,50+s*34)))
	_ring(Vector3.ZERO, 71,16,23, CARBON)
	_ring(Z*12, 70,6,2, LIGHT)
	_ring(-Z*14,66,14,7,ICE)
	for i in 6:
		var r := Vector3(cos(i*PI/3),sin(i*PI/3),0)
		_rod(r*50-Z*9, r*23-Z*48, 13, BONE, 6, 0.16)
		_rod(r*47-Z*12, r*20-Z*49, 7, LIGHT, 5, 0.16)
	_rod(Z*21, -Z*50, 25, PLASMA, 6, 0.06)
	_crystal = _finish(Vector3(0,8,-238))
	for i in 6:
		_shell(Vector3.ZERO,Vector3(32,38,38),INDIGO,8)
		_shell(Z*14,Vector3(29,35,15),BONE,6)
		_bolt(Z*22,Z,7)
		_rod(Y*12,Vector3(0,38,-22),14,ICE,5,0.05)
		_rod(Y*10,Vector3(16,28,-9),7,ICE,5,0.08)
		_rod(Y*10,Vector3(-16,28,-9),7,ICE,5,0.08)
		_frost.append(_finish(Vector3(0,8,-238)))

func _medlink() -> void:
	# Cantilevered telemetry tablet, paired ceramic paddles on a visible yoke.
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
		var b := Vector3(91*s,48,-58)
		var c := Vector3(73*s,36,-113)
		_rod(a,b,10, RUBBER)
		_rod(b,c,10, RUBBER)
		_rod(c,Vector3(52*s,6,-149),10, RUBBER)
		_disc(b,(c-a).normalized(),10,13, AMBER, 8)
		_disc(Vector3(55*s,6,-148),Y,23,71,ALLOY,10)
		_disc(Vector3(55*s,44,-148),Y,20,9,GREEN,10)
		_bolt(Vector3(55*s,49,-148),Y,11)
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
	_shell(p+panel*Vector3(-79,0,0),Vector3(15,76,31),GREEN,5,panel)
	for i in 4:
		_tile(p+panel*Vector3(-79,24-i*16,16),8,7,LIGHT if i<3 else AMBER,panel)
	for s in SIDES:
		_bolt(p+panel*Vector3(s*64,34,20), panel.z,2.5)
		_bolt(p+panel*Vector3(s*64,-34,20), panel.z,2.5)
	_finish()
	for s in SIDES:
		_span(Vector3.ZERO,-Z*72,29,38,CARBON,8,1.16)
		_shell(-Z*72,Vector3(38,85,74),BONE,10)
		_shell(-Z*91,Vector3(40,87,19),GREEN,8)
		_shell(Vector3(-s*21,0,-71),Vector3(9,70,67),LIGHT,4)
		_shell(Vector3(s*19,0,-70),Vector3(5,63,48),GREEN,2)
		var side := LEFT_FACE if s < 0 else Basis(Y,PI/2)
		var mark := Vector3(s*22,0,-70)
		_tile(mark,30,10,BONE,side)
		_tile(mark+side.z*0.3,10,30,BONE,side)
		_tile(Vector3(0,43,-60),23,31,GREEN,TOP_FACE)
		_tile(Vector3(0,43.5,-60),15,5,BONE,TOP_FACE)
		_tile(Vector3(0,43.7,-60),5,15,BONE,TOP_FACE)
		_pads.append(_finish(Vector3(s*55,6,-148)))
	for i in 6:
		var turn := Basis(Z,TAU*i/6)
		_span(turn*Vector3(-46,80,0),turn*Vector3(46,80,0),4,5,PHASE,1)
		_span(turn*Vector3(-28,49,0),turn*Vector3(28,49,0),3,4,PHASE,1)
		_span(turn*Vector3(28,49,0),turn*Vector3(46,80,0),3,4,PHASE,1)
	_shield = _finish(Vector3(0,0,-273))
	_shield.hide()

func _shardstorm() -> void:
	# The foundry sits high on the exposed left shoulder. Offset both rings
	# towards the eye so their teeth read against the white-hot interior.
	_span(Vector3(0,-8,221),Vector3(0,-10,-186),118,61,RUBBER,13,1.23)
	_shell(Vector3(0,-3,185),Vector3(128,71,116),SULFUR,16)
	_shell(Vector3(0,0,244),Vector3(114,57,15),CARBON,10)
	_stamp(Vector3(0,7,252),"S-07",3.6,BONE)
	_warning(Vector3(0,-11,252),Basis.IDENTITY,10)
	var hub := Vector3(-35,37,126)
	var axis := JAW_FACE.z
	_disc(hub-axis*15,axis,69,45,RUBBER,12)
	_disc(hub+axis*6,axis,68,11,SULFUR,12)
	_disc(hub+axis*12,axis,58,6,FURNACE,24)
	_ring(hub+axis*15,64,5,6,ALLOY,0,TAU,JAW_FACE)
	for i in 8:
		var a := TAU*i/8
		_bolt(hub+JAW_FACE*Vector3(cos(a)*62,sin(a)*62,18),axis,3.5)
	_shell(Vector3(0,16,-82),Vector3(128,22,202),FURNACE,8)
	for i in 6:
		_shell(Vector3(0,30,-2-i*26),Vector3(128,14,10),CARBON,3,Basis(X,0.52))
	for s in SIDES:
		_span(Vector3(44*s,0,179),Vector3(92*s,3,-51),57,87,SULFUR,14,1.09)
		_span(Vector3(92*s,3,-44),Vector3(121*s,-14,-173),67,94,CARBON,18,0.84)
		_shell(Vector3(119*s,1,-92),Vector3(63,87,99),SULFUR,16)
		_shell(Vector3(151*s,0,-92),Vector3(5,51,79),INK,2)
		for i in 5:
			_shell(Vector3(155*s,0,-62-i*15),Vector3(5,52,7),SULFUR,1,Basis(X,-0.38))
		_tile(Vector3(119*s,45,-92),36,75,INK,TOP_FACE)
		for i in 4:
			_tile(Vector3(119*s,45.6,-121+i*18),38,8,SULFUR,TOP_FACE*Basis(Z,s*0.38))
		_disc(Vector3(81*s,1,-38),Y,31,103,RUBBER,10)
		_bolt(Vector3(81*s,53,-38),Y,17)
		_bolt(Vector3(44*s,8,252),Z,6)
		for i in 6:
			_shell(Vector3(s*(88+4*i),6,117-i*20),Vector3(18,62,11),CARBON,3,Basis(X,0.35))
	_span(Vector3(0,0,-129),Vector3(0,22,-263),44,45,FURNACE,10,0.38)
	_finish()
	for k in 2:
		var radius := 56.0 - 19.0*k
		var count := 9-k*3
		_ring(Vector3.ZERO,radius,9,11,CARBON)
		for i in count:
			var a := TAU*i/count
			var face := Basis(Z,a)
			var tooth := face.y*(radius-11)
			_shell(tooth,Vector3(15,20,15),ALLOY if k==0 else RUBBER,3,face*Basis(Z,0.36))
			_tile(tooth+Z*8,10,5,SULFUR if i%3==0 else ASH,face*Basis(Z,0.36))
		_jaws.append(_finish(hub+axis*(22+k*12)))
		_jaws[k].basis = JAW_FACE
	for s in SIDES:
		# Wide forged plates with narrow glowing fractures, rather than gems.
		for i in 5:
			var root := Vector3(s*(i*15-12),0,-18)
			var edge := Vector3(s*(i*31-8),18+7*(i%2),-114+i*10)
			var tip := edge+Vector3(s*(4+i*6),23-i*3,-43+i*4)
			_span(root,edge,23,38,CARBON,5,1.19)
			_span(edge,tip,27,44,ALLOY,6,0.13)
			_span(root+Y*20,edge+Y*22,14,9,SULFUR,2)
			_span(edge+Y*21,tip+Y*2,9,6,FURNACE,1,0.15)
		_vanes.append(_finish(Vector3(22*s,12,-99)))

func _tripline() -> void:
	# A survey instrument with a sparse wire silhouette. The two scan bows
	# pivot on the line through the whisker tips, never detaching at the ends.
	_span(Vector3(0,0,231),Vector3(0,-9,-135), 76,49, CARBON, 10,0.59)
	_shell(Vector3(0,8,174),Vector3(86,59,118), BONE, 12)
	_shell(Vector3(0,5,232),Vector3(80,55,17), LIME, 9)
	_tile(Vector3(0,9,241), 60,26, CARBON)
	_stamp(Vector3(0,10,241.6),"T-08", 3, BONE)
	_warning(Vector3(0,-11,241), Basis.IDENTITY,6)
	var dial := Vector3(13,35,128)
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
	# Broad traveller cradle. The bright thread is carried on two parallel
	# tracks into the survey horns; the drum moves along the exposed tracks.
	_shell(Vector3(-64,-3,-32),Vector3(159,26,82),CARBON,8)
	for s in SIDES:
		var rail := Vector3(-65,14,-32+33*s)
		_rod(rail-X*75,rail+X*75,6,ALLOY)
		_rod(rail-X*75+Y*6,rail+X*75+Y*6,2,LIGHT,6)
		_shell(rail-X*72,Vector3(15,38,24),LIME,4)
		_bolt(rail-X*72+Y*20,Y,5)
	_tile(Vector3(-64,-3,9.5),91,10,METER)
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
		_rod(joint+Y*6,Vector3(42*s,15,-66),3,SCAN,6)
		for i in 3:
			var root := Vector3((43+19*i)*s,10,-64-27*i)
			var end := root + Vector3((94-12*i)*s,24+i*6,-18-12*i)
			_rod(root,end,4, CARBON,6,0.42)
			_rod(end,end+(end-root).normalized()*16,2.8, LIGHT,6,0.51)
		for i in 6:
			_shell(Vector3((38+i*2)*s,11,99-i*20),Vector3(13,31,6), RUBBER,2)
	_rod(Vector3(-137,12,-266),Vector3(137,12,-266),1.8,SCAN,6)
	_finish()
	_disc(Vector3.ZERO,Y,28,48,RUBBER,16)
	for i in 9:
		_disc(Y*(i*5-20),Y,31,3,SCAN,16)
	for s in SIDES:
		_disc(Y*26*s,Y,39,7,ALLOY,12)
		_disc(Y*31*s,Y,35,5,CARBON,12)
	for i in 6:
		_ring(Y*34,32,14,3,LIME,i*TAU/6,0.63,TOP_FACE)
	_bolt(Y*35,Y,11)
	_reel = _finish(Vector3(-65,42,-32))
	for s in SIDES:
		_shell(Vector3.ZERO,Vector3(12,99,16),CARBON,4)
		_shell(Z*9,Vector3(5,89,4),SCAN,1)
		for up in SIDES:
			_shell(Vector3(-9*s,up*45,0),Vector3(32,13,21),LIME,3)
			_tile(Vector3(-15*s,up*45,11),13,6,INK)
		_disc(Vector3.ZERO,X,12,21,ALLOY,10)
		_disc(Vector3.ZERO,X,13,8,LIGHT,10)
		_brackets.append(_finish(Vector3(92*s,12,-266)))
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
	# A single fat orbital pod, with an open, stepped observation well canted
	# toward the visor. Keep the central recess genuinely hollow up to the rim.
	var p := Vector3(12,8,0)
	_disc(p-Z*52,Z,68,366,RUBBER,32)
	_disc(p+Z*71,Z,78,98,ORANGE,32)
	_disc(p+Z*14,Z,79,18,ALLOY,32)
	_disc(p-Z*4,Z,74,16,CORONA,32)
	_disc(p-Z*224,Z,78,52,ORANGE,32)
	_ring(p-Z*256,86,20,51,CARBON)
	_ring(p-Z*269,90,17,22,BONE)
	_ring(p-Z*287,87,19,14,ORANGE)
	_ring(p-Z*294,81,12,9,ALLOY)
	_ring(p-Z*268,67,5,18,CORONA)
	for i in 10:
		var turn := Basis(Z,TAU*i/10)
		_shell(p+turn.y*69-Z*116,Vector3(22,9,202),ALLOY,3,turn)
		_ring(p+Z*74,81,7,63,BONE if i%5==2 else ORANGE,TAU*i/10,0.54)
	var n := POD_FACE.z
	_rod(p+Z*79,POD_WELL-n*14,76,CARBON,32,1.08)
	_disc(POD_WELL-n*4,n,82,12,INK,32)
	_ring(POD_WELL+n*21,83,28,44,RUBBER,0,TAU,POD_FACE)
	_ring(POD_WELL+n*14,86,11,31,ORANGE,0,TAU,POD_FACE)
	_ring(POD_WELL+n*36,84,10,12,ALLOY,0,TAU,POD_FACE)
	_ring(POD_WELL+n*44,81,19,8,CARBON,0,TAU,POD_FACE)
	_ring(POD_WELL+n*48,64,4,5,BONE,0,TAU,POD_FACE)
	_ring(POD_WELL+n*9,55,10,16,CARBON,0,TAU,POD_FACE)
	_ring(POD_WELL+n*13,45,4,4,CORONA,0,TAU,POD_FACE)
	for i in 12:
		var a := i*TAU/12
		var radial := POD_FACE*Vector3(cos(a),sin(a),0)
		_bolt(POD_WELL+n*48+radial*73,n,4.5)
		_ring(POD_WELL+n*44,86,5,11,ORANGE if i%3 else ASH,a+0.04,0.41,POD_FACE)
	var badge := POD_WELL-POD_FACE.y*60+n*53
	_shell(badge,Vector3(89,29,10),INK,5,POD_FACE)
	_stamp(badge+n*5.6,"C-09",3.3,BONE,POD_FACE)
	_tile(POD_WELL+POD_FACE.y*70+n*50,49,7,METER,POD_FACE)
	_finish()
	_ring(Vector3.ZERO,82,9,113,CARBON)
	for i in 8:
		var a := i*TAU/8
		_ring(Vector3.ZERO,87,7,88,ORANGE if i%4 else BONE,a,0.70)
		_ring(Z*49,88,8,9,CORONA,a,0.70)
		_ring(-Z*49,88,8,9,ALLOY,a,0.70)
		for j in 4:
			_ring(Z*(j*17-27),88,4,7,INK,a+0.1,0.49)
	_mantle = _finish(p-Z*163)
	for i in 5:
		var a := TAU*i/5
		_ring(Vector3.ZERO,54,12,13,ALLOY,a,0.94)
		_ring(Z*7,51,6,4,CORONA,a,0.86)
		_ring(Z*5,45,7,7,INK,a,0.31)
	_eclipse = _finish(POD_WELL+n*28)
	_eclipse.basis = POD_FACE
	_orb(31,CORONA)
	_ember = _finish(POD_WELL+n*26)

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
		_span(Vector3(56*s,-5,67),Vector3(128*s,-8,-97), 74,95, BONE,16,0.87)
		_span(Vector3(128*s,-8,-87),Vector3(143*s-9,-21,-257),65,93,STERLING,16,0.47)
		_span(Vector3(81*s,42,8),Vector3(130*s,37,-107), 33,11, CARBON, 4)
		_span(Vector3(129*s,38,-89),Vector3(143*s-9,3,-257),29,12, CARBON, 4,0.48)
		_span(Vector3(81*s,49,8),Vector3(130*s,43,-107), 12,5, LIGHT, 1)
		_span(Vector3(129*s,45,-89),Vector3(143*s-9,8,-257),12,5,LIGHT,1,0.48)
		for i in 7:
			_shell(Vector3((111+i*5.2)*s,13,11-i*14), Vector3(29,47,7), ALLOY, 2, Basis(Y,-s*0.31))
		_disc(Vector3(137*s-9,-3,-215), X,33,53, CARBON, 12)
		_disc(Vector3(137*s-9,-3,-215), X,25,56, LIGHT, 12)
		_bolt(Vector3(166*s-9,-3,-215), X*s, 16)
	_shell(Vector3(0,-9,-67), Vector3(123,55,122), CARBON, 11)
	for i in 6:
		_shell(Vector3(0,21,-17-i*17), Vector3(99-i*8,9,8), BONE, 2)
		_shell(Vector3(0,22,-25-i*17), Vector3(81-i*8,5,4), LIGHT, 1)
	_disc(Vector3(35,27,148),X,26,173,STERLING,12)
	_finish()
	# Shift the sight to the right so the star clears its raised bezel.
	var panel := Basis(Y,-0.48)*Basis(X,-0.36)
	_shell(Vector3.ZERO,Vector3(161,87,34),STERLING,12,panel)
	_shell(panel.z*17, Vector3(155,82,9),BONE,9,panel)
	_tile(panel.z*22,140,67,TARGET,panel)
	for s in SIDES:
		_bolt(panel*Vector3(s*74,0,22),panel.z,3)
		_shell(panel*Vector3(s*83,0,0),Vector3(12,60,35),CARBON,4,panel)
		_tile(panel*Vector3(s*83,0,18),6,39,PHASE,panel)
	_sight = _finish(Vector3(35,41,148))
	var heart := Vector3(-9,14,-217)
	for i in 2:
		var radius := 108.0-24*i
		_ring(Vector3.ZERO,radius,15,16, STERLING)
		_ring(Z*9,radius,4,4,BONE)
		_ring(-Z*9,radius,4,4,BONE)
		_ring(Vector3.ZERO,radius-13,6,19, LIGHT)
		for j in 6:
			var a := TAU*j/6
			_ring(Vector3.ZERO,radius+3,21,26,CARBON,a,0.42)
			_ring(Vector3.ZERO,radius+5,13,28,BONE,a+0.035,0.35)
			_ring(Vector3.ZERO,radius+6,6,30,PHASE,a+0.10,0.18)
			for k in 3:
				_ring(Vector3.ZERO,radius-6,4,20,LIGHT,a+0.50+k*0.13,0.07)
		_orbits.append(_finish(heart))
	_orb(35, SUN)
	for i in 8:
		var axes := Basis(Z,i*TAU/8)*Basis(X,i*1.12)
		_ring(axes.y*33,12+i%4,2.3,3, PLASMA, -0.2,PI+0.4,axes)
	_orbits.append(_finish(heart))
