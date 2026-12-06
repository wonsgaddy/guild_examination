shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 outline_color : source_color = vec4(0.15, 0.083, 0.076, 0.87);
uniform float outline_width : hint_range(1.0, 8.0, 0.5) = 4.5;
uniform float depth_threshold : hint_range(0.0005, 0.02, 0.0005) = 0.0015;

varying flat vec4 depth_projection;

void vertex() {
	// In Compatibility clip space, both projection types reconstruct z/w
	// from the depth coordinate alone.
	depth_projection = vec4(INV_PROJECTION_MATRIX[2].zw, INV_PROJECTION_MATRIX[3].zw);
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float view_depth(float raw_depth) {
	float clip_depth = raw_depth * 2.0 - 1.0;
	vec2 view = depth_projection.xy * clip_depth + depth_projection.zw;
	return -view.x / view.y;
}

float axis_edge(vec2 uv, vec2 offset, float raw_center, float center, float threshold) {
	float raw_before = texture(scene_depth, uv - offset).r;
	float raw_after = texture(scene_depth, uv + offset).r;

	// Reverse Z increases towards the camera. With no nearer neighbor this
	// pair cannot add an outside stroke, including a flat depth buffer.
	if (max(raw_before, raw_after) <= raw_center) {
		return 0.0;
	}
	float before = view_depth(raw_before);
	float after = view_depth(raw_after);
	float nearest_step = center - min(before, after);
	float contrast = (center - before) + (center - after);
	return smoothstep(threshold * 0.65, threshold * 1.3, min(nearest_step, contrast));
}

float radial_edge(vec2 uv, vec2 radius, float raw_center, float center, float threshold) {
	vec2 diagonal = radius * 0.7071068;
	float coverage = axis_edge(uv, vec2(radius.x, 0.0), raw_center, center, threshold);
	if (coverage == 1.0) {
		return coverage;
	}
	coverage = max(coverage, axis_edge(uv, vec2(0.0, radius.y), raw_center, center, threshold));
	if (coverage == 1.0) {
		return coverage;
	}
	coverage = max(coverage, axis_edge(uv, diagonal, raw_center, center, threshold));
	if (coverage == 1.0) {
		return coverage;
	}
	return max(coverage, axis_edge(uv, vec2(diagonal.x, -diagonal.y), raw_center, center, threshold));
}

void fragment() {
	vec2 texel = 1.0 / VIEWPORT_SIZE;
	float raw_center = texture(scene_depth, SCREEN_UV).r;
	float center = view_depth(raw_center);
	float threshold = depth_threshold * max(center, 1.0);

	float core = radial_edge(SCREEN_UV, texel * (outline_width - 0.65), raw_center, center, threshold);
	float coverage = core;
	if (core < 0.999) {
		float fringe = radial_edge(SCREEN_UV, texel * (outline_width + 0.65), raw_center, center, threshold);
		coverage = max(core, mix(core, fringe, 0.42));
	}

	ALBEDO = outline_color.rgb;
	ALPHA = coverage * outline_color.a;
}
