extends Node3D

signal landed(at: Vector3, kind: int)

const HOLLOW := 0
const SKITTER := 1
const CANTOR := 2
const DROP_TIME: Array[float] = [0.53, 0.34, 0.43]
const SUPPORT: Array[float] = [0.21, 0.32, 0.215]
const LEGS: Array[String] = ["fore_", "mid_", "hind_"]
const TRAILS: Array[String] = ["left", "middle", "right"]

var _skin
var _bones: Skeleton3D
var _live: Array[Quaternion] = []
var _kind: int
var _species: int
var _size := 1.0
var _facing: Basis
var _travel: Vector3
var _vertical: float
var _turn: float
var _side: float
var _fall: float
var _spread: float
var _duration: float
var _age := 0.0
var _impact := -1.0
var _phase := 0.0
var _normal := Vector3.UP
var _ray := PhysicsRayQueryParameters3D.new()


func begin(skin: Node3D, kind: int, velocity: Vector3, impulse: Vector3) -> void:
	_skin = skin
	_species = kind
	_kind = kind % 3
	_size = skin.global_basis.get_scale().x
	_ray.collision_mask = 1
	_bones = skin.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for i in _bones.get_bone_count():
		_live.append(_bones.get_bone_pose_rotation(i))

	# Rotate around the animated hip/brisket, including the Cantor's live hover.
	# Keeping its slide in the rig leaves this point fixed as the bones relax.
	var root: int = _bones.get_parentless_bones()[0]
	_facing = skin.global_basis.orthonormalized()
	global_transform = Transform3D(_facing, _bones.global_transform * _bones.get_bone_pose_position(root))
	skin.reparent(self, true)
	_skin.expire(0.0)

	_travel = (velocity * 0.48 + impulse).slide(Vector3.UP).limit_length(6.5)
	_vertical = clampf(velocity.y + impulse.y, -16.0, 3.2)
	var local := _facing.inverse() * (velocity * 0.23 + impulse)
	_side = signf(local.x) if absf(local.x) > 0.35 else (-1.0 if randf() < 0.5 else 1.0)
	_fall = -1.0 if local.z < -0.25 else 1.0
	_turn = atan2(local.x * _fall, absf(local.z) + 0.25) * 0.72
	if _kind == SKITTER:
		_turn *= 0.32
	_turn += _side * randf_range(0.06, 0.28)
	_spread = randf_range(0.78, 1.18)
	_duration = DROP_TIME[_kind] * sqrt(_size) * randf_range(0.94, 1.07)
	if _travel.length_squared() < 0.25:
		_travel += _facing * Vector3(0.35 * _side, 0.0, 0.65 * _fall)


func _physics_process(delta: float) -> void:
	_age += delta
	_phase = _age / _duration
	var tip := smoothstep(0.04, 1.0, _phase * (0.52 + 0.48 * _phase))
	var heading := _facing * Basis(Vector3.UP, _turn * smoothstep(0.0, 1.32, _phase))
	_move(delta, heading, tip)

	# The hips hit first. The shoulders keep going, rock back once, then go slack.
	var rock := _echo(0.0) * 0.09
	var tilt: Basis
	match _kind:
		HOLLOW:
			tilt = Basis(Vector3.RIGHT, _fall * (tip * (1.48 if _fall > 0 else 1.27) - rock))
		SKITTER:
			tilt = Basis(Vector3.BACK, -_side * (tip * 1.43 - rock))
		CANTOR:
			tilt = Basis(Vector3.RIGHT, _fall * (tip * (1.57 if _fall > 0 else 1.26) - rock))
	global_basis = Basis(Quaternion(Vector3.UP, _normal)) * heading * tilt
	match _kind:
		HOLLOW: _hollow()
		SKITTER: _skitter()
		CANTOR: _cantor()
	_skin.expire(smoothstep(0.0, 1.25, _phase))
	if _impact >= 0.0 and _age > _impact + 1.15 and _phase > 2.6 and _vertical == 0.0:
		for mesh: MeshInstance3D in _skin.find_children("*", "MeshInstance3D", true, false):
			mesh.lod_bias = 0.22
			mesh.visibility_range_end = 38.0
		_live.clear()
		add_to_group(&"remains")
		set_physics_process(false)


func _trace(a: Vector3, b: Vector3) -> Dictionary:
	_ray.from = a
	_ray.to = b
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _move(dt: float, heading: Basis, tip: float) -> void:
	var step := _travel * dt
	if not step.is_zero_approx():
		_block(step + step.normalized() * 0.27)
		global_position += _travel * dt
	# Sweep the growing footprint as well as the moving centre. A shoulder
	# meeting a wall pushes the hips out and leaves tangential momentum intact.
	var long_axis := heading.z * (-1.0 if _kind == SKITTER else _fall)
	var width := lerpf(0.39, 0.69 if _kind == SKITTER else 1.01, tip) * _size
	var reach := smoothstep(0.0, 0.55, _phase) if _kind == SKITTER else tip
	var front := lerpf(0.35, 0.93 if _kind == SKITTER else 1.31, reach) * _size
	var rear := lerpf(0.35, 0.75 if _kind == SKITTER else 1.07, reach) * _size
	_block(long_axis * front)
	_block(-long_axis * rear)
	for s: float in [-1.0, 1.0]:
		_block(heading.x * s * width)
		_block(long_axis * front * 0.88 + heading.x * s * width * 0.52)

	# Losing the support of the knees takes a fraction of a second. Suspended
	# and already falling creatures have no such resistance.
	var gravity := 21.0
	if _kind != CANTOR and _impact < 0.0 and _vertical > -3.0:
		gravity *= lerpf(0.22, 1.0, smoothstep(0.0, 0.53, _phase))
	var start := global_position
	_vertical -= gravity * dt
	global_position += Vector3.UP * (_vertical * dt)
	var hit := _trace(start + Vector3.UP * 0.14, global_position + Vector3.DOWN * 1.65)
	var grounded := false
	if not hit.is_empty() and hit.normal.y > 0.55:
		var floor_at: Vector3 = hit.position
		var up: Vector3 = hit.normal
		var height := floor_at.y + SUPPORT[_kind] * _size / up.y
		var near := 1.0 - smoothstep(0.0, 0.55, global_position.y - height)
		# At either end of a ramp, fit the long axis to the two patches under
		# the hips and rib cage. Don't mistake the deck below a ledge for a slope.
		if near > 0.0:
			var chest := floor_at + long_axis * 0.63
			var support := _trace(chest + Vector3.UP * 0.42, chest + Vector3.DOWN * 0.42)
			if not support.is_empty() and support.normal.y > 0.55:
				var span: Vector3 = support.position - floor_at
				up = (up - long_axis * up.dot(span) / 0.63).normalized()
		# Flat contacts produce nearly parallel normals. A normalized linear
		# blend stays stable as the correction axis goes to zero.
		var support_normal := Vector3.UP.lerp(up, near).normalized()
		_normal = _normal.lerp(support_normal, 1.0 - exp(-dt * 28.0)).normalized()
		if global_position.y <= height and _vertical <= 0.0:
			global_position.y = height
			grounded = true
			if _impact < 0.0:
				_impact = _age
				landed.emit(floor_at, _species)
			_vertical = minf(-_vertical * 0.15, 1.05) if _vertical < -2.5 else 0.0
	if grounded:
		_travel = _travel.move_toward(Vector3.ZERO, 10.0 * dt)
	else:
		_travel *= exp(-2.65 * dt)


func _block(reach: Vector3) -> void:
	var start := global_position + Vector3.UP * 0.12
	var hit := _trace(start, start + reach)
	if hit.is_empty() or absf(hit.normal.y) > 0.5:
		return
	var wall: Vector3 = hit.normal
	wall = wall.slide(Vector3.UP).normalized()
	global_position += wall * maxf(0.0, wall.dot(hit.position - start - reach))
	if _travel.dot(wall) < 0.0:
		_travel = _travel.slide(wall) * 0.74


func _echo(delay: float) -> float:
	if _impact < 0.0:
		return 0.0
	var t := maxf(0.0, _age - maxf(_impact, _duration * 0.94) - delay)
	return sin(t * 24.0) * exp(-t * 7.6)


func _pivot(child: StringName) -> Vector3:
	return _bones.get_bone_rest(_bones.find_bone(child)).origin


# Retain the exact stride or casting pose on entry. Proximal joints buckle
# first; each successive link lags both the uncoiling and the impact wave.
func _bend(joint: StringName, buckle: Vector3, slack: Vector3, lag: float, kick: Vector3,
		tip := Vector3.ZERO, radius := 0.0, weight := 1.0) -> void:
	var i := _bones.find_bone(joint)
	var t := _phase - lag
	var release := smoothstep(0.4, 1.08, t)
	var angles := buckle.lerp(slack, release) + kick * _echo(lag * 0.48)
	var pose := _live[i].slerp(Quaternion.from_euler(angles), smoothstep(0.0, 0.44, t))
	_bones.set_bone_pose_rotation(i, pose)
	if radius > 0.0:
		var sag := smoothstep(0.0, 0.18, _age - _impact) if _impact >= 0.0 else 0.0
		var pad := lerpf(minf(radius, 0.04), radius, smoothstep(0.0, 0.55, _phase))
		_drape(i, tip, pad * _size, weight * sag * smoothstep(0.76, 1.58, t))


# Project a knuckle, hoof or horn onto its own patch of floor. Rotate in the
# plane of gravity instead of stretching the bone. Solving parent first lets
# a wrist trail over a lip even when the elbow is still on the upper deck.
func _drape(i: int, tip: Vector3, radius: float, weight: float) -> void:
	var joint := _bones.global_transform * _bones.get_bone_global_pose(i)
	var arm := joint.basis * tip
	var end := joint.origin + arm
	var start := end
	start.y = maxf(end.y + 0.25, global_position.y + 0.32)
	var hit := _trace(start, end + Vector3.DOWN * 1.25)
	var up := Vector3.UP
	var rise := -arm.length()
	if not hit.is_empty() and hit.normal.y > 0.55:
		up = hit.normal
		rise = radius - up.dot(joint.origin - hit.position)
	var axis := arm.cross(up)
	if axis.length_squared() < 0.00001:
		return
	var goal := asin(clampf(rise / arm.length(), -1.0, 1.0))
	var delta := goal - asin(clampf(arm.normalized().dot(up), -1.0, 1.0))
	if delta < 0.0:
		delta = maxf(delta, -0.95) * weight
	if is_zero_approx(delta):
		return
	var local := joint.basis.inverse() * axis.normalized()
	_bones.set_bone_pose_rotation(i, _bones.get_bone_pose_rotation(i) * Quaternion(local.normalized(), delta))


func _hollow() -> void:
	var s := _side
	var back := _fall > 0.0
	_bend("pelvis", Vector3(0.0, 0.12*s, -0.13*s), Vector3(0.0, 0.045*s, 0.05*s), 0.0, Vector3(0.07, 0, 0))
	_bend("spine", Vector3(0.24*_fall, -0.26*s, 0.21*s), Vector3(0.02 if back else 0.27, -0.07*s, -0.14*s),
		0.035, Vector3(-0.22*_fall, 0.08*s, 0.0))
	var horn := Vector3(-0.31*s, 0.35, 0.0) if back else Vector3(0.36*s, 0.11, -0.32)
	_bend("head", Vector3(-0.24*_fall, 0.32*s, 0.19*s), Vector3(0.51 if back else -0.32, (0.4 if back else 0.14)*s, -0.16*s),
		0.15, Vector3(0.38*_fall, -0.2*s, 0.0), horn, 0.074, 0.78)
	_bend("jaw", Vector3(-0.53, 0, 0), Vector3(-0.18*_spread, 0.04*s, 0), 0.22, Vector3(-0.29, 0, 0))
	for suffix in ["l", "r"]:
		var x := 1.0 if suffix == "l" else -1.0
		var lead := x == s
		var lag := 0.0 if lead else 0.09
		var fold := (0.66 if lead else 0.36) - 0.3*_fall
		_bend("thigh_" + suffix, Vector3(fold, -0.25*x, 0.26*x),
			Vector3(0.26 if lead else -0.19, -0.4*x, x*(0.36 if lead else 0.09)*_spread), lag,
			Vector3(0.22, 0, 0), _pivot("shin_" + suffix), 0.1, 0.32)
		_bend("shin_" + suffix, Vector3(-1.17 if lead else -0.89, 0, 0), Vector3(-0.36 if lead else 0.53, 0, 0),
			lag + 0.045, Vector3(-0.27, 0, 0), _pivot("foot_" + suffix), 0.079)
		_bend("foot_" + suffix, Vector3(0.38, 0, 0), Vector3(-0.47, -0.38*x, 0.24*x),
			lag + 0.13, Vector3(0.38, 0, 0), Vector3(0.0, -0.219, -0.34), 0.116 if back else 0.081, 0.8)
		_arm(suffix, x, lead)


func _arm(suffix: String, x: float, lead: bool) -> void:
	var fore := ("fore_" if _kind == CANTOR else "forearm_") + suffix
	var hand := "hand_" + suffix
	var lag := 0.04 if lead else 0.16
	var reach := (0.68 if lead else 0.14) * _spread
	_bend("arm_" + suffix, Vector3(0.47*_fall, -0.21*x, 0.54*x), Vector3(-0.18, 0.15*x, reach*x),
		lag, Vector3(0.34*_fall, 0, 0.16*x), _pivot(fore), 0.09 if _kind == CANTOR else 0.125, 0.88)
	_bend(fore, Vector3(0.58, 0.19*x, 0.0), Vector3(-0.32, 0.24*x, (-0.68 if lead else 0.31)*x),
		lag + 0.11, Vector3(-0.43*_fall, 0, 0), _pivot(hand), 0.066 if _kind == CANTOR else 0.085)
	_bend(hand, Vector3(-0.57, 0, 0.22*x), Vector3(0.28, -0.37*x, -0.25*x),
		lag + 0.22, Vector3(0.54, 0, 0.14*x), Vector3(0.0, -0.34, -0.095), 0.103 if _fall > 0 else 0.078)


func _skitter() -> void:
	var s := _side
	_bend("body", Vector3(-0.16, 0.09*s, -0.14*s), Vector3(-0.04, 0.085*s, 0.0), 0.0, Vector3(0.0, 0.0, 0.18*s))
	_bend("neck", Vector3(-0.24, -0.29*s, 0.18*s), Vector3(0.13, -0.22*s, 0.09*s), 0.06, Vector3(0.0, 0.34*s, 0.0))
	_bend("head", Vector3(0.31, 0.27*s, -0.22*s), Vector3(-0.19, -0.12*s, -0.18*s),
		0.14, Vector3(0.3, -0.23*s, 0), Vector3(0, -0.08, -0.41), 0.105)
	_bend("jaw", Vector3(-0.47, 0, 0), Vector3(-0.13*_spread, 0, 0), 0.21, Vector3(-0.33, 0, 0))
	for suffix in ["l", "r"]:
		var x := -1.0 if suffix == "l" else 1.0
		var under := x == s
		_bend("ear_" + suffix, Vector3(-0.58, 0, 0), Vector3(0.23, 0, x*0.42), 0.23, Vector3(-0.74, 0, 0))
		for j in LEGS.size():
			var leg: String = LEGS[j] + suffix
			var sign_z := -1.0 if j == 2 else 1.0
			var lag := j * 0.066 + (0.0 if under else 0.1)
			_bend(leg, Vector3(-0.57*sign_z, 0, 0.13*x), Vector3((-0.35 if under else 0.24)*sign_z, 0, -0.49*x),
				lag, Vector3(0.34*sign_z, 0, 0.21*x), _pivot(leg + "_shin"), 0.084, 0.34)
			_bend(leg + "_shin", Vector3(0.97*sign_z, 0, 0), Vector3(0.46*sign_z*_spread, 0, 0.22*x),
				lag + 0.07, Vector3(-0.52*sign_z, 0, 0), _pivot(leg + "_paw"), 0.061, 0.78)
			_bend(leg + "_paw", Vector3(-0.32, 0, 0), Vector3(-0.44*sign_z, -0.18*x, 0.14*x),
				lag + 0.17, Vector3(0.63*sign_z, 0, 0), Vector3(0, -0.09, -0.16), 0.098 if j == 2 else 0.073)


func _cantor() -> void:
	var s := _side
	_bend("float_root", Vector3(0, 0.2*s, -0.17*s), Vector3.ZERO, 0.0, Vector3(-0.08, 0.0, 0.0))
	_bend("chest", Vector3(0.26*_fall, -0.34*s, 0.21*s), Vector3(0, 0.07*s, 0.15*s), 0.03, Vector3(-0.21*_fall, 0, 0))
	var crown := Vector3(-0.32*s, 0.61, 0.1) if _fall > 0 else Vector3(0.21*s, 0.49, -0.17)
	_bend("head", Vector3(-0.31*_fall, 0.11*s, -0.16*s), Vector3(0.19*_fall, 0.36*s, 0.19*s),
		0.13, Vector3(0.37*_fall, 0, 0), crown, 0.024, 0.9)
	_bend("tongue", Vector3(0.4, 0, 0), Vector3(-0.35, 0.37*s, 0.24*s), 0.27, Vector3(0.82, 0, 0))
	for suffix in ["l", "r"]:
		var x := -1.0 if suffix == "l" else 1.0
		_bend("jaw_" + suffix, Vector3(-0.19, 0, 0.47*x), Vector3(-0.06, 0, 0.17*x), 0.19, Vector3(0, 0, 0.24*x))
		_arm(suffix, x, x == s)
	_bend("belly", Vector3(-0.43*_fall, 0, -0.16*s), Vector3(-0.13, 0, -0.12*s), 0.08, Vector3(0.29, 0, 0))
	for j in TRAILS.size():
		var trail := TRAILS[j]
		var x := float(j - 1)
		var lag := 0.09 + j * 0.064
		_bend("gut_" + trail, Vector3(-0.62*_fall, 0, 0.28*x), Vector3(0.17, 0.18*x, 0.37*x*_spread),
			lag, Vector3(-0.48, 0, 0.26*s), _pivot("tip_" + trail), 0.092 if j == 1 else 0.043)
		_bend("tip_" + trail, Vector3(0.73*_fall, 0, -0.4*x), Vector3(-0.39, -0.26*x, 0.52*s),
			lag + 0.16, Vector3(0.74, 0, -0.38*s), Vector3(0, -0.31, 0.015), 0.054)
