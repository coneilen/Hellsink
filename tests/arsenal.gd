extends SceneTree

## Run with --fixed-fps 60 to exercise the ten suit slots through input dispatch,
## including camera handoff and the final encounter checkpoint. Never save.
var game
var run
var failures := 0

func _initialize() -> void:
	_start.call_deferred()

func _start() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	root.focus_exited.disconnect(game._lost_focus)
	run = game.run
	run.pilot.set_process_input(false)
	await _frames(16)
	game._set_mode("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(43)
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(run.loadout.slot == 9, "wheel wrap to Aphelion")
	_key(KEY_R)
	_check(run.loadout.slot == 0, "quick swap back to Vector")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_RIGHT
	_tap(pad)
	_check(run.loadout.slot == 1, "D-pad selection")
	for i in 10:
		_key(KEY_1 + i if i < 9 else KEY_0)
		# Settle the equipment draw and clear the previous pulse's particle trails.
		await _frames(42)
		_check(run.loadout.slot == i and run.loadout.can_fire(), "equipped %s" % i)
		_save("slot%d" % i)
		if i == 2:
			_mouse(MOUSE_BUTTON_RIGHT)
			await _frames(12)
			var start: Vector3 = run.pilot.camera.global_position
			_check(run.fields.seed_on_line(start,start+Vector3.FORWARD*8) != null, "arc seed in flight")
			_mouse(MOUSE_BUTTON_LEFT)
			await _frames(3)
			_check(run.fields.seed_on_line(start,start+Vector3.FORWARD*8) == null, "beam overloaded seed")
			continue
		if i == 5:
			run.health = 48
			run.armor = 0
		_mouse(MOUSE_BUTTON_LEFT)
		await _frames(2)
		_check(run.loadout.primary_ready() < 1, "primary response %d" % i)
		await _frames(6)
		match i:
			1: await _frames(44)
			3:
				await _frames(60)
				_check(run.fields.wells() == 1, "gravity well stays on surface")
			5: _check(run.health == 83 and run.armor == 25 and run.loadout.scan_left > 0, "suit repair and scan")
			7: _check(run.fields.wires.size() == 1, "active tripline")
			9:
				_check(run.fields.guiding() and root.get_camera_3d() == run.fields.drone, "guided nova camera")
				_save("guided")
		_mouse(MOUSE_BUTTON_RIGHT)
		await _frames(6)
		_check(run.loadout.alt_ready() < 1, "alt response %d" % i)
		match i:
			3: _check(run.fields.wells() == 0, "remote collapse")
			5:
				run._damage(60)
				_check(run.health == 83, "barrier absorbs incoming damage")
				run.fields.missile(run.pilot.position + Vector3(0,1,-1.8),Vector3.BACK,0)
				await _frames(2)
				_check(run.armor == 29, "converted projectile restores armor")
			7: _check(run.fields.wires.is_empty(), "manual filament activation")
			9: _check(not run.fields.guiding() and root.get_camera_3d() == run.pilot.camera, "return to helmet")
	_check(run.loadout.primary_ready() < 0.1, "ultimate shares cooldown")
	_key(KEY_6)
	await _frames(18)
	_check(run.loadout.primary_ready() < 1.0, "switching cannot bypass recharge")
	game.checkpoint = {"place":"regent", "secrets":1, "time":130.0, "health":31, "armor":0, "slot":8}
	game._new_run(true)
	game._set_mode("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	run = game.run
	run.pilot.set_process_input(false)
	_check(run.kills == 15 and run.loadout.slot == 8 and run.health == 100, "boss retry and equipment restored")
	run.pilot.camera.rotation.x = 0.13
	await _frames(188)
	_check(run.boss_phase == 1 and run.enemies.size() == 5, "boss retry spawns first guard")
	if not is_instance_valid(run.boss):
		quit(1)
		return
	_save("regent")
	run.invincible = 20.0
	await _frames(90)
	_save("regent_attack")
	run.boss.take_hit(740)
	await _frames(98)
	_check(run.boss_phase == 2, "phase two")
	run.boss.take_hit(740)
	await _frames(62)
	_check(run.boss_phase == 3 and run.enemies.size() >= 12, "massed final guard")
	_save("regent_guard")
	# Let multiple volleys and all marker styles resolve in the real renderer.
	await _frames(8)
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var count: int = run.enemies.size()
	for frame in 252:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	print("Metal guard sample: %d actors, %s, p50 %.2f ms, p95 %.2f ms, worst %.2f ms" % [count, root.size, times[126], times[239], times.back()])
	print("Loadout: 10 slots, boss phases ", run.boss_phase, ", failures ", failures)
	if failures:
		quit(1)
	else:
		game._quit()

func _frames(count: int) -> void:
	for i in count: await RenderingServer.frame_post_draw

func _save(label: String) -> void:
	var path := ProjectSettings.globalize_path("res://builds/" + label + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, label)

func _key(key: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	_tap(event)

func _mouse(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	_tap(event)

func _tap(event) -> void:
	for state in [true, false]:
		event.pressed = state
		Input.parse_input_event(event.duplicate())
		Input.flush_buffered_events()

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
