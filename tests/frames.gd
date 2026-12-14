extends SceneTree

## Capture actual Metal frames to the ignored builds/ folder for art review.
func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var game := preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.run.pilot.set_process_input(false)
	await _frame("title")
	game._set_mode("play")
	await _frame("airlock")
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
	await _frame("impact")
	game.run.pilot.camera.rotation = Vector3.ZERO
	game._set_mode("pause")
	await _frame("pause")
	game._set_mode("play")
	game.run.facility.open_gate(1)
	game.run.phase = 6
	game.run._spawn(2)
	game.run.pilot.position = Vector3(0, 0, -35)
	game.run.pilot.camera.rotation.x = 0.14
	await _frame("eclipse")
	game._set_mode("won")
	await _frame("statistics")
	print("Frame capture complete")
	game._quit()

func _frame(label: String) -> void:
	for i in 12:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://builds/" + label + ".png")
	print(label, " ", image.get_size(), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if image.save_png(path) != OK:
		push_error("Couldn't save capture: " + path)
