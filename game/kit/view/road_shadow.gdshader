shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Blob shadows: one unit quad per caster, stretched away from the sun here so a change of
// time of day costs two uniforms. INSTANCE_CUSTOM.x is the caster's radius, .y its height.
uniform vec2 shadow_dir = vec2(0.6, -0.5);
uniform float shadow_stretch = 0.6;
uniform vec4 shadow_color : source_color = vec4(0.06, 0.09, 0.16, 0.32);

varying vec2 local_uv;

void vertex() {
	float radius = INSTANCE_CUSTOM.x;
	float reach = INSTANCE_CUSTOM.y * shadow_stretch;
	vec2 dir = normalize(shadow_dir);
	vec2 across = vec2(-dir.y, dir.x);
	vec2 corner = VERTEX.xz * 2.0;
	vec2 offset = dir * (corner.x * (radius + reach * 0.5) + reach * 0.5) + across * corner.y * radius;
	VERTEX = vec3(offset.x, 0.0, offset.y);
	local_uv = corner;
}

void fragment() {
	ALBEDO = shadow_color.rgb;
	ALPHA = shadow_color.a * (1.0 - smoothstep(0.45, 1.0, length(local_uv)));
}
