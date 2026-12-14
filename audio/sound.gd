extends Node

const RATE := 20000
const TICK := 2500 # Sixteenth note at 120 BPM.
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
var _drums: AudioStreamPlayer
var _bass: AudioStreamPlayer
var _heat := 0.0
var _target := 0.0


func _ready() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		set_process(false)
		return
	_rng.seed = 0x5A17
	_build_effects()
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
	_drums = _layer(_percussion())
	_bass = _layer(_sequence())
	_mix_score()
	# Run all transports together, including the quiet layers between fights.
	_room.play()
	_drums.play()
	_bass.play()


func set_intensity(active: bool) -> void:
	_target = 1.0 if active else 0.0


func shutdown() -> void:
	set_process(false)
	for voice in get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null


func _process(delta: float) -> void:
	if _heat == _target:
		return
	_heat = move_toward(_heat, _target, delta * (2.5 if _target > _heat else 0.42))
	_mix_score()


func _mix_score() -> void:
	_room.volume_linear = 0.42 - 0.22 * _heat
	_drums.volume_linear = 0.34 * _heat
	_bass.volume_linear = 0.28 * _heat * _heat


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


func _buffer(seconds: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(roundi(seconds * RATE))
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


func _wav(left: PackedFloat32Array, loop := false,
		right := PackedFloat32Array()) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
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
	_noise(s, 1.95, 0.092, 0.88)
	_metal(s, 787.0, 0.55, 0.24)
	_tone(s, 105.0, 0.75, 0.12, 133.0)
	_store("impact", s, -9.0, 0.19)

	s = _buffer(0.45)
	_tone(s, 72.0, 1.7, 0.37, 183.0, 0.05)
	_tone(s, 96.0, 1.0, 0.32, 171.0, 0.044)
	_noise(s, 2.45, 0.28, 0.37)
	_store("hurt", s, -5.0, 0.055)

	s = _buffer(0.52)
	_tone(s, 43.0, 1.8, 0.38, 94.0, 0.025)
	_noise(s, 3.2, 0.34, 0.17)
	_metal(s, 224.0, 0.34, 0.27, 0.042)
	_store("fall", s, -6.0, 0.07)

	s = _buffer(0.55)
	for delay: float in [0.0, 0.225]:
		_tone(s, 622.25, 0.58, 0.19, -104.0, 0.014, 0.007, delay)
		_tone(s, 932.33, 0.27, 0.2, -144.0, 0.014, 0.007, delay)
	_store("warn", s, -10.0)

	s = _buffer(0.45)
	_tone(s, 659.26, 0.52, 0.2, -228.0, 0.016)
	_tone(s, 987.77, 0.44, 0.3, 0.0, 0.02, 0.004, 0.074)
	_store("pickup", s, -9.0)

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

	s = _buffer(2.65)
	_tone(s, 55.0, 0.8, 2.5, 75.0, 0.048)
	var chord := [220.0, 329.63, 440.0, 523.25, 659.26, 987.77]
	for i in chord.size():
		_tone(s, chord[i], 0.43, 1.85, -5.0, 0.04, 0.012, i * 0.115)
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

	s = _buffer(1.82)
	_metal(s, 440.0, 0.41, 1.58)
	_metal(s, 659.26, 0.32, 1.31, 0.16)
	_metal(s, 880.0, 0.29, 1.14, 0.32)
	_tone(s, 110.0, 0.56, 1.48, -38.0, 0.09, 0.13)
	_store("secret", s, -6.5)

	s = _buffer(0.94)
	_tone(s, 494.0, 0.44, 0.66, -439.0, 0.24, 0.16)
	_tone(s, 49.0, 1.02, 0.72, 444.0, 0.12, 0.14)
	_noise(s, 1.74, 0.59, 0.34, 0.22)
	_metal(s, 185.0, 0.39, 0.54, 0.24)
	_store("shift", s, -6.0, 0.03)


# Wrap tails across the loop boundary, including delayed reflections.
func _stamp(dst: PackedFloat32Array, src: PackedFloat32Array, frame: int, gain := 1.0) -> void:
	var size := dst.size()
	var pos := frame % size
	for i in src.size():
		dst[pos] += src[i] * gain
		pos += 1
		if pos == size:
			pos = 0


func _ambience() -> AudioStreamWAV:
	# Six bars against the four-bar score. Integer cycle counts keep the drone seamless.
	var left := _buffer(12.0)
	var right := _buffer(12.0)
	var angle := TAU / left.size()
	for i in left.size():
		var t := i * angle
		var motor := 0.28 * sin(660.0 * t) + 0.13 * sin(663.0 * t)
		var whine := 0.09 * sin(989.0 * t + 0.8 * sin(3.0 * t))
		left[i] = motor + whine + 0.073 * sin(1321.0 * t)
		right[i] = motor + whine + 0.073 * sin(1319.0 * t)
	var vent := _buffer(4.7)
	_noise(vent, 0.81, 3.45, 0.047, 0.87)
	_noise(vent, 0.129, 2.8, 0.48, 1.24)
	_stamp(left, vent, 7 * TICK)
	_stamp(right, vent, 11 * TICK, 0.74)
	_stamp(right, vent, 65 * TICK)
	_stamp(left, vent, 68 * TICK, 0.57)
	var anvil := _buffer(2.6)
	_metal(anvil, 155.56, 0.26, 2.12)
	_noise(anvil, 0.84, 0.41, 0.24)
	for beat: int in [29, 34, 88]:
		var gain := 0.48 if beat == 34 else 1.0
		_stamp(right, anvil, beat * TICK, gain)
		_stamp(left, anvil, beat * TICK + 509, gain * 0.73)
		_stamp(left, anvil, (beat + 3) * TICK, gain * 0.34)
	return _wav(left, true, right)


func _percussion() -> AudioStreamWAV:
	var track := _buffer(8.0)
	var kick := _buffer(0.38)
	_tone(kick, 51.0, 2.35, 0.31, 159.0, 0.022)
	_noise(kick, 1.62, 0.042, 0.72)
	var snare := _buffer(0.4)
	_noise(snare, 1.7, 0.26, 0.87)
	_tone(snare, 171.0, 0.8, 0.17, 72.0, 0.014)
	_metal(snare, 422.0, 0.24, 0.32, 0.012)
	var chain := _buffer(0.15)
	_noise(chain, 0.64, 0.092, 0.98)
	_metal(chain, 1844.0, 0.19, 0.094)
	for tick: int in [0, 3, 6, 10, 14, 16, 19, 22, 24, 27, 30, 32, 35, 38, 42, 46, 48, 51, 54, 56, 59, 62, 63]:
		_stamp(track, kick, tick * TICK)
	for tick in range(4, 64, 8):
		_stamp(track, snare, tick * TICK)
		_stamp(track, snare, (tick + 3) * TICK, 0.19)
	for tick in range(0, 64, 2):
		_stamp(track, chain, tick * TICK, 0.45 if tick % 4 == 0 else 0.87)
	for tick: int in [7, 15, 25, 31, 39, 47, 57, 61, 63]:
		_stamp(track, chain, tick * TICK, 0.56)
	return _wav(track, true)


func _sequence() -> AudioStreamWAV:
	var track := _buffer(8.0)
	var roots := [55.0, 58.27, 77.78, 49.0]
	var notes: Array[PackedFloat32Array] = []
	for root: float in roots:
		var note := _buffer(0.55)
		_tone(note, root, 1.44, 0.45, 14.0, 0.018, 0.008)
		_tone(note, root * 2.01, 0.86, 0.38, 39.0, 0.025, 0.006)
		_tone(note, root * 3.0, 0.63, 0.32, 66.0, 0.028)
		_tone(note, root * 5.02, 0.49, 0.24, 95.0, 0.022)
		notes.append(note)
	var pattern := [0, 0, 1, 0, 2, 0, 0, 3, 1, 0, 0, 0, 1, 2, 0, 3, 0, 1, 3, 2]
	var offsets := [0, 3, 6, 10, 13]
	for bar in 4:
		for i in offsets.size():
			var tick: int = bar * 16 + offsets[i]
			var note_index: int = pattern[bar * offsets.size() + i]
			_stamp(track, notes[note_index], tick * TICK + 390)
	return _wav(track, true)
