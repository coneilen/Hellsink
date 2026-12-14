extends SceneTree

## Balance smoke run, separate from the explicit wave-state checks. The test
## pilot uses ordinary suit actions and physics; it gets no invulnerability,
## health overrides, manual damage or forced encounter transitions.
const Mission = preload("res://run.gd")
var run: Mission
var lateral := KEY_D

func _initialize() -> void:
	_play.call_deferred()

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _play() -> void:
	seed(84)
	run = Mission.new()
	root.add_child(run)
	run.resume_checkpoint({"place":"regent", "health":40, "armor":0, "time":0.0, "secrets":0, "slot":0})
	run.active = true
	var low := run.health
	var last_phase := 0
	var previous := Vector3.ZERO
	var next_turn := 0.0
	var repair_at := 0.0
	var shift_at := 4.0
	var pilot := run.pilot
	while run.active and run.elapsed < 80.0 and run.phase != 14:
		await physics_frame
		low = mini(low, run.health)
		if run.boss_phase != last_phase:
			last_phase = run.boss_phase
			print("Phase %d at %.1fs: HP %d / armor %d" % [last_phase, run.elapsed, run.health, run.armor])
		if run.enemies.is_empty(): continue
		if run.elapsed >= next_turn:
			_key(lateral, false)
			if previous.distance_to(pilot.position) < 2.0 or pilot.is_on_wall():
				lateral = KEY_A if lateral == KEY_D else KEY_D
			_key(lateral, true)
			previous = pilot.position
			next_turn = run.elapsed + 0.55
		if run.elapsed >= shift_at:
			run.shift()
			shift_at = run.elapsed + 12.1
		if run.health < 76 and run.elapsed >= repair_at:
			run.loadout.select(5)
			repair_at = run.elapsed + 14.5
		if run.loadout.slot == 5:
			if run.loadout.can_fire():
				run.pulse()
				run.burst()
				run.loadout.select(0)
			continue
		var eye := pilot.camera.global_position
		var nearest := INF
		var aim := Vector3.ZERO
		for foe in run.enemies:
			var pos := foe.position + Vector3.UP * foe.HEIGHT[foe.kind] * 0.55
			var gap := pos.distance_to(eye)
			if gap < nearest and run._trace(eye, pos, 1).is_empty():
				aim = pos
				nearest = gap
		if is_finite(nearest):
			var flat := (aim - eye).slide(Vector3.UP)
			if flat.length() < 0.01: continue
			pilot.rotation.y = atan2(-flat.x, -flat.z)
			pilot.camera.rotation.x = atan2(aim.y - eye.y, flat.length())
			run.pulse_requested = true
			run.burst_requested = true
		else:
			pilot.rotation.y += 0.018
	_key(lateral, false)
	print("Finale simulation: %.1fs, HP %d (low %d), armor %d, defeated %d/%d, stage %d" % [run.elapsed, run.health, low, run.armor, run.kills, run.total, run.phase])
	quit(0 if run.phase == 14 and run.kills == run.total and run.health > 0 else 1)
