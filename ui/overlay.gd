extends Control

const PAPER := Color("f0f9fc")
const ASH := Color("a1bac6")
const ICE := Color("8de5f5")
const SIGNAL := Color("ff803e")
const ALARM := Color("ff5044")
const INK := Color("060f16")
const PANEL := Color("061119bf")
const RULE := Color("b2e6f141")
const SLOTS := ["Vector", "Prism", "Arc Loom", "Null Star", "Rime", "Medlink",
	"Shardstorm", "Tripline", "Comet", "Aphelion"]
const SLOT_KEYS := "1234567890"
const NOVA := Color("bdeeff")
const TINTS := [ICE, SIGNAL, Color("c5a2ff"), Color("ff6662"), Color("72abff"), Color("79e9b1"),
	Color("ffbf36"), Color("b8f94c"), Color("ff5032"), NOVA]
const KEYS := ["WASD", "SPACE", "SHIFT", "E", "LMB", "RMB", "Q", "TAB"]
const ACTIONS := ["Move", "Jump", "Dash", "Interact", "Primary", "Alternate", "Time shift", "Map"]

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
	_shade.gradient.colors = PackedColorArray([Color("050c12fc"), Color("050c12ed"), Color("050c12ad"), Color("050c1200")])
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
		if _view.get("panel", false): _interlock()
	else:
		_menu(mode)
	var fps: int = int(_view.get("fps", 0))
	if fps > 0:
		var p := Vector2(_canvas.x - 164, 48)
		_plate(p, 110, 34, PANEL, RULE)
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


# Opposed cuts keep the small readouts and the menu on the same design grid.
func _plate(p: Vector2, w: float, h: float, fill: Color, edge: Color, cut: float = 10.0) -> void:
	var path := PackedVector2Array([p + Vector2(cut, 0), p + Vector2(w, 0),
		p + Vector2(w, h - cut), p + Vector2(w - cut, h), p + Vector2(0, h), p + Vector2(0, cut)])
	draw_colored_polygon(path, fill)
	path.append(path[0])
	draw_polyline(path, edge, 1.4, true)


func _visor_corners() -> void:
	for sx: float in [1.0, -1.0]:
		for sy: float in [1.0, -1.0]:
			var p := Vector2(26 if sx > 0 else _canvas.x - 26, 25 if sy > 0 else _canvas.y - 25)
			var x := Vector2(sx, 0)
			var y := Vector2(0, sy)
			draw_polyline(PackedVector2Array([p + y * 97, p + y * 18, p + x * 18, p + x * 154]),
				Color(ICE, 0.34), 1.5, true)
			for i in range(8):
				var a := p + x * (34 + i * 16)
				draw_line(a, a + y * (7 if i % 4 == 0 else 3), Color(PAPER, 0.55), 1.6)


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
	_visor_corners()
	var grid := Color(ICE, 0.026)
	for i in range(10):
		var gx: float = x - 56 + i * 96
		draw_line(Vector2(gx, 0), Vector2(gx, _canvas.y), grid)
	for i in range(-ceili(top / 96.0), 13 + ceili(top / 96.0)):
		var gy: float = top + 44 + i * 96
		draw_line(Vector2(0, gy), Vector2(x + 808, gy), grid)
	var rail: Vector2 = origin + Vector2(-56, 92)
	draw_line(rail, rail + Vector2(0, 896), RULE, 2.0)
	draw_rect(Rect2(rail + Vector2(-1, 426 + 412 * sin(_clock * 0.32)), Vector2(3, 44)), ICE)
	for i in range(29):
		var tick: Vector2 = rail + Vector2(0, i * 32)
		draw_line(tick, tick + Vector2(14 if i % 4 == 0 else 6, 0), Color(PAPER, 0.5), 1.5)
	if mode == "title":
		_sigil(origin + Vector2(0, 86), 0.91, SIGNAL)
		_text("ORBITAL ASSAULT", origin + Vector2(83, 124), 20, ICE, 220)
		draw_rect(Rect2(origin + Vector2(307, 116), Vector2(250, 1.5)), RULE)
		_text("MISSION   /   01", origin + Vector2(565, 124), 20, ASH, 179, HORIZONTAL_ALIGNMENT_RIGHT)
		_wordmark(origin + Vector2(0, 182))
		draw_rect(Rect2(origin + Vector2(0, 392), Vector2(50, 5)), SIGNAL)
		_text("DEAD SHIFT", origin + Vector2(67, 410), 43, SIGNAL, 440, HORIZONTAL_ALIGNMENT_LEFT, true)
		_action(origin + Vector2(0, 482), "START SHIFT", "ENTER  /  CLICK")
		if _view.get("checkpoint", false):
			_key(origin + Vector2(0, 579), "C", 42)
			_text("CONTINUE FROM CHECKPOINT", origin + Vector2(58, 603), 20, PAPER)
	else:
		var paused: bool = mode == "pause"
		var accent: Color = ALARM if mode == "dead" else ICE
		var header: Vector2 = origin + Vector2(0, 76 if paused else 219)
		_sigil(header, 0.85, accent)
		_text("HELLSINK    /    DEAD SHIFT", header + Vector2(77, 35), 21, ASH)
		var title: String = "PAUSED" if paused else ("YOU DIED" if mode == "dead" else "SHIFT COMPLETE")
		_text(title, header + Vector2(-3, 157), 96, PAPER, 824, HORIZONTAL_ALIGNMENT_LEFT, true)
		_stats(header + Vector2(0, 188), accent)
		if paused:
			_pause_options(origin + Vector2(0, 366))
		else:
			var retry := "CHECKPOINT" if mode == "dead" and _view.get("checkpoint", false) else "RESTART SHIFT"
			_action(header + Vector2(0, 389), retry, "ENTER")
			_text("ESC    /    MAIN MENU", header + Vector2(0, 521), 20, ASH)
	if mode == "title" or mode == "pause":
		_controls(origin + Vector2(0, 654))


func _action(p: Vector2, label: String, key: String) -> void:
	_plate(p, 526, 78, SIGNAL, Color(PAPER, 0.45), 16)
	draw_rect(Rect2(p + Vector2(322, 18), Vector2(1.5, 42)), Color(INK, 0.36))
	var arrow: Vector2 = p + Vector2(24 + 3 * sin(_clock * 2.8), 27)
	_shape(arrow, 1, [0, 0, 8, 0, 20, 12, 8, 24, 0, 24, 12, 12], INK)
	_text(label, p + Vector2(66, 50), 30, INK, 255)
	_text(key, p + Vector2(335, 46), 18, INK, 159, HORIZONTAL_ALIGNMENT_RIGHT)


func _key(p: Vector2, label: String, width: float) -> void:
	_plate(p, width, 33, Color(ICE, 0.06), Color(ICE, 0.42), 5)
	_text(label, p + Vector2(3, 23), 16, ICE, width - 6, HORIZONTAL_ALIGNMENT_CENTER)


func _controls(p: Vector2) -> void:
	var selected := clampi(int(_view.get("slot", 0)), 0, SLOTS.size() - 1) if _view.get("mode") == "pause" else -1
	_text("IN-SHIFT CONTROLS", p + Vector2(0, 18), 17, ICE, 204)
	draw_rect(Rect2(p + Vector2(214, 11), Vector2(530, 1.5)), RULE)
	for i in range(KEYS.size()):
		var cell: Vector2 = p + Vector2(i % 4 * 196, 39 if i < 4 else 84)
		var w: float = 74 if i < 3 else 54
		var label: String = ACTIONS[i]
		if selected >= 0 and KEYS[i] in ["LMB", "RMB"]:
			label = _action_label(selected, KEYS[i] == "RMB")
		_key(cell, KEYS[i], w)
		_text(label, cell + Vector2(w + 11, 24), 20, PAPER, 170 - w)
	_text("SUIT LOADOUT", p + Vector2(0, 152), 16, ICE, 150)
	draw_rect(Rect2(p + Vector2(160, 146), Vector2(440, 1.5)), RULE)
	_text("5–6   /   TOOLS", p + Vector2(607, 152), 16, ASH, 137, HORIZONTAL_ALIGNMENT_RIGHT)
	_loadout(p + Vector2(0, 166), selected, false)
	var row := p + Vector2(0, 272)
	_key(row, "1–9  /  0", 84)
	_text("Select", row + Vector2(96, 24), 19, PAPER, 85)
	_key(row + Vector2(196, 0), "WHEEL  /  D-PAD LEFT–RIGHT", 243)
	_text("Cycle", row + Vector2(451, 24), 19, PAPER, 72)
	_key(row + Vector2(543, 0), "R  /  PAD Y", 102)
	_text("Previous", row + Vector2(657, 24), 19, PAPER, 87)
	_guide_note(p + Vector2(0, 339), 0, "RMB   Piercing echo", 272)
	_guide_note(p + Vector2(0, 369), 1, "Close-range scatter", 272)
	_guide_note(p + Vector2(310, 339), 3, "Gravity wells", 164)
	_lock_mark(p + Vector2(503, 333))
	_text("Valid special target", p + Vector2(521, 339), 17, ASH, 223)
	_guide_note(p + Vector2(310, 369), 9, "Steer with mouse  /  LMB or RMB releases nova", 434)


func _guide_note(p: Vector2, slot: int, hint: String, w: float) -> void:
	_text(SLOT_KEYS[slot], p, 17, TINTS[slot])
	draw_rect(Rect2(p + Vector2(20, -13), Vector2(2, 14)), Color(TINTS[slot], 0.65))
	_text(hint, p + Vector2(32, 0), 17, ASH, w - 32)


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
		var row: Vector2 = p + Vector2(0, 95 + i * 46)
		_key(row, keys[i], 68)
		_text(names[i], row + Vector2(90, 25), 23, PAPER)
		if i == 1:
			_text(str(_view.get("quality", "")), row + Vector2(337, 25), 22, SIGNAL, 277, HORIZONTAL_ALIGNMENT_RIGHT)
		elif i == 2:
			var sensitivity: float = float(_view.get("sensitivity", 0.0)) * 1000.0
			_text("%.2f mrad/px" % sensitivity, row + Vector2(337, 25), 22, SIGNAL, 277, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(row + Vector2(0, 40), Vector2(617, 1)), RULE)


func _device_icon(c: Vector2, slot: int, tint: Color) -> void:
	match slot:
		0: # Vector
			_shape(c, 1, [-16, 13, 0, -16, 16, 13, 0, 1], tint)
			_shape(c, 1, [-6, 13, 0, 6, 6, 13], tint)
		1: # Prism
			draw_polyline(PackedVector2Array([c + Vector2(-16, 12), c + Vector2(0, -15),
				c + Vector2(16, 12), c + Vector2(-16, 12)]), tint, 3, true)
			_shape(c, 1, [-5, 6, 0, -3, 5, 6], tint)
		2: # Arc Loom
			_shape(c, 1, [1, -15, 12, -15, 3, -3, 13, -3, -6, 17, -1, 3, -12, 3], tint)
		3: # Null Star
			draw_arc(c, 11, 0, TAU, 32, tint, 2.5, true)
			for i in range(4):
				var dir := Vector2.RIGHT.rotated(i * PI * 0.5)
				draw_line(c + dir * 6, c + dir * 17, tint, 3)
		4: # Rime
			for i in range(6):
				var dir := Vector2.UP.rotated(i * PI / 3.0)
				draw_line(c, c + dir * 16, tint, 2.5, true)
				draw_line(c + dir * 8, c + dir * 11 + dir.orthogonal() * 5, tint, 2, true)
		5: # Medlink
			_shape(c, 1, [-15, -5, -5, -5, -5, -15, 5, -15, 5, -5, 15, -5,
				15, 5, 5, 5, 5, 15, -5, 15, -5, 5, -15, 5], tint)
		6: # Shardstorm
			_shape(c, 1, [0, -18, 5, -5, 0, 15, -5, -5], tint)
			for side: float in [-1.0, 1.0]:
				_shape(c, 1, [side * 17, -10, side * 13, 5, side * 4, 14, side * 8, -2], tint)
		7: # Tripline
			var a := c + Vector2(-12, 8)
			var b := c + Vector2(12, -8)
			draw_line(a, b, tint, 2.5, true)
			draw_circle(a, 5, tint)
			draw_circle(b, 5, tint)
			draw_line(a, a + Vector2(0, -19), tint, 3)
			draw_line(b, b + Vector2(0, 19), tint, 3)
		8: # Comet
			_shape(c, 1, [-15, 16, -1, -10, 10, 1], tint)
			draw_circle(c + Vector2(6, -6), 9, tint)
			draw_line(c + Vector2(-16, 4), c + Vector2(-6, -10), tint, 2, true)
			draw_line(c + Vector2(-4, 16), c + Vector2(10, 6), tint, 2, true)
		9: # Aphelion
			_shape(c, 1, [0, -17, 4, -4, 16, 0, 4, 4, 0, 17, -4, 4, -16, 0, -4, -4], tint)
			for i in range(4):
				var angle := i * PI * 0.5
				draw_arc(c, 13, angle + 0.35, angle + 1.22, 10, tint, 2, true)


func _loadout(p: Vector2, selected: int, compact: bool, opacity: float = 1.0) -> void:
	# In flight the equipment panel already spells out the active name. Keep
	# the intervening strip to one row of glyphs and their physical keys.
	var w := 58.0 if compact else 144.0
	var h := 74.0 if compact else 44.0
	for i in range(SLOTS.size()):
		var cell := p + Vector2(i * (w + 6), 0) if compact else p + Vector2(i % 5 * (w + 6), 50 if i >= 5 else 0)
		var active := i == selected
		var tint: Color = _view.get("accent", TINTS[i]) if active else TINTS[i]
		var edge := Color(tint, opacity) if active else Color(ICE, 0.23 * opacity)
		var fill := INK.lerp(tint, 0.16) if active else INK
		_plate(cell, w, h, Color(fill, opacity * 0.87), edge, 7)
		if active:
			draw_rect(Rect2(cell + Vector2(0, h - 3), Vector2(w - 7, 3)), edge)
		_device_icon(cell + (Vector2(w * 0.5, 25) if compact else Vector2(37, 22)), i, Color(tint, opacity))
		if compact:
			_text(SLOT_KEYS[i], cell + Vector2(0, 63), 19, Color(PAPER, opacity), w, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_text(SLOT_KEYS[i], cell + Vector2(7, 28), 17, tint)
			_text(SLOTS[i], cell + Vector2(57, 28), 17, PAPER, w - 62)


func _interlock() -> void:
	var p := _canvas * 0.5 - Vector2(329,212)
	var fault: bool = _view.panel_error > 0
	var accent := ALARM if fault else ICE
	_plate(p,658,424,Color("061019fa"),accent,20)
	_text("Q-02    /    ISOLATION CONTROL",p+Vector2(34,45),21,accent)
	_text("SURGE  /  PANEL RESET" if fault else "Drain highest pressure first",p+Vector2(34,94),32,PAPER)
	_text("Incorrect order causes shock damage.",p+Vector2(34,129),19,ASH)
	for i in 3:
		var pos := p + Vector2(34+201*i,156)
		var done: bool = i in _view.drained
		var amount: int = 0 if done else _view.levels[i]
		var color := ICE if done else SIGNAL
		_plate(pos,186,176,Color("14212a"),accent if i == _view.cell else RULE,9)
		_text("[ %d ]   CELL %s" % [i+1,["A","B","C"][i]],pos+Vector2(16,35),19,PAPER)
		_text("VENTED" if done else "%d%%" % amount,pos+Vector2(16,95),38,color)
		for j in 12:
			draw_rect(Rect2(pos+Vector2(16+j*13,123),Vector2(10,25)),color if amount > j*100.0/12.0 else RULE)
	_text("1–3    DRAIN      /      D-PAD + X    SELECT      /      ESC    LEAVE",p+Vector2(34,385),18,ASH,590)

func _gameplay() -> void:
	var center: Vector2 = _canvas * 0.5
	var slot := clampi(int(_view.get("slot", 0)), 0, SLOTS.size() - 1)
	var hurt: float = clampf(float(_view.get("hurt", 0.0)), 0.0, 1.0)
	if hurt > 0.0:
		draw_texture_rect(_wound, Rect2(Vector2.ZERO, _canvas), false, Color(1, 1, 1, hurt))
		draw_rect(Rect2(Vector2.ZERO, _canvas), Color(1, 0.11, 0.01, hurt * 0.11))
	_visor_corners()
	if float(_view.get("scan_left", 0.0)) > 0.0:
		_contacts(_view.get("contacts", []))
	if _view.get("guiding", false):
		_flight(center)
	_reticle(center, slot)
	var boss_hp := float(_view.get("boss_hp", -1.0))
	if boss_hp >= 0.0:
		_regent(Vector2(center.x - 330, 39), minf(1.0, boss_hp))
	var objective: String = str(_view.get("objective", ""))
	if not objective.is_empty():
		var w: float = clampf(_body.get_string_size(objective, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 69, 220, 550 if boss_hp >= 0 else 750)
		var pos := Vector2(54, 49)
		var fade := smoothstep(3.0, 4.4, float(_view.time) - _objective_since)
		_plate(pos, w, 48, Color(PANEL, 0.72 - fade * 0.26), Color(ICE, 0.26 - fade * 0.14))
		var mark := pos + Vector2(25, 24)
		_shape(mark, 1, [0, -10, 10, 0, 0, 10, -10, 0], Color(SIGNAL, 1.0 - fade * 0.24))
		_shape(mark, 1, [0, -5, 5, 0, 0, 5, -5, 0], INK)
		_text(objective, pos + Vector2(46, 32), 23, Color(PAPER, 1.0 - fade * 0.24), w - 64)
	var toast: String = str(_view.get("toast", ""))
	var prompt: String = str(_view.get("prompt", ""))
	if not toast.is_empty():
		_notice(toast, Vector2(center.x, 196), SIGNAL)
	if not prompt.is_empty():
		_notice(prompt, Vector2(center.x, center.y + 168), PAPER)
	# Leave the map's bottom edge clear, including on a 16:9 viewport.
	var y := _canvas.y - 148
	_vitals(Vector2(54, y))
	_equipment(Vector2(_canvas.x - 514, y), slot)
	var switch_left := float(_view.get("switch_left", 0.0))
	if switch_left > 0.0:
		_loadout(Vector2(center.x - 317, y + 26), slot, true, smoothstep(0.0, 0.18, switch_left))


func _contacts(points: Array) -> void:
	for uv: Vector2 in points:
		var tip := (uv * _canvas).clamp(Vector2(12, 12), _canvas - Vector2(12, 3))
		var mark := PackedVector2Array([tip + Vector2(-9, -7), tip, tip + Vector2(9, -7)])
		draw_polyline(mark, Color(INK, 0.88), 5.0, true)
		draw_polyline(mark, SIGNAL, 2.5, true)


func _flight(center: Vector2) -> void:
	var p := Vector2(center.x - 302, _canvas.y - 265)
	_plate(p, 604, 84, PANEL, Color(NOVA, 0.65), 14)
	_device_icon(p + Vector2(37, 42), 9, NOVA)
	_text("APHELION  /  GUIDED FLIGHT", p + Vector2(74, 34), 18, NOVA, 276)
	_text("MOUSE   Steer", p + Vector2(74, 65), 16, PAPER, 135)
	_text("WASD   Move suit", p + Vector2(214, 65), 16, PAPER, 146)
	draw_rect(Rect2(p + Vector2(375, 15), Vector2(1.5, 54)), RULE)
	_text("LMB  or  RMB", p + Vector2(389, 32), 17, SIGNAL, 200, HORIZONTAL_ALIGNMENT_CENTER)
	_text("RELEASE NOVA", p + Vector2(389, 65), 23, PAPER, 200, HORIZONTAL_ALIGNMENT_CENTER)


func _regent(p: Vector2, hp: float) -> void:
	var phase := clampi(int(_view.get("boss_phase", 1)), 1, 3)
	var tint := SIGNAL.lerp(ALARM, (phase - 1) * 0.5)
	_plate(p, 660, 78, PANEL, Color(tint, 0.42), 16)
	_sigil(p + Vector2(24, 13), 0.46, tint)
	_text("THE REGENT", p + Vector2(150, 40), 34, PAPER, 360, HORIZONTAL_ALIGNMENT_CENTER, true)
	_text("PHASE  %02d" % phase, p + Vector2(515, 36), 18, tint, 120, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(3):
		var start := p + Vector2(22 + i * 208, 53)
		_meter(start, 200, 9, hp * 3.0 - i, tint)
		for j in range(1, 10):
			var tick := start + Vector2(j * 20, 10)
			draw_line(tick, tick + Vector2(0, 6 if j == 5 else 3), Color(PAPER, 0.6), 1.5)


func _notice(value: String, center: Vector2, color: Color) -> void:
	var w: float = clampf(_body.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 62, 150, 1050)
	var p: Vector2 = center - Vector2(w * 0.5, 26)
	_plate(p, w, 52, PANEL, Color(color, 0.38))
	draw_rect(Rect2(p + Vector2(0, 14), Vector2(3, 24)), color)
	draw_rect(Rect2(p + Vector2(w - 3, 14), Vector2(3, 24)), color)
	_text(value, p + Vector2(16, 34), 23, color, w - 32, HORIZONTAL_ALIGNMENT_CENTER)


# A dark keyline keeps the fine sight marks readable against both sparks and steel.
func _sight_line(a: Vector2, b: Vector2, color: Color, width: float = 2.0) -> void:
	draw_line(a, b, Color(INK, 0.88 * color.a), width + 2.2, true)
	draw_line(a, b, color, width, true)


func _sight_path(points: PackedVector2Array, color: Color, width: float = 2.0) -> void:
	draw_polyline(points, Color(INK, 0.88 * color.a), width + 2.2, true)
	draw_polyline(points, color, width, true)


func _sight_arc(c: Vector2, radius: float, angle: float, half_span: float, color: Color, width: float = 2.0) -> void:
	draw_arc(c, radius, angle - half_span, angle + half_span, 16, Color(INK, 0.88 * color.a), width + 2.2, true)
	draw_arc(c, radius, angle - half_span, angle + half_span, 16, color, width, true)


func _sight_node(p: Vector2, radius: float, color: Color) -> void:
	draw_circle(p, radius + 1.3, INK, true, -1.0, true)
	draw_circle(p, radius, color, true, -1.0, true)


func _lock_mark(c: Vector2) -> void:
	var x := Vector2(6, 0)
	var y := Vector2(0, 6)
	_sight_path(PackedVector2Array([c - y, c + x, c + y, c - x, c - y]), PAPER, 1.7)


func _reticle(c: Vector2, slot: int) -> void:
	var ready := clampf(float(_view.get("primary_ready", 1.0)), 0.0, 1.0)
	var kick := clampf(float(_view.get("kick", 0.0)), 0.0, 1.0)
	var stored := clampf(float(_view.get("stored", 0.0)), 0.0, 1.0)
	var locked := bool(_view.get("locked", false))
	var guiding := bool(_view.get("guiding", false))
	var accent: Color = _view.get("accent", TINTS[slot])
	var tint := accent.lerp(PAPER, 0.12 + 0.22 * stored)
	# The short impulse opens the sight; the actual recharge curve settles it.
	var gap := 9.0 + 6.0 * kick + 4.0 * (1.0 - ready)
	var white := ASH.lerp(PAPER, ready)
	match (9 if guiding else slot):
		0: # Vector — keep the beam axis fine as the lateral heat ticks grow.
			var heat := tint.lerp(SIGNAL, smoothstep(0.25, 1.0, stored))
			for side: float in [-1.0, 1.0]:
				var x := Vector2(side, 0)
				var y := Vector2(0, side)
				_sight_line(c + x * (gap - 2), c + x * (gap + 7), white, 1.8)
				_sight_line(c + y * (gap - 2), c + y * (gap + 3), white, 1.6)
				var tick := c + x * (gap + 11)
				var span := Vector2(0, 2 + 7 * stored)
				_sight_line(tick - span, tick + span, heat)
				if kick > 0.0:
					_sight_line(c + y * (gap + 7), c + y * (gap + 12), Color(heat, kick))
		1: # Prism — four heavy jaws flare wide and close together.
			var radius := 17.0 + 15.0 * kick + 8.0 * (1.0 - ready)
			for i in range(4):
				var angle := i * PI * 0.5
				var dir := Vector2.RIGHT.rotated(angle)
				_sight_arc(c, radius, angle, 0.33 + 0.14 * ready, tint, 3.5)
				_sight_line(c + dir * (radius - 9), c + dir * (radius - 5), white)
		2: # Arc Loom — offset conductors jump only while discharging.
			var jump := kick * sin(_clock * 41.0) * 2.0
			for side: float in [-1.0, 1.0]:
				var x := Vector2(side, 0)
				var y := Vector2(0, side * (3 + jump))
				_sight_path(PackedVector2Array([c + x * (gap + 14) - y, c + x * (gap + 6) - y,
					c + x * (gap + 8) + y, c + x * gap + y]), tint, 2.2)
			_sight_node(c - Vector2(0, gap + 4), 1.8 + 1.7 * stored, white)
		3: # Null Star — opposing wells with a node at each leading edge.
			var phase := _clock * 0.65 + kick * 0.6
			for i in range(2):
				var angle := phase + i * PI
				var radius := gap + 6.0
				_sight_arc(c, radius, angle, 0.68, tint)
				_sight_node(c + Vector2.RIGHT.rotated(angle + 0.68) * radius, 2.1 + stored, white)
		4: # Rime — six broken crystal tips grow branches as frost builds.
			for i in range(6):
				var dir := Vector2.UP.rotated(i * TAU / 6.0)
				var root := c + dir * (gap + 4 * kick)
				_sight_line(root, root + dir * (6 + stored * 5), tint)
				if stored > 0.0:
					var fork := root + dir * 3
					var wing := dir.orthogonal() * 4
					_sight_path(PackedVector2Array([fork + dir * 4 - wing, fork, fork + dir * 4 + wing]), Color(PAPER, stored), 1.6)
		5: # Medlink — open triage cross under a protective shield outline.
			for i in range(4):
				var dir := Vector2.RIGHT.rotated(i * PI * 0.5)
				_sight_line(c + dir * (gap - 1), c + dir * (gap + 6), tint, 3.5)
			var rim := gap + 11.0
			var shield := ICE if float(_view.get("shield_left", 0.0)) > 0.0 else white
			_sight_path(PackedVector2Array([c + Vector2(-rim, 4), c + Vector2(-rim, rim * 0.6),
				c + Vector2(0, rim + 4), c + Vector2(rim, rim * 0.6), c + Vector2(rim, 4)]), shield, 1.7)
		6: # Shardstorm — folded rebound angles and a split flak core.
			var flak := clampf(float(_view.get("alt_ready", 1.0)), 0.0, 1.0)
			for side: float in [-1.0, 1.0]:
				var x := Vector2(side, 0)
				var y := Vector2(0, side)
				var edge := c + x * (gap + 9)
				_sight_path(PackedVector2Array([edge - x * 9 - y * 13, edge, edge - x * 6 + y * 9,
					edge + x * 2 + y * 9]), tint, 2.3)
				_sight_node(c + y * (gap + 3 - 2 * flak), 1.5 + flak, tint.lerp(PAPER, flak))
		7: # Tripline — staggered fence posts, leaving the link open at center.
			for side: float in [-1.0, 1.0]:
				var post := c + Vector2(side * (gap + 9), 0)
				var pin := post + Vector2(0, -side * 7)
				_sight_line(post - Vector2(0, 12), post + Vector2(0, 12), tint, 2.4)
				_sight_line(pin, c + c.direction_to(pin) * 8, white, 1.6)
				_sight_node(pin, 2.5, tint)
		8: # Comet — a splash cradle with two rising salvo trails.
			_sight_arc(c, gap + 9, PI * 0.5, 0.9, tint, 2.6)
			_sight_line(c + Vector2(0, gap), c + Vector2(0, gap + 5), white)
			for side: float in [-1.0, 1.0]:
				var tip := c + Vector2(side * (gap + (0 if locked else 5)), -gap)
				_sight_line(tip + Vector2(side * 7, 13), tip, tint)
				_sight_node(tip, 2.3, white)
		9: # Aphelion — the seeking star opens into a larger flight orbit.
			var orbit := 49.0 if guiding else gap + 13.0
			for i in range(4):
				var angle := i * PI * 0.5
				var dir := Vector2.RIGHT.rotated(angle)
				var root := c + dir * gap
				var wing := dir.orthogonal() * 3.0
				_sight_path(PackedVector2Array([root - wing, root + dir * 8, root + wing]), NOVA, 1.7)
				_sight_arc(c, orbit, angle + PI * 0.25, 0.44 if guiding else 0.24, NOVA)
				if guiding:
					_sight_line(c + dir * 43, c + dir * 55, NOVA)
	# Target validity and hit confirmation must stay legible over every silhouette.
	if locked:
		_lock_mark(c)
	_sight_node(c, 1.7, PAPER)
	var hit := clampf(float(_view.get("hit", 0.0)), 0.0, 1.0)
	if hit > 0.0:
		for i in range(4):
			var diag := Vector2.RIGHT.rotated(PI * 0.25 + i * PI * 0.5)
			var start := c + diag * (11 + 6 * hit)
			_sight_line(start, start + diag * 11, Color(SIGNAL, hit), 3.0)


func _vitals(p: Vector2) -> void:
	var hp: int = clampi(int(_view.get("health", 100)), 0, 100)
	var armor: int = clampi(int(_view.get("armor", 0)), 0, 100)
	var pulse: float = 0.5 + 0.5 * sin(_clock * 6.0)
	var hp_color := ALARM.lerp(PAPER, pulse * 0.35) if hp <= 25 else SIGNAL
	var armor_color := ICE if armor > 0 else ASH
	_plate(p, 552, 100, PANEL, RULE, 15)
	_device_icon(p + Vector2(36, 43), 5, hp_color)
	_text(str(hp), p + Vector2(64, 63), 55, hp_color if hp <= 25 else PAPER, 99, HORIZONTAL_ALIGNMENT_LEFT, true)
	var badge := p + Vector2(183, 27)
	_shape(badge, 1, [0, 4, 15, 0, 30, 4, 30, 19, 25, 27, 15, 34, 5, 27, 0, 19], armor_color)
	_shape(badge, 1, [15, 6, 24, 9, 24, 18, 21, 23, 15, 27], INK)
	_text(str(armor), p + Vector2(224, 62), 47, armor_color, 82, HORIZONTAL_ALIGNMENT_LEFT, true)
	for i in range(10):
		_meter(p + Vector2(21 + i * 14, 78), 11, 6, hp * 0.1 - i, hp_color)
		_meter(p + Vector2(183 + i * 12, 78), 9, 6, armor * 0.1 - i, armor_color)
	draw_rect(Rect2(p + Vector2(323, 15), Vector2(1.5, 70)), RULE)
	_charge(p + Vector2(344, 11), 186, "SHIFT", "DASH", float(_view.get("dash", 1.0)), ICE)
	_charge(p + Vector2(344, 54), 186, "Q", "TIME SHIFT", float(_view.get("shift", 1.0)), ICE)
	_status(p - Vector2(0, 44), "SHIELD", float(_view.get("shield_left", 0.0)), ICE)
	_status(p + Vector2(164, -44), "SCAN", float(_view.get("scan_left", 0.0)), SIGNAL)


func _status(p: Vector2, label: String, seconds: float, tint: Color) -> void:
	if seconds <= 0.0:
		return
	_plate(p, 154, 35, PANEL, Color(tint, 0.48), 7)
	_text(label, p + Vector2(12, 24), 16, tint, 72)
	_text("%.1fs" % (ceilf(seconds * 10.0) * 0.1), p + Vector2(84, 24), 17, PAPER, 58, HORIZONTAL_ALIGNMENT_RIGHT)


func _action_label(slot: int, alternate: bool) -> String:
	if _view.get("guiding", false):
		return "Release nova"
	var fallback := "Alternate" if alternate else "Primary"
	match slot:
		0: fallback = "Piercing echo" if alternate else "Ion stream"
		1: fallback = "Alternate" if alternate else "Close scatter"
		3: fallback = "Alternate" if alternate else "Gravity well"
	return str(_view.get("secondary" if alternate else "primary", fallback))


func _equipment(p: Vector2, slot: int) -> void:
	var tint: Color = _view.get("accent", TINTS[slot])
	var device := str(_view.get("slot_name", SLOTS[slot])).to_upper()
	var category := "TOOL" if slot in [4, 5] else "ASSAULT"
	var special := str(_view.get("special", "")).strip_edges()
	if not special.is_empty():
		var w := clampf(_body.get_string_size(special, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 34, 126, 460)
		var hint := p + Vector2(460 - w, -32)
		_plate(hint, w, 27, PANEL, Color(tint, 0.48), 6)
		_text(special, hint + Vector2(12, 20), 17, tint, w - 24, HORIZONTAL_ALIGNMENT_CENTER)
	_plate(p, 460, 100, PANEL, RULE, 15)
	draw_rect(Rect2(p + Vector2(16, 0), Vector2(47, 3)), tint)
	_device_icon(p + Vector2(37, 50), slot, tint)
	_text("%s  /  %s" % [SLOT_KEYS[slot], category], p + Vector2(68, 37), 16, tint, 126)
	_text(device, p + Vector2(67, 72), 29, PAPER, 130, HORIZONTAL_ALIGNMENT_LEFT, true)
	draw_rect(Rect2(p + Vector2(210, 15), Vector2(1.5, 70)), RULE)
	var primary := _action_label(slot, false).to_upper()
	var secondary := _action_label(slot, true).to_upper()
	var alt_ready := float(_view.get("alt_ready", _view.get("burst", 1.0)))
	_charge(p + Vector2(230, 11), 209, "LMB", primary, float(_view.get("primary_ready", 1.0)), tint)
	_charge(p + Vector2(230, 54), 209, "RMB", secondary, alt_ready, tint)


func _charge(p: Vector2, w: float, key: String, label: String, ready: float, tint: Color) -> void:
	_text(key, p + Vector2(0, 20), 16, ASH, 53)
	_text(label, p + Vector2(58, 20), 18, PAPER if ready >= 1.0 else ASH, w - 58, HORIZONTAL_ALIGNMENT_RIGHT)
	_meter(p + Vector2(0, 28), w, 4, ready, tint)
	if ready > 0.0 and ready < 1.0:
		draw_rect(Rect2(p + Vector2(w * ready - 1, 26), Vector2(2, 8)), PAPER)


func _meter(p: Vector2, w: float, h: float, amount: float, tint: Color) -> void:
	draw_rect(Rect2(p, Vector2(w, h)), RULE)
	if amount > 0.0:
		draw_rect(Rect2(p, Vector2(w * minf(amount, 1.0), h)), tint)
