shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_disabled;

// The worn verge beside a road. Vertex alpha falls from the road edge outward and is broken
// up by noise, so the grass eats into the dirt unevenly; lit, so it dims with the evening.
varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float ragged = noise21(p * 2.3) * 0.7 + noise21(p * 6.1) * 0.3;
	ALBEDO = COLOR.rgb * (0.94 + noise21(p * 1.4) * 0.12);
	ALPHA = smoothstep(ragged * 0.55, ragged * 0.55 + 0.42, COLOR.a) * 0.92;
	ROUGHNESS = 1.0;
}
