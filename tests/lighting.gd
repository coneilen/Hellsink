extends SceneTree

## A/B the power cut from a locked camera, including the non-volumetric preset.
const Facility = preload("res://world/facility.gd")
const Pilot = preload("res://player/pilot.gd")
var world := Facility.new()

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	root.add_child(world)
	world.show_rooms(false)
	var pilot := Pilot.new()
	root.add_child(pilot)
	pilot.set_process_input(false)
	pilot.position = Vector3(0, 0.01, 3.9)
	await _snapshot("arrival-lit")
	world.rooms[0].trip()
	await _snapshot("arrival-emergency")
	world.set_quality(0)
	await _snapshot("arrival-performance")
	quit()

func _snapshot(label: String) -> void:
	for frame in 18:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://builds/" + label + ".png")
	if image.save_png(path) != OK: push_error(path)
