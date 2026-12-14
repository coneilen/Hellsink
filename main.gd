extends Node3D

const Run = preload("res://run.gd")
const Loadout = preload("res://player/loadout.gd")
const Overlay = preload("res://ui/overlay.gd")
const Automap = preload("res://ui/automap.gd")
const CONFIG := "user://hellsink.cfg"
const QUALITY := ["Performance", "High", "Ultra"]
# One real submission per new material family while the title covers the view.
const DESCENT_VIEWS := [Vector3(0, 1.62, -34), Vector3(0, 1.62, -52), Vector3(0, 1.62, -80), Vector3(0, 1.62, -106)]

var run: Run
var menu_camera := Camera3D.new()
var hud := Overlay.new()
var _curtain := ColorRect.new()
var _prime_frames := 0
var map := Automap.new()
var config := ConfigFile.new()
var mode := "title"
var sensitivity := 0.002
var quality := 1
var show_fps := false
var closing := false
var checkpoint: Dictionary = {}
var session_only := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	if not session_only and config.load(CONFIG) == OK:
		sensitivity = clampf(config.get_value("settings", "sensitivity", sensitivity), 0.0004, 0.008)
		quality = clampi(config.get_value("settings", "quality", quality), 0, 2)
		checkpoint = config.get_value("mission", "checkpoint", {})
	var layer := CanvasLayer.new()
	add_child(layer)
	var film := ColorRect.new()
	var stock := ShaderMaterial.new()
	stock.shader = preload("res://ui/film.gdshader")
	film.material = stock
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(film)
	film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.color = Color("090909")
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.hide()
	add_child(menu_camera)
	menu_camera.fov = 62
	_new_run()
	_set_mode("title")
	get_window().focus_exited.connect(_lost_focus)
	get_window().size_changed.connect(_resize)
	if DisplayServer.get_name() != "headless":
		# Exercise the actual viewport's skinned, shadow and hall pipelines behind
		# the title before the player gets to the first airlock. No extra viewport.
		_curtain.show()
		run.preview_hall(true)
		menu_camera.position = Vector3(0, 1.65, -8.2)
		menu_camera.look_at(Vector3(0, 2.7, -18))
		_prime_frames = 5 + DESCENT_VIEWS.size()
		RenderingServer.frame_post_draw.connect(_primed_frame)
		print("HELLSINK / ", RenderingServer.get_current_rendering_driver_name(), " / ", RenderingServer.get_video_adapter_name())

func _primed_frame() -> void:
	_prime_frames -= 1
	if _prime_frames == 0:
		_end_preview()
	elif _prime_frames <= DESCENT_VIEWS.size():
		var index := DESCENT_VIEWS.size() - _prime_frames
		run.facility.rooms[2 + index].show()
		menu_camera.position = DESCENT_VIEWS[index]
		menu_camera.rotation = Vector3.ZERO

func _end_preview() -> void:
	_prime_frames = 0
	RenderingServer.frame_post_draw.disconnect(_primed_frame)
	run.preview_hall(false)
	run.facility.show_rooms(mode == "title")
	_curtain.hide()

func _new_run(restore := false) -> void:
	if is_instance_valid(run):
		run.audio.shutdown()
		remove_child(run)
		run.queue_free()
	run = Run.new()
	add_child(run)
	run.audio.process_mode = PROCESS_MODE_ALWAYS
	run.pilot.sensitivity = sensitivity
	run.facility.set_quality(quality)
	run.finished.connect(_finish)
	run.checkpoint_reached.connect(_save_checkpoint)
	if restore and not checkpoint.is_empty():
		run.resume_checkpoint(checkpoint)

func _resize() -> void:
	run.facility.set_quality(quality)

func _save_checkpoint(data: Dictionary) -> void:
	checkpoint = data
	config.set_value("mission", "checkpoint", data)
	_save()

func _save() -> void:
	if session_only: return
	config.set_value("settings", "quality", quality)
	config.set_value("settings", "sensitivity", sensitivity)
	if config.save(CONFIG) != OK:
		push_warning("Couldn't save settings to user data.")

func _finish(won: bool) -> void:
	if won:
		_save_checkpoint({})
	_set_mode("won" if won else "dead")

func _lost_focus() -> void:
	if mode == "play":
		_set_mode("pause")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_quit()

func _quit() -> void:
	if closing: return
	closing = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	run.audio.shutdown()
	# Let the mixer retire its playback references before the tree exits.
	await get_tree().create_timer(0.12, true).timeout
	get_tree().quit()

func _set_mode(next: String) -> void:
	if _prime_frames > 0:
		_end_preview()
	mode = next
	run.active = mode == "play"
	run.pilot.visible = mode != "title"
	run.facility.show_rooms(mode == "title")
	get_tree().paused = not run.active
	if run.active:
		run.pilot.capture_pointer()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if mode == "title":
		menu_camera.make_current()
	elif run.fields.guiding():
		run.fields.drone.make_current()
	else:
		run.pilot.camera.make_current()

func _process(_dt: float) -> void:
	map.visible = run.active and (Input.is_physical_key_pressed(KEY_TAB) or run.pilot.map_held())
	if map.visible:
		map.refresh(run)
	if mode == "title" and _prime_frames == 0:
		var t := Time.get_ticks_msec() * 0.00022
		menu_camera.position = Run.Facility.OFFSET + Vector3(-2.8 + sin(t), 2.2 + 0.24 * cos(t), -44.0)
		menu_camera.look_at(Run.Facility.OFFSET + Vector3(-8.5, 6.4, -62.0))
	var loadout := run.loadout
	var slot := loadout.slot
	var contacts: Array[Vector2] = []
	if loadout.scan_left > 0:
		var view := get_viewport().get_camera_3d()
		for foe in run.enemies:
			var point := foe.position + Vector3.UP * foe.HEIGHT[foe.kind]
			if not view.is_position_behind(point):
				contacts.append(view.unproject_position(point) / get_viewport().get_visible_rect().size)
	hud.update_view({
		"mode": mode, "health": run.health, "armor": run.armor, "dash": run.pilot.dash_ready,
		"shift": 1.0 - run.shift_cd / Run.SHIFT_CD, "slot": slot, "slot_name": Loadout.NAMES[slot],
		"accent": Loadout.COLORS[slot], "primary": Loadout.PRIMARY[slot], "secondary": Loadout.SECONDARY[slot],
		"primary_ready": loadout.primary_ready(), "alt_ready": loadout.alt_ready(), "switch_left": loadout.switch_left,
		"boss_hp": run.boss_health(), "boss_phase": run.boss_phase, "scan_left": loadout.scan_left,
		"shield_left": loadout.shield_left, "guiding": run.fields.guiding(), "contacts": contacts, "special": loadout.hint(),
		"kick": loadout.kick, "stored": loadout.stored(), "locked": loadout.locked,
		"panel": run.panel, "levels": run.readings, "drained": run.drained, "cell": run.selected_cell, "panel_error": run.panel_error,
		"objective": run.objective, "prompt": run.prompt, "toast": run.toast if run.toast_left > 0 else "",
		"hurt": run.hurt, "hit": run.hit, "kills": run.kills, "total": run.total, "secrets": run.secrets,
		"time": run.elapsed, "fps": Engine.get_frames_per_second() if show_fps else 0,
		"sensitivity": sensitivity, "quality": QUALITY[quality], "checkpoint": not checkpoint.is_empty()
	})

func _input(event: InputEvent) -> void:
	if closing or not event.is_pressed() or event.is_echo(): return
	var key: int = event.keycode if event is InputEventKey else KEY_NONE
	var mouse: int = event.button_index if event is InputEventMouseButton else MOUSE_BUTTON_NONE
	var pad: int = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	var accept := key in [KEY_ENTER, KEY_KP_ENTER] or pad == JOY_BUTTON_A
	var pause := key == KEY_ESCAPE or pad == JOY_BUTTON_START
	if key == KEY_F3:
		show_fps = not show_fps
	if key == KEY_F11:
		var full := get_window().mode == Window.MODE_FULLSCREEN
		get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
	match mode:
		"title":
			if key == KEY_C and not checkpoint.is_empty():
				run.resume_checkpoint(checkpoint)
				_set_mode("play")
			elif accept or mouse == MOUSE_BUTTON_LEFT or pad == JOY_BUTTON_START:
				_save_checkpoint({})
				_set_mode("play")
			elif key == KEY_ESCAPE:
				_quit()
		"play":
			if run.panel:
				if key >= KEY_1 and key <= KEY_3: run.drain_cell(key - KEY_1)
				elif key == KEY_LEFT or pad == JOY_BUTTON_DPAD_LEFT: run.selected_cell = wrapi(run.selected_cell-1,0,3)
				elif key == KEY_RIGHT or pad == JOY_BUTTON_DPAD_RIGHT: run.selected_cell = wrapi(run.selected_cell+1,0,3)
				elif key == KEY_E or pad == JOY_BUTTON_X or accept: run.drain_cell(run.selected_cell)
				elif pause or pad == JOY_BUTTON_B: run.panel = false
			elif pause: _set_mode("pause")
			elif key >= KEY_1 and key <= KEY_9: run.loadout.select(key - KEY_1)
			elif key == KEY_0: run.loadout.select(9)
			elif mouse == MOUSE_BUTTON_WHEEL_UP or pad == JOY_BUTTON_DPAD_LEFT: run.loadout.select(run.loadout.slot - 1)
			elif mouse == MOUSE_BUTTON_WHEEL_DOWN or pad == JOY_BUTTON_DPAD_RIGHT: run.loadout.select(run.loadout.slot + 1)
			elif key == KEY_R or pad == JOY_BUTTON_Y: run.loadout.select(run.loadout.previous)
			elif key == KEY_E or pad == JOY_BUTTON_X: run.interact_requested = true
			elif key == KEY_Q or pad == JOY_BUTTON_RIGHT_SHOULDER: run.shift()
			elif mouse == MOUSE_BUTTON_RIGHT: run.burst_requested = true
			elif mouse == MOUSE_BUTTON_LEFT: run.pulse_requested = true
		"pause":
			if pause or accept: _set_mode("play")
			elif key == KEY_R:
				_save_checkpoint({})
				_new_run()
				_set_mode("play")
			elif key == KEY_Q: _quit()
			elif key == KEY_F:
				quality = (quality + 1) % QUALITY.size()
				_resize()
				_save()
			elif key in [KEY_MINUS, KEY_EQUAL, KEY_PLUS, KEY_KP_ADD, KEY_KP_SUBTRACT]:
				var change := -0.0002 if key in [KEY_MINUS, KEY_KP_SUBTRACT] else 0.0002
				sensitivity = clampf(sensitivity + change, 0.0004, 0.008)
				run.pilot.sensitivity = sensitivity
				_save()
		"won", "dead":
			if accept:
				_new_run(mode == "dead")
				_set_mode("play")
			elif key == KEY_ESCAPE:
				_new_run()
				_set_mode("title")
