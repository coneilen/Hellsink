extends Node3D

signal finished(won: bool)
signal checkpoint_reached(state: Dictionary)

const Facility = preload("res://world/facility.gd")
const Pilot = preload("res://player/pilot.gd")
const Enemy = preload("res://creatures/enemy.gd")
const Effects = preload("res://player/effects.gd")
const Viscera = preload("res://creatures/viscera.gd")
const Audio = preload("res://audio/sound.gd")
const BURST_CD := 3.2
const SHIFT_CD := 12.0
const WAVES := [
	[Vector3(0,0,-15), Vector3(-6,1,-21), Vector3(5,0,-24)],
	[Vector3(3,1,-10), Vector3(3,0,-21), Vector3(1,2,-26), Vector3(-8,0,-25)],
	[Vector3(-8,0,-39), Vector3(3,1,-45), Vector3(10,1,-48), Vector3(-2,2,-53), Vector3(7,0,-55)],
	[Vector3(0,2,-58), Vector3(7,2,-37), Vector3(-9,1,-54), Vector3(8,1,-56), Vector3(-3,0,-39), Vector3(4,0,-50)]
]

var facility := Facility.new()
var pilot := Pilot.new()
var fx := Effects.new()
var viscera := Viscera.new()
var audio := Audio.new()
var enemies: Array[Enemy] = []
var _waiting: Array[Enemy] = []
var orbs: Array[Node3D] = []
var health := 100
var armor := 25
var kills := 0
var total := 0
var secrets := 0
var elapsed := 0.0
var phase := 0
var prompt := ""
var objective := ""
var toast := ""
var toast_left := 0.0
var hurt := 0.0
var hit := 0.0
var burst_cd := 0.0
var pulse_cd := 0.0
var shift_cd := 0.0
var slow_time := 0.0
var invincible := 0.0
var active := false
var interact_requested := false
var pulse_requested := false
var burst_requested := false
var warning_stage := 0
var echo_left := 0.0
var echo_pos := Vector3.ZERO
var rupture_delay := 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	add_child(facility)
	add_child(fx)
	add_child(viscera)
	add_child(audio)
	pilot.position = Vector3(0, 0.05, 4.4)
	add_child(pilot)
	pilot.sound.connect(audio.cue)
	for wave in WAVES:
		total += wave.size()
	# Build the skinned meshes, shared noise and animation rigs before the
	# first interaction. Dormant actors are outside physics and the combat list.
	for entry: Vector3 in WAVES[0]:
		var enemy := _make_enemy(entry)
		enemy.stir_after = 2.7
		if entry.x != 0:
			enemy.stir_after += 0.85 if entry.x < 0 else 1.95
		enemy.process_mode = PROCESS_MODE_DISABLED
		enemy.hide()
		_waiting.append(enemy)
	_update_route(false)

func preview_hall(enabled: bool) -> void:
	facility.rooms[1].visible = enabled
	for enemy in _waiting:
		enemy.visible = enabled

func resume_checkpoint(state: Dictionary) -> void:
	for enemy in _waiting:
		enemy.queue_free()
	_waiting.clear()
	phase = 5
	secrets = state.secrets
	kills = state.kills
	elapsed = state.time
	health = maxi(75, state.health)
	armor = maxi(25, state.armor)
	for item in facility.collectibles.duplicate():
		if item.get_meta("anchor").z > -30:
			facility.collectibles.erase(item)
			item.queue_free()
	pilot.position = Vector3(0, 0.05, -32)
	facility.beyond_checkpoint = true
	facility.show_rooms(false)
	_update_route(false)
	_notify("CHECKPOINT  /  THE BREACH")

func _physics_process(dt: float) -> void:
	if not active:
		return
	elapsed += dt
	toast_left -= dt
	hurt = maxf(0, hurt - dt * 2.3)
	hit = maxf(0, hit - dt * 6)
	invincible = maxf(0, invincible - dt)
	burst_cd = maxf(0, burst_cd - dt)
	pulse_cd = maxf(0, pulse_cd - dt)
	shift_cd = maxf(0, shift_cd - dt)
	slow_time = maxf(0, slow_time - dt)
	var speed := 0.24 if slow_time > 0 else 1.0
	for enemy in enemies:
		enemy.slow = speed
	facility.environment.ambient_light_color = Color("72b3bc") if slow_time > 0 else Facility.AMBIENT
	_haunt(dt)
	_move_orbs(dt * speed)
	if not active:
		return
	if pulse_requested or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or pilot.trigger_down(JOY_AXIS_TRIGGER_RIGHT):
		pulse()
	if burst_requested or pilot.trigger_down(JOY_AXIS_TRIGGER_LEFT):
		burst()
	pulse_requested = false
	burst_requested = false
	_collect()
	_update_route(interact_requested)
	interact_requested = false

func _notify(text: String) -> void:
	toast = text
	toast_left = 2.4

func _haunt(dt: float) -> void:
	# Spatial triggers, not a cutscene: a sprint still gets the door open on time.
	if phase == 0:
		if warning_stage == 0 and (elapsed > 1.8 or pilot.position.z < 2.75):
			audio.cue("scratch", Vector3(-2.3, 2.7, -1.9))
			warning_stage = 1
		elif warning_stage == 1 and pilot.position.z < -0.95:
			facility.rooms[0].trip()
			audio.cue("trip", Vector3(-1.0, 3.45, -1.65))
			warning_stage = 2
			echo_left = 0.73
			echo_pos = Vector3(1.45, 1.35, -6.85)
	if echo_left > 0:
		echo_left -= dt
		if echo_left <= 0:
			audio.cue("breath", echo_pos)
	if rupture_delay > 0:
		rupture_delay = maxf(0.0, rupture_delay - dt)
		if rupture_delay == 0:
			_spawn(3)

func _near(at: Vector3, radius := 2.6) -> bool:
	return pilot.position.distance_squared_to(at) < radius * radius

func _open(index: int) -> void:
	facility.open_gate(index)
	audio.cue("door", Vector3(0, 1, Facility.GATES[index]))

func interact() -> void:
	_update_route(true)

func _update_route(use: bool) -> void:
	prompt = ""
	match phase:
		0:
			objective = "Open the processing airlock"
			if _near(Vector3(0, 0, -6)):
				prompt = "[E]   CYCLE AIRLOCK"
				if use:
					audio.cue("scratch", Vector3(5, 1, -13))
					phase = 1
					_open(0)
					for enemy in _waiting:
						enemy.process_mode = PROCESS_MODE_INHERIT
						enemy.show()
						enemies.append(enemy)
					_waiting.clear()
		1:
			objective = "Enter the processing hall"
			if pilot.position.z < -7:
				facility.set_circuit(0)
				for enemy in enemies:
					enemy.stir_after = maxf(0, enemy.stir_after - 2.0)
				phase = 2
		2:
			objective = "Restore breaker A  /  West floor"
			if _near(Facility.BREAKER):
				prompt = "[E]   RESTORE BREAKER A"
				if use:
					audio.cue("switch")
					_notify("POWER RESTORED  /  ASCEND THE EAST RAMP")
					facility.set_circuit(1)
					_spawn(1)
					phase = 3
		3:
			objective = "Activate relay B  /  Upper catwalk"
			if _near(Facility.RELAY):
				prompt = "[E]   SYNC RELAY B"
				if use:
					audio.cue("switch")
					_notify("RELAY ONLINE")
					facility.set_circuit(2)
					phase = 4
		4:
			objective = "Clear processing  /  %d left" % enemies.size()
			if enemies.is_empty():
				_open(1)
				audio.cue("shriek", Vector3(-3, 4, -37))
				_notify("BREACH OPEN  /  BENEATH CATWALK")
				phase = 5
		5:
			objective = "Enter the breach  /  Lower gate"
			if pilot.position.z < -33:
				checkpoint_reached.emit({"time": elapsed, "kills": kills, "secrets": secrets, "health": health, "armor": armor})
				_notify("CHECKPOINT  /  THE BREACH")
				_spawn(2)
				phase = 6
		6:
			objective = "Survive the breach"
			if enemies.is_empty():
				# Let the score fall silent before anything moves again.
				audio.cue("scratch", Vector3(-6, 3, -51))
				echo_pos = pilot.position + pilot.basis.z * 2.4 + Vector3.UP
				echo_left = 1.55
				rupture_delay = 2.85
				phase = 7
		7:
			if rupture_delay > 0:
				objective = "Listen"
				return
			objective = "Seal the rupture  /  %d left" % enemies.size()
			if enemies.is_empty():
				_open(2)
				phase = 8
		8:
			objective = "Extract beneath the eclipse"
			if _near(Vector3(0, 0, -62)):
				prompt = "[E]   EXTRACT"
				if use:
					_end(true)

func _make_enemy(entry: Vector3) -> Enemy:
	# Each entry encodes (x, archetype, z); all spawn on the lower deck.
	var enemy := Enemy.new()
	enemy.position = Vector3(entry.x, 0.05, entry.z)
	add_child(enemy)
	enemy.setup(int(entry.y), pilot)
	enemy.harm.connect(_damage)
	enemy.sound.connect(audio.cue)
	enemy.orb.connect(_orb)
	enemy.fallen.connect(_fallen.bind(enemy))
	return enemy

func _spawn(index: int) -> void:
	audio.set_intensity(true)
	for entry: Vector3 in WAVES[index]:
		var enemy := _make_enemy(entry)
		enemies.append(enemy)
		if index == 1 or index == 3:
			fx.rift(enemy.position)

func _fallen(at: Vector3, enemy: Enemy) -> void:
	enemies.erase(enemy)
	kills += 1
	viscera.rupture(at, enemy.kind)
	audio.cue("fall", at)
	if enemies.is_empty():
		audio.set_intensity(false)

func _damage(amount: int) -> void:
	if not active or invincible > 0:
		return
	invincible = 0.36
	var absorbed := mini(armor, ceili(amount * 0.7))
	armor -= absorbed
	health = maxi(0, health - amount + absorbed)
	hurt = 1
	audio.cue("hurt")
	if health <= 0:
		_end(false)

func _end(won: bool) -> void:
	active = false
	audio.set_intensity(false)
	audio.cue("win" if won else "death")
	finished.emit(won)

func _collect() -> void:
	for i in range(facility.collectibles.size() - 1, -1, -1):
		var item := facility.collectibles[i]
		if not _near(item.get_meta("anchor"), 1.3):
			continue
		var kind: String = item.get_meta("kind")
		match kind:
			"health":
				if health == 100: continue
				health = mini(100, health + 35)
				_notify("VITALS RESTORED")
			"armor":
				if armor == 100: continue
				armor = mini(100, armor + 35)
				_notify("ARMOR REINFORCED")
			"secret":
				secrets += 1
				_notify("RELIC RECOVERED   %d / 3" % secrets)
		audio.cue("secret" if kind == "secret" else "pickup")
		facility.collectibles.remove_at(i)
		item.queue_free()

func _trace(origin: Vector3, end: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin, end, mask))

func pulse() -> void:
	if pulse_cd > 0: return
	pulse_cd = 0.16
	var camera := pilot.camera
	var eye := camera.global_position
	var end := eye - camera.global_basis.z * 70
	var result := _trace(eye, end, 5)
	if not result.is_empty():
		end = result.position
		if result.collider is Enemy:
			result.collider.take_hit(22)
			if not result.collider.is_queued_for_deletion():
				viscera.mist(end, eye.direction_to(end))
			hit = 1.0
			audio.cue("impact", end)
	fx.beam(pilot.pulse_origin(), end, false)
	pilot.pulse(false)
	audio.cue("pulse")

func burst() -> void:
	if burst_cd > 0: return
	burst_cd = BURST_CD
	var center := pilot.global_position + Vector3.UP
	fx.nova(center)
	pilot.pulse(true)
	audio.cue("burst")
	for enemy: Enemy in enemies.duplicate():
		var at := enemy.global_position + Vector3.UP
		if center.distance_to(at) <= 7.0 and _trace(center, at, 1).is_empty():
			fx.beam(center, at, true)
			enemy.take_hit(88)
			if not enemy.is_queued_for_deletion():
				viscera.mist(at, center.direction_to(at))
			hit = 1.0
	for orb: Node3D in orbs.duplicate():
		if center.distance_to(orb.position) < 7.0:
			_disperse(orb)

func shift() -> void:
	if shift_cd > 0: return
	shift_cd = SHIFT_CD
	slow_time = 3.5
	audio.cue("shift")
	_notify("TIME FRACTURE")

func _orb(at: Vector3, direction: Vector3) -> void:
	var orb := fx.orb()
	orb.global_position = at
	orb.set_meta("velocity", direction.normalized() * 8.0)
	orb.set_meta("expiry", elapsed + 10.0)
	orbs.append(orb)

func _move_orbs(dt: float) -> void:
	for orb: Node3D in orbs.duplicate():
		var velocity: Vector3 = orb.get_meta("velocity")
		var next := orb.global_position + velocity * dt
		var contact := _trace(orb.global_position, next, 3)
		if contact.get("collider") == pilot:
			_damage(14)
		if not contact.is_empty() or elapsed > orb.get_meta("expiry"):
			_disperse(orb)
		else:
			orb.global_position = next

func _disperse(orb: Node3D) -> void:
	orbs.erase(orb)
	fx.dissolve(orb.global_position)
	orb.queue_free()
