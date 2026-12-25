shader_type spatial;
// Unshaded on purpose: team colours must look the same in every mode's lighting, and a
// per-vertex two-tone is all a 30 px figure can show. The fragment stage is one varying.
render_mode unshaded, cull_back;

uniform float anim_time = 0.0;
// Stride cycles per second added to the per-figure phase. Set 0 to drive phase by distance.
uniform float cycle_rate = 1.9;
// Outline thickness in pixels on a 960 px tall viewport; it scales with the viewport.
uniform float outline_px = 1.6;
// Floor on the outline in metres per metre of figure, for close-up cameras.
uniform float outline_min = 0.012;
// sRGB values, like every colour in this shader; converted once at the end of vertex().
uniform vec3 outline_color = vec3(0.063, 0.082, 0.133);
uniform vec3 light_dir = vec3(0.36, 0.84, 0.41);
uniform vec3 shade_tint = vec3(0.56, 0.60, 0.84);

varying vec3 v_col;

const vec3 INK = vec3(0.063, 0.082, 0.133);
const vec3 PAPER = vec3(0.965, 0.945, 0.894);
const vec3 GOLD = vec3(1.0, 0.82, 0.40);
const vec3 STEEL = vec3(0.36, 0.40, 0.52);

// Joints; keep equal to StickCrowdMesh.
const float HIP_Y = 0.34;
const float HIP_X = 0.07;
const float SHOULDER_Y = 0.60;
const float SHOULDER_X = 0.155;

// Positive angles swing a hanging limb forward (-Z); PI points it straight up.
mat3 rot_x(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

mat3 rot_y(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
}

mat3 rot_z(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	int part = int(UV.x * 16.0);
	int paint = int(UV.y * 8.0);
	bool hull = UV2.x > 0.5;
	float along = UV2.y;
	int bits = int(INSTANCE_CUSTOM.x + 0.5);
	int action = bits & 7;
	float moving = float((bits >> 3) & 1);
	int kind = (bits >> 4) & 7;
	float flash = clamp(INSTANCE_CUSTOM.z, 0.0, 1.0);
	bool pop = action == 7;

	vec3 v = VERTEX;
	vec3 n = NORMAL;
	bool hidden = false;

	float cycle = anim_time * cycle_rate + INSTANCE_CUSTOM.y;
	float pop_p = 0.0;
	if (pop) {
		// A pop stores its start time and length instead of a phase, so it animates
		// with no buffer writes after the frame it was spawned.
		pop_p = clamp((anim_time - INSTANCE_CUSTOM.y) / max(INSTANCE_CUSTOM.w, 0.01), 0.0, 1.0);
		cycle = pop_p * 2.5;
		moving = 0.0;
		hidden = pop_p >= 1.0;
	}
	float t = TAU * cycle;
	float s = sin(t);
	float c = cos(t);

	float leg_l = s * 0.78 * moving;
	float leg_r = -leg_l;
	float arm_l = -s * 0.62 * moving;
	float arm_r = -arm_l;
	float splay = 0.0;
	float lean = 0.12 * moving;
	float twist = 0.12 * s * moving;
	// Idle figures breathe so a standing post never looks frozen.
	float upper_lift = (1.0 - moving) * 0.012 * sin(anim_time * 2.6 + INSTANCE_CUSTOM.y * TAU);
	float lift = 0.035 * abs(c) * moving;

	if (action == 1 || action == 5) {
		// Shoot: both arms forward, a sharp kick three times per cycle.
		float kick = max(0.0, sin(t * 3.0));
		kick *= kick * kick;
		arm_r = 1.52 + 0.16 * kick;
		arm_l = 1.28 + 0.06 * kick;
		lean += 0.05 - 0.07 * kick;
		if (action == 5) {
			// Brace: a kneeling firing stance; the drop keeps the split feet on the ground.
			leg_l = 0.80;
			leg_r = -0.62;
			lean += 0.12;
			lift = -0.075;
			twist = 0.0;
		}
	} else if (action == 2) {
		// Melee: an overhead chop twice per cycle with the body lunging into it.
		float sw = sin(t * 2.0);
		arm_r = 2.0 + 1.05 * sw;
		arm_l = 0.9 - 0.3 * sw;
		lean += 0.12 - 0.16 * sw;
		twist += 0.10 * sw;
	} else if (action == 3) {
		arm_l = 2.95 + 0.06 * s;
		arm_r = 2.95 - 0.06 * s;
		splay = 0.14;
	} else if (action == 4) {
		// Cheer: hop on the spot, arms pumping out of step.
		float hop = abs(sin(t));
		lift += 0.20 * hop;
		arm_l = 2.55 + 0.45 * sin(t * 2.0);
		arm_r = 2.55 - 0.45 * sin(t * 2.0 + 0.7);
		splay = 0.50;
		leg_l = 0.30 * hop;
		leg_r = -0.30 * hop;
		lean = -0.06;
	}
	if (kind == 3 && !pop) {
		// Carriers always hold their arms up; the legs still follow the pose.
		arm_l = 2.95 + 0.06 * s;
		arm_r = 2.95 - 0.06 * s;
		splay = 0.14;
	}
	if (kind == 2 && !pop) {
		// The left hand stays on the flag pole.
		arm_l = 0.10;
	}
	if (pop) {
		arm_l = 2.3 + 0.5 * s;
		arm_r = 2.7 - 0.5 * s;
		splay = 0.6;
		leg_l = 0.7;
		leg_r = -0.5;
		lean = 0.0;
		twist = 0.0;
		upper_lift = 0.0;
		lift = 0.0;
	}

	if (part == 6) {
		hidden = hidden || !(action == 1 || action == 2 || action == 5) || kind == 3;
	} else if (part == 8) {
		hidden = hidden || !(kind == 1 || kind == 3);
	} else if (part == 9) {
		hidden = hidden || kind != 1;
	} else if (part == 10 || part == 11) {
		hidden = hidden || kind != 2;
	}

	if (part == 4 || part == 5) {
		float side = part == 4 ? -1.0 : 1.0;
		vec3 pivot = vec3(side * HIP_X, HIP_Y, 0.0);
		mat3 r = rot_x(part == 4 ? leg_l : leg_r);
		v = pivot + r * (v - pivot);
		n = r * n;
	} else if (part <= 9) {
		if (part == 2 || part == 3 || part == 6) {
			float side = part == 2 ? -1.0 : 1.0;
			vec3 pivot = vec3(side * SHOULDER_X, SHOULDER_Y, 0.0);
			mat3 r = rot_z(-side * splay) * rot_x(part == 2 ? arm_l : arm_r);
			v = pivot + r * (v - pivot);
			n = r * n;
		}
		vec3 waist = vec3(0.0, HIP_Y, 0.0);
		mat3 r = rot_y(twist) * rot_x(-lean);
		v = waist + r * (v - waist);
		n = r * n;
		v.y += upper_lift;
	} else {
		// Flag: the pole rides the hips, tilts back on the march and the banner ripples.
		vec3 base = vec3(-0.235, 0.22, -0.02);
		mat3 r = rot_x(0.07 + 0.08 * moving + 0.02 * s);
		if (part == 11) {
			float wave = anim_time * 7.0 + INSTANCE_CUSTOM.y * TAU - along * 4.2;
			v.x += sin(wave) * 0.085 * along;
			v.y += cos(wave * 0.7) * 0.03 * along - 0.05 * along * (1.0 - moving);
		}
		v = base + r * (v - base);
		n = r * n;
	}
	v.y += lift;

	if (pop) {
		// Knocked back off its feet: tumble, arc up, then shrink away to nothing.
		vec3 centre = vec3(0.0, 0.45, 0.0);
		mat3 r = rot_x(pop_p * 6.0);
		v = centre + r * (v - centre);
		n = r * n;
		float size = pop_p < 0.6
				? 1.0 + 0.22 * sin(pop_p / 0.6 * PI)
				: 1.0 - smoothstep(0.6, 1.0, pop_p);
		v = centre + (v - centre) * size;
		v.y += 3.4 * pop_p * (1.0 - pop_p);
		v.z += 1.0 * pop_p;
		flash = max(flash, 1.0 - pop_p * 4.0);
	}
	if (kind == 1) {
		v *= vec3(1.32, 1.16, 1.32);
	}
	v *= 1.0 + 0.16 * flash * (pop ? 0.0 : 1.0);

	vec3 team = COLOR.rgb;
	vec3 base_col = team;
	if (paint == 1) {
		base_col = team * 0.80;
	} else if (paint == 2) {
		base_col = INK;
	} else if (paint == 3) {
		base_col = PAPER;
	} else if (paint == 4) {
		base_col = GOLD;
	} else if (paint == 5) {
		base_col = mix(team, vec3(1.0), 0.14);
	} else if (paint == 6) {
		base_col = STEEL;
	} else if (paint == 7) {
		base_col = kind == 3 ? GOLD : STEEL;
	}
	vec3 n_world = normalize(mat3(MODEL_MATRIX) * n);
	float lit = smoothstep(-0.20, 0.50, dot(n_world, normalize(light_dir)));
	vec3 col = base_col * mix(shade_tint, vec3(1.06), lit);
	col = mix(col, vec3(1.0), flash * 0.80);
	if (pop) {
		col = mix(col, PAPER, pop_p * 0.45);
	}

	if (hidden) {
		v = vec3(0.0, 0.4, 0.0);
	} else if (hull) {
		float figure_scale = length(MODEL_MATRIX[1].xyz);
		vec4 view_pos = MODELVIEW_MATRIX * vec4(v, 1.0);
		float p11 = abs(PROJECTION_MATRIX[1][1]);
		// Height of the viewport in view-space metres at this vertex's depth.
		float view_h = PROJECTION_MATRIX[3][3] == 0.0 ? -view_pos.z * 2.0 / p11 : 2.0 / p11;
		float width = max(view_h * outline_px / 960.0, outline_min * figure_scale);
		v += normalize(n) * (width / max(figure_scale, 0.0001));
		col = mix(outline_color, vec3(1.0), flash * 0.35);
	}
	VERTEX = v;
	NORMAL = n;
	v_col = to_linear(col);
}

void fragment() {
	ALBEDO = v_col;
}
