extends Control

const Run = preload("res://run.gd")
const Facility = preload("res://world/facility.gd")
const Hazards = preload("res://world/hazards.gd")
const PAPER := Color("f4efe3")
const ASH := Color("b4b5af")
const SIGNAL := Color("ff702d")
const ALARM := Color("ff5035")
const INK := Color("111315")
const RULE := Color("ede9db38")
const WINDOW := Vector2(448, 672)
const CENTER_X := 162.0
const UNIT := 9.0
const LANE := 2.175 # Centre of the 3.65 m clearance beside each collapse.
const TASKS := ["CYCLE AIRLOCK", "ENTER HALL", "BREAKER A", "RELAY B  /  +4 M",
	"CLEAR HALL", "MAINTENANCE", "ENTER LAB", "PRESSURE CONTROL", "CLEAR LAB",
	"FALLEN PASSAGE", "CROSS ABYSS", "ENTER BREACH", "SURVIVE  /  01",
	"THE REGENT", "EXTRACT"]

var _run: Run
var _body := SystemFont.new()
var _window := Control.new()
var _map := Node2D.new()
var _origin_y := 0.0
var _phase := -1
var _hostiles := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.font_names = PackedStringArray(["Helvetica Neue", "Arial", "Liberation Sans", "DejaVu Sans"])
	_body.font_weight = 700
	# Clip the scrolling canvas, including strokes and pulsing markers, inside the fixed frame.
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.clip_contents = true
	_window.size = WINDOW
	add_child(_window)
	_window.add_child(_map)
	_map.draw.connect(_draw_map)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var factor := minf(size.x / 1920.0, size.y / 1080.0)
	_window.scale = Vector2.ONE * factor
	_window.position = Vector2(size.x - 502 * factor, size.y * 0.5 - 374 * factor)


func refresh(run: Node3D) -> void:
	_run = run as Run
	if not is_instance_valid(_run) or _phase != _run.phase or _hostiles != _run.enemies.size():
		queue_redraw()
	_map.queue_redraw()


func _point(at: Vector3) -> Vector2:
	return Vector2(CENTER_X, _origin_y) + Vector2(at.x, at.z) * UNIT


func _draw() -> void:
	if not is_instance_valid(_run) or _window.scale.x <= 0.0:
		_phase = -1
		return
	_phase = _run.phase
	_hostiles = _run.enemies.size()
	var corner := _window.position - Vector2(0, 72) * _window.scale
	draw_set_transform(corner, 0.0, _window.scale)
	draw_rect(Rect2(0, 0, 448, 804), Color("0c0f11f2"))
	draw_rect(Rect2(0, 0, 5, 70), SIGNAL)
	draw_string(_body, Vector2(24, 45), "TACTICAL MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, PAPER)
	draw_string(_body, Vector2(376, 42), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ASH)
	_arrow(self, Vector2(412, 35), Vector2.UP, SIGNAL)
	for y in [70, 744]:
		draw_rect(Rect2(0, y, 448, 2), RULE)
	_diamond(self, Vector2(32, 774))
	var task: String = TASKS[_phase]
	if _hostiles > 0 and _phase in [7,10]: task = "CLEAR LAB" if _phase == 7 else "CLEAR CAUSEWAY"
	draw_string(_body, Vector2(56, 781), task, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, SIGNAL)
	draw_circle(Vector2(292, 774), 5, ALARM)
	draw_string(_body, Vector2(308, 780), "HOSTILES  %02d" % _hostiles, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PAPER)


func _draw_map() -> void:
	if not is_instance_valid(_run):
		return
	# Keep more route ahead of the pilot, stopping four metres beyond either endpoint.
	_origin_y = clampf(WINDOW.y * 0.6 - _run.pilot.position.z * UNIT,
		WINDOW.y - 10 * UNIT, (4 - Facility.GATES[4]) * UNIT)
	for x in range(18, 448, 36):
		_map.draw_line(Vector2(x, 0), Vector2(x, WINDOW.y), Color("ede9db0c"))
	var grid_y := fposmod(_origin_y, 36.0)
	while grid_y < WINDOW.y:
		_map.draw_line(Vector2(0, grid_y), Vector2(WINDOW.x, grid_y), Color("ede9db0c"))
		grid_y += 36.0
	_layout()
	_hazards()
	_markers()


func _hazards() -> void:
	if _run.phase >= 3:
		var deck := Rect2(_point(Vector3(-4.5,0,-20)), Vector2(9,5) * UNIT)
		_map.draw_rect(deck, Color(ALARM, 0.28))
		_map.draw_rect(deck, ALARM, false, 1.5)
		_map.draw_string(_body, deck.position + Vector2(0,28), "LIVE", HORIZONTAL_ALIGNMENT_CENTER, deck.size.x, 15, PAPER)
	if _run.phase in [5,6]:
		var vent := Rect2(_point(Vector3(-1.4,0,-45)), Vector2(2.8,3) * UNIT)
		_map.draw_rect(vent, _run.hazards.vent_color())
	for i in Hazards.GAPS.size():
		var mid := _point(Vector3(0,0,-Hazards.GAPS[i]))
		var side: Vector2 = Vector2.RIGHT * Hazards.LANES[i] * UNIT
		var span := Vector2.DOWN * 3 * UNIT
		_map.draw_line(mid-side-span, mid-side+span, Color(ALARM,0.65), 2*UNIT)
		_map.draw_dashed_line(mid+side-span, mid+side+span, Hazards.SAFE, 4, 6)


func _layout() -> void:
	_room(13, -190, -158, "BREACH")
	_room(2, -158, -104, "ABYSS  /  -8 M")
	_room(4, -104, -78, "COLLAPSE")
	_room(9, -78, -50, "LABORATORY", 1.4)
	_room(1.4, -50, -30, "SERVICE")
	_room(11, -30, -6, "PROCESSING")
	_room(3, -6, 6, "AIRLOCK", 0)
	if _origin_y - 30 * UNIT < WINDOW.y:
		_catwalk()
	if _origin_y - 99 * UNIT < WINDOW.y and _origin_y - 83 * UNIT > 0:
		_rubble(-4, -88, LANE)
		_rubble(-0.35, -99, -LANE)
	if _origin_y - 158 * UNIT > 0:
		for x in [-6, 6]:
			for depth in [-41, -51]:
				var center := _point(Facility.OFFSET + Vector3(x, 0, depth))
				var pillar := Rect2(center - Vector2.ONE * UNIT, Vector2.ONE * UNIT * 2)
				_map.draw_rect(pillar, INK)
				_map.draw_rect(pillar, ASH, false, 2.0)
	for i in Facility.GATES.size():
		var gate := _point(Vector3(0, 0, Facility.GATES[i]))
		if gate.y < -4 or gate.y > WINDOW.y + 4:
			continue
		var edge := Vector2(2 * UNIT, 0)
		_map.draw_line(gate - edge, gate + edge, INK, 7.0)
		if _run.facility.locks[i].disabled:
			_map.draw_dashed_line(gate - edge, gate + edge, ASH, 2.0, 4.0)
		else:
			_map.draw_line(gate - edge, gate + edge, SIGNAL, 5.0)


func _room(half_width: float, north: float, south: float, label: String, south_gap: float = 2.0) -> void:
	var room := Rect2(_point(Vector3(-half_width, 0, north)), Vector2(2 * half_width, south - north) * UNIT)
	if room.end.y < -2 or room.position.y > WINDOW.y + 2:
		return
	var z := _run.pilot.position.z
	var current := z >= north and z < south
	_map.draw_rect(room, Color("ff702d26") if current else Color("f4efe310"))
	var wall := PAPER if current else ASH
	for side: float in [-1.0, 1.0]:
		var x := CENTER_X + side * half_width * UNIT
		var top := Vector2(x, room.position.y)
		var bottom := Vector2(x, room.end.y)
		_map.draw_line(top, bottom, wall, 3.0)
		if half_width > 2:
			_map.draw_line(top, Vector2(CENTER_X + side * 2 * UNIT, top.y), wall, 3.0)
		if half_width > south_gap:
			_map.draw_line(bottom, Vector2(CENTER_X + side * south_gap * UNIT, bottom.y), wall, 3.0)
	var y := room.get_center().y
	if y >= 14 and y <= WINDOW.y - 14:
		_map.draw_line(Vector2(room.end.x + 8, y), Vector2(296, y), RULE, 2.0)
		_map.draw_string(_body, Vector2(307, y + 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, SIGNAL if current else ASH)


func _rubble(west: float, north: float, lane: float) -> void:
	var block := Rect2(_point(Vector3(west, 0, north)), Vector2(4.35, 5) * UNIT)
	_map.draw_rect(block, INK)
	_map.draw_rect(block, ASH, false, 2.0)
	_map.draw_line(block.position, block.end, ASH, 2.0)
	_map.draw_line(Vector2(block.end.x, block.position.y), Vector2(block.position.x, block.end.y), ASH, 2.0)
	_chevron(_point(Vector3(lane, 0, north + 2.5)))


func _chevron(p: Vector2) -> void:
	_map.draw_polyline(PackedVector2Array([p + Vector2(-7, 5), p, p + Vector2(7, 5)]), ASH, 2.0, true)


func _catwalk() -> void:
	var deck := Rect2(_point(Vector3(-11, 4, -30)), Vector2(22, 4) * UNIT)
	var ramp := Rect2(_point(Vector3(8, 4, -26)), Vector2(3, 12) * UNIT)
	_map.draw_rect(deck, Color("f4efe32a"))
	_map.draw_rect(ramp, Color("f4efe32a"))
	_map.draw_dashed_line(deck.end, deck.end - Vector2(deck.size.x, 0), ASH, 2.0, 6.0)
	_map.draw_line(ramp.position, ramp.position + Vector2(0, ramp.size.y), ASH, 2.0)
	for i in range(5):
		_chevron(ramp.position + Vector2(1.5, 2 + 2 * i) * UNIT)
	if deck.end.y <= WINDOW.y:
		_map.draw_string(_body, Vector2(307, deck.end.y - 11), "CATWALK +4 M", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ASH)


func _objective(at: Vector3) -> Vector3:
	match _run.phase:
		0: return Vector3(0, 0, Facility.GATES[0])
		1: return Vector3(0, 0, -8)
		2: return Facility.BREAKER
		3: return Facility.RELAY
		5: return Vector3(0, 0, -50.0 if at.z < Facility.GATES[1] else Facility.GATES[1])
		6: return Vector3(0, 0, -53)
		7: return Facility.ISOLATOR if _run.enemies.is_empty() else Vector3.INF
		9:
			if at.z >= Facility.GATES[2]:
				return Vector3(0, 0, Facility.GATES[2])
			# Line up before each obstruction, then clear its far corner before turning.
			if at.z > -89:
				return Vector3(LANE, 0, -82.0 if at.x < 1 and at.z > -83 else -89.5)
			if at.z > -100:
				return Vector3(-LANE, 0, -93.0 if at.x > -1 and at.z > -94 else -100.5)
			return Vector3(0, 0, -104)
		10: return Vector3(0, Facility.OFFSET.y, Facility.GATES[3]) if _run.enemies.is_empty() else Vector3.INF
		11: return Facility.OFFSET + Vector3(0, 0, -34)
		14: return Vector3(0, Facility.OFFSET.y, Facility.GATES[4])
	return Vector3.INF


func _goal(at: Vector3, target: Vector3, pulse: float) -> void:
	var goal := _point(target)
	if goal.y >= 16 and goal.y <= WINDOW.y - 16:
		_map.draw_circle(goal, 17 + 5 * pulse, Color(SIGNAL, 0.25))
		_diamond(_map, goal)
		return
	var pilot := _point(at)
	var direction := pilot.direction_to(goal)
	var edge_y := 24.0 if direction.y < 0 else WINDOW.y - 24.0
	var tip := pilot + direction * ((edge_y - pilot.y) / direction.y)
	_arrow(_map, tip, direction, SIGNAL)
	var distance := "%d M" % ceili(at.distance_to(target))
	var badge := Rect2(tip + Vector2(18, -14), Vector2(68, 28))
	_map.draw_rect(badge, INK)
	_map.draw_string(_body, badge.position + Vector2(0, 20), distance, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 16, PAPER)


func _markers() -> void:
	var pilot := _run.pilot
	var pulse := 0.5 + 0.5 * sin(_run.elapsed * 5.0)
	var target := _objective(pilot.position)
	var combat := target == Vector3.INF
	if not combat:
		_goal(pilot.position, target, pulse)
	for enemy in _run.enemies:
		var p := _point(enemy.position)
		if p.y < -13 or p.y > WINDOW.y + 13:
			continue
		if enemy.is_boss():
			_map.draw_circle(p, 18, Color(ALARM, 0.42))
			_map.draw_arc(p, 14.0 + pulse * 2.0, 0, TAU, 36, PAPER, 2.0, true)
		if combat:
			_map.draw_circle(p, 9 + 4 * pulse, Color(ALARM, 0.3))
		_map.draw_circle(p, 7, INK)
		_map.draw_circle(p, 5, ALARM)
	var forward := -pilot.basis.z
	_arrow(_map, _point(pilot.position), Vector2(forward.x, forward.z).normalized(), PAPER)


func _diamond(canvas: CanvasItem, p: Vector2) -> void:
	var x := Vector2(12, 0)
	var y := Vector2(0, 12)
	var points := PackedVector2Array([p - y, p + x, p + y, p - x, p - y])
	canvas.draw_colored_polygon(points.slice(0, 4), INK)
	canvas.draw_polyline(points, SIGNAL, 3.5, true)
	canvas.draw_circle(p, 3, PAPER)


func _arrow(canvas: CanvasItem, p: Vector2, direction: Vector2, color: Color) -> void:
	var side := direction.orthogonal() * 10
	var base := p - direction * 10
	var points := PackedVector2Array([p + direction * 15, base + side, base - side])
	canvas.draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[0]]), INK, 5.0, true)
	canvas.draw_colored_polygon(points, color)
