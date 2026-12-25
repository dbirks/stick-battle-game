shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Forecast routes: one quad per straight run, dashes drawn here. INSTANCE_CUSTOM.x is the
// distance already covered at the start of the run and .y its length, so the dash rhythm and
// the march carry across corners. Each dash is a capsule with an ink outline.
uniform float quad_width = 0.44;
uniform float period = 0.80;
uniform float dash_length = 0.46;
uniform float radius = 0.095;
uniform float outline = 0.055;
uniform float march_speed = 1.1;
uniform vec3 ink : source_color = vec3(0.063, 0.082, 0.133);

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	float metres = custom.x + UV.y * custom.y - TIME * march_speed;
	float u = (UV.x - 0.5) * quad_width;
	float v = mod(metres, period) - period * 0.5;
	float body = max(abs(v) - (dash_length * 0.5 - radius), 0.0);
	float dist = length(vec2(u, body)) - radius;
	float aa = 0.012;
	float fill = 1.0 - smoothstep(-aa, aa, dist);
	float edge = 1.0 - smoothstep(outline - aa, outline + aa, dist);
	ALBEDO = mix(ink, COLOR.rgb, fill);
	ALPHA = edge * COLOR.a;
}
