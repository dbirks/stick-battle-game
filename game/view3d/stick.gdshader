shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform float squad_lean = 0.0;
uniform float is_enemy = 0.0;
uniform float frenzy_glow = 0.0;
uniform float surge = 0.0;
uniform int ally_cols = 1;
uniform int lean_cursor = 0;
uniform float lean_history[32];

varying vec4 tint;
varying float v_flash;
varying float v_part;
varying vec2 v_uv;
varying float v_pop;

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

vec3 rot_z(vec3 p, vec3 pivot, float angle) {
	vec3 q = p - pivot;
	float c = cos(angle);
	float s = sin(angle);
	return pivot + vec3(c * q.x - s * q.y, s * q.x + c * q.y, q.z);
}

vec3 shoulder_pivot(float part, float enemy) {
	if (part < 1.5) {
		return mix(vec3(-0.24, 1.38, 0.0), vec3(-0.25, 1.30, -0.14), enemy);
	}
	return mix(vec3(0.24, 1.38, 0.0), vec3(0.25, 1.30, -0.14), enemy);
}

vec3 elbow_pivot(float part, float enemy) {
	if (part < 1.5) {
		return mix(vec3(-0.28, 1.15, -0.20), vec3(-0.43, 1.10, -0.36), enemy);
	}
	return mix(vec3(0.32, 1.15, -0.18), vec3(0.43, 1.10, -0.36), enemy);
}

vec3 hip_pivot(float part, float enemy) {
	float x = part < 3.5 ? -1.0 : 1.0;
	return mix(vec3(x * 0.13, 0.78, 0.0), vec3(x * 0.14, 0.78, 0.0), enemy);
}

vec3 knee_pivot(float part, float enemy) {
	float x = part < 3.5 ? -1.0 : 1.0;
	return mix(vec3(x * 0.18, 0.42, -0.04), vec3(x * 0.22, 0.40, -0.06), enemy);
}

float arm_upper(float part, float t, float enemy, float attack) {
	float side = part < 1.5 ? -1.0 : 1.0;
	float swing = sin(t) * 0.78;
	float melee = max(attack, 0.0);
	if (enemy > 0.5) {
		return side * swing * 0.24 - melee * 0.95;
	}
	return side * swing * 0.08 + melee * 0.35;
}

float arm_lower(float t, float enemy, float attack) {
	if (enemy > 0.5) {
		float melee = max(attack, 0.0);
		return -0.18 + melee * 0.75 + sin(t * 1.7) * 0.08 * (1.0 - melee);
	}
	return sin(t) * 0.05;
}

void vertex() {
	float part = floor(UV.x * 8.0 + 0.5);
	float uv_y = UV.y;
	float enemy = step(0.5, is_enemy);
	float tier = INSTANCE_CUSTOM.w;
	float attack = INSTANCE_CUSTOM.y;
	float flash = clamp(INSTANCE_CUSTOM.z, 0.0, 1.0);
	float stride = mix(1.0, 0.58, enemy * tier);
	float phase = fract(INSTANCE_CUSTOM.x);
	float rate = 0.88 + floor(INSTANCE_CUSTOM.x) * (0.24 / 7.0);
	float t = TIME * 10.5 * stride * rate + phase * TAU;
	float swing = sin(t) * 0.78;

	// Each lower segment rotates about its own joint before the upper segment
	// rotates about the shoulder/hip, preserving the bent-elbow/knee chain.
	if (part >= 2.5 && part < 4.5) {
		float hip_angle = part < 3.5 ? swing : -swing;
		if (uv_y > 0.45) {
			float knee_bend = min(hip_angle, 0.0) * 1.25;
			VERTEX = rot_x(VERTEX, knee_pivot(part, enemy), knee_bend);
		}
		VERTEX = rot_x(VERTEX, hip_pivot(part, enemy), hip_angle);
	} else if ((part >= 0.5 && part < 2.5) || (part >= 5.5 && part < 6.5)) {
		float upper_angle = arm_upper(part == 6.0 ? 2.0 : part, t, enemy, attack);
		float lower_angle = arm_lower(t, enemy, attack);
		if (part < 2.5 && uv_y > 0.45) {
			VERTEX = rot_x(VERTEX, elbow_pivot(part, enemy), lower_angle);
		} else if (part > 5.5) {
			VERTEX = rot_x(VERTEX, elbow_pivot(2.0, enemy), lower_angle);
		}
		VERTEX = rot_x(VERTEX, shoulder_pivot(part == 6.0 ? 2.0 : part, enemy), upper_angle);
	}

	float recoil = max(-attack, 0.0);
	if (enemy < 0.5 && recoil > 0.0) {
		if ((part >= 0.5 && part < 2.5) || (part >= 5.5 && part < 6.5)) {
			VERTEX.z += recoil * 0.18;
		}
		if (part >= 5.5 && part < 6.5) {
			vec3 grip = vec3(0.10, 1.20, -0.44) + vec3(0.0, 0.0, recoil * 0.18);
			VERTEX = rot_x(VERTEX, grip, recoil * 0.28);
		}
	}

	// Pitch and twist the complete upper body as one connected assembly.
	if (part < 2.5 || (part > 4.5 && part < 7.5)) {
		float melee = max(attack, 0.0);
		float torso_pitch = -mix(0.16, 0.24, enemy) - melee * mix(0.08, 0.12, enemy);
		vec3 torso_pivot = vec3(0.0, 0.78, 0.0);
		VERTEX = rot_x(VERTEX, torso_pivot, torso_pitch);
		VERTEX = rot_y(VERTEX, torso_pivot, sin(t) * 0.12);
	}

	// UV.y ranges identify pauldrons, brow/horns, and crown respectively.
	if (part > 6.5 && part < 7.5 && enemy > 0.5) {
		float threshold = uv_y < 0.34 ? 0.3 : (uv_y < 0.67 ? 0.6 : 0.9);
		if (tier < threshold) {
			VERTEX = vec3(0.0, 1.35, 0.0);
		}
	}
	VERTEX.z += flash * 0.14;

	float pop = 0.0;
	if (enemy < 0.5 && INSTANCE_CUSTOM.w > 0.001) {
		float p = clamp(INSTANCE_CUSTOM.w, 0.0, 1.0);
		float wave = sin(p * PI);
		float scale_y = 1.0 + wave * 0.42;
		float scale_xz = 1.0 / sqrt(max(scale_y, 0.5));
		VERTEX.x *= scale_xz;
		VERTEX.z *= scale_xz;
		VERTEX.y *= scale_y;
		VERTEX.y += wave * 0.38;
		pop = wave;
	}
	VERTEX.y += abs(sin(t)) * mix(0.08, 0.11, enemy);
	VERTEX.y += abs(sin(t)) * 0.045;
	if (enemy < 0.5) {
		float row = floor(float(INSTANCE_ID) / float(ally_cols));
		int delay = min(int(row) * 2, 31);
		int history_index = (lean_cursor - 1 - delay + 32) % 32;
		float row_lean = clamp(lean_history[history_index], -0.18, 0.18);
		VERTEX = rot_z(VERTEX, vec3(0.0), row_lean);
		VERTEX = rot_x(VERTEX, vec3(0.0), squad_lean * 0.12);
	}
	// The static per-id yaw is in the instance basis; this adds its slow drift.
	VERTEX = rot_y(VERTEX, vec3(0.0), 0.06 * sin(TIME * 0.8 + phase * TAU));
	// Breakthrough is a whole-army forward lean, complementary to the CPU
	// surge translation and driven by the same 0.4 s view envelope.
	if (enemy < 0.5 && surge > 0.001) {
		VERTEX = rot_x(VERTEX, vec3(0.0), -surge * 0.22);
	}
	tint = COLOR;
	v_flash = flash;
	v_part = part;
	v_uv = UV;
	v_pop = pop;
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
	vec3 shadow = base * vec3(0.55, 0.60, 0.78);
	vec3 lit = base * 1.12;
	vec3 color = mix(shadow, lit, cel);
	float fresnel = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 2.5) * 0.42;
	vec3 rim_color = mix(vec3(0.490, 0.827, 0.988), vec3(0.984, 0.573, 0.235), enemy);
	color += rim_color * fresnel;
	color = mix(color, vec3(0.490, 0.827, 0.988), v_pop * 0.25);
	if (part == 7.0) {
		// A tighter warm edge keeps horns and helmet plates distinct at range.
		float armor_rim = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 5.0);
		color += vec3(0.96, 0.72, 0.18) * armor_rim * 0.28;
	}
	color = mix(color, vec3(1.0), clamp(v_flash, 0.0, 1.0) * 0.45);
	vec3 emission = rim_color * fresnel * 0.25;
	if (enemy < 0.5 && frenzy_glow > 0.001) {
		// FRENZY (ADR-0021): allies glow bright gold-yellow (#ffbe0b), pulsing at ~4 Hz.
		// Gold keeps allies unmistakable against the red enemies in melee; emission stays
		// modest because strong emission on the warm FRENZY sky blew the army out to white.
		float frenzy_pulse = 0.7 + 0.3 * sin(TIME * 25.1327);
		color = mix(color, vec3(1.0, 0.745, 0.043), frenzy_glow * 0.85);
		emission += vec3(1.0, 0.72, 0.1) * frenzy_glow * frenzy_pulse * 0.18;
	}
	if (part > 4.5 && part < 5.5) {
		emission += base * mix(0.18, 0.42, enemy);
	}
	if (part == 7.0 && v_uv.y > 0.67) {
		emission += vec3(0.96, 0.72, 0.18) * 0.45;
	}
	ALBEDO = color;
	EMISSION = emission * (1.0 - clamp(v_flash, 0.0, 1.0));
	ROUGHNESS = 0.82;
}
