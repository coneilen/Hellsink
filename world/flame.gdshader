shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled;

// The far wall bounds the ray even when the camera enters the firebox.
// The depth buffer cuts the column off at the floor, coals and intervening props.
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D eddies : filter_linear, repeat_enable;
uniform float clock;
uniform float surge;
varying vec3 eye;
varying vec3 far_wall;

void vertex() {
	far_wall = VERTEX;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

// Each octave bends the streamlines sampled by the next. The two smaller
// fuel pockets break away into separate tongues as the column narrows.
vec3 burn(vec3 p) {
	float h = p.y;
	p.x -= h * (0.09 + 0.065 * h);
	float radius = length(p.xz);
	if (radius > 0.425) { return vec3(0.0); }
	vec3 flow = p * vec3(4.3, 2.7, 4.3) - clock * vec3(0.41, 2.65, -0.27);
	vec3 roll = textureLod(eddies, flow / 32.0, 0.0).rgb - 0.5;
	p.xz += roll.rg * (0.16 + h * 0.36);
	vec3 twist = vec3(dot(p.xz, vec2(0.8, 0.6)), h, dot(p.xz, vec2(-0.6, 0.8)));
	flow = twist * vec3(12.3, 5.1, 12.3) - clock * vec3(0.73, 4.4, 0.38);
	vec3 folds = textureLod(eddies, flow / 32.0, 0.0).rgb - 0.5;
	p.xz += folds.rg * (0.085 + 0.15 * h);
	flow = p * vec3(25.0, 11.0, 25.0) - clock * vec3(1.6, 12.6, -0.5);
	float lace = textureLod(eddies, flow / 32.0, 0.0).a - 0.5;
	float fuel = 0.246 - length(p.xz + vec2(0.046, 0.0)) - 0.286 * h;
	fuel = max(fuel, 0.151 - length(p.xz - vec2(0.14, 0.081)) - 0.231 * h);
	fuel = max(fuel, 0.117 - length(p.xz - vec2(0.067, -0.145)) - 0.255 * h);
	fuel += (0.135 + h * 0.08) * roll.b + 0.27 * folds.b + 0.135 * lace + 0.027 * surge;
	float density = smoothstep(-0.024, 0.022, fuel) * (1.0 - smoothstep(0.33, 0.425, radius));
	density *= 1.0 - smoothstep(1.01, 1.23, h);
	// A thin reaction front, then an increasingly white incandescent core.
	float heat = clamp((fuel + 0.024) * 4.55 - h * 0.115, 0.0, 1.0);
	float hot = heat * heat;
	vec3 radiance = vec3(1.28 + 5.94 * heat, 0.017 + 0.81 * heat + 4.15 * hot, 0.005 + 0.12 * hot + 2.78 * hot * hot);
	return radiance * density;
}

void fragment() {
	vec3 ray = far_wall - eye;
	float distance_to_wall = length(ray);
	vec3 direction = ray / distance_to_wall;
	vec3 half_box = vec3(0.5, 0.62, 0.44);
	vec3 chords = (half_box + sign(direction) * far_wall) / max(abs(direction), vec3(0.00001));
	float entry = max(0.0, distance_to_wall - min(chords.x, min(chords.y, chords.z)));
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float visible_fraction = min(1.0, -surface.z / max(0.000001, -VERTEX.z * surface.w));
	float span = distance_to_wall * visible_fraction - entry;
	if (span <= 0.0) { discard; }

	// Fewer samples at distance; stable interleaved jitter hides slice bands.
	float rate = mix(33.0, 16.0, smoothstep(4.0, 15.0, distance_to_wall));
	float count = clamp(ceil(span * rate), 3.0, 32.0);
	float stride = span / count;
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
	vec3 p = eye + direction * (entry + jitter * stride) + vec3(0.07, 0.62, 0.0);
	vec3 light_sum = vec3(0.0);
	for (int i = 0; i < 32; i++) {
		if (float(i) >= count) { break; }
		light_sum += burn(p);
		p += direction * stride;
	}
	ALBEDO = light_sum * (4.45 * stride);
	ALPHA = smoothstep(0.0, 0.02, light_sum.r);
}
