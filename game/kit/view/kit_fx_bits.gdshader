shader_type spatial;
// Sparks and dust puffs: small opaque toy chunks thrown on a ballistic path computed
// from their start time. Opaque on purpose (no sorting, no overdraw blending on web).
render_mode unshaded, cull_back;

uniform float fx_time = 0.0;
uniform float gravity = -9.0;
uniform float drag = 0.0;
uniform float size_start = 1.0;
uniform float size_end = 0.3;
uniform float shrink_from = 0.6;

varying vec3 v_col;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	// custom: xyz velocity in metres per second, w start time. COLOR.a: seconds.
	float seconds = COLOR.a;
	float age = fx_time - INSTANCE_CUSTOM.w;
	float p = clamp(age / max(seconds, 0.001), 0.0, 1.0);
	float alive = step(0.0, age) * step(age, seconds);
	float travel = drag > 0.0 ? (1.0 - exp(-drag * age)) / drag : age;
	vec3 offset = INSTANCE_CUSTOM.xyz * travel + vec3(0.0, 0.5 * gravity * age * age, 0.0);
	float size = mix(size_start, size_end, p) * (1.0 - smoothstep(shrink_from, 1.0, p)) * alive;
	float unit = max(length(MODEL_MATRIX[0].xyz), 0.0001);
	// Chunks never sink through the ground they were thrown from.
	offset.y = max(offset.y, -MODEL_MATRIX[3].y + 0.02);
	v_col = to_linear(COLOR.rgb * mix(0.70, 1.08, NORMAL.y * 0.5 + 0.5));
	VERTEX = VERTEX * size + offset / unit;
}

void fragment() {
	ALBEDO = v_col;
}
