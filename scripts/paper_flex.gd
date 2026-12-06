class_name PaperFlex
extends Node

const SHADER := preload("res://materials/paper_flex.gdshader")
const SUBDIVISION_STEPS := 8

var bend := Vector2.ZERO
var _phase := 0.0
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	var paper := get_parent() as Node3D
	for mesh: MeshInstance3D in paper.find_children("*", "MeshInstance3D", true, false):
		var surface := mesh.get_active_material(0) as StandardMaterial3D
		if mesh.mesh is ArrayMesh:
			mesh.mesh = _subdivide(mesh.mesh)
		_apply(mesh, surface.albedo_texture)


func flutter(movement: Vector2, delta: float) -> void:
	_phase += delta * 11.0
	var acceleration := movement / maxf(delta, 0.001)
	var desired := Vector2(
		sin(_phase) * 0.0040 + clampf(acceleration.y * 0.006, -0.005, 0.005),
		cos(_phase * 0.86) * 0.0025 - clampf(acceleration.x * 0.004, -0.004, 0.004)
	)
	set_bend(bend.lerp(desired, 1.0 - exp(-13.0 * delta)))


func set_bend(amount: Vector2) -> void:
	bend = amount
	for material in _materials:
		material.set_shader_parameter("bend", bend)


func add_ink(mark: Sprite3D) -> void:
	_apply(mark, mark.texture, true)


func _apply(surface: GeometryInstance3D, texture: Texture2D, ink := false) -> void:
	var paper := get_parent() as Node3D
	var local := paper.global_transform.affine_inverse() * surface.global_transform
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("paper_texture", texture)
	material.set_shader_parameter("paper_from_mesh", local)
	material.set_shader_parameter("mesh_from_paper", local.affine_inverse())
	material.set_shader_parameter("ink", ink)
	material.set_shader_parameter("bend", bend)
	surface.material_override = material
	_materials.append(material)


func _subdivide(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vertices.size()))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for index in range(0, indices.size(), 3):
		var a := indices[index]
		var b := indices[index + 1]
		var c := indices[index + 2]
		for row in SUBDIVISION_STEPS:
			for col in SUBDIVISION_STEPS - row:
				_add_vertex(surface, vertices, uv, a, b, c, row, col)
				_add_vertex(surface, vertices, uv, a, b, c, row + 1, col)
				_add_vertex(surface, vertices, uv, a, b, c, row, col + 1)
				if row + col + 1 < SUBDIVISION_STEPS:
					_add_vertex(surface, vertices, uv, a, b, c, row + 1, col)
					_add_vertex(surface, vertices, uv, a, b, c, row + 1, col + 1)
					_add_vertex(surface, vertices, uv, a, b, c, row, col + 1)
	surface.generate_normals()
	return surface.commit()


func _add_vertex(surface: SurfaceTool, vertices: PackedVector3Array,
		uv: PackedVector2Array, a: int, b: int, c: int, row: int, col: int) -> void:
	var u := float(row) / SUBDIVISION_STEPS
	var v := float(col) / SUBDIVISION_STEPS
	var w := 1.0 - u - v
	surface.set_uv(uv[a] * w + uv[b] * u + uv[c] * v)
	surface.add_vertex(vertices[a] * w + vertices[b] * u + vertices[c] * v)
