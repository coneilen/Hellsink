extends SceneTree

## Side-by-side creature animation and material check under the reactor lights.
const Hall = preload("res://world/hall.gd")
const CreatureSkin = preload("res://creatures/skin.gd")
var cast: Array[CreatureSkin] = []

func _initialize() -> void:
	_setup.call_deferred()

func _setup() -> void:
	var hall := Hall.new()
	root.add_child(hall)
	hall.build()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1.15, -11)
	camera.fov = 47
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("575b54")
	env.ambient_light_energy = 0.45
	env.glow_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	camera.environment = env
	var key := OmniLight3D.new()
	key.position = Vector3(-1, 2.7, -12)
	key.light_color = Color("cdd5b9")
	key.light_energy = 2.8
	key.omni_range = 8.0
	root.add_child(key)
	for kind in 3:
		var skin := CreatureSkin.new()
		root.add_child(skin)
		skin.position = Vector3((kind - 1) * 2.25, 0, -15.8)
		skin.rotation.y = PI + (kind - 1) * 0.25
		skin.build(kind)
		cast.append(skin)
	for frame in 24:
		for skin in cast:
			skin.animate(frame / 30.0, 0.5, 0.2, 0.0)
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	quit(image.save_png(ProjectSettings.globalize_path("res://builds/gallery.png")))
