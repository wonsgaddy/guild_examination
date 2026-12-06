class_name DeskDocumentFace
extends MeshInstance3D

@export var title: String
@export var lines: PackedStringArray
@export var photo: Texture2D
@export var is_card: bool
@export var font: Font
@export var document_id: StringName
@export var evidence_fields: Array[EvidenceField]

var evidence_revision := 0
var _evidence: Dictionary = {}
var _evidence_revision := -1
var _canvas: Control
var _heading: Label
var _body: Label
var _portrait: TextureRect
var _ink := DocumentInk.new()
var _display: SubViewport


func _ready() -> void:
	_display = SubViewport.new()
	_display.name = "DocumentViewport"
	_display.size = Vector2i(640, 370) if is_card else Vector2i(540, 750)
	_display.disable_3d = true
	_display.gui_disable_input = true
	add_child(_display)
	var surface := StandardMaterial3D.new()
	surface.albedo_texture = _display.get_texture()
	surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	surface.roughness = 0.65 if is_card else 1.0
	surface.metallic_specular = 0.09 if is_card else 0.0
	material_override = surface
	_build_layout()
	for control: Control in [_heading, _body, _portrait]:
		control.resized.connect(_invalidate_evidence)
		control.theme_changed.connect(_invalidate_evidence)
	_update_content()


func set_content(new_title: String, new_lines: PackedStringArray, new_photo: Texture2D) -> void:
	if title == new_title and lines == new_lines and photo == new_photo:
		return
	title = new_title
	lines = new_lines
	photo = new_photo
	if is_node_ready():
		clear_ink()
		_update_content()


func stamp(local: Vector3, texture: Texture2D) -> void:
	_ink.stamp(get_parent() as DeskProp, local, texture)
	_request_frame()


func clear_ink() -> void:
	_ink.clear(get_parent() as DeskProp)
	_request_frame()


func set_evidence_fields(fields: Array[EvidenceField]) -> void:
	evidence_fields = fields
	_invalidate_evidence()


func _invalidate_evidence() -> void:
	evidence_revision += 1
	if _display:
		_display.render_target_update_mode = SubViewport.UPDATE_ONCE
		_request_frame()


func evidence_areas() -> Dictionary:
	if _evidence_revision == evidence_revision:
		return _evidence
	_evidence_revision = evidence_revision
	_evidence.clear()
	for field in evidence_fields:
		if not field or field.id == &"":
			continue
		var rectangles: Array[Rect2] = []
		var text := field.display_text
		match field.source:
			EvidenceField.Source.TITLE:
				text = _heading.text
				rectangles = _text_regions(_heading, 0, text.length())
			EvidenceField.Source.PHOTO:
				if _portrait.texture:
					rectangles.append(_portrait.get_rect())
			EvidenceField.Source.BODY:
				var start := -field.phrase.length()
				if not field.phrase.is_empty():
					for i in field.occurrence + 1:
						start = _body.text.find(field.phrase, start + field.phrase.length())
						if start < 0:
							break
					if start >= 0:
						text = _body.text.substr(start, field.phrase.length())
						rectangles = _text_regions(_body, start, text.length())
			EvidenceField.Source.REGION:
				rectangles.append(Rect2(field.region_uv.position * Vector2(_display.size),
					field.region_uv.size * Vector2(_display.size)))
		if not rectangles.is_empty():
			var id := StringName("%s.%s" % [document_id, field.id])
			_evidence[id] = {"field": field, "rects": rectangles, "text": text}
	return _evidence


func evidence_texture() -> Texture2D:
	return _display.get_texture()


func evidence_texture_size() -> Vector2:
	return Vector2(_display.size)


func surface_vertex(vertex: Vector3, back: bool, flex: PaperFlex) -> Vector3:
	var local := transform * vertex
	if back:
		local.y = 0.0
		local.z = -local.z
	return (get_parent() as Node3D).to_global(flex.deform_point(local) if flex else local)


func _text_regions(label: Label, first: int, count: int) -> Array[Rect2]:
	var rows: Array[Rect2] = []
	for i in range(first, first + count):
		if label.text[i] == "\n":
			continue
		var glyph := label.get_character_bounds(i)
		if not glyph.has_area():
			continue
		if not rows.is_empty() and absf(rows.back().position.y - glyph.position.y) < 2.0:
			rows[-1] = rows.back().merge(glyph)
		else:
			rows.append(glyph)
	for i in rows.size():
		rows[i] = Rect2(rows[i].position + label.position, rows[i].size).grow(3.0).intersection(label.get_rect())
	return rows


func _request_frame() -> void:
	var viewport := get_viewport() as OnDemandViewport
	if viewport:
		viewport.request_frame()


func _update_content() -> void:
	_heading.text = title
	_body.text = "\n".join(lines)
	_portrait.texture = photo
	_invalidate_evidence()


func _build_layout() -> void:
	_canvas = Control.new()
	_display.add_child(_canvas)
	var size_px := Vector2(_display.size)
	var ink := Color("#41372a")
	var backing := Color("#ded1ad") if is_card else Color("#e8d3a3")
	_box(Rect2(Vector2.ZERO, size_px), Color("#987852"))
	_box(Rect2(Vector2(9, 9), size_px - Vector2(18, 18)), backing)
	_box(Rect2(Vector2(21, 20), Vector2(size_px.x - 42, 79)), Color("#664a33"))
	_heading = _label(Rect2(36, 20, size_px.x - 72, 79), 47, Color("#f1e6ca"))
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var frame := Rect2(33, 126, 175, 188) if is_card else Rect2(31, 124, 478, 252)
	_box(frame, Color("#8b765a"))
	_portrait = TextureRect.new()
	_portrait.position = frame.position + Vector2(6, 6)
	_portrait.size = frame.size - Vector2(12, 12)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.add_child(_portrait)

	var text_area := Rect2(226, 122, 378, 208) if is_card else Rect2(34, 395, 472, 309)
	_body = _label(text_area, 35 if is_card else 39, ink)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_constant_override("line_spacing", 13 if is_card else 19)


func _box(rect: Rect2, color: Color) -> void:
	var box := ColorRect.new()
	box.position = rect.position
	box.size = rect.size
	box.color = color
	_canvas.add_child(box)


func _label(rect: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.clip_text = true
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	if font:
		label.add_theme_font_override("font", font)
	_canvas.add_child(label)
	return label
