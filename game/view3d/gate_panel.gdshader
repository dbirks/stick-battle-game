shader_type spatial;
render_mode cull_disabled, unshaded, blend_mix, depth_draw_never;

uniform vec4 panel_color : source_color = vec4(0.13, 0.77, 0.37, 0.65);
uniform float alpha = 0.62;
uniform float direction = 1.0;
uniform float hit_pulse = 0.0;
uniform float is_mul = 0.0;
uniform float golden = 0.0;
uniform float shattered = 0.0;

void fragment() {
	vec2 uv = clamp(UV, vec2(0.0), vec2(1.0));
	// Positive direction carries energy upward; negative direction reverses
	// the flow into downward hazard stripes. The same phase drives scanlines.
	float flow = TIME * direction * 1.4;
	float repeated = fract((uv.y - flow) * 4.0);
	float chevron_x = abs(fract(uv.x * 3.0) - 0.5);
	float chevron_distance = abs(repeated - (0.18 + chevron_x * 0.64));
	float chevron = 1.0 - smoothstep(0.025, 0.085, chevron_distance);
	float hazard_distance = abs(fract((uv.x + uv.y - flow) * 3.0) - 0.5);
	float hazard = 1.0 - smoothstep(0.035, 0.12, hazard_distance);
	float hazard_mix = 1.0 - step(0.0, direction);
	float energy = mix(chevron, hazard, hazard_mix);
	float scanline = 0.5 + 0.5 * sin((uv.y - flow) * 180.0);

	// UV-space frame: thin sides/bottom and a slightly heavier top rail.
	float side_edge = min(uv.x, 1.0 - uv.x);
	float border_x = 1.0 - smoothstep(0.04, 0.065, side_edge);
	float border_bottom = 1.0 - smoothstep(0.04, 0.065, uv.y);
	float border_top = 1.0 - smoothstep(0.08, 0.11, 1.0 - uv.y);
	float border = max(border_x, max(border_bottom, border_top));

	// Keep the centre calm behind the crisp white operator glyph. Extra colour
	// and energy live near the vertical edges, like a soft Fresnel rim.
	float edge_gradient = smoothstep(0.18, 0.5, abs(uv.y - 0.5));
	float centre_calm = 1.0 - 0.28 * (1.0 - edge_gradient);
	vec3 color = panel_color.rgb * (0.72 + 0.28 * edge_gradient);
	color += panel_color.rgb * energy * (0.30 + 0.12 * scanline) * centre_calm;
	color += panel_color.rgb * scanline * 0.035;

	// Multiply gates get a separate cyan/gold shimmer without whitening the
	// centre label. Add gates retain their green energy and hazards stay red.
	float shimmer = 0.5 + 0.5 * sin((uv.x * 2.0 - uv.y) * 24.0 - flow * 3.0);
	vec3 mul_color = mix(vec3(0.10, 0.80, 1.0), vec3(1.0, 0.72, 0.18), shimmer);
	color += mul_color * is_mul * (0.08 + energy * 0.16) * centre_calm;

	// Golden gates have a brushed-metal sheen while they are still claimable.
	float gold_band = 0.5 + 0.5 * sin((uv.x * 2.0 + uv.y) * 18.0);
	vec3 gold_color = mix(vec3(0.72, 0.38, 0.06), vec3(1.0, 0.86, 0.35), gold_band);
	color = mix(color, gold_color + border * 0.18, golden);

	// An enemy-claimed golden gate becomes a dark, cracked plate. The large
	// cross label is supplied by GateView; these UV cracks remain readable at
	// a distance and do not depend on a texture asset.
	float crack_a = abs(fract((uv.x * 1.7 + uv.y * 0.8) * 3.0) - 0.5);
	float crack_b = abs(fract((uv.x * 0.6 - uv.y * 1.4) * 4.0) - 0.5);
	float cracks = max(1.0 - smoothstep(0.025, 0.075, crack_a),
			1.0 - smoothstep(0.025, 0.075, crack_b));
	vec3 shattered_color = mix(vec3(0.20, 0.21, 0.25), vec3(0.42, 0.43, 0.47), energy);
	color = mix(color, shattered_color, shattered);
	color = mix(color, vec3(0.055, 0.06, 0.075), cracks * shattered * 0.85);

	// hit_pulse runs from one to zero. Its radius grows as the flash fades,
	// producing both a radial shockwave and a horizontal crossing ripple.
	float radius = length((uv - vec2(0.5)) * vec2(1.0, 0.72));
	float ripple_radius = (1.0 - hit_pulse) * 0.85;
	float radial_ring = 1.0 - smoothstep(0.015, 0.055, abs(radius - ripple_radius));
	float horizontal_y = 0.5 + (1.0 - hit_pulse) * 0.48;
	float horizontal_ring = 1.0 - smoothstep(0.012, 0.045, abs(uv.y - horizontal_y));
	float ripple = max(radial_ring, horizontal_ring * 0.65) * hit_pulse;
	float flash = hit_pulse * hit_pulse;
	color = mix(color, vec3(1.0), clamp(flash * 0.42 + ripple * 0.65 + border * 0.25, 0.0, 1.0));
	color += vec3(1.0) * border * (0.30 + 0.20 * scanline);

	float opacity = clamp(alpha * panel_color.a, 0.0, 1.0);
	float detail_alpha = energy * 0.10 + border * 0.16 + ripple * 0.25 + flash * 0.20;
	ALBEDO = color;
	ALPHA = clamp(opacity * (0.82 + detail_alpha), 0.0, 1.0);
}
