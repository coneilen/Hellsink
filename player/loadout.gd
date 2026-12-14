extends RefCounted

## Each suit module keeps its own recharge clock, even while stowed.
enum { VECTOR, PRISM, ARC, NULL_STAR, RIME, MEDLINK, SHARDSTORM, TRIPLINE, COMET, APHELION }
const NAMES := ["Vector", "Prism", "Arc Loom", "Null Star", "Rime", "Medlink", "Shardstorm", "Tripline", "Comet", "Aphelion"]
const PRIMARY := ["Ion drive", "Scatter", "Chain arc", "Gravity well", "Frost stream", "Repair + scan", "Flak fan", "Link fence", "Comet", "Guide nova"]
const SECONDARY := ["Rail vent", "Twin blast", "Arc seed", "Implode", "Shatter", "Converter", "Flak core", "Snap all", "Seek salvo", "Seek nova"]
const COLORS := [Color("47e8ff"), Color("ff9139"), Color("c185ff"), Color("ff4267"), Color("629eff"), Color("53f5a0"), Color("ffbf36"), Color("b8f94c"), Color("ff5032"), Color("bdeeff")]
const INTERVAL := [0.14, 0.78, 0.30, 1.25, 0.09, 12.0, 0.77, 0.62, 0.86, 32.0]
const RECHARGE := [2.6, 2.4, 3.5, 1.0, 4.8, 14.0, 1.45, 0.75, 4.5, 32.0]
const SWAP := 0.23
const EQUIP_POINT := 0.13

var slot := VECTOR
var previous := PRISM
var switch_left := 0.0
var shield_left := 0.0
var scan_left := 0.0
var _swap := 0.0
var _shown := VECTOR
var _primary: Array[float] = []
var _secondary: Array[float] = []
var _run
var _frozen: Dictionary = {}
var _chill: Dictionary = {}
var _heat := 0.0
var _cycle := 0.0
var _intercept := 0.0
var _target_id := 0
var _rng := RandomNumberGenerator.new()
var kick := 0.0
var locked := false

func setup(mission) -> void:
	_run = mission
	_primary.resize(NAMES.size())
	_secondary.resize(NAMES.size())
	_primary.fill(0.0)
	_secondary.fill(0.0)
	_show()

func select(index: int, instant := false) -> void:
	index = wrapi(index, 0, NAMES.size())
	if index == slot: return
	_run.fields.let_go()
	_run.pulse_requested = false
	_run.burst_requested = false
	previous = slot
	slot = index
	locked = false
	kick = 0.0
	_swap = 0.0 if instant else SWAP
	switch_left = 1.75
	if instant:
		_show()
	else:
		_run.audio.cue("equip")

func _show() -> void:
	_shown = slot
	_run.pilot.equip(slot, COLORS[slot])

func tick(dt: float) -> void:
	for i in NAMES.size():
		_primary[i] = maxf(0.0, _primary[i] - dt)
		_secondary[i] = maxf(0.0, _secondary[i] - dt)
	switch_left = maxf(0, switch_left - dt)
	shield_left = maxf(0, shield_left - dt)
	scan_left = maxf(0, scan_left - dt)
	kick = maxf(0, kick - dt * 3.6)
	_heat = maxf(0, _heat - dt * (0.14 if slot == VECTOR else 0.41))
	_intercept -= dt
	if _cycle > 0:
		_cycle -= dt
		if _cycle <= 0: _run.audio.cue("cycle")
	_swap = maxf(0, _swap - dt)
	if _shown != slot and _swap <= EQUIP_POINT:
		_show()
	_run.pilot.module_pose(sin(PI * _swap / SWAP), primary_ready())
	var view: Camera3D = _run.pilot.camera
	var eye := view.global_position
	var result: Dictionary = _run._trace(eye, eye - view.global_basis.z * 70, 5)
	var target = result.get("collider")
	_target_id = target.get_instance_id() if target != null and target.has_method("take_hit") else 0
	locked = _target_id != 0
	if slot == ARC: locked = _run.fields.seed_on_line(eye, result.get("position", eye - view.global_basis.z*70)) != null
	if slot == RIME: locked = _frozen.has(_target_id)
	if slot == NULL_STAR: locked = _run.fields.wells() > 0
	if slot == TRIPLINE: locked = not _run.fields.wires.is_empty()
	if slot == MEDLINK: locked = shield_left > 0
	_run.pilot.module_state(stored(), alt_ready())
	for id in _frozen.keys():
		_frozen[id] -= dt
		if _frozen[id] <= 0: _frozen.erase(id)
	for id in _chill.keys():
		_chill[id] -= dt * 0.32
		if _chill[id] <= 0: _chill.erase(id)

func stored() -> float:
	match slot:
		VECTOR: return _heat
		PRISM, SHARDSTORM: return primary_ready()
		ARC: return 1.0 if _run.fields.has_seed() else 0.0
		NULL_STAR: return _run.fields.wells() / 3.0
		RIME: return 1.0 if _frozen.has(_target_id) else float(_chill.get(_target_id,0.0))
		MEDLINK: return maxf(shield_left / 3.5, scan_left / 6.0)
		TRIPLINE: return _run.fields.wires.size() / 3.0
		COMET: return alt_ready()
		APHELION: return primary_ready()
	return 0

func primary_ready() -> float:
	return clampf(1.0 - _primary[slot] / float(INTERVAL[slot]), 0.0, 1.0)

func alt_ready() -> float:
	return 1.0 - _secondary[slot] / float(RECHARGE[slot])

func can_fire() -> bool:
	return _swap <= 0.045

func hint() -> String:
	match slot:
		VECTOR: return "HEAT  %02d%%" % roundi(100 * _heat) if _heat > 0.05 else ""
		PRISM: return "CYCLING" if _primary[slot] > 0.12 else ""
		ARC: return "OVERLOAD READY" if locked else "Arc seed + chain = overload"
		NULL_STAR: return "%d / 3  WELLS" % _run.fields.wells()
		RIME: return "BRITTLE" if locked else "CHILL  %02d%%" % roundi(stored()*100)
		MEDLINK: return "CONVERTING TO ARMOR" if shield_left > 0 else ""
		SHARDSTORM: return "FLAK CORE READY" if alt_ready() == 1 else ""
		TRIPLINE: return "%d / 3  FILAMENTS" % _run.fields.wires.size()
		COMET: return "SALVO LOCK" if locked and alt_ready() >= 1.0 else ""
		APHELION:
			if _run.fields.guiding(): return "GUIDANCE LIVE"
			if _primary[slot] > 0: return "RECOVERING  %.1fs" % _primary[slot]
			return "MANUAL / SEEKING"
	return ""

func _point(foe) -> Vector3:
	return foe.global_position + Vector3.UP * float(foe.HEIGHT[foe.kind]) * 0.58

func _hit(foe, at: Vector3, direction: Vector3, amount: int, force: float) -> void:
	if foe.is_queued_for_deletion(): return
	var id: int = foe.get_instance_id()
	if slot != RIME and _frozen.has(id):
		_frozen.erase(id)
		amount += 74
		_run.audio.cue("ice_break", at)
		_run.fx.ring_fx(at, 1.5, COLORS[RIME])
		_run.air.flash(at, COLORS[RIME], 3.0, 3.4, 0.22)
	foe.take_hit(amount, direction * force)
	if not foe.is_queued_for_deletion():
		_run.viscera.mist(at, direction)
	_run.hit = 1.0

func _freeze(foe, duration: float) -> void:
	foe.inflict_stasis(duration)
	_frozen[foe.get_instance_id()] = duration
	_chill.erase(foe.get_instance_id())

func intercept(at: Vector3) -> void:
	_run.armor = mini(100, _run.armor + 4)
	_run.fx.arc_fx(at, _run.pilot.pulse_origin(), COLORS[MEDLINK])
	_run.air.flash(at, COLORS[MEDLINK], 2.8, 2.4, 0.2)
	if _intercept <= 0:
		_run.audio.cue("intercept", at)
		_intercept = 0.18

func _blast(at: Vector3, radius: float, amount: int, tint: Color, shatter := false) -> void:
	_run.fx.energy_burst(at, radius * 0.83, tint)
	_run.air.flash(at, tint, radius * 1.48, 7.8, 0.45)
	for foe in _run.enemies.duplicate():
		var pos := _point(foe)
		if pos.distance_to(at) > radius or not _run._trace(at, pos, 1).is_empty(): continue
		var damage := amount
		if shatter:
			if _frozen.has(foe.get_instance_id()):
				damage += 195
				_frozen.erase(foe.get_instance_id())
			else: _freeze(foe, 1.9)
		_run.fx.arc_fx(at, pos, tint)
		_hit(foe, pos, at.direction_to(pos), damage, 4.5)

func _chain(lead, at: Vector3) -> void:
	var visited := [lead]
	for step in 3:
		var nearest = null
		var best := 7.8
		for candidate in _run.enemies:
			if candidate in visited: continue
			var point := _point(candidate)
			var gap := at.distance_to(point)
			if gap < best and _run._trace(at, point, 1).is_empty():
				nearest = candidate
				best = gap
		if nearest == null: break
		var end := _point(nearest)
		visited.append(nearest)
		_run.fx.arc_fx(at, end, COLORS[ARC])
		_run.air.ribbon(at, end, COLORS[ARC])
		_hit(nearest, end, at.direction_to(end), 44 - 8 * step, 1.6)
		at = end

func _cast(dir: Vector3, amount: int, intensity := 1.0) -> void:
	var eye: Vector3 = _run.pilot.camera.global_position
	var origin: Vector3 = _run.pilot.pulse_origin()
	var result: Dictionary = _run._trace(eye, eye + dir * 86.0, 5)
	var end: Vector3 = result.get("position", eye + dir * 86.0)
	if slot == ARC:
		var seed = _run.fields.seed_on_line(eye, end)
		if seed:
			_run.fx.arc_fx(origin, seed.position, COLORS[slot])
			_run.air.ribbon(origin, seed.position, COLORS[slot], 1.3)
			_run.fields.detonate(seed, true)
			return
		_run.fx.arc_fx(origin, end, COLORS[slot])
	elif slot == RIME:
		_run.fx.ray_fx(origin, end, COLORS[RIME], 0.32)
		for i in 4:
			_run.air.puff(end + eye.direction_to(end) * -0.1, Vector3(_rng.randf_range(-0.7,0.7),0.3,_rng.randf_range(-0.7,0.7)), Color(0.24,0.55,0.82,0.37), 0.13, 0.65, 0.63, 2)
	else:
		_run.fx.ray_fx(origin, end, COLORS[slot], intensity)
	_run.air.flash(end - dir * 0.22, COLORS[slot], 2.8, 2.75, 0.145)
	_run.air.ribbon(origin, end, COLORS[slot], 0.48 if slot == VECTOR else 0.81)
	var foe = result.get("collider")
	if foe == null: return
	if not foe.has_method("take_hit"):
		if slot == VECTOR: _run.fx.fleck(end, result.normal, false)
		return
	if slot == RIME:
		var id: int = foe.get_instance_id()
		_chill[id] = float(_chill.get(id, 0.0)) + 0.31
		if _chill[id] >= 1.0:
			_freeze(foe, 2.35)
			_run.fx.ring_fx(end, 0.87, COLORS[RIME])
	_hit(foe, end, dir, amount, 2.25 * intensity)
	if slot == ARC: _chain(foe, end)

func _phase_rail() -> void:
	var start: Vector3 = _run.pilot.camera.global_position
	var direction: Vector3 = -_run.pilot.camera.global_basis.z
	var end := start + direction * 95
	var query := PhysicsRayQueryParameters3D.create(start, end, 5)
	var excluded: Array[RID] = []
	for i in 16:
		var contact := _run.pilot.get_world_3d().direct_space_state.intersect_ray(query) as Dictionary
		if contact.is_empty(): break
		var foe = contact.collider
		if not foe.has_method("take_hit"):
			end = contact.position
			break
		excluded.append(contact.rid)
		query.exclude = excluded
		_hit(foe, contact.position, direction, 128 + roundi(128 * _heat), 4.0)
	_run.fx.ray_fx(_run.pilot.pulse_origin(), end, COLORS[VECTOR], 2.4)
	_run.fx.energy_burst(end - direction * 0.18, 1.35 + 1.1 * _heat, COLORS[VECTOR])
	_run.air.ribbon(start, end, COLORS[VECTOR], 1.5 + _heat)
	_run.air.flash(end - direction * 0.2, COLORS[VECTOR], 5.5, 5.0, 0.22)
	_heat = 0.0
	_primary[VECTOR] = 0.22
	_run.audio.cue("pierce")

func fragment(foe, at: Vector3, dir: Vector3) -> void:
	_hit(foe, at, dir, 15, 1.4)

func _scatter(twin: bool) -> void:
	var camera: Camera3D = _run.pilot.camera
	var eye := camera.global_position
	var origin: Vector3 = _run.pilot.pulse_origin()
	var axes := camera.global_basis
	var count := 30 if twin else 16
	var spread := 0.176 if twin else 0.115
	var turn := _rng.randf_range(0, TAU)
	var amounts := {}
	var marks := {}
	# Stratified disc instead of the old flat fan. Resolve simultaneous hits
	# together so the whole volley pushes a creature in a single motion.
	for i in count:
		var radius := sqrt(float(i) / count) * spread * _rng.randf_range(0.87,1.13)
		var offset := Vector2.from_angle(turn + 2.39996 * i) * radius
		var aim := (axes.x * offset.x + axes.y * offset.y * 0.83 - axes.z).normalized()
		var hit: Dictionary = _run._trace(eye, eye + aim * 37, 5)
		var at: Vector3 = hit.get("position", eye + aim * 37)
		_run.fx.scatter_line(origin, at)
		if hit.is_empty(): continue
		if hit.collider.has_method("take_hit"):
			var scale := 1.0 - smoothstep(5.0,23.0,eye.distance_to(at)) * 0.73
			amounts[hit.collider] = int(amounts.get(hit.collider, 0)) + roundi(14 * scale)
			marks[hit.collider] = at
		else:
			_run.fx.fleck(at, hit.normal, i % 6 == 0)
			if i % 3 == 0:
				_run.air.puff(at + hit.normal * 0.048, hit.normal * 1.48, Color(0.26,0.22,0.19,0.42), 0.12,0.49,0.6)
	for foe in amounts:
		_hit(foe, marks[foe], eye.direction_to(marks[foe]), amounts[foe], 7.2 if twin else 4.8)
	_run.air.discharge(origin, -axes.z, 1.72 if twin else 1.24)
	_run.audio.cue("prism")
	_cycle = 0.36 if twin else 0.29
	if twin: _primary[PRISM] = 1.02

func rocket(at: Vector3, normal: Vector3, direct) -> void:
	_run.air.explosion(at, normal, 1.25)
	_run.fx.blast_sparks(at, normal)
	_run.audio.cue("detonation", at)
	_run.pilot.shock(at, 1.0)
	for foe in _run.enemies.duplicate():
		var pos := _point(foe)
		var distance := at.distance_to(pos)
		if foe != direct and (distance > 6.0 or not _run._trace(at, pos, 1).is_empty()): continue
		var weight := 1.0 - smoothstep(0.75,6.0,distance)
		var damage := 180 if foe == direct else roundi(18 + 113 * weight)
		_hit(foe, pos, at.direction_to(pos), damage, 2.5 + 6.0 * weight)

func _feedback(alt: bool) -> void:
	kick = 1.0
	_run.pilot.discharge(slot, alt)
	if slot in [PRISM, SHARDSTORM, COMET, APHELION]: return
	_run.air.flash(_run.pilot.pulse_origin(), COLORS[slot], 2.8, 1.7 if alt else 0.91, 0.14)

func _nova(guided: bool) -> void:
	_primary[APHELION] = INTERVAL[APHELION]
	_secondary[APHELION] = RECHARGE[APHELION]
	_run.fields.launch(8, 0, guided)
	_run.audio.cue("aphelion")

func primary() -> void:
	if _primary[slot] > 0 or not can_fire(): return
	var axes: Basis = _run.pilot.camera.global_basis
	var aim := -axes.z
	_primary[slot] = INTERVAL[slot]
	_feedback(false)
	match slot:
		VECTOR:
			_heat = minf(1.0, _heat + 0.12)
			_primary[slot] = lerpf(0.14, 0.079, _heat)
			_cast(aim, 22, 0.56 + _heat * 0.51)
			_run.audio.cue("vector")
		PRISM: _scatter(false)
		ARC:
			_cast(aim, 48)
			_run.audio.cue("chain")
		NULL_STAR:
			_run.fields.launch(5)
			_run.audio.cue("singularity")
		RIME:
			_cast(aim, 8, 0.74)
			_run.audio.cue("frost")
		MEDLINK:
			_run.health = mini(100, _run.health + 35)
			_run.armor = mini(100, _run.armor + 25)
			scan_left = 6.0
			_run.audio.cue("scan")
			_run.fx.ring_fx(_run.pilot.position + Vector3.UP * 0.1, 12.0, COLORS[slot])
			_run.audio.cue("medlink")
			_run._notify("SUIT RESTORED  /  BIOSCAN ACTIVE")
		SHARDSTORM:
			var eye: Vector3 = _run.pilot.camera.global_position
			_run.fields.scatter(eye + aim * 0.21, aim, 0.29, 5)
			_run.air.discharge(_run.pilot.pulse_origin(), aim, 1.0)
			_run.audio.cue("shards")
		TRIPLINE:
			if not _run.fields.lay_wire():
				_primary[slot] = 0.0
				_run._notify("NO SURFACE IN RANGE")
		COMET:
			_run.fields.launch(7)
			_run.audio.cue("comet")
		APHELION: _nova(true)

func secondary() -> void:
	if _secondary[slot] > 0 or not can_fire(): return
	if slot == PRISM and _primary[PRISM] > 0: return
	if slot == NULL_STAR and _run.fields.wells() == 0:
		_run._notify("NO ACTIVE GRAVITY WELL")
		return
	if slot == TRIPLINE and _run.fields.wires.is_empty():
		_run._notify("NO FILAMENTS ACTIVE")
		return
	var center: Vector3 = _run.pilot.position + Vector3.UP
	_secondary[slot] = RECHARGE[slot]
	_feedback(true)
	match slot:
		VECTOR:
			_phase_rail()
		PRISM: _scatter(true)
		ARC:
			_run.fields.launch(6)
			_run.audio.cue("arc_seed")
			_run._notify("ARC SEED  /  PULSE TO OVERLOAD")
		NULL_STAR: _run.fields.collapse_stars()
		RIME:
			_blast(center, 10.5, 36, COLORS[slot], true)
			_run.fields.sweep(center, 7.0)
			_run.audio.cue("ice_break")
		MEDLINK:
			shield_left = 3.5
			_run.audio.cue("barrier")
			_run.fx.ring_fx(center, 2.45, COLORS[slot])
			_run._notify("CONVERTER  /  INCOMING ENERGY TO ARMOR")
		SHARDSTORM:
			_run.fields.launch(10)
			_run.audio.cue("shards")
		TRIPLINE: _run.fields.snap_all()
		COMET:
			_run.fields.salvo()
			_primary[COMET] = INTERVAL[COMET]
			_run.audio.cue("comet")
		APHELION: _nova(false)

func detonation(at: Vector3, style: int, combo: bool) -> void:
	match style:
		5: _blast(at, 8.0 if combo else 5.6, 240 if combo else 166, COLORS[NULL_STAR])
		6:
			_blast(at, 8.5 if combo else 3.2, 198 if combo else 52, COLORS[ARC])
			_run.audio.cue("overload" if combo else "chain", at)
			return
		7:
			rocket(at, Vector3.UP, null)
			return
		8:
			_run.fx.supernova(at)
			_run.audio.cue("nova", at)
			_run.air.flash(at, COLORS[APHELION], 16.0, 14.5, 0.84)
			_run.air.explosion(at, Vector3.UP, 1.75)
			_run.fields.sweep(at, 13)
			_run.pilot.shock(at, 1.8)
			_blast(at, 13.0, 540, COLORS[APHELION])
			return
		10:
			_blast(at, 4.8, 152, COLORS[TRIPLINE])
			_run.audio.cue("snap", at)
			return
		11:
			_run.pilot.shock(at, 0.53)
			for foe in _run.enemies.duplicate():
				var pos := _point(foe)
				if at.distance_to(pos) < 3.8 and _run._trace(at, pos, 1).is_empty():
					_hit(foe, pos, at.direction_to(pos), 76, 4.5)
			return
	_run.audio.cue("implosion", at)
