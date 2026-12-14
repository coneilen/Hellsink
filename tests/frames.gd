extends SceneTree

## Capture actual Metal frames to the ignored builds/ folder for art review.
func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var game := preload("res://main.tscn").instantiate()
	game.session_only = true
	root.add_child(game)
	# Captures must keep simulating if the desktop user changes focused apps.
	root.focus_exited.disconnect(game._lost_focus)
	game.run.pilot.set_process_input(false)
	await _frame("title")
	game._set_mode("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 70:
		await physics_frame
	await _frame("airlock")
	game.run.pilot.camera.rotation.x = -1.35
	await _frame("boots")
	game.run.pilot.camera.rotation.x = 0
	game.run.pilot.position = Vector3(0, 0, -1.25)
	await _frame("outage")
	game.run.pilot.position = Vector3(0, 0, -4.25)
	game.run.interact()
	for i in 100:
		await physics_frame
	await _frame("threshold")
	game.run.pilot.position = Vector3(0, 0, -8.5)
	game.run.pilot.camera.rotation.x = 0.18
	await _frame("processing")
	game.run.facility.set_circuit(1)
	game.run.pilot.camera.rotation.x = 0.0
	game.run.pilot.position = Vector3(0.3, 0, -11.7)
	await _frame("hollow")
	# Use the actual physical hit path and check that the blood burst renders.
	var target: CharacterBody3D = game.run.enemies[0]
	game.run.pilot.camera.look_at(target.global_position + Vector3.UP * 1.38)
	game.run.pulse_requested = true
	await _frame("impact", 4)
	target.take_hit(100, Vector3(0.5, 0, -2.0))
	await _frame("fall", 21)
	for enemy in game.run.enemies.duplicate():
		enemy.take_hit(999)
	for i in 180:
		await physics_frame
	game.run.pilot.camera.rotation = Vector3(-0.54, 0.04, 0)
	await _frame("remains")
	game.run.pilot.camera.rotation = Vector3.ZERO
	game._set_mode("pause")
	await _frame("pause")
	game._set_mode("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.run.facility.open_gate(1)
	game.run.phase = 6
	game.run.pilot.position = Vector3(0, 0, -35)
	await _frame("maintenance")
	game.run.pilot.position = Vector3(0, 0, -51.4)
	game.run.pilot.camera.rotation.y = 0.29
	await _frame("laboratory")
	game.run.pilot.position = Vector3(0, 0, -64.5)
	game.run.pilot.camera.rotation.y = -0.62
	await _frame("specimen")
	for enemy in game.run.enemies.duplicate():
		enemy.take_hit(999)
	game.run.phase = 9
	game.run.facility.open_gate(2)
	game.run.pilot.position = Vector3(0, 0, -79.8)
	game.run.pilot.camera.rotation = Vector3(0.08,-0.08,0)
	await _frame("cave_in")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	Input.parse_input_event(tab)
	await _frame("route_map")
	game.run.pilot.position = Vector3(0, 0, -105.5)
	game.run.pilot.camera.rotation = Vector3(0.08,0,0)
	await _frame("bridge_map")
	tab.pressed = false
	Input.parse_input_event(tab)
	await _frame("abyss")
	game.run.pilot.position = Vector3(0.94, -4, -130)
	game.run.pilot.camera.rotation = Vector3(-0.22,0.55,0)
	await _frame("causeway")
	for enemy in game.run.enemies.duplicate():
		enemy.take_hit(999)
	game.run.pilot.position = Vector3(0, -8, -155.5)
	game.run.pilot.camera.rotation = Vector3.ZERO
	await _frame("seal")
	game.run.interact()
	await _frame("resonance", 22)
	for i in 75:
		await physics_frame
	game.run.phase = 12
	game.run._spawn(2)
	game.run.pilot.position = Vector3(0, -8, -163)
	game.run.pilot.camera.rotation = Vector3.ZERO
	game.run.pilot.camera.rotation.x = 0.14
	await _frame("eclipse")
	game._set_mode("won")
	await _frame("statistics")
	print("Frame capture complete")
	game._quit()

func _frame(label: String, count := 12) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://builds/" + label + ".png")
	print(label, " ", image.get_size(), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if image.save_png(path) != OK:
		push_error("Couldn't save capture: " + path)
