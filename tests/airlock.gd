extends SceneTree

## Native renderer regression check. Deliberately use wall time, normal input
## dispatch and a real collision crossing, not fixed FPS or a teleported pilot.
var game
var worst_ms := 0.0
var frames := 0

func _initialize() -> void:
	_test.call_deferred()

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _test() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.run.pilot.set_process_input(false)
	for i in 30:
		await RenderingServer.frame_post_draw
	game._set_mode("play") # Don't overwrite a real checkpoint by starting via the title screen.
	_key(KEY_W, true)
	var start := Time.get_ticks_msec()
	while game.run.pilot.position.z > -5.42 and Time.get_ticks_msec() - start < 5500:
		await RenderingServer.frame_post_draw
	if game.run.prompt.is_empty():
		_fail("No use prompt on approach")
		return
	var before := Time.get_ticks_usec()
	var last := before
	_key(KEY_E, true)
	_key(KEY_E, false)
	var dispatch := (Time.get_ticks_usec() - before) / 1000.0
	while game.run.pilot.position.z > -9.0 and Time.get_ticks_usec() - before < 6000000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var gap := (now - last) / 1000.0
		worst_ms = maxf(worst_ms, gap)
		if gap > 80:
			print("Airlock long frame: %d  %.1f ms, phase %d" % [frames, gap, game.run.phase])
		frames += 1
		last = now
	_key(KEY_W, false)
	print("Airlock: E dispatch %.2f ms, longest %.2f ms, %d frames in %.2f ms, z=%.2f phase=%d enemies=%d" % [dispatch, worst_ms, frames, (last-before)/1000.0, game.run.pilot.position.z, game.run.phase, game.run.enemies.size()])
	if game.run.phase != 2 or game.run.pilot.position.z > -9 or game.run.enemies.size() != 3:
		_fail("Airlock did not admit the player into the live encounter")
	elif worst_ms > 125.0:
		_fail("Airlock stalled for more than 125 ms")
	else:
		game._quit()

func _fail(message: String) -> void:
	_key(KEY_W, false)
	push_error(message)
	game.run.audio.shutdown()
	quit(1)
