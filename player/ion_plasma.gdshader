shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

varying float visibility;

void vertex() {
	float t = COLOR.a;
	float diameter = length(MODELVIEW_MATRIX[0].xyz);
	float release = 1.0 - pow(max(1.0 - t / 0.39, 0.0), 2.5);
	float collapse = smoothstep(0.39, 0.97, t);
	float size = diameter * (0.11 + 0.89 * release) * (1.0 - 0.96 * collapse);
	vec4 center = MODELVIEW_MATRIX[3];
	// Keep the view open when the observer is caught inside the field.
	visibility = smoothstep(0.04, 0.55, -center.z / max(0.01, size));
	center.xy += VERTEX.xy * size;
	POSITION = PROJECTION_MATRIX * center;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = COLOR.a;
	float a = atan(p.y, p.x + 0.00001);
	float twist = a + r * (2.1 - 4.2 * t) + t * 2.4;
	float curl = sin(twist * 5.0 + 1.3 * sin(a * 3.0 - t * 12.0));
	float ripple = sin(13.0 * a + t * 19.0 + curl * 2.5) + 0.48 * sin(31.0 * a - t * 32.0);
	float field = r + 0.071 * curl + 0.032 * ripple;
	float edge = abs(field - 0.77);
	float rim = 1.0 - smoothstep(0.0, 0.031, edge);
	float vapor = 1.0 - smoothstep(0.0, 0.22, edge);
	float current = sin(field * 25.0 - t * 16.0 + 1.6 * curl);
	float veil = smoothstep(0.12, 0.43, r) * (1.0 - smoothstep(0.55, 0.83, field));
	float veins = smoothstep(0.64, 1.0, current) * veil;
	float ignition = 1.0 - smoothstep(0.0, 0.32, t) + 0.75 * smoothstep(0.63, 0.91, t);
	float nucleus = exp2(-r * r * 72.0) + 0.44 * exp2(-abs(p.y) * 85.0 - abs(p.x) * 4.0);
	vec3 tint = COLOR.rgb * COLOR.rgb;
	vec3 hot = tint * 1.7 + vec3(0.38);
	ALBEDO = tint * (0.34 * vapor + 0.14 * veil + 0.41 * veins)
		+ hot * (rim * (0.46 + 0.26 * curl) + nucleus * (0.17 + 1.25 * ignition));
	ALPHA = visibility * (1.0 - smoothstep(0.89, 1.0, t)) * (1.0 - smoothstep(0.91, 1.0, r));
}
