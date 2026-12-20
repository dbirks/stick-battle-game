shader_type spatial;
render_mode cull_disabled;

// Worn dirt with isotropic mottling and grit. There are deliberately no lane,
// edge, or repeating band marks: the road reads as a road, not a fretboard.
uniform vec4 dirt_color : source_color = vec4(0.42, 0.32, 0.22, 1.0);
uniform vec4 dirt_light : source_color = vec4(0.58, 0.47, 0.33, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.30, 0.25, 0.19, 1.0);
uniform float road_length = 220.0;
uniform float scroll = 0.0;

varying vec2 road_uv;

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
		f.y
	);
}

void vertex() {
	road_uv = UV;
}

void fragment() {
	// UV.y is measured in metres here, so scroll uses the same units as the
	// scenery: one tick is GATE_SPEED / 1000 m toward the camera.
	vec2 p = vec2(road_uv.x * 12.0, road_uv.y * road_length + scroll);
	float broad = noise21(p * 0.35);
	float grain = noise21(p * 3.0);
	float grit = hash21(floor(p * 16.0));
	vec3 color = mix(dirt_color.rgb, dirt_light.rgb, broad * 0.32);
	color = mix(color, dirt_dark.rgb, grain * 0.10);
	color = mix(color, dirt_light.rgb, step(0.965, grit) * 0.10);
	ALBEDO = color;
	ROUGHNESS = 0.96;
}
