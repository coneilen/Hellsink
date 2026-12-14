extends SceneTree

## Side-by-side creature animation and material check under the reactor lights.
const Hall = preload("res://world/hall.gd")
const Props = preload("res://world/props.gd")
const CreatureSkin = preload("res://creatures/skin.gd")
var cast: Array[CreatureSkin] = []
var failed := false

func _initialize() -> void:
	_setup.call_deferred()

func _setup() -> void:
	var hall := Hall.new()
	root.add_child(hall)
	hall.build()
	var props := Props.new()
	root.add_child(props)
	props.gate(-30, "PROCESSING")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1.15, -11)
	camera.fov = 44
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("575b54")
	env.ambient_light_energy = 0.45
	env.glow_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	camera.environment = env
	var key := OmniLight3D.new()
	key.position = Vector3(-1, 3.1, -12.55)
	key.light_color = Color("cdd5b9")
	key.light_energy = 3.1
	key.shadow_enabled = true
	key.omni_range = 8.0
	root.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(1, 3, -17.2)
	rim.light_color = Color("ff633a")
	rim.light_energy = 5.0
	rim.omni_range = 6.0
	root.add_child(rim)
	for kind in 3:
		var skin := CreatureSkin.new()
		root.add_child(skin)
		skin.position = Vector3((kind - 1) * 2.06, 0, -15.8 if kind != 1 else -14.75)
		skin.rotation.y = PI - (kind - 1) * 0.31 + (0.45 if kind == 1 else 0.0)
		skin.build(kind)
		cast.append(skin)
	for frame in 24:
		for skin in cast:
			skin.animate(frame / 30.0, 0.5, 0.2, 0.0)
		await RenderingServer.frame_post_draw
	_save("gallery")
	for skin in cast: skin.hide()
	for kind in range(3, 6):
		var newcomer := CreatureSkin.new()
		root.add_child(newcomer)
		newcomer.position = Vector3((kind - 4) * 2.21, 0, -15.9 if kind != 4 else -15.25)
		newcomer.rotation.y = PI - (kind - 4) * 0.25 + (0.44 if kind == 4 else 0.0)
		newcomer.build(kind)
		cast.append(newcomer)
	camera.fov = 50
	for frame in 20:
		for i in range(3,6): cast[i].animate(frame / 30.0, 0.25, 0.12, 0.0)
		await RenderingServer.frame_post_draw
	_save("vanguard")
	camera.fov = 44
	# Bring the camera down to eye level with each creature. Capture a second
	# pose from the side to expose disconnected limbs and jaw intersections.
	for i in cast.size():
		var model := cast[i]
		for creature in cast:
			creature.visible = creature == model
		var focus: Vector3 = model.position + Vector3.UP * [1.56, 0.62, 1.78, 1.72, 0.76, 1.83][i]
		var species: String = ["hollow", "skitter", "cantor", "lancer", "brood", "wraith"][i]
		for angle: float in [0.0, 1.16]:
			var offset := Vector3(0, 0.06, 2.0).rotated(Vector3.UP, angle)
			camera.position = focus + offset
			camera.look_at(focus)
			model.rotation.y = PI + 0.12
			key.position = focus + Vector3(-0.8, 1.05, 1.7)
			key.light_energy = 1.72
			rim.position = focus + Vector3(1, 0.9, -1.1)
			for frame in 12:
				model.animate(0.6 + frame / 60.0, 0.22, 0.76 if angle else 0.08, 0.0)
				await RenderingServer.frame_post_draw
			_save(species + ("_profile" if angle else "_portrait"))
	quit(1 if failed else 0)

func _save(label: String) -> void:
	var image := root.get_texture().get_image()
	if image.save_png(ProjectSettings.globalize_path("res://builds/" + label + ".png")) != OK:
		failed = true
