extends CharacterBody3D

signal fallen(at: Vector3, skin: Node3D, impulse: Vector3)
signal harm(amount: int)
signal orb(origin: Vector3, direction: Vector3)
signal sound(id: String, at: Vector3)

const SKITTER := 1
const CANTOR := 2

# Hollow, Skitter, Cantor. Positions are at the feet.
const HEIGHT: Array[float] = [1.95, 1.1, 2.3]
const RADIUS: Array[float] = [0.39, 0.35, 0.48]
const HEALTH: Array[int] = [66, 44, 132]
const SPEED: Array[float] = [4.5, 6.7, 3.6]
const REACH: Array[float] = [1.85, 1.55, 2.05]
const DAMAGE: Array[int] = [18, 12, 22]
const SWING_TIME: Array[float] = [0.5, 0.38, 0.6]
const CAST_TIME := 0.92

var kind: int
var slow: float = 1.0
var stir_after := 0.0

var _skin = preload("res://creatures/skin.gd").new()
var _target: CharacterBody3D
var _hp: int
var _time := 0.0
var _hurt := 0.0
var _windup := 0.0
var _cooldown := 0.0
var _casting := false
var _aim := Vector3.FORWARD
var _side := 1.0
var _stride := Vector3.ZERO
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
	_face(_target.global_position - global_position)


func take_hit(amount: int, impulse := Vector3.ZERO) -> void:
	if _hp <= 0 or amount <= 0:
		return
	_hp -= amount
	stir_after = 0.0
	_hurt = 1.0
	if _hp <= 0:
		collision_layer = 0
		collision_mask = 0
		fallen.emit(global_position, _skin, impulse)
		queue_free()


func _physics_process(delta: float) -> void:
	if _hp <= 0:
		return
	var rate := clampf(slow, 0.0, 1.0)
	var step := delta * rate
	_time += step
	if stir_after > 0.0:
		_skin.animate(_time, 0.0, 0.0, 0.0)
		stir_after -= step
		if stir_after <= 0.0:
			sound.emit("breath", global_position + Vector3.UP)
		return
	_hurt = maxf(0.0, _hurt - step * 5.5)
	_cooldown = maxf(0.0, _cooldown - step)
	_wall_time = maxf(0.0, _wall_time - step)
	var heading := Vector3.ZERO
	if is_instance_valid(_target):
		heading = _think(step)
	else:
		_windup = 0.0

	var speed: float = SPEED[kind]
	if _wall_time > 0.0 and heading.dot(_wall) < -0.1:
		# Press lightly into the face until we clear its edge.
		heading = (_bypass - _wall * 0.18).normalized() * heading.length()
	_stride = _stride.move_toward(heading * speed, step * 32.0)
	if is_on_floor():
		_fall_speed = 0.0
	_fall_speed -= 24.0 * step
	velocity = (_stride + Vector3.UP * _fall_speed) * rate
	move_and_slide()
	_remember_wall(heading)

	var travel := get_position_delta().slide(Vector3.UP).length()
	var moving := clampf(travel / maxf(speed * step, 0.0001), 0.0, 1.0)
	if kind == CANTOR:
		_skin.position.y = 0.09 + sin(_time * 2.8) * 0.08
	_skin.animate(_time, moving, _windup, _hurt)


func _think(step: float) -> Vector3:
	var offset := _target.global_position - global_position
	var flat := offset.slide(Vector3.UP)
	var distance := flat.length()
	var toward := flat.normalized()
	var origin := global_position + Vector3.UP * (HEIGHT[kind] * 0.65)
	var chest := _target.global_position + Vector3.UP
	var in_reach := distance <= REACH[kind] and absf(offset.y) < 1.25
	var can_cast := kind == CANTOR and distance < 26.0 and not in_reach
	var visible := false
	if in_reach or can_cast or _windup > 0.0:
		var ray := PhysicsRayQueryParameters3D.create(origin, chest, 1)
		visible = get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

	if _windup > 0.0:
		# Swings lock immediately. Spells track only during the first half.
		if _casting and _windup < 0.5 and visible:
			_aim = origin.direction_to(chest)
			_face(_aim)
		var duration: float = CAST_TIME if _casting else SWING_TIME[kind]
		_windup += step / duration
		if _windup >= 1.0:
			_windup = 0.0
			_cooldown = 1.85 if _casting else 1.1
			_side *= -1.0
			if _casting and visible:
				orb.emit(origin, _aim)
			elif not _casting and visible and in_reach and _aim.dot(toward) > 0.35:
				harm.emit(DAMAGE[kind])
		return Vector3.ZERO

	_face(toward)
	if visible and _cooldown <= 0.0 and (in_reach or can_cast):
		_casting = can_cast
		_aim = origin.direction_to(chest) if _casting else toward
		_windup = 0.01
		sound.emit("warn", origin)
		return Vector3.ZERO

	var lateral := Vector3.UP.cross(toward) * _side
	if kind == CANTOR and visible:
		var approach := clampf((distance - 10.0) * 0.35, -1.0, 1.0)
		return (toward * approach + lateral * 0.65).limit_length()
	if kind == SKITTER:
		if _cooldown > 0.65 and distance < 3.0:
			return (lateral - toward * 0.5).normalized()
		var flank := clampf((distance - 2.0) * 0.32, 0.0, 0.85)
		return (toward + lateral * flank).normalized()
	return toward * clampf(distance - 0.85, 0.0, 1.0)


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
