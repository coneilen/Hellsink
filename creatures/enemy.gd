extends CharacterBody3D

signal fallen(at: Vector3, skin: Node3D, impulse: Vector3)
signal harm(amount: int)
signal orb(origin: Vector3, direction: Vector3)
signal missile(origin: Vector3, direction: Vector3, style: int)
signal hazard(at: Vector3, radius: float, delay: float, damage: int, style: int)
signal sound(id: String, at: Vector3)

const HOLLOW := 0
const SKITTER := 1
const CANTOR := 2
const LANCER := 3
const BROOD := 4
const WRAITH := 5
const REGENT := 6

enum Attack { NONE, SWIPE, RUSH, FAN, MARK, VOLLEY, SPORES, VENOM, BOLTS, WAVE, SLAM }
enum Style { RED, THORN, TOXIN, CYAN, MOLTEN }

# Feet are the origin, including on the hovering rigs.
const HEIGHT: Array[float] = [1.95, 1.1, 2.3, 2.35, 1.55, 2.5, 6.25]
const RADIUS: Array[float] = [0.39, 0.35, 0.48, 0.49, 0.65, 0.52, 1.5]
const HEALTH: Array[int] = [66, 44, 132, 124, 112, 158, 2100]
const SPEED: Array[float] = [4.5, 6.7, 3.6, 3.9, 4.2, 5.4, 3.5]
const REACH: Array[float] = [1.85, 1.55, 2.05, 2.3, 2.1, 2.55, 5.0]
const DAMAGE: Array[int] = [18, 12, 22, 18, 16, 21, 34]
const SWING_TIME: Array[float] = [0.54, 0.46, 0.6, 0.65, 0.56, 0.62, 0.85]
const CAST_TIME := 0.92
const RANGE: Array[float] = [9.0, 7.0, 26.0, 32.0, 18.0, 28.0, 43.0]
const TINT: Array[Color] = [Color("ff592b"), Color("ffae38"), Color("ff294c"),
	Color("bf69ff"), Color("98ff35"), Color("36f1ff"), Color("ff7524")]

var kind: int
var slow: float = 1.0
var stir_after := 0.0

var _skin = preload("res://creatures/skin.gd").new()
var _tell := preload("res://creatures/tells.gd").new()
var _target: CharacterBody3D
var _hp: int
var _time := 0.0
var _hurt := 0.0
var _stasis := 0.0
var _phase := 0
var _cycle := 0
var _attack := Attack.NONE
var _windup := 0.0
var _duration := 0.0
var _cooldown := 0.0
var _recover := 0.0
var _next_shot := 0.0
var _shot := 0
var _rush_length := 0.0
var _rush_left := 0.0
var _rush_speed := 0.0
var _rush_hit := false
var _last_slam := false
var _aim := Vector3.FORWARD
var _side := 1.0
var _stride := Vector3.ZERO
var _momentum := Vector3.ZERO
var _fall_speed := 0.0
var _wall := Vector3.ZERO
var _bypass := Vector3.ZERO
var _wall_time := 0.0


func setup(type: int, target: CharacterBody3D) -> void:
	kind = type
	_target = target
	_hp = HEALTH[kind]
	_side = -1.0 if randf() < 0.5 else 1.0
	_cooldown = randf_range(0.45, 0.9)
	collision_layer = 4
	collision_mask = 1 | 4
	floor_snap_length = 0.3
	floor_constant_speed = true

	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS[kind]
	capsule.height = HEIGHT[kind]
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = capsule.height * 0.5
	add_child(collider)
	add_child(_skin)
	_skin.build(kind)
	add_child(_tell)
	_face(_target.global_position - global_position)


func health_fraction() -> float:
	return clampf(float(_hp) / HEALTH[kind], 0.0, 1.0)


func is_boss() -> bool:
	return kind == REGENT


func inflict_stasis(seconds: float) -> void:
	if _hp <= 0 or seconds <= 0.0:
		return
	_stasis = maxf(_stasis, seconds * (0.55 if is_boss() else 1.0))
	if not is_boss():
		# Interrupt the attack entirely; thawing never releases a stored hit.
		_finish(0.45)
		_stride = Vector3.ZERO
	_skin.set_frost(0.55 if is_boss() else 1.0)


func displace(impulse: Vector3) -> void:
	var weight := 0.12 if is_boss() else 1.0
	_momentum = (_momentum + impulse.slide(Vector3.UP) * weight).limit_length(13.0)

func take_hit(amount: int, impulse := Vector3.ZERO) -> void:
	if _hp <= 0 or amount <= 0:
		return
	_hp -= amount
	stir_after = 0.0
	_hurt = 1.0
	if impulse.length_squared() > 8.0: displace(impulse)
	if _hp <= 0:
		collision_layer = 0
		collision_mask = 0
		_tell.hide()
		fallen.emit(global_position, _skin, impulse)
		queue_free()


func _physics_process(delta: float) -> void:
	if _hp <= 0:
		return
	var rate := clampf(slow, 0.0, 1.0)
	if _stasis > 0.0:
		_stasis = maxf(0.0, _stasis - delta)
		var frost := minf(1.0, _stasis * 4.0)
		_skin.set_frost(frost * (0.55 if is_boss() else 1.0))
		rate *= 0.55 if is_boss() else 0.0
	var step := delta * rate
	_time += step
	if stir_after > 0.0:
		_skin.animate(_time, 0.0, 0.0, 0.0)
		stir_after -= step
		if stir_after <= 0.0:
			sound.emit("roar" if is_boss() else "breath", _origin())
		return
	if step <= 0.0:
		velocity = _momentum
		if not _momentum.is_zero_approx(): move_and_slide()
		_momentum = _momentum.move_toward(Vector3.ZERO, delta * 18.0)
		_skin.animate(_time, 0.0, _windup, _hurt)
		return
	_hurt = maxf(0.0, _hurt - step * 5.5)
	_cooldown = maxf(0.0, _cooldown - step)
	_recover = maxf(0.0, _recover - step)
	_wall_time = maxf(0.0, _wall_time - step)
	var heading := Vector3.ZERO
	if is_instance_valid(_target):
		heading = _think(step)
	elif _attack != Attack.NONE:
		_finish(0.5)

	var speed: float = SPEED[kind]
	if _rush_left > 0.0:
		_stride = _aim * minf(_rush_speed, _rush_left / step)
	elif _attack != Attack.NONE or _recover > 0.0:
		_stride = Vector3.ZERO
	else:
		if _wall_time > 0.0 and heading.dot(_wall) < -0.1:
			# Press lightly into the face until we clear its edge.
			heading = (_bypass - _wall * 0.18).normalized() * heading.length()
		_stride = _stride.move_toward(heading * speed, step * 32.0)
	# Keep the creature's face outside the helmet even when it completes a
	# charge. The pilot can still dash past without being pinned by the pack.
	if is_instance_valid(_target) and absf(position.y - _target.position.y) < 1.3:
		var away := (global_position - _target.global_position).slide(Vector3.UP)
		var gap := away.length()
		var clearance := RADIUS[kind] + (0.94 if kind == SKITTER or kind == BROOD else 0.65)
		if gap < clearance and gap > 0.001 and (_rush_left <= 0 or _rush_hit):
			var normal := away / gap
			_stride = _stride.slide(normal) + normal * minf(4.0, (clearance - gap) * 15.0)
			if _rush_left > 0 and _rush_hit: _finish(1.65, 0.78)
	if is_on_floor() and _fall_speed < 0.0:
		_fall_speed = 0.0
	if is_on_ceiling():
		_fall_speed = minf(0.0, _fall_speed)
	_fall_speed -= 24.0 * step
	velocity = (_stride + Vector3.UP * _fall_speed + _momentum) * rate
	_momentum = _momentum.move_toward(Vector3.ZERO, step * 18.0)
	move_and_slide()
	if _rush_left > 0.0:
		_rush_contact(step)
	else:
		_remember_wall(heading)

	var travel := get_position_delta().slide(Vector3.UP).length()
	var moving := clampf(travel / maxf(speed * step, 0.0001), 0.0, 1.0)
	if kind == CANTOR:
		_skin.position.y = 0.09 + sin(_time * 2.8) * 0.08
	elif kind == WRAITH:
		_skin.position.y = 0.24 + sin(_time * 3.4) * 0.13
	_skin.animate(_time, moving, _windup, _hurt)


func _think(step: float) -> Vector3:
	if _rush_left > 0.0 or _recover > 0.0:
		return Vector3.ZERO
	var offset := _target.global_position - global_position
	var flat := offset.slide(Vector3.UP)
	var distance := flat.length()
	var toward := flat.normalized()
	var in_range := _attack != Attack.NONE or distance <= RANGE[kind]
	var clear := in_range and _can_see(_target.global_position + Vector3.UP)
	if _attack != Attack.NONE:
		_advance_attack(step, clear, toward, distance)
		return Vector3.ZERO

	_face(toward)
	if is_boss():
		# Change patterns between attacks, never shorten a tell already in play.
		var phase := 2 if _hp * 3 <= HEALTH[kind] else (1 if _hp * 3 <= 2 * HEALTH[kind] else 0)
		if phase != _phase:
			_phase = phase
			_cycle = 0
			_cooldown = maxf(_cooldown, 0.85)
	if clear and _cooldown <= 0.0:
		var attack := _choose_attack(distance, offset.y)
		if attack != Attack.NONE:
			_begin(attack, toward, distance)
			return Vector3.ZERO

	var lateral := Vector3.UP.cross(toward) * _side
	if clear and kind in [CANTOR, LANCER, WRAITH]:
		var spacing := 13.0 if kind == LANCER else (8.0 if kind == WRAITH else 10.0)
		var approach := clampf((distance - spacing) * 0.35, -1.0, 1.0)
		return (toward * approach + lateral * 0.65).limit_length()
	if is_boss():
		return toward * clampf(distance - 2.4, 0.0, 1.0) * (1.0 + 0.15 * _phase)
	if kind == SKITTER:
		if _cooldown > 0.65 and distance < 3.0:
			return (lateral - toward * 0.5).normalized()
		var flank := clampf((distance - 2.0) * 0.32, 0.0, 0.85)
		return (toward + lateral * flank).normalized()
	return toward * clampf(distance - 0.85, 0.0, 1.0)


func _origin() -> Vector3:
	return global_position + Vector3.UP * (HEIGHT[kind] * 0.65)


func _trace(start: Vector3, end: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(start, end, 1)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _can_see(point: Vector3) -> bool:
	return _trace(_origin(), point).is_empty()


func _choose_attack(distance: float, elevation: float) -> Attack:
	if is_boss():
		if distance < REACH[kind] and not _last_slam:
			return Attack.SLAM
		return Attack.MARK if _cycle % 2 == 0 or distance < 3.5 else Attack.WAVE
	if distance <= REACH[kind] and absf(elevation) < 1.25:
		return Attack.SWIPE
	match kind:
		HOLLOW, SKITTER:
			if distance > REACH[kind] + 0.7 and absf(elevation) < 0.7 and is_on_floor():
				return Attack.RUSH
		CANTOR:
			return Attack.FAN if _cycle % 2 == 0 else Attack.MARK
		LANCER:
			return Attack.VOLLEY
		BROOD:
			return Attack.SPORES if _cycle % 2 == 0 else Attack.VENOM
		WRAITH:
			if _cycle % 2 == 0 and distance < 13.0 and absf(elevation) < 0.85:
				return Attack.RUSH
			return Attack.BOLTS
	return Attack.NONE


func _begin(attack: Attack, toward: Vector3, distance: float) -> void:
	_attack = attack
	_aim = toward if not toward.is_zero_approx() else -global_basis.z
	_windup = 0.01
	_shot = 0
	_wall_time = 0.0
	_duration = CAST_TIME
	var cue := "warn"
	_rush_length = 0.0
	var half_width := 0.0
	match attack:
		Attack.SWIPE:
			_duration = SWING_TIME[kind]
		Attack.RUSH:
			cue = "shriek" if kind != HOLLOW else "breath"
			_duration = 0.68 if kind == SKITTER else 0.88
			_rush_length = distance + (2.3 if kind == WRAITH else 1.1)
			# Don't draw a rush past the back wall of a corridor.
			var start := global_position + Vector3.UP * 0.4
			var hit := _trace(start, start + _aim * _rush_length)
			if not hit.is_empty():
				_rush_length = start.distance_to(hit.position)
			half_width = _rush_width()
		Attack.MARK, Attack.SPORES:
			cue = "knell" if attack == Attack.MARK else "breath"
			_duration = 0.82
		Attack.VOLLEY:
			_duration = 1.05
		Attack.BOLTS:
			cue = "shriek"
		Attack.WAVE:
			cue = "roar"
			_duration = 1.25 - 0.1 * _phase
		Attack.SLAM:
			cue = "rush"
			_duration = SWING_TIME[kind]
	_tell.begin(TINT[kind], HEIGHT[kind] * 0.65, _rush_length, half_width, attack == Attack.WAVE,
		kind == WRAITH and attack in [Attack.RUSH, Attack.SWIPE])
	sound.emit(cue, _origin())


func _advance_attack(step: float, clear: bool, toward: Vector3, distance: float) -> void:
	if _shot > 0:
		_next_shot -= step
		_windup = 1.0 - 0.55 * maxf(0.0, _next_shot) / _duration
		_tell.charge(_windup)
		if _next_shot > 0.0:
			return
	else:
		# Swings and rushes lock on the first frame. Even the fast needles
		# give the player half a second to leave the line before the first shot.
		if clear and _windup < 0.5 and _attack not in [Attack.SWIPE, Attack.RUSH, Attack.SLAM]:
			_aim = _origin().direction_to(_target.global_position + Vector3.UP)
			_face(_aim)
			if _attack == Attack.VOLLEY:
				_tell.sight(_origin().distance_to(_target.global_position + Vector3.UP), _aim.y)
		_windup = minf(1.0, _windup + step / _duration)
		_tell.charge(_windup)
		if _windup < 1.0:
			return
	if not clear:
		_finish(0.85)
		return
	match _attack:
		Attack.SWIPE:
			var level := absf(_target.global_position.y - global_position.y) < 1.25
			if level and distance <= REACH[kind] and (_aim.dot(toward) > 0.35 or distance < 0.35):
				harm.emit(DAMAGE[kind])
			_finish(1.1)
		Attack.RUSH:
			if _rush_length < RADIUS[kind]:
				_finish(0.85)
				return
			_rush_left = _rush_length
			_rush_hit = false
			_windup = 0.0
			_rush_speed = 21.0 if kind == WRAITH else 14.0
			if kind == SKITTER:
				# A ballistic bound ending at the marked point, under normal gravity.
				_rush_speed = _rush_left / 0.48
				_fall_speed = 5.76
			_tell.launch(kind == WRAITH)
			sound.emit("rush", _origin())
			_cycle += 1
		Attack.SLAM:
			_last_slam = true
			_ground_mark(global_position, 5.8 + 0.35 * _phase, 1.12, DAMAGE[kind], Style.MOLTEN)
			_finish(1.95, 1.25)
		Attack.MARK, Attack.SPORES:
			_cast_marks(_target.global_position, toward)
			_last_slam = false
			_cycle += 1
			_finish(1.85 - 0.3 * _phase)
		_:
			_fire(distance)


func _rush_width() -> float:
	return 1.28 if kind == WRAITH else (0.85 if kind == SKITTER else 1.0)


func _rush_contact(step: float) -> void:
	_rush_left = maxf(0.0, _rush_left - step * _rush_speed)
	var offset := _target.global_position - global_position
	var close := absf(offset.y) < 1.1 and offset.slide(Vector3.UP).length() <= _rush_width()
	if close and not _rush_hit and _can_see(_target.global_position + Vector3.UP):
		_rush_hit = true
		harm.emit(DAMAGE[kind] + 4)
		if kind != WRAITH:
			_finish(1.65, 0.58)
			return
	if is_on_wall() or _rush_left <= 0.0:
		# The wall bypass used for pursuit must never bend a committed rush.
		_finish(1.65, 0.78)


func _fire(distance: float) -> void:
	# Stepping through a volley into the caster's space cuts it short.
	if distance < (2.8 if is_boss() else 1.35):
		_finish(1.0)
		return
	var origin := _origin()
	match _attack:
		Attack.FAN:
			for i in range(-2, 3):
				orb.emit(origin, _aim.rotated(Vector3.UP, 0.17 * i))
		Attack.VOLLEY:
			if _shot == 0: sound.emit("thorn", origin)
			var yaw := 0.0 if _shot == 0 else (0.065 if _shot == 1 else -0.065)
			missile.emit(origin, _aim.rotated(Vector3.UP, yaw * _side), Style.THORN)
			if _shot < 2:
				_follow_up(0.17)
				return
		Attack.VENOM, Attack.BOLTS:
			sound.emit("venom" if _attack == Attack.VENOM else "wraith", origin)
			var style := Style.TOXIN if _attack == Attack.VENOM else Style.CYAN
			for i in range(-1, 2):
				missile.emit(origin, _aim.rotated(Vector3.UP, 0.22 * i), style)
		Attack.WAVE:
			# Parallel to the deck so the gaps open up with distance. Later
			# rings split the previous gaps without tracking the dodging player.
			var count := 12 + 3 * _phase
			var axis := -global_basis.z
			var center := global_position + Vector3.UP * 0.9
			for i in count:
				var angle := TAU * (i + 0.5 * _shot) / count
				missile.emit(center, axis.rotated(Vector3.UP, angle), Style.MOLTEN)
			if _shot < _phase:
				_follow_up(0.75)
				return
	_last_slam = false
	_cycle += 1
	_finish(1.75 - 0.28 * _phase)


func _follow_up(delay: float) -> void:
	_shot += 1
	_duration = delay
	_next_shot = delay
	_windup = 0.45
	_tell.charge(_windup)


func _cast_marks(center: Vector3, toward: Vector3) -> void:
	if kind == BROOD:
		_ground_mark(center, 1.95, 1.0, 8, Style.TOXIN)
		_ground_mark(center + Vector3.UP.cross(toward) * _side * 3.6, 1.65, 1.25, 8, Style.TOXIN)
	elif kind == CANTOR:
		_ground_mark(center, 2.4, 1.05, 21, Style.RED)
	else:
		_ground_mark(center, 2.55, 1.12, 26, Style.MOLTEN)
		var count := 2 + 2 * _phase
		var axis := Vector3.UP.cross(toward) if not toward.is_zero_approx() else Vector3.RIGHT
		for i in count:
			var point := center + axis.rotated(Vector3.UP, TAU * i / count) * 5.2
			_ground_mark(point, 2.0, 1.45, 22, Style.MOLTEN)


func _ground_mark(point: Vector3, radius: float, delay: float, damage: int, style: int) -> void:
	# Project jumps onto the floor. Reject void, inside-pillar hits and points
	# behind cover rather than moving a blocked mark onto another escape route.
	var floor_hit := _trace(point + Vector3.UP * 0.6, point + Vector3.DOWN * 2.5)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.7:
		return
	var at: Vector3 = floor_hit.position
	if _can_see(at + Vector3.UP * 0.15):
		hazard.emit(at, radius, delay, damage, style)


func _finish(cooldown: float, recovery := 0.3) -> void:
	_attack = Attack.NONE
	_rush_left = 0.0
	_windup = 0.0
	_cooldown = cooldown
	_recover = recovery
	_side *= -1.0
	_tell.hide()


func _face(direction: Vector3) -> void:
	if direction.x != 0.0 or direction.z != 0.0:
		global_rotation.y = atan2(-direction.x, -direction.z)


func _remember_wall(heading: Vector3) -> void:
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if absf(normal.y) > 0.45:
			continue
		normal = normal.slide(Vector3.UP).normalized()
		if _wall_time > 0.0 and normal.dot(_wall) > 0.9:
			_wall_time = 0.2
		elif heading.dot(normal) < -0.45:
			_wall = normal
			var tangent := Vector3.UP.cross(normal)
			var bias := heading.dot(tangent)
			_bypass = tangent * (_side if absf(bias) < 0.1 else signf(bias))
			_wall_time = 0.2
