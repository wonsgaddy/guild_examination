shader_type spatial;
render_mode specular_disabled;

uniform sampler2D paper_texture : source_color, filter_nearest;
uniform mat4 paper_from_mesh;
uniform mat4 mesh_from_paper;
uniform vec2 bend;
uniform bool ink = false;

void vertex() {
	vec3 point = (paper_from_mesh * vec4(VERTEX, 1.0)).xyz;
	float span = point.z / 0.20;
	float side = point.x / 0.147;
	point.y += bend.x * (span * span + 0.22 * side * side) + bend.y * side * span;
	VERTEX = (mesh_from_paper * vec4(point, 1.0)).xyz;

	// Apply the same small surface slope to the imported normal and the printed face.
	vec3 normal = mat3(paper_from_mesh) * NORMAL;
	float dx = (0.44 * bend.x * side + bend.y * span) / 0.147;
	float dz = (2.0 * bend.x * span + bend.y * side) / 0.20;
	normal -= vec3(dx, 0.0, dz) * normal.y;
	NORMAL = normalize(mat3(mesh_from_paper) * normal);
}

void fragment() {
	vec4 texel = texture(paper_texture, UV);
	if (ink && texel.a < 0.30) {
		discard;
	}
	ALBEDO = texel.rgb;
	ROUGHNESS = 1.0;
}
