extends RefCounted


func animate(rig, t: float, moving: float, windup: float, hurt: float) -> void:
	var breath := sin(t * 3.15) * (1.0 - 0.65 * moving)
	var prowl := sin(t * 1.63 + 0.7)
	var pace := moving * (1.0 - 0.78 * windup) * (1.0 - 0.58 * hurt)
	var phase := t * 9.6
	phase -= 0.095 * sin(2.0 * phase)
	var stride := sin(phase) * pace
	var weight := cos(phase) * pace
	var impact := cos(2.0 * phase - 0.24) * pace
	var shake := sin(t * 38.0) * windup * windup
	var crouch := windup * windup

	# Drop onto the supporting leg, then drive up and over it. Keep a slight
	# bias between the two steps so that one shoulder leads the lope.
	var rise := 0.006 * breath - 0.019 * pace - 0.038 * impact + 0.009 * stride
	rise -= 0.12 * windup + 0.047 * hurt
	var back := 0.013 * sin(phase * 2.0) * pace + 0.072 * windup + 0.057 * hurt
	var hip_yaw := -0.132 * stride + 0.012 * prowl + 0.076 * windup
	rig.slide("pelvis", Vector3(0.036 * weight + 0.008 * prowl - 0.034 * hurt, rise, back))
	rig.bend("pelvis", Vector3(0.0, hip_yaw, 0.0))
	_leg(rig, "l", stride, cos(phase), pace, rise, back, hip_yaw)
	_leg(rig, "r", -stride, -cos(phase), pace, rise, back, -hip_yaw)

	# The chest twists against the hips. The head tracks forward under the
	# horns, then pulls back and exposes the throat as the mouth stretches.
	var pitch := 0.028 * breath - 0.122 * pace - 0.053 * impact
	pitch += 0.105 * windup - 0.174 * crouch + 0.245 * hurt
	var twist := 0.27 * stride - 0.045 * weight - 0.26 * windup + 0.19 * hurt
	var roll := -0.073 * weight + 0.015 * prowl + 0.096 * windup - 0.145 * hurt
	rig.bend("spine", Vector3(pitch, twist, roll))
	rig.slide("spine", Vector3(0.0, 0.009 * breath, -0.006 * breath))
	var nod := 0.044 * sin(2.0 * phase - 1.3) * pace + 0.013 * sin(t * 3.15 - 1.1)
	nod += 0.19 * crouch + 0.017 * shake + 0.34 * hurt
	rig.bend("head", Vector3(
		-0.88 * pitch + nod,
		-hip_yaw - 0.89 * twist + 0.047 * prowl + 0.33 * hurt,
		-0.62 * roll - 0.038 * stride - 0.13 * crouch + 0.19 * hurt
	))
	var gape := 0.046 + 0.04 * breath + 0.047 * pace * (1.0 + sin(2.0 * phase - 0.7))
	gape += 0.42 * windup + 0.027 * shake + 0.074 * hurt
	rig.bend("jaw", Vector3(-gape, 0.017 * prowl + 0.03 * windup, 0.0))
	_arm(rig, "l", 1.0, stride, weight, breath, windup, hurt)
	_arm(rig, "r", -1.0, -stride, -weight, breath, windup, hurt)


func _arm(rig, side: String, sign_x: float, swing: float, load: float,
		breath: float, windup: float, hurt: float) -> void:
	var reach := 0.49 * swing - 0.113 * load + 0.028 * breath
	reach += (0.12 - 0.49 * sign_x) * windup - 0.46 * hurt
	var flare := 0.025 * breath + 0.07 * absf(swing) + 0.034 * load
	flare += (0.43 + 0.13 * sign_x) * windup + 0.27 * hurt
	rig.bend("arm_" + side, Vector3(reach, sign_x * (0.064 * swing - 0.13 * windup), sign_x * flare))
	var flex := 0.23 * maxf(swing, 0.0) - 0.142 * load + 0.026 * breath
	flex += (0.43 + 0.12 * sign_x) * windup - 0.24 * hurt
	rig.bend("forearm_" + side, Vector3(flex, sign_x * (0.1 * load + 0.24 * windup), 0.0))
	rig.bend("hand_" + side, Vector3(
		-0.18 * swing - 0.12 * load - 0.31 * windup + 0.22 * hurt,
		sign_x * (0.075 * swing - 0.25 * windup),
		sign_x * (0.06 * load - 0.23 * windup)
	))


func _leg(rig, side: String, stride: float, support: float, pace: float,
		rise: float, back: float, yaw: float) -> void:
	# Roll around the toes at push-off, fold the hock under the haunch,
	# then level the sole as it reaches the ground ahead of the body.
	var flight := maxf(-support, 0.0)
	var lift := 0.157 * flight * flight * pace
	var pitch := (-0.36 if stride > 0.0 else 0.086) * stride * stride
	pitch -= 0.31 * flight * pace * (1.0 + 0.35 * stride)
	var lever := 0.334 if pitch < 0.0 else 0.174
	var down := 0.662 + rise - lift + 0.261 * (1.0 - cos(pitch)) + lever * sin(pitch)
	var aft := 0.06 + 0.326 * stride - back + 0.226 * sin(yaw)
	aft += lever * (cos(pitch) - 1.0) + 0.261 * sin(pitch)

	# Two-link solve in the sagittal plane. Rest vectors are measured down
	# and forward from hip to knee, then from knee to the raised hock.
	var upper := Vector2(0.366, 0.18)
	var lower := Vector2(0.296, -0.24)
	var a := upper.length()
	var b := lower.length()
	var cosine := (down * down + aft * aft - a * a - b * b) / (2.0 * a * b)
	var knee := acos(clampf(cosine, -1.0, 1.0))
	var hip := atan2(-aft, down) + atan2(b * sin(knee), a + b * cos(knee))
	var thigh := hip - upper.angle()
	var shin := upper.angle() - lower.angle() - knee
	rig.bend("thigh_" + side, Vector3(thigh, 0.0, 0.0))
	rig.bend("shin_" + side, Vector3(shin, 0.0, 0.0))
	rig.bend("foot_" + side, Vector3(pitch - thigh - shin, 0.0, 0.0))
