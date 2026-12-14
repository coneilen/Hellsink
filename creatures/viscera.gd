extends Node3D

# World-space effects. Each batch draws only the live prefix of a fixed pool.
const HEIGHT: Array[float] = [1.95, 1.1, 2.3, 2.35, 1.55, 2.5, 6.25]
const GRAVITY := 21.0

class Piece:
	var age: float
	var life: float
	var start: Vector3
	var velocity: Vector3
	var size: Vector3
	var spin: float
	var flight: float
	var ground: Transform3D
	var pose: Transform3D


class Batch:
	extends MultiMeshInstance3D

	var pieces: Array[Piece] = []
	var count := 0
	var recycle := 0

	func _init(shape: Mesh, capacity: int) -> void:
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = shape
		multimesh.instance_count = capacity
		multimesh.visible_instance_count = 0
		for i in capacity:
			pieces.append(Piece.new())

	func take() -> Piece:
		var index := count
		if count == pieces.size():
			index = recycle
			recycle = (recycle + 1) % count
		else:
			count += 1
		var p := pieces[index]
		p.age = 0.0
		return p

	func remove(index: int) -> void:
		count -= 1
		if index != count:
			var dead := pieces[index]
			pieces[index] = pieces[count]
			pieces[count] = dead
			multimesh.set_instance_transform(index, pieces[index].pose)


var _drops: Batch
var _tissue: Batch
var _stains: Batch
var _rng := RandomNumberGenerator.new()
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	set_physics_process(false)
	_ray.collision_mask = 1
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.radial_segments = 6
	bead.rings = 3
	_drops = _batch(bead, 224, 0.21)
	_tissue = _batch(_shred_mesh(), 56, 0.32)
	_stains = _batch(_spatter_mesh(), 80, 0.17)


func _batch(shape: Mesh, capacity: int, roughness: float) -> Batch:
	var batch := Batch.new(shape, capacity)
	var wet := StandardMaterial3D.new()
	wet.roughness = roughness
	if shape is SphereMesh:
		wet.albedo_color = Color("a0091b")
	else:
		wet.vertex_color_use_as_albedo = true
		wet.vertex_color_is_srgb = true
	batch.material_override = wet
	add_child(batch)
	return batch


# Direction is the incoming travel direction. Most of the spray kicks back
# from the entry point; a few beads carry through the other side.
func mist(at: Vector3, direction: Vector3) -> void:
	var incoming := direction.normalized()
	for i in 21:
		var kick := incoming * (2.6 if i < 5 else -1.7)
		_drop(at, kick + _radial(0.4, 3.1) + Vector3.UP * _rng.randf_range(-1.0, 2.5))
	for i in 2:
		_shred(at, _radial(0.12, 0.48) - incoming.slide(Vector3.UP) * 0.26, _rng.randf_range(0.021, 0.046))
	set_physics_process(true)


func pool(at: Vector3, kind: int) -> void:
	var hit := _floor_at(at + Vector3.UP * 0.15)
	if hit.is_empty(): return
	_stain(_surface(hit), 1.6 if kind == 6 else (0.42 if kind % 3 == 1 else 0.62), 0.0)
	set_physics_process(true)


func rupture(feet: Vector3, kind: int) -> void:
	var height := HEIGHT[kind]
	var chest := feet + Vector3.UP * height * (0.69 if kind % 3 == 2 else 0.56)
	var mass := 2.5 if kind == 6 else (0.78 if kind % 3 == 1 else 1.0)
	# Keep the silhouette readable while the body buckles and falls.
	for i in 3:
		var source := chest + Vector3.UP * _rng.randf_range(-0.29, 0.21) * height
		var jet := _radial(1.1, 4.2) + Vector3.UP * _rng.randf_range(-1.8, 3.8)
		for j in 7:
			_drop(source, jet + _radial(0.2, 1.7) + Vector3.UP * _rng.randf_range(-1.5, 1.5))
		var radius := _rng.randf_range(0.021, 0.064)
		_shred(source, jet.slide(Vector3.UP) * _rng.randf_range(0.14, 0.4), radius * mass)
	set_physics_process(true)


func _radial(low: float, high: float) -> Vector3:
	var angle := _rng.randf() * TAU
	return Vector3(cos(angle), 0, sin(angle)) * _rng.randf_range(low, high)


func _drop(at: Vector3, velocity: Vector3) -> void:
	var p := _drops.take()
	p.start = at + velocity * _rng.randf_range(0.0, 0.035)
	p.velocity = velocity
	p.life = _rng.randf_range(0.15, 0.36)
	var radius := _rng.randf_range(0.008, 0.024)
	p.size = Vector3(radius, radius + velocity.length() * 0.009, radius)


func _floor_at(at: Vector3) -> Dictionary:
	_ray.from = at + Vector3.UP * 0.24
	_ray.to = at + Vector3.DOWN * 3.6
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty() and hit.normal.y < 0.6:
		return {}
	return hit


func _surface(hit: Dictionary) -> Transform3D:
	var normal: Vector3 = hit.normal
	var x := normal.cross(Vector3.BACK).normalized().rotated(normal, _rng.randf() * TAU)
	var lift := _rng.randf_range(0.004, 0.008) + (0.006 if normal.y < 0.99 else 0.0)
	return Transform3D(Basis(x, normal, x.cross(normal)), hit.position + normal * lift)


# Solve each arc to a sampled landing point once. The same tangent frame
# seats the flesh and its satellite stain, including on the sloping deck.
func _shred(at: Vector3, offset: Vector3, radius: float) -> void:
	var hit := _floor_at(at + offset)
	var p := _tissue.take()
	p.start = at
	p.size = Vector3(radius * _rng.randf_range(0.87, 1.65), radius * 0.68, radius)
	p.spin = _rng.randf_range(9.0, 21.0) * (-1.0 if offset.x < 0.0 else 1.0)
	var lift := _rng.randf_range(0.35, 3.0)
	if hit.is_empty():
		p.ground = Transform3D.IDENTITY
		p.velocity = offset * 2.0 + Vector3.UP * lift
		p.life = 0.55
		p.flight = p.life
		return
	p.ground = _surface(hit)
	var travel := p.ground.origin + p.ground.basis.y * p.size.y * 0.48 - at
	p.flight = maxf(0.16, (lift + sqrt(maxf(0.0, lift * lift - 2.0 * GRAVITY * travel.y))) / GRAVITY)
	p.velocity = travel / p.flight + Vector3.UP * (0.5 * GRAVITY * p.flight)
	p.life = p.flight + _rng.randf_range(2.7, 5.2)


func _stain(surface: Transform3D, radius: float, delay: float) -> void:
	var p := _stains.take()
	p.age = -delay
	p.ground = surface
	p.size = Vector3(radius, 1.0, radius * _rng.randf_range(0.54, 0.97))
	p.life = _rng.randf_range(7.0, 11.0)


func _physics_process(delta: float) -> void:
	_step(_drops, delta)
	_step(_tissue, delta)
	_step(_stains, delta)
	if _drops.count + _tissue.count + _stains.count == 0:
		set_physics_process(false)


func _step(batch: Batch, delta: float) -> void:
	for i in range(batch.count - 1, -1, -1):
		var p := batch.pieces[i]
		p.age += delta
		var left := p.life - p.age
		if left <= 0.0:
			batch.remove(i)
			continue
		if batch == _drops:
			var v := p.velocity + Vector3.DOWN * (GRAVITY * p.age)
			var y := v.normalized()
			var x := y.cross(Vector3.BACK if absf(y.z) < 0.95 else Vector3.UP).normalized()
			var frame := Basis(x, y, x.cross(y))
			p.pose = Transform3D(frame * Basis.from_scale(p.size * minf(1.0, left * 12.0)), _arc(p))
		elif batch == _tissue:
			var t := p.flight - p.age
			if t > 0.0:
				var spin := Basis(Vector3(0.6, 0, 0.8), t * p.spin)
				var frame := p.ground.basis * spin
				p.pose = Transform3D(frame * Basis.from_scale(p.size * minf(1.0, left * 6.0)), _arc(p))
			else:
				if t > -delta:
					_stain(p.ground, p.size.z * 1.67, 0.0)
				elif left > 0.48:
					continue
				var size := p.size * minf(1.0, left / 0.48)
				p.pose = p.ground.translated_local(Vector3.UP * size.y * 0.48).scaled_local(size)
		else:
			if p.age > 0.38 + delta and left > 0.85:
				continue
			var spread := smoothstep(0.0, 0.38, p.age) * smoothstep(0.0, 0.85, left)
			p.pose = p.ground.scaled_local(p.size * maxf(0.0001, spread))
		batch.multimesh.set_instance_transform(i, p.pose)
	if batch.multimesh.visible_instance_count != batch.count:
		batch.multimesh.visible_instance_count = batch.count


func _arc(p: Piece) -> Vector3:
	return p.start + p.velocity * p.age + Vector3.DOWN * (0.5 * GRAVITY * p.age * p.age)


# A folded muscle belly tears down to a crooked thread. Uneven rings and
# lighter fibres on the torn side keep the exposed tissue distinct from blood.
func _shred_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector3(-1.1, 0.07, 0), Vector3(-0.71, 0.95, -0.09),
		Vector3(-0.11, 0.82, 0.14), Vector3(0.43, 0.57, 0.06),
		Vector3(0.81, 0.22, -0.17), Vector3(1.55, 0.02, -0.28)]
	for i in rings.size():
		var ring: Vector3 = rings[i]
		for j in 8:
			var angle := j * TAU / 8.0 + i * 0.18
			var r := ring.y * _rng.randf_range(0.71, 1.16)
			var tint := Color("520818").lerp(Color("ad1c30"), _rng.randf())
			if j == 2 or (i >= 3 and j == 3):
				tint = Color("c15a55")
			tool.set_color(tint)
			tool.add_vertex(Vector3(ring.x, cos(angle) * r, ring.z + sin(angle) * r * 0.74))
	for i in rings.size() - 1:
		for j in 8:
			var a := i * 8 + j
			var b := i * 8 + (j + 1) % 8
			for index: int in [a, b + 8, b, a, a + 8, b + 8]:
				tool.add_index(index)
	tool.generate_normals()
	return tool.commit()


func _spatter_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := _puddle(tool, 0, Vector3.ZERO, 1.0, 48)
	for i in 15:
		base = _puddle(tool, base, _radial(0.91, 1.58), _rng.randf_range(0.025, 0.115), 7)
	return tool.commit()


# Shallow meniscus: a darker interior with a curved, light-catching lip.
func _puddle(tool: SurfaceTool, base: int, center: Vector3, radius: float, sides: int) -> int:
	tool.set_normal(Vector3.UP)
	tool.set_color(Color("3e0410"))
	tool.add_vertex(center)
	for i in sides:
		var angle := TAU * i / sides
		var axis := Vector3(cos(angle), 0, sin(angle))
		var r := radius * (0.87 + 0.1 * sin(5.0 * angle) + _rng.randf_range(-0.09, 0.14))
		tool.set_normal(Vector3.UP)
		tool.set_color(Color("740614"))
		tool.add_vertex(center + axis * r * 0.91 + Vector3.UP * 0.0015 * radius)
		tool.set_normal((Vector3.UP + axis * 0.31).normalized())
		tool.set_color(Color("580413"))
		tool.add_vertex(center + axis * r)
	for i in sides:
		var a := base + 1 + i * 2
		var b := base + 1 + ((i + 1) % sides) * 2
		for index: int in [base, a, b, a, a + 1, b + 1, a, b + 1, b]:
			tool.add_index(index)
	return base + 1 + 2 * sides
