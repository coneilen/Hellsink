shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_never, specular_disabled;

uniform sampler2D field_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
// Zero length selects externally animated puffs, including projectile trails.
instance uniform vec4 vent = vec4(0.0);

varying vec2 rotation;
varying vec2 patch_origin;
varying float age;
varying float softness;
varying float warmth;
varying float kind;

mat2 turn(vec2 cs) {
	return mat2(cs, vec2(-cs.y, cs.x));
}

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	vec2 diameter = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	age = INSTANCE_CUSTOM.x;
	float spin = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z;
	kind = INSTANCE_CUSTOM.w;
	warmth = 0.0;
	vec2 stretch = vec2(0.0);

	if (vent.w > 0.0) {
		bool steam = kind < 0.5;
		bool soot = kind > 0.5 && kind < 1.5;
		float phase = spin;
		float rate = (steam ? 0.82 : (soot ? 0.37 : 0.25)) * sqrt(2.5 / vent.w);
		float clock = TIME * rate + phase;
		float cycle = clock + age;
		age = fract(cycle);
		// Only change a parcel's identity when its opacity has reached zero.
		seed = fract(seed + floor(cycle) * 0.618034);
		float a = seed * TAU;
		float twist = fract(seed * 17.31) * 2.0 - 1.0;
		spin = a + twist * age * 2.4;
		float t2 = age * age;
		vec3 axis = vent.xyz;
		vec3 side = normalize(cross(axis, abs(axis.y) > 0.94 ? vec3(1,0,0) : vec3(0,1,0)));
		vec3 across = cross(side, axis);
		// Adjacent parcels share the broad bends, then peel away independently.
		float wave = 3.7 * clock - 5.6 * age + phase * 13.0;
		vec2 bend = vec2(sin(wave), cos(wave * 1.37 + phase * 9.0));
		vec2 roll = vec2(cos(spin), sin(spin));
		vec2 drift = age * (bend * (0.018 + 0.062 * age) + roll * (steam ? 0.060 : 0.102));
		vec3 path = side * drift.x + across * drift.y;
		float width;
		if (steam) {
			// A narrow, fast core slows down and turns upward as it entrains air.
			path += axis * age * (1.40 - 0.56 * age) + vec3(0, 0.22 * t2, 0);
			width = 0.070 + age * (0.36 + 0.15 * age);
			stretch = (mat3(VIEW_MATRIX) * axis).xy * (1.0 - smoothstep(0.0, 0.33, age));
			COLOR.a *= 1.0 - smoothstep(0.13, 1.0, age);
		} else if (soot) {
			path += axis * (0.87 * age - 0.19 * t2) + vec3(0, 0.30 * t2, 0);
			width = 0.185 + 0.52 * age;
			warmth = (1.0 - smoothstep(0.0, 0.54, age)) * (0.81 + 0.19 * sin(4.0 * wave));
			COLOR.a *= 1.0 - smoothstep(0.25, 1.0, age);
		} else {
			path += axis * age * (1.09 - 0.25 * age) - vec3(0, 0.085 * t2, 0);
			width = 0.18 + 0.58 * age;
			COLOR.a *= 1.0 - smoothstep(0.12, 1.0, age);
		}
		COLOR.a *= smoothstep(0.0, steam ? 0.022 : 0.075, age);
		center += mat3(VIEW_MATRIX) * (path * vent.w);
		diameter = vec2(width * vent.w * (1.0 + 0.17 * twist));
	}

	// Construct the billboard in view space so the interpolated view position
	// used by fog, clustered lights and soft intersections matches its pixels.
	patch_origin = fract(vec2(13.71, 37.53) * seed);
	rotation = vec2(cos(spin), sin(spin));
	UV = VERTEX.xy * 2.0;
	vec2 offset = turn(rotation) * (VERTEX.xy * diameter);
	offset += stretch * dot(stretch, offset) * 1.25;
	VERTEX = center + vec3(offset, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	softness = max(0.035, 0.19 * min(diameter.x, diameter.y));
	COLOR.a *= smoothstep(0.045, 0.14 + 1.75 * softness, -center.z);
	// Let a pilot see along a fresh wake. A sidelong view retains its full
	// density, and world-space leaks and fires don't depend on the crosshair.
	if (vent.w == 0.0 && kind < 2.5) {
		float near_eye = 1.0 - smoothstep(1.4, 7.0, -center.z);
		float sight = 1.0 - smoothstep(0.014, 0.21, length(center.xy)/max(0.05,-center.z));
		COLOR.a *= 1.0 - near_eye * sight * 0.84;
	}
}

void fragment() {
	// Forward+ depth already uses [0,1] NDC, with near at one. Inverting the
	// projection directly handles reverse Z and perspective foreshortening.
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float contact = smoothstep(0.0, softness, VERTEX.z - scene.z / max(scene.w, 0.000001));

	// Sample a moving streamline, then carry two scales of density around it
	// at different speeds. Age drives the motion even for very short bursts.
	vec2 p = UV;
	float flame = step(2.5, kind);
	float travel = age * (1.0 + 0.85 * flame);
	vec2 q = p * (0.175 - 0.034 * age);
	vec4 flow = texture(field_map, patch_origin.yx + q * 0.73 + vec2(0.057, -0.041) * travel);
	vec2 curl = vec2(0.5 - flow.b, flow.g - 0.5) * 2.0;
	vec2 warp = curl * (0.032 + 0.055 * travel);
	vec4 cloud = texture(field_map, patch_origin + q + warp - vec2(0.023, 0.069) * travel);
	vec2 fine = turn(vec2(0.6, 0.8)) * (q + warp * 0.53);
	vec4 lace = texture(field_map, patch_origin + 2.36 * fine + vec2(0.11, -0.083) * travel);

	float feather = 1.0 - smoothstep(0.54, 1.0, dot(p, p));
	if (flame > 0.5) {
		// The cool perimeter burns through before the core. A rising threshold
		// splits the lobe into hot pockets rather than fading a glowing disc.
		vec2 lobe = p + curl * (0.18 + 0.32 * age);
		float fuel = 0.82 - dot(lobe, lobe) + 1.37 * (cloud.r - 0.5);
		fuel += (0.48 + 1.12 * age) * (lace.r - 0.5) + 0.48 * (flow.a - 0.5);
		float core = smoothstep(0.08, 0.91, fuel);
		float cooling = age + 0.36 * (1.0 - core);
		vec3 fire = mix(vec3(8.0, 6.3, 2.65), vec3(4.1, 0.82, 0.038), smoothstep(0.04, 0.42, cooling));
		fire = mix(fire, vec3(0.95, 0.018, 0.002), smoothstep(0.40, 0.83, cooling));
		float breakup = 0.79 * smoothstep(0.19, 1.0, age);
		float burn = smoothstep(-0.10, 0.32, fuel - breakup) * (1.0 - smoothstep(0.68, 1.0, age));
		ALBEDO = vec3(0.0);
		EMISSION = fire * (COLOR.rgb / vec3(1.0, 0.42, 0.09)) * (0.42 + 0.58 * core);
		ALPHA = COLOR.a * burn * feather * contact;
	} else {
		// Soot holds dense, self-shadowed knots; cold mist shreds into finer strands.
		float mist = step(1.5, kind);
		float soot = step(0.5, kind) - mist;
		vec2 edge = p + curl * (0.10 + 0.19 * age + 0.09 * mist);
		float grain = mix(cloud.r, lace.r, 0.28 + 0.13 * mist - 0.08 * soot);
		float column = 0.57 - 0.79 * dot(edge, edge) + 1.60 * (grain - 0.5);
		column += 0.56 * (flow.a - 0.5) - 0.12 * age - 0.09 * mist + 0.10 * soot;
		float density = smoothstep(-0.16, 0.88, column) * feather;
		ALPHA = COLOR.a * density * contact;

		// A convex envelope plus the filtered density gradient gives each fold a
		// lit shoulder and a shaded interior, without sparkling fine-scale normals.
		vec2 slope = 0.73 * edge - 2.4 * (cloud.gb - 0.5) - 0.75 * (lace.gb - 0.5);
		NORMAL = normalize(vec3(turn(rotation) * slope, 0.68));
		float shoulder = 1.0 - NORMAL.z;
		float shade = 0.83 + 0.28 * NORMAL.y + 0.46 * shoulder - (0.31 + 0.22 * soot) * density;
		ALBEDO = COLOR.rgb * (0.73 + 0.39 * shade);
		float fill = vent.w > 0.0 ? 0.29 : 0.52;
		EMISSION = COLOR.rgb * shade * fill;
		EMISSION += vec3(0.16, 0.036, 0.008) * warmth * (0.73 - 0.52 * NORMAL.y);
	}
	if (ALPHA < 0.001) {
		discard;
	}
}

void light() {
	// Forward scattering brightens backlit edges. Wrapped diffuse keeps the
	// far side translucent when a flashlight moves across the cloud.
	float phase = 1.0 + 0.56 * dot(LIGHT, VIEW);
	float scatter = 0.69 / (phase * phase);
	float wrap = clamp(0.48 + 0.52 * dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * (0.36 * scatter + 0.64 * wrap) / PI);
}
