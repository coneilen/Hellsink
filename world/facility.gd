extends Node3D

const Corridor = preload("res://world/corridor.gd")
const Hall = preload("res://world/hall.gd")
const Service = preload("res://world/service.gd")
const Laboratory = preload("res://world/laboratory.gd")
const Collapse = preload("res://world/collapse.gd")
const Abyss = preload("res://world/abyss.gd")
const Seal = preload("res://world/seal.gd")
const Combustion = preload("res://world/combustion.gd")
const Plume = preload("res://world/plume.gd")
const Sanctum = preload("res://world/sanctum.gd")
const Props = preload("res://world/props.gd")
const Infestation = preload("res://world/infestation.gd")
const AMBIENT := Color("899592")
const GATES := [-6.0, -30.0, -78.0, -158.0, -190.0]
const GATE_NAMES := ["PROCESSING", "MAINTENANCE", "QUARANTINE", "THE BREACH", "EXTRACTION"]
const OFFSET := Vector3(0, -8, -128)
const ISOLATOR := Vector3(-6, 0, -70)
const RELAY := Vector3(-6, 4, -28.9)
const BREAKER := Vector3(-7, 0, -17)

var props := Props.new()
var architecture := StaticBody3D.new()
var gates: Array[Node3D] = []
var locks: Array[CollisionShape3D] = []
var collectibles: Array[Node3D] = []
var environment := Environment.new()
var grade := 1
var rooms: Array[Node3D] = [Corridor.new(), Hall.new(), Service.new(), Laboratory.new(), Collapse.new(), Abyss.new(), Sanctum.new()]
var exit_light := OmniLight3D.new()
var open_count := 0
var first_room := 0
var _player_z := 4.4
var _title := false
var _haze := 0.0
var beacons: Array[OmniLight3D] = []
var _fires: Array[Node3D] = []
var _vents: Array[Node3D] = []
var _plumes: Array[Plume] = []

func _ready() -> void:
	_setup_atmosphere()
	add_child(architecture)
	add_child(props)
	rooms[6].position = OFFSET
	for zone in rooms.size():
		var part := rooms[zone]
		add_child(part)
		if zone in [0, 1, 6]:
			part.call("build")
			# The airlock shows the accident, not the source of it.
			if zone != 0:
				var growth := Infestation.new()
				part.add_child(growth)
				growth.build(2 if zone == 6 else zone)
		else:
			part.call("build", _solid)
	_ground_fog(rooms[0], Vector3(-1.5, 0.09, -1.65), Vector3(4.7, 1.1, 5.5))
	_ground_fog(rooms[1], Vector3(-2.1, 0.2, -19.0), Vector3(18.0, 1.9, 9.0))
	_ground_fog(rooms[3], Vector3(-4, 0.1, -64), Vector3(10, 1.7, 14))
	_ground_fog(rooms[4], Vector3(0, 0.4, -97), Vector3(8, 3, 11))
	_ground_fog(rooms[6], Vector3(0, 0.1, -46), Vector3(22, 2.5, 28))
	_atmospherics()
	_build_solids()
	_build_exit()
	for i in GATES.size():
		var z: float = GATES[i]
		var floor_y := OFFSET.y if i >= 3 else 0.0
		if i >= 3:
			var seal := Seal.new()
			seal.position = Vector3(0, floor_y, z)
			add_child(seal)
			gates.append(seal)
		else:
			gates.append(props.gate(z, GATE_NAMES[i]))
		locks.append(_solid(Vector3(0, floor_y + 1.75, z), Vector3(4, 3.5, 0.24)))
	props.console_at(BREAKER, "BREAKER  A")
	props.console_at(RELAY, "RELAY  B")
	props.console_at(ISOLATOR, "ISOLATION")
	for at in [BREAKER, RELAY, ISOLATOR]:
		var light := OmniLight3D.new()
		light.position = at + Vector3(0, 1.65, 0.4)
		light.light_color = Color("ff8634")
		light.omni_range = 3.0
		light.light_energy = 0.0
		add_child(light)
		beacons.append(light)
	for at in [Vector3(1.9, 0, -3), Vector3(-9, 0, -24), Vector3(8.5, 4, -28), Vector3(1.35, 0, -62), OFFSET+Vector3(-10, 0, -45), OFFSET+Vector3(10, 0, -57)]:
		place(at, "armor")
	for at in [Vector3(8, 0, -9), Vector3(-7, 4, -27), Vector3(-0.8, 0, -48), Vector3(1, 0, -76), OFFSET+Vector3(1, 0, -34), OFFSET+Vector3(10, 0, -44), OFFSET+Vector3(-9, 0, -57)]:
		place(at, "health")
	for at in [Vector3(-2, 0, 5.2), Vector3(9.5, 0, -28.5), OFFSET+Vector3(-6, 0, -52.8)]:
		place(at, "secret")
	show_rooms(false)

func _plume(zone: int, at: Vector3, mode: int, draft: Vector3, height: float) -> void:
	var vapor := Plume.new()
	vapor.position = at
	rooms[zone].add_child(vapor)
	vapor.build(mode, draft.normalized(), height, absi(hash(at)) % 200000)
	_plumes.append(vapor)
	if mode == 0: _vents.append(vapor)

func _fire(zone: int, at: Vector3, size: float) -> void:
	var fire := Combustion.new()
	fire.position = at
	rooms[zone].add_child(fire)
	fire.build(size, 784 + _fires.size() * 301)
	_fires.append(fire)
	_plume(zone, at + Vector3.UP * size * 0.54, 1, Vector3(-0.15, 1, 0.08), size * 2.15)

func _atmospherics() -> void:
	# Room-local anchors keep distant particle systems behind the same portals as their geometry.
	_plume(0, Vector3(-2.53, 0.38, -1.3), 0, Vector3(1, 0.15, 0.27), 1.68)
	_fire(0, Vector3(2.23, 0.03, -4.38), 0.73)
	_fire(1, Vector3(-5.6, 0.03, -12.8), 1.28)
	_fire(1, Vector3(6.7, 0.03, -23.6), 0.85)
	_plume(1, Vector3(3.8, 0.08, -20.1), 0, Vector3(0.12, 1, -0.1), 3.2)
	_plume(1, Vector3(-1.85, 4.1, -18), 1, Vector3(-0.38, 1, 0.08), 4.0)
	_vents.append(rooms[2].vent)
	_plumes.append(rooms[2].vent)
	_plume(3, Vector3(-3.14, 0.32, -60.6), 2, Vector3(1, 0.2, 0.2), 2.35)
	_plume(3, Vector3(5.35, 0.55, -66.6), 0, Vector3(-1, -0.14, 0.25), 1.8)
	_fire(4, Vector3(-1.35, 0.04, -82.51), 1.26)
	_fire(4, Vector3(1.54, 0.05, -93.4), 1.11)
	_plume(4, Vector3(3.58, 2.4, -90.65), 0, Vector3(-1, -0.45, -0.4), 2.36)
	for s: float in [-1.0, 1.0]:
		_plume(5, Vector3(s * 3.8, -7.8, -129 + s * 6), 1, Vector3(0.24 * s, 1, 0.08), 7.3)
		_fire(6, Vector3(s * 5.75, 0.06, -49.61), 1.74)
		_fire(6, Vector3(s * 3.53, 0.03, -60.55), 2.05)
	for plume in _plumes: plume.quality(grade)

func connect_ambience(audio: Node) -> void:
	for fire in _fires: audio.ambient("fire_loop", fire)
	for vent in _vents: audio.ambient("steam_loop", vent)

func show_rooms(title: bool) -> void:
	_title = title
	var needed: Array[int] = [0, 1, 2, 2, 3, 3, 4]
	for i in rooms.size():
		var visible_zone := i >= first_room and open_count >= needed[i]
		# The two doglegs in the fallen passage are a natural sight-line break.
		if (i < 4 and _player_z < -104) or (i > 4 and _player_z > -80):
			visible_zone = false
		rooms[i].visible = (i == 6) if title else visible_zone

func follow(z: float) -> void:
	var previous := _player_z
	_player_z = z
	if (_player_z < -104) != (previous < -104) or (_player_z > -80) != (previous > -80):
		show_rooms(_title)
	var cavern := smoothstep(96.0, 109.0, -z) * (1.0 - smoothstep(149.0, 166.0, -z))
	if is_equal_approx(_haze, cavern): return
	_haze = cavern
	environment.volumetric_fog_density = lerpf(0.029, 0.009, cavern)
	environment.volumetric_fog_length = lerpf(48.0, 106.0, cavern)
	environment.fog_density = lerpf(0.009, 0.005, cavern)

func _ground_fog(room: Node3D, at: Vector3, extent: Vector3) -> void:
	var volume := FogVolume.new()
	volume.size = extent
	volume.position = at
	var vapor := ShaderMaterial.new()
	vapor.shader = Shader.new()
	vapor.shader.code = """
shader_type fog;
void fog() {
    vec3 p = WORLD_POSITION;
    float flow = p.x*1.36 - TIME*0.41 + sin(p.z*1.71+TIME*0.16);
    float drift = sin(flow) * 0.28 + sin(flow*2.1+p.z*0.76)*0.16;
    float veil = 1.0 - smoothstep(0.0,1.0,length(UVW*2.0-1.0));
    DENSITY = 0.29 * veil * (0.55 + drift);
    ALBEDO = vec3(0.55,0.51,0.45);
}
"""
	volume.material = vapor
	room.add_child(volume)

func set_circuit(stage: int) -> void:
	if stage == 1:
		rooms[1].wake_reactor()
	for i in beacons.size():
		var lamp := beacons[i]
		if i == stage and stage < 2:
			lamp.light_color = Color("ff7430")
			lamp.light_energy = 2.2
		elif i < stage:
			lamp.light_color = Color("8eb7a1")
			lamp.light_energy = 0.85

func lab_power() -> void:
	beacons[2].light_energy = 2.2

func _build_exit() -> void:
	var field := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4, 3.5)
	field.mesh = quad
	field.position = OFFSET + Vector3(0, 1.75, -62.3)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float ripple = sin(32.0 * d + 4.0 * TIME + sin(19.0*p.y + TIME));
	float core = 0.13 / (0.018 + d*d);
	ALBEDO = vec3(1.0, 0.13, 0.018) * (0.3 + 0.16 * ripple + core) + vec3(core * core * 0.5);
}
"""
	field.material_override = material
	add_child(field)
	exit_light.position = OFFSET + Vector3(0, 2, -61.5)
	exit_light.light_color = Color("ff6726")
	exit_light.light_energy = 0.0
	exit_light.omni_range = 6
	add_child(exit_light)

func _build_solids() -> void:
	# Each kit supplies its own visuals. Simple bounds stay independent of trim and moving parts.
	for dimensions in [Vector4(3, 4, 6, -6), Vector4(11, 9, -6, -30), Vector4(13, 14, -158, -190)]:
		var floor_y := OFFSET.y if dimensions.z == -158 else 0.0
		var width: float = dimensions.x
		var height: float = dimensions.y
		var length: float = dimensions.z - dimensions.w
		var mid: float = (dimensions.z + dimensions.w) / 2
		for y in [-0.25, height + 0.25]:
			_solid(Vector3(0, floor_y+y, mid), Vector3(width * 2, 0.5, length))
		for side in [-1, 1]:
			_solid(Vector3(side * (width + 0.25), floor_y+height / 2, mid), Vector3(0.5, height, length))
	_solid(Vector3(0, 2, 6.2), Vector3(6, 4, 0.4))
	for z: float in GATES:
		var floor_y := OFFSET.y if z <= -158 else 0.0
		for side in [-1, 1]:
			_solid(Vector3(side * 7.5, floor_y+7, z), Vector3(11, 14, 0.3))
		_solid(Vector3(0, floor_y+8.75, z), Vector3(4, 10.5, 0.3))
	_solid(OFFSET + Vector3(0, 1.75, -62.5), Vector3(4, 3.5, 0.2))
	_solid(Vector3(0, 3.85, -28), Vector3(22, 0.3, 4))
	var ramp := _solid(Vector3(9.5, 1.875, -20), Vector3(3, 0.24, sqrt(160.0)))
	ramp.rotation.x = atan(1.0 / 3.0)
	for x in [-6, 6]:
		for z in [-41, -51]:
			_solid(OFFSET + Vector3(x, 7, z), Vector3(2, 14, 2))
	for loc in [BREAKER, RELAY, ISOLATOR]:
		_solid(loc + Vector3.UP * 0.65, Vector3(0.85, 1.3, 0.55))

func _solid(at: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	architecture.add_child(collider)
	return collider

func open_gate(index: int) -> void:
	var panel := gates[index]
	if panel is Seal: panel.awaken()
	open_count = maxi(open_count, index + 1)
	show_rooms(false)
	if index == GATES.size() - 1:
		create_tween().tween_property(exit_light, "light_energy", 6.0, 1.0)
	var motion := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(panel, "position:y", panel.position.y + 3.7, 1.0)
	motion.parallel().tween_callback(locks[index].set_disabled.bind(true)).set_delay(0.6)
	motion.tween_callback(panel.hide)

func seal_arena() -> void:
	# Block the causeway behind the survivor, including on boss checkpoint reload.
	var rear := gates[3]
	rear.position.y = OFFSET.y
	rear.show()
	locks[3].set_deferred("disabled", false)
	first_room = 6
	show_rooms(false)

func place(at: Vector3, kind: String) -> void:
	var item := props.pickup(at, kind)
	item.set_meta("kind", kind)
	item.set_meta("anchor", at)
	collectibles.append(item)

func _setup_atmosphere() -> void:
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("080809")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT
	environment.ambient_light_energy = 0.115
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.4
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 0.81
	environment.glow_enabled = true
	environment.glow_intensity = 0.38
	environment.glow_bloom = 0.015
	environment.volumetric_fog_density = 0.029
	environment.volumetric_fog_ambient_inject = 0.16
	environment.volumetric_fog_length = 48.0
	environment.volumetric_fog_albedo = Color("96988f")
	environment.ssao_radius = 1.25
	environment.ssao_intensity = 3.2
	set_quality(grade)

func set_quality(value: int) -> void:
	grade = value
	for plume in _plumes: plume.quality(value)
	environment.ssao_enabled = value > 0
	environment.ssr_enabled = value == 2
	environment.volumetric_fog_enabled = value > 0
	environment.fog_enabled = value == 0
	environment.fog_density = lerpf(0.009, 0.005, _haze)
	environment.fog_light_color = Color("1b1918")
	# Cap internal resolution on high-density Retina screens; keep the HUD native.
	var viewport := get_viewport()
	var height := maxf(1, get_window().size.y)
	viewport.scaling_3d_scale = minf(1.0, [900.0, 1080.0, 1800.0][value] / height)
