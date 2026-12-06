class_name PaperInspection
extends Control

const FIRST_HEIGHT := 0.67
const HEIGHT_STEP := 0.11
const MAX_HEIGHT := 0.91

@onready var _page: TextureRect = $Page

var _zoom := 0
var _animation: Tween


func inspect(paper: DeskProp, direction: int) -> void:
	_zoom = clampi(_zoom + direction, 0, 3)
	if _zoom == 0:
		close()
		return
	if not visible:
		_bind(paper)
		show()
	if is_instance_valid(_animation):
		_animation.kill()
	_animation = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_animation.tween_method(_resize, _page.size.y, _target_height(), 0.16)


func close() -> void:
	if is_instance_valid(_animation):
		_animation.kill()
	_zoom = 0
	hide()


func _bind(paper: DeskProp) -> void:
	var face := paper.get_node("Face") as DeskDocumentFace
	var surface := face.mesh as PlaneMesh
	_page.texture = face.front_texture()
	for old_mark in _page.get_children():
		_page.remove_child(old_mark)
		old_mark.queue_free()
	for child in paper.get_children():
		if child is Sprite3D:
			var ink := child as Sprite3D
			var mark := TextureRect.new()
			mark.texture = ink.texture
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var place := Vector2(ink.position.x, ink.position.z) / surface.size + Vector2(0.5, 0.5)
			var extent := ink.texture.get_size() * ink.pixel_size / surface.size
			mark.anchor_left = place.x - extent.x * 0.5
			mark.anchor_top = place.y - extent.y * 0.5
			mark.anchor_right = place.x + extent.x * 0.5
			mark.anchor_bottom = place.y + extent.y * 0.5
			_page.add_child(mark)
	_resize(get_viewport_rect().size.y * 0.46)


func _target_height() -> float:
	return get_viewport_rect().size.y * minf(FIRST_HEIGHT + (_zoom - 1) * HEIGHT_STEP, MAX_HEIGHT)


func _resize(height: float) -> void:
	var aspect := _page.texture.get_size().aspect()
	_page.size = Vector2(height * aspect, height)
	_page.position = (get_viewport_rect().size - _page.size) * 0.5
