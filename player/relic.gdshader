shader_type spatial;
render_mode cull_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float flare = 0.0;
uniform float dread = 0.0;

// Rest space in metres. The same point is the clapper's centre in survivor.py.
const vec3 HEART = vec3(0.045, -0.123, -0.84);

void fragment() {
	float material_id = floor(UV.x * 8.0);
	vec3 p = (vec3(UV2, UV.y) - vec3(0.5, 0.1, 0.5)) * 4.0;
	vec2 plane = p.xy + vec2(0.49, -0.37) * p.z;
	vec2 side = p.zy + vec2(-0.31, 0.52) * p.x;
	vec4 clouds = texture(grain, plane * 0.125);
	vec4 wear = texture(grain, side * 0.58 + clouds.gb * 0.006);
	vec4 fine = texture(grain, plane * 2.8 + wear.ra * 0.004);
	vec4 pores = texture(grain, side * 5.4);
	vec4 fibers = texture(grain, vec2(p.x - p.z * 0.41, p.y + p.z * 0.24)
		* vec2(3.9, 0.32) + clouds.ba * 0.01);
	float grain_value = dot(vec4(clouds.r, wear.b, fine.g, pores.b), vec4(0.32,0.31,0.24,0.13));
	float grit = smoothstep(0.54, 0.78, grain_value);
	float pulse = clamp(flare, 0.0, 1.0);
	float breath = 0.93 + 0.055 * sin(TIME * 4.7) + 0.036 * sin(TIME * 13.1);
	vec3 paint = COLOR.rgb;
	vec3 glow = vec3(0.0);
	float rough = 0.56;
	float metal = 0.0;
	float relief = 0.15;
	float sheen = 0.04;
	float distance_to_heart = length(p - HEART);
	if (material_id == 0.0) {
		// Translucent warm undertone, cool branching capillaries, salt and soot.
		float vessel = 1.0 - smoothstep(0.003, 0.037, abs(clouds.g + wear.a * 0.18 - 0.59));
		float blush = smoothstep(0.26, 0.76, clouds.b * 0.72 + wear.g * 0.28);
		float dirt = smoothstep(0.52, 0.73, clouds.a * 0.32 + wear.r * 0.35 + fine.b * 0.33);
		float sweat = smoothstep(0.48, 0.75, wear.g * 0.62 + fine.r * 0.38);
		paint *= mix(vec3(1.03,1.08,1.04), vec3(1.04,0.76,0.69), blush);
		paint *= mix(vec3(1.0), vec3(0.67,0.86,0.83), vessel * (0.32 + 0.53 * wear.b));
		paint *= mix(vec3(1.0), vec3(0.32,0.31,0.27), dirt);
		paint *= 0.79 + fine.g * 0.28 + pores.a * 0.14;
		rough = 0.57 - 0.33 * sweat + 0.09 * dirt;
		relief = 0.13 + 0.06 * dirt;
		sheen = 0.035 + 0.14 * sweat;
	} else if (material_id == 1.0) {
		// The warm inlays oxidise green while the forged spine pits brown.
		float copper = smoothstep(1.17, 1.6, paint.r / max(paint.b, 0.001));
		float patina = smoothstep(0.53, 0.73, clouds.a * 0.44 + wear.r * 0.35 + fine.b * 0.21);
		vec3 tarnish = mix(vec3(0.095,0.038,0.017), vec3(0.031,0.128,0.097), copper);
		paint = mix(paint, tarnish, 0.72 * patina);
		paint *= 0.72 + 0.63 * fibers.b - 0.36 * grit;
		rough = 0.27 + 0.16 * wear.a + 0.31 * patina;
		metal = 0.83 - 0.55 * patina;
		relief = 0.13 + 0.23 * grit;
		sheen = 0.55 - 0.39 * patina;
	} else if (material_id == 2.0) {
		float chip = smoothstep(0.60, 0.79, fibers.g * 0.44 + fine.b * 0.34 + wear.b * 0.22);
		paint *= mix(vec3(1.0), vec3(0.46,0.29,0.17), 0.39 * grit + 0.6 * chip);
		paint *= 0.73 + fibers.r * 0.48;
		rough = 0.48 + 0.27 * chip;
		relief = 0.12 + 0.31 * chip;
	} else if (material_id == 3.0) {
		float split = 1.0 - smoothstep(0.005,0.055,abs(wear.b + fine.a * 0.21 - 0.55));
		paint *= (0.61 + 0.93 * fine.r) * (1.0 - 0.41 * split);
		rough = 0.41 + 0.19 * wear.a + 0.13 * split;
		relief = 0.23;
		sheen = 0.078;
	} else if (material_id == 4.0) {
		// A cracked clinker suspended in the belfry; the smaller inlaid
		// slivers on the seal catch the same pulse but stay dimmer at rest.
		float core = 1.0 - smoothstep(0.043, 0.06, distance_to_heart);
		float heat = clouds.r * 0.24 + wear.g * 0.49 + fine.b * 0.27;
		float crack = 1.0 - smoothstep(0.009,0.08,abs(heat - 0.47));
		float ash = smoothstep(0.49 + 0.22 * pulse, 0.73 + 0.22 * pulse, heat);
		float hot = (0.33 + 0.73 * crack + 0.41 * pulse) * (1.0 - 0.93 * ash);
		vec3 fire = mix(paint,vec3(1.0,0.55,0.105),clamp(hot * hot,0.0,1.0));
		glow = fire * hot * (0.32 + (1.3 + 1.45 * dread) * core * breath + 6.0 * pulse);
		paint *= 0.19 * (1.0 - ash);
		rough = 0.43 + 0.35 * ash;
		relief = 0.3;
	} else if (material_id == 5.0) {
		// Linen and waxed canvas. Cross-grain in bind space follows each arm.
		vec2 cloth = vec2(p.x + (p.x > 0.15 ? -0.74 : 0.78) * p.z, p.y + p.z * 0.61);
		vec2 weave = texture(grain, cloth.yx * vec2(5.1,0.61)).rg;
		paint *= (0.5 + 0.48 * fibers.g + 0.51 * weave.r) * (1.0 - 0.4 * grit);
		rough = 0.82 + 0.13 * weave.g;
		relief = 0.28;
		sheen = 0.012;
	} else if (material_id == 6.0) {
		float fracture = 1.0 - smoothstep(0.0,0.027,abs(clouds.b + wear.a * 0.12 - 0.6));
		paint *= 0.81 + 0.47 * fine.r + 1.7 * fracture;
		rough = 0.22 + 0.14 * wear.r;
		sheen = 0.28;
		relief = 0.066;
	} else {
		// Polished nail beds, with dirt concentrated at the painted free edge.
		paint *= (0.76 + 0.41 * fibers.b) * (1.0 - 0.43 * grit);
		rough = 0.24 + 0.21 * grit;
		sheen = 0.19;
		relief = 0.067;
	}

	NORMAL = normalize(NORMAL + relief * (fine.rgb * 0.62 + pores.rgb * 0.38 - 0.5));
	float rim = pow(1.0 - abs(clamp(dot(NORMAL, VIEW), -1.0, 1.0)), 3.0);
	vec3 key = normalize(vec3(-0.56,0.83,0.27));
	float lift = max(0.0, dot(NORMAL,key));
	float glint = pow(max(dot(reflect(-VIEW,NORMAL),key),0.0), 10.0 + 54.0 * (1.0-rough));
	vec3 cool = vec3(0.76,0.86,1.0);
	vec3 hot_light = vec3(1.0,0.29,0.063);
	float bounce = (0.54 * breath + 2.1 * pulse) / (1.0 + 99.0 * distance_to_heart * distance_to_heart);
	vec3 half_tone = sqrt(max(paint,vec3(0.0)));
	// A restrained fill keeps the silhouette readable in unlit corridors.
	glow += paint * (0.025 + cool * (0.095 * lift + 0.08 * rim));
	glow += cool * sheen * (0.12 * rim + glint * 0.5) * mix(vec3(0.54),half_tone,metal);
	glow += hot_light * bounce * (paint + half_tone * (0.23 + 0.42 * rim));
	glow += vec3(0.17,0.018,0.006) * dread * (0.018 + rim * 0.37 + half_tone);
	ALBEDO = paint;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.42;
	EMISSION = glow;
}
