shader_type spatial;
// Ground rings. A burst ring grows from r0 to r1 and fades on the GPU; a held ring
// (seconds <= 0) stays at r1 with a faint fill until the caller moves or releases it.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float fx_time = 0.0;

varying vec3 v_col;
varying float v_inner;
varying float v_fade;
varying float v_fill;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	// custom: x start time, y seconds, z r0, w r1. COLOR.a: band width in metres.
	float seconds = INSTANCE_CUSTOM.y;
	float age = fx_time - INSTANCE_CUSTOM.x;
	bool held = seconds <= 0.0;
	float p = held ? 0.0 : clamp(age / seconds, 0.0, 1.0);
	float alive = held ? step(0.0001, INSTANCE_CUSTOM.w) : step(0.0, age) * step(age, seconds);
	float eased = 1.0 - (1.0 - p) * (1.0 - p);
	float radius = held ? INSTANCE_CUSTOM.w : mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, eased);
	float width = COLOR.a * (held ? 1.0 : 1.0 - 0.5 * p);
	float outer = radius + width * 0.5;
	v_inner = clamp((radius - width * 0.5) / max(outer, 0.0001), 0.0, 1.0);
	v_fade = held ? 0.85 + 0.15 * sin(fx_time * 9.0) : 1.0 - p * p;
	v_fill = held ? 0.13 : 0.0;
	v_col = to_linear(COLOR.rgb);
	VERTEX.xz *= 2.0 * outer * alive;
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float aa = fwidth(d) * 1.2;
	float band = smoothstep(v_inner - aa, v_inner + aa, d) * (1.0 - smoothstep(1.0 - aa, 1.0, d));
	// Ink rims on both sides of the coloured band.
	float rim = (1.0 - v_inner) * 0.22;
	float core = smoothstep(v_inner + rim - aa, v_inner + rim + aa, d)
			* (1.0 - smoothstep(1.0 - rim - aa, 1.0 - rim + aa, d));
	vec3 ink = vec3(0.005, 0.007, 0.016);
	ALBEDO = mix(ink, v_col, core);
	float inside = 1.0 - smoothstep(v_inner - aa, v_inner + aa, d);
	ALPHA = max(band, inside * v_fill) * v_fade;
}
