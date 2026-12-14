extends Node3D

## Short-lived apparitions, placed in the world rather than on the HUD. The
## player can move, look away, or run straight past any of these beats.
const SkinRig = preload("res://creatures/skin.gd")
const TYPES := [1, 0, 0, 4, 5]
const CUES := ["fright_skitter", "fright_clang", "fright_hiss", "fright_glass", "fright_abyss"]
const LIFE := [0.49, 0.86, 0.72, 0.65, 1.36]
const DEPTH := [0.95, 26.0, 35.0, 59.0, 103.0]
const TINT := [Color("ff3c17"), Color("f76b39"), Color("b8dfcb"), Color("ff9226"), Color("4ad5dc")]

var count := 0
var _run
var _actors: Array[SkinRig] = []
var _seen := [false, false, false, false, false]
var _light := OmniLight3D.new()
var _age := 0.0
var _index := -1
var _glass := MultiMesh.new()
var _pane := MultiMeshInstance3D.new()
var _glass_age := 2.0

func setup(mission: Node3D) -> void:
	_run = mission
	for kind in TYPES:
		var actor := SkinRig.new()
		add_child(actor)
		actor.hide()
		actor.build(kind)
		_actors.append(actor)
	_light.hide()
	_light.light_volumetric_fog_energy = 0.28
	_light.omni_range = 4.5
	add_child(_light)
	var chip := PrismMesh.new()
	chip.left_to_right = 0.21
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("a7cdce")
	mat.roughness = 0.13
	mat.metallic = 0.55
	chip.material = mat
	_glass.transform_format = MultiMesh.TRANSFORM_3D
	_glass.mesh = chip
	_glass.instance_count = 46
	_pane.multimesh = _glass
	_pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pane.position = Vector3(0,1.6,-63.45)
	_pane.hide()
	add_child(_pane)

func resume(depth: float) -> void:
	for i in DEPTH.size(): _seen[i] = depth > DEPTH[i]

func _start(i: int, where: Vector3) -> void:
	_seen[i] = true
	_index = i
	_age = 0
	count += 1
	_light.position = where
	_light.light_color = TINT[i]
	_light.omni_range = 9.0 if i == 4 else 3.85
	_light.show()
	_actors[i].show()
	_run.audio.cue(CUES[i], where)
	if i == 3:
		_glass_age = 0.0
		_pane.show()
	if i in [1,2,3]: _run.pilot.shock(where, 0.47)

func _splinters(dt: float) -> void:
	_glass_age += dt
	if _glass_age >= 1.15:
		_pane.hide()
		return
	for i in _glass.instance_count:
		var t := _glass_age
		var power := 0.5 + 0.5 * sin(i * 33.41)
		var x := cos(2.4*i) * (0.8 + 2.5*t)
		var y := 0.65*sin(i*98.1) + t*(4.2*power-9.7*t)
		var p := Vector3(x, maxf(-1.56, y), t*(0.9+4.3*power))
		var axes := Basis(Vector3.UP, i + 11.0*t) * Basis(Vector3.RIGHT, 17.0*t)
		var dims := Vector3(0.048, 0.08 + 0.12*power, 0.009) * (1.0-smoothstep(0.4,1.15,t))
		_glass.set_instance_transform(i, Transform3D(axes.scaled_local(dims), p))

func tick(dt: float) -> void:
	var p: Vector3 = _run.pilot.position
	if _pane.visible: _splinters(dt)
	if _index == -1:
		if not _seen[0] and p.z < -0.95 and p.z > -5.8 and _run.phase == 0:
			_start(0, Vector3(0.8,1.3,-4.1))
		elif not _seen[1] and _run.phase == 3 and p.y > 3.6 and p.z < -25.8 and p.x < 5.7:
			_start(1, Vector3(2.3,5.8,-27.8))
		elif not _seen[2] and _run.phase == 6 and p.z < -35.0 and p.z > -40:
			_start(2, Vector3(-0.62,1.86,-37.5))
		elif not _seen[3] and _run.phase == 7 and p.z < -59.0 and p.z > -63.4:
			_start(3, Vector3(0.1,2.1,-62.3))
		elif not _seen[4] and p.z < -103.0 and p.z > -113 and _run.phase in [9,10]:
			_start(4, Vector3(0,2.5,-108.5))
		else: return
	_age += dt
	var t := _age / float(LIFE[_index])
	var actor := _actors[_index]
	if t >= 1.0:
		actor.hide()
		_light.hide()
		_index = -1
		return
	var surge := sin(PI * t)
	_light.light_energy = (3.4 if _index != 4 else 7.6) * pow(surge, 0.7)
	var spin := Vector3.ZERO
	match _index:
		0:
			actor.position = Vector3(2.93 - 5.86*t, 0.06 + surge*0.24, -4.8 + 0.4*surge)
			spin.y = PI * 0.5
		1:
			# The hands rise over the left edge of the catwalk, then lose purchase.
			var rise := smoothstep(0,0.28,t) - smoothstep(0.58,1.0,t)
			actor.position = Vector3(1.7 + 0.74*rise, 1.73 + 2.18*rise, -25.5 - 1.11*rise)
			spin = Vector3(-0.21, -1.94, -0.24*surge)
		2:
			var drop := smoothstep(0.0,0.23,t) - smoothstep(0.48,0.88,t)
			actor.position = Vector3(-0.33 + 0.24*drop, 4.62 - 1.69*drop, -39.1 + 0.56*drop)
			spin = Vector3(0.08, PI + 0.15 * surge, PI + 0.19 * cos(t*7.0))
		3:
			actor.position = Vector3(-2.6 + t * 5.9, 0.17 + surge*0.73, -64.02 + surge*1.4)
			spin = Vector3(-0.23, -1.6 - 0.96*surge, 0.28 * cos(t*PI))
		4:
			actor.position = Vector3(-8 + 17*t, -5.8 + 16.8*t, -114 + 10.0*t)
			spin = Vector3(0.42, -2.21, -0.62 + t * 1.34)
			actor.scale = Vector3.ONE * 1.86
	actor.rotation = spin
	actor.animate(_age*1.9, 1.0, surge * 0.83, 0.0)
