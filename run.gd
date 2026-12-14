extends Node3D

signal finished(won: bool)
signal checkpoint_reached(state: Dictionary)

const Facility = preload("res://world/facility.gd")
const Pilot = preload("res://player/pilot.gd")
const Enemy = preload("res://creatures/enemy.gd")
const Effects = preload("res://player/effects.gd")
const Viscera = preload("res://creatures/viscera.gd")
const Remains = preload("res://creatures/collapse.gd")
const Audio = preload("res://audio/sound.gd")
const Loadout = preload("res://player/loadout.gd")
const Fields = preload("res://player/fields.gd")
const Atmosphere = preload("res://player/atmosphere.gd")
const Frights = preload("res://world/frights.gd")
const Hazards = preload("res://world/hazards.gd")
const SHIFT_CD := 12.0
const WAVES := [
	[Vector3(0,0,-15), Vector3(-6,1,-21), Vector3(5,0,-24)],
	[Vector3(3,1,-10), Vector3(3,3,-21), Vector3(1,2,-26), Vector3(-8,0,-25), Vector3(6,0,-13)],
	[Vector3(-8,0,-39), Vector3(3,4,-45), Vector3(10,1,-48), Vector3(-2,5,-53), Vector3(7,3,-55), Vector3(-4,2,-57)],
	[Vector3(0,6,-51), Vector3(8,1,-37), Vector3(-9,1,-54), Vector3(-3,0,-39), Vector3(9,3,-53)],
	[Vector3(-2,1,-55.5), Vector3(3,4,-66)],
	[Vector3(-3,5,-57), Vector3(0,1,-74), Vector3(2,3,-67)],
	[Vector3(8,4,-55), Vector3(-10,0,-43), Vector3(4,1,-40), Vector3(-3,2,-58)],
	[Vector3(-10,3,-55), Vector3(9,5,-46), Vector3(-3,1,-38), Vector3(4,0,-56), Vector3(-10,4,-37)],
	[Vector3(-0.82,0,-151), Vector3(0.78,5,-155)]
]

var facility := Facility.new()
var pilot := Pilot.new()
var fx := Effects.new()
var viscera := Viscera.new()
var audio := Audio.new()
var loadout := Loadout.new()
var fields := Fields.new()
var air := Atmosphere.new()
var frights := Frights.new()
var hazards := Hazards.new()
var panel := false
var readings: Array[int] = [53, 87, 26]
var drained: Array[int] = []
var selected_cell := 0
var panel_error := 0.0
var _bridge_awake := false
var enemies: Array[Enemy] = []
var _waiting: Array[Enemy] = []
var boss: Enemy
var boss_phase := 0
var _boss_down := false
var _reinforce := 0.0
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
var shift_cd := 0.0
var slow_time := 0.0
var invincible := 0.0
var active := false
var interact_requested := false
var pulse_requested := false
var burst_requested := false
var _held_trigger := false
var warning_stage := 0
var echo_left := 0.0
var echo_pos := Vector3.ZERO
var rupture_delay := 0.0
var _deepest := 0.0
var _depth_cues := {
	36.0: ["vent", Vector3(-1, 2, -39)],
	47.0: ["specimen", Vector3(-3.9, 1.2, -60)],
	62.0: ["scratch", Vector3(6.0, 2, -67)],
	82.0: ["cave_in", Vector3(-2.4, 2.5, -86)],
	96.0: ["breath", Vector3(1.0, 1.7, -94)],
	108.0: ["knell", Vector3(6, -6, -119)],
	132.0: ["bell", Vector3.INF],
	149.0: ["shriek", Vector3(2, -5, -165)],
}

func _ready() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	add_child(facility)
	add_child(fx)
	add_child(viscera)
	add_child(audio)
	add_child(air)
	facility.connect_ambience(audio)
	add_child(fields)
	loadout.setup(self)
	pilot.position = Vector3(0, 0.05, 4.4)
	add_child(pilot)
	pilot.sound.connect(audio.cue)
	add_child(hazards)
	hazards.setup(self)
	add_child(frights)
	frights.setup(self)
	readings.shuffle()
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
	var place: String = state.get("place", "service")
	var deep := place in ["breach", "regent"]
	phase = 11 if deep else 6
	secrets = state.secrets
	# Older saves had a different roster. Score the completed encounters using
	# this version's wave sizes, rather than importing an obsolete kill total.
	kills = WAVES[0].size() + WAVES[1].size()
	if deep: kills += WAVES[4].size() + WAVES[5].size() + WAVES[8].size()
	loadout.select(int(state.get("slot", 0)), true)
	elapsed = state.time
	health = maxi(75, state.health)
	armor = maxi(25, state.armor)
	for item in facility.collectibles.duplicate():
		if item.get_meta("anchor").z > (-158 if deep else -30):
			facility.collectibles.erase(item)
			item.queue_free()
	pilot.position = Vector3(0, -7.95, -160) if deep else Vector3(0, 0.05, -32)
	facility.first_room = 6 if deep else 2
	facility.open_count = 4 if deep else 2
	_deepest = -pilot.position.z
	frights.resume(_deepest)
	facility.follow(pilot.position.z)
	facility.show_rooms(false)
	if place == "regent":
		kills += WAVES[2].size()
		pilot.position.z = -163.0
		_begin_finale(false)
	else:
		_update_route(false)
		_notify("CHECKPOINT  /  THE BREACH" if deep else "CHECKPOINT  /  MAINTENANCE")

func _checkpoint(place: String) -> void:
	checkpoint_reached.emit({"time": elapsed, "kills": kills, "secrets": secrets, "health": health, "armor": armor, "place": place, "slot": loadout.slot})
	_notify("CHECKPOINT  /  " + place.to_upper())

func _physics_process(dt: float) -> void:
	if not active:
		return
	elapsed += dt
	facility.follow(pilot.position.z)
	audio.set_depth(pilot.position.z)
	pilot.dread = clampf(smoothstep(30, 158, -pilot.position.z) * 0.78 + (100-health)*0.003 + (0.2 if not enemies.is_empty() else 0.0), 0, 1)
	toast_left -= dt
	hurt = maxf(0, hurt - dt * 2.3)
	hit = maxf(0, hit - dt * 6)
	invincible = maxf(0, invincible - dt)
	panel_error = maxf(0, panel_error - dt)
	loadout.tick(dt)
	shift_cd = maxf(0, shift_cd - dt)
	slow_time = maxf(0, slow_time - dt)
	var speed := 0.24 if slow_time > 0 else 1.0
	for enemy in enemies:
		enemy.slow = speed
	facility.environment.ambient_light_color = Color("72b3bc") if slow_time > 0 else Facility.AMBIENT
	_haunt(dt)
	frights.tick(dt)
	hazards.tick(dt)
	if not active: return
	fields.tick(dt, speed)
	if boss_phase > 0: _regent_tick(dt)
	if not active:
		return
	var right := pilot.trigger_down(JOY_AXIS_TRIGGER_RIGHT)
	var left := pilot.trigger_down(JOY_AXIS_TRIGGER_LEFT)
	if panel:
		pulse_requested = false
		burst_requested = false
	elif fields.guiding():
		if pulse_requested or burst_requested or ((right or left) and not _held_trigger):
			fields.trigger_nova()
		pulse_requested = false
		burst_requested = false
	elif loadout.can_fire():
		if pulse_requested or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or right:
			pulse()
		if burst_requested or left:
			burst()
		pulse_requested = false
		burst_requested = false
	_held_trigger = right or left
	_collect()
	_update_route(interact_requested)
	interact_requested = false

func _notify(text: String) -> void:
	toast = text
	toast_left = 2.4

func _haunt(dt: float) -> void:
	var depth := -pilot.position.z
	if depth > _deepest:
		for threshold: float in _depth_cues:
			if _deepest < threshold and threshold <= depth:
				var cue: Array = _depth_cues[threshold]
				audio.cue(cue[0], cue[1])
		_deepest = depth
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
			boss_phase = 1
			audio.set_boss_phase(1)
			audio.cue("roar", Facility.OFFSET + Vector3(0,3,-51))
			_spawn(3)
			_notify("THE REGENT  /  CONTACT")

func _near(at: Vector3, radius := 2.6) -> bool:
	return pilot.position.distance_squared_to(at) < radius * radius

func _open(index: int) -> void:
	facility.open_gate(index)
	audio.cue("knell" if index >= 3 else "door", facility.locks[index].global_position)

func interact() -> void:
	_update_route(true)

func drain_cell(index: int) -> void:
	if not active or not panel or index < 0 or index > 2 or index in drained or panel_error > 0: return
	selected_cell = index
	for i in readings.size():
		if not i in drained and readings[i] > readings[index]:
			drained.clear()
			panel_error = 0.8
			audio.cue("wrong")
			_damage(19)
			return
	drained.append(index)
	audio.cue("confirm")
	if drained.size() == 3:
		panel = false
		pilot.reach()
		audio.cue("trip", Facility.ISOLATOR)
		facility.set_circuit(3)
		_spawn(5)
		phase = 8

func _update_route(use: bool) -> void:
	prompt = ""
	match phase:
		0:
			objective = "Open the processing airlock"
			if _near(Vector3(0, 0, -6)):
				prompt = "[E]   CYCLE AIRLOCK"
				if use:
					pilot.reach()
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
					pilot.reach()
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
					pilot.reach()
					audio.cue("switch")
					_notify("RELAY ONLINE")
					facility.set_circuit(2)
					phase = 4
		4:
			objective = "Clear processing  /  %d left" % enemies.size()
			if enemies.is_empty():
				_open(1)
				_notify("SERVICE ACCESS  /  BENEATH CATWALK")
				phase = 5
		5:
			objective = "Enter maintenance beneath the catwalk"
			if pilot.position.z < -33:
				_checkpoint("service")
				phase = 6
		6:
			objective = "Follow the ducts to specimen receiving"
			if pilot.position.z < -51.0:
				facility.lab_power()
				_spawn(4)
				enemies.back().stir_after = 2.0
				phase = 7
		7:
			objective = "Release isolation  /  West lab"
			if not _near(Facility.ISOLATOR):
				panel = false
			elif not panel:
				prompt = "[E]   OPEN PRESSURE CONTROL" if enemies.is_empty() else "CLEAR SPECIMEN BAY FIRST"
				if use and enemies.is_empty():
					panel = true
					pilot.reach()
					audio.cue("switch")
		8:
			objective = "Contain the escape  /  %d left" % enemies.size()
			if enemies.is_empty():
				_open(2)
				_notify("QUARANTINE LIFTED")
				phase = 9
		9:
			objective = "Find a path through the cave-in"
			if pilot.position.z < -104:
				phase = 10
		10:
			objective = "Cross the suspended causeway"
			if not _bridge_awake and pilot.position.z < -123:
				_bridge_awake = true
				_spawn(8)
			if not enemies.is_empty():
				objective = "Clear the causeway  /  %d left" % enemies.size()
			elif _near(Vector3(0,-8,-158), 3.4):
				prompt = "[E]   SYNC SUIT TO SEAL"
				if use:
					pilot.pulse(true)
					audio.cue("bell")
					_open(3)
					phase = 11
		11:
			objective = "Step beyond the seal"
			if pilot.position.z < -161:
				_checkpoint("breach")
				_spawn(2)
				phase = 12
		12:
			objective = "Clear the breach  /  %d left" % enemies.size()
			if enemies.is_empty():
				_begin_finale(true)
		13:
			if rupture_delay > 0:
				objective = "Massive contact beneath the eclipse"
				return
			objective = "Defeat the Regent" if not _boss_down else "Clear the guard  /  %d left" % enemies.size()
			if _boss_down and boss_phase == 3 and enemies.is_empty():
				fields.silence()
				audio.set_boss_phase(0)
				audio.set_intensity(false)
				boss_phase = 0
				_open(4)
				phase = 14
		14:
			objective = "Regent destroyed  /  Extract"
			if _near(Facility.OFFSET + Vector3(0, 0, -62)):
				prompt = "[E]   EXTRACT"
				if use:
					_end(true)

func _begin_finale(save: bool) -> void:
	phase = 13
	fields.silence()
	if pilot.position.z > -161.0:
		pilot.position = Vector3(0, -7.95, -163)
	facility.seal_arena()
	health = 100
	armor = maxi(75, armor)
	if save: _checkpoint("regent")
	audio.cue("scratch", Facility.OFFSET + Vector3(-6, 3, -51))
	echo_pos = pilot.position + pilot.basis.z * 2.4 + Vector3.UP
	echo_left = 1.55
	rupture_delay = 2.85

func boss_health() -> float:
	return boss.health_fraction() if is_instance_valid(boss) and not _boss_down else -1.0

func _regent_tick(dt: float) -> void:
	_reinforce = maxf(0.0, _reinforce - dt)
	if boss_phase >= 3 or _reinforce > 0: return
	if boss_health() > (3 - boss_phase) / 3.0: return
	boss_phase += 1
	_reinforce = 1.25
	_spawn(6 if boss_phase == 2 else 7)
	audio.set_boss_phase(boss_phase)
	audio.cue("roar")
	_notify("RIFT SURGE  /  GUARD INBOUND" if boss_phase == 2 else "FINAL SURGE  /  HOLD THE BREACH")
	# Finite resupply at each surge. Stay clear of the four buttresses.
	var side := 1.0 if boss_phase == 2 else -1.0
	facility.place(Vector3(side * 9.0, -8, -174), "health")
	facility.place(Vector3(-side * 9.0, -8, -174), "armor")

func _make_enemy(entry: Vector3, offset := Vector3.ZERO) -> Enemy:
	# Each entry encodes (x, archetype, z); all spawn on the lower deck.
	var enemy := Enemy.new()
	enemy.position = offset + Vector3(entry.x, 0.05, entry.z)
	if phase == 13 and enemy.position.distance_to(pilot.position) < 5.0:
		enemy.position.z = -166.0 if pilot.position.z < -174.0 else -182.0
	add_child(enemy)
	enemy.setup(int(entry.y), pilot)
	if enemy.is_boss(): boss = enemy
	enemy.harm.connect(_damage)
	enemy.sound.connect(audio.cue)
	enemy.orb.connect(fields.missile.bind(0))
	enemy.missile.connect(fields.missile)
	enemy.hazard.connect(fields.hazard)
	enemy.fallen.connect(_fallen.bind(enemy))
	return enemy

func _spawn(index: int) -> void:
	audio.set_intensity(index != 4)
	var offset := Facility.OFFSET if index in [2,3,6,7] else Vector3.ZERO
	if index == 8: offset = Vector3.DOWN * 8
	for entry: Vector3 in WAVES[index]:
		var enemy := _make_enemy(entry, offset)
		enemies.append(enemy)
		if index in [3,6,7]:
			enemy.stir_after = 0.95 if enemy.is_boss() else 0.65
			fx.rift(enemy.position)

func _fallen(at: Vector3, skin: Node3D, impulse: Vector3, enemy: Enemy) -> void:
	enemies.erase(enemy)
	kills += 1
	if enemy.is_boss():
		_boss_down = true
		fields.silence()
		audio.cue("regent_down")
		fx.ring_fx(at, 10.0, Color("ff5722"))
	var remains := Remains.new()
	add_child(remains)
	remains.landed.connect(_landed, CONNECT_ONE_SHOT)
	remains.begin(skin, enemy.kind, enemy.velocity, impulse)
	viscera.rupture(at, enemy.kind)
	audio.cue("fall", at)
	if enemies.is_empty() and boss_phase == 0:
		audio.set_intensity(false)

func _landed(at: Vector3, kind: int) -> void:
	audio.cue("body_drop", at)
	viscera.pool(at, kind)

func _damage(amount: int) -> void:
	if not active or invincible > 0 or loadout.shield_left > 0.0:
		return
	invincible = 0.36
	var absorbed := mini(armor, ceili(amount * 0.7))
	armor -= absorbed
	health = maxi(0, health - amount + absorbed)
	hurt = 1
	pilot.flinch()
	audio.cue("hurt")
	if health <= 0:
		_end(false)

func _end(won: bool) -> void:
	active = false
	fields.let_go()
	audio.set_boss_phase(0)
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
	loadout.primary()

func burst() -> void:
	loadout.secondary()

func shift() -> void:
	if shift_cd > 0: return
	shift_cd = SHIFT_CD
	slow_time = 3.5
	audio.cue("shift")
	_notify("TIME FRACTURE")
