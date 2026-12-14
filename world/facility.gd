extends Node3D

const Corridor = preload("res://world/corridor.gd")
const Hall = preload("res://world/hall.gd")
const Sanctum = preload("res://world/sanctum.gd")
const Props = preload("res://world/props.gd")
const Infestation = preload("res://world/infestation.gd")
const AMBIENT := Color("899592")
const GATES := [-6.0, -30.0, -62.0]
const RELAY := Vector3(-6, 4, -28.9)
const BREAKER := Vector3(-7, 0, -17)

var props := Props.new()
var architecture := StaticBody3D.new()
var gates: Array[Node3D] = []
var locks: Array[CollisionShape3D] = []
var collectibles: Array[Node3D] = []
var environment := Environment.new()
var grade := 1
var rooms: Array[Node3D] = [Corridor.new(), Hall.new(), Sanctum.new()]
var exit_light := OmniLight3D.new()
var open_count := 0
var beyond_checkpoint := false
var beacons: Array[OmniLight3D] = []

func _ready() -> void:
	_setup_atmosphere()
	add_child(architecture)
	add_child(props)
	for zone in rooms.size():
		var part := rooms[zone]
		add_child(part)
		part.call("build")
		var growth := Infestation.new()
		part.add_child(growth)
		growth.build(zone)
	_ground_fog(rooms[0], Vector3(-1.5, 0.09, -1.65), Vector3(4.7, 1.1, 5.5))
	_ground_fog(rooms[1], Vector3(-2.1, 0.2, -19.0), Vector3(18.0, 1.9, 9.0))
	_ground_fog(rooms[2], Vector3(0, 0.1, -46), Vector3(22, 2.5, 28))
	_build_solids()
	_build_exit()
	for i in GATES.size():
		var z: float = GATES[i]
		gates.append(props.gate(z, ["PROCESSING", "THE BREACH", "EXTRACTION"][i]))
		locks.append(_solid(Vector3(0, 1.75, z), Vector3(4, 3.5, 0.24)))
	props.console_at(BREAKER, "BREAKER  A")
	props.console_at(RELAY, "RELAY  B")
	for at in [BREAKER, RELAY]:
		var light := OmniLight3D.new()
		light.position = at + Vector3(0, 1.65, 0.4)
		light.light_color = Color("ff8634")
		light.omni_range = 3.0
		light.light_energy = 0.0
		add_child(light)
		beacons.append(light)
	for at in [Vector3(1.9, 0, -3), Vector3(-9, 0, -24), Vector3(8.5, 4, -28), Vector3(-10, 0, -45), Vector3(10, 0, -57)]:
		place(at, "armor")
	for at in [Vector3(8, 0, -9), Vector3(-7, 4, -27), Vector3(1, 0, -34), Vector3(10, 0, -44), Vector3(-9, 0, -57)]:
		place(at, "health")
	for at in [Vector3(-2, 0, 5.2), Vector3(9.5, 0, -28.5), Vector3(-6, 0, -52.8)]:
		place(at, "secret")

func show_rooms(title: bool) -> void:
	# Opaque bulkheads hide the next room until the opening animation starts.
	rooms[0].visible = not title and not beyond_checkpoint
	rooms[1].visible = not title and not beyond_checkpoint and open_count >= 1
	rooms[2].visible = title or beyond_checkpoint or open_count >= 2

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
		if i == stage:
			lamp.light_color = Color("ff7430")
			lamp.light_energy = 2.2
		elif i < stage:
			lamp.light_color = Color("8eb7a1")
			lamp.light_energy = 0.85

func _build_exit() -> void:
	var field := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4, 3.5)
	field.mesh = quad
	field.position = Vector3(0, 1.75, -62.3)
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
	ALBEDO = vec3(0.08, 0.7, 1.0) * (0.3 + 0.16 * ripple + core) + vec3(core * core * 0.5);
}
"""
	field.material_override = material
	add_child(field)
	exit_light.position = Vector3(0, 2, -61.5)
	exit_light.light_color = Color("64dfff")
	exit_light.light_energy = 0.0
	exit_light.omni_range = 6
	add_child(exit_light)

func _build_solids() -> void:
	# Each kit supplies its own visuals. Simple bounds stay independent of trim and moving parts.
	for dimensions in [Vector4(3, 4, 6, -6), Vector4(11, 9, -6, -30), Vector4(13, 14, -30, -62)]:
		var width: float = dimensions.x
		var height: float = dimensions.y
		var length: float = dimensions.z - dimensions.w
		var mid: float = (dimensions.z + dimensions.w) / 2
		for y in [-0.25, height + 0.25]:
			_solid(Vector3(0, y, mid), Vector3(width * 2, 0.5, length))
		for side in [-1, 1]:
			_solid(Vector3(side * (width + 0.25), height / 2, mid), Vector3(0.5, height, length))
	_solid(Vector3(0, 2, 6.2), Vector3(6, 4, 0.4))
	for z in GATES:
		for side in [-1, 1]:
			_solid(Vector3(side * 7.5, 7, z), Vector3(11, 14, 0.3))
		_solid(Vector3(0, 8.75, z), Vector3(4, 10.5, 0.3))
	_solid(Vector3(0, 1.75, -62.5), Vector3(4, 3.5, 0.2))
	_solid(Vector3(0, 3.85, -28), Vector3(22, 0.3, 4))
	var ramp := _solid(Vector3(9.5, 1.875, -20), Vector3(3, 0.24, sqrt(160.0)))
	ramp.rotation.x = atan(1.0 / 3.0)
	for x in [-6, 6]:
		for z in [-41, -51]:
			_solid(Vector3(x, 7, z), Vector3(2, 14, 2))
	for loc in [BREAKER, RELAY]:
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
	open_count = maxi(open_count, index + 1)
	show_rooms(false)
	if index == 2:
		create_tween().tween_property(exit_light, "light_energy", 6.0, 1.0)
	var motion := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(panel, "position:y", panel.position.y + 3.7, 1.0)
	motion.parallel().tween_callback(locks[index].set_disabled.bind(true)).set_delay(0.6)
	motion.tween_callback(panel.hide)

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
	environment.ssao_enabled = value > 0
	environment.ssr_enabled = value == 2
	environment.volumetric_fog_enabled = value > 0
	environment.fog_enabled = value == 0
	environment.fog_density = 0.009
	environment.fog_light_color = Color("1b1918")
	# Cap internal resolution on high-density Retina screens; keep the HUD native.
	var viewport := get_viewport()
	var height := maxf(1, get_window().size.y)
	viewport.scaling_3d_scale = minf(1.0, [900.0, 1080.0, 1800.0][value] / height)
