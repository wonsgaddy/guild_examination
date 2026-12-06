class_name EvidenceReview
extends Control

signal pair_evaluated(first: StringName, second: StringName, contradiction: bool, exchange: Dictionary)

const GOLD := Color("#f6d782")
const DIM_AMOUNT := 0.30
const NORMAL_RESPONSE := {"reaction": "puzzled"}
const PAIRS := {
	"guild_id.name|quest.requester": {
		"question": "The request says Rowan Vail. Why does your ID say Rowan Vale?",
		"answer": "I wrote my name too quickly. I can correct it.",
		"reaction": "flustered"
	}
}

class CanvasBatch:
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()

	func add_region(polygon: PackedVector2Array, to_view: Transform2D, viewport_size: Vector2) -> void:
		var triangles := Geometry2D.triangulate_polygon(polygon)
		if triangles.is_empty():
			return
		var first := vertices.size()
		for index in triangles:
			indices.append(first + index)
		for point in polygon:
			vertices.append(point)
			uvs.append((to_view * point) / viewport_size)
			colors.append(Color.WHITE)

	func add_dash(a: Vector2, b: Vector2, color: Color, width: float) -> void:
		var normal := (b - a).normalized().orthogonal()
		var radius := width * 0.5
		var first := vertices.size()
		var rails := [-radius - 2.0, -radius, radius, radius + 2.0]
		for i in rails.size():
			vertices.append(a + normal * rails[i])
			vertices.append(b + normal * rails[i])
			var tint := Color(color, 0.0) if i == 0 or i == rails.size() - 1 else color
			colors.append(tint)
			colors.append(tint)
		for i in 3:
			var rail := first + i * 2
			indices.append_array(PackedInt32Array([rail, rail + 1, rail + 2, rail + 2, rail + 1, rail + 3]))

	func submit(canvas: CanvasItem, texture: RID = RID()) -> void:
		if not indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices,
				vertices, colors, uvs, PackedInt32Array(), PackedFloat32Array(), texture)

var active := false
var _selected: Array[StringName] = []
var _geometry := EvidenceProjection.new()
var _visible: Array[EvidenceProjection.VisibleArea] = []
var _hover: EvidenceProjection.VisibleArea
var _props: Array[DeskProp]
var _desk: Control
var _room: Control
var _inspection: PaperInspection
var _desk_camera: Camera3D
var _inspection_camera: Camera3D
var _cursor := Vector2.INF
var _snapshot: Array = []
var _pointer_dirty := true
var _selection_dirty := true
var _hover_id: StringName
var _reveal := 1.0
var _fade: Tween
var _link_animation: Tween
var _dim: ColorRect
var _restore: Node2D
var _marks: Node2D
var _line_batch: CanvasBatch


func _ready() -> void:
	process_priority = 90
	mouse_filter = MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.mouse_filter = MOUSE_FILTER_IGNORE
	_dim.color = Color(0.09, 0.065, 0.10, 0.0)
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_restore = Node2D.new()
	_restore.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_restore)
	_restore.draw.connect(_draw_bright_regions)
	_marks = Node2D.new()
	add_child(_marks)
	_marks.draw.connect(_draw_marks)
	hide()
	set_process(false)


func configure(props: Array[DeskProp], desk: Control, room: Control, inspection: PaperInspection) -> void:
	_props = props
	_desk = desk
	_room = room
	_inspection = inspection
	_desk_camera = (desk.get_node("DeskViewport") as SubViewport).get_camera_3d()
	_inspection_camera = (inspection.get_node("InspectionViewport") as SubViewport).get_camera_3d()


func toggle(point: Vector2) -> void:
	active = not active
	if is_instance_valid(_fade):
		_fade.kill()
	_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if active:
		show()
		_snapshot.clear()
		set_pointer(point)
		set_process(true)
		_fade.tween_property(_dim, "color:a", DIM_AMOUNT, 0.23)
		_refresh()
	else:
		set_process(false)
		_selected.clear()
		if is_instance_valid(_link_animation):
			_link_animation.kill()
		_visible.clear()
		_hover = null
		_hover_id = &""
		_selection_dirty = true
		_sync_drawing()
		_fade.tween_property(_dim, "color:a", 0.0, 0.18)
		_fade.finished.connect(hide)


func set_pointer(point: Vector2) -> void:
	if _cursor != point:
		_cursor = point
		_pointer_dirty = true


func try_select(point: Vector2) -> bool:
	if not active:
		return false
	set_pointer(point)
	_refresh()
	var id := _geometry.hit(point)
	if id == &"":
		return false
	if _selected.has(id):
		_selected.erase(id)
	elif _selected.size() == 2:
		_selected.pop_front()
		_selected.append(id)
	else:
		_selected.append(id)
	if _selected.size() == 2:
		_evaluate(_selected[0], _selected[1])
		_animate_link()
	_selection_dirty = true
	_refresh()
	return true


func _process(_delta: float) -> void:
	_refresh_after_motion.call_deferred()


func _refresh_after_motion() -> void:
	if active:
		_refresh()


func _refresh() -> void:
	var state: Array = [_desk.get_global_rect(), _room.get_global_rect(), _inspection.visible]
	if _inspection.visible:
		state.append_array([_inspection.get_global_rect(), _inspection_camera.size])
	for item in _props:
		if not is_instance_valid(item):
			continue
		var face := item.get_node_or_null("Face") as DeskDocumentFace
		var flex := item.get_node_or_null("Flex") as PaperFlex
		state.append_array([item.get_instance_id(), item.global_transform, item.get_viewport(), item.is_visible_in_tree(),
			face.evidence_revision if face else 0, flex.bend if flex else Vector2.ZERO])
	var geometry_changed := state != _snapshot
	if geometry_changed:
		_snapshot = state
		var desk_rect := _desk.get_global_rect()
		desk_rect = desk_rect.intersection(Rect2(0, _room.get_global_rect().end.y, size.x, size.y))
		var desk_view := EvidenceProjection.View.new(_desk, _desk_camera, desk_rect)
		var inspection_view: EvidenceProjection.View
		if _inspection.visible:
			inspection_view = EvidenceProjection.View.new(_inspection, _inspection_camera, _inspection.get_global_rect())
		_geometry.rebuild(_props, desk_view, inspection_view)
	if not geometry_changed and not _pointer_dirty and not _selection_dirty:
		return
	_pointer_dirty = false
	var hovered := _geometry.hit(_cursor)
	if _selected.has(hovered):
		hovered = &""
	var changed := geometry_changed or _selection_dirty
	if geometry_changed or _hover_id != hovered:
		_hover_id = hovered
		_hover = _geometry.visible(hovered)
		changed = true
	if geometry_changed or _selection_dirty:
		_visible.clear()
		for id in _selected:
			var region := _geometry.visible(id)
			if region:
				_visible.append(region)
	_selection_dirty = false
	if changed:
		_sync_drawing()


func _sync_drawing() -> void:
	_restore.visible = not _visible.is_empty()
	_restore.queue_redraw()
	_marks.queue_redraw()


func _evaluate(first: StringName, second: StringName) -> void:
	var ids := PackedStringArray([str(first), str(second)])
	ids.sort()
	var exchange: Dictionary = PAIRS.get("|".join(ids), {})
	var contradiction := not exchange.is_empty()
	print("Contradiction  ", first, " + ", second, "  ", contradiction)
	pair_evaluated.emit(first, second, contradiction, (exchange if contradiction else NORMAL_RESPONSE).duplicate())


func _animate_link() -> void:
	if is_instance_valid(_link_animation):
		_link_animation.kill()
	_reveal = 0.0
	_link_animation = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_link_animation.tween_method(_set_link_reveal, 0.0, 1.0, 0.26)


func _set_link_reveal(amount: float) -> void:
	_reveal = amount
	_marks.queue_redraw()


func _draw_bright_regions() -> void:
	var batches: Dictionary[Viewport, CanvasBatch] = {}
	for region in _visible:
		var view := region.area.body.view
		if not batches.has(view.viewport):
			batches[view.viewport] = CanvasBatch.new()
		var batch := batches[view.viewport]
		var to_view := view.screen_from_view.affine_inverse()
		var viewport_size := view.viewport.get_visible_rect().size
		for polygon in region.fill:
			batch.add_region(polygon, to_view, viewport_size)
	for viewport in batches:
		batches[viewport].submit(_restore, viewport.get_texture().get_rid())


func _draw_marks() -> void:
	if not active:
		return
	_line_batch = CanvasBatch.new()
	if _visible.size() == 2:
		_draw_link(_visible[0], _visible[1])
	if _hover:
		_stroke(_hover.edges, GOLD.darkened(0.10) * Color(1, 1, 1, 0.68), 1.2)
	for region in _visible:
		_stroke(region.edges, GOLD, 1.8)
	_line_batch.submit(_marks)
	_line_batch = null
	_draw_previews()


func _stroke(edges: Array[PackedVector2Array], color: Color, width: float) -> void:
	var distance := 0.0
	for edge in edges:
		distance = _dash_segment(edge[0], edge[1], distance, color, width)


func _dash_segment(a: Vector2, b: Vector2, distance: float, color: Color, width: float) -> float:
	const DASH := 6.0
	const PERIOD := 10.0
	var length := a.distance_to(b)
	if length < 0.025:
		return distance
	var start := -fposmod(distance, PERIOD)
	while start < length:
		var end := minf(start + DASH, length)
		if end > 0.0:
			var first := a.lerp(b, maxf(start, 0.0) / length)
			var last := a.lerp(b, end / length)
			_line_batch.add_dash(first, last, color, width)
		start += PERIOD
	return distance + length


func _draw_link(first: EvidenceProjection.VisibleArea, second: EvidenceProjection.VisibleArea) -> void:
	var a := _attachment(first, second.bounds.get_center())
	var b := _attachment(second, first.bounds.get_center())
	var difference := b - a
	if difference.length_squared() < 16.0:
		return
	var direction := Vector2(signf(difference.x), 0) if absf(difference.x) >= absf(difference.y) 		else Vector2(0, signf(difference.y))
	var handle := clampf(difference.length() * 0.40, 26.0, 230.0)
	# A slight sideways offset keeps nearby ports from reading as a straight rule.
	var offset := direction.orthogonal() * minf(48.0, difference.length() * 0.28)
	var p1 := a + direction * handle + offset
	var p2 := b - direction * handle + offset
	var previous := a
	var distance := 0.0
	for i in range(1, 33):
		var fraction := minf(float(i) / 32.0, _reveal)
		var point := a.bezier_interpolate(p1, p2, b, fraction)
		distance = _dash_segment(previous, point, distance, GOLD, 1.8)
		previous = point
		if fraction == _reveal:
			break


func _attachment(region: EvidenceProjection.VisibleArea, toward: Vector2) -> Vector2:
	var best := region.bounds.get_center()
	var distance := INF
	var candidates := region.edges
	if candidates.is_empty():
		candidates = []
		for polygon in region.fill:
			for i in polygon.size():
				candidates.append(PackedVector2Array([polygon[i], polygon[(i + 1) % polygon.size()]]))
	for edge in candidates:
		var point := Geometry2D.get_closest_point_to_segment(toward, edge[0], edge[1])
		var length := point.distance_squared_to(toward)
		if length < distance:
			best = point
			distance = length
	return best


func _draw_previews() -> void:
	var occupied := _geometry.visible_body_bounds()
	for region in _visible:
		var field := region.area.definition.field as EvidenceField
		var texture: Texture2D = field.display_image if field.display_image else region.area.face.evidence_texture()
		var crops: Array[Rect2] = region.area.definition.rects
		if field.display_image:
			crops = [Rect2(Vector2.ZERO, texture.get_size())]
		elif field.back:
			continue
		var total := Vector2.ZERO
		for crop in crops:
			total.x = maxf(total.x, crop.size.x)
			total.y += crop.size.y
		if not texture or total.x <= 0.0 or total.y <= 0.0:
			continue
		var scale_factor := minf(280.0 / total.x, 166.0 / total.y)
		var preview := total * scale_factor
		if region.bounds.size.x >= preview.x * 0.88 and region.bounds.size.y >= preview.y * 0.88:
			continue
		var panel := _preview_rect(preview + Vector2(18, 16), occupied)
		if not panel.has_area():
			continue
		occupied.append(panel.grow(12.0))
		_marks.draw_rect(panel.grow(2.0), Color("#2d211d"))
		_marks.draw_rect(panel, Color("#e5c698"))
		_marks.draw_rect(panel, Color("#97704d"), false, 2.0)
		var position := panel.position + Vector2(9, 8)
		for crop in crops:
			var destination := Rect2(position, crop.size * scale_factor)
			_marks.draw_texture_rect_region(texture, destination, crop, Color.WHITE, false, true)
			position.y += destination.size.y


func _preview_rect(extent: Vector2, occupied: Array[Rect2]) -> Rect2:
	for y in [size.y - extent.y - 32.0, 525.0, 730.0, 56.0]:
		for x in [32.0, size.x - extent.x - 32.0]:
			var panel := Rect2(Vector2(x, y), extent)
			if not Rect2(Vector2.ZERO, size).encloses(panel):
				continue
			var clear := true
			for other in occupied:
				if panel.intersects(other):
					clear = false
					break
			if clear:
				return panel
	return Rect2()
