extends Node3D

const Plume = preload("res://world/plume.gd")
const SAFE := Color("59ebde")
const WARN := Color("ffae39")
const HOT := Color("ff4819")
const LANES := [-1.0, 1.0, -1.0]
const GAPS := [116.0, 129.0, 142.0]

var hits := 0
var _run
var _grid := Node3D.new()
var _jet := Node3D.new()
var _warning := StandardMaterial3D.new()
var _timer: Label3D
var _clock := -1
var _electric := false
var _hurt_left := 0.0
var _grid_light := OmniLight3D.new()
var _arcs: Array[MeshInstance3D] = []

func setup(mission: Node3D) -> void:
	_run = mission
	var rooms: Array[Node3D] = mission.facility.rooms
	_power(rooms[1])
	_valves(rooms[2])
	_bridge(rooms[5])

func _lamp(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint.darkened(0.58)
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 1.72
	return mat

func _block(room: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = pos
	piece.material_override = mat
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(piece)
	return piece

func _text(room: Node3D, at: Vector3, text: String, scale_px: float, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.text = text
	label.font_size = 64
	label.outline_size = 10
	label.pixel_size = scale_px
	label.modulate = tint
	label.double_sided = true
	label.shaded = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(label)
	return label

func _power(room: Node3D) -> void:
	room.add_child(_grid)
	_grid.position = Vector3(0, 0.047, -17.5)
	_grid.hide()
	var paint := _lamp(WARN)
	for s in [-1.0, 1.0]:
		_block(_grid, Vector3(4.5*s,0,0),Vector3(0.062,0.022,5.1), paint)
		_block(_grid, Vector3(0,0,2.5*s),Vector3(9.05,0.022,0.062), paint)
	var label := _text(_grid, Vector3(-4.12,0.028,0), "LIVE DECK   //   KEEP CLEAR", 0.0037, WARN)
	label.rotation = Vector3(-PI/2,0,-PI/2)
	var bolt := _lamp(Color("78caff"))
	bolt.emission_energy_multiplier = 4.2
	var rng := RandomNumberGenerator.new()
	rng.seed = 730
	for version in 4:
		var lines := ImmediateMesh.new()
		lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for lane in 5:
			var p := Vector3(-4.44,0,-2+lane)
			for i in range(1,36):
				var q := Vector3(-4.44 + i * 8.88/35, rng.randf_range(0,0.18), -2+lane+rng.randf_range(-0.32,0.32))
				var w := Vector3(0,0.012,0.016)
				for v in [p-w,p+w,q+w,q+w,q-w,p-w]: lines.surface_add_vertex(v)
				p = q
		lines.surface_end()
		var band := MeshInstance3D.new()
		band.mesh = lines
		band.material_override = bolt
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_grid.add_child(band)
		_arcs.append(band)
	bolt.cull_mode = BaseMaterial3D.CULL_DISABLED
	_grid_light.position = Vector3(0,0.34,0)
	_grid_light.light_color = Color("549aff")
	_grid_light.omni_range = 5.6
	_grid.add_child(_grid_light)

func _valves(room: Node3D) -> void:
	room.add_child(_jet)
	_warning.emission_enabled = true
	_warning.emission_energy_multiplier = 2.4
	_warning.albedo_color = Color("252529")
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color("202327")
	plate.metallic = 0.62
	plate.roughness = 0.41
	_block(room, Vector3(0,2.20,-41.8), Vector3(2.37,0.35,0.12), plate)
	_timer = _text(room, Vector3(0,2.21,-41.72), "", 0.0027, SAFE)
	for z in [-42.0,-45.0]:
		_block(room, Vector3(0,0.042,z), Vector3(2.4,0.016,0.065), _warning)
	for i in 4:
		var side := 1.0 if i%2 == 0 else -1.0
		var base := Vector3(side*1.08,0.5+0.49*(i%2),-42.32-i*0.79)
		_block(room, base, Vector3(0.27,0.22,0.32), plate)
		_block(room, base-Vector3.RIGHT*side*0.14, Vector3(0.03,0.14,0.24), _warning)
		var steam := Plume.new()
		_jet.add_child(steam)
		steam.position = base-Vector3.RIGHT*side*0.16
		steam.build(0,Vector3(-side,0.15,-0.11),2.4,466+i)
	_jet.hide()

func _bridge(room: Node3D) -> void:
	var path := _lamp(SAFE)
	var danger := _lamp(HOT)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("151217")
	stone.roughness = 0.67
	_block(room,Vector3(0,2.8,-107.5),Vector3(3.87,0.48,0.25),stone)
	_text(room,Vector3(0,2.81,-107.358),"FOLLOW THE BLUE CHEVRONS",0.00355,SAFE)
	for i in GAPS.size():
		var depth: float = GAPS[i]
		var patch := Node3D.new()
		patch.position = Vector3(0,(110.0-depth)*0.2+0.068,-depth)
		patch.rotation.x = -atan(0.2)
		room.add_child(patch)
		var side: float = LANES[i]
		_block(patch,Vector3(0.3*side,0,0),Vector3(0.055,0.018,6.14),path)
		_block(patch,Vector3(1.64*side,0,0),Vector3(0.044,0.018,6.14),path)
		for row in 5:
			var z := 2.47 - row*1.22
			for s in [-1.0,1.0]:
				_block(patch, Vector3(side*0.96+s*0.18,0.014,z), Vector3(0.5,0.019,0.089),path).rotation.y = -s*0.72
				_block(patch, Vector3(-side*0.7,0,z), Vector3(2.07,0.023,0.072),danger).rotation.y = s*0.44
		var lamp := OmniLight3D.new()
		lamp.light_color = HOT
		lamp.position = Vector3(-0.96*side,0.48,0)
		lamp.light_energy = 2.6
		lamp.omni_range = 3.9
		patch.add_child(lamp)

func _shock(amount: int, warning: String, cue: String) -> void:
	if _hurt_left > 0 or _run.invincible > 0 or _run.loadout.shield_left > 0: return
	_run._damage(amount)
	_run.audio.cue(cue)
	_run._notify(warning)
	_hurt_left = 0.76
	hits += 1

func vent_color() -> Color:
	return _timer.modulate if _clock >= 0 else WARN

func tick(dt: float) -> void:
	_hurt_left = maxf(0, _hurt_left-dt)
	var p: Vector3 = _run.pilot.position
	var d := -p.z
	var t: float = _run.elapsed
	if not _electric and _run.phase >= 3:
		_electric = true
		_grid.show()
		_run.audio.cue("live_arc",_grid.global_position)
	if _electric and _grid.is_visible_in_tree():
		var stage := int(t*13.0) % _arcs.size()
		for i in _arcs.size(): _arcs[i].visible = i == stage
		_grid_light.light_energy = 2.1 + sin(t*17.0)*0.64
		if absf(p.x) < 4.5 and d > 15 and d < 20 and p.y < 0.32:
			_shock(20,"LIVE DECK  /  USE THE OUTER WALKWAY", "live_arc")
	if d > 25 and d < 55:
		var cycle := fmod(t,4.0)
		var state := 0 if cycle < 1.8 else (1 if cycle < 2.4 else 2)
		if state != _clock:
			_clock = state
			_jet.visible = state == 2
			if state == 2: _run.audio.cue("pressure_blast", Vector3(0,1,-43.5))
			_timer.modulate = [SAFE,WARN,HOT][state]
			_warning.emission = _timer.modulate
		var wait := 1.8-cycle if state==0 else (2.4-cycle if state==1 else 4.0-cycle)
		_timer.text = "%s   /   %.1f" % [["CROSS", "STAND BACK", "VENTING"][state], wait]
		if state == 2 and d > 42 and d < 45: _shock(25, "SCALDED  /  WAIT FOR CROSS", "pressure_blast")
	if d > 110 and d < 150 and p.y < (110-d)*0.2+0.31:
		for i in GAPS.size():
			if absf(d-GAPS[i]) < 3.0 and p.x * LANES[i] < 0.30:
				_shock(24, "SCORCHED  /  FOLLOW THE CHEVRONS", "curse")
