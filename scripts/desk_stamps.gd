extends Node3D

const HOVER_HEIGHT := 0.15
const STORAGE_HEIGHT := 0.28
const WORKSPACE_TOP := 763.0
const INK_PIXEL_SIZE := 0.0021
const APPROVAL_INK = preload("res://assets/approval_ink.png")
const REJECTION_INK = preload("res://assets/rejection_ink.png")

@onready var camera: Camera3D = $"../DeskCamera"
@onready var documents: DeskDocuments = $"../Documents"

var active: Node3D
var cursor := Vector2.ZERO
var motion: Tween
var storage_x := 0.0


func _ready() -> void:
	set_process(false)


func select_approval() -> void:
	_select($Approval)


func select_rejection() -> void:
	_select($Rejection)


func _select(stamp: Node3D) -> void:
	if active == stamp and stamp.visible:
		return
	if is_instance_valid(motion):
		motion.kill()
	for prop in get_children():
		prop.hide()
	active = stamp
	cursor = get_viewport().get_mouse_position()
	var landing := _hover_point(cursor)
	storage_x = landing.x
	active.global_position = _storage_point()
	active.show()
	motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_property(active, "global_position", landing, 0.32)
	set_process(true)


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion:
		cursor = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_return_stamp()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not active or not event is InputEventMouseButton:
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		cursor = event.position
		if not _animating():
			_press_stamp()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if active and not _animating():
		active.global_position = active.global_position.lerp(_hover_point(cursor), 1.0 - exp(-26.0 * delta))


func _animating() -> bool:
	return is_instance_valid(motion) and motion.is_running()


func _return_stamp() -> void:
	if is_instance_valid(motion):
		motion.kill()
	var stamp := active
	active = null
	set_process(false)
	motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	motion.tween_property(stamp, "global_position", _storage_point(), 0.24)
	motion.tween_callback(stamp.hide)


func _press_stamp() -> void:
	var paper := documents.paper_at(cursor)
	var contact := _hover_point(cursor) - Vector3.UP * HOVER_HEIGHT
	if paper:
		var surface := Plane(paper.global_basis.y.normalized(), paper.global_position)
		contact = _project(cursor, surface)
		var texture := APPROVAL_INK if active == $Approval else REJECTION_INK
		var local := paper.to_local(contact)
		var paper_mesh := paper.get_node("PaperSurface") as MeshInstance3D
		var room := ((paper_mesh.mesh as PlaneMesh).size - texture.get_size() * INK_PIXEL_SIZE) * 0.5
		local.x = clampf(local.x, -room.x, room.x)
		local.z = clampf(local.z, -room.y, room.y)
		contact = paper.to_global(local)

	active.global_position = contact + Vector3.UP * HOVER_HEIGHT
	var press_point := contact - Vector3.UP * 0.003
	motion = create_tween().set_trans(Tween.TRANS_QUAD)
	motion.tween_property(active, "global_position", press_point, 0.085).set_ease(Tween.EASE_IN)
	if paper:
		var ink := APPROVAL_INK if active == $Approval else REJECTION_INK
		motion.tween_callback(_leave_ink.bind(paper, contact, ink))
	motion.tween_property(active, "global_position", contact + Vector3.UP * HOVER_HEIGHT, 0.13).set_ease(Tween.EASE_OUT)


func _leave_ink(paper: Node3D, contact: Vector3, texture: Texture2D) -> void:
	var ink := Sprite3D.new()
	ink.name = "StampInk"
	ink.texture = texture
	ink.pixel_size = INK_PIXEL_SIZE
	ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	ink.rotation_degrees.x = -90.0
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paper.add_child(ink, true)
	ink.position = paper.to_local(contact) + Vector3.UP * 0.003


func _project(point: Vector2, surface: Plane) -> Vector3:
	return surface.intersects_ray(camera.project_ray_origin(point), camera.project_ray_normal(point))


func _hover_point(point: Vector2) -> Vector3:
	var visible_point := Vector2(point.x, maxf(point.y, WORKSPACE_TOP))
	var hit := _project(visible_point, Plane(Vector3.UP, DeskDocuments.DESKTOP_HEIGHT))
	return Vector3(clampf(hit.x, -1.76, 1.76), DeskDocuments.DESKTOP_HEIGHT + HOVER_HEIGHT, clampf(hit.z, 0.02, 0.84))


func _storage_point() -> Vector3:
	return Vector3(storage_x, DeskDocuments.DESKTOP_HEIGHT + STORAGE_HEIGHT, -0.72)
