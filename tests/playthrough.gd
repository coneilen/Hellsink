extends SceneTree

## Continuous input-driven playthrough. Use --fixed-fps 30 for a rehearsal
## and add --write-movie for the full capture. Slow the whole simulation for
## the viewer in encounters; suit and enemies share the same clock.
const Game = preload("res://main.gd")
const Mission = preload("res://run.gd")
const Pilot = preload("res://player/pilot.gd")
var game: Game
var run: Mission
var pilot: Pilot
var used := {}
var _last_phase := -1
var _shot_at := 0.0
var _switch_at := 0.0
var _shift_at := 0.0
var _target: CharacterBody3D
var _next_strafe := 0.0
var _side := 1.0
var _repair := 0.0
var _next_report := 0.0
var _arc := false
var _well := 0.0
var _finished := false
var _pan := Vector2.ZERO

func _initialize() -> void:
	_play.call_deferred()

func _key(code: int, down: bool) -> void:
	# A desktop focus change releases keys even if the controller didn't.
	if Input.is_physical_key_pressed(code) == down: return
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap(code: int) -> void:
	_key(code,true)
	_key(code,false)

func _click(alt := false) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.pressed = down
		event.button_index = MOUSE_BUTTON_RIGHT if alt else MOUSE_BUTTON_LEFT
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _slot(index: int) -> void:
	if index != run.loadout.slot:
		_tap(KEY_1 + index if index < 9 else KEY_0)
		_switch_at = run.elapsed

func _stop() -> void:
	for code in [KEY_A,KEY_D,KEY_W,KEY_S,KEY_C]: _key(code,false)

func _step() -> void:
	await physics_frame
	var pace := 1.0 if run.enemies.is_empty() else 0.65
	Engine.time_scale = move_toward(Engine.time_scale, pace, 0.009)
	if run.loadout.primary_ready() < 1.0 or run.loadout.alt_ready() < 1.0:
		used[run.loadout.slot] = true
	if run.phase != _last_phase:
		_last_phase = run.phase
		print("%6.2fs   phase %02d   %d kills   HP %d + %d   %s" % [run.elapsed,run.phase,run.kills,run.health,run.armor,pilot.position])
	if not _finished and (game.mode == "dead" or run.elapsed > 430.0):
		_fail("Run ended early: " + game.mode)

func _fail(reason: String) -> void:
	if _finished: return
	_finished = true
	_stop()
	push_error("%s  phase %d; at %s, elapsed %.2f, enemies %d" % [reason,run.phase,pilot.position,run.elapsed,run.enemies.size()])
	quit(1)

func _look(point: Vector3, speed := 1.12) -> float:
	# Same angular input as mouse motion, but no dependency on the OS pointer.
	var diff := point - pilot.camera.global_position
	var yaw := atan2(-diff.x,-diff.z)
	var pitch := atan2(diff.y,Vector2(diff.x,diff.z).length())
	var error := Vector2(wrapf(pilot.rotation.y-yaw,-PI,PI),pilot.camera.rotation.x-pitch)
	var fighting := speed > 2.0
	var turn := (error * (0.20 if fighting else 0.046)).limit_length(speed * Engine.time_scale / 90.0)
	_pan = _pan.lerp(turn, 0.32 if fighting else 0.136)
	pilot._look(_pan)
	return error.length()

func _move(world_direction: Vector3) -> void:
	var local := pilot.basis.inverse() * world_direction.slide(Vector3.UP).normalized()
	_key(KEY_W, local.z < -0.38)
	_key(KEY_S, local.z > 0.38)
	_key(KEY_A, local.x < -0.38)
	_key(KEY_D, local.x > 0.38)

func _watch(point: Vector3, seconds: float, speed := 1.0) -> void:
	_stop()
	var until := run.elapsed + seconds
	while run.elapsed < until and game.mode == "play":
		_look(point,speed)
		await _step()

func _map(point: Vector3) -> void:
	_key(KEY_TAB,true)
	await _watch(point,3.9)
	_key(KEY_TAB,false)
	await _watch(point,0.8)

func _walk(x: float,z: float, gaze := Vector3.INF, fast := false) -> void:
	_stop()
	var started := run.elapsed
	var goal := Vector3(x,0,z)
	while game.mode == "play":
		var diff := (goal - pilot.position).slide(Vector3.UP)
		if diff.length() <= (0.54 if fast else 0.18): break
		if run.elapsed - started > 15.0:
			_fail("Blocked en route to %s" % goal)
			return
		var ahead := pilot.position + Vector3.UP*1.1 + diff.normalized()*6.8
		var look_error := _look(ahead if gaze == Vector3.INF else gaze, 1.65 if fast else 1.1)
		if fast or look_error < 0.54 or run.elapsed - started > 2.6:
			_key(KEY_C,not fast)
			_move(diff)
		else: _stop()
		await _step()
	_stop()
	for i in 9: await _step()

func _use(point: Vector3) -> void:
	await _watch(point,2.55)
	if run.prompt.is_empty():
		_fail("No console in reach")
		return
	_tap(KEY_E)
	await _watch(point,0.67 if run.enemies.size() > 0 else 1.45)

func _pick() -> CharacterBody3D:
	var eye := pilot.camera.global_position
	var best := INF
	var choice: CharacterBody3D
	for foe in run.enemies:
		var point := foe.position + Vector3.UP * foe.HEIGHT[foe.kind] * 0.55
		if not run._trace(eye,point,1).is_empty(): continue
		var diff := point - eye
		var score := diff.length() + 3.0 * (1.0 + diff.normalized().dot(pilot.camera.global_basis.z))
		if foe == _target: score -= 8.5
		if foe.is_boss(): score += 11.0 if run.enemies.size() >= 4 else 2.2
		if score < best:
			best = score
			choice = foe
	return choice

func _fight(plan: Array, area: String, base: Vector3) -> void:
	var start_kills := run.kills
	var start := run.elapsed
	var unseen := 0.0
	_next_strafe = 0.0
	_target = null
	while not run.enemies.is_empty() and game.mode == "play":
		await _step()
		if run.elapsed - start > 65:
			_fail("Encounter stalled in " + area)
			return
		if run.enemies.is_empty(): break
		var now := run.elapsed
		var wanted: int = plan[mini(plan.size()-1, run.kills-start_kills)]
		if area == "final" and now > _next_report:
			print("Finale %.1f   %d guards & boss  %.2f  HP %d + %d  slot %d" % [now, run.enemies.size(),run.boss_health(), run.health,run.armor,run.loadout.slot])
			_next_report = now + 4.0
		if _target != null and not _target in run.enemies:
			_target = null
			for i in (16 if area == "final" else 26): await _step()
			if run.enemies.is_empty() or not run.active: break
		_target = _pick()
		if _target == null:
			unseen += Engine.time_scale/90.0
			var search: Vector3 = run.enemies[0].position
			var toward := base - pilot.position
			if unseen > 1.3 or toward.slide(Vector3.UP).length() < 1.4: toward = search - pilot.position
			_look(search+Vector3.UP,2.3)
			_move(toward)
			continue
		unseen = 0
		var target: Vector3 = _target.position + Vector3.UP * _target.HEIGHT[_target.kind] * 0.56
		var range_m := pilot.camera.global_position.distance_to(target)
		var error := _look(target, 4.0 if area == "final" else 2.24)
		if area == "final" or area == "breach":
			if now > _next_strafe:
				_side *= -1
				_next_strafe = now + 1.12
			var offset := base - pilot.position
			var dir := pilot.basis.x * _side
			if offset.slide(Vector3.UP).length() > 7.4: dir = offset
			elif range_m < 4.0: dir += pilot.basis.z * 0.84
			_move(dir)
		elif area == "lab" and range_m > 8.0 and pilot.position.z > -62:
			_move(Vector3.FORWARD)
		else: _stop()
		if now > _shift_at and (area == "final" or run.enemies.size() >= 4):
			_tap(KEY_Q)
			_shift_at = now + 12.2
		if (run.health < 80 or (area == "final" and now-start > 3.1 and run.armor < 68)) and now > _repair:
			_slot(5)
			_repair = now + 14.5
		if run.loadout.slot == 5 and run.loadout.can_fire():
			_click()
			_click(true)
			# Let the input reach the suit before switching clears pending clicks.
			await _step()
			_slot(0)
			continue
		if now - _switch_at > 0.48 and wanted != run.loadout.slot: _slot(wanted)
		if not run.loadout.can_fire() or error > clampf(0.35 / range_m,0.032,0.26): continue
		if now < _shot_at: continue
		var action := run.loadout.slot
		if action == 9 and run.loadout.alt_ready() >= 1.0:
			_click(true)
			_shot_at = now + 0.52
			continue
		if action == 9 and run.loadout.alt_ready() < 1.0:
			_slot(0)
			plan[mini(plan.size()-1,run.kills-start_kills)] = 0
			continue
		if action == 2 and not _arc:
			_click(true)
			_arc = true
			_shot_at = now + 0.36
			continue
		if action == 3 and not run.fields.wells() and run.loadout.primary_ready() >= 1.0:
			_click()
			_well = now + minf(1.2,range_m/12.0)
			continue
		if action == 3 and run.fields.wells() and now >= _well: _click(true)
		if action == 4 and run.loadout.locked: _click(true)
		if action in [0,6,8] and run.loadout.alt_ready() >= 1.0 and now - start > 0.36: _click(true)
		elif run.loadout.primary_ready() >= 1.0: _click()
		if now - start > 8: plan.fill(0)
		_shot_at = now + (0.034 if area in ["final","breach"] else 0.21)
	_stop()
	for i in 15: await _step()

func _play() -> void:
	seed(26811)
	game = load("res://main.tscn").instantiate()
	game.session_only = true
	root.add_child(game)
	root.focus_exited.disconnect(game._lost_focus)
	run = game.run
	pilot = run.pilot
	for i in 180: await process_frame
	_tap(KEY_ENTER)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _watch(Vector3(0,1.85,-6),3.6)
	await _watch(Vector3(-2.1,0.7,5.35),3.25)
	await _walk(-1.85,5.05,Vector3(-2.1,0.7,5.35))
	await _watch(Vector3(-2.9,1.35,3.2),2.5)
	await _watch(Vector3(0,1.55,-6),2.55)
	await _walk(0,0.4)
	await _walk(0,-1.15,Vector3(0,1.03,-5.3))
	await _watch(Vector3(0,1.1,-5.2),2.15)
	await _walk(0,-4.23)
	await _use(Vector3(0,1.63,-6))
	await _watch(Vector3(0,1.84,-16),1.12)
	await _walk(0,-9.3,Vector3(0,1.2,-14.9))
	await _fight([0,1,1],"entry",Vector3(0,0,-13))
	await _watch(Vector3(0,6.2,-18),3.9)
	await _watch(Vector3(-7,1.1,-17),2.5)
	await _walk(-6.9,-15.5)
	await _use(Vector3(-7,1.05,-17))
	await _fight([2,2,6,6,0],"hall",Vector3(-6.7,0,-12))
	await _watch(Vector3(-3.3,0.05,-17.3),3.45)
	await _map(Vector3(0,0.16,-17.8))
	await _walk(-8.7,-15.3,Vector3(-8,1.5,-23))
	await _walk(-8.65,-23.65)
	await _walk(-1,-28.32,Vector3(0,1.5,-30))
	await _walk(8.62,-28.36,Vector3(9.5,0.76,-28.5))
	await _watch(Vector3(3.5,1.6,-22.5),3.15)
	await _walk(6.65,-28.41)
	await _walk(6.6,-11.6,Vector3(3.9,1.1,-9))
	await _walk(9.4,-11.55)
	await _watch(Vector3(9.42,4.8,-27.2),3.2)
	await _walk(9.4,-27.47,Vector3(9.4,4.81,-29))
	await _walk(5.4,-27.46,Vector3(0,5.24,-27.21))
	await _watch(Vector3(2,5.5,-26.59),2.05)
	await _watch(Vector3(0,1.1,-17.6),3.1)
	await _walk(-5.88,-27.41)
	await _use(Vector3(-6,5.16,-28.9))
	await _watch(Vector3(-1,0.25,-23.2),3.65)
	await _walk(-4.7,-23.2,Vector3(-1,0.25,-23.2))
	await _walk(0,-24.1)
	await _walk(0,-35.38,Vector3(0,1.4,-41))
	await _watch(Vector3(-0.26,1.45,-38.5),2.55)
	await _walk(0,-39.35,Vector3(0,1.92,-41.8))
	await _watch(Vector3(0,1.53,-42.2),5.15)
	while fmod(run.elapsed,4.0) > 0.23: await _step()
	await _walk(0,-47.65,Vector3(0,1.23,-53),true)
	await _watch(Vector3(0,1.4,-55),2.2)
	_slot(4)
	await _walk(0,-52.4)
	await _fight([4,8],"lab",Vector3(0,0,-62))
	await _watch(Vector3(-6.2,1.6,-59),3.45)
	await _walk(0,-59.6,Vector3(0,1.62,-63.5))
	await _watch(Vector3(0,1.56,-63.5),2.45)
	await _watch(Vector3(6,1.9,-64),2.6)
	await _walk(0,-69.92)
	await _watch(Vector3(5.9,1.74,-67),3.1)
	await _watch(Vector3(-6,1.3,-70),3.9)
	await _walk(-4.53,-69.92)
	await _use(Vector3(-6,1.11,-70))
	if not run.panel:
		_fail("Pressure control unavailable")
		return
	await _watch(Vector3(-6,1.11,-70),5.3)
	var levels := run.readings.duplicate()
	levels.sort()
	levels.reverse()
	for value in levels:
		_tap(KEY_1 + run.readings.find(value))
		await _watch(Vector3(-6,1.11,-70),1.9 if run.panel else 0.44)
	await _fight([8,8,0],"lab",Vector3(0,0,-66))
	await _watch(Vector3(0,1.5,-78),3.2)
	await _walk(0,-70)
	await _walk(0,-79.34)
	await _watch(Vector3(-1.8,1.45,-84.1),2.7)
	await _map(Vector3(1.6,1.23,-86))
	await _walk(1.9,-82)
	await _walk(1.9,-89)
	await _walk(-1.91,-93)
	await _walk(-1.91,-100)
	await _walk(0,-103.35,Vector3(0,2,-117))
	await _watch(Vector3(0,3,-112),2.2)
	await _watch(Vector3(0,2.8,-107.5),3.0)
	await _walk(0,-108,Vector3(0,-1.2,-115))
	await _watch(Vector3(0,-1.2,-115),2.6)
	await _map(Vector3(-0.9,-1.2,-115))
	await _walk(-0.93,-111.5)
	await _walk(-0.93,-121.23,Vector3(-0.9,-2.48,-126))
	await _walk(0.92,-124.83,Vector3(0.8,-4.5,-139))
	await _fight([3,0],"bridge",Vector3(0.95,-3,-124))
	await _watch(Vector3(0.92,-4.1,-130),2.25)
	await _walk(0.94,-134.3,Vector3(0.96,-5.8,-139))
	await _watch(Vector3(-9,4,-142),2.95)
	await _walk(-0.91,-137.33,Vector3(-0.91,-7,-147))
	await _walk(-0.91,-150,Vector3(-0.91,-8,-154))
	await _watch(Vector3(0,-5.9,-158),2.45)
	await _walk(0,-155.93)
	await _use(Vector3(0,-6.26,-158))
	await _watch(Vector3(0,-1.8,-184),3.8)
	_slot(8)
	await _walk(0,-163.18)
	await _fight([8,8,2,2,0,0],"breach",Vector3(0,-8,-165))
	await _walk(0,-164.35,Vector3(0,-0.5,-189),true)
	_slot(7)
	await _watch(Vector3(0,-7.45,-171),0.39)
	_click()
	await _watch(Vector3(0,-5,-179),0.48)
	_slot(9)
	while run.boss_phase == 0 and run.phase == 13:
		_look(Vector3(0,-3.0,-179))
		await _step()
	await _fight([9,0,0,0],"final",Vector3(0,-8,-173))
	if run.phase != 14:
		_fail("Extraction still closed")
		return
	await _watch(Vector3(0,-5.1,-183),4.45)
	await _walk(0,-175)
	await _walk(0,-181.34)
	await _walk(-6,-181.32,Vector3(-6,-7.4,-180.9))
	await _walk(-0.35,-183.16)
	await _watch(Vector3(0,0,-190),3.6)
	await _walk(0,-188.47)
	await _watch(Vector3(0,-6.4,-190),2.3)
	_tap(KEY_E)
	for i in 210: await process_frame
	_finished = true
	print("PLAYTHROUGH ", game.mode, " | ",run.elapsed,"s | kills ",run.kills,"/",run.total," | secrets ",run.secrets," | frights ",run.frights.count," | hazard hits ",run.hazards.hits," | slots ",used.keys())
	if game.mode != "won" or run.kills != run.total or used.size() < 5:
		quit(1)
	else: game._quit()
