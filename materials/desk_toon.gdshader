shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

uniform sampler2D wood_atlas : source_color, filter_nearest_mipmap;
uniform vec3 key_position = vec3(-1.45, 3.5, -1.8);
uniform int tone_bands : hint_range(2, 6) = 4;
uniform float dither_strength : hint_range(0.0, 1.0, 0.01) = 0.54;
uniform int dither_pixel_size : hint_range(1, 4) = 2;
uniform float shadow_gain : hint_range(0.0, 1.0, 0.01) = 0.58;
uniform float highlight_gain : hint_range(1.0, 1.5, 0.01) = 1.13;

varying vec3 world_position;
varying vec3 world_normal;

float lamp_pool(vec3 position) {
	vec2 offset = (position.xz - vec2(-0.58, 0.19)) * vec2(0.78, 1.55);
	return 1.0 - smoothstep(0.25, 2.25, length(offset));
}

float bayer_2x2(vec2 cell) {
	return mod(2.0 * cell.x + 3.0 * cell.y, 4.0);
}

float bayer_4x4(vec2 pixel) {
	vec2 cell = mod(floor(pixel / float(dither_pixel_size)), 4.0);
	float low_bits = bayer_2x2(mod(cell, 2.0));
	float high_bits = bayer_2x2(floor(cell / 2.0));
	return (4.0 * low_bits + high_bits + 0.5) / 16.0;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 key_direction = normalize(key_position - world_position);
	float diffuse = max(dot(normalize(world_normal), key_direction), 0.0);
	float lighting = smoothstep(0.10, 0.96, diffuse);

	float intervals = float(tone_bands - 1);
	float level = lighting * intervals;
	float threshold = mix(0.5, bayer_4x4(FRAGCOORD.xy), dither_strength);
	float band = (floor(level) + step(threshold, fract(level))) / intervals;
	float gain = mix(shadow_gain, highlight_gain, band);

	ALBEDO = texture(wood_atlas, UV).rgb * gain;
	float pool = lamp_pool(world_position);
	float ambient = mix(0.17, 0.43, pool);
	EMISSION = ALBEDO * ambient;
}


void light() {
	float threshold = bayer_4x4(FRAGCOORD.xy);
	float visibility = step(threshold, ATTENUATION);
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	float pool = lamp_pool(world_position);
	float strength = mix(0.04, 0.33, pool);
	DIFFUSE_LIGHT += LIGHT_COLOR * (strength * facing * visibility / PI);
}
