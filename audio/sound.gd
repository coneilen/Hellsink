extends Node

const RATE := 20000
const DRONE_RATE := 6000 # The long beds only need low frequencies.
const FLAT_VOICES := 12
const WORLD_VOICES := 20

class CueSample:
	var stream: AudioStreamWAV
	var db: float
	var variation: float

var _sounds: Dictionary[String, CueSample] = {}
var _flat: Array[AudioStreamPlayer] = []
var _world: Array[AudioStreamPlayer3D] = []
var _rng := RandomNumberGenerator.new()
var _room: AudioStreamPlayer
var _pressure: AudioStreamPlayer
var _distant: AudioStreamPlayer
var _echoes: Array[AudioStreamWAV] = []
var _silence := 0.0
var _last_echo := -1
var _heat := 0.0
var _target := 0.0


func _ready() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		set_process(false)
		return
	_rng.seed = 0x5A17
	_build_effects()
	_build_horror()
	_build_echoes()
	for i in FLAT_VOICES:
		var flat := AudioStreamPlayer.new()
		add_child(flat)
		_flat.append(flat)
	for i in WORLD_VOICES:
		var world := AudioStreamPlayer3D.new()
		world.unit_size = 7.0
		world.max_distance = 55.0
		world.max_db = 0.0
		add_child(world)
		_world.append(world)
	_room = _layer(_ambience())
	_pressure = _layer(_tension())
	_distant = _layer(null)
	_rng.randomize()
	_silence = _rng.randf_range(6.5, 13.0)
	_mix_score()
	_room.play()
	_pressure.play()


func set_intensity(active: bool) -> void:
	_target = 1.0 if active else 0.0


func shutdown() -> void:
	set_process(false)
	for voice in get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null


func _process(delta: float) -> void:
	if _heat != _target:
		_heat = move_toward(_heat, _target, delta * (1.35 if _target > _heat else 0.23))
		_mix_score()
	# Count the gap from the end of the last sound, independent of either drone.
	if not _distant.playing:
		_silence -= delta * (1.0 + 1.7 * _heat)
		if _silence <= 0.0:
			_last_echo = (_last_echo + _rng.randi_range(1, _echoes.size() - 1)) % _echoes.size()
			_distant.stream = _echoes[_last_echo]
			_distant.pitch_scale = _rng.randf_range(0.62, 0.96)
			_distant.volume_db = _rng.randf_range(-20.0, -14.0) + 3.0 * _heat
			_distant.play()
			_silence = _rng.randf_range(12.0, 31.0)


func _mix_score() -> void:
	_room.volume_linear = 0.29 - 0.08 * _heat
	_pressure.volume_linear = 0.27 * _heat


func _layer(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	return player


func cue(id: String, at: Vector3 = Vector3.INF) -> void:
	var sound: CueSample = _sounds.get(id)
	if sound == null:
		return
	var pitch := 1.0 + _rng.randf_range(-sound.variation, sound.variation)
	if at == Vector3.INF:
		var flat := _take(_flat) as AudioStreamPlayer
		flat.stream = sound.stream
		flat.volume_db = sound.db
		flat.pitch_scale = pitch
		flat.play()
	else:
		var world := _take(_world) as AudioStreamPlayer3D
		world.global_position = at
		world.stream = sound.stream
		world.volume_db = sound.db
		world.pitch_scale = pitch
		world.play()


# Finished one-shots become idle automatically. Only steal the oldest if full.
func _take(pool: Array) -> Node:
	var index := 0
	for i in pool.size():
		if not pool[i].playing:
			index = i
			break
	var voice: Node = pool.pop_at(index)
	pool.append(voice)
	return voice


func _buffer(seconds: float, rate := RATE) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(roundi(seconds * rate))
	return samples


# Additive voices. Tail is time to -40 dB; bend is the initial offset in Hz.
func _tone(dst: PackedFloat32Array, hz: float, gain: float, tail: float,
		bend := 0.0, glide := 0.035, attack := 0.001, delay := 0.0) -> void:
	var start := roundi(delay * RATE)
	var peak := start + maxi(1, roundi(attack * RATE))
	var end := mini(dst.size(), peak + roundi(tail * RATE * 1.5))
	var rise := gain / (peak - start)
	var decay := exp(-4.60517 / (tail * RATE))
	var slide := exp(-1.0 / (glide * RATE))
	var step := TAU * hz / RATE
	var offset := TAU * bend / RATE
	var phase := 0.0
	var amp := 0.0
	for i in range(start, end):
		amp = amp + rise if i < peak else amp * decay
		phase += step + offset
		offset *= slide
		dst[i] += amp * sin(phase)


# Difference of two smoothed noise bands, from duct rumble to bright steam.
func _noise(dst: PackedFloat32Array, gain: float, tail: float, color: float,
		attack := 0.001, delay := 0.0) -> void:
	var start := roundi(delay * RATE)
	var peak := start + maxi(1, roundi(attack * RATE))
	var end := mini(dst.size(), peak + roundi(tail * RATE * 1.5))
	var rise := gain / (peak - start)
	var decay := exp(-4.60517 / (tail * RATE))
	var amp := 0.0
	var fast := 0.0
	var slow := 0.0
	for i in range(start, end):
		amp = amp + rise if i < peak else amp * decay
		fast += color * (_rng.randf() * 2.0 - 1.0 - fast)
		slow += color * 0.14 * (fast - slow)
		dst[i] += amp * (fast - slow)


func _metal(dst: PackedFloat32Array, hz: float, gain: float, tail: float, delay := 0.0) -> void:
	_tone(dst, hz, gain, tail, 0.0, 0.01, 0.001, delay)
	_tone(dst, hz * 1.473, gain * 0.7, tail * 0.7, 0.0, 0.01, 0.001, delay)
	_tone(dst, hz * 3.127, gain * 0.4, tail * 0.4, 0.0, 0.01, 0.001, delay)


func _wav(left: PackedFloat32Array, loop_rate := 0,
		right := PackedFloat32Array()) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	var loop := loop_rate > 0
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = loop_rate if loop else RATE
	wav.stereo = not right.is_empty()
	var data := PackedByteArray()
	var stride := 4 if wav.stereo else 2
	data.resize(left.size() * stride)
	var frames := left.size()
	for i in frames:
		# Soft saturation for overdriven transients, short de-click on one-shots.
		var level := 32760.0 if loop else 32760.0 * minf(1.0, (frames - 1 - i) / 100.0)
		var s := left[i]
		data.encode_s16(i * stride, int(level * s / sqrt(1.0 + s * s)))
		if stride == 4:
			s = right[i]
			data.encode_s16(i * stride + 2, int(level * s / sqrt(1.0 + s * s)))
	wav.data = data
	if loop:
		wav.loop_begin = 0
		wav.loop_end = frames
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return wav


func _store(id: String, samples: PackedFloat32Array, db: float, variation := 0.0) -> void:
	var sound := CueSample.new()
	sound.stream = _wav(samples)
	sound.db = db
	sound.variation = variation
	_sounds[id] = sound


func _build_effects() -> void:
	var s := _buffer(0.34)
	_tone(s, 66.0, 1.6, 0.24, 225.0, 0.019)
	_tone(s, 182.0, 0.85, 0.16, 1150.0, 0.029)
	_noise(s, 2.4, 0.083, 0.92)
	_metal(s, 645.0, 0.21, 0.18, 0.028)
	_store("pulse", s, -5.0, 0.045)

	s = _buffer(0.68)
	_tone(s, 48.0, 2.3, 0.48, 176.0, 0.028)
	_tone(s, 95.0, 0.94, 0.3, 520.0, 0.014)
	_noise(s, 3.2, 0.15, 0.96)
	_noise(s, 3.7, 0.46, 0.24, 0.009, 0.027)
	_metal(s, 282.0, 0.46, 0.28, 0.075)
	_store("burst", s, -3.5, 0.058)

	s = _buffer(0.45)
	_noise(s, 2.6, 0.35, 0.19, 0.048)
	_noise(s, 0.73, 0.2, 0.82, 0.078)
	_tone(s, 49.0, 0.85, 0.34, 330.0, 0.06, 0.026)
	_store("dash", s, -6.5, 0.07)

	s = _buffer(0.32)
	_noise(s, 1.35, 0.072, 0.78)
	_tone(s, 87.0, 1.3, 0.13, 218.0, 0.009)
	_wet_tail(s, 9, 0.092)
	_store("impact", s, -9.0, 0.19)

	s = _buffer(0.45)
	_tone(s, 72.0, 1.7, 0.37, 183.0, 0.05)
	_tone(s, 96.0, 1.0, 0.32, 171.0, 0.044)
	_noise(s, 2.45, 0.28, 0.37)
	_store("hurt", s, -5.0, 0.055)

	s = _buffer(0.86)
	_tone(s, 46.0, 1.82, 0.45, 117.0, 0.031)
	_noise(s, 3.2, 0.34, 0.19)
	_noise(s, 2.15, 0.21, 0.43, 0.015, 0.32)
	_wet_tail(s, 33, 0.59)
	_store("fall", s, -6.0, 0.07)

	s = _buffer(0.39)
	_noise(s, 1.14, 0.074, 0.74)
	_metal(s, 361.0, 0.36, 0.18)
	_tone(s, 117.0, 0.71, 0.28, -58.0, 0.042, 0.009, 0.041)
	_store("pickup", s, -8.0, 0.045)

	s = _buffer(0.28)
	_noise(s, 1.75, 0.06, 0.94)
	_metal(s, 422.0, 0.52, 0.088)
	_tone(s, 113.0, 1.1, 0.16, 95.0, 0.012, 0.001, 0.072)
	_noise(s, 1.5, 0.083, 0.58, 0.001, 0.072)
	_store("switch", s, -7.0, 0.03)

	s = _buffer(1.44)
	_metal(s, 155.0, 0.66, 0.42)
	_tone(s, 84.0, 0.65, 1.05, -46.0, 0.23, 0.18)
	_tone(s, 253.0, 0.25, 0.95, -131.0, 0.26, 0.2)
	_noise(s, 1.44, 0.94, 0.31, 0.32)
	_metal(s, 103.0, 0.7, 0.46, 0.91)
	_noise(s, 1.83, 0.3, 0.49, 0.002, 0.91)
	_store("door", s, -7.0, 0.045)

	s = _buffer(3.4)
	_metal(s, 87.0, 0.79, 2.6)
	_tone(s, 43.5, 0.98, 2.95, 84.0, 0.064)
	_tone(s, 174.8, 0.38, 2.37, -17.0, 0.34, 0.54)
	_noise(s, 0.88, 2.17, 0.11, 0.24)
	_reflect(s, 0.257, 0.39)
	_store("win", s, -6.0)

	s = _buffer(2.35)
	_noise(s, 2.8, 1.4, 0.22)
	_tone(s, 34.0, 1.2, 2.3, 143.0, 0.34)
	_tone(s, 51.0, 0.84, 2.15, 219.0, 0.31)
	_metal(s, 311.0, 0.37, 1.84)
	_store("death", s, -5.0)

	s = _buffer(0.22)
	_tone(s, 78.0, 0.82, 0.145, 72.0, 0.018)
	_noise(s, 1.5, 0.108, 0.29)
	_noise(s, 0.58, 0.12, 0.79, 0.005, 0.046)
	_metal(s, 325.0, 0.14, 0.13, 0.023)
	_store("step", s, -13.0, 0.16)

	s = _buffer(1.96)
	_metal(s, 231.0, 0.41, 1.58)
	_tone(s, 344.0, 0.24, 1.36, 25.0, 0.26, 0.23)
	_tone(s, 58.0, 0.66, 1.38, -19.0, 0.12, 0.11)
	_reflect(s, 0.181, 0.34)
	_store("secret", s, -6.5)

	s = _buffer(0.94)
	_tone(s, 494.0, 0.44, 0.66, -439.0, 0.24, 0.16)
	_tone(s, 49.0, 1.02, 0.72, 444.0, 0.12, 0.14)
	_noise(s, 1.74, 0.59, 0.34, 0.22)
	_metal(s, 185.0, 0.39, 0.54, 0.24)
	_store("shift", s, -6.0, 0.03)


func _wet_tail(s: PackedFloat32Array, count: int, duration: float) -> void:
	for i in count:
		var offset := _rng.randf_range(0.01, duration)
		var pitch := _rng.randf_range(180.0, 680.0)
		_tone(s, pitch, 0.32, 0.043, pitch * 0.97, 0.012, 0.002, offset)
		_noise(s, 0.96, 0.036, 0.67, 0.001, offset)


# A damped reflection train. Each return loses more high frequencies.
func _reflect(s: PackedFloat32Array, seconds: float, feedback: float) -> void:
	var lag := roundi(seconds * RATE)
	var wall := 0.0
	for i in range(lag, s.size()):
		wall += 0.32 * (s[i - lag] - wall)
		s[i] += feedback * wall


# Resonant bands give a noisy excitation a throat or a hollow steel cavity.
func _band(dst: PackedFloat32Array, src: PackedFloat32Array, hz: float, width: float, gain: float) -> void:
	var angle := TAU * hz / RATE
	var alpha := sin(angle) * width / (2.0 * hz)
	var drive := gain * alpha / (1.0 + alpha)
	var a := 2.0 * cos(angle) / (1.0 + alpha)
	var b := (alpha - 1.0) / (1.0 + alpha)
	var prev := 0.0
	var older := 0.0
	for i in range(2, mini(dst.size(), src.size())):
		var y := drive * (src[i] - src[i - 2]) + a * prev + b * older
		older = prev
		prev = y
		dst[i] += y


# Unequal vocal-fold closures under a drifting pitch arch. The resonances stay
# fixed while the pitch moves through them, so the voice breaks as it climbs.
func _throat(dst: PackedFloat32Array, duration: float, base: float, lift: float,
		mouth: float, gain: float) -> void:
	var source := _buffer(duration)
	var phase := 0.0
	var jitter := 0.0
	for i in source.size():
		var x := float(i) / source.size()
		var air := _rng.randf_range(-1.0, 1.0)
		jitter += 0.018 * (air - jitter)
		var pitch := base + lift * sin(PI * sqrt(x))
		phase += pitch * (1.0 + jitter * 0.46 + 0.028 * sin(39.0 * x)) / RATE
		var fold := 1.0 - fposmod(phase, 1.0)
		var env := minf(1.0, 42.0 * x) * (1.0 - x * x) * gain
		var pulse := (fold * fold * fold - 0.25) * (1.0 + 0.44 * sin(phase * 3.03))
		source[i] = env * (pulse + 0.23 * air)
		dst[i] += env * (0.41 * sin(TAU * phase) + 0.29 * sin(phase * 3.19))
	_band(dst, source, mouth, 142.0, 2.55)
	_band(dst, source, mouth * 2.37, 205.0, 1.73)
	_band(dst, source, 2390.0, 382.0, 0.85)


func _drag(dst: PackedFloat32Array, duration: float, hz: float) -> void:
	var grit := _buffer(duration)
	var phase := 0.0
	var friction := 0.0
	for i in grit.size():
		var x := float(i) / grit.size()
		var grain := _rng.randf_range(-1.0, 1.0)
		friction += 0.006 * (grain - friction)
		var pressure := clampf(0.5 + 5.1 * friction + 0.21 * sin(34.0 * x), 0.04, 1.0)
		var env := minf(1.0, x * 66.0) * minf(1.0, (1.0 - x) * 9.0)
		phase += TAU * hz * (0.81 + 0.35 * x + 0.054 * sin(18.0 * x) + friction) / RATE
		grit[i] = grain * pressure * env
		dst[i] += env * pressure * pressure * (0.42 * sin(phase) + 0.23 * sin(phase * 1.619))
	_band(dst, grit, 187.0, 74.0, 4.6)
	_band(dst, grit, 586.0, 102.0, 3.6)
	_band(dst, grit, 1930.0, 400.0, 1.9)


func _build_horror() -> void:
	# Immediate bark and a midrange snarl to carry through combat and distance.
	var s := _buffer(0.64)
	_throat(s, 0.47, 71.0, 58.0, 535.0, 1.24)
	_noise(s, 1.63, 0.14, 0.68)
	_tone(s, 81.0, 0.81, 0.26, 152.0, 0.023)
	_reflect(s, 0.073, 0.2)
	_store("warn", s, -4.5, 0.115)

	s = _buffer(1.74)
	_metal(s, 186.0, 0.49, 0.37)
	_drag(s, 1.19, 1070.0)
	_metal(s, 134.0, 0.54, 0.49, 1.16)
	_reflect(s, 0.048, 0.38)
	_store("scratch", s, -6.5, 0.11)

	s = _buffer(1.69)
	var air := _buffer(1.69)
	_noise(air, 1.6, 0.42, 0.57, 0.18)
	_noise(air, 2.05, 1.06, 0.38, 0.12, 0.49)
	_band(s, air, 451.0, 226.0, 2.23)
	_band(s, air, 1327.0, 347.0, 1.64)
	_noise(s, 0.53, 0.85, 0.84, 0.19, 0.41)
	for delay: float in [0.028, 0.189, 0.212, 0.483, 0.591, 0.67, 0.711, 0.905]:
		_tone(s, _rng.randf_range(126.0, 269.0), 0.29, 0.064, 408.0, 0.009, 0.002, delay)
		_noise(s, 0.63, 0.047, 0.66, 0.002, delay)
	_store("breath", s, -6.0, 0.095)

	s = _buffer(1.92)
	_noise(s, 2.11, 0.14, 0.59)
	_metal(s, 149.0, 0.91, 0.46)
	_tone(s, 47.0, 1.81, 0.53, 166.0, 0.019, 0.001, 0.044)
	_tone(s, 26.0, 0.87, 1.67, 101.0, 0.54, 0.097)
	_tone(s, 79.0, 0.48, 1.47, 302.0, 0.53, 0.092)
	_tone(s, 136.0, 0.19, 1.14, 817.0, 0.41, 0.043)
	_reflect(s, 0.132, 0.28)
	_store("trip", s, -4.0, 0.024)

	s = _buffer(2.31)
	_throat(s, 0.73, 241.0, 375.0, 832.0, 0.85)
	_tone(s, 366.0, 0.36, 0.77, 562.0, 0.42, 0.21)
	_reflect(s, 0.109, 0.37)
	_reflect(s, 0.347, 0.48)
	_store("shriek", s, -7.5, 0.105)


# Separate, unlocated sounds for the building itself. Scripted cues stay local.
func _build_echoes() -> void:
	var s := _buffer(3.68)
	_metal(s, 103.0, 0.78, 2.32)
	_noise(s, 1.96, 0.48, 0.16)
	_metal(s, 181.0, 0.38, 1.2, 0.558)
	_metal(s, 173.0, 0.21, 0.97, 0.749)
	_reflect(s, 0.236, 0.47)
	_echoes.append(_wav(s))

	s = _buffer(4.18)
	_drag(s, 2.34, 462.0)
	_tone(s, 139.0, 0.49, 2.7, -37.0, 0.83, 1.11)
	_reflect(s, 0.191, 0.52)
	_echoes.append(_wav(s))

	s = _buffer(3.87)
	_throat(s, 2.27, 88.0, 33.0, 329.0, 0.68)
	_tone(s, 79.0, 0.43, 2.62, 34.0, 0.83, 0.77)
	_reflect(s, 0.287, 0.46)
	_echoes.append(_wav(s))

	s = _buffer(4.7)
	_noise(s, 2.21, 2.34, 0.083, 1.32)
	_tone(s, 338.0, 0.29, 2.58, -116.0, 0.98, 1.54)
	_tone(s, 342.0, 0.25, 2.83, -98.0, 1.19, 1.47)
	_metal(s, 78.0, 0.68, 1.92, 1.93)
	_reflect(s, 0.319, 0.38)
	_echoes.append(_wav(s))


func _ambience() -> AudioStreamWAV:
	# Integer cycles close the seam. Shared sub pressure, drifting stereo air.
	var left := _buffer(13.0, DRONE_RATE)
	var right := _buffer(13.0, DRONE_RATE)
	var angle := TAU / left.size()
	var draft := 0.0
	for i in left.size():
		var t := i * angle
		draft += 0.11 * (_rng.randf_range(-1.0, 1.0) - draft)
		var drift := sin(t) * sin(2.0 * t + 0.8)
		var floor_hum := 0.117 * sin(548.0 * t + drift) + 0.079 * sin(551.0 * t)
		var air := 0.095 * draft * sin(t) + 0.033 * sin(1111.0 * t + 3.0 * drift)
		left[i] = floor_hum + air + 0.027 * sin(1458.0 * t)
		right[i] = floor_hum + air + 0.027 * sin(1457.0 * t + 0.6)
	return _wav(left, DRONE_RATE, right)


func _tension() -> AudioStreamWAV:
	# No tempo: an unstable low growl with a slowly bending steel overtone.
	var track := _buffer(9.7, DRONE_RATE)
	var angle := TAU / track.size()
	for i in track.size():
		var t := i * angle
		var stress := 0.55 + 0.24 * sin(3.0 * t) + 0.21 * sin(5.0 * t + 0.7)
		var phase := 489.0 * t + 5.0 * sin(2.0 * t) + 1.1 * sin(13.0 * t)
		var growl := 0.56 * sin(phase + stress * sin(3.0 * phase)) + 0.32 * sin(494.0 * t)
		var strain := sin(2177.0 * t + 32.0 * sin(t)) + 0.52 * sin(2199.0 * t)
		track[i] = growl * (0.44 + stress) + 0.21 * strain * stress * stress
	return _wav(track, DRONE_RATE)
