shader_type spatial;
// A tracer is written once when it is fired; the streak then runs from `from` to `to`
// on the GPU from its start time, so 96 live tracers cost no per-frame CPU.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float fx_time = 0.0;

varying vec3 v_col;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	// custom: x start time, y seconds, z streak length as a fraction of the path.
	float age = fx_time - INSTANCE_CUSTOM.x;
	float p = clamp(age / max(INSTANCE_CUSTOM.y, 0.001), 0.0, 1.0);
	float alive = step(0.0, age) * step(age, INSTANCE_CUSTOM.y);
	float tail = INSTANCE_CUSTOM.z;
	float head = p * (1.0 + tail);
	float z = mix(max(head - tail, 0.0), min(head, 1.0), VERTEX.z);
	VERTEX = vec3(VERTEX.xy * alive, z);
	v_col = COLOR.rgb;
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	// White core, team colour, ink edge: the same three bands as the figures' outline
	// language, so a bolt reads on grass and on dirt.
	vec3 col = mix(vec3(1.0, 1.0, 0.94), v_col, smoothstep(0.22, 0.42, across));
	col = mix(col, vec3(0.063, 0.082, 0.133), smoothstep(0.62, 0.78, across));
	ALBEDO = to_linear(col);
	ALPHA = (1.0 - smoothstep(0.86, 1.0, across)) * mix(0.25, 1.0, smoothstep(0.0, 0.5, UV.y));
}
