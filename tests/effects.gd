extends SceneTree

## Metal capture at 30 fps. No persistent settings or saves are touched.
## Records the suit in the same real rooms used in the mission.
var game
var run
var failures := 0

func _initialize() -> void:
	_capture.call_deferred()

func _frames(count: int) -> void:
	for i in count: await RenderingServer.frame_post_draw

func _photo(label: String) -> void:
	var image := root.get_texture().get_image()
	if image.save_png(ProjectSettings.globalize_path("res://builds/" + label + ".png")) != OK:
		push_error(label)
		failures += 1

func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func _capture() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	root.focus_exited.disconnect(game._lost_focus)
	run = game.run
	run.fields._rng.seed = 709
	run.checkpoint_reached.disconnect(game._save_checkpoint)
	run.pilot.set_process_input(false)
	await _frames(28)
	game._set_mode("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(26)
	for i in 21:
		run.pulse_requested = true
		await _frames(1)
	run.burst_requested = true
	await _frames(10)
	_check(run.loadout.stored() < 0.01, "charged alternate vents the Vector")
	run.loadout.select(1)
	await _frames(18)
	run.pulse_requested = true
	await _frames(2)
	_photo("scatter_flash")
	await _frames(9)
	_photo("scatter_cycle")
	await _frames(16)
	run.burst_requested = true
	await _frames(30)
	run.loadout.select(6)
	await _frames(15)
	run.pulse_requested = true
	await _frames(2)
	_check(run.fields._flights.size() == 12, "single controlled flak fan")
	for shard in run.fields._flights:
		_check(shard.bounces in [1,2], "limited ricochet budget")
	await _frames(10)
	var reflected := 0
	for shot in run.fields._flights:
		if shot.style == 9 and shot.velocity.z > 0: reflected += 1
	_check(reflected in range(6,13), "live fragments returned from the closed bulkhead")
	print("Returning fragments: ", reflected)
	_photo("ricochets")
	await _frames(34)
	run.burst_requested = true
	await _frames(22)
	_check(run.fields._flights.size() in range(8,17), "controlled secondary fragmentation")
	_photo("flak_burst")
	await _frames(38)
	run.loadout.select(8)
	await _frames(23)
	# Visually check the advancing light and the trail left behind in world space.
	_photo("comet_before")
	run.pulse_requested = true
	await _frames(5)
	var a: Vector3 = run.air._moving[0].global_position
	_check(run.air._moving[0].visible and run.air._used > 0, "lit projectile with exhaust")
	_photo("comet_near")
	await _frames(5)
	var b: Vector3 = run.air._moving[0].global_position
	print("Comet light advanced ", a.distance_to(b), " m over 5 frames")
	_check(b.z < a.z - 2, "projectile illumination follows the flight")
	_photo("comet_far")
	await _frames(6)
	_photo("comet_blast")
	_check(not run.air._moving[0].visible and run.air._used > 0, "impact retires the light but leaves smoke")
	await _frames(16)
	_photo("comet_smoke")
	await _frames(27)
	run.burst_requested = true
	await _frames(56)
	# Move between isolated art-review positions, away from combat triggers.
	run.facility.open_gate(1)
	run.phase = 6
	run.pilot.position = Vector3(0,0,-35)
	run.loadout.select(4)
	for i in 72:
		run.pilot.camera.rotation.y = 0.21 * sin(i / 39.0)
		await _frames(1)
	_check(run.air._used == 0, "exhaust dissipated")
	# Cross the jet, keeping the vent in view so the depth and parallax read.
	var vent: Vector3 = run.facility.rooms[2].vent.global_position
	for i in 108:
		var t := smoothstep(0.0, 107.0, float(i))
		run.pilot.position = Vector3(0.61 * sin(PI*t), 0.0, lerpf(-35.0, vent.z-1.8, t))
		run.pilot.camera.look_at(vent + Vector3(lerpf(0.88,0.38,t),0.10,0))
		await _frames(1)
		if i == 56: _photo("steam_side")
		if i == 104: _photo("steam_reverse")
	run.pilot.position = Vector3(0,0,-35)
	run.pilot.camera.rotation = Vector3.ZERO
	for i in 17:
		run.pulse_requested = true
		await _frames(1)
	run.burst_requested = true
	await _frames(20)
	run.pilot.position = Vector3(0,0,-52.1)
	run.phase = 7
	run.loadout.select(7)
	await _frames(15)
	run.pilot.camera.rotation.x = -0.42
	run.pulse_requested = true
	await _frames(22)
	run.pilot.camera.rotation.x = -0.18
	run.pulse_requested = true
	await _frames(19)
	_check(run.fields.wires.size() == 2 and is_instance_valid(run.fields.wires[1].link), "two filaments form a connected fence")
	_photo("fence")
	run.burst_requested = true
	await _frames(15)
	run.loadout.select(5)
	await _frames(12)
	run.pulse_requested = true
	await _frames(12)
	run.burst_requested = true
	await _frames(18)
	run.pilot.camera.rotation = Vector3.ZERO
	run.loadout.select(2)
	await _frames(16)
	run.burst_requested = true
	await _frames(23)
	run.pulse_requested = true
	await _frames(17)
	run.loadout.select(3)
	await _frames(12)
	run.pulse_requested = true
	await _frames(30)
	run.burst_requested = true
	await _frames(18)
	run.phase = 9
	run.facility.open_gate(2)
	run.pilot.position = Vector3(0.72,0,-79.28)
	for i in 84:
		run.pilot.camera.rotation.y = 0.48 + 0.11 * sin(i / 33.0)
		run.pilot.camera.rotation.x = -0.17 - 0.14 * smoothstep(0,82,i)
		await _frames(1)
	_photo("combustion")
	run.pilot.position = Vector3(0,0,-107)
	run.pilot.camera.rotation = Vector3(-0.09,0,0)
	run.loadout.select(9)
	await _frames(24)
	run.pulse_requested = true
	await _frames(42)
	run.burst_requested = true
	await _frames(28)
	print("Atmosphere checks: ", failures, " failures")
	if failures:
		run.audio.shutdown()
		await _frames(6)
		quit(1)
	else:
		game._quit()
