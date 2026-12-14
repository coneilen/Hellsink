extends Node3D

## One physics clock for enemy volleys, ground warnings and the two player
## field types. The suit's time fracture only slows hostile effects.
const SPEED := [8.0, 14.0, 8.5, 11.0, 9.0, 12.0, 7.6, 14.0, 13.0, 35.0, 16.0]
const DAMAGE := [14, 11, 8, 12, 17]
const TINT := [Color("f64b32"), Color("cc80ff"), Color("bcf343"), Color("46e6ff"), Color("ff6c27")]
const MAX_SHOTS := 144
const MAX_MARKS := 32

class Flight:
	var model: Node3D
	var style: int
	var velocity: Vector3
	var ttl: float
	var tick := 0.0
	var bounces := 4
	var distance := 0.0
	var exhaust := 0.0
	var seek := false
	var stuck := false

class Filament:
	var model: Node3D
	var a: Vector3
	var b: Vector3
	var link: Node3D
	var previous: Filament
	var age := 0.0

class Mark:
	var model: Node3D
	var at: Vector3
	var radius: float
	var delay: float
	var damage: int
	var style: int
	var age := 0.0
	var tick := 0.0

var _run
var _flights: Array[Flight] = []
var _marks: Array[Mark] = []
var wires: Array[Filament] = []
var _guided: Flight
var drone := Camera3D.new()
var _rng := RandomNumberGenerator.new()
var _ricochet_left := 0.0
var _salvo_left := 0
var _salvo_delay := 0.0
var _salvo_axis := Vector3.ZERO

func _ready() -> void:
	_run = get_parent()
	drone.fov = 88
	drone.near = 0.055
	add_child(drone)

func launch(style: int, yaw := 0.0, guide := false, seeking := false) -> void:
	var axes: Basis = _run.pilot.camera.global_basis
	var direction := (-axes.z).rotated(axes.y, yaw)
	var eye: Vector3 = _run.pilot.camera.global_position
	var at := eye + direction * 0.22
	if style in [7,10]:
		var launch_point: Vector3 = _run.pilot.pulse_origin() + direction * 0.64
		if _run._trace(eye, launch_point, 5).is_empty():
			at = launch_point
			var aim: Dictionary = _run._trace(eye, eye + direction * 45.0, 5)
			direction = at.direction_to(aim.get("position", eye + direction * 45.0))
	if style == 5 and wells() >= 3:
		for old in _flights:
			if old.style == 5:
				detonate(old.model, false)
				break
	if style == 7 or style == 10:
		_run.air.discharge(_run.pilot.pulse_origin(), direction, 1.25)
		if style == 10: direction = (direction + axes.y * 0.13).normalized()
	elif style != 8:
		_run.fx.ray_fx(_run.pilot.pulse_origin(), at + direction * 0.4, _run.loadout.COLORS[_run.loadout.slot], 0.35)
	missile(at, direction, style)
	_flights.back().seek = seeking or (style == 8 and not guide)
	if guide:
		_guided = _flights.back()
		drone.global_transform = _run.pilot.camera.global_transform
		drone.make_current()
		_run.pilot.view_visible(false)

func salvo() -> void:
	_salvo_axis = -_run.pilot.camera.global_basis.z
	_salvo_left = 2
	_salvo_delay = 0.155
	launch(7, -0.10, false, true)

func has_seed() -> bool:
	for shot in _flights:
		if shot.style == 6: return true
	return false

func guiding() -> bool:
	return _guided != null

func let_go() -> void:
	if not guiding(): return
	_guided = null
	_run.pilot.view_visible(true)
	_run.pilot.camera.make_current()

func trigger_nova() -> void:
	if guiding(): detonate(_guided.model, true)

func wells() -> int:
	var count := 0
	for shot in _flights:
		if shot.style == 5: count += 1
	return count

func missile(origin: Vector3, direction: Vector3, style: int) -> void:
	if direction.is_zero_approx(): return
	if _flights.size() >= MAX_SHOTS:
		for old in _flights:
			if old != _guided and old.style != 5 and old.style != 6:
				_remove(old)
				break
	var shot := Flight.new()
	shot.style = style
	shot.model = _run.fx.make_missile(style)
	shot.model.global_position = origin
	var forward := direction.normalized()
	shot.model.basis = Basis.looking_at(forward, Vector3.RIGHT if absf(forward.y) > 0.99 else Vector3.UP)
	shot.velocity = forward * float(SPEED[style])
	shot.ttl = 6.0
	if style == 5: shot.ttl = 14.0
	if style == 8: shot.ttl = 5.0
	if style == 6: shot.ttl = 3.4
	if style == 7: _run.audio.follow("flyby", shot.model)
	if style == 9: shot.ttl = _rng.randf_range(1.18, 1.65)
	if style == 10: shot.ttl = 1.85
	_flights.append(shot)

func scatter(at: Vector3, axis: Vector3, cone: float, count: int) -> void:
	var basis := Basis.looking_at(axis, Vector3.RIGHT if absf(axis.y) > 0.98 else Vector3.UP)
	var turn := _rng.randf_range(0, TAU)
	for i in count:
		var disk := Vector2.from_angle(turn + i * 2.39996) * cone * sqrt(float(i) / count)
		var direction := (axis + basis.x * disk.x + basis.y * disk.y * 0.81).normalized()
		missile(at, direction, 9)
		var shard: Flight = _flights.back()
		shard.velocity *= _rng.randf_range(0.76, 1.23)
		shard.bounces = _rng.randi_range(3, 5)

func _fracture(shot: Flight, at: Vector3, normal: Vector3) -> void:
	_remove(shot)
	_run.fx.blast_sparks(at, normal)
	_run.air.explosion(at, normal, 0.56)
	_run.audio.cue("shatter", at)
	_run.loadout.detonation(at, 11, false)
	# The core blooms into a fresh, wide spray in the open hemisphere.
	scatter(at + normal * 0.07, normal, 3.8, 24)

func _shard(shot: Flight, step: float) -> void:
	if shot.ttl <= 0.0:
		_remove(shot)
		return
	shot.velocity.y -= 10.5 * step
	var remaining := step
	# Spend the remainder of the tick on the reflected path as well. This
	# preserves the bounce speed and continuity of the streak in tight corners.
	for bounce in 3:
		var start := shot.model.position
		var end := start + shot.velocity * remaining
		var hit: Dictionary = _run._trace(start, end, 5)
		var last: Vector3 = hit.get("position", end)
		var length := start.distance_to(last)
		shot.distance += length
		_run.fx.shard_streak(start, last, clampf(shot.ttl, 0.2, 1.0))
		shot.model.position = last
		if hit.is_empty(): return
		if hit.collider.has_method("take_hit"):
			_run.loadout.fragment(hit.collider, last, shot.velocity.normalized())
			_remove(shot)
			return
		var normal: Vector3 = hit.normal.normalized()
		if normal.is_zero_approx():
			_remove(shot)
			return
		_run.fx.fleck(last, normal, false)
		_run.air.flash(last + normal * 0.14, Color("ff9b38"), 1.65, 1.95, 0.12)
		if _ricochet_left <= 0:
			_run.audio.cue("ricochet", last)
			_ricochet_left = _rng.randf_range(0.045, 0.094)
		if shot.bounces <= 0:
			_remove(shot)
			return
		remaining -= length / maxf(shot.velocity.length(), 0.01)
		shot.bounces -= 1
		var jitter := Vector3(_rng.randf_range(-0.13,0.13), _rng.randf_range(-0.13,0.13), _rng.randf_range(-0.13,0.13))
		shot.velocity = (shot.velocity.bounce(normal).normalized() + jitter.slide(normal)).normalized() * shot.velocity.length() * 0.86
		shot.model.position += normal * 0.028
		if remaining < 0.0001: return

func hazard(at: Vector3, radius: float, delay: float, damage: int, style: int) -> void:
	if _marks.size() >= MAX_MARKS: return
	var floor_hit: Dictionary = _run._trace(at + Vector3.UP * 1.15, at + Vector3.DOWN * 8.0, 1)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.56: return
	var mark := Mark.new()
	mark.model = _run.fx.create_marker(radius, style)
	mark.at = floor_hit.position + floor_hit.normal * 0.038
	mark.model.position = mark.at
	mark.model.basis = Basis(Quaternion(Vector3.UP, floor_hit.normal.normalized()))
	mark.delay = maxf(0.28, delay)
	mark.damage = damage
	mark.radius = radius
	mark.style = style
	_marks.append(mark)

func _remove(shot: Flight) -> void:
	if shot == _guided: let_go()
	_flights.erase(shot)
	shot.model.queue_free()

func sweep(center: Vector3, radius: float) -> void:
	for shot: Flight in _flights.duplicate():
		if shot.style < 5 and shot.model.position.distance_to(center) < radius:
			_run.fx.dissolve(shot.model.position)
			_remove(shot)

func seed_on_line(start: Vector3, end: Vector3) -> Node3D:
	for shot in _flights:
		if shot.style != 6: continue
		var point := shot.model.position
		if point.distance_squared_to(Geometry3D.get_closest_point_to_segment(point, start, end)) < 0.72:
			return shot.model
	return null

func detonate(model: Node3D, combo: bool) -> void:
	for shot in _flights:
		if shot.model == model:
			_remove(shot)
			_run.loadout.detonation(model.position, shot.style, combo)
			return

func collapse_stars() -> bool:
	var found := false
	for shot: Flight in _flights.duplicate():
		if shot.style == 5:
			detonate(shot.model, true)
			found = true
	return found

func _gravity(shot: Flight) -> void:
	for foe in _run.enemies.duplicate():
		var chest: Vector3 = foe.position + Vector3.UP * float(foe.HEIGHT[foe.kind]) * 0.55
		if chest.distance_to(shot.model.position) > 4.75: continue
		if not _run._trace(chest, shot.model.position, 1).is_empty(): continue
		_run.fx.arc_fx(shot.model.position, chest, Color("f43d6e"))
		foe.displace(chest.direction_to(shot.model.position) * 7.8)
		foe.take_hit(7)

func lay_wire() -> bool:
	var view: Camera3D = _run.pilot.camera
	var start := view.global_position
	var aim := -view.global_basis.z
	var contact: Dictionary = _run._trace(start, start + aim * 8, 1)
	var point: Vector3 = contact.get("position", start + aim * 8)
	var surface: Dictionary = _run._trace(point - aim * 0.24 + Vector3.UP * 0.28, point - aim * 0.24 + Vector3.DOWN * 9, 1)
	if surface.is_empty() or surface.normal.y < 0.55: return false
	var at: Vector3 = surface.position + Vector3.UP * 0.57
	var side := view.global_basis.x.slide(Vector3.UP).normalized() * 4.25
	var wire := Filament.new()
	wire.a = _run._trace(at, at-side, 1).get("position", at-side)
	wire.b = _run._trace(at, at+side, 1).get("position", at+side)
	if wire.a.distance_to(wire.b) < 0.85: return false
	if wires.size() == 3: _snap(wires.front())
	wire.model = _run.fx.filament(wire.a, wire.b)
	if not wires.is_empty():
		var previous := wires.back() as Filament
		var other := previous.a.lerp(previous.b, 0.5)
		var mid := wire.a.lerp(wire.b, 0.5)
		if mid.distance_to(other) > 0.45 and mid.distance_to(other) < 14.0 and _run._trace(mid, other, 1).is_empty():
			wire.previous = previous
			wire.link = _run.fx.filament(mid, other)
			_run.audio.cue("wire_link", at)
	wires.append(wire)
	_run.audio.cue("wire", at)
	return true

func _snap(wire: Filament, trigger := Vector3.INF) -> void:
	if not wires.has(wire): return
	wires.erase(wire)
	wire.model.queue_free()
	if is_instance_valid(wire.link): wire.link.queue_free()
	for next in wires:
		if next.previous == wire:
			next.previous = null
			if is_instance_valid(next.link): next.link.queue_free()
	var at := wire.a.lerp(wire.b, 0.5) if trigger == Vector3.INF else trigger
	_run.loadout.detonation(at, 10, true)

func snap_all() -> bool:
	var active := not wires.is_empty()
	for wire: Filament in wires.duplicate(): _snap(wire)
	return active

func _trip(dt: float) -> void:
	for wire: Filament in wires.duplicate():
		wire.age += dt
		if wire.age < 0.38: continue
		for foe in _run.enemies:
			var chest: Vector3 = foe.position + Vector3.UP * 0.57
			var at := Geometry3D.get_closest_point_to_segment(chest, wire.a, wire.b)
			if wire.previous:
				var other := wire.previous
				var link_hit := Geometry3D.get_closest_point_to_segment(chest, wire.a.lerp(wire.b, 0.5), other.a.lerp(other.b, 0.5))
				if link_hit.distance_squared_to(chest) < at.distance_squared_to(chest): at = link_hit
			if chest.distance_to(at) <= float(foe.RADIUS[foe.kind]) + 0.29:
				_snap(wire, at)
				break

func _steer(shot: Flight, dt: float) -> void:
	var target: Vector3 = -_run.pilot.camera.global_basis.z
	var axis := shot.velocity.normalized().lerp(target, 1.0 - exp(-10.0 * dt)).normalized()
	if axis.is_zero_approx(): axis = target
	shot.velocity = axis * float(SPEED[8])
	shot.model.basis = Basis.looking_at(axis, Vector3.RIGHT if absf(axis.y)>0.99 else Vector3.UP)
	var chase := shot.model.position - axis * 2.65 + shot.model.basis.y * 1.07
	var wall: Dictionary = _run._trace(shot.model.position, chase, 1)
	drone.global_position = shot.model.position.lerp(wall.get("position", chase), 0.88)
	drone.global_basis = shot.model.basis

func _home(shot: Flight, dt: float) -> void:
	var heading := shot.velocity.normalized()
	var best := 0.1 if shot.style == 8 else 0.72
	var goal := heading
	for foe in _run.enemies:
		var center: Vector3 = foe.position + Vector3.UP * foe.HEIGHT[foe.kind] * 0.58
		var axis := shot.model.position.direction_to(center)
		var score := heading.dot(axis) + (0.16 if foe.is_boss() else 0.0)
		if score > best and _run._trace(shot.model.position, center, 1).is_empty():
			goal = axis
			best = score
	var axis := heading.lerp(goal, 1.0 - exp(-dt * (4.1 if shot.style == 8 else 2.65))).normalized()
	shot.velocity = axis * shot.velocity.length()
	shot.model.basis = Basis.looking_at(axis, Vector3.RIGHT if absf(axis.y)>0.99 else Vector3.UP)

func _lighting() -> void:
	var air = _run.air
	air.begin_frame(_run.facility.grade)
	# Key light sources first, then hostile swarms, then small hot fragments.
	for group in 3:
		for shot in _flights:
			var tier := 2 if shot.style == 9 else (1 if shot.style < 5 else 0)
			if tier == group: air.moving(shot.model.position, shot.style, minf(1, shot.ttl * 4.0))
	for wire in wires:
		air.moving(wire.a.lerp(wire.b, 0.5), 2, 0.4)
	air.end_frame()

func _approach(shot: Flight, step: float) -> void:
	if shot == _guided: _steer(shot, step)
	elif shot.seek: _home(shot, step)
	if shot.style == 7:
		shot.velocity = shot.velocity.normalized() * minf(34, shot.velocity.length() + step * 38.0)
	elif shot.style == 10:
		shot.velocity.y -= 11.0 * step
	if shot.style == 5 and shot.tick <= 0:
		shot.tick = 0.20
		_gravity(shot)
	if shot.style == 6 and shot.tick <= 0:
		shot.tick = 0.55
		_run.fx.ring_fx(shot.model.position, 0.84, TINT[1])
	if shot.stuck: return
	var pos := shot.model.position
	var end := pos + shot.velocity * step
	var hit: Dictionary = _run._trace(pos, end, 5 if shot.style >= 5 else 3)
	var last: Vector3 = hit.get("position", end)
	shot.distance += pos.distance_to(last)
	shot.model.position = last
	if shot.style in [7,8,10]:
		shot.exhaust += pos.distance_to(last)
		if shot.exhaust >= 0.18:
			_run.air.exhaust(last - shot.velocity.normalized() * shot.exhaust, last, shot.style)
			shot.exhaust = 0.0
	if hit.is_empty(): return
	var normal: Vector3 = hit.normal.normalized()
	if normal.is_zero_approx(): normal = -shot.velocity.normalized()
	shot.model.position += normal * 0.085
	match shot.style:
		5, 6:
			shot.stuck = true
			shot.velocity = Vector3.ZERO
		7:
			_remove(shot)
			_run.loadout.rocket(last + normal * 0.12, normal, hit.collider)
		8: detonate(shot.model, false)
		10: _fracture(shot, last + normal * 0.12, normal)
		_:
			if hit.collider == _run.pilot: _run._damage(DAMAGE[shot.style])
			if shot.style == 2: hazard(last, 1.85, 0.52, 7, 2)
			_run.fx.ring_fx(last, 0.58, TINT[shot.style])
			_run.air.flash(shot.model.position, TINT[shot.style], 2.45, 2.1, 0.21)
			_remove(shot)

func tick(dt: float, speed: float) -> void:
	_ricochet_left -= dt
	if _salvo_left > 0:
		_salvo_delay -= dt
		if _salvo_delay <= 0:
			_salvo_delay = 0.155
			_salvo_left -= 1
			var at: Vector3 = _run.pilot.camera.global_position
			var axis := _salvo_axis.rotated(Vector3.UP, 0.10 if _salvo_left == 0 else 0.0)
			var socket: Vector3 = _run.pilot.pulse_origin() + axis * 0.65
			var start := socket if _run._trace(at, socket, 5).is_empty() else at + axis * 0.22
			missile(start, axis, 7)
			_flights.back().seek = true
			_run.audio.cue("comet")
			_run.air.discharge(start, axis, 0.94)
			if _run.loadout.slot == 8: _run.pilot.discharge(8, true)
	_trip(dt)
	for shot: Flight in _flights.duplicate():
		if not _flights.has(shot): continue
		var friendly := shot.style >= 5
		var step := dt if friendly else dt * speed
		shot.ttl -= step
		shot.tick -= step
		if not friendly and _run.loadout.shield_left > 0 and shot.model.position.distance_squared_to(_run.pilot.position + Vector3.UP) < 4.0:
			_run.loadout.intercept(shot.model.position)
			_remove(shot)
			continue
		if shot.style == 9:
			_shard(shot, step)
		elif shot.ttl <= 0:
			if shot.style == 10: _fracture(shot, shot.model.position, Vector3.UP)
			elif friendly: detonate(shot.model, false)
			else: _remove(shot)
		else:
			_approach(shot, step)
	_lighting()
	for mark: Mark in _marks.duplicate():
		var before := mark.age
		mark.age += dt * speed
		mark.tick -= dt * speed
		var lingering := mark.style == 2
		var progress := mark.age / mark.delay
		if mark.age >= mark.delay:
			if before < mark.delay:
				_run.fx.ring_fx(mark.at, mark.radius, TINT[mark.style])
				_run.audio.cue("rupture", mark.at)
			if mark.tick <= 0.0:
				var delta: Vector3 = _run.pilot.position - mark.at
				if absf(delta.y) < 0.92 and delta.slide(Vector3.UP).length() < mark.radius:
					_run._damage(mark.damage)
				mark.tick = 0.72
			if not lingering or mark.age > mark.delay + 3.4:
				_marks.erase(mark)
				mark.model.queue_free()
				continue
			progress = 1.0 + (mark.age - mark.delay) / 3.4
		_run.fx.marker_progress(mark.model, progress)

func silence() -> void:
	let_go()
	_salvo_left = 0
	for wire in wires:
		wire.model.queue_free()
		if is_instance_valid(wire.link): wire.link.queue_free()
	wires.clear()
	for shot in _flights: shot.model.queue_free()
	for mark in _marks: mark.model.queue_free()
	_flights.clear()
	_marks.clear()
	_lighting()
