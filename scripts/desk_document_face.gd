class_name DeskDocumentFace
extends MeshInstance3D

@export var title: String
@export var lines: PackedStringArray
@export var photo: Texture2D
@export var is_card: bool
@export var font: Font

var _canvas: Control
var _display: SubViewport


func _ready() -> void:
	_display = SubViewport.new()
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
	_redraw()


func front_texture() -> Texture2D:
	return _display.get_texture()


func set_content(new_title: String, new_lines: PackedStringArray, new_photo: Texture2D) -> void:
	title = new_title
	lines = new_lines
	photo = new_photo
	if is_node_ready():
		_redraw()


func _redraw() -> void:
	if is_instance_valid(_canvas):
		_display.remove_child(_canvas)
		_canvas.queue_free()
	_canvas = Control.new()
	_display.add_child(_canvas)
	var size_px := Vector2(_display.size)
	var ink := Color("#41372a")
	var backing := Color("#ded1ad") if is_card else Color("#e8d3a3")
	_box(Rect2(Vector2.ZERO, size_px), Color("#987852"))
	_box(Rect2(Vector2(9, 9), size_px - Vector2(18, 18)), backing)
	_box(Rect2(Vector2(21, 20), Vector2(size_px.x - 42, 79)), Color("#664a33"))
	var heading := _label(title, Rect2(36, 20, size_px.x - 72, 79), 47, Color("#f1e6ca"))
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var frame := Rect2(33, 126, 175, 188) if is_card else Rect2(31, 124, 478, 252)
	_box(frame, Color("#8b765a"))
	var portrait := TextureRect.new()
	portrait.position = frame.position + Vector2(6, 6)
	portrait.size = frame.size - Vector2(12, 12)
	portrait.texture = photo
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.add_child(portrait)

	var text_area := Rect2(226, 122, 378, 208) if is_card else Rect2(34, 395, 472, 309)
	var body := _label("\n".join(lines), text_area, 35 if is_card else 39, ink)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_constant_override("line_spacing", 13 if is_card else 19)
	_display.render_target_update_mode = SubViewport.UPDATE_ONCE


func _box(rect: Rect2, color: Color) -> void:
	var box := ColorRect.new()
	box.position = rect.position
	box.size = rect.size
	box.color = color
	_canvas.add_child(box)


func _label(value: String, rect: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.text = value
	label.clip_text = true
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	if font:
		label.add_theme_font_override("font", font)
	_canvas.add_child(label)
	return label
