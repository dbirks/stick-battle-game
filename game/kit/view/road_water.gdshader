shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// A stream ribbon. UV.x runs bank to bank, UV.y downstream in metres. COLOR.a is 0 on the
// bank strip (plain colour) and 1 on water, which gets a shallow edge, a foam line and
// ripples that travel with the flow.
uniform vec3 deep : source_color = vec3(0.24, 0.56, 0.82);
uniform vec3 shallow : source_color = vec3(0.44, 0.75, 0.90);
uniform vec3 foam : source_color = vec3(0.93, 0.98, 1.0);
uniform float flow_speed = 0.55;
uniform float night = 0.0;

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

void fragment() {
	float bank = abs(UV.x - 0.5) * 2.0;
	vec2 flow = vec2(UV.x * 3.0, UV.y * 0.9 - TIME * flow_speed);
	float ripple = noise21(flow * vec2(2.0, 1.3)) * 0.6 + noise21(flow * vec2(5.0, 2.2) + 9.0) * 0.4;
	vec3 water = mix(deep, shallow, smoothstep(0.45, 0.95, bank));
	water = mix(water, shallow * 1.12, smoothstep(0.62, 0.70, ripple) * 0.55);
	float lap = 0.90 + 0.04 * sin(TIME * 1.7 + UV.y * 2.1);
	water = mix(water, foam, smoothstep(lap - 0.05, lap, bank) * 0.85);
	// Glints stay lit after dark so the stream still reads as water under the moon.
	float glint = smoothstep(0.80, 0.86, ripple) * (1.0 - smoothstep(0.7, 0.9, bank));
	ALBEDO = mix(COLOR.rgb, water, COLOR.a);
	EMISSION = foam * glint * COLOR.a * (0.10 + night * 0.35);
	ROUGHNESS = 1.0;
}
