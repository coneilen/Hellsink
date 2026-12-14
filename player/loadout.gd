extends RefCounted

## Each suit module keeps its own recharge clock, even while stowed.
enum { VECTOR, PRISM, ARC, NULL_STAR, RIME, MEDLINK, SHARDSTORM, TRIPLINE, COMET, APHELION }
const NAMES := ["Vector", "Prism", "Arc Loom", "Null Star", "Rime", "Medlink", "Shardstorm", "Tripline", "Comet", "Aphelion"]
const PRIMARY := ["Ion stream", "Scatter", "Chain arc", "Gravity well", "Freeze ray", "Repair + scan", "Ricochet", "Lay filament", "Comet", "Guide nova"]
const SECONDARY := ["Phase rail", "Repulse", "Arc seed", "Implode", "Shatter", "Barrier", "Shard bloom", "Snap all", "Triple flare", "Free nova"]
const COLORS := [Color("47e8ff"), Color("ff9139"), Color("c185ff"), Color("ff4267"), Color("629eff"), Color("53f5a0"), Color("ffbf36"), Color("b8f94c"), Color("ff5032"), Color("bdeeff")]
const INTERVAL := [0.115, 0.54, 0.30, 1.25, 0.13, 12.0, 0.64, 1.0, 0.60, 32.0]
const RECHARGE := [2.6, 3.2, 3.5, 1.0, 4.8, 14.0, 2.8, 0.75, 4.5, 32.0]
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
	_swap = maxf(0, _swap - dt)
	if _shown != slot and _swap <= EQUIP_POINT:
		_show()
	_run.pilot.module_pose(sin(PI * _swap / SWAP), primary_ready())
	for id in _frozen.keys():
		_frozen[id] -= dt
		if _frozen[id] <= 0: _frozen.erase(id)

func primary_ready() -> float:
	return 1.0 - _primary[slot] / float(INTERVAL[slot])

func alt_ready() -> float:
	return 1.0 - _secondary[slot] / float(RECHARGE[slot])

func can_fire() -> bool:
	return _swap <= 0.045

func hint() -> String:
	match slot:
		ARC: return "Arc seed + chain = overload"
		NULL_STAR: return "%d / 3  WELLS" % _run.fields.wells()
		TRIPLINE: return "%d / 3  FILAMENTS" % _run.fields.wires.size()
		APHELION:
			if _primary[slot] > 0: return "RECOVERING  %.1fs" % _primary[slot]
			return "MANUAL / AUTONOMOUS"
	return ""

func _point(foe) -> Vector3:
	return foe.global_position + Vector3.UP * float(foe.HEIGHT[foe.kind]) * 0.58

func _hit(foe, at: Vector3, direction: Vector3, amount: int, force: float) -> void:
	if foe.is_queued_for_deletion(): return
	foe.take_hit(amount, direction * force)
	if not foe.is_queued_for_deletion():
		_run.viscera.mist(at, direction)
	_run.hit = 1.0

func _freeze(foe, duration: float) -> void:
	foe.inflict_stasis(duration)
	_frozen[foe.get_instance_id()] = duration

func _blast(at: Vector3, radius: float, amount: int, tint: Color, shatter := false) -> void:
	_run.fx.ring_fx(at, radius, tint)
	for foe in _run.enemies.duplicate():
		var pos := _point(foe)
		if pos.distance_to(at) > radius or not _run._trace(at, pos, 1).is_empty(): continue
		var damage := amount
		if shatter:
			if _frozen.has(foe.get_instance_id()): damage += 175
			_freeze(foe, 1.9)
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
			_run.fields.detonate(seed, true)
			return
		_run.fx.arc_fx(origin, end, COLORS[slot])
	else:
		_run.fx.ray_fx(origin, end, COLORS[slot], intensity)
	var foe = result.get("collider")
	if foe == null or not foe.has_method("take_hit"): return
	if slot == RIME: _freeze(foe, 1.05)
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
		_hit(foe, contact.position, direction, 155, 4.0)
	_run.fx.ray_fx(_run.pilot.pulse_origin(), end, COLORS[VECTOR], 2.4)
	_run.audio.cue("pierce")

func fragment(foe, at: Vector3, dir: Vector3) -> void:
	_hit(foe, at, dir, 19, 1.4)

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
	_run.pilot.pulse(slot == NULL_STAR or slot == PRISM)
	match slot:
		VECTOR:
			_cast(aim, 24)
			_run.audio.cue("vector")
		PRISM:
			for i in range(-4,5):
				var fan := axes.x * i * 0.042 + axes.y * sin(i * 2.4) * 0.04
				_cast((aim + fan).normalized(), 18, 0.47)
			_run.audio.cue("prism")
		ARC:
			_cast(aim, 48)
			_run.audio.cue("chain")
		NULL_STAR:
			_run.fields.launch(5)
			_run.audio.cue("singularity")
		RIME:
			_cast(aim, 11, 0.74)
			_run.audio.cue("frost")
		MEDLINK:
			_run.health = mini(100, _run.health + 35)
			_run.armor = mini(100, _run.armor + 25)
			scan_left = 6.0
			_run.fx.ring_fx(_run.pilot.position + Vector3.UP * 0.1, 12.0, COLORS[slot])
			_run.audio.cue("medlink")
			_run._notify("SUIT RESTORED  /  BIOSCAN ACTIVE")
		SHARDSTORM:
			for i in range(-4,5): _run.fields.launch(9, i * 0.063)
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
	var center: Vector3 = _run.pilot.position + Vector3.UP
	_secondary[slot] = RECHARGE[slot]
	_run.pilot.pulse(true)
	match slot:
		VECTOR:
			_phase_rail()
		PRISM:
			_blast(center, 7.0, 88, COLORS[slot])
			_run.fields.sweep(center, 7.0)
			_run.audio.cue("burst")
		ARC:
			_run.fields.launch(6)
			_run.audio.cue("chain")
			_run._notify("ARC SEED  /  PULSE TO OVERLOAD")
		NULL_STAR:
			if not _run.fields.collapse_stars():
				_secondary[slot] = 0.0
				_run._notify("NO ACTIVE GRAVITY WELL")
		RIME:
			_blast(center, 10.5, 36, COLORS[slot], true)
			_run.audio.cue("frost")
		MEDLINK:
			shield_left = 3.5
			_run.audio.cue("barrier")
			_run.fx.ring_fx(center, 2.45, COLORS[slot])
			_run._notify("BARRIER ONLINE")
		SHARDSTORM:
			for i in 18: _run.fields.launch(9, i * TAU / 18.0)
			_run.fx.ring_fx(center, 4.0, COLORS[slot])
			_run.audio.cue("shards")
		TRIPLINE:
			if not _run.fields.snap_all():
				_secondary[slot] = 0
				_run._notify("NO FILAMENTS ACTIVE")
		COMET:
			for i in range(-1,2): _run.fields.launch(7, i * 0.155)
			_run.audio.cue("comet")
		APHELION: _nova(false)

func detonation(at: Vector3, style: int, combo: bool) -> void:
	match style:
		5: _blast(at, 8.0 if combo else 5.6, 240 if combo else 166, COLORS[NULL_STAR])
		6: _blast(at, 8.5 if combo else 3.2, 198 if combo else 52, COLORS[ARC])
		7: _blast(at, 4.0, 112, COLORS[COMET])
		8:
			_run.fx.supernova(at)
			_run.audio.cue("nova", at)
			_blast(at, 13.0, 540, COLORS[APHELION])
			return
		10:
			_blast(at, 4.8, 152, COLORS[TRIPLINE])
			_run.audio.cue("snap", at)
			return
	_run.audio.cue("implosion", at)
