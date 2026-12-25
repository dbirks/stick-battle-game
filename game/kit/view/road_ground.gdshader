shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The diorama's ground: three flat tones in soft patches, faint low-poly facets, drifts of
// flower flecks, a dark rim outside the map and slow cloud shadows. Everything is a function
// of world position, so the roads, pads and scenery sit on one continuous surface.
uniform vec3 tone_a : source_color = vec3(0.44, 0.69, 0.31);
uniform vec3 tone_b : source_color = vec3(0.53, 0.76, 0.35);
uniform vec3 tone_c : source_color = vec3(0.36, 0.60, 0.28);
uniform vec3 fleck_a : source_color = vec3(1.0, 0.96, 0.85);
uniform vec3 fleck_b : source_color = vec3(1.0, 0.83, 0.37);
uniform vec3 rim_color : source_color = vec3(0.18, 0.36, 0.23);
// min x, min z, max x, max z of the playable map in world metres.
uniform vec4 map_rect = vec4(-7.0, -30.0, 7.0, 0.0);
uniform float rim_width = 7.0;
uniform float fleck_density = 0.5;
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
	float broad = noise21(p * 0.21 + 3.1);
	float mid = noise21(p * 0.63 + 11.0);
	float patch = broad * 0.68 + mid * 0.32;
	vec3 color = tone_a;
	color = mix(color, tone_b, smoothstep(0.53, 0.58, patch));
	color = mix(color, tone_c, 1.0 - smoothstep(0.37, 0.42, patch));

	// A skewed triangle grid gives each facet its own shade: the low-poly look without geometry.
	vec2 g = p * 0.75;
	g.x += g.y * 0.5;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float facet = hash21(cell + step(f.x, f.y) * 17.3);
	color *= 0.955 + facet * 0.09;

	// Short blade strokes, sparse enough to read as texture and not as noise.
	vec2 blade_uv = p * vec2(5.5, 2.6);
	vec2 blade_cell = floor(blade_uv);
	vec2 blade_local = fract(blade_uv) - 0.5;
	float blade = (1.0 - smoothstep(0.10, 0.16, abs(blade_local.x))) * (1.0 - smoothstep(0.30, 0.42, abs(blade_local.y)));
	color = mix(color, tone_b * 1.10, blade * step(0.84, hash21(blade_cell)) * 0.45);

	// Flecks gather in drifts so there are flowery corners and plain lawns.
	vec2 fleck_uv = p * 2.4;
	vec2 fleck_cell = floor(fleck_uv);
	vec2 jitter = vec2(hash21(fleck_cell + 3.7), hash21(fleck_cell + 9.1)) - 0.5;
	float fleck_dist = length(fract(fleck_uv) - 0.5 - jitter * 0.55);
	float drift = smoothstep(0.50, 0.72, noise21(p * 0.33 + 40.0));
	float fleck = (1.0 - smoothstep(0.10, 0.15, fleck_dist)) * step(1.0 - fleck_density * drift, hash21(fleck_cell));
	color = mix(color, mix(fleck_a, fleck_b, step(0.5, hash21(fleck_cell + 1.3))), fleck);

	vec2 away = max(map_rect.xy - p, p - map_rect.zw);
	float outside = max(away.x, away.y) + (mid - 0.5) * 2.5;
	color = mix(color, rim_color, smoothstep(0.0, rim_width, outside) * 0.88);

	float cloud = noise21(p * 0.085 + vec2(TIME * 0.045, TIME * 0.018));
	color *= 1.0 - smoothstep(0.55, 0.80, cloud) * cloud_strength;

	ALBEDO = color;
	ROUGHNESS = 1.0;
}
