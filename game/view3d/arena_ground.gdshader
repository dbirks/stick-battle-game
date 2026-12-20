shader_type spatial;
render_mode cull_disabled;

// Procedural track paint. UV.y runs along the 120 m track; scroll is advanced
// by ArenaView.refresh() so the paint moves without changing simulation state.
uniform vec4 track_color : source_color = vec4(0.25, 0.48, 0.32, 1.0);
uniform vec4 lane_color : source_color = vec4(0.86, 0.96, 0.62, 1.0);
uniform vec4 edge_color : source_color = vec4(0.98, 0.72, 0.25, 1.0);
uniform float scroll = 0.0;

void fragment() {
	float lane = step(0.94, fract(UV.x * 5.0));
	float left_edge = 1.0 - step(0.025, UV.x);
	float right_edge = step(0.975, UV.x);
	float bands = step(0.86, fract(UV.y * 30.0 + scroll));
	vec3 color = mix(track_color.rgb, lane_color.rgb, lane * 0.72);
	color = mix(color, lane_color.rgb, bands * 0.20);
	color = mix(color, edge_color.rgb, max(left_edge, right_edge));
	ALBEDO = color;
	ROUGHNESS = 0.9;
}
