extends Control

const Run = preload("res://run.gd")
const Facility = preload("res://world/facility.gd")
const PAPER := Color("f4efe3")
const ASH := Color("b4b5af")
const SIGNAL := Color("ff702d")
const ALARM := Color("ff5035")
const INK := Color("111315")
const RULE := Color("ede9db38")
const ORIGIN := Vector2(162, 662)
const UNIT := 9.0
const TASKS := ["CYCLE AIRLOCK", "ENTER HALL", "BREAKER A", "RELAY B  /  +4 M",
	"CLEAR HALL", "LOWER GATE", "SURVIVE", "SEAL RUPTURE", "EXTRACT"]

var _run: Run
var _body := SystemFont.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.font_names = PackedStringArray(["Helvetica Neue", "Arial", "Liberation Sans", "DejaVu Sans"])
	_body.font_weight = 700


func refresh(run: Node3D) -> void:
	_run = run as Run
	queue_redraw()


func _point(at: Vector3) -> Vector2:
	return ORIGIN + Vector2(at.x, at.z) * UNIT


func _draw() -> void:
	var factor := minf(size.x / 1920.0, size.y / 1080.0)
	if not is_instance_valid(_run) or factor <= 0.0:
		return
	var corner := Vector2(size.x - 502 * factor, size.y * 0.5 - 446 * factor)
	draw_set_transform(corner, 0.0, Vector2.ONE * factor)
	draw_rect(Rect2(0, 0, 448, 804), Color("0c0f11f2"))
	draw_rect(Rect2(0, 0, 5, 70), SIGNAL)
	draw_string(_body, Vector2(24, 45), "TACTICAL MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, PAPER)
	draw_string(_body, Vector2(376, 42), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ASH)
	_arrow(Vector2(412, 35), Vector2.UP, SIGNAL)
	for x in range(18, 448, 36):
		draw_line(Vector2(x, 70), Vector2(x, 744), Color("ede9db0c"))
	for y in range(86, 744, 36):
		draw_line(Vector2(0, y), Vector2(448, y), Color("ede9db0c"))
	for y in [70, 744]:
		draw_rect(Rect2(0, y, 448, 2), RULE)
	_layout()
	_markers()


func _layout() -> void:
	var z := _run.pilot.position.z
	_room(13, -62, -30, "BREACH", z < -30)
	_room(11, -30, -6, "PROCESSING", z >= -30 and z < -6)
	_room(3, -6, 6, "AIRLOCK", z >= -6)
	for x in [-6, 6]:
		for depth in [-41, -51]:
			var pillar := Rect2(_point(Vector3(x, 0, depth)) - Vector2.ONE * UNIT, Vector2.ONE * UNIT * 2)
			draw_rect(pillar, INK)
			draw_rect(pillar, ASH, false, 2.0)
	# Upper deck crosses the lower gate. Chevrons point uphill on the east ramp.
	var deck := Rect2(_point(Vector3(-11, 4, -30)), Vector2(22, 4) * UNIT)
	var ramp := Rect2(_point(Vector3(8, 4, -26)), Vector2(3, 12) * UNIT)
	draw_rect(deck, Color("f4efe32a"))
	draw_rect(ramp, Color("f4efe32a"))
	draw_dashed_line(deck.end, deck.end - Vector2(deck.size.x, 0), ASH, 2.0, 6.0)
	draw_line(ramp.position, ramp.position + Vector2(0, ramp.size.y), ASH, 2.0)
	for i in range(5):
		var p := ramp.position + Vector2(1.5, 2 + 2 * i) * UNIT
		draw_polyline(PackedVector2Array([p + Vector2(-7, 5), p, p + Vector2(7, 5)]), ASH, 2.0, true)
	draw_string(_body, Vector2(307, deck.end.y - 11), "CATWALK +4 M", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ASH)
	for i in Facility.GATES.size():
		var gate := _point(Vector3(0, 0, Facility.GATES[i]))
		var edge := Vector2(2 * UNIT, 0)
		draw_line(gate - edge, gate + edge, INK, 7.0)
		if _run.facility.locks[i].disabled:
			draw_dashed_line(gate - edge, gate + edge, ASH, 2.0, 4.0)
		else:
			draw_line(gate - edge, gate + edge, SIGNAL, 5.0)


func _room(half_width: float, north: float, south: float, label: String, current: bool) -> void:
	var room := Rect2(_point(Vector3(-half_width, 0, north)), Vector2(2 * half_width, south - north) * UNIT)
	draw_rect(room, Color("ff702d26") if current else Color("f4efe310"))
	draw_rect(room, PAPER if current else ASH, false, 3.0)
	var y := room.get_center().y
	draw_line(Vector2(room.end.x + 8, y), Vector2(296, y), RULE, 2.0)
	draw_string(_body, Vector2(307, y + 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, SIGNAL if current else ASH)


func _markers() -> void:
	var phase := _run.phase
	var pulse := 0.5 + 0.5 * sin(_run.elapsed * 5.0)
	var target := Vector3.ZERO
	match phase:
		0: target.z = Facility.GATES[0]
		1: target.z = -8
		2: target = Facility.BREAKER
		3: target = Facility.RELAY
		5: target.z = -34 if _run.pilot.position.z < -30 else Facility.GATES[1]
		8: target.z = Facility.GATES[2]
	var combat := phase in [4, 6, 7]
	if not combat:
		var goal := _point(target)
		draw_circle(goal, 17 + 5 * pulse, Color(SIGNAL, 0.25))
		_diamond(goal)
	for enemy in _run.enemies:
		var p := _point(enemy.position)
		if combat:
			draw_circle(p, 9 + 4 * pulse, Color(ALARM, 0.3))
		draw_circle(p, 7, INK)
		draw_circle(p, 5, ALARM)
	var pilot := _run.pilot
	var forward := -pilot.basis.z
	_arrow(_point(pilot.position), Vector2(forward.x, forward.z), PAPER)
	_diamond(Vector2(32, 774))
	draw_string(_body, Vector2(56, 781), TASKS[phase], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, SIGNAL)
	draw_circle(Vector2(292, 774), 5, ALARM)
	draw_string(_body, Vector2(308, 780), "HOSTILES  %02d" % _run.enemies.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PAPER)


func _diamond(p: Vector2) -> void:
	var x := Vector2(12, 0)
	var y := Vector2(0, 12)
	var points := PackedVector2Array([p - y, p + x, p + y, p - x, p - y])
	draw_colored_polygon(points.slice(0, 4), INK)
	draw_polyline(points, SIGNAL, 3.5, true)
	draw_circle(p, 3, PAPER)


func _arrow(p: Vector2, direction: Vector2, color: Color) -> void:
	var side := direction.orthogonal() * 10
	var base := p - direction * 10
	var points := PackedVector2Array([p + direction * 15, base + side, base - side])
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[0]]), INK, 5.0, true)
	draw_colored_polygon(points, color)
