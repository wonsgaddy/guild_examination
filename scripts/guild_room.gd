extends Node3D

@onready var _viewport := get_viewport() as OnDemandViewport


func _ready() -> void:
	for sprite: Sprite3D in $Characters.find_children("*", "Sprite3D", true, false):
		sprite.texture_changed.connect(request_render)
	for sprite: AnimatedSprite3D in $Characters.find_children("*", "AnimatedSprite3D", true, false):
		sprite.frame_changed.connect(request_render)


# Lighting presets or other discrete room changes call this after applying values.
func request_render() -> void:
	if _viewport:
		_viewport.request_frame()


func set_transition_active(active: bool) -> void:
	if _viewport:
		_viewport.set_live(active)
