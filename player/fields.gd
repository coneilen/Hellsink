extends Node3D

## One physics clock for enemy volleys, ground warnings and the two player
## field types. The suit's time fracture only slows hostile effects.
const SPEED := [8.0, 14.0, 8.5, 11.0, 9.0, 10.0, 6.6, 27.0, 14.0, 32.0]
const DAMAGE := [14, 11, 8, 12, 17]
const TINT := [Color("f64b32"), Color("cc80ff"), Color("bcf343"), Color("46e6ff"), Color("ff6c27")]
const MAX_SHOTS := 96
const MAX_MARKS := 32

class Flight:
	var model: Node3D
	var style: int
	var velocity: Vector3
	var ttl: float
	var tick := 0.0
	var bounces := 2

class Filament:
	var model: Node3D
	var a: Vector3
	var b: Vector3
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

func _ready() -> void:
	_run = get_parent()
	drone.fov = 88
	drone.near = 0.055
	add_child(drone)

func launch(style: int, yaw := 0.0, guide := false) -> void:
	var axes: Basis = _run.pilot.camera.global_basis
	var direction := (-axes.z).rotated(axes.y, yaw)
	var eye: Vector3 = _run.pilot.camera.global_position
	var at := eye + direction * 0.25
	if style == 5 and wells() >= 3:
		for old in _flights:
			if old.style == 5:
				detonate(old.model, false)
				break
	_run.fx.ray_fx(_run.pilot.pulse_origin(), at + direction * 0.4, _run.loadout.COLORS[_run.loadout.slot], 0.6)
	missile(at, direction, style)
	if guide:
		_guided = _flights.back()
		drone.global_transform = _run.pilot.camera.global_transform
		drone.make_current()
		_run.pilot.view_visible(false)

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
	if _flights.size() >= MAX_SHOTS: _remove(_flights[0])
	var shot := Flight.new()
	shot.style = style
	shot.model = _run.fx.make_missile(style)
	shot.model.global_position = origin
	var forward := direction.normalized()
	shot.model.basis = Basis.looking_at(forward, Vector3.RIGHT if absf(forward.y) > 0.99 else Vector3.UP)
	shot.velocity = forward * float(SPEED[style])
	shot.ttl = 6.0
	if style == 5: shot.ttl = 14.0
	if style == 6: shot.ttl = 3.4
	if style == 9: shot.ttl = 1.25
	_flights.append(shot)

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
		foe.inflict_stasis(0.11)
		foe.take_hit(9)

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
	wires.append(wire)
	_run.audio.cue("wire", at)
	return true

func _snap(wire: Filament, trigger := Vector3.INF) -> void:
	wires.erase(wire)
	wire.model.queue_free()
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

func tick(dt: float, speed: float) -> void:
	_trip(dt)
	for shot: Flight in _flights.duplicate():
		if not _flights.has(shot): continue
		if shot == _guided: _steer(shot, dt)
		var friendly := shot.style >= 5
		var step := dt if friendly else dt * speed
		shot.ttl -= step
		shot.tick -= step
		var pos := shot.model.position
		var end := pos + shot.velocity * step
		var contact: Dictionary = {} if shot.velocity.is_zero_approx() else _run._trace(pos, end, 5 if friendly else 3)
		if shot.style == 9:
			if not contact.is_empty() and contact.collider.has_method("take_hit"):
				_run.loadout.fragment(contact.collider, contact.position, shot.velocity.normalized())
				_remove(shot)
			elif shot.ttl <= 0 or (not contact.is_empty() and shot.bounces == 0):
				_remove(shot)
			elif not contact.is_empty():
				shot.velocity = shot.velocity.bounce(contact.normal.normalized())
				shot.bounces -= 1
				shot.model.position = contact.position + contact.normal * 0.03
				_run.fx.ring_fx(shot.model.position, 0.34, Color("ffbf36"))
			else:
				shot.model.position = end
			continue
		if shot.style == 5 and not contact.is_empty() and shot.ttl > 0:
			shot.model.position = contact.position + contact.normal * 0.11
			shot.velocity = Vector3.ZERO
			continue
		if not contact.is_empty() or shot.ttl <= 0:
			if friendly:
				shot.model.position = pos - shot.velocity.normalized() * 0.045
				detonate(shot.model, false)
			else:
				if contact.get("collider") == _run.pilot: _run._damage(DAMAGE[shot.style])
				if shot.style == 2: hazard(pos, 1.85, 0.52, 7, 2)
				_run.fx.ring_fx(pos, 0.58, TINT[shot.style])
				_remove(shot)
		else:
			shot.model.position = end
			if shot.style == 5 and shot.tick <= 0:
				shot.tick = 0.23
				_gravity(shot)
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
	for wire in wires: wire.model.queue_free()
	wires.clear()
	for shot in _flights: shot.model.queue_free()
	for mark in _marks: mark.model.queue_free()
	_flights.clear()
	_marks.clear()
