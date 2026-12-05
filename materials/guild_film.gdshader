shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec4 panel_bounds[4];
uniform vec4 frame_bounds;
uniform float panel_pixel_size : hint_range(1.0, 5.0, 1.0) = 3.0;
uniform float edge_grain : hint_range(0.0, 1.0) = 0.45;

bool inside(vec2 point, vec4 bounds) {
	return all(greaterThanEqual(point, bounds.xy)) && all(lessThan(point, bounds.zw));
}

float grain_at(vec2 point) {
	return fract(sin(dot(mod(point, 251.0), vec2(12.9898, 78.233))) * 43758.5453);
}

float ordered_dither(vec2 point) {
	vec2 cell = mod(floor(point * 0.5), 2.0);
	return (mod(2.0 * cell.x + 3.0 * cell.y, 4.0) + 0.5) * 0.25 - 0.5;
}

vec3 grade_panel(vec3 source, vec2 point, vec4 bounds, vec2 screen_pixel_size) {
	vec2 local = point - bounds.xy;
	vec2 sample_at = bounds.xy + (floor(local / panel_pixel_size) + 0.5) * panel_pixel_size;
	sample_at = min(sample_at, bounds.zw - 0.5);
	vec3 pixel_sample = texture(scene_texture, sample_at * screen_pixel_size).rgb;
	// Preserve the fine strokes in the panel lettering.
	float contrast = abs(dot(source - pixel_sample, vec3(0.2126, 0.7152, 0.0722)));
	float pixel_mix = mix(0.77, 0.22, smoothstep(0.10, 0.45, contrast));
	vec3 image = mix(source, pixel_sample, pixel_mix);
	image *= vec3(1.00, 0.95, 0.87);

	vec2 distances = min(local, bounds.zw - point);
	float edge_distance = min(distances.x, distances.y);
	float grain = grain_at(floor(point * 0.5));
	float fringe = 1.0 - smoothstep(0.0, 6.0 + 3.0 * grain, edge_distance);
	float flick = step(0.89, grain_at(floor(local / vec2(3.0, 1.0)) + 19.0));
	image *= 1.0 - fringe * (0.46 + 0.40 * grain) * edge_grain;
	image += fringe * flick * edge_grain * vec3(0.28, 0.20, 0.11);
	return image;
}

void fragment() {
	vec2 point = SCREEN_UV / SCREEN_PIXEL_SIZE;
	float dither = ordered_dither(point);
	vec3 result;

	if (!inside(point, frame_bounds)) {
		float grain = grain_at(floor(point * 0.5)) - 0.5;
		result = vec3(0.038, 0.032, 0.029) + dither * 0.012 + grain * 0.012;
	} else {
		vec3 source = texture(scene_texture, SCREEN_UV).rgb;
		result = source;
		for (int i = 0; i < 4; i++) {
			if (inside(point, panel_bounds[i])) {
				result = grade_panel(source, point, panel_bounds[i], SCREEN_PIXEL_SIZE);
				break;
			}
		}
	}

	COLOR = vec4(result, 1.0);
}
