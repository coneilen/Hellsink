extends RefCounted


func animate(rig, t: float, moving: float, windup: float, hurt: float) -> void:
	var heave := sin(t * 2.15)
	var breath := sin(t * 2.81 - 0.7)
	var drift := sin(t * 1.37)
	var gather := sin(windup * PI)
	var cry := smoothstep(0.22, 1.0, windup)
	var shudder := sin(t * 29.0) * (0.018 * cry + 0.055 * hurt)
	rig.slide("float_root", Vector3(
		0.032 * drift,
		0.058 * heave + 0.105 * cry - 0.045 * gather - 0.039 * hurt,
		0.035 * cos(t * 2.15) + 0.073 * hurt
	))
	rig.bend("float_root", Vector3(
		-0.135 * moving + 0.023 * breath,
		0.064 * sin(t * 1.53),
		0.048 * sin(t * 1.37 - 0.9)
	))
	rig.slide("chest", Vector3(0.0, 0.012 * breath, -0.008 * breath))
	rig.bend("chest", Vector3(
		0.039 * breath - 0.115 * gather + 0.1 * cry + 0.23 * hurt,
		-0.052 * drift - 0.19 * hurt,
		-0.034 * drift - 0.145 * hurt
	))
	rig.bend("head", Vector3(
		0.098 * moving - 0.049 * sin(t * 2.81 - 1.4) - 0.11 * gather + 0.19 * cry + shudder,
		0.095 * sin(t * 1.19 + 0.4) + 0.31 * hurt,
		0.109 * sin(t * 1.63) * (1.0 - cry) + 0.2 * hurt
	))
	rig.bend("tongue", Vector3(
		0.13 * sin(t * 4.3) - 0.26 * cry + 0.28 * hurt,
		0.16 * sin(t * 3.53), 0.18 * drift + 0.13 * sin(t * 7.1) * cry
	))
	_side(rig, "l", -1.0, t, moving, gather, cry, hurt, shudder)
	_side(rig, "r", 1.0, t, moving, gather, cry, hurt, shudder)

	# Counter the thorax so the entrails hang under it as the shoulders roll.
	rig.bend("belly", Vector3(
		0.08 * sin(t * 2.15 - 1.2) - 0.09 * cry - 0.16 * hurt,
		0.11 * sin(t * 1.65), -0.062 * drift + 0.1 * hurt
	))
	_trail(rig, "left", t, -1.6, moving, cry, hurt)
	_trail(rig, "middle", t, 0.0, moving, cry, hurt)
	_trail(rig, "right", t, 1.9, moving, cry, hurt)


func _side(rig, suffix: String, s: float, t: float, moving: float, gather: float,
		cry: float, hurt: float, shudder: float) -> void:
	var reach := sin(t * 2.15 + s * 1.25)
	var gape := 0.045 + 0.039 * sin(t * 2.81 + 0.3 * s) + 0.27 * cry + 0.12 * hurt
	rig.bend("jaw_" + suffix, Vector3(-0.46 * gape, -0.13 * s * gape, s * (gape + shudder)))
	# Elbows flare first, then the forearms and talons sweep up around the face.
	rig.bend("arm_" + suffix, Vector3(
		0.081 * reach + 0.24 * moving + 0.32 * gather + 1.04 * cry - 0.42 * hurt,
		s * (0.054 * sin(t * 1.71) + 0.12 * cry),
		s * (0.067 * sin(t * 2.15 + s) + 0.55 * gather + 0.29 * cry + 0.24 * hurt)
	))
	rig.bend("fore_" + suffix, Vector3(
		0.104 * sin(t * 2.15 + s - 1.0) + 0.16 * moving + 0.73 * cry + 0.3 * hurt,
		s * (0.09 * reach + 0.27 * gather),
		s * (0.05 * reach - 0.14 * gather + shudder)
	))
	rig.bend("hand_" + suffix, Vector3(
		0.135 * sin(t * 2.15 + s - 1.9) - 0.26 * gather + 0.58 * cry - 0.43 * hurt,
		s * (0.14 * sin(t * 1.91 + s) + 0.42 * cry),
		s * (0.115 * reach - 0.16 * cry + shudder)
	))


func _trail(rig, suffix: String, t: float, phase: float, moving: float, cry: float, hurt: float) -> void:
	var wave := t * 2.46 + phase
	var curl := t * 1.83 + phase
	rig.bend("gut_" + suffix, Vector3(
		0.14 * sin(wave) - 0.39 * moving - 0.19 * hurt,
		0.12 * cos(curl), 0.15 * sin(curl) + phase * 0.093 * cry
	))
	rig.bend("tip_" + suffix, Vector3(
		0.29 * sin(wave - 1.32) - 0.24 * moving + 0.31 * cry,
		0.23 * sin(curl - 0.96), 0.31 * sin(curl - 1.45) + phase * 0.14 * hurt
	))
