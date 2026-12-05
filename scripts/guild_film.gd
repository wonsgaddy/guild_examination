extends ColorRect

@export var panels: Array[Control]


func _ready() -> void:
	for panel in panels:
		panel.item_rect_changed.connect(_update_bounds)
	get_viewport().size_changed.connect(_update_bounds)
	_update_bounds()


func _update_bounds() -> void:
	var boundaries := PackedVector4Array()
	var total := panels.front().get_global_rect() as Rect2
	for panel in panels:
		var bounds := panel.get_global_rect()
		total = total.merge(bounds)
		boundaries.append(Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y))

	var frame_bottom := get_viewport_rect().end.y - total.position.y
	var effect := material as ShaderMaterial
	effect.set_shader_parameter("panel_bounds", boundaries)
	effect.set_shader_parameter("frame_bounds", Vector4(total.position.x, total.position.y, total.end.x, frame_bottom))
