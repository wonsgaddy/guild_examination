shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 outline_color : source_color = vec4(0.15, 0.083, 0.076, 0.87);
uniform float outline_width : hint_range(1.0, 6.0, 1.0) = 2.0;
uniform float depth_threshold : hint_range(0.0005, 0.02, 0.0005) = 0.0015;

void vertex() {
	// The Compatibility renderer uses OpenGL clip space and reverse Z.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float view_depth(vec2 uv, mat4 inverse_projection) {
	float clip_depth = texture(scene_depth, uv).r * 2.0 - 1.0;
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, clip_depth, 1.0);
	return -view.z / view.w;
}

float outside_edge(float center, float before, float after, float threshold) {
	// A straight depth gradient is a sloped surface, not a silhouette.
	float nearest_step = center - min(before, after);
	float contrast = (center - before) + (center - after);
	return step(threshold, nearest_step) * step(threshold, contrast);
}

void fragment() {
	// Sample each viewport pixel independently, so moving edges do not pop by an entire grid cell.
	vec2 stride = vec2(outline_width) / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	vec2 dx = vec2(stride.x, 0.0);
	vec2 dy = vec2(0.0, stride.y);
	float center = view_depth(uv, INV_PROJECTION_MATRIX);
	float threshold = depth_threshold * max(center, 1.0);
	float horizontal = outside_edge(center, view_depth(uv - dx, INV_PROJECTION_MATRIX),
		view_depth(uv + dx, INV_PROJECTION_MATRIX), threshold);
	float vertical = outside_edge(center, view_depth(uv - dy, INV_PROJECTION_MATRIX),
		view_depth(uv + dy, INV_PROJECTION_MATRIX), threshold);

	ALBEDO = outline_color.rgb;
	ALPHA = max(horizontal, vertical) * outline_color.a;
}
