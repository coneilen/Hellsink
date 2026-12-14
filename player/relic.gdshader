shader_type spatial;
render_mode cull_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float flare = 0.0;
uniform float dread = 0.0;

void fragment() {
	// glb.py packs material, edge exposure and the unbent position into two UV sets.
	float slot = floor(UV.x * 8.0);
	float edge = clamp((fract(UV.x * 8.0) - 0.2) / 0.6, 0.0, 1.0);
	vec3 p = (vec3(UV2, UV.y) - vec3(0.5, 0.1, 0.5)) * 4.0;
	vec2 plane = p.xy + p.z * vec2(0.49, -0.37);
	vec2 side = p.zy + p.x * vec2(-0.31, 0.52);
	vec4 clouds = texture(grain, plane * 0.13);
	vec4 wear = texture(grain, side * 0.58 + clouds.gb * 0.005);
	vec4 fine = texture(grain, plane * 2.65 + wear.ra * 0.002);
	vec4 pores = texture(grain, side * 5.4);
	vec4 streak = texture(grain, vec2(p.y + p.x * 0.44 - p.z * 0.22, p.z + p.x * 0.58)
		* vec2(5.6, 0.19) + clouds.ba * 0.004);
	float dirt = smoothstep(0.49, 0.78, dot(vec3(clouds.r, wear.g, fine.a), vec3(0.47, 0.36, 0.17)));
	float grit = smoothstep(0.56, 0.79, wear.b * 0.56 + fine.g * 0.44);
	float score = smoothstep(0.74, 0.89, streak.r) * smoothstep(0.38, 0.66, clouds.g);
	float scuff = smoothstep(0.61, 0.74, wear.a * 0.46 + fine.b * 0.34 + pores.r * 0.2);
	float pulse = clamp(flare, 0.0, 1.0);
	float tension = clamp(dread, 0.0, 1.0);
	vec3 paint = COLOR.rgb;
	vec3 glow = vec3(0.0);
	float rough = 0.55;
	float metal = 0.0;
	float bump = 0.12;
	float coat = 0.0;
	if (slot == 0.0) {
		// Moulded grip: burnished contact patches between dusty rubber ridges.
		paint *= 0.81 + 0.35 * fine.r + 0.17 * streak.g;
		rough = 0.68 - 0.28 * wear.r + 0.18 * grit;
		bump = 0.24;
	} else if (slot == 1.0) {
		paint *= 0.71 + 0.6 * streak.b + 0.27 * score;
		metal = 0.89 - 0.34 * dirt;
		rough = 0.23 + 0.16 * wear.r + 0.18 * grit;
		bump = 0.09;
	} else if (slot == 2.0 || slot == 7.0) {
		// Pale enamel abraded through the primer on exposed bevels. Printed
		// markings wear back to the same finish as the plate underneath.
		if (slot == 7.0) {
			paint = mix(paint, vec3(0.67, 0.66, 0.61), max(scuff, score));
			edge = 0.0;
		}
		float pit = wear.r * 0.45 + fine.r * 0.35 + pores.g * 0.2 + 0.19 * edge;
		float chip = max(smoothstep(0.72, 0.79, pit), score);
		paint *= mix(vec3(1.0), vec3(0.46, 0.39, 0.32), dirt);
		paint *= 1.0 - 0.42 * smoothstep(0.64, 0.72, pit);
		paint = mix(paint, vec3(0.09, 0.109, 0.13) * (0.55 + streak.b), chip);
		rough = 0.31 + 0.17 * wear.b + 0.15 * grit - 0.13 * chip;
		metal = 0.72 * chip;
		coat = 0.24 * (1.0 - chip);
		bump = 0.066 + 0.19 * chip;
	} else if (slot == 3.0) {
		paint *= 0.72 + 0.46 * fine.r + 0.27 * scuff;
		rough = 0.51 + 0.17 * wear.r - 0.092 * streak.b;
		bump = 0.14;
	} else if (slot == 4.0) {
		// Only the sealed gauge segments and lock telltales are powered.
		float beat = pow(0.5 + 0.5 * sin(TIME * 8.5), 6.0);
		glow = paint * (1.45 + 0.85 * pulse + 1.1 * beat * tension);
		rough = 0.21;
		bump = 0.015;
	} else if (slot == 5.0) {
		// Two directions of thread across the flex panels.
		vec2 loom = (plane + side * vec2(0.28, -0.43)) * 4300.0;
		vec2 weave = cos(loom) * (1.0 - smoothstep(vec2(1.0), vec2(3.14), fwidth(loom)));
		paint *= 0.65 + 0.41 * fine.g + 0.31 * streak.a + 0.16 * weave.x * weave.y;
		rough = 0.78 + 0.15 * wear.r;
		bump = 0.29;
	} else {
		// Impact scales: graphite faces, silvered hairline scratches.
		paint *= 0.81 + 0.34 * fine.g + 0.23 * scuff;
		paint += vec3(0.071, 0.078, 0.085) * score;
		rough = 0.26 + 0.16 * wear.b + 0.15 * grit;
		metal = 0.23 + 0.32 * score;
		coat = 0.36;
	}

	// Let the environment and transient lights supply the actual reflections.
	vec3 relief = fine.rgb * 0.58 + pores.rgb * 0.42 - 0.5;
	NORMAL = normalize(NORMAL + bump * relief);
	ALBEDO = paint * (1.0 - 0.23 * grit);
	METALLIC = metal;
	ROUGHNESS = clamp(rough + 0.12 * dirt - 0.045 * pulse * coat, 0.16, 0.96);
	SPECULAR = 0.46;
	CLEARCOAT = coat * (1.0 - dirt);
	CLEARCOAT_ROUGHNESS = 0.32 + 0.28 * grit;
	EMISSION = glow;
}
