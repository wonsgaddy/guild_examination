class_name EvidenceProjection
extends RefCounted

# Screen-space depth is affine in reciprocal camera Z for perspective, and
# affine in camera Z for orthographic. The same triangles drive clicks and masks.
const DEPTH_EPSILON := 0.00002
const EDGE_EPSILON := 0.01

class View:
	var camera: Camera3D
	var viewport: Viewport
	var rect: Rect2
	var screen_from_view: Transform2D
	var camera_from_world: Transform3D
	var orthographic: bool
	var signature: Array

	func _init(container: Control, source: Camera3D, clip: Rect2) -> void:
		camera = source
		viewport = camera.get_viewport()
		rect = clip
		screen_from_view = container.get_global_transform_with_canvas().scaled_local(
			container.size / viewport.get_visible_rect().size)
		camera_from_world = camera.get_camera_transform().affine_inverse()
		orthographic = camera.projection == Camera3D.PROJECTION_ORTHOGONAL
		signature = [viewport, viewport.get_visible_rect(), camera_from_world, camera.size,
			camera.fov, screen_from_view, rect]

	func project(point: Vector3) -> Vector3:
		var xy := screen_from_view * camera.unproject_position(point)
		var depth := -(camera_from_world * point).z
		return Vector3(xy.x, xy.y, -depth if orthographic else 1.0 / maxf(0.001, depth))


class Triangle:
	var points: PackedVector2Array
	var bounds: Rect2
	var plane: Vector3

	func _init(a: Vector3, b: Vector3, c: Vector3) -> void:
		points = PackedVector2Array([Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y)])
		bounds = Rect2(points[0], Vector2.ZERO).expand(points[1]).expand(points[2])
		var ab := points[1] - points[0]
		var ac := points[2] - points[0]
		var determinant := ab.cross(ac)
		if absf(determinant) < 0.001:
			points.clear()
			return
		var gradient := Vector2((b.z - a.z) * ac.y - (c.z - a.z) * ab.y,
			ab.x * (c.z - a.z) - ac.x * (b.z - a.z)) / determinant
		plane = Vector3(gradient.x, gradient.y, a.z - gradient.dot(points[0]))


class Body:
	var item: DeskProp
	var view: View
	var flex: PaperFlex
	var bounds: Rect2
	var triangles: Array[Triangle] = []
	var projected := false
	var signature: Array


class Area:
	var id: StringName
	var face: DeskDocumentFace
	var definition: Dictionary
	var body: Body
	var triangles: Array[Triangle] = []
	var edges: Array[PackedVector2Array] = []
	var bounds: Rect2


class Patch:
	var vertices: PackedVector3Array
	var weights: PackedVector3Array
	var boundary: Array[Vector2i] = []


class VisibleArea:
	var area: Area
	var fill: Array[PackedVector2Array] = []
	var edges: Array[PackedVector2Array] = []
	var bounds: Rect2


var areas: Dictionary[StringName, Area] = {}
var _bodies: Array[Body] = []
var _mesh_arrays: Dictionary[Mesh, Array] = {}
var _desk: View
var _face_layouts: Dictionary[DeskDocumentFace, Dictionary] = {}
var _body_cache: Dictionary[DeskProp, Dictionary] = {}


func rebuild(props: Array[DeskProp], desk: View, inspection: View) -> void:
	areas.clear()
	_bodies.clear()
	_desk = desk
	for item in _body_cache.keys():
		if not is_instance_valid(item):
			_body_cache.erase(item)
	for item in _face_layouts.keys():
		if not is_instance_valid(item):
			_face_layouts.erase(item)
	for item in props:
		if not is_instance_valid(item) or not item.is_visible_in_tree():
			continue
		var view := desk if item.get_viewport() == desk.viewport else inspection
		if not view or item.get_viewport() != view.viewport:
			continue
		var flex := item.get_node_or_null("Flex") as PaperFlex
		var face := item.get_node_or_null("Face") as DeskDocumentFace
		var signature := [view.signature, item.global_transform, flex.bend if flex else Vector2.ZERO,
			face.evidence_revision if face else 0]
		var cached: Dictionary = _body_cache.get(item, {})
		var body := cached.get("body") as Body
		if body and body.signature == signature:
			body.view = view
			_bodies.append(body)
			areas.merge(cached.areas, true)
			continue
		body = Body.new()
		body.signature = signature
		body.view = view
		body.item = item
		body.flex = flex
		var projected_areas: Dictionary[StringName, Area] = {}
		_body_cache[item] = {"body": body, "areas": projected_areas}
		var pose := item.global_basis.orthonormalized()
		var margin := 0.032 if body.flex else 0.002
		var box := item.pose_bounds(pose, margin)
		var first := true
		for i in 8:
			var projected := view.project(item.global_position + box.get_endpoint(i))
			var point := Vector2(projected.x, projected.y)
			body.bounds = Rect2(point, Vector2.ZERO) if first else body.bounds.expand(point)
			first = false
		_bodies.append(body)
		if not face:
			continue
		var definitions := face.evidence_areas()
		var toward := view.camera.get_camera_transform().basis.z if view.orthographic else (
			view.camera.get_camera_transform().origin - item.global_position).normalized()
		var front_visible := item.global_basis.y.normalized().dot(toward)
		for id: StringName in definitions:
			var definition: Dictionary = definitions[id]
			var field := definition.field as EvidenceField
			if (front_visible if not field.back else -front_visible) <= 0.01:
				continue
			projected_areas[id] = _project_area(id, face, body, definition)
		areas.merge(projected_areas, true)


func hit(point: Vector2) -> StringName:
	for id in areas:
		var area := areas[id]
		if not area.body.view.rect.has_point(point) or not area.bounds.has_point(point):
			continue
		for part in area.triangles:
			if part.bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, part.points):
				if not _occluded(area, point, part.plane.dot(Vector3(point.x, point.y, 1.0))):
					return id
	return &""


func visible_body_bounds() -> Array[Rect2]:
	var bounds: Array[Rect2] = []
	for body in _bodies:
		var clipped := body.bounds.intersection(body.view.rect)
		if clipped.has_area():
			bounds.append(clipped.grow(12.0))
	return bounds


func visible(id: StringName) -> VisibleArea:
	if not areas.has(id):
		return null
	var area := areas[id]
	var result := VisibleArea.new()
	result.area = area
	for part in area.triangles:
		var clipped := _clip_rect(part.points, area.body.view.rect)
		if not clipped.is_empty():
			var pieces := _subtract_bodies(area, part, clipped)
			for polygon in pieces:
				for p in polygon:
					result.bounds = Rect2(p, Vector2.ZERO) if result.fill.is_empty() and p == polygon[0] 						else result.bounds.expand(p)
				result.fill.append(polygon)
	if result.fill.is_empty():
		return null
	for edge in area.edges:
		_add_visible_segments(edge[0], edge[1], result)
	return result


func _project_area(id: StringName, face: DeskDocumentFace, body: Body, definition: Dictionary) -> Area:
	var area := Area.new()
	area.id = id
	area.face = face
	area.definition = definition
	area.body = body
	var field := definition.field as EvidenceField
	if not _face_layouts.has(face) or _face_layouts[face].revision != face.evidence_revision:
		_face_layouts[face] = {"revision": face.evidence_revision}
	var layout: Dictionary = _face_layouts[face]
	if not layout.has(id):
		layout[id] = _build_patches(face, definition.rects)
	for patch: Patch in layout[id]:
		var a := face.surface_vertex(patch.vertices[0], field.back, body.flex)
		var b := face.surface_vertex(patch.vertices[1], field.back, body.flex)
		var c := face.surface_vertex(patch.vertices[2], field.back, body.flex)
		var points := PackedVector3Array()
		for weight in patch.weights:
			var point := body.view.project(a * weight.x + b * weight.y + c * weight.z)
			var xy := Vector2(point.x, point.y)
			area.bounds = Rect2(xy, Vector2.ZERO) if area.triangles.is_empty() and points.is_empty() else area.bounds.expand(xy)
			points.append(point)
		for i in range(1, points.size() - 1):
			_append_triangle(area.triangles, points[0], points[i], points[i + 1])
		for edge in patch.boundary:
			area.edges.append(_edge(points[edge.x], points[edge.y]))
	return area


func _build_patches(face: DeskDocumentFace, rectangles: Array[Rect2]) -> Array[Patch]:
	var patches: Array[Patch] = []
	var arrays := face.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var size_px := face.evidence_texture_size()
	for pixel_rect in rectangles:
		if not pixel_rect.has_area():
			continue
		var rect := Rect2(pixel_rect.position / size_px, pixel_rect.size / size_px)
		for i in range(0, indices.size(), 3):
			var a := uvs[indices[i]]
			var b := uvs[indices[i + 1]]
			var c := uvs[indices[i + 2]]
			if not rect.intersects(Rect2(a, Vector2.ZERO).expand(b).expand(c)):
				continue
			var uv := _clip_rect(PackedVector2Array([a, b, c]), rect)
			if uv.size() < 3:
				continue
			var patch := Patch.new()
			patch.vertices = PackedVector3Array([vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]]])
			var determinant := (b - a).cross(c - a)
			for j in uv.size():
				var point := uv[j]
				var u := (point - a).cross(c - a) / determinant
				var v := (b - a).cross(point - a) / determinant
				patch.weights.append(Vector3(1.0 - u - v, u, v))
				var k := (j + 1) % uv.size()
				if _on_region_edge(point, uv[k], rect):
					patch.boundary.append(Vector2i(j, k))
			patches.append(patch)
	return patches


func _on_region_edge(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	return (is_equal_approx(a.x, b.x) and (is_equal_approx(a.x, rect.position.x) or is_equal_approx(a.x, rect.end.x))) \
		or (is_equal_approx(a.y, b.y) and (is_equal_approx(a.y, rect.position.y) or is_equal_approx(a.y, rect.end.y)))


func _edge(a: Vector3, b: Vector3) -> PackedVector2Array:
	return PackedVector2Array([Vector2(a.x, a.y), Vector2(b.x, b.y)])


func _append_triangle(list: Array[Triangle], a: Vector3, b: Vector3, c: Vector3) -> void:
	var triangle := Triangle.new(a, b, c)
	if not triangle.points.is_empty():
		list.append(triangle)


func _occluded(area: Area, point: Vector2, depth: float) -> bool:
	var sample := Vector3(point.x, point.y, 1.0)
	for other in _bodies:
		if other == area.body or not other.bounds.has_point(point) or not other.view.rect.has_point(point):
			continue
		var same_view := other.view == area.body.view
		if not same_view and other.view == _desk:
			continue
		for part in _body_triangles(other):
			if part.bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, part.points):
				if not same_view or part.plane.dot(sample) > depth + DEPTH_EPSILON:
					return true
	return false


func _subtract_bodies(area: Area, subject: Triangle, clipped: PackedVector2Array) -> Array[PackedVector2Array]:
	var fragments: Array[PackedVector2Array] = [clipped]
	for other in _bodies:
		if other == area.body or not other.bounds.intersects(subject.bounds) or not other.view.rect.intersects(subject.bounds):
			continue
		var same_view := other.view == area.body.view
		if not same_view and other.view == _desk:
			continue
		for blocker in _body_triangles(other):
			if fragments.is_empty():
				return fragments
			if not blocker.bounds.intersects(subject.bounds):
				continue
			var polygon := blocker.points
			if same_view:
				var nearer := blocker.plane - subject.plane
				nearer.z -= DEPTH_EPSILON
				polygon = _clip(polygon, nearer)
			else:
				polygon = _clip_rect(polygon, other.view.rect)
			if polygon.size() < 3:
				continue
			var next: Array[PackedVector2Array] = []
			for fragment in fragments:
				_subtract_convex(fragment, polygon, next)
			fragments = next
	return fragments


func _body_triangles(body: Body) -> Array[Triangle]:
	if body.projected:
		return body.triangles
	body.projected = true
	var local_from_world := body.item.global_transform.affine_inverse()
	for node: MeshInstance3D in body.item.find_children("*", "MeshInstance3D", true, false):
		if not node.mesh or node.name in [&"FrontInk", &"BackInk"]:
			continue
		var mesh := node.mesh
		if not _mesh_arrays.has(mesh):
			var surfaces: Array = []
			for i in mesh.get_surface_count():
				surfaces.append(mesh.surface_get_arrays(i))
			_mesh_arrays[mesh] = surfaces
		for arrays: Array in _mesh_arrays[mesh]:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vertices.size()))
			var points := PackedVector3Array()
			points.resize(vertices.size())
			var local_from_mesh := local_from_world * node.global_transform
			for i in vertices.size():
				var p := local_from_mesh * vertices[i]
				points[i] = body.view.project(body.item.to_global(body.flex.deform_point(p) if body.flex else p))
			for i in range(0, indices.size(), 3):
				_append_triangle(body.triangles, points[indices[i]], points[indices[i + 1]], points[indices[i + 2]])
	return body.triangles


func _clip_rect(poly: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	poly = _clip(poly, Vector3(1, 0, -rect.position.x))
	poly = _clip(poly, Vector3(-1, 0, rect.end.x))
	poly = _clip(poly, Vector3(0, 1, -rect.position.y))
	return _clip(poly, Vector3(0, -1, rect.end.y))


func _clip(poly: PackedVector2Array, plane: Vector3) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.is_empty():
		return result
	var previous := poly[-1]
	var d0 := plane.dot(Vector3(previous.x, previous.y, 1.0))
	for point in poly:
		var d1 := plane.dot(Vector3(point.x, point.y, 1.0))
		if (d0 >= 0.0) != (d1 >= 0.0):
			result.append(previous.lerp(point, d0 / (d0 - d1)))
		if d1 >= 0.0:
			result.append(point)
		previous = point
		d0 = d1
	return result if result.size() >= 3 else PackedVector2Array()


func _subtract_convex(subject: PackedVector2Array, blocker: PackedVector2Array, output: Array[PackedVector2Array]) -> void:
	var inside := subject
	var orientation := -1.0 if Geometry2D.is_polygon_clockwise(blocker) else 1.0
	var outside: Array[PackedVector2Array] = []
	for i in blocker.size():
		var edge := _half_plane(blocker[i], blocker[(i + 1) % blocker.size()], orientation)
		var next := _clip(inside, edge)
		if next.is_empty():
			output.append(subject)
			return
		var piece := _clip(inside, -edge)
		if not piece.is_empty():
			outside.append(piece)
		inside = next
	output.append_array(outside)


func _half_plane(a: Vector2, b: Vector2, orientation: float) -> Vector3:
	var normal := (b - a).orthogonal() * -orientation
	return Vector3(normal.x, normal.y, -normal.dot(a))


func _add_visible_segments(a: Vector2, b: Vector2, area: VisibleArea) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var intervals: Array[Vector2] = []
	for polygon in area.fill:
		var interval := Vector2(0.0, 1.0)
		var orientation := -1.0 if Geometry2D.is_polygon_clockwise(polygon) else 1.0
		for i in polygon.size():
			var plane := _half_plane(polygon[i], polygon[(i + 1) % polygon.size()], orientation)
			var tolerance := EDGE_EPSILON * Vector2(plane.x, plane.y).length()
			var start := plane.dot(Vector3(a.x, a.y, 1.0)) + tolerance
			var end := plane.dot(Vector3(b.x, b.y, 1.0)) + tolerance
			if start < 0.0 and end < 0.0:
				interval = Vector2(1.0, 0.0)
				break
			if start < 0.0:
				interval.x = maxf(interval.x, start / (start - end))
			elif end < 0.0:
				interval.y = minf(interval.y, start / (start - end))
		if interval.y - interval.x > 0.0005:
			intervals.append(interval)
	intervals.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	var cursor := Vector2(0.0, -1.0)
	for interval in intervals:
		if interval.x > cursor.y + 0.001:
			if cursor.y >= cursor.x:
				area.edges.append(PackedVector2Array([a.lerp(b, cursor.x), a.lerp(b, cursor.y)]))
			cursor = interval
		else:
			cursor.y = maxf(cursor.y, interval.y)
	if cursor.y >= cursor.x:
		area.edges.append(PackedVector2Array([a.lerp(b, cursor.x), a.lerp(b, cursor.y)]))
