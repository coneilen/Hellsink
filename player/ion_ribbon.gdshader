shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, skip_vertex_transform;

varying float layer;
varying float span;
varying float gain;
varying vec2 ribbon;
varying vec2 cap;

// Piecewise linear noise gives the channel sharp elbows at two spatial scales.
vec2 jitter(float i, float seed) {
	vec3 h = fract(vec3(i, seed, i + seed) * vec3(0.1031, 0.11369, 0.13787));
	h += dot(h, h.yzx + 19.19);
	return fract((h.xx + h.yz) * h.zy) * 2.0 - 1.0;
}

vec2 channel(float x, float seed) {
	float i = floor(x);
	return mix(jitter(i, seed), jitter(i + 1.0, seed), fract(x));
}

vec2 spine(float u, float length_m, float seed, float age) {
	float cells = clamp(length_m * 0.86, 3.0, 13.0);
	float scale = min(0.12 * length_m, 0.65) * smoothstep(0.0, 0.15, min(u, 1.0 - u));
	vec2 bends = channel(u * cells, seed) + 0.47 * channel(u * cells * 3.6, seed + 8.0);
	return scale * (bends + 0.12 * sin(vec2(41.0, 65.0) * u + age * 38.0 + seed));
}

// Local distances in metres, before orienting the strip about its own tangent.
vec3 station(float u, float strand, float length_m, float width, float seed, float age) {
	vec3 p = vec3(0.0, 0.0, (0.5 - u) * length_m);
	if (strand < 0.0) {
		float phase = TAU * clamp(length_m / 4.2, 1.2, 9.0) * u - 13.0 * age + PI * strand;
		float swell = smoothstep(0.0, 0.12, min(u, 1.0 - u));
		p.xy = vec2(cos(phase), sin(phase)) * swell * min(width, 0.12 * length_m) * (0.42 + age);
	} else if (strand > 2.0) {
		// Roots coincide with actual vertices on the main channel, even on re-strikes.
		float root = (7.0 + (strand - 3.0) * 10.0) / 48.0;
		float angle = strand * 2.4 + seed;
		float reach = min(length_m * 0.24, 2.25);
		vec2 fork = vec2(cos(angle), sin(angle)) * u + 0.28 * channel(u * 8.0, seed + strand) * sqrt(u);
		p.xy = spine(root, length_m, seed, age) + fork * reach;
		p.z = (0.5 - root) * length_m - reach * u * 0.78;
	} else if (strand > 0.0) {
		p.xy = spine(u, length_m, seed, age);
		if (strand == 2.0) {
			p.xy += channel(27.0 * u, seed + 17.0) * min(0.073 * length_m, 0.33) * sin(PI * u);
		}
	}
	return p;
}

void vertex() {
	layer = UV2.x;
	span = length(MODELVIEW_MATRIX[2].xyz);
	float width = length(MODELVIEW_MATRIX[0].xyz);
	float t = COLOR.a;
	float strike = t * 2.85;
	float seed = dot(MODEL_MATRIX[0].xyz, vec3(73.0, 123.0, 91.0)) + floor(strike) * 9.7;
	mat3 frame = mat3(MODELVIEW_MATRIX[0].xyz / width, MODELVIEW_MATRIX[1].xyz / width,
		MODELVIEW_MATRIX[2].xyz / span);
	vec3 a = MODELVIEW_MATRIX[3].xyz + frame * station(UV.x, layer, span, width, seed, t);
	vec3 b = MODELVIEW_MATRIX[3].xyz + frame * station(UV.y, layer, span, width, seed, t);
	vec3 eye = normalize(a + b + vec3(0.0, 0.0, 0.00001));
	vec3 side = cross(b - a, eye);
	float projected = length(side);
	side = projected > 0.00001 ? side / projected : vec3(1.0, 0.0, 0.0);
	vec3 tangent = cross(eye, side);
	float u = mix(UV.x, UV.y, VERTEX.y);
	float end_sign = VERTEX.y * 2.0 - 1.0;
	gain = 1.0;
	if (layer > 0.0) {
		float flash = 1.0 - smoothstep(0.08, 0.92, fract(strike));
		gain = (0.21 + flash) * (1.0 - smoothstep(0.69, 1.0, t));
		width *= 0.64 + 0.36 * flash;
		if (layer > 1.0) {
			width *= 0.48;
			gain *= 0.66 + 0.26 * sin(layer * 8.0 + t * 44.0);
		}
		if (layer > 2.0) {
			width *= 1.0 - 0.7 * u;
			gain *= 1.0 - smoothstep(0.55, 1.0, u);
		}
	} else if (layer < 0.0) {
		width *= 0.23 * (1.0 - 0.55 * t);
		gain = (0.42 + 0.34 * sin(u * 35.0 - t * 21.0 + layer)) * (1.0 - smoothstep(0.45, 1.0, t));
	} else {
		width *= 1.0 - 0.69 * t;
		gain = 1.0 - smoothstep(0.16, 0.79, t);
	}
	// Rounded caps cover cracks between independently rotating segments.
	float pad = width * 0.24;
	cap = vec2(mix(-pad, projected + pad, VERTEX.y), projected) / width;
	ribbon = vec2(u, VERTEX.x);
	VERTEX = mix(a, b, VERTEX.y) + side * VERTEX.x * width + tangent * pad * end_sign;
}

void fragment() {
	float t = COLOR.a;
	float outside = max(0.0, max(-cap.x, cap.x - cap.y));
	float d = length(vec2(ribbon.y, outside));
	float pulse = 0.0;
	if (layer <= 0.0) {
		// Accelerate away from the muzzle so the pulse reads in first person.
		float front = 1.65 * t;
		float echo = max(0.0, front - 0.39);
		float travel = min(abs(ribbon.x - front * front), abs(ribbon.x - echo * echo));
		pulse = 1.0 - smoothstep(0.0, clamp(1.8 / span, 0.046, 0.21), travel);
	} else {
		pulse = 1.0 - smoothstep(0.0, 0.25, abs(ribbon.x - fract(t * 2.85) * 2.2));
	}
	float radius = 0.075 + 0.081 * pulse;
	float aa = clamp(fwidth(ribbon.y) * 0.52, 0.02, 0.58);
	float hot = (1.0 - smoothstep(radius - aa, radius + aa, d)) * min(1.0, radius * 1.65 / aa);
	float halo = pow(max(1.0 - d, 0.0), 3.4) * (1.0 - smoothstep(0.0, 0.24, outside));
	vec3 tint = COLOR.rgb * COLOR.rgb;
	vec3 core = tint * 1.9 + vec3(0.72 + 0.62 * pulse);
	ALBEDO = core * hot + tint * halo * (0.55 + pulse * 0.94);
	ALPHA = min(gain, 1.0) * smoothstep(0.22, 1.05, -VERTEX.z);
}
