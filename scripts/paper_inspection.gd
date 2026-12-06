class_name PaperInspection
extends SubViewportContainer

const FIRST_HEIGHT := 0.67
const HEIGHT_STEP := 0.11
const MAX_HEIGHT := 0.91

@onready var _viewport: SubViewport = $InspectionViewport
@onready var _stage: Node3D = $InspectionViewport/Stage
@onready var _camera: Camera3D = $InspectionViewport/Stage/InspectionCamera

var _zoom := 0
var _paper: DeskProp
var _desk_parent: Node
var _desk_transform: Transform3D
var _animation: Tween


func inspect(paper: DeskProp, direction: int) -> void:
	_zoom = clampi(_zoom + direction, 0, 3)
	if _zoom == 0:
		close()
		return
	if not _paper:
		_open(paper)
	if is_instance_valid(_animation):
		_animation.kill()
	var flex := _paper.get_node("Flex") as PaperFlex
	var height_fraction := minf(FIRST_HEIGHT + (_zoom - 1) * HEIGHT_STEP, MAX_HEIGHT)
	var camera_size := _paper.dimensions.z * _paper.scale.z / height_fraction
	_animation = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_animation.tween_property(_camera, "size", camera_size, 0.17)
	_animation.tween_method(flex.set_bend, flex.bend, Vector2.ZERO, 0.19)


func _open(paper: DeskProp) -> void:
	_paper = paper
	_desk_parent = paper.get_parent()
	_desk_transform = paper.transform
	paper.reparent(_stage, false)
	paper.position = Vector3.ZERO
	paper.rotation = paper.resting_rotation()
	_camera.size = paper.dimensions.z * paper.scale.z / 0.46
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	show()


func close() -> void:
	if is_instance_valid(_animation):
		_animation.kill()
	_zoom = 0
	if _paper:
		_paper.reparent(_desk_parent, false)
		_paper.transform = _desk_transform
		_paper = null
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	hide()
