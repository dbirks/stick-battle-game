shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, blend_mix;

uniform float is_enemy = 0.0;

varying vec4 tint;
varying float v_flash;
varying float v_part;
varying vec2 v_uv;

vec3 rot_x(vec3 p, vec3 pivot, float angle) {
	vec3 q = p - pivot;
	float c = cos(angle);
	float s = sin(angle);
	return pivot + vec3(q.x, c * q.y - s * q.z, s * q.y + c * q.z);
}

vec3 rot_y(vec3 p, vec3 pivot, float angle) {
	vec3 q = p - pivot;
	float c = cos(angle);
	float s = sin(angle);
	return pivot + vec3(c * q.x + s * q.z, q.y, -s * q.x + c * q.z);
}

vec3 shoulder_pivot(float part, float enemy) {
	if (part < 1.5) {
		return mix(vec3(-0.24, 1.38, 0.0), vec3(-0.25, 1.30, -0.14), enemy);
	}
	return mix(vec3(0.24, 1.38, 0.0), vec3(0.25, 1.30, -0.14), enemy);
}

vec3 hip_pivot(float part, float enemy) {
	float x = part < 3.5 ? -1.0 : 1.0;
	return mix(vec3(x * 0.13, 0.78, 0.0), vec3(x * 0.14, 0.78, 0.0), enemy);
}

void vertex() {
	float part = floor(UV.x * 8.0 + 0.5);
	float enemy = step(0.5, is_enemy);
	float clash = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float t = TIME * 8.0 * (1.0 - 0.25 * clash) + INSTANCE_CUSTOM.x * TAU;
	float swing = sin(t) * 0.42;
	if (part >= 2.5 && part < 4.5) {
		float angle = part < 3.5 ? swing : -swing;
		VERTEX = rot_x(VERTEX, hip_pivot(part, enemy), angle);
	} else if (part >= 0.5 && part < 2.5) {
		float side = part < 1.5 ? -1.0 : 1.0;
		VERTEX = rot_x(VERTEX, shoulder_pivot(part, enemy), side * swing * 0.35);
	}
	if (part < 2.5 || (part > 4.5 && part < 7.5)) {
		vec3 pivot = vec3(0.0, 0.78, 0.0);
		VERTEX = rot_x(VERTEX, pivot, -0.12 - clash * 0.22);
		VERTEX = rot_y(VERTEX, pivot, sin(t) * 0.08);
	}
	// Death effects may use the armored enemy mesh; keep tier culling safe.
	if (part > 6.5 && part < 7.5 && enemy > 0.5) {
		float threshold = UV.y < 0.34 ? 0.3 : (UV.y < 0.67 ? 0.6 : 0.9);
		if (INSTANCE_CUSTOM.w < threshold) {
			VERTEX = vec3(0.0, 1.35, 0.0);
		}
	}
	VERTEX.z += clamp(INSTANCE_CUSTOM.z, 0.0, 1.0) * 0.10;
	tint = COLOR;
	v_flash = clamp(INSTANCE_CUSTOM.z, 0.0, 1.0);
	v_part = part;
	v_uv = UV;
}

void fragment() {
	float part = floor(v_part + 0.5);
	float enemy = step(0.5, is_enemy);
	vec3 base = tint.rgb;
	if (part > 5.5 && part < 6.5) {
		base = vec3(0.133, 0.161, 0.212);
	} else if (part > 4.5 && part < 5.5) {
		base = mix(vec3(0.878, 0.969, 1.0), vec3(1.0, 0.812, 0.251), enemy);
	} else if (part > 6.5 && part < 7.5) {
		base = v_uv.y > 0.67 ? vec3(0.961, 0.722, 0.180) : vec3(0.208, 0.137, 0.161);
	}
	float ndl = dot(normalize(NORMAL), normalize(vec3(0.42, 0.82, 0.39)));
	float cel = smoothstep(0.08, 0.28, ndl);
	vec3 color = mix(base * vec3(0.55, 0.60, 0.78), base * 1.12, cel);
	float fresnel = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 2.5) * 0.42;
	vec3 rim_color = mix(vec3(0.490, 0.827, 0.988), vec3(0.984, 0.573, 0.235), enemy);
	color += rim_color * fresnel;
	color = mix(color, vec3(1.0), clamp(v_flash, 0.0, 1.0));
	ALBEDO = color;
	EMISSION = rim_color * fresnel * 0.25 * (1.0 - clamp(v_flash, 0.0, 1.0));
	ROUGHNESS = 0.82;
	ALPHA = tint.a;
}
