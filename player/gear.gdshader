shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 flux : source_color = vec4(0.1, 0.95, 1.0, 1.0);
uniform float clock = 0.0;
uniform float flare = 0.0;
uniform float charge = 0.0;
uniform float stored = 0.0;
uniform float alternate = 1.0;

varying vec3 rest;
varying flat int finish;

void vertex() {
	finish = int(COLOR.a * 255.0 + 0.5);
	rest = VERTEX;
	if (finish == 10) {
		// All vertices of a filament sample the same moving field at each bend.
		vec3 p = VERTEX * 84.0;
		float jump = floor(clock * 21.0) * 8.3;
		VERTEX += sin(p.zxy + jump) * cos(p.yzx - 27.0 * clock) * (0.007 + 0.006 * flare);
	}
}

float rect(vec2 uv, vec2 center, vec2 radius) {
	vec2 d = abs(uv - center) - radius;
	return 1.0 - smoothstep(-0.003, 0.004, max(d.x, d.y));
}

vec3 vitals(vec2 uv, vec3 led) {
	vec2 grid = abs(fract(uv * vec2(18.0, 10.0)) - 0.5);
	float line = smoothstep(0.45, 0.49, max(grid.x,grid.y));
	vec3 screen = vec3(0.002, 0.022, 0.019) + led * (0.022 * line);
	float badge = max(rect(uv,vec2(0.137,0.76),vec2(0.082,0.048)),
		rect(uv,vec2(0.137,0.76),vec2(0.027,0.15)));
	float bar = rect(uv,vec2(0.595,0.84),vec2(0.333,0.044));
	bar *= step(0.16,fract(uv.x * 21.0)) * (0.16 + 0.84 * step(uv.x,0.78 + charge*0.16));
	float rule = rect(uv,vec2(0.49,0.115),vec2(0.44,0.026));
	rule *= step(0.12,fract(uv.x * 10.0));
	float x = fract(uv.x * 1.68 - clock * 0.93);
	float wave = 0.38 + 0.025 * sin(x * 12.566);
	wave -= 0.09 * max(0.0, 1.0 - abs(x-0.35)*20.0);
	wave += 0.32 * max(0.0, 1.0 - abs(x-0.41)*24.0);
	wave -= 0.15 * max(0.0, 1.0 - abs(x-0.47)*20.0);
	wave += 0.07 * max(0.0, 1.0 - abs(x-0.65)*9.0);
	float trace = (1.0 - smoothstep(0.012,0.039,abs(uv.y-wave))) * step(abs(uv.x-0.5),0.46);
	float sweep = 1.0 - smoothstep(0.0,0.12,abs(uv.x-fract(clock*0.74)));
	screen += led * (badge + 0.63 * bar + 0.28 * rule + trace * 1.25 + 0.25*sweep);
	screen += vec3(0.2,0.7,1.0) * (1.0-alternate) * (rule+badge);
	return screen * (0.95 + 0.05 * sin(uv.y * 260.0));
}

vec3 tracker(vec2 uv, vec3 led) {
	vec2 p = (uv - 0.5) * vec2(2.17, 1.0);
	float r = length(p);
	vec2 q = abs(p);
	float aperture = 0.32 - 0.11 * charge - 0.045 * stored;
	float halo = 1.0 - smoothstep(0.014,0.033,abs(r-aperture));
	float ticks = step(0.58,cos(atan(p.y,p.x+0.00001)*24.0)) * (1.0-smoothstep(0.018,0.03,abs(r-0.415)));
	float crosshair = (1.0 - smoothstep(0.006,0.02,min(q.x,q.y))) * step(0.065,r) * step(r,0.43);
	float brackets = max(rect(q,vec2(0.58,0.265),vec2(0.016,0.12)),
		rect(q,vec2(0.53,0.37),vec2(0.064,0.016)));
	float levels = rect(q, vec2(0.84,0.19),vec2(0.11,0.18)) * step(0.36,fract(q.y*14.0));
	levels *= 0.18 + 0.82 * step(q.y,0.19 + 0.11*sin(clock*2.6) + charge*0.19);
	float dot_light = 1.0 - smoothstep(0.025,0.046,r);
	float sweep = 1.0 - smoothstep(0.0,0.056,abs(p.y - 0.43*sin(clock*1.9)));
	vec2 lock = abs(vec2(p.x+p.y,p.x-p.y))*0.707;
	float diamond = 1.0 - smoothstep(0.007,0.018,abs(max(lock.x,lock.y)-0.108));
	float auto_scan = step(q.x,0.42) * step(q.y,0.43) * sweep * (1.0-alternate);
	return led * (0.025 + halo*1.5 + ticks*0.9 + crosshair*0.85 + levels + 0.16*sweep + auto_scan)
		+ vec3(1.0,0.54,0.09) * (brackets + 2.0 * dot_light + diamond);
}

void fragment() {
	vec3 paint = pow(COLOR.rgb,vec3(2.2));
	vec3 led = flux.rgb;
	vec3 glow = vec3(0.0);
	float rough = 0.52;
	float metal = 0.0;
	float rim = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0), 2.6);
	float drive = 1.0 + charge * 0.72 + flare * 2.5;
	vec2 sheet = rest.xy + vec2(0.59, -0.83) * rest.z;
	vec4 oil = texture(grain, sheet * 0.84);
	vec4 pits = texture(grain, (rest.zy + vec2(-0.42, 0.73) * rest.x) * 8.3);
	if (finish == 13 || finish == 21) {
		paint = vec3(0.003);
		glow = finish == 13 ? vitals(UV,led) : tracker(UV,led);
		rough = 0.27;
	} else if (finish == 18) {
		float heat = 0.48 + oil.g * 0.4 + 0.12 * sin(clock*13.0 + rest.z*145.0);
		paint = vec3(0.15,0.024,0.003);
		glow = mix(vec3(1.0,0.065,0.001),vec3(1.0,0.68,0.09),heat*heat) * (heat + flare*2.4 + 0.3*charge);
	} else if (finish == 23) {
		float flash = smoothstep(0.15,0.85,flare);
		paint = led * 0.14;
		glow = mix(led,vec3(1.0,0.89,0.64),flash) * (0.24 + 0.85*charge + 7.5*flash);
	} else if (finish == 25) {
		float wave = 0.5 + 0.5*sin(clock*8.5 - length(rest.xy)*154.0 + rest.z*52.0);
		paint = vec3(0.1,0.01,0.0);
		glow = mix(vec3(1.0,0.045,0.003),vec3(1.0,0.39,0.035),wave * charge);
		glow *= (0.16 + 1.35*charge + flare*3.7) * (0.69 + 0.6*wave + rim);
	} else if (finish == 26) {
		float lit = step(floor(UV.x*10.0)+0.5,charge*10.0);
		paint = vec3(0.012);
		glow = led * step(0.17,fract(UV.x*10.0)) * (0.065 + lit*1.3);
	} else if (finish == 28) {
		float breath = 0.5 + 0.5*sin(clock*4.8);
		paint = led*0.12;
		glow = led*(0.43 + 1.9*stored*breath + 2.7*flare + 0.5*(1.0-alternate));
	} else if (finish == 29) {
		float pulse = 0.5 + 0.5*cos(rest.x*127.0 + rest.y*64.0 - clock*11.0);
		paint = led*0.13;
		glow = mix(led,vec3(0.75,0.95,1.0),0.34*pulse) * (0.61 + 1.5*(1.0-alternate) + pulse);
	} else if (finish == 19) {
		float sweep = pow(max(0.0,cos(rest.x * 23.0 - sin(clock * 3.0)*2.8)),14.0);
		glow = mix(led, vec3(1.0),sweep*0.6) * (0.8 + 2.2*sweep) * drive;
		paint = led * 0.18;
	} else if (finish == 20) {
		vec4 cells = texture(grain, sheet * 3.7 + vec2(0.012,-0.022)*clock + oil.rg*0.013);
		float knots = smoothstep(0.26,0.84,cells.r * 0.6 + cells.g * 0.4);
		paint = led * 0.16;
		glow = mix(led,vec3(1.0,0.96,0.84),knots) * (0.76 + 1.8*knots + rim) * drive;
	} else if (finish == 11) {
		paint = vec3(0.0);
		glow = led * pow(rim, 1.65) * drive * (1.7 + stored*(1.0+sin(clock*4.8)));
		rough = 1.0;
	} else if (finish == 12) {
		float seam = abs(oil.r + 0.27 * pits.g - 0.65);
		float bloom = max(flare, (1.0-charge)*(1.0-charge));
		float frost = 1.0 - smoothstep(0.008, 0.082 + 0.19*bloom, seam);
		paint *= 0.14 + 0.38 * oil.b + 0.25 * frost;
		glow = mix(led,vec3(0.68,0.95,1.0),frost) * (0.18 + rim + 0.44 * oil.g) * drive;
		rough = 0.18 + 0.25 * frost;
	} else if (finish >= 8 && finish <= 10) {
		float flow = 0.5 + 0.5 * cos(rest.z * 82.0 + rest.x * 19.0 + clock * 8.1);
		float pulse = 0.94 + 0.06 * sin(clock*4.3 + rest.y*64.0);
		vec3 hot = mix(led, vec3(1.0), 0.12 + 0.35 * flare);
		glow = led * pulse * (0.76 + 0.35 * flow);
		if (finish == 9) {
			glow = mix(led,hot,pow(flow,4.0)) * (0.9 + 1.15 * flow);
		} else if (finish == 10) {
			glow = hot * (2.1 + 0.7 * sin(clock * 59.0));
		}
		glow *= drive;
		paint = led * 0.13;
		rough = 0.24;
	} else {
		// Skewed abrasions, exposed metal and heat-stained edges in part space.
		vec2 brush = vec2(rest.z + 0.38*rest.x, rest.y - 0.18*rest.x + 0.065*rest.z);
		vec4 scoring = texture(grain, brush * vec2(0.47,10.4) + oil.gr * 0.002);
		float gouge = smoothstep(0.65,0.84,scoring.r * 0.72 + oil.b * 0.28);
		float chip = smoothstep(0.68,0.86,oil.g*0.43 + pits.b*0.31 + scoring.a*0.26);
		float wear = max(gouge,chip);
		metal = (finish == 4 || finish == 5) ? 0.79 : 0.12;
		if (finish == 3 || finish == 7) {
			metal = 0.0;
			rough = 0.78;
			wear *= 0.24;
		}
		paint *= (0.73 + 0.22 * oil.a + 0.15 * pits.g) * (1.0 - 0.26 * gouge);
		paint = mix(paint,vec3(0.12,0.14,0.16),wear * 0.82);
		metal = mix(metal,0.86,wear);
		rough += 0.15 * pits.r - 0.28 * metal;
		NORMAL = normalize(NORMAL + (pits.rgb-0.5) * (0.045 + 0.12 * wear));
		// Helmet fill, a cool edge and reflected flux keep unlit rooms readable.
		vec3 key = normalize(vec3(-0.54,0.78,0.38));
		float lift = max(dot(NORMAL,key),0.0);
		float glint = pow(max(dot(reflect(-VIEW,NORMAL),key),0.0), 14.0 + 37.0*metal);
		vec3 sky = vec3(0.79,0.89,1.0);
		glow = paint * (vec3(0.085) + sky * (0.32 * lift + 0.12 * rim));
		glow += sky * (0.035 + 0.21 * metal) * (rim + glint);
		glow += led * (0.015 + 0.1 * charge + 0.37 * flare) * (sqrt(paint) + 0.6 * rim);
		if (finish == 24) {
			glow += paint * 0.34;
		} else if (finish == 27) {
			metal = 0.73;
			rough = 0.24 + 0.13*wear;
			glow += sky * (0.035 + 0.21*rim + 0.3*glint) + paint*0.17;
		} else if (finish == 6) {
			glow += paint * 0.24;
		}
	}
	ALBEDO = paint;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = finish == 11 ? 0.0 : 0.42;
	EMISSION = glow;
}
