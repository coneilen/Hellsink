extends Node

const RATE := 20000
const DRONE_RATE := 6000 # The long beds only need low frequencies.
const BED_RATE := 3000 # Descent layers stay below the monitor's 800 Hz chirp.
const BOSS_STEP := 800 # Frames per sixteenth at 112.5 BPM, DRONE_RATE.
const FLAT_VOICES := 12
const WORLD_VOICES := 20
const FLIGHT_VOICES := 4
const AMBIENT_VOICES := 16

class CueSample:
	var stream: AudioStreamWAV
	var db: float
	var variation: float
	var limit: int

class SourceVoice extends AudioStreamPlayer3D:
	var source: Node3D

var _sounds: Dictionary[String, CueSample] = {}
var _flat: Array[AudioStreamPlayer] = []
var _world: Array[AudioStreamPlayer3D] = []
var _flights: Array[SourceVoice] = []
var _emitters: Array[SourceVoice] = []
var _mix_bus: StringName
var _rng := RandomNumberGenerator.new()
var _room: AudioStreamPlayer
var _draft: AudioStreamPlayer
var _clinical: AudioStreamPlayer
var _abyss: AudioStreamPlayer
var _choir: AudioStreamPlayer
var _pressure: AudioStreamPlayer
var _drums: AudioStreamPlayer
var _pistons: AudioStreamPlayer
var _alarm: AudioStreamPlayer
var _boss_phase := 0
var _boss_mix := 0.0
var _distant: AudioStreamPlayer
var _echoes: Array[AudioStreamWAV] = []
var _silence := 0.0
var _last_echo := -1
var _heat := 0.0
var _target := 0.0
var _depth := 0.0
var _target_depth := 0.0


func _ready() -> void:
	if AudioServer.get_driver_name() == "Dummy" and Engine.get_write_movie_path().is_empty():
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
	_build_descent()
	_draft = _layer(_duct_air())
	_clinical = _layer(_failing_monitor())
	_abyss = _layer(_resonance())
	_choir = _layer(_vowels())
	_distant = _layer(null)
	_build_gear()
	_build_aliens()
	_build_boss()
	_build_loadout()
	_build_impacts()
	_build_environment()
	_build_scares()
	for i in FLIGHT_VOICES:
		_flights.append(_source_voice(6.0, 42.0))
	for i in AMBIENT_VOICES:
		_emitters.append(_source_voice(3.5, 18.0))
	_limit_mix()
	_rng.randomize()
	_silence = _rng.randf_range(6.5, 13.0)
	_mix_score()
	for bed: AudioStreamPlayer in [_room, _draft, _clinical, _abyss, _choir, _pressure,
			_drums, _pistons, _alarm]:
		bed.play()


func set_depth(z: float) -> void:
	_target_depth = clampf(-z, 0.0, 190.0)


func set_intensity(active: bool) -> void:
	_target = 1.0 if active else 0.0


func set_boss_phase(phase: int) -> void:
	_boss_phase = clampi(phase, 0, 3)


# Soft saturation protects each sample. Catch peaks from simultaneous
# impacts on a private bus, leaving the project's Master effects alone.
func _limit_mix() -> void:
	_mix_bus = StringName("Hellsink_%d" % get_instance_id())
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, _mix_bus)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(index, limiter)
	for voice in get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.bus = _mix_bus


func _release_mix() -> void:
	if _mix_bus.is_empty():
		return
	var index := AudioServer.get_bus_index(_mix_bus)
	if index > 0:
		AudioServer.remove_bus(index)
	_mix_bus = &""


func _exit_tree() -> void:
	_release_mix()


func shutdown() -> void:
	set_process(false)
	_sounds.clear()
	for voice in get_children():
		if voice is SourceVoice:
			voice.source = null
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	_release_mix()


func _process(delta: float) -> void:
	_update_sources(_flights, false)
	_update_sources(_emitters, true)
	if _heat != _target or _depth != _target_depth or _boss_mix != _boss_phase:
		_heat = move_toward(_heat, _target, delta * (1.35 if _target > _heat else 0.23))
		_depth = move_toward(_depth, _target_depth, delta * 24.0)
		_boss_mix = move_toward(_boss_mix, _boss_phase, delta * 2.5)
		_mix_score()
	# Count the gap from the end of the last sound, independent of the beds.
	if not _distant.playing:
		_silence -= delta * (1.0 + 1.7 * _heat)
		if _silence <= 0.0:
			_last_echo = (_last_echo + _rng.randi_range(1, _echoes.size() - 1)) % _echoes.size()
			_distant.stream = _echoes[_last_echo]
			var distance := smoothstep(94.0, 164.0, _depth)
			_distant.pitch_scale = _rng.randf_range(0.62, 0.96) * (1.0 - 0.32 * distance)
			_distant.volume_db = _rng.randf_range(-20.0, -14.0) + 3.0 * _heat - 5.0 * distance
			_distant.play()
			_silence = _rng.randf_range(12.0, 31.0)


func _mix_score() -> void:
	# Overlapping spatial fades also work in reverse when backing through a gate.
	var tunnel := smoothstep(24.0, 36.0, _depth)
	var labs := smoothstep(44.0, 56.0, _depth)
	var crush := smoothstep(72.0, 84.0, _depth)
	var cavern := smoothstep(94.0, 114.0, _depth)
	var sanctum := smoothstep(148.0, 168.0, _depth)
	var duct := tunnel - labs
	var ward := labs - crush
	var space := 1.0 - 0.28 * _heat
	_room.volume_linear = (0.29 * (1.0 - tunnel) + 0.10 * duct + 0.17 * ward) * space
	_draft.volume_linear = (0.32 * duct + 0.07 * ward + 0.39 * (crush - cavern)) * space
	_clinical.volume_linear = 0.25 * ward * space
	_abyss.volume_linear = (0.09 * crush + 0.24 * cavern - 0.08 * sanctum) * space
	_choir.volume_linear = (0.075 * cavern + 0.21 * sanctum) * space
	# Give the drums the low end; leave the spatial horror beds audible.
	var boss := smoothstep(0.0, 1.0, _boss_mix)
	_pressure.volume_linear = (0.27 - 0.17 * boss) * _heat
	_drums.volume_linear = 0.21 * boss
	_pistons.volume_linear = 0.14 * smoothstep(1.0, 2.0, _boss_mix)
	_alarm.volume_linear = 0.105 * smoothstep(2.0, 3.0, _boss_mix)


func _layer(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	return player


func cue(id: String, at: Vector3 = Vector3.INF) -> void:
	var sound: CueSample = _sounds.get(id)
	if sound == null or sound.stream.loop_mode != AudioStreamWAV.LOOP_DISABLED or id == "flyby":
		return
	var pitch := 1.0 + _rng.randf_range(-sound.variation, sound.variation)
	if at == Vector3.INF:
		var flat := _take(_flat, sound) as AudioStreamPlayer
		if flat == null:
			return
		flat.stream = sound.stream
		flat.volume_db = sound.db
		flat.pitch_scale = pitch
		flat.play()
	else:
		var world := _take(_world, sound) as AudioStreamPlayer3D
		if world == null:
			return
		world.global_position = at
		world.stream = sound.stream
		world.volume_db = sound.db
		# Reserve the same headroom at point blank as for a flat gear cue.
		world.max_db = sound.db if sound.limit > 0 else 0.0
		world.pitch_scale = pitch
		world.play()


func _source_voice(unit: float, reach: float) -> SourceVoice:
	var voice := SourceVoice.new()
	voice.unit_size = unit
	voice.max_distance = reach
	add_child(voice)
	return voice


func _bind_source(voice: SourceVoice, source: Node3D, sound: CueSample) -> void:
	voice.stop()
	voice.source = source
	voice.stream = sound.stream
	voice.volume_db = sound.db
	voice.max_db = sound.db
	voice.pitch_scale = 1.0 + _rng.randf_range(-sound.variation, sound.variation)
	voice.global_position = source.global_position


func follow(id: String, source: Node3D) -> void:
	var sound: CueSample = _sounds.get(id)
	if sound == null or sound.stream.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return
	if not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion():
		return
	for active in _flights:
		if active.source == source and active.playing:
			return
	var voice := _take(_flights) as SourceVoice
	_bind_source(voice, source, sound)
	voice.play()


func ambient(id: String, source: Node3D) -> void:
	var sound: CueSample = _sounds.get(id)
	if sound == null or sound.stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		return
	if not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion():
		return
	var free_voice: SourceVoice
	for voice in _emitters:
		if voice.source == source:
			if voice.stream != sound.stream:
				_bind_source(voice, source, sound)
			return
		if not is_instance_valid(voice.source):
			free_voice = voice
	if free_voice != null:
		_bind_source(free_voice, source, sound)


# Hidden emitters keep their registration, but never a playing stream.
# Flights are one-shots: stop at the end of the tail or the projectile's life.
func _update_sources(pool: Array[SourceVoice], looping: bool) -> void:
	for voice in pool:
		if voice.stream == null:
			continue
		if not is_instance_valid(voice.source) or voice.source.is_queued_for_deletion() \
				or not voice.source.is_inside_tree() or (not looping and not voice.playing):
			voice.stop()
			voice.stream = null
			voice.source = null
			continue
		if looping and not voice.source.is_visible_in_tree():
			if voice.playing:
				voice.stop()
			continue
		voice.global_position = voice.source.global_position
		if looping and not voice.playing:
			voice.play(_rng.randf() * voice.stream.get_length())


# Count overlapping repeats while looking for an idle slot. Drop excess
# pings rather than interrupting a louder cue when the pool is full.
func _take(pool: Array, sound: CueSample = null) -> Node:
	var remaining := sound.limit if sound != null else 0
	var index := -1
	for i in pool.size():
		if not pool[i].playing:
			if index < 0:
				index = i
			if remaining == 0:
				break
		elif remaining > 0 and pool[i].stream == sound.stream:
			remaining -= 1
			if remaining == 0:
				return null
	if index < 0:
		if remaining > 0 and sound.db <= -9.0:
			return null
		index = 0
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


func _store(id: String, samples: PackedFloat32Array, db: float, variation := 0.0,
		limit := 0, loop_rate := 0) -> void:
	var sound := CueSample.new()
	sound.stream = _wav(samples, loop_rate)
	sound.db = db
	sound.variation = variation
	sound.limit = limit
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


func _build_gear() -> void:
	# A sliding contact, heavy latch and a coil coming up to pitch.
	var s := _buffer(0.39)
	_noise(s, 1.35, 0.09, 0.59, 0.026)
	_metal(s, 538.0, 0.41, 0.092)
	_tone(s, 91.0, 1.45, 0.16, 247.0, 0.011, 0.001, 0.074)
	_metal(s, 221.0, 0.58, 0.17, 0.074)
	_tone(s, 294.0, 0.33, 0.24, -206.0, 0.041, 0.048, 0.082)
	_store("equip", s, -8.0, 0.026)

	# Vector: two ion sweeps cross, then clear the next 115 ms pulse.
	s = _buffer(0.104)
	_tone(s, 109.0, 1.46, 0.098, 276.0, 0.008)
	_tone(s, 366.0, 0.81, 0.084, 2110.0, 0.007)
	_tone(s, 732.0, 0.36, 0.072, -564.0, 0.016, 0.007)
	_noise(s, 1.32, 0.027, 0.68)
	_store("vector", s, -8.5, 0.044, 2)

	s = _buffer(0.52)
	_noise(s, 3.25, 0.052, 0.97)
	_tone(s, 61.0, 1.96, 0.29, 615.0, 0.015)
	_tone(s, 732.0, 0.77, 0.32, 3610.0, 0.009)
	_tone(s, 747.0, 0.54, 0.27, -630.0, 0.022, 0.009)
	_reflect(s, 0.058, 0.35)
	_store("pierce", s, -6.0, 0.022, 2)

	# Arc Loom: separated bursts of corona, a charging seed, then a stepped
	# lightning crack that opens out into rolling thunder.
	s = _buffer(0.32)
	_tone(s, 92.0, 1.23, 0.19, 330.0, 0.02)
	for delay: float in [0.0, 0.054, 0.129, 0.193]:
		_arc(s, delay, 1.0 - 3.2 * delay)
	_store("chain", s, -8.0, 0.104, 3)

	s = _buffer(0.51)
	_tone(s, 184.0, 0.94, 0.21, -134.0, 0.088, 0.19)
	_tone(s, 373.0, 0.55, 0.19, -238.0, 0.095, 0.197)
	for delay: float in [0.0, 0.091, 0.155, 0.192]:
		_arc(s, delay, 0.36 + 2.2 * delay)
	_store("arc_seed", s, -8.0, 0.046, 2)

	s = _buffer(1.13)
	_arc(s, 0.0, 1.22)
	_arc(s, 0.029, 1.05)
	_noise(s, 3.61, 0.24, 0.63, 0.002, 0.046)
	_tone(s, 57.0, 1.77, 0.58, 247.0, 0.019, 0.002, 0.046)
	_noise(s, 5.64, 0.72, 0.113, 0.031, 0.082)
	_reflect(s, 0.139, 0.41)
	_store("overload", s, -6.5, 0.065, 2)

	# Null Star: turn the pitch field inside out, then pull it to silence
	# just before the pressure wave lands.
	s = _buffer(1.04)
	_tone(s, 46.0, 1.51, 0.78, 282.0, 0.169)
	_tone(s, 244.0, 0.69, 0.53, -208.0, 0.23, 0.31)
	_tone(s, 47.0, 1.01, 0.59, 57.0, 0.12, 0.36)
	_noise(s, 2.58, 0.61, 0.097, 0.24)
	for i in s.size():
		var x := float(i) / s.size()
		s[i] *= 0.71 + 0.29 * cos(TAU * (16.0 - 8.0 * x) * x)
	_store("singularity", s, -6.5, 0.018, 2)

	s = _buffer(1.02)
	_noise(s, 2.66, 0.017, 0.37, 0.132)
	_tone(s, 812.0, 0.74, 0.012, -761.0, 0.19, 0.131)
	_tone(s, 39.0, 2.34, 0.76, 331.0, 0.039, 0.002, 0.174)
	_tone(s, 79.0, 1.08, 0.64, 509.0, 0.03, 0.004, 0.174)
	_noise(s, 3.88, 0.49, 0.14, 0.003, 0.174)
	_store("implosion", s, -6.0, 0.028, 2)

	# Rime: bright hairline cracks spread over a narrow jet of cold air.
	s = _buffer(0.55)
	_noise(s, 1.54, 0.43, 0.76, 0.028)
	_tone(s, 156.0, 0.94, 0.18, 305.0, 0.033)
	for i in 8:
		var delay := 0.004 * i * i
		_tone(s, 1060.0 + 179.0 * i, 0.26, 0.19, -141.0, 0.021, 0.001, delay)
		_noise(s, 1.02, 0.027, 0.98, 0.001, delay)
	_store("frost", s, -9.0, 0.075, 2)

	s = _buffer(0.63)
	_noise(s, 2.79, 0.088, 0.95)
	_tone(s, 102.0, 1.21, 0.21, 648.0, 0.012)
	for i in 13:
		var chip := _rng.randf_range(0.006, 0.31)
		_metal(s, _rng.randf_range(1170.0, 2530.0), 0.34, 0.17, chip)
		_noise(s, 1.14, 0.036, 0.83, 0.001, chip)
	_store("ice_break", s, -10.0, 0.16, 3)

	# Medlink: soft stitch pulses followed by a stable open fifth.
	s = _buffer(0.72)
	for delay: float in [0.0, 0.058, 0.121]:
		_noise(s, 0.79, 0.043, 0.47, 0.004, delay)
		_tone(s, 109.0, 0.86, 0.088, 89.0, 0.009, 0.004, delay)
	_tone(s, 293.3, 0.54, 0.51, -94.0, 0.022, 0.034, 0.066)
	_tone(s, 440.0, 0.45, 0.41, -34.0, 0.016, 0.021, 0.194)
	_store("medlink", s, -8.5, 0.008, 2)

	s = _buffer(0.95)
	_tone(s, 1140.0, 0.47, 0.16, -1020.0, 0.089, 0.093)
	_tone(s, 733.0, 0.55, 0.33, 49.0, 0.012, 0.005, 0.154)
	_reflect(s, 0.186, 0.51)
	_store("scan", s, -9.0)

	s = _buffer(0.84)
	_tone(s, 73.3, 1.14, 0.59, 176.0, 0.027)
	_tone(s, 220.0, 0.69, 0.57, -151.0, 0.045, 0.11)
	_tone(s, 293.3, 0.52, 0.54, 384.0, 0.063, 0.12)
	_metal(s, 146.6, 0.69, 0.32, 0.127)
	_store("barrier", s, -7.5, 0.014, 2)

	s = _buffer(0.26)
	_noise(s, 1.64, 0.058, 0.56)
	_tone(s, 146.6, 1.09, 0.14, 321.0, 0.014)
	_tone(s, 586.6, 0.61, 0.18, -422.0, 0.012, 0.004)
	_tone(s, 880.0, 0.33, 0.13, -664.0, 0.015, 0.004)
	_store("intercept", s, -10.5, 0.046, 2)


func _arc(s: PackedFloat32Array, delay: float, gain: float) -> void:
	_noise(s, 2.41 * gain, 0.041, 0.97, 0.001, delay)
	_tone(s, _rng.randf_range(182.0, 384.0), gain, 0.072, 1860.0, 0.006, 0.001, delay)
	for i in 4:
		_noise(s, 1.6 * gain, 0.009, 0.86, 0.0004, delay + _rng.randf_range(0.006, 0.039))


func _build_loadout() -> void:
	# Tripline: tension the wire, couple both ends, then let the whole
	# harmonic series buckle when the field breaks.
	var s := _buffer(0.38)
	_metal(s, 411.0, 0.46, 0.094)
	_tone(s, 826.0, 0.57, 0.21, -694.0, 0.036, 0.057)
	_tone(s, 1652.0, 0.26, 0.13, -1370.0, 0.041, 0.063)
	_store("wire", s, -9.0, 0.025, 2)

	s = _buffer(0.49)
	_tone(s, 413.0, 0.44, 0.38, 479.0, 0.025)
	_tone(s, 826.0, 0.39, 0.29, -495.0, 0.025, 0.003, 0.064)
	_tone(s, 103.25, 0.83, 0.28, -51.0, 0.017, 0.006, 0.075)
	for i in s.size():
		s[i] *= 0.61 + 0.39 * cos(TAU * 31.0 * i / RATE)
	_store("wire_link", s, -8.0, 0.012, 2)

	s = _buffer(0.46)
	_noise(s, 2.84, 0.065, 0.83)
	_tone(s, 68.0, 1.61, 0.23, 177.0, 0.018)
	for harmonic: float in [1.0, 2.0, 4.0, 6.0]:
		_tone(s, 88.0 * harmonic, 0.51, 0.36, 325.0 * harmonic, 0.056, 0.001, 0.012)
	_store("snap", s, -7.5, 0.053, 2)

	# Aphelion: three widening rings wind up over an accelerating core.
	s = _buffer(1.19)
	for delay: float in [0.0, 0.18, 0.29, 0.356, 0.397, 0.422]:
		_tone(s, 68.0 + 114.0 * delay, 1.08, 0.135, 126.0, 0.012, 0.004, delay)
	for hz: float in [110.0, 165.0, 221.0]:
		_tone(s, hz, 0.57, 0.61, 42.0 - hz, 0.14, 0.43)
	_noise(s, 2.13, 0.16, 0.29, 0.43)
	_metal(s, 55.0, 1.27, 0.58, 0.441)
	_store("aphelion", s, -7.0, 0.009, 1)

	# An immediate white-hot front, then the core opens a fifth below it.
	# The 293 ms return reinforces the sub instead of cancelling it.
	s = _buffer(2.36)
	_noise(s, 3.34, 0.22, 0.93)
	_tone(s, 61.5, 2.37, 0.61, 793.0, 0.028)
	_metal(s, 110.0, 0.91, 0.64, 0.017)
	_noise(s, 5.14, 1.05, 0.108, 0.027, 0.086)
	_tone(s, 41.0, 2.58, 1.53, 104.0, 0.057, 0.018, 0.093)
	_tone(s, 82.0, 1.11, 1.19, 306.0, 0.11, 0.067, 0.093)
	_reflect(s, 0.293, 0.52)
	_store("nova", s, -5.0, 0.012, 1)


func _build_impacts() -> void:
	# Prism: a hard, wide crack, a chest hit and a short room slap. Leave
	# space at 300 ms for the independently timed return stroke.
	var s := _buffer(0.54)
	_noise(s, 3.86, 0.098, 0.95)
	_tone(s, 58.0, 2.23, 0.36, 235.0, 0.018)
	_tone(s, 117.0, 1.34, 0.21, 406.0, 0.012, 0.001, 0.006)
	_noise(s, 4.56, 0.34, 0.27, 0.008, 0.009)
	_noise(s, 2.93, 0.28, 0.14, 0.013, 0.067)
	_reflect(s, 0.046, 0.32)
	_store("prism", s, -5.0, 0.043, 2)

	s = _buffer(0.34)
	_metal(s, 286.0, 0.81, 0.116)
	_noise(s, 1.92, 0.074, 0.73)
	_tone(s, 129.0, 1.11, 0.106, 177.0, 0.012)
	_noise(s, 1.61, 0.119, 0.29, 0.058, 0.026)
	_metal(s, 179.0, 1.04, 0.173, 0.117)
	_noise(s, 2.25, 0.063, 0.84, 0.001, 0.117)
	_tone(s, 83.0, 1.41, 0.151, 169.0, 0.009, 0.001, 0.119)
	_store("cycle", s, -8.0, 0.047, 2)

	# Shardstorm: irregular grazing pings tumble out of the first report.
	s = _buffer(0.51)
	_noise(s, 2.98, 0.157, 0.68)
	_tone(s, 77.0, 1.93, 0.27, 379.0, 0.019)
	_metal(s, 242.0, 0.68, 0.18)
	_splinters(s, 9, 0.225)
	_store("shards", s, -7.0, 0.086, 2)

	s = _buffer(0.31)
	_noise(s, 1.38, 0.032, 0.95)
	_metal(s, 813.0, 0.68, 0.16)
	_tone(s, 627.0, 0.62, 0.23, 1435.0, 0.049, 0.004)
	_store("ricochet", s, -14.0, 0.29, 3)

	s = _buffer(0.72)
	_metal(s, 163.0, 1.02, 0.19)
	_noise(s, 3.06, 0.12, 0.85)
	_tone(s, 63.0, 1.82, 0.38, 186.0, 0.029)
	_noise(s, 3.51, 0.36, 0.26, 0.004, 0.033)
	_splinters(s, 17, 0.43)
	_reflect(s, 0.071, 0.23)
	_store("shatter", s, -8.0, 0.108, 2)

	# Comet: a pressure kick and turbulent exhaust. The secondary blast
	# belongs to the impact, never to the end of the launch sample.
	s = _buffer(0.72)
	_tone(s, 49.0, 2.19, 0.42, 163.0, 0.027)
	_noise(s, 3.52, 0.124, 0.42)
	_noise(s, 5.41, 0.52, 0.125, 0.061)
	_tone(s, 83.0, 0.93, 0.49, 91.0, 0.097, 0.062)
	_noise(s, 2.63, 0.37, 0.23, 0.075, 0.067)
	_store("comet", s, -6.0, 0.047, 2)

	s = _buffer(2.18)
	_noise(s, 4.13, 1.88, 0.115, 0.034)
	_noise(s, 2.64, 1.37, 0.28, 0.26)
	_tone(s, 77.0, 0.67, 1.42, 67.0, 0.31, 0.04)
	_noise(s, 3.61, 1.09, 0.086, 0.36, 0.49)
	_store("flyby", s, -12.0, 0.105)

	s = _buffer(1.64)
	_noise(s, 3.38, 0.19, 0.78)
	_tone(s, 52.0, 2.37, 0.71, 257.0, 0.034)
	_noise(s, 5.88, 0.62, 0.21, 0.012)
	_tone(s, 86.0, 1.26, 0.43, 173.0, 0.026, 0.003, 0.047)
	for delay: float in [0.119, 0.265, 0.473, 0.751]:
		var force := 1.0 / (1.0 + 2.7 * delay)
		_noise(s, 6.21 * force, 0.74, 0.091, 0.031, delay)
		_tone(s, 37.0 + 13.0 * delay, 1.63 * force, 0.63, 69.0, 0.083, 0.017, delay)
	_reflect(s, 0.153, 0.27)
	_store("detonation", s, -6.0, 0.063, 2)


func _splinters(s: PackedFloat32Array, count: int, duration: float) -> void:
	for i in count:
		var x := _rng.randf()
		var delay := 0.009 + duration * x * x
		var hz := _rng.randf_range(379.0, 1770.0)
		var gain := 0.54 - 0.27 * x
		_noise(s, 2.92 * gain, 0.044, 0.92, 0.001, delay)
		_tone(s, hz, gain, 0.148, hz * _rng.randf_range(-0.34, 0.86), 0.027, 0.001, delay)
		_tone(s, hz * 2.37, gain * 0.58, 0.11, 0.0, 0.01, 0.001, delay)


func _build_environment() -> void:
	# Low-rate mono beds. Keep a short section beyond the end and blend
	# it over the head, so the noise and filter states cross the loop seam.
	var frames := 4 * DRONE_RATE
	var overlap := 1200
	var fire := PackedFloat32Array()
	var steam := PackedFloat32Array()
	fire.resize(frames + overlap)
	steam.resize(frames + overlap)
	var low := 0.0
	var high := 0.0
	var spark := 0.0
	var gust := 0.0
	for i in fire.size():
		var grain := _rng.randf_range(-1.0, 1.0)
		low += 0.123 * (grain - low)
		gust += 0.0017 * (grain - gust)
		spark *= 0.973
		if grain > 0.996:
			spark = _rng.randf_range(0.37, 1.02)
		fire[i] = low * clampf(1.37 + 19.0 * gust, 0.61, 2.27) + grain * spark
		var air := _rng.randf_range(-1.0, 1.0)
		high += 0.52 * (air - high)
		steam[i] = (air - high) * (0.68 + 0.13 * sin(TAU * 3.0 * i / frames))
	for i in overlap:
		var angle := 0.5 * PI * i / overlap
		fire[i] = fire[frames + i] * cos(angle) + fire[i] * sin(angle)
		steam[i] = steam[frames + i] * cos(angle) + steam[i] * sin(angle)
	fire.resize(frames)
	steam.resize(frames)
	_store("fire_loop", fire, -17.0, 0.13, 0, DRONE_RATE)
	_store("steam_loop", steam, -19.0, 0.082, 0, DRONE_RATE)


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


func _build_scares() -> void:
	var s := _buffer(1.08)
	_throat(s, 0.42, 182, 447, 1580, 1.1)
	for t in [0.0, 0.058, 0.147, 0.216, 0.345]:
		_noise(s, 1.36, 0.097, 0.92, 0.002, t)
		_tone(s, 115, 0.76, 0.076, 180, 0.021, 0.001, t)
	_reflect(s, 0.061, 0.42)
	_store("fright_skitter", s, -4.3)
	s = _buffer(1.74)
	_metal(s, 145, 1.35, 1.3)
	_metal(s, 350, 0.48, 0.83, 0.088)
	_throat(s, 0.65, 68, 60, 414, 1.36)
	_noise(s, 1.5, 0.27, 0.65)
	_reflect(s, 0.17, 0.37)
	_store("fright_clang", s, -4.5)
	s = _buffer(1.47)
	_noise(s, 1.87, 0.6, 0.79)
	_throat(s, 0.54, 116, 191, 910, 1.55)
	_tone(s, 48, 1.15, 0.51, 257, 0.03)
	_reflect(s, 0.042, 0.43)
	_store("fright_hiss", s, -4.5)
	s = _buffer(1.8)
	_noise(s, 2.7, 0.22, 0.96)
	_throat(s, 0.56, 169, 305, 1080, 1.06)
	for i in 26:
		var tap := _rng.randf_range(0.02, 0.92)
		_tone(s, _rng.randf_range(1200, 4600), 0.38, 0.18, 40, 0.03, 0.001, tap)
		_noise(s, 0.7, 0.042, 0.91, 0.001, tap)
	_reflect(s, 0.138, 0.31)
	_store("fright_glass", s, -4.7)
	s = _buffer(3.48)
	for t in [0.03,0.51,0.9]:
		_noise(s, 2.8, 0.79, 0.096, 0.062, t)
		_tone(s, 39, 1.3, 0.72, 74, 0.07, 0.12, t)
	_throat(s, 1.36, 88, 144, 593, 1.2)
	_reflect(s, 0.318, 0.62)
	_store("fright_abyss", s, -4.0)
	s = _buffer(0.39)
	for t in [0.0, 0.034, 0.11, 0.127, 0.21]:
		_noise(s, 1.8, 0.065, 0.95, 0.001, t)
		_tone(s, 144, 0.65, 0.088, 800, 0.009, 0.001, t)
	_store("live_arc", s, -9, 0.24)
	s = _buffer(1.59)
	_noise(s, 1.72, 1.34, 0.66, 0.035)
	_tone(s, 126, 0.65, 0.3, 430, 0.048)
	_reflect(s, 0.04, 0.54)
	_store("pressure_blast", s, -8.5)
	s = _buffer(1.2)
	_tone(s, 63, 1.33, 0.72, 441, 0.095)
	_noise(s, 1.9, 0.37, 0.45)
	_reflect(s, 0.155, 0.33)
	_store("curse", s, -7)
	s = _buffer(0.65)
	for hz in [96,105,192,389]: _tone(s, hz, 0.53, 0.55, 20, 0.3)
	_store("wrong", s, -8)
	s = _buffer(0.19)
	_tone(s, 689, 0.59, 0.13)
	_tone(s, 1033, 0.41, 0.09, 0.0, 0.015, 0.001, 0.044)
	_store("confirm", s, -9)


func _build_aliens() -> void:
	# Dry chitin snap followed by a thin, falling whistle.
	var s := _buffer(0.31)
	_noise(s, 2.14, 0.062, 0.91)
	_tone(s, 152.0, 1.23, 0.096, 475.0, 0.009)
	_tone(s, 718.0, 0.44, 0.21, 1003.0, 0.05, 0.008, 0.019)
	_noise(s, 1.38, 0.089, 0.57, 0.001, 0.034)
	_store("thorn", s, -8.0, 0.14)

	s = _buffer(0.54)
	_throat(s, 0.17, 106.0, 124.0, 408.0, 0.89)
	_noise(s, 1.67, 0.37, 0.74, 0.033)
	_wet_tail(s, 14, 0.29)
	_store("venom", s, -7.0, 0.12)

	s = _buffer(1.12)
	_throat(s, 0.46, 219.0, 188.0, 1020.0, 0.57)
	_tone(s, 169.0, 0.47, 0.65, 448.0, 0.24, 0.16)
	_tone(s, 493.0, 0.36, 0.59, -366.0, 0.22, 0.18)
	_reflect(s, 0.137, 0.52)
	_store("wraith", s, -7.5, 0.09)

	s = _buffer(1.71)
	_throat(s, 1.17, 49.0, 54.0, 352.0, 1.74)
	_tone(s, 43.0, 1.12, 1.14, 65.0, 0.46, 0.052)
	_noise(s, 2.53, 0.68, 0.32, 0.068)
	_reflect(s, 0.119, 0.38)
	_store("roar", s, -5.5, 0.047)

	s = _buffer(0.61)
	_throat(s, 0.29, 89.0, 77.0, 653.0, 1.08)
	_noise(s, 3.46, 0.39, 0.28, 0.16)
	_tone(s, 56.0, 1.22, 0.33, 346.0, 0.062, 0.099)
	_store("rush", s, -6.5, 0.095)

	s = _buffer(0.81)
	_noise(s, 2.48, 0.13, 0.84)
	_tone(s, 52.0, 1.94, 0.41, 213.0, 0.027)
	_noise(s, 3.74, 0.51, 0.19, 0.012, 0.049)
	_wet_tail(s, 21, 0.39)
	_reflect(s, 0.067, 0.24)
	_store("rupture", s, -5.5, 0.073)

	# The voice cracks, then drops out underneath the sanctum's low D.
	s = _buffer(2.85)
	_throat(s, 1.21, 54.0, 148.0, 483.0, 1.34)
	_tone(s, 36.67, 1.35, 2.03, 224.0, 0.33, 0.029)
	_noise(s, 3.48, 1.17, 0.14, 0.021, 0.94)
	_metal(s, 73.3, 1.48, 1.55, 0.94)
	_tone(s, 36.67, 1.85, 1.59, 123.0, 0.054, 0.002, 0.94)
	_reflect(s, 0.229, 0.44)
	_store("regent_down", s, -5.0)


func _build_descent() -> void:
	# A damper kicks loose, then chatters as the pressure escapes.
	var s := _buffer(1.46)
	_metal(s, 196.0, 0.44, 0.29)
	_noise(s, 2.3, 1.22, 0.26, 0.14, 0.036)
	_tone(s, 179.0, 0.29, 0.91, 109.0, 0.21, 0.18)
	_metal(s, 183.0, 0.27, 0.21, 0.39)
	_metal(s, 183.0, 0.14, 0.14, 0.47)
	_reflect(s, 0.053, 0.27)
	_store("vent", s, -8.0, 0.07)

	# A muffled cry and two taps against the inside of the glass.
	s = _buffer(1.32)
	_throat(s, 0.61, 104.0, 65.0, 284.0, 0.66)
	_tone(s, 216.0, 0.5, 0.15, 82.0, 0.011, 0.003, 0.35)
	_metal(s, 943.0, 0.18, 0.32, 0.35)
	_metal(s, 943.0, 0.09, 0.29, 0.59)
	_reflect(s, 0.12, 0.32)
	_store("specimen", s, -7.0, 0.065)

	s = _buffer(2.15)
	_noise(s, 2.3, 0.22, 0.64)
	_noise(s, 3.8, 1.67, 0.068, 0.18)
	_tone(s, 38.0, 1.37, 1.36, 92.0, 0.051, 0.009, 0.14)
	for delay: float in [0.062, 0.18, 0.23, 0.36, 0.57, 0.64, 0.95, 1.37]:
		var weight := 1.0 / (1.0 + 3.0 * delay)
		_noise(s, 2.3 * weight, 0.19, 0.44, 0.002, delay)
		_tone(s, _rng.randf_range(71.0, 237.0), weight, 0.21, 142.0, 0.018, 0.001, delay)
	_reflect(s, 0.152, 0.33)
	_store("cave_in", s, -5.5, 0.055)

	# Cloth drags first; knees, torso and a smaller settling thump follow.
	s = _buffer(0.81)
	_noise(s, 0.69, 0.31, 0.43, 0.042)
	_tone(s, 99.0, 0.58, 0.14, 93.0, 0.015, 0.005, 0.045)
	_noise(s, 2.2, 0.39, 0.16, 0.013, 0.17)
	_tone(s, 52.0, 1.2, 0.38, 87.0, 0.027, 0.009, 0.17)
	_tone(s, 89.0, 0.39, 0.18, 48.0, 0.021, 0.012, 0.34)
	_noise(s, 0.83, 0.27, 0.28, 0.021, 0.35)
	_store("body_drop", s, -7.5, 0.12)

	s = _buffer(0.29)
	_noise(s, 0.64, 0.16, 0.35, 0.033)
	_noise(s, 0.37, 0.14, 0.61, 0.052, 0.063)
	_store("cloth", s, -18.0, 0.17)

	s = _buffer(0.86)
	var air := _buffer(0.86)
	_noise(air, 1.42, 0.74, 0.55, 0.083)
	_noise(air, 0.65, 0.46, 0.37, 0.092, 0.17)
	_band(s, air, 521.0, 265.0, 2.8)
	_band(s, air, 1160.0, 418.0, 1.47)
	_tone(s, 96.0, 0.12, 0.35, 39.0, 0.14, 0.062)
	_store("pant", s, -12.5, 0.085)

	# The knell strikes low; the relic answers with beating upper partials.
	s = _buffer(3.63)
	_metal(s, 73.3, 0.89, 2.72)
	_tone(s, 36.67, 0.79, 3.13, 6.0, 0.15, 0.11)
	_reflect(s, 0.351, 0.46)
	_store("knell", s, -7.0, 0.012)

	s = _buffer(3.94)
	_tone(s, 293.3, 0.47, 3.1, 0.0, 0.01, 0.023)
	_tone(s, 294.6, 0.33, 3.3, -6.0, 0.23, 0.28)
	_tone(s, 702.1, 0.22, 1.7)
	_tone(s, 146.6, 0.38, 2.96, 4.0, 0.21, 0.47)
	_reflect(s, 0.271, 0.39)
	_store("bell", s, -9.0, 0.008)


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


func _duct_air() -> AudioStreamWAV:
	var track := _buffer(8.0, BED_RATE)
	var angle := TAU / track.size()
	var air := 0.0
	var slow := 0.0
	for i in track.size():
		var t := i * angle
		air += 0.37 * (_rng.randf_range(-1.0, 1.0) - air)
		slow += 0.084 * (air - slow)
		# Fade the noise at the loop seam; the pipe keeps singing through it.
		var gust := (0.67 + 0.24 * sin(3.0 * t) + 0.09 * sin(7.0 * t)) * sin(0.5 * t)
		var pipe := sin(1043.0 * t + 12.0 * sin(t) + 3.0 * sin(4.0 * t))
		track[i] = 0.52 * (air - slow) * gust + (0.034 + 0.046 * gust) * pipe
	return _wav(track, BED_RATE)


func _failing_monitor() -> AudioStreamWAV:
	var track := _buffer(11.0, BED_RATE)
	var angle := TAU / track.size()
	for i in track.size():
		var t := i * angle
		var flicker := 0.65 + 0.21 * sin(7.0 * t) + 0.14 * sin(39.0 * t)
		track[i] = flicker * (0.092 * sin(1100.0 * t) + 0.037 * sin(2201.0 * t))
	# Two short attempts at a regular pulse, then the oscillator sags and cuts out.
	for start: float in [0.32, 1.54, 7.13]:
		var offset := roundi(start * BED_RATE)
		var failed := start > 7.0
		var length := roundi((0.61 if failed else 0.16) * BED_RATE)
		for i in length:
			var x := float(i) / length
			var hz := 798.0 - (143.0 * x if failed else 4.0 * x)
			var env := minf(1.0, x * 18.0) * (1.0 - x)
			track[offset + i] += 0.065 * env * sin(TAU * hz * i / BED_RATE)
	return _wav(track, BED_RATE)


func _resonance() -> AudioStreamWAV:
	# A slow 18 Hz swell under audible octaves of the knell.
	var track := _buffer(12.0, BED_RATE)
	var angle := TAU / track.size()
	for i in track.size():
		var t := i * angle
		var phase := 220.0 * t + 0.65 * sin(2.0 * t)
		var swell := 0.72 + 0.28 * sin(t + 0.7 * sin(3.0 * t))
		var root := 0.11 * sin(phase) + 0.18 * sin(2.0 * phase) + 0.09 * sin(4.0 * phase)
		track[i] = root * swell + 0.076 * sin(438.0 * t) + 0.045 * sin(883.0 * t)
	return _wav(track, BED_RATE)


func _vowels() -> AudioStreamWAV:
	# Detuned voices open from a hum into a vowel as the higher partials rise.
	var left := _buffer(13.0, BED_RATE)
	var right := _buffer(13.0, BED_RATE)
	var angle := TAU / left.size()
	for i in left.size():
		var t := i * angle
		var low := 1430.0 * t + 2.1 * sin(3.0 * t)
		var high := 1905.0 * t + 3.2 * sin(2.0 * t + 0.7)
		var open := 0.51 + 0.29 * sin(t) + 0.2 * sin(5.0 * t)
		var bass := 0.105 * sin(low) + open * (0.091 * sin(3.0 * low) + 0.044 * sin(6.0 * low))
		var alto := 0.084 * sin(high) + open * (0.074 * sin(2.0 * high) + 0.038 * sin(5.0 * high))
		left[i] = bass + 0.63 * alto + 0.047 * sin(1427.0 * t)
		right[i] = alto + 0.63 * bass + 0.047 * sin(1909.0 * t)
	return _wav(left, BED_RATE, right)


# Render each drum once. A rapidly slackening skin and a noisy beater drive
# the soft clipper in _wav; the steel hits keep their inharmonic ring.
func _boss_hit(hz: float, tail: float, steel := false) -> PackedFloat32Array:
	var hit := _buffer(tail * 1.5, DRONE_RATE)
	var phase := 0.0
	var step := TAU * hz / DRONE_RATE
	var bend := step * (0.17 if steel else 2.7)
	var ring := 3.27 if steel else 1.57
	var decay := exp(-4.60517 / (tail * DRONE_RATE))
	var body := 1.0
	var strike := 1.0
	for i in hit.size():
		phase += step + bend
		bend *= 0.989
		var skin := sin(phase) + 0.55 * sin(ring * phase) + 0.28 * sin(2.13 * phase)
		var snap := _rng.randf_range(-1.0, 1.0) * strike
		hit[i] = minf(1.0, i / 10.0) * (body * skin + snap)
		body *= decay
		strike *= 0.973
	return hit


func _pattern(track: PackedFloat32Array, hit: PackedFloat32Array, steps: Array[int],
		gain: float) -> void:
	for step in steps:
		var offset := step * BOSS_STEP
		for i in hit.size():
			# Carry the last fill's decay through the downbeat of the loop.
			track[(offset + i) % track.size()] += gain * hit[i]


func _build_boss() -> void:
	# Four bars on one clock. The low drums group eighths 3+3+2; the
	# answering toms and the final double-time ratchet cross those accents.
	var drums := PackedFloat32Array()
	drums.resize(64 * BOSS_STEP)
	var pistons := drums.duplicate()
	var alarm := drums.duplicate()
	var deep := _boss_hit(54.9, 0.57)
	var hide := _boss_hit(82.4, 0.36)
	var rim := _boss_hit(131.0, 0.23)
	var anvil := _boss_hit(219.7, 0.48, true)
	var ratchet := _boss_hit(479.0, 0.12, true)
	_pattern(drums, deep, [0, 6, 12, 16, 22, 28, 32, 38, 44, 48, 54, 60], 2.25)
	_pattern(drums, hide, [3, 10, 15, 19, 26, 30, 35, 42, 51, 57, 59, 62], 1.13)
	_pattern(drums, rim, [5, 14, 25, 31, 37, 46, 47, 53, 58, 63], 0.52)
	_pattern(pistons, anvil, [4, 12, 20, 27, 28, 36, 44, 52, 60], 1.52)
	_pattern(pistons, deep, [7, 18, 24, 39, 45, 50, 56, 61, 63], 1.37)
	_pattern(pistons, rim, [2, 5, 9, 13, 17, 23, 29, 34, 37, 41, 49, 55, 61], 0.88)
	for bar in 4:
		var start := bar * 16
		_pattern(alarm, ratchet, [start, start + 3, start + 6, start + 10, start + 12], 0.96)
		_pattern(alarm, ratchet, [start + 1, start + 5, start + 7, start + 11, start + 15], 0.36)
	_pattern(alarm, anvil, [14, 15, 30, 46, 47, 58, 62, 63], 0.79)

	# Slow, overdriven bass against a gated tritone siren. Both envelopes
	# close at each change of note, including the wrap back to the first D.
	var roots: Array[float] = [36.67, 36.67, 38.89, 32.7, 36.67, 43.65, 38.89, 34.65]
	var phrase := 8 * BOSS_STEP
	for note in roots.size():
		var hz := roots[note]
		for i in phrase:
			var frame := note * phrase + i
			var x := float(i) / phrase
			var phase := TAU * hz * i / DRONE_RATE
			var env := minf(1.0, 9.0 * x) * minf(1.0, 6.0 * (1.0 - x))
			var grit := sin(phase * 2.01 + 1.8 * sin(phase * 3.0))
			drums[frame] += env * (0.47 * sin(phase) + 0.26 * grit)
			var gate := 0.62 - 0.38 * cos(TAU * 4.0 * x)
			var siren := sin(phase * 4.0 + 1.4 * sin(phase * 5.657)) + 0.54 * sin(phase * 5.657)
			alarm[frame] += env * gate * siren
	_drums = _layer(_wav(drums, DRONE_RATE))
	_pistons = _layer(_wav(pistons, DRONE_RATE))
	_alarm = _layer(_wav(alarm, DRONE_RATE))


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
