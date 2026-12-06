@tool
extends EditorScenePostImport

const SUBDIVISION_STEPS := 8


func _post_import(scene: Node) -> Object:
	# All instances of the imported scene share the indexed mesh. Flex state
	# and textures are assigned by PaperFlex to each instance at runtime.
	var meshes: Dictionary[ArrayMesh, ArrayMesh] = {}
	for instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var source := instance.mesh as ArrayMesh
		if not meshes.has(source):
			meshes[source] = _subdivide(source)
		instance.mesh = meshes[source]
	return scene

func _subdivide(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null \
		else PackedInt32Array(range(vertices.size()))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(0, indices.size(), 3):
		var a := indices[index]
		var b := indices[index + 1]
		var c := indices[index + 2]
		# Sub-triangles share the original face normal, including its hard edge.
		var normal := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a]).normalized()
		surface.set_normal(normal)
		for row in SUBDIVISION_STEPS:
			for col in SUBDIVISION_STEPS - row:
				_add_vertex(surface, vertices, uv, a, b, c, row, col)
				_add_vertex(surface, vertices, uv, a, b, c, row + 1, col)
				_add_vertex(surface, vertices, uv, a, b, c, row, col + 1)
				if row + col + 1 < SUBDIVISION_STEPS:
					_add_vertex(surface, vertices, uv, a, b, c, row + 1, col)
					_add_vertex(surface, vertices, uv, a, b, c, row + 1, col + 1)
					_add_vertex(surface, vertices, uv, a, b, c, row, col + 1)
	surface.index()
	surface.set_material(mesh.surface_get_material(0))
	var subdivided := surface.commit()
	subdivided.resource_name = mesh.resource_name
	return subdivided


func _add_vertex(surface: SurfaceTool, vertices: PackedVector3Array,
		uv: PackedVector2Array, a: int, b: int, c: int, row: int, col: int) -> void:
	var u := float(row) / SUBDIVISION_STEPS
	var v := float(col) / SUBDIVISION_STEPS
	var w := 1.0 - u - v
	surface.set_uv(uv[a] * w + uv[b] * u + uv[c] * v)
	surface.add_vertex(vertices[a] * w + vertices[b] * u + vertices[c] * v)
