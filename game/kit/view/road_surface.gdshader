shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Opaque road layers: the dark border strip, the crowned surface, junction pads and pits.
// Vertex colour carries the tone (crown, edge, border); COLOR.a is 1 on trodden dirt, which
// gets mottling and pebbles, and 0 on flat-coloured parts.
uniform vec3 pebble_light : source_color = vec3(0.93, 0.84, 0.66);
uniform vec3 pebble_dark : source_color = vec3(0.50, 0.38, 0.25);
uniform float cloud_strength = 0.14;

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
	vec3 color = COLOR.rgb;
	float dirt = COLOR.a;
	float mottle = noise21(p * 1.15 + 7.0) * 0.6 + noise21(p * 3.4) * 0.4;
	color *= 1.0 + (mottle - 0.5) * 0.16 * dirt;

	vec2 pebble_uv = p * 3.1;
	vec2 cell = floor(pebble_uv);
	vec2 jitter = vec2(hash21(cell + 5.1), hash21(cell + 8.3)) - 0.5;
	float dist = length(fract(pebble_uv) - 0.5 - jitter * 0.6);
	float pick = hash21(cell);
	float pebble = (1.0 - smoothstep(0.09, 0.13, dist)) * dirt;
	color = mix(color, pebble_light, pebble * step(0.80, pick) * 0.55);
	color = mix(color, pebble_dark, pebble * step(pick, 0.14) * 0.40);

	float cloud = noise21(p * 0.085 + vec2(TIME * 0.045, TIME * 0.018));
	color *= 1.0 - smoothstep(0.55, 0.80, cloud) * cloud_strength;

	ALBEDO = color;
	ROUGHNESS = 1.0;
}
