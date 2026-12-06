shader_type spatial;
render_mode specular_disabled;

uniform sampler2D room_image : source_color, filter_linear, repeat_disable;
uniform vec4 crop = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 tint : source_color = vec3(1.0);
uniform float ambient : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	vec3 painted = texture(room_image, crop.xy + UV * crop.zw).rgb * tint;
	ALBEDO = painted * (1.0 - ambient);
	EMISSION = painted * ambient;
	ROUGHNESS = 1.0;
}
