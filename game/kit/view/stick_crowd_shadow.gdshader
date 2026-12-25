shader_type spatial;
// Blob shadows fed by the same instance buffer as the figures (StickCrowd uploads one
// array to both MultiMeshes), so grounding 1200 figures costs no extra CPU writes.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float anim_time = 0.0;
uniform float strength = 0.36;
// Metres above the figure's ground so the blob clears road ribbons.
uniform float lift = 0.035;

varying float v_alpha;

void vertex() {
	int bits = int(INSTANCE_CUSTOM.x + 0.5);
	int action = bits & 7;
	int kind = (bits >> 4) & 7;
	float radius = kind == 1 ? 0.50 : 0.37;
	float alpha = 1.0;
	vec3 v = VERTEX;
	if (action == 7) {
		float p = clamp((anim_time - INSTANCE_CUSTOM.y) / max(INSTANCE_CUSTOM.w, 0.01), 0.0, 1.0);
		alpha = 1.0 - p;
		radius *= 1.0 - 0.4 * p;
		v.z += 1.0 * p;
	}
	v.xz = VERTEX.xz * radius * 2.0 + vec2(0.0, v.z - VERTEX.z);
	v.y = lift / max(length(MODEL_MATRIX[1].xyz), 0.0001);
	VERTEX = v;
	v_alpha = alpha;
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.012, 0.016, 0.03);
	ALPHA = strength * v_alpha * (1.0 - smoothstep(0.45, 1.0, d));
}
