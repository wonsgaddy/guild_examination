shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int debug_view : hint_enum("Solid quad", "Raw depth") = 1;
uniform float depth_gain : hint_range(1.0, 128.0, 1.0) = 16.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	if (debug_view == 0) {
		ALBEDO = vec3(1.0, 0.0, 0.7);
	} else {
		float raw_depth = texture(scene_depth, SCREEN_UV).r;
		ALBEDO = vec3(clamp(raw_depth * depth_gain, 0.0, 1.0));
	}
	ALPHA = 1.0;
}
