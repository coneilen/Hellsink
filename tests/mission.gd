extends SceneTree

## Run from the project root with Godot --headless --script tests/mission.gd.
## This instantiates a real mission without writing the player's checkpoint file.
const Run = preload("res://run.gd")
var run: Run
var saved: Dictionary
var won := false
var failures := 0

func _initialize() -> void:
	_test.call_deferred()

func _test() -> void:
	run = Run.new()
	root.add_child(run)
	run.checkpoint_reached.connect(func(state: Dictionary) -> void: saved = state)
	run.finished.connect(func(result: bool) -> void: won = result)
	run.active = true
	await _ticks(18)
	_check(run.pilot.is_on_floor(), "spawn on solid ground")
	run.interact()
	_check(run.phase == 0, "can't open gate from spawn")
	await _visit(Vector3(-2, 0, 5.2))
	_check(run.secrets == 1, "arrival relic")
	await _visit(Vector3(0, 0, -4.5))
	_check(not _passage_open(-6), "airlock starts closed")
	run.interact()
	_check(run.enemies.size() == 3, "first silhouettes appear before the airlock rises")
	await _ticks(105)
	_check(_passage_open(-6), "airlock clear after animation")
	await _visit(Vector3(0, 0, -8))
	_check(run.enemies.size() == 3, "processing encounter")
	run.pulse()
	_check(run.hit > 0.0, "forward pulse connects with Hollow")
	run.shift()
	await _ticks(3)
	_check(run.enemies[0].slow < 1.0, "time shift affects live enemies")
	run.burst()
	await _visit(Vector3(-7, 0, -15.5))
	run.interact()
	_check(run.phase == 3, "breaker activated")
	await _visit(Vector3(9.5, 2.05, -20))
	_check(run.pilot.is_on_floor() and run.pilot.position.y > 1.9, "ramp surface")
	await _visit(Vector3(-6, 4, -27.4))
	run.interact()
	_check(run.phase == 4 and not _passage_open(-30), "relay needs encounter cleared")
	_clear_wave()
	await _ticks(235)
	_check(_passage_open(-30) and run.kills == 8, "processing complete")
	_check(get_nodes_in_group("remains").size() == 8, "all processing encounters leave settled bodies")
	var prior := run.hazards.hits
	await _visit(Vector3(0,0,-17))
	_check(run.hazards.hits == prior + 1, "powered floor damages the player")
	await _visit(Vector3(0, 0, -34))
	await _ticks(40)
	_check(saved.get("place") == "service" and run.phase == 6, "maintenance checkpoint reached")
	run._damage(999)
	_check(run.health == 0 and not run.active, "death ends run")
	run.queue_free()
	await process_frame
	run = Run.new()
	root.add_child(run)
	run.checkpoint_reached.connect(func(state: Dictionary) -> void: saved = state)
	run.finished.connect(func(result: bool) -> void: won = result)
	run.resume_checkpoint(saved)
	run.active = true
	await _ticks(2)
	_check(run.health >= 75 and run.secrets == 1 and run.kills == 8, "checkpoint state restored")
	await _visit(Vector3(0,0,-43))
	await _ticks(370)
	_check(run.hazards.hits > 0, "vent cycles inflict damage")
	await _walk_to(Vector2(0, -53))
	_check(run.phase == 7 and run.enemies.size() == 2, "laboratory encounter")
	_clear_wave()
	await _walk_to(Vector2(0, -70))
	await _walk_to(Vector2(-4.7, -70))
	run.interact()
	_check(run.panel, "pressure interlock online")
	var before := run.health + run.armor
	run.drain_cell(run.readings.find(run.readings.min()))
	_check(run.drained.is_empty() and run.health + run.armor < before, "incorrect pressure sequence shocks and resets")
	await _ticks(85)
	for level in [87,53,26]: run.drain_cell(run.readings.find(level))
	_check(run.phase == 8 and not _passage_open(-78), "quarantine holds during containment")
	_check(run.enemies.size() == 3, "laboratory counterattack")
	_clear_wave()
	await _ticks(190)
	_check(_passage_open(-78) and run.kills == 13, "isolation release")
	for point in [Vector2(0,-70), Vector2(0,-79), Vector2(1.9,-82), Vector2(1.9,-89), Vector2(-1.9,-93), Vector2(-1.9,-100), Vector2(0,-103), Vector2(0,-111)]:
		await _walk_to(point)
	prior = run.hazards.hits
	await _walk_to(Vector2(0.97,-116))
	_check(run.hazards.hits > prior, "wrong lane burns")
	await _walk_to(Vector2(-1,-116))
	await _ticks(80)
	prior = run.hazards.hits
	await _walk_to(Vector2(-1,-122))
	await _walk_to(Vector2(1,-125))
	_check(run.enemies.size() == 2, "bridge defenders")
	_clear_wave()
	for point in [Vector2(1,-134), Vector2(-1,-137), Vector2(-1,-148), Vector2(0,-156)]:
		await _walk_to(point)
	_check(run.hazards.hits == prior, "marked bridge lanes remain safe")
	_check(run.phase == 10 and absf(run.pilot.position.y + 8) < 0.1, "crossed both cave-ins and descended 8m")
	_check(get_nodes_in_group("remains").size() == 7, "lab and bridge corpses persist")
	run.interact()
	await _ticks(105)
	await _walk_to(Vector2(0, -162))
	_check(saved.get("place") == "breach" and run.phase == 12, "deep checkpoint reached")
	run.queue_free()
	await process_frame
	run = Run.new()
	root.add_child(run)
	run.finished.connect(func(result: bool) -> void: won = result)
	run.resume_checkpoint(saved)
	run.active = true
	await _ticks(4)
	_check(run.pilot.position.y < -7.9 and run.kills == 15, "restore beneath the bridge")
	await _visit(Vector3(0, -8, -163))
	_check(run.enemies.size() == 6, "breach first wave")
	_clear_wave()
	await _ticks(3)
	_check(run.enemies.is_empty() and not _passage_open(-190), "false calm keeps extraction locked")
	await _ticks(260)
	_check(run.enemies.size() == 5 and run.boss_health() == 1.0, "Regent and first four guards")
	run.fields.missile(Vector3(0, -7, -166), Vector3.BACK, 0)
	await _ticks(45)
	_check(run.hurt > 0, "orb contact")
	run.boss.take_hit(720)
	await _ticks(3)
	_check(run.boss_phase == 2 and run.enemies.size() == 9, "Regent calls a second guard")
	for enemy in run.enemies.duplicate():
		if not enemy.is_boss(): enemy.take_hit(999)
	await _ticks(120)
	run.boss.take_hit(720)
	await _ticks(3)
	_check(run.boss_phase == 3 and run.enemies.size() == 6, "final reinforcement phase")
	_check(run.total == 35 and run.kills + run.enemies.size() == run.total, "all scheduled guards reached the arena")
	run.boss.take_hit(999)
	await _ticks(3)
	_check(run.boss_health() < 0 and not _passage_open(-190), "last guard holds extraction after boss defeat")
	_clear_wave()
	await _ticks(270)
	_check(get_nodes_in_group("remains").size() == 20, "all breach demons and Regent settle")
	await _visit(Vector3(0, -8, -189))
	run.interact()
	_check(won and run.kills == run.total, "extraction")
	print("Dead Shift: ", run.kills, " defeated, ", failures, " failures")
	quit(1 if failures else 0)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _ticks(count: int) -> void:
	for i in count:
		await physics_frame

func _visit(at: Vector3) -> void:
	run.pilot.position = at + Vector3.UP * 0.01
	run.pilot.velocity = Vector3.ZERO
	await _ticks(7)

func _passage_open(z: float) -> bool:
	var y := -7 if z <= -158 else 1
	return run._trace(Vector3(0, y, z + 1), Vector3(0, y, z - 1), 1).is_empty()

func _walk_to(target: Vector2) -> void:
	# Drive the real capsule through the level, including collision and floor snap.
	var pilot := run.pilot
	pilot.set_physics_process(false)
	for frame in 500:
		await physics_frame
		var diff := target - Vector2(pilot.position.x, pilot.position.z)
		if diff.length() < 0.11: break
		var motion := Vector3(diff.x, 0, diff.y).normalized() * pilot.SPEED
		pilot.velocity = motion + Vector3.DOWN * 0.5
		pilot.move_and_slide()
	_check(target.distance_to(Vector2(pilot.position.x, pilot.position.z)) < 0.2, "route blocked at %s en route to %s" % [pilot.position, target])
	pilot.velocity = Vector3.ZERO
	pilot.set_physics_process(true)
	await _ticks(3)

func _clear_wave() -> void:
	for enemy in run.enemies.duplicate():
		enemy.take_hit(999)
