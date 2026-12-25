shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Edge overlays, one quad per edge laid over the road. COLOR is the instance colour with the
// amount in alpha. INSTANCE_CUSTOM: x = 0 for a highlight (a steady lit band with bright rims),
// 1 for a branch glow (chevrons flowing away from the chosen junction); y = length in metres;
// z = +1 when the flow runs toward UV.y = 1, -1 the other way.
// The quad is wider than the road so the glow can spill onto the verge.
uniform float road_fraction = 0.64;

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float len = max(custom.y, 0.01);
	float along = custom.z > 0.0 ? UV.y : 1.0 - UV.y;
	float metres = along * len;
	float inside = 1.0 - smoothstep(road_fraction - 0.04, road_fraction + 0.02, across);
	float rim = (1.0 - smoothstep(0.0, 0.07, abs(across - road_fraction))) ;
	float spill = (1.0 - smoothstep(road_fraction, 1.0, across)) * (1.0 - inside);
	// Both ends tuck under the junction pads instead of ending in a hard cut.
	float ends = smoothstep(0.0, 0.9, metres) * smoothstep(0.0, 0.9, len - metres);
	float pulse = 0.86 + 0.14 * sin(TIME * 4.2);

	float highlight = (inside * 0.30 + rim * 0.95 + spill * 0.35) * pulse;

	float chevron_phase = fract(metres * 0.85 - TIME * 1.5 + across * 0.42);
	float chevron = smoothstep(0.0, 0.08, chevron_phase) * (1.0 - smoothstep(0.30, 0.42, chevron_phase));
	float fade = mix(1.0, 0.30, smoothstep(0.0, 1.0, along));
	float branch = (inside * (0.22 + chevron * 0.62) + rim * 0.70 + spill * 0.30) * fade;

	float strength = mix(highlight, branch, step(0.5, custom.x)) * ends;
	// Rims and chevrons push toward white so the band reads on pale trails as well as dirt.
	ALBEDO = mix(COLOR.rgb, vec3(1.0), clamp(rim * 0.45 + chevron * step(0.5, custom.x) * 0.25, 0.0, 1.0));
	ALPHA = clamp(strength * COLOR.a, 0.0, 1.0);
}
