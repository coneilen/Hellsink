shader_type spatial;
// Material order matches tools/sculpt/build.py. Two-sided for the groomed locks.
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform int species;
uniform int variant_id;
uniform float frost = 0.0;
uniform vec4 orbit; // Eye centre and slit slope, mirrored about X.
uniform mat3 head_frame;
uniform vec4 response; // Charge, pain, jaw opening, inhalation.
uniform vec4 expression; // Left/right blink, tremor, brow tension.
uniform float death = 0.0;

varying vec3 face_detail; // Fold compression, thin tissue, moisture.
varying vec3 shift_view;

vec3 bind_position(vec2 uv, vec2 uv2) {
	return (vec3(uv2, uv.y) - vec3(0.5, 0.1, 0.5)) * 4.0;
}

float falloff(vec3 delta, vec3 radii) {
	vec3 d = delta / radii;
	return 1.0 - smoothstep(0.04, 1.0, dot(d, d));
}

void vertex() {
	face_detail = vec3(0.0);
	shift_view = vec3(0.0);
	vec3 p = bind_position(UV, UV2);
	vec3 q = vec3(abs(p.x), p.yz);
	vec3 eye = q - orbit.xyz;
	float code = floor(UV.x * 8.0);
	// Keep the body, fur, enamel and horns out of the face work. Positions
	// below are in sculpt metres; only the final displacement is post-skin.
	if (q.x < 0.24 && eye.z < 0.16 && abs(eye.y) < 0.21 &&
			(code == 0.0 || code == 3.0 || code == 4.0 || code == 6.0)) {
		float side = clamp(p.x * 52.0, -1.0, 1.0);
		float slack = smoothstep(0.0, 0.94, death);
		float spasm = smoothstep(0.0, 0.12, death) * (1.0 - smoothstep(0.12, 0.4, death));
		float pain = response.y * (1.0 - slack) + 0.52 * spasm;
		float shake = expression.z * side * (1.0 - slack);
		float pinch = clamp((0.12 + expression.w) * (1.0 - slack) + 0.34 * pain + shake, 0.0, 1.0);
		float blink = mix(expression.x, expression.y, step(0.0, p.x));
		float close = clamp(blink * (1.0 - slack) + (0.79 + 0.19 * side) * pain
				+ shake + (0.62 - 0.11 * side) * slack, 0.0, 1.0);
		float curl = clamp((0.71 * response.z + 0.37 * response.x) * (1.0 - slack)
				+ (0.45 - 0.32 * side) * pain + shake, 0.0, 1.0);
		float flare = response.w * (1.0 - slack) + 0.26 * pain;

		// Follow the tilted sockets around the sides of the skull. The slit
		// contracts about its own axis; the inner brow pulls down and inward.
		float slit = eye.y - eye.x * orbit.w;
		float depth = eye.z - eye.x * (species == 0 ? 0.32 : 0.57);
		float scale = species == 0 ? 1.0 : 1.32;
		vec3 socket = vec3(eye.x, slit, depth) / scale;
		float lid = falloff(socket, vec3(0.061, 0.046, 0.049));
		float brow = falloff(socket - vec3(-0.018, 0.041, 0.003), vec3(0.096, 0.052, 0.062));
		vec3 shift = vec3(0.0);
		if (code == 4.0) {
			shift.y = -slit * (0.88 * close + 0.09 * pinch) - 0.0015 * close;
			shift.z = 0.004 * close;
			face_detail.z = 1.0 - close;
		} else {
			float nose = 0.0;
			float lip;
			float cheek;
			float bridge;
			float fold;
			vec3 nare = vec3(0.0);
			if (species == 0) {
				// Hollow: split nose leather and short, steep nasal bridge.
				nare = q - vec3(0.040, 1.589, -0.554);
				nose = falloff(nare, vec3(0.062, 0.044, 0.056));
				lip = falloff(q - vec3(0.072, 1.561, -0.505), vec3(0.099, 0.047, 0.116));
				lip *= smoothstep(1.534, 1.556, q.y);
				cheek = falloff(q - vec3(0.124, 1.596, -0.409), vec3(0.081, 0.074, 0.114));
				bridge = falloff(q - vec3(0.048, 1.626, -0.506), vec3(0.092, 0.060, 0.067));
				fold = (q.y + 0.45 * q.z + 0.32 * q.x) * 195.0;
			} else if (species == 1) {
				// Skitter: the raised folds run across the long snout.
				nare = q - vec3(0.044, 0.550, -0.912);
				nose = falloff(nare, vec3(0.068, 0.064, 0.071));
				lip = falloff(q - vec3(0.101, 0.494, -0.799), vec3(0.141, 0.067, 0.213));
				lip *= smoothstep(0.450, 0.477, q.y - 0.15 * (q.z + 0.869));
				cheek = falloff(q - vec3(0.154, 0.535, -0.625), vec3(0.085, 0.095, 0.173));
				bridge = falloff(q - vec3(0.072, 0.579, -0.765), vec3(0.110, 0.086, 0.132));
				fold = (q.z + 0.23 * q.y + 0.18 * q.x) * 181.0;
			} else {
				// Cantor has no nose: tension fans out from the fork of the
				// upper palate. Its two hanging jaw halves move on their bones.
				float arch = q.y - 1.953 + q.x * (0.20 + 7.0 * q.x);
				lip = falloff(vec3(q.x - 0.054, arch, q.z + 0.341), vec3(0.086, 0.039, 0.048));
				cheek = falloff(q - vec3(0.147, 1.911, -0.283), vec3(0.085, 0.087, 0.078));
				bridge = falloff(q - vec3(0.027, 1.996, -0.341), vec3(0.066, 0.072, 0.061));
				fold = (q.y - 0.53 * q.x) * 207.0;
				lip *= smoothstep(1.847, 1.902, q.y);
			}
			// Expand both the nostril rim and its dark inset. Other voids
			// (throat, palate and eye sockets) stay recessed.
			shift += nose * flare * vec3(0.005 + 0.29 * nare.x, 0.004 + 0.31 * nare.y, -0.003);
			if (code != 6.0) {
				// Ease off brow travel as the lids meet so a flinch during
				// a full snarl cannot drive the two rims through one another.
				float squeeze = mix(0.15 * pinch, 0.83, close);
				shift.y -= clamp(slit, -0.018, 0.021) * lid * squeeze;
				shift.z -= 0.004 * lid * close;
				shift += vec3(-0.010, -0.013, -0.006) * brow * pinch * (1.0 - 0.70 * close);
				shift.y -= 0.005 * brow * slack;
				shift += cheek * vec3(0.011 * curl - 0.007 * pain, 0.012 * curl - 0.009 * slack, 0.010 * curl);
				vec3 pull = species == 2 ? vec3(0.010, 0.006, -0.003) : vec3(0.004, 0.014, 0.006);
				shift += lip * (pull * curl - vec3(0.0, 0.005, 0.0) * slack);
				float bunch = bridge * (0.66 * curl + 0.34 * flare);
				shift += bunch * vec3(-0.003, 0.004, -0.0035 * sin(fold));
				face_detail.x = bunch + brow * pinch + cheek * curl * 0.64 + lid * squeeze;
				face_detail.y = max(cheek, max(bridge, brow));
				face_detail.z = max(nose, max(0.82 * lid, 0.68 * lip));
			}
		}
		shift.x *= side;
		shift = head_frame * shift;
		VERTEX += shift;
		shift_view = mat3(MODELVIEW_MATRIX) * shift;
	}
}

void fragment() {
	float code = floor(UV.x * 8.0);
	float tip = clamp((fract(UV.x * 8.0) - 0.2) / 0.6, 0.0, 1.0);
	vec3 p = bind_position(UV, UV2);
	vec2 plane = p.xy + vec2(0.52, -0.33) * p.z;
	vec2 side = p.zy + vec2(0.31, 0.44) * p.x;
	vec4 large = texture(grain, plane * 0.039);
	vec4 patch = texture(grain, side * 0.166 + large.rg * 0.011);
	vec2 folds = vec2(p.x + p.z * 0.61, p.y + 0.29 * abs(p.x) - 0.25 * p.z);
	vec4 fiber = texture(grain, folds * vec2(0.115, 0.83) + large.ba * 0.027 + patch.gb * 0.006);
	vec4 pores = texture(grain, plane * 1.41 + patch.bg * 0.024);
	vec4 fine = texture(grain, side * 3.67 + patch.ra * 0.049);
	float mottling = dot(vec4(large.r, patch.g, pores.r, fiber.g), vec4(0.42, 0.32, 0.13, 0.13));
	float pit = smoothstep(0.61, 0.81, mottling);
	vec3 pigment = COLOR.rgb;
	float height = 0.0;
	float rough = 0.52;
	float spec = 0.38;
	float edge = 0.012;
	float film = 0.0;
	float glow = 0.0;
	float life = 1.0 - smoothstep(0.0, 0.72, death);
	vec2 reaction = response.xy * life;
	if (code == 0.0) {
		// Dark cores with a cooler, diffuse halo and fine tributaries that
		// disappear into the surrounding tissue. Mips converge towards 0.5.
		float vessel = abs(0.74 * large.g + 0.26 * patch.r - 0.425);
		float halo = (1.0 - smoothstep(0.0, 0.079, vessel)) * smoothstep(0.21, 0.66, large.a);
		float vein = halo * (1.0 - smoothstep(0.004, 0.026, vessel));
		float capillary = halo * (1.0 - smoothstep(0.0, 0.055, abs(patch.a - 0.39)));
		float crust = smoothstep(0.53, 0.73, large.a * 0.53 + patch.b * 0.31 + fiber.r * 0.16);
		float tension = min(face_detail.x, 1.0);
		float crease = smoothstep(0.56, 0.86, fiber.a * 0.78 + patch.r * 0.22) * (0.46 + tension);
		// A slight raised collar around each depression catches grazing light.
		float pore = pores.g * 0.78 + fine.r * 0.22;
		float collar = smoothstep(0.55, 0.68, pore);
		float core = smoothstep(0.67, 0.83, pore);
		float thin = max(face_detail.y, 0.66 * large.b);
		film = max(face_detail.z, 0.44 * smoothstep(0.51, 0.72, 0.61 * large.b + 0.39 * patch.g));
		pigment *= mix(vec3(0.45, 0.29, 0.32), vec3(1.38, 1.23, 1.16), smoothstep(0.18, 0.76, mottling));
		pigment *= 1.0 - vec3(0.27, 0.39, 0.09) * halo - vec3(0.41, 0.46, 0.33) * vein;
		pigment *= 1.0 - vec3(0.38, 0.77, 0.69) * min(1.0, crust + 0.76 * capillary);
		pigment *= 1.0 + 0.09 * collar - 0.39 * core - 0.28 * crease + 0.14 * (fine.g - 0.5);
		pigment *= mix(vec3(1.0), vec3(0.79, 0.89, 0.97), death);
		height = 0.00013 * collar - 0.00050 * core + 0.00018 * fine.g + 0.00029 * pores.r;
		height += 0.00058 * vein + 0.00082 * crust - 0.00092 * crease + 0.0015 * patch.g;
		height *= 1.0 - 0.36 * film;
		rough = mix(0.54 + 0.16 * (pores.b - 0.5) + 0.12 * crust + 0.06 * core, 0.21, film);
		spec = 0.37 + 0.19 * film;
		edge = (0.016 + 0.033 * thin) * (1.0 - 0.38 * vein);
	} else if (code == 5.0) {
		// Matted roots and thin guard hairs catch the backlight.
		pigment *= (0.42 + 0.89 * tip) * (0.58 + 0.83 * fiber.r);
		rough = 0.8;
		edge = 0.023 * tip;
		RIM = 0.3 * tip;
		RIM_TINT = 0.78;
	} else if (code == 4.0) {
		pigment = mix(vec3(0.059, 0.044, 0.042), pigment, life);
		glow = life * (2.6 + 1.9 * reaction.x) * (variant_id >= 3 ? (0.62 + 0.38 * face_detail.z) : face_detail.z);
		edge *= life;
		rough = 0.115;
		spec = 0.58;
		film = 1.0;
	} else if (code == 3.0) {
		// Saliva pools on smooth gum margins; the underlying tissue is ridged.
		pigment *= (0.51 + 0.78 * fiber.g) * vec3(1.0, 0.69, 0.67);
		height = 0.00032 * fiber.g + 0.00014 * pores.r + 0.00048 * patch.b;
		film = 0.76 + 0.24 * patch.g;
		rough = 0.135 + 0.14 * patch.b;
		spec = 0.56;
		edge = 0.036;
	} else if (code == 6.0) {
		edge = 0.0;
		rough = 0.94;
		spec = 0.02;
	} else {
		// Keratin at the gum line is darker and stained; worn tips are smoother.
		vec3 stain = code == 2.0 ? vec3(0.42,0.056,0.026) : vec3(0.31,0.24,0.19);
		pigment *= mix(stain, vec3(0.92), smoothstep(0.09,0.68,tip+0.38*(patch.r-0.5)));
		pigment *= 0.51 + 0.78 * fiber.b - 0.37 * pit;
		height = 0.00046 * fiber.b - 0.00058 * pit + 0.00023 * pores.r;
		rough = mix(0.67, 0.29, tip);
		if (code == 2.0) {
			film = 0.45;
			rough *= 0.68;
		}
	}
	// Surface gradient in metres. Include the actual morph in the slope so
	// highlights track moving folds, even without a tangent-space UV unwrap.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 across = cross(dy, NORMAL);
	vec3 along = cross(NORMAL, dx);
	float area = dot(dx, across);
	float hx = dFdx(height) + dot(dFdx(shift_view), NORMAL);
	float hy = dFdy(height) + dot(dFdy(shift_view), NORMAL);
	vec3 slope = (hx * across + hy * along) * sign(area) / max(abs(area), 1e-9);
	NORMAL = normalize(NORMAL - slope * inversesqrt(1.0 + dot(slope, slope)));
	float grazing = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = grazing * grazing * grazing;
	ALBEDO = pigment;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = spec;
	// A broad, warm grazing lobe stands in for transmission. Keep a faint
	// cool strip reflection on the fluid film in rooms with no sky texture.
	float catchlight = smoothstep(0.91, 0.994, dot(reflect(-VIEW, NORMAL), vec3(-0.36, 0.8, 0.48)));
	EMISSION = pigment * (0.047 + glow);
	EMISSION += vec3(1.0, 0.35, 0.22) * (edge * grazing * grazing + 0.17 * reaction.x * rim);
	EMISSION += vec3(0.71, 0.85, 1.0) * film * (0.054 * rim + 0.14 * catchlight * catchlight);
	EMISSION += vec3(0.31, 0.019, 0.011) * reaction.y * (0.19 + rim + pigment.r);
	float ice = frost * life * (0.57 + 0.36 * pores.b);
	ALBEDO = mix(ALBEDO, vec3(0.34,0.64,0.84), ice);
	EMISSION += vec3(0.096,0.36,0.74) * ice * (0.53 + rim);
}
