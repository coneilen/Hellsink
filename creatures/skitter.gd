extends RefCounted


const ROOT := Vector2(0.59, 0.0)


func animate(rig, t: float, moving: float, windup: float, hurt: float) -> void:
	var beat := t * 13.6
	var run := moving * (1.0 - windup * 0.88)
	var breath := sin(t * 4.1 + 0.31 * sin(t * 2.4))
	var load := smoothstep(0.0, 0.7, windup)
	var gape := smoothstep(0.26, 0.91, windup)
	var shiver := sin(t * 47.0) * sin(t * 18.5) * load
	var bound := sin(beat - 0.46) * run
	var pitch := -0.059 * bound - 0.059 * load + 0.045 * hurt
	var rise := 0.009 * breath + 0.029 * cos(2.0 * beat - 0.92) * run
	rise += 0.012 * bound - 0.083 * load - 0.032 * hurt
	var recoil := 0.024 * cos(beat - 0.46) * run + 0.106 * load + 0.056 * hurt
	var shift := Vector2(rise, recoil)
	rig.slide("body", Vector3(0.008 * sin(beat) * run, rise, recoil))
	rig.bend("body", Vector3(pitch, 0.0, 0.0))

	# A low head between strides, a double sideways wrench as the bite loads.
	var wrench := sin(windup * TAU * 1.6) * load
	var sniff := pow(maxf(0.0, cos(t * 3.7)), 12.0) * (1.0 - run)
	var neck := 0.036 * bound - 0.019 * breath - 0.072 * load + 0.255 * gape
	var turn := 0.047 * sin(t * 1.83) + 0.081 * wrench + 0.21 * hurt
	rig.bend("neck", Vector3(neck, turn, 0.03 * bound - 0.058 * wrench))
	var toss := 0.045 * sin(beat - 1.1) * run - 0.046 * sniff + 0.126 * gape
	var cant := -0.049 + 0.047 * sin(t * 2.34) + 0.19 * wrench + 0.053 * shiver
	rig.bend("head", Vector3(toss + 0.034 * shiver + 0.16 * hurt, turn * 0.54, cant - 0.24 * hurt))
	var pant := 0.5 + 0.5 * sin(t * 8.2 + sin(t * 2.4))
	var bite := 0.03 - 0.102 * pant - 0.076 * run * sin(beat - 0.82)
	bite += 0.071 * load - 0.491 * gape + 0.054 * shiver - 0.078 * hurt
	rig.bend("jaw", Vector3(bite, 0.019 * shiver, 0.012 * sin(t * 7.1)))
	var flick := pow(maxf(0.0, sin(t * 4.8 + sin(t * 1.5))), 22.0)
	rig.bend("ear_l", Vector3(0.22 * load - 0.31 * flick, -0.1 * bound, 0.08 * breath))
	rig.bend("ear_r", Vector3(0.28 * load + 0.09 * bound, 0.12 * sniff, 0.25 * sniff))

	# Each pair lands in quick succession, then the next pair takes the load.
	# Coordinates below are the YZ projections of the sculpt's joint pivots.
	for side in ["l", "r"]:
		var phase := beat - (0.92 if side == "r" else 0.0)
		var lead := 0.025 if side == "r" else -0.025
		_leg(rig, "fore_" + side, Vector2(0.656, -0.22), Vector2(0.371, -0.095),
			Vector2(0.131, -0.384), shift, pitch, phase, run, lead, 0.185, 0.134)
		_leg(rig, "mid_" + side, Vector2(0.588, 0.03), Vector2(0.314, 0.171),
			Vector2(0.121, -0.024), shift, pitch, phase - 1.69, run, -lead, 0.154, 0.102)
		_leg(rig, "hind_" + side, Vector2(0.603, 0.347), Vector2(0.356, 0.193),
			Vector2(0.178, 0.535), shift, pitch, phase - 3.28, run, lead, 0.198, 0.128)


func _leg(rig, limb: String, hip: Vector2, knee: Vector2, ankle: Vector2,
		shift: Vector2, pitch: float, phase: float, run: float, lead: float,
		stride: float, height: float) -> void:
	var swing := maxf(0.0, -sin(phase)) * run
	var target := ankle + Vector2(height * swing, lead - stride * cos(phase) * run)
	# Undo the trunk's motion before solving the two links. Positive X turns
	# down toward -Z; the hind stifles fold opposite the two sets of elbows.
	var reach := (target - ROOT - shift).rotated(-pitch) + ROOT - hip
	var upper := knee - hip
	var lower := ankle - knee
	var a := upper.length()
	var b := lower.length()
	var d := clampf(reach.length(), absf(a - b) + 0.001, a + b - 0.001)
	var fold := signf(upper.cross(lower))
	var arc := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0))
	var shoulder := upper.angle_to(reach) - fold * arc
	var shin := lower.angle_to(reach - upper.rotated(shoulder))
	var toe := 0.47 * cos(phase) * swing
	rig.bend(limb, Vector3(shoulder, 0.0, 0.0))
	rig.bend(limb + "_shin", Vector3(shin - shoulder, 0.0, 0.0))
	rig.bend(limb + "_paw", Vector3(toe - shin - pitch, 0.0, 0.0))
