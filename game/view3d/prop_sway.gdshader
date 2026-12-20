shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Opaque vertex-color foliage/flag shader. MultiMesh instance origins are read
// from MODEL_MATRIX so every prop gets its own phase without extra uniforms.
uniform float flutter : hint_range(0.0, 1.0) = 0.0;
varying vec3 prop_color;

void vertex() {
	prop_color = COLOR.rgb;
	float height = max(0.0, VERTEX.y - 0.8);
	float phase = TIME * 2.1 + NODE_POSITION_WORLD.z * 0.15 + MODEL_MATRIX[3].z * 0.15;
	VERTEX.x += sin(phase) * height * 0.09;
	if (flutter > 0.0) {
		float flutter_phase = TIME * 5.4 + MODEL_MATRIX[3].x * 1.7 + VERTEX.y * 4.0 + UV.x * 3.0;
		VERTEX.z += sin(flutter_phase) * height * 0.045 * flutter;
		VERTEX.x += sin(phase) * height * 0.025 * flutter;
	}
}

void fragment() {
	ALBEDO = prop_color;
	ROUGHNESS = 0.9;
}
