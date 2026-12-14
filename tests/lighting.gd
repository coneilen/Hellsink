extends SceneTree

## A/B the power cut, then compare the same forearm under two world lights.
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
	for i in 55: await RenderingServer.frame_post_draw
	pilot.set_process(false)
	await _snapshot("arrival-lit")
	world.rooms[0].trip()
	await _snapshot("arrival-emergency")
	world.set_quality(0)
	await _snapshot("arrival-performance")
	# Isolate the material response from moving scenery and HUD. No view-only
	# light layer: the source is a normal room-space lamp above the left elbow.
	world.hide()
	await _snapshot("suit-shadow")
	var dark := _sample()
	var lamp := OmniLight3D.new()
	lamp.position = pilot.camera.global_position + Vector3(-0.65, 0.75, -0.3)
	lamp.omni_range = 3.0
	lamp.light_energy = 3.4
	root.add_child(lamp)
	lamp.light_color = Color("ff4817")
	await _snapshot("suit-amber")
	var warm := _sample()
	lamp.light_color = Color("368cff")
	await _snapshot("suit-blue")
	var cool := _sample()
	print("Mean suit RGB: shadow ", dark, " | amber ", warm, " | blue ", cool)
	var lit := warm.r > dark.r + 0.05 and cool.b > dark.b + 0.05
	if not lit or warm.r <= warm.b or cool.b <= cool.r:
		push_error("Forearm did not follow room color and intensity")
		quit(1)
	else:
		quit()

func _sample() -> Color:
	var frame := root.get_texture().get_image()
	var w := frame.get_width()
	var h := frame.get_height()
	var patch := frame.get_region(Rect2i(int(0.39*w), int(0.83*h), int(0.074*w), int(0.083*h)))
	patch.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	return patch.get_pixel(0, 0)

func _snapshot(label: String) -> void:
	for frame in 18:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://builds/" + label + ".png")
	if image.save_png(path) != OK: push_error(path)
