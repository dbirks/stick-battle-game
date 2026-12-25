shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Flat-shaded vertex-colour props: scenery MultiMeshes, markers and bridge details.
// UV.x is the wind weight (0 trunk, 1 canopy tip or flag); UV.y marks parts that glow
// (lanterns, embers), which brighten as `night` rises.
uniform float sway = 0.05;
uniform float night = 0.0;

varying float glow;

void vertex() {
	// Per-instance phase from the instance origin, so neighbours do not sway in step.
	float phase = TIME * 1.6 + MODEL_MATRIX[3].x * 0.9 + MODEL_MATRIX[3].z * 0.7;
	VERTEX.x += sin(phase) * UV.x * sway;
	VERTEX.z += cos(phase * 0.73) * UV.x * sway * 0.6;
	glow = UV.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	float flicker = 0.85 + 0.15 * sin(TIME * 9.0 + glow * 20.0);
	EMISSION = COLOR.rgb * glow * (0.35 + night * 1.6) * flicker;
}
