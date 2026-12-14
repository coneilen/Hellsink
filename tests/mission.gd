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
	await _ticks(105)
	_check(_passage_open(-30) and run.kills == 7, "processing complete")
	await _visit(Vector3(0, 0, -34))
	_check(not saved.is_empty() and run.phase == 6, "checkpoint reached")
	run._damage(999)
	_check(run.health == 0 and not run.active, "death ends run")
	run.queue_free()
	await process_frame
	run = Run.new()
	root.add_child(run)
	run.finished.connect(func(result: bool) -> void: won = result)
	run.resume_checkpoint(saved)
	run.active = true
	await _ticks(2)
	_check(run.health >= 75 and run.secrets == 1 and run.kills == 7, "checkpoint state restored")
	await _visit(Vector3(0, 0, -35))
	_check(run.enemies.size() == 5, "breach first wave")
	_clear_wave()
	await _ticks(3)
	_check(run.enemies.is_empty() and not _passage_open(-62), "false calm keeps extraction locked")
	await _ticks(260)
	_check(run.enemies.size() == 6, "breach second wave")
	run._orb(Vector3(0, 1, -38), Vector3.BACK)
	await _ticks(45)
	_check(run.hurt > 0, "orb contact")
	_clear_wave()
	await _ticks(105)
	await _visit(Vector3(0, 0, -61))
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
	return run._trace(Vector3(0, 1, z + 1), Vector3(0, 1, z - 1), 1).is_empty()

func _clear_wave() -> void:
	for enemy in run.enemies.duplicate():
		enemy.take_hit(999)
