shader_type spatial;
uniform float resonance = 0.0;
varying vec2 local;

void vertex() { local = VERTEX.xy; }

float grit(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.11369,0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x+q.y)*q.z);
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v = b-a;
	return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.0,1.0));
}

void fragment() {
	vec2 p = local;
	float r = length(p);
	float a = atan(p.y,p.x);
	float grit1 = grit(floor(p * vec2(78.0,41.0)));
	float grit2 = grit(floor(p * 343.0));
	float stone = 0.23 + 0.37*grit1 + 0.4*grit2;
	float split = abs(abs(p.x) - 1.43 - 0.027*sin(8.0*p.y) - 0.021*grit1);
	vec2 q = vec2(abs(p.x),p.y)*22.0;
	float mark = min(segment(q,vec2(0,16),vec2(8,5)),segment(q,vec2(8,5),vec2(0,-7)));
	mark = min(mark,segment(q,vec2(5,-14),vec2(5,-5)));
	mark = min(mark,segment(q,vec2(5,-5),vec2(13,5)));
	mark = min(mark,segment(q,vec2(13,5),vec2(13,9)));
	mark = min(mark,segment(q,vec2(0,7),vec2(0,-16)));
	float fire = 1.0-smoothstep(0.3,0.59,mark + 0.11*grit2);
	float band = min(abs(r-0.851),abs(r-1.068));
	float cuts = abs(fract(a*11.45916 + 0.5)-0.5)*0.094;
	float runes = max(cuts, abs(r-0.962)-0.055*abs(cos(6.0*a)));
	fire += (1.0-smoothstep(0.004,0.010,min(band,runes))) * (0.43 + resonance);
	float edge = min(split,abs(abs(p.x) - 1.71));
	fire += (1.0-smoothstep(0.004,0.019,edge))*0.67;
	float gild = 1.0-smoothstep(0.65,1.15,mark);
	ALBEDO = mix(vec3(0.056,0.047,0.045),vec3(0.45,0.22,0.063),gild)*stone;
	METALLIC = 0.23 + 0.55*gild;
	ROUGHNESS = 0.22 + 0.51*stone;
	NORMAL = normalize(NORMAL + vec3(grit1-0.5,grit2-0.5,0)*0.25);
	EMISSION = vec3(1.0,0.12+0.24*resonance,0.014)*fire*(1.95 + 0.21*sin(TIME*2.3) + resonance*6.0)*stone;
}
