shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// UV.x encodes the part: 0 torso/head, 0.2 left arm, 0.4 right arm, 0.6 left leg, 0.8 right leg.
// INSTANCE_CUSTOM.x = animation phase, .y = state (0 run, 1 attack), .z = hit flash.
varying vec3 tint;
varying float flash;
vec3 rot_x(vec3 p, vec3 pivot, float a) {
	vec3 q = p - pivot;
	float c = cos(a), s = sin(a);
	return pivot + vec3(q.x, c * q.y - s * q.z, s * q.y + c * q.z);
}
void vertex() {
	float part = floor(UV.x * 5.0 + 0.5);
	float t = TIME * 9.0 + INSTANCE_CUSTOM.x * 6.2831;
	float swing = sin(t) * 0.8;
	float atk = INSTANCE_CUSTOM.y;
	if (part == 1.0) VERTEX = rot_x(VERTEX, vec3(0.0, 1.35, 0.0), mix(swing, -1.6 + 0.6 * sin(t * 2.0), atk));
	else if (part == 2.0) VERTEX = rot_x(VERTEX, vec3(0.0, 1.35, 0.0), mix(-swing, -1.3, atk));
	else if (part == 3.0) VERTEX = rot_x(VERTEX, vec3(0.0, 0.8, 0.0), -swing);
	else if (part == 4.0) VERTEX = rot_x(VERTEX, vec3(0.0, 0.8, 0.0), swing);
	VERTEX.y += abs(sin(t)) * 0.06;
	tint = COLOR.rgb;
	flash = INSTANCE_CUSTOM.z;
}
void fragment() {
	ALBEDO = mix(tint, vec3(1.0), flash);
	ROUGHNESS = 0.8;
}
