shader_type spatial;
render_mode cull_disabled;

// Worn dirt with a sunlit crown, soft wheel ruts and isolated grit. There are
// deliberately no lane lines or repeating horizontal fretboard bands.
uniform vec4 dirt_color : source_color = vec4(0.42, 0.32, 0.22, 1.0);
uniform vec4 dirt_light : source_color = vec4(0.58, 0.47, 0.33, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.30, 0.25, 0.19, 1.0);
uniform float road_length = 220.0;
uniform float scroll = 0.0;
// ADR-0022 route themes: the road mixes toward theme_color by theme_amount.
// ArenaView passes at most 0.25 (THEME_ROAD_MIX_MAX) so the road always
// stays a dirt road; the theme lives in sky, fog, horizon and grass.
uniform vec3 theme_color = vec3(0.0);
uniform float theme_amount = 0.0;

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
	float along = road_uv.y * road_length + scroll;
	vec2 p = vec2(road_uv.x * 12.0, along);
	float broad = noise21(p * 0.35);
	float grain = noise21(p * 3.0);
	float fine_grain = noise21(p * 9.0);
	vec3 color = mix(dirt_color.rgb, dirt_light.rgb, broad * 0.34);
	color = mix(color, dirt_dark.rgb, grain * 0.11);

	// A broad, warm crown keeps the center sunlit without painting a stripe.
	float crown = 1.0 - smoothstep(0.0, 0.48, abs(road_uv.x - 0.5));
	color = mix(color, dirt_light.rgb, crown * (0.10 + broad * 0.08));

	// The ruts wander with the dirt grain and have soft, wide falloff.
	float wobble = (noise21(vec2(along * 0.16, road_uv.x * 5.0)) - 0.5) * 0.055;
	float left_rut_distance = (road_uv.x - 0.28 - wobble) / 0.045;
	float right_rut_distance = (road_uv.x - 0.72 + wobble * 0.8) / 0.045;
	float left_rut = exp(-left_rut_distance * left_rut_distance);
	float right_rut = exp(-right_rut_distance * right_rut_distance);
	color = mix(color, dirt_dark.rgb, max(left_rut, right_rut) * 0.18);

	// Contact darkening is confined to the two curb edges.
	float left_edge = 1.0 - smoothstep(0.0, 0.09, road_uv.x);
	float right_edge = 1.0 - smoothstep(0.0, 0.09, 1.0 - road_uv.x);
	color *= 1.0 - max(left_edge, right_edge) * 0.30;

	// Two scales of grit plus sparse pebbles make the forward scroll readable.
	float grit = hash21(floor(p * 22.0));
	color = mix(color, dirt_light.rgb, smoothstep(0.94, 0.995, grit) * 0.16);
	color = mix(color, dirt_dark.rgb, fine_grain * 0.045);
	vec2 pebble_uv = vec2(road_uv.x * 24.0, along * 2.2);
	vec2 cell = floor(pebble_uv);
	vec2 local = fract(pebble_uv) - 0.5;
	float pebble_shape = 1.0 - smoothstep(0.08, 0.22, length(local));
	float pebble = pebble_shape * step(0.78, hash21(cell));
	color = mix(color, dirt_light.rgb, pebble * 0.24);
	color = mix(color, dirt_dark.rgb, (1.0 - pebble_shape) * step(0.92, hash21(cell + 17.0)) * 0.08);

	// Capped tint: at most a quarter of the way toward the theme colour, so
	// the dirt grain, ruts and edge darkening stay clearly visible.
	color = mix(color, theme_color, clamp(theme_amount, 0.0, 1.0));

	ALBEDO = color;
	ROUGHNESS = 0.96;
}
