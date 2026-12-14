shader_type spatial;
// Material order matches tools/sculpt/build.py. Two-sided for the groomed locks.
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 response;

void fragment() {
	float code = floor(UV.x * 8.0);
	float tip = clamp((fract(UV.x * 8.0) - 0.2) / 0.6, 0.0, 1.0);
	vec3 p = (vec3(UV2, UV.y) - vec3(0.5, 0.1, 0.5)) * 4.0;
	vec2 plane = p.xy + vec2(0.52, -0.33) * p.z;
	vec2 side = p.zy + vec2(0.31, 0.44) * p.x;
	vec4 large = texture(grain, plane * 0.041);
	vec4 patch = texture(grain, side * 0.19 + large.rg * 0.012);
	vec4 pores = texture(grain, plane * 1.32 + patch.bg * 0.009);
	vec4 fiber = texture(grain, vec2(p.x + p.z * 0.61, p.y) * vec2(0.69, 0.071) + large.ba * 0.021);
	float mottling = dot(vec4(large.r, patch.g, pores.r, fiber.g), vec4(0.38,0.27,0.2,0.15));
	float pit = smoothstep(0.58, 0.77, mottling);
	vec3 pigment = COLOR.rgb;
	float relief = 0.18;
	float rough = 0.52;
	float edge = 0.015;
	float blink = 0.0;
	if (code == 0.0) {
		// Bruised thin skin, fine irregular capillaries and chapped patches.
		float vein = 1.0 - smoothstep(0.006, 0.044, abs(patch.r * 0.27 + large.g * 0.73 - 0.48));
		float crust = smoothstep(0.49, 0.65, large.a*0.49 + patch.b*0.25 + fiber.r*0.19 + pores.g*0.07);
		float streak = smoothstep(0.55, 0.74, fiber.a*0.45 + large.b*0.31 + patch.r*0.24);
		pigment *= mix(vec3(1.0), vec3(0.29,0.065,0.05), clamp(0.69*vein + 0.61*crust + 0.59*streak, 0.0, 1.0));
		pigment *= mix(vec3(0.27,0.19,0.20), vec3(1.28,1.16,1.09), smoothstep(0.21,0.74,mottling));
		rough = clamp(0.54 + 0.22 * patch.b - 0.38 * streak, 0.25, 0.8);
		relief += 0.15 * crust;
		SSS_STRENGTH = 0.055;
	} else if (code == 5.0) {
		// Matted roots and thin guard hairs catch the backlight.
		pigment *= (0.42 + 0.89 * tip) * (0.58 + 0.83 * fiber.r);
		rough = 0.8;
		edge = 0.023 * tip;
		RIM = 0.3 * tip;
		RIM_TINT = 0.78;
	} else if (code == 4.0) {
		rough = 0.14;
		relief = 0.0;
		blink = 1.0;
	} else if (code == 3.0) {
		pigment *= (0.29 + 0.86 * fiber.g) * vec3(0.79, 0.49, 0.48);
		rough = 0.15 + 0.14 * patch.g;
		CLEARCOAT = 0.47;
		CLEARCOAT_ROUGHNESS = 0.16;
	} else if (code == 6.0) {
		relief = 0.0;
		edge = 0.0;
		rough = 0.94;
	} else {
		// Keratin at the gum line is darker and stained; worn tips are smoother.
		vec3 stain = code == 2.0 ? vec3(0.42,0.056,0.026) : vec3(0.31,0.24,0.19);
		pigment *= mix(stain, vec3(0.92), smoothstep(0.09,0.68,tip+0.38*(patch.r-0.5)));
		pigment *= 0.51 + 0.78 * fiber.b - 0.37 * pit;
		relief = 0.16;
		rough = mix(0.67, 0.29, tip);
	}
	NORMAL = normalize(NORMAL + relief * (pores.rgb + fiber.rgb * 0.45 - 0.725));
	float rim = pow(1.0 - abs(clamp(dot(NORMAL, VIEW), -1.0, 1.0)), 3.0);
	ALBEDO = pigment;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = code == 6.0 ? 0.02 : 0.39;
	EMISSION = pigment * (0.036 + blink * (2.45 + 1.8 * response.x));
	EMISSION += vec3(1.0,0.36,0.23) * rim * (edge + 0.17 * response.x);
	EMISSION += vec3(0.31,0.019,0.011) * response.y * (0.19 + rim + pigment.r);
}
