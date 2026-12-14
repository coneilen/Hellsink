shader_type canvas_item;
render_mode unshaded, blend_mul;

// Multiply over the 3D scene before drawing UI. No back-buffer copy.
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float edge = smoothstep(0.21, 1.94, dot(p,p));
    vec2 pixel = floor(FRAGCOORD.xy) + floor(TIME * 24.0) * vec2(13.0, 41.0);
    float grain = fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.005837))));
    vec3 vignette = mix(vec3(1.0), vec3(0.57,0.52,0.51), edge);
    COLOR = vec4(vignette * (1.0 - grain * 0.057), 1.0);
}
