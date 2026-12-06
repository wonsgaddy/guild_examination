class_name DeskDocumentFace
extends MeshInstance3D

@export var title: String
@export var lines: PackedStringArray
@export var photo: Texture2D
@export var is_card: bool
@export var font: Font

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


func _request_frame() -> void:
	var viewport := get_viewport() as OnDemandViewport
	if viewport:
		viewport.request_frame()


func _update_content() -> void:
	_heading.text = title
	_body.text = "\n".join(lines)
	_portrait.texture = photo
	_display.render_target_update_mode = SubViewport.UPDATE_ONCE
	_request_frame()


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
