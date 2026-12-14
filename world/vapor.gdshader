shader_type spatial;
render_mode cull_front, depth_test_disabled, depth_draw_never, specular_disabled;

// The back faces of the volume bound the integration ray even inside the jet.
// Local -Z is down the pipe; +Y is the projection of buoyancy onto its normal plane.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D eddies : repeat_enable, filter_linear;
uniform vec3 offset;
uniform vec3 extent;
uniform float steps = 30.0;
uniform float clock;
uniform float upward;
uniform int kind; // steam, soot, cold mist
varying vec3 eye;
varying vec3 far_wall;

void vertex() {
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	far_wall = VERTEX;
}

// Sample a single flowing medium, rather than alpha-stacking independent
// facing sprites. Stretching the coordinate down the plume slows the far end.
float density(vec3 p) {
	float h = -p.z;
	bool steam = kind == 0;
	bool mist = kind == 2;
	float age = h * (0.41 + 1.17 * h);
	float t = clock * (steam ? 1.0 : (mist ? 0.21 : 0.37));
	float packet = t - age;
	vec2 q = p.xy;
	float width;
	if (steam) {
		q.y -= upward * h * h * (0.31 + 0.085 * sin(packet * 3.8));
		width = 0.019 + h * (0.119 + 0.165 * h);
	} else if (mist) {
		q.y = 1.8 * (q.y + 0.104 * upward * smoothstep(0.0,0.52,h));
		width = 0.074 + h * 0.34;
	} else {
		width = 0.073 + h * 0.235;
	}
	float pulse = 0.5 + 0.29 * sin(packet * 4.93) + 0.21 * sin(packet * 8.13 + 0.46);
	float drag = h * h * (steam ? 0.115 : 0.145);
	q -= drag * vec2(sin(3.21*packet + 1.4) + 0.57*cos(4.9*packet), cos(3.7*packet));
	if (dot(q,q) > 3.2 * width * width) return 0.0;
	// A larger moving roll bends the fine shear layers. Co-moving samples
	// keep the texture attached to each billow as it peels away from the jet.
	vec3 flow = vec3(q, -packet);
	vec4 roll = textureLod(eddies, (flow*vec3(7.1,8.2,5.1)+vec3(t*0.58,0,0))/32.0, 0.0) - 0.5;
	vec3 curled = flow + vec3(roll.y,-roll.x,roll.z) * (0.049 + 0.21*h);
	vec4 fold = textureLod(eddies, (curled.yzx * vec3(18.0,10.5,19.0) + t*vec3(0.78,0.49,-0.2))/32.0,0.0) - 0.5;
	vec3 threads = curled + fold.yzw * 0.061;
	float lace = textureLod(eddies, (threads * vec3(38.2,42.0,24.0) + t*vec3(0.55,-0.4,1.6))/32.0,0.0).r - 0.5;
	vec2 warped = q / width + (roll.rg * 1.34 + fold.ba * 0.65) * smoothstep(0.02, 0.25, h);
	float r = length(warped);
	float turbulence = 1.24*roll.a + 0.8*fold.r + 0.52*lace;
	// The dense core condenses a little way out from the pipe. Thin curling
	// sheets form in the shear layer as it entrains the surrounding air.
	float entrain = smoothstep(0.015,0.36,h);
	float v = 0.66 - r + turbulence * (0.19 + 1.02*entrain) + 0.22 * pulse;
	float sheet = 1.0 - smoothstep(0.03,0.25,abs(fold.g + 0.74*roll.a + 0.34*lace));
	float wisps = smoothstep(-0.12,0.5,v) * (0.32 + 0.84*sheet + 0.61*turbulence);
	float core = exp(-r*r*5.0) * (1.0 - smoothstep(0.05,0.30,h));
	float fade = smoothstep(0.0,steam ? 0.045 : 0.16,h) * (1.0-smoothstep(0.35 + 0.18*pulse,0.99,h));
	float confinement = 1.0 - smoothstep(0.74,1.0,max(abs(p.x)/extent.x,abs(p.y-offset.y)/extent.y));
	float concentration = steam ? 6.8 / (0.32 + 2.7*h) : (mist ? 2.15 : 6.0);
	float intermittent = smoothstep(-0.2,0.26,0.36 + 0.45*sin(1.67*packet) + 0.23*sin(3.82*packet));
	float density_scale = (steam ? mix(0.18,1.0,intermittent) : 1.0) * (0.39 + 0.85*pulse);
	return max(0.0,wisps + (steam ? 0.92 : 0.13)*core) * fade * confinement * concentration * density_scale;
}

// Restrict integration to the expanding jet. Marching the whole box gives
// too few samples at the narrow outlet and produces visible bands.
void clip_jet(inout vec2 span, vec3 origin, vec3 dir, vec3 plane) {
	float rate = dot(dir, plane);
	float margin = 0.045 - dot(origin, plane);
	if (abs(rate) < 0.00001) {
		if (margin < 0.0) span.y = -1.0;
	} else if (rate < 0.0) {
		span.x = max(span.x, margin / rate);
	} else {
		span.y = min(span.y, margin / rate);
	}
}

void fragment() {
	vec3 ray = far_wall - eye;
	float distance_to_wall = length(ray);
	vec3 dir = ray / max(distance_to_wall,0.0001);
	vec3 chords = (extent + sign(dir) * far_wall) / max(abs(dir),vec3(0.00001));
	float entry = max(0.0,distance_to_wall - min(chords.x,min(chords.y,chords.z)));
	float depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.0-1.0,depth,1.0);
	float end = distance_to_wall * min(1.0,-surface.z/max(0.000001,-VERTEX.z*surface.w));
	if (kind == 0) {
		vec2 range_t = vec2(entry,end);
		clip_jet(range_t,eye+offset,dir,vec3( 1.0,0.0,0.53));
		clip_jet(range_t,eye+offset,dir,vec3(-1.0,0.0,0.53));
		clip_jet(range_t,eye+offset,dir,vec3(0.0, 1.0,0.53+upward*0.36));
		clip_jet(range_t,eye+offset,dir,vec3(0.0,-1.0,0.53));
		entry = range_t.x;
		end = range_t.y;
	}
	float span = end-entry;
	if (span <= 0.0001) discard;
	float far_lod = smoothstep(3.0, 14.0, distance_to_wall);
	float minimum = kind == 0 ? mix(0.52*steps, 5.0, far_lod) : 5.0;
	float count = clamp(ceil(span*steps*(1.0-0.62*far_lod)),ceil(minimum),44.0);
	float stride = span/count;
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(0.06711,0.00584))));
	float along = entry + stride * (0.33 + 0.34*jitter);
	float transmission = 1.0;
	float mean = 0.0;
	float warmth = 0.0;
	for (int i=0; i<44; i++) {
		if (float(i) >= count || transmission < 0.035) break;
		vec3 p = eye + along*dir + offset;
		float absorption = 1.0-exp(-density(p)*stride);
		float weight = absorption*transmission;
		mean += weight * along;
		warmth += weight * (1.0-smoothstep(0.0,0.43,-p.z));
		transmission -= weight;
		along += stride;
	}
	float opacity = 1.0 - transmission;
	if (opacity < 0.003) discard;
	// Illuminate the density-weighted point inside the volume, not the back of
	// the box. This makes a passing light illuminate the actual moving eddies.
	LIGHT_VERTEX = VERTEX * (mean / (opacity * distance_to_wall));
	NORMAL = vec3(0.0,0.0,1.0);
	vec3 color = kind == 1 ? vec3(0.095,0.085,0.079) : (kind == 0 ? vec3(0.78,0.82,0.81) : vec3(0.48,0.59,0.64));
	ALBEDO = color * (0.53 + 0.47*transmission);
	EMISSION = kind == 1 ? vec3(0.095,0.022,0.004)*warmth/opacity : vec3(0.0);
	ALPHA = opacity * (kind == 0 ? 0.72 : 0.93);
}

void light() {
	float mu = dot(VIEW,LIGHT);
	float phase = 1.12 + 0.6 * mu;
	float scatter = 0.54 + 0.36 / (phase * phase);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * scatter / PI);
}
