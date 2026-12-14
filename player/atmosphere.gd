extends Node3D

## Actual world lights, not just glow. The moving pool is separate from the
## impact pool so a volley of ricochets can't evict a guided star's light.
const Plume = preload("res://world/plume.gd")
const LIGHTS := 24
const FLASHES := 12
const CAPACITY := 300
const TINT := [Color("ff3317"), Color("ae42ff"), Color("a7ff22"), Color("39ecff"),
	Color("ff4e0b"), Color("ff256d"), Color("a65eff"), Color("ff681c"), Color("74eaff"), Color("ffb548"), Color("ff8928")]
const REACH := [3.8, 3.1, 3.2, 3.8, 4.8, 4.8, 4.0, 6.3, 7.4, 1.55, 4.7]
const POWER := [2.8, 2.45, 2.6, 2.4, 3.7, 3.0, 3.1, 6.1, 4.9, 1.1, 3.4]

class Spark:
	var lamp := OmniLight3D.new()
	var age := 0.0
	var duration := 0.0
	var peak := 0.0

class Puff:
	var at: Vector3
	var drift: Vector3
	var tint: Color
	var radius: float
	var growth: float
	var age: float
	var life: float
	var turn: float
	var spin: float
	var noise: float
	var kind: int

var _moving: Array[OmniLight3D] = []
var _hits: Array[Spark] = []
var _cloud: Array[Puff] = []
var _smoke := MultiMesh.new()
var _used := 0
var _replace := 0
var _front := 0
var _rng := RandomNumberGenerator.new()
var _limit := LIGHTS
var _time := 0.0

func _ready() -> void:
	for i in LIGHTS:
		var lamp := OmniLight3D.new()
		_configure(lamp)
		_moving.append(lamp)
	for i in FLASHES:
		var spark := Spark.new()
		_configure(spark.lamp)
		_hits.append(spark)
	for i in CAPACITY: _cloud.append(Puff.new())
	_smoke.transform_format = MultiMesh.TRANSFORM_3D
	_smoke.use_colors = true
	_smoke.use_custom_data = true
	_smoke.mesh = QuadMesh.new()
	_smoke.instance_count = CAPACITY
	_smoke.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = _smoke
	batch.material_override = Plume.puff_material()
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

func _configure(lamp: OmniLight3D) -> void:
	lamp.visible = false
	lamp.shadow_enabled = false
	lamp.light_volumetric_fog_energy = 0.16
	lamp.omni_attenuation = 1.18
	lamp.light_specular = 0.8
	add_child(lamp)

func _light(lamp: OmniLight3D, at: Vector3, tint: Color, radius: float, energy: float) -> void:
	lamp.position = at
	lamp.light_color = tint
	lamp.omni_range = radius
	lamp.light_energy = energy
	lamp.visible = true

func begin_frame(grade: int) -> void:
	_front = 0
	_limit = 10 if grade == 0 else (18 if grade == 1 else LIGHTS)

func moving(at: Vector3, style: int, heat := 1.0) -> void:
	if _front >= _limit: return
	var radius: float = REACH[style]
	# One lamp per bright cluster, even in the first frame of a wide fan.
	for i in _front:
		if at.distance_squared_to(_moving[i].position) < radius * radius * 0.085: return
	var ripple := 0.96 + 0.04 * sin(25.0 * _time + at.x * 4.0)
	_light(_moving[_front], at, TINT[style], radius, POWER[style] * heat * ripple)
	_front += 1

func end_frame() -> void:
	for i in range(_front, LIGHTS):
		if not _moving[i].visible: break
		_moving[i].hide()

func flash(at: Vector3, tint: Color, radius: float, peak: float, duration: float) -> void:
	var weakest := _hits[0]
	for spark in _hits:
		if not spark.lamp.visible:
			weakest = spark
			break
		if spark.lamp.light_energy < weakest.lamp.light_energy: weakest = spark
	if weakest.lamp.visible and weakest.lamp.light_energy > peak: return
	weakest.age = 0
	weakest.duration = duration
	weakest.peak = peak
	_light(weakest.lamp, at, tint, radius, peak)

func ribbon(a: Vector3, b: Vector3, tint: Color, power := 1.0) -> void:
	var count := clampi(ceili(a.distance_to(b) / 3.1), 1, 5)
	for i in count:
		flash(a.lerp(b, (i + 0.62) / count), tint, 3.8, 2.1 * power, 0.115)

func puff(at: Vector3, drift: Vector3, tint: Color, diameter: float, growth: float, life: float, mode := 1) -> void:
	var index := _used
	if _used < CAPACITY:
		_used += 1
	else:
		index = _replace
		_replace = (_replace + 1) % CAPACITY
	var particle := _cloud[index]
	particle.at = at
	particle.drift = drift
	particle.tint = tint
	particle.age = 0
	particle.life = life
	particle.radius = diameter
	particle.growth = growth
	particle.spin = _rng.randf_range(-1.6,1.6)
	particle.turn = _rng.randf_range(-PI,PI)
	particle.noise = _rng.randf()
	particle.kind = mode

func exhaust(a: Vector3, b: Vector3, style: int) -> void:
	var forward := a.direction_to(b)
	var spacing := 0.27 if style == 7 else 0.34
	var count := clampi(ceili(a.distance_to(b) / spacing), 1, 5)
	for i in count:
		var point := a.lerp(b, float(i) / count) - forward * (0.29 if style == 7 else 0.11)
		var eddy := Vector3(_rng.randf_range(-0.26,0.26), _rng.randf_range(0.08,0.58), _rng.randf_range(-0.25,0.25))
		if style == 7:
			puff(point, eddy - forward * 0.54, Color(0.28,0.25,0.23,0.31), 0.125, 0.79, _rng.randf_range(0.73,1.43))
		elif style == 8:
			puff(point, eddy, Color(0.28,0.56,0.67,0.28), 0.35, 1.05, 0.67, 2)
		else:
			puff(point, eddy, Color(0.24,0.20,0.16,0.24), 0.105, 0.57, 0.8)

func discharge(at: Vector3, forward: Vector3, strength: float) -> void:
	var origin := at + forward * 0.28
	flash(origin, Color("ffac54"), 4.6, strength * 4.3, 0.11)
	for i in 5:
		var eddy := Vector3(_rng.randf_range(-0.7,0.7), _rng.randf_range(0.2,0.95), _rng.randf_range(-0.6,0.6))
		puff(origin + forward * (0.11 * i), eddy + forward * _rng.randf_range(0.7,2.3), Color(0.35,0.32,0.26,0.19), 0.085, 0.46 * strength, _rng.randf_range(0.3,0.59))

func explosion(at: Vector3, normal: Vector3, size: float) -> void:
	var airburst := normal.is_zero_approx()
	var n := normal.normalized()
	var center := at + n * 0.14
	var spread := size * 1.75
	flash(center, Color("ff7224"), 8.5 * spread, minf(15.0, 12.5 * size), 0.52)
	flash(center + n * 0.34, Color("ffddb0"), 5.4 * spread, 8.0, 0.14)
	# Distribute the lobes around the contact plane, or all around an airburst.
	var frame := Basis.IDENTITY if airburst else Basis(Quaternion(Vector3.UP, n))
	var phase := _rng.randf() * TAU
	# Fifteen pairs and seven interior pockets keep the original 37-puff budget.
	for i in 15:
		var angle := phase + TAU * (i + _rng.randf()) / 15.0
		var side := frame * Vector3(cos(angle), 0.0, sin(angle))
		var lift := _rng.randf_range(-1.0 if airburst else 0.05, 1.0)
		var dir := side * sqrt(1.0 - lift * lift) + frame.y * lift
		var speed := _rng.randf_range(2.6, 6.6) * spread
		var origin := center + dir * (0.2 * spread)
		# A slower, curling wake stays behind each tongue as the fire burns off.
		var curl := side.cross(frame.y) * _rng.randf_range(-1.4, 1.4) * spread
		var wake := dir * speed * 0.7 + curl + Vector3.UP * 0.75
		puff(origin, wake, Color(0.14, 0.105, 0.09, 0.49), 0.24 * spread,
			_rng.randf_range(1.55, 2.55) * spread, _rng.randf_range(1.25, 2.4))
		if i % 2 == 1:
			puff(center, wake * 0.55, Color(0.26, 0.19, 0.15, 0.37), 0.28 * spread,
				1.65 * spread, _rng.randf_range(1.1, 1.85))
		var flame := Color(1.0, 0.24, 0.035, 0.74).lerp(Color(1.0, 0.64, 0.16, 0.88), _rng.randf())
		puff(origin, dir * speed - curl * 0.35, flame, 0.34 * spread,
			_rng.randf_range(1.35, 2.0) * spread, _rng.randf_range(0.24, 0.52), 3)

func _process(dt: float) -> void:
	_time += dt
	for spark in _hits:
		if not spark.lamp.visible: continue
		spark.age += dt
		if spark.age >= spark.duration:
			spark.lamp.hide()
		else:
			var fade := 1.0 - spark.age / spark.duration
			spark.lamp.light_energy = spark.peak * fade * fade
	var i := 0
	while i < _used:
		var part := _cloud[i]
		part.age += dt
		if part.age >= part.life:
			_used -= 1
			_cloud[i] = _cloud[_used]
			_cloud[_used] = part
			continue
		var t := part.age / part.life
		part.drift *= exp(-dt * 3.5)
		part.drift.y += dt * (1.75 if part.kind == 1 else 2.95)
		part.at += part.drift * dt
		part.at.x += sin(_time * 3.0 + 8.0 * part.noise) * dt * 0.12
		var size := part.radius + part.growth * (1.0 - pow(1.0 - t, 2.4))
		_smoke.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), part.at))
		_smoke.set_instance_color(i, part.tint)
		_smoke.set_instance_custom_data(i, Color(t, part.turn + part.age * part.spin, part.noise, part.kind))
		i += 1
	_smoke.visible_instance_count = _used
