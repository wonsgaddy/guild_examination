class_name PaperInspection
extends SubViewportContainer

const FIRST_HEIGHT := 0.67
const HEIGHT_STEP := 0.11
const ZOOM_LEVELS := 3
const TARGET_RELEASE_DELAY := 2.0
const INACTIVE_TARGET_SIZE := Vector2i(2, 2)

@onready var _viewport: OnDemandViewport = $InspectionViewport
@onready var _stage: Node3D = $InspectionViewport/Stage
@onready var _camera: Camera3D = $InspectionViewport/Stage/InspectionCamera

var _zoom := 0
var _paper: DeskProp
var _desk_parent: Node
var _desk_transform: Transform3D
var _animation: Tween
var _release_target: Tween


func _ready() -> void:
	resized.connect(_resize_target)


func _resize_target() -> void:
	if _paper:
		_viewport.size = Vector2i(size).max(INACTIVE_TARGET_SIZE)
		_viewport.request_frame()


func inspect(paper: DeskProp, direction: int) -> void:
	_zoom = clampi(_zoom + direction, 0, ZOOM_LEVELS)
	if _zoom == 0:
		close()
		return
	if not _paper:
		_open(paper)
	if is_instance_valid(_animation):
		_animation.kill()
	var flex := _paper.get_node("Flex") as PaperFlex
	var height_fraction := FIRST_HEIGHT + (_zoom - 1) * HEIGHT_STEP
	var camera_size := _paper.dimensions.z * _paper.scale.z / height_fraction
	_animation = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_animation.tween_property(_camera, "size", camera_size, 0.17)
	_animation.tween_method(flex.set_bend, flex.bend, Vector2.ZERO, 0.19)
	_viewport.set_live(true)
	_animation.finished.connect(_viewport.set_live.bind(false))


func _open(paper: DeskProp) -> void:
	if is_instance_valid(_release_target):
		_release_target.kill()
	_paper = paper
	_desk_parent = paper.get_parent()
	_desk_transform = paper.transform
	paper.reparent(_stage, false)
	paper.position = Vector3.ZERO
	paper.rotation = paper.resting_rotation()
	_camera.size = paper.dimensions.z * paper.scale.z / 0.46
	_resize_target()
	show()
	_viewport.request_frame()


func close() -> void:
	if is_instance_valid(_animation):
		_animation.kill()
	_zoom = 0
	if _paper:
		_paper.reparent(_desk_parent, false)
		_paper.transform = _desk_transform
		_paper = null
		# A brief grace period avoids reallocating MSAA targets on a quick reopen.
		_release_target = create_tween()
		_release_target.tween_interval(TARGET_RELEASE_DELAY)
		_release_target.tween_property(_viewport, "size", INACTIVE_TARGET_SIZE, 0.0)
	hide()
	_viewport.set_live(false)
