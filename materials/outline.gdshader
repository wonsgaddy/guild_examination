shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 outline_color : source_color = vec4(0.15, 0.083, 0.076, 0.87);
uniform float outline_width : hint_range(1.0, 8.0, 0.5) = 4.5;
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
	return smoothstep(threshold * 0.65, threshold * 1.3, min(nearest_step, contrast));
}

float axis_edge(vec2 uv, vec2 offset, float center, float threshold, mat4 inverse_projection) {
	float before = view_depth(uv - offset, inverse_projection);
	float after = view_depth(uv + offset, inverse_projection);
	return outside_edge(center, before, after, threshold);
}

float radial_edge(vec2 uv, vec2 radius, float center, float threshold, mat4 inverse_projection) {
	vec2 diagonal = radius * 0.7071068;
	float x = axis_edge(uv, vec2(radius.x, 0.0), center, threshold, inverse_projection);
	float y = axis_edge(uv, vec2(0.0, radius.y), center, threshold, inverse_projection);
	float rising = axis_edge(uv, diagonal, center, threshold, inverse_projection);
	float falling = axis_edge(uv, vec2(diagonal.x, -diagonal.y), center, threshold, inverse_projection);
	return max(max(x, y), max(rising, falling));
}

void fragment() {
	vec2 texel = 1.0 / VIEWPORT_SIZE;
	float center = view_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float threshold = depth_threshold * max(center, 1.0);

	// Rounded sampling in two rings gives a solid stroke with a translucent edge.
	float core = radial_edge(SCREEN_UV, texel * (outline_width - 0.65), center, threshold, INV_PROJECTION_MATRIX);
	float coverage = core;
	if (core < 0.999) {
		float fringe = radial_edge(SCREEN_UV, texel * (outline_width + 0.65), center, threshold, INV_PROJECTION_MATRIX);
		coverage = max(core, mix(core, fringe, 0.42));
	}

	ALBEDO = outline_color.rgb;
	ALPHA = coverage * outline_color.a;
}
