extends Control

const PAPER := Color("dfd4bc")
const ASH := Color("aaa696")
const SIGNAL := Color("ed4629")
const ALARM := Color("ff5035")
const INK := Color("111315")
const PANEL := Color("090807ab")
const RULE := Color("ede9db38")
const KEYS := ["WASD", "SPACE", "SHIFT", "E", "LMB", "RMB", "Q", "TAB"]
const ACTIONS := ["Move", "Jump", "Dash", "Interact", "Pulse", "Burst", "Time shift", "Map"]

var _view: Dictionary = {}
var _body := SystemFont.new()
var _display := SystemFont.new()
var _shade := GradientTexture2D.new()
var _wound := GradientTexture2D.new()
var _canvas := Vector2(1920, 1080)
var _clock: float = 0.0
var _last_objective := ""
var _objective_since := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.font_names = PackedStringArray(["Helvetica Neue", "Arial", "Liberation Sans", "DejaVu Sans"])
	_body.font_weight = 700
	_display.font_names = PackedStringArray(["Impact", "Roboto Condensed", "Arial Narrow", "DejaVu Sans", "Arial"])
	_display.font_weight = 800
	_display.font_stretch = 75
	_shade.width = 512
	_shade.height = 4
	_shade.fill_to = Vector2.RIGHT
	_shade.gradient = Gradient.new()
	_shade.gradient.offsets = PackedFloat32Array([0.0, 0.46, 0.72, 1.0])
	_shade.gradient.colors = PackedColorArray([Color("090b0dfc"), Color("090b0def"), Color("090b0db0"), Color("090b0d00")])
	_wound.width = 256
	_wound.height = 256
	_wound.fill = GradientTexture2D.FILL_RADIAL
	_wound.fill_from = Vector2(0.5, 0.5)
	_wound.fill_to = Vector2(0.5, 1.0)
	_wound.gradient = Gradient.new()
	_wound.gradient.offsets = PackedFloat32Array([0.0, 0.45, 0.79, 1.0])
	_wound.gradient.colors = PackedColorArray([Color("9c100000"), Color("9c100000"), Color("c8270028"), Color("dc2700a8")])


func update_view(data: Dictionary) -> void:
	_view = data
	if _last_objective != data.objective:
		_last_objective = data.objective
		_objective_since = data.time
	_clock = float(Time.get_ticks_msec()) * 0.001
	queue_redraw()


func _draw() -> void:
	if _view.is_empty() or size.x <= 0.0 or size.y <= 0.0:
		return
	var mode: String = str(_view.get("mode", "title"))
	var design_width: float = 1920.0 if mode == "play" else 1160.0
	var factor: float = minf(size.x / design_width, size.y / 1080.0)
	_canvas = size / factor
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * factor)
	if mode == "play":
		_gameplay()
	else:
		_menu(mode)
	var fps: int = int(_view.get("fps", 0))
	if fps > 0:
		var p := Vector2(_canvas.x - 146, 36)
		draw_rect(Rect2(p, Vector2(110, 34)), PANEL)
		_text("%d FPS" % fps, p + Vector2(0, 24), 17, PAPER, 110, HORIZONTAL_ALIGNMENT_CENTER)


# Positions are baselines. Bound the font size as well as the draw width so
# labels stay inside their frames across different system font metrics.
func _text(value: String, at: Vector2, px: int, color: Color, width: float = -1.0,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, large: bool = false) -> void:
	var face: Font = _display if large else _body
	if width > 0.0:
		var measured: float = face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if measured > width:
			px = maxi(12, floori(px * width / measured))
	draw_string(face, at, value, align, width, px, color)


func _shape(at: Vector2, unit: float, coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(at + Vector2(float(coords[i]), float(coords[i + 1])) * unit)
	draw_colored_polygon(points, color)


func _sigil(p: Vector2, unit: float, color: Color) -> void:
	# Match the descending trident on the application icon.
	_shape(p, unit, [0, 3, 12, 8, 12, 28, 26, 36, 26, 0, 38, 0, 38, 36,
		52, 28, 52, 8, 64, 3, 64, 36, 38, 51, 38, 60, 32, 67, 26, 60, 26, 51, 0, 36], color)


# Cut-metal lettering, drawn in a 490 x 100 design grid.
func _wordmark(p: Vector2) -> void:
	var u: float = 1.52
	_shape(p, u, [0, 9, 9, 0, 22, 0, 22, 39, 40, 39, 40, 0, 62, 0, 62, 100, 40, 100, 40, 59, 22, 59, 22, 100, 0, 100], PAPER)
	_shape(p, u, [70, 0, 124, 0, 124, 19, 92, 19, 92, 39, 118, 39, 118, 58, 92, 58, 92, 81, 124, 81, 124, 100, 70, 100], PAPER)
	for x in [132, 191]:
		_shape(p + Vector2(float(x) * u, 0), u, [0, 0, 22, 0, 22, 80, 51, 80, 51, 100, 0, 100], PAPER)
	_shape(p, u, [250, 12, 262, 0, 312, 0, 312, 19, 272, 19, 272, 36, 312, 52, 312, 88, 300, 100, 250, 100, 250, 81, 290, 81, 290, 65, 250, 49], PAPER)
	_shape(p, u, [320, 0, 342, 0, 342, 89, 331, 100, 320, 89], PAPER)
	_shape(p, u, [350, 0, 371, 0, 394, 54, 394, 0, 414, 0, 414, 100, 394, 100, 370, 45, 370, 100, 350, 100], PAPER)
	_shape(p, u, [422, 0, 444, 0, 444, 39, 464, 0, 489, 0, 464, 46, 490, 100, 464, 100, 444, 56, 444, 100, 422, 100], PAPER)
	_shape(p, u, [320, 96, 331, 107, 342, 96, 342, 105, 331, 116, 320, 105], SIGNAL)


func _menu(mode: String) -> void:
	var x: float = 120.0 + maxf(_canvas.x - 1920.0, 0.0) * 0.055
	var top: float = (_canvas.y - 1080.0) * 0.5
	var origin := Vector2(x, top)
	var veil: float = 0.12 if mode == "title" else 0.46
	draw_rect(Rect2(Vector2.ZERO, _canvas), Color(0.02, 0.026, 0.03, veil))
	draw_texture_rect(_shade, Rect2(0, 0, x + 1230, _canvas.y), false)
	var grid := Color(0.86, 0.86, 0.78, 0.032)
	for i in range(10):
		var gx: float = x - 56 + i * 96
		draw_line(Vector2(gx, 0), Vector2(gx, _canvas.y), grid)
	for i in range(-ceili(top / 96.0), 13 + ceili(top / 96.0)):
		var gy: float = top + 44 + i * 96
		draw_line(Vector2(0, gy), Vector2(x + 808, gy), grid)
	var rail: Vector2 = origin + Vector2(-56, 92)
	draw_line(rail, rail + Vector2(0, 896), RULE, 2.0)
	draw_rect(Rect2(rail + Vector2(-2, 411 + 369 * sin(_clock * 0.32)), Vector2(4, 74)), SIGNAL)
	for i in range(29):
		var tick: Vector2 = rail + Vector2(0, i * 32)
		draw_line(tick, tick + Vector2(14 if i % 4 == 0 else 6, 0), RULE, 2.0)
	if mode == "title":
		_sigil(origin + Vector2(0, 145), 1.12, SIGNAL)
		_text("MISSION   /   01", origin + Vector2(98, 189), 21, ASH)
		draw_rect(Rect2(origin + Vector2(286, 180), Vector2(457, 2)), RULE)
		_wordmark(origin + Vector2(0, 272))
		draw_rect(Rect2(origin + Vector2(0, 466), Vector2(50, 6)), SIGNAL)
		_text("DEAD SHIFT", origin + Vector2(67, 484), 43, SIGNAL, 440, HORIZONTAL_ALIGNMENT_LEFT, true)
		_action(origin + Vector2(0, 613), "START SHIFT", "ENTER  /  CLICK")
		if _view.get("checkpoint", false):
			_text("[ C ]    CONTINUE FROM CHECKPOINT", origin + Vector2(0, 747), 22, PAPER)
		_controls(origin + Vector2(0, 808))
	else:
		var paused: bool = mode == "pause"
		var accent: Color = ALARM if mode == "dead" else SIGNAL
		var header: Vector2 = origin + Vector2(0, 100 if paused else 219)
		_sigil(header, 0.85, accent)
		_text("HELLSINK    /    DEAD SHIFT", header + Vector2(77, 35), 21, ASH)
		var title: String = "PAUSED" if paused else ("YOU DIED" if mode == "dead" else "SHIFT COMPLETE")
		_text(title, header + Vector2(-3, 179), 104, PAPER, 824, HORIZONTAL_ALIGNMENT_LEFT, true)
		_stats(header + Vector2(0, 221), accent)
		if paused:
			_pause_options(origin + Vector2(0, 412))
			_controls(origin + Vector2(0, 808))
		else:
			var retry := "CHECKPOINT" if _view.get("checkpoint", false) else "RESTART SHIFT"
			_action(header + Vector2(0, 389), retry, "ENTER")
			_text("ESC    /    MAIN MENU", header + Vector2(0, 521), 20, ASH)


func _action(p: Vector2, label: String, key: String) -> void:
	_shape(p, 1, [0, 0, 526, 0, 526, 60, 508, 78, 0, 78], SIGNAL)
	var arrow: Vector2 = p + Vector2(24 + 3 * sin(_clock * 2.8), 27)
	_shape(arrow, 1, [0, 0, 8, 0, 20, 12, 8, 24, 0, 24, 12, 12], INK)
	_text(label, p + Vector2(66, 50), 30, INK, 255)
	_text(key, p + Vector2(335, 46), 18, INK, 159, HORIZONTAL_ALIGNMENT_RIGHT)


func _key(p: Vector2, label: String, width: float) -> void:
	draw_rect(Rect2(p, Vector2(width, 33)), Color("f4efe310"))
	draw_rect(Rect2(p, Vector2(width, 33)), Color("f4efe369"), false, 1.5)
	_text(label, p + Vector2(3, 23), 16, PAPER, width - 6, HORIZONTAL_ALIGNMENT_CENTER)


func _controls(p: Vector2) -> void:
	_text("CONTROLS", p + Vector2(0, 18), 17, SIGNAL)
	draw_rect(Rect2(p + Vector2(122, 11), Vector2(630, 2)), RULE)
	for i in range(KEYS.size()):
		var cell: Vector2 = p + Vector2(i % 4 * 198, 48 if i < 4 else 103)
		var w: float = 78 if i == 0 or i == 1 or i == 2 else 56
		_key(cell, KEYS[i], w)
		_text(ACTIONS[i], cell + Vector2(w + 12, 24), 20, PAPER, 172 - w)


func _stats(p: Vector2, accent: Color) -> void:
	var seconds: int = maxi(0, floori(float(_view.get("time", 0.0))))
	var labels := ["TIME", "KILLS", "SECRETS"]
	var values := ["%02d:%02d" % [floori(seconds / 60.0), seconds % 60],
		"%d / %d" % [int(_view.get("kills", 0)), int(_view.get("total", 0))],
		"%d / 3" % int(_view.get("secrets", 0))]
	for i in range(3):
		var cell: Vector2 = p + Vector2(i * 213, 0)
		draw_rect(Rect2(cell, Vector2(191, 2)), RULE)
		_text(labels[i], cell + Vector2(0, 29), 16, accent)
		_text(values[i], cell + Vector2(0, 71), 35, PAPER, 190, HORIZONTAL_ALIGNMENT_LEFT, true)


func _pause_options(p: Vector2) -> void:
	_action(p, "RESUME", "ESC")
	var names := ["Restart shift", "Quality", "Mouse sensitivity", "Quit"]
	var keys := ["R", "F", "− / +", "Q"]
	for i in range(4):
		var row: Vector2 = p + Vector2(0, 107 + i * 60)
		_key(row, keys[i], 68)
		_text(names[i], row + Vector2(90, 25), 23, PAPER)
		if i == 1:
			_text(str(_view.get("quality", "")), row + Vector2(337, 25), 22, SIGNAL, 277, HORIZONTAL_ALIGNMENT_RIGHT)
		elif i == 2:
			var sensitivity: float = float(_view.get("sensitivity", 0.0)) * 1000.0
			_text("%.2f mrad/px" % sensitivity, row + Vector2(337, 25), 22, SIGNAL, 277, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(row + Vector2(0, 46), Vector2(617, 1)), RULE)


func _gameplay() -> void:
	var center: Vector2 = _canvas * 0.5
	var hurt: float = clampf(float(_view.get("hurt", 0.0)), 0.0, 1.0)
	if hurt > 0.0:
		draw_texture_rect(_wound, Rect2(Vector2.ZERO, _canvas), false, Color(1, 1, 1, hurt))
		draw_rect(Rect2(Vector2.ZERO, _canvas), Color(1, 0.11, 0.01, hurt * 0.11))
	_reticle(center, clampf(float(_view.get("hit", 0.0)), 0.0, 1.0))
	var objective: String = str(_view.get("objective", ""))
	if not objective.is_empty():
		var w: float = clampf(_body.get_string_size(objective, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 54, 270, 750)
		var pos := Vector2(54, 49)
		var fade := smoothstep(3.0, 4.4, float(_view.time) - _objective_since)
		draw_rect(Rect2(pos, Vector2(w, 47)), Color(PANEL, 0.63 - fade * 0.28))
		draw_rect(Rect2(pos, Vector2(3, 47)), Color(SIGNAL, 1.0 - fade * 0.46))
		_text(objective, pos + Vector2(19, 32), 23, Color(PAPER, 1.0 - fade * 0.39), w - 36)
	var toast: String = str(_view.get("toast", ""))
	var prompt: String = str(_view.get("prompt", ""))
	if not toast.is_empty():
		_notice(toast, Vector2(center.x, 196), SIGNAL)
	if not prompt.is_empty():
		_notice(prompt, Vector2(center.x, center.y + 168), PAPER)
	var bottom: float = _canvas.y - 52
	_vitals(Vector2(54, bottom - 106))
	_ability(Vector2(_canvas.x - 532, bottom - 86), "dash", "SHIFT", 0)
	_ability(Vector2(_canvas.x - 370, bottom - 86), "burst", "RMB", 1)
	_ability(Vector2(_canvas.x - 208, bottom - 86), "shift", "Q", 2)


func _notice(value: String, center: Vector2, color: Color) -> void:
	var w: float = clampf(_body.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 62, 150, 1050)
	var p: Vector2 = center - Vector2(w * 0.5, 26)
	draw_rect(Rect2(p, Vector2(w, 52)), PANEL)
	draw_rect(Rect2(p, Vector2(4, 52)), SIGNAL)
	_text(value, p + Vector2(16, 34), 23, color, w - 32, HORIZONTAL_ALIGNMENT_CENTER)


func _reticle(center: Vector2, hit: float) -> void:
	for i in range(4):
		var dir: Vector2 = Vector2.RIGHT.rotated(i * PI * 0.5)
		draw_line(center + dir * 5, center + dir * 14, Color("000000b3"), 4.0)
		draw_line(center + dir * 6, center + dir * 13, PAPER, 2.0)
		if hit > 0.0:
			var diag: Vector2 = dir.rotated(PI * 0.25)
			var start: Vector2 = center + diag * (11 + 6 * hit)
			draw_line(start, start + diag * 11, Color(0, 0, 0, hit), 5.0, true)
			draw_line(start, start + diag * 11, Color(SIGNAL, hit), 3.0, true)
	draw_circle(center, 1.6, PAPER)


func _vitals(p: Vector2) -> void:
	var hp: int = clampi(int(_view.get("health", 100)), 0, 100)
	var armor: int = clampi(int(_view.get("armor", 0)), 0, 100)
	var pulse: float = 0.5 + 0.5 * sin(_clock * 6.0)
	var hp_color: Color = ALARM.lerp(PAPER, pulse * 0.35) if hp <= 25 else SIGNAL
	_shape(p, 1, [0, 0, 396, 0, 414, 18, 414, 106, 0, 106], PANEL)
	_shape(p + Vector2(21, 29), 1, [0, 11, 11, 11, 11, 0, 23, 0, 23, 11, 34, 11, 34, 23, 23, 23, 23, 34, 11, 34, 11, 23, 0, 23], hp_color)
	_text(str(hp), p + Vector2(71, 67), 61, hp_color if hp <= 25 else PAPER, 129, HORIZONTAL_ALIGNMENT_LEFT, true)
	var shield: Color = PAPER if armor > 0 else ASH
	_shape(p + Vector2(241, 31), 1, [0, 4, 15, 0, 30, 4, 30, 19, 25, 27, 15, 34, 5, 27, 0, 19], shield)
	_shape(p + Vector2(241, 31), 1, [15, 6, 24, 9, 24, 18, 21, 23, 15, 27], INK)
	_text(str(armor), p + Vector2(283, 66), 49, shield, 116, HORIZONTAL_ALIGNMENT_LEFT, true)
	for i in range(10):
		_segment(p + Vector2(20 + i * 20, 84), 17, hp - i * 10, hp_color)
		_segment(p + Vector2(241 + i * 15.5, 84), 13, armor - i * 10, shield)


func _segment(p: Vector2, width: float, amount: int, color: Color) -> void:
	draw_rect(Rect2(p, Vector2(width, 7)), RULE)
	if amount > 0:
		draw_rect(Rect2(p, Vector2(width * minf(1.0, amount * 0.1), 7)), color)


func _ability(p: Vector2, id: String, key: String, icon: int) -> void:
	var charge: float = clampf(float(_view.get(id, 1.0)), 0.0, 1.0)
	var color: Color = Color("b06c50") if charge >= 1.0 else ASH
	draw_rect(Rect2(p, Vector2(154, 86)), PANEL)
	draw_rect(Rect2(p + Vector2(0, 80), Vector2(154, 6)), RULE)
	if charge > 0.0:
		draw_rect(Rect2(p + Vector2(0, 80), Vector2(154 * charge, 6)), color)
	_text(id.to_upper(), p + Vector2(64, 35), 20, PAPER, 82)
	_text(key, p + Vector2(64, 60), 16, ASH, 82)
	var c: Vector2 = p + Vector2(33, 40)
	match icon:
		0:
			for x in [-20, -3]:
				_shape(c + Vector2(float(x), -15), 1, [0, 0, 9, 0, 21, 15, 9, 30, 0, 30, 12, 15], color)
		1:
			draw_circle(c, 6, color)
			for i in range(8):
				var dir: Vector2 = Vector2.RIGHT.rotated(i * PI * 0.25)
				draw_line(c + dir * 10, c + dir * (21 if i % 2 == 0 else 16), color, 4.0, true)
		2:
			draw_arc(c, 17, -PI * 0.5, PI, 32, color, 4.0, true)
			_shape(c, 1, [-23, 2, -17, -8, -11, 2], color)
			draw_line(c, c + Vector2(0, -10), color, 3.5)
			draw_line(c, c + Vector2(8, 5), color, 3.5, true)
