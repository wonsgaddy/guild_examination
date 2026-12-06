extends Control

const HOLD_SECONDS := 0.18
const TABLE := Rect2(-0.78, -0.265, 1.56, 0.635)
const INK_PIXEL_SIZE := 0.00113
const APPROVAL_INK := preload("res://assets/approval_imprint.png")
const REJECTION_INK := preload("res://assets/rejection_imprint.png")

@onready var view: SubViewportContainer = $DeskView
@onready var room_view: Control = $RoomView
@onready var camera: Camera3D = $DeskView/DeskViewport/Desk/DeskCamera
@onready var desk: Node3D = $DeskView/DeskViewport/Desk

var _props: Array[DeskProp] = []
var _candidate: DeskProp
var _held: DeskProp
var _hold_time := 0.0
var _cursor := Vector2.ZERO
var _press_position := Vector2.ZERO
var _grab_offset := Vector2.ZERO
var _last_free := Vector2.ZERO
var _previous_target := Vector2.ZERO
var _stamp_ready := false
var _motion: Tween


func _ready() -> void:
	for group_path in ["Documents", "Stamps"]:
		for item: DeskProp in desk.get_node(group_path).get_children():
			_props.append(item)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_candidate = null
		if _held:
			_put_down()


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	var root_point: Vector2 = event.position
	_cursor = view.get_global_transform_with_canvas().affine_inverse() * root_point
	if not event is InputEventMouseButton:
		return
	var over_desk := view.get_global_rect().has_point(root_point) and not room_view.get_global_rect().has_point(root_point)
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and _held:
		_put_down()
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _held:
				if _stamp_ready and over_desk and not _animating():
					_strike()
			elif over_desk and not _animating():
				_candidate = _pick()
				_press_position = _cursor
				_hold_time = 0.0
		else:
			_candidate = null
			if _held and not _stamp_ready:
				if _held.is_stamp():
					_stamp_ready = true
					_grab_offset = Vector2.ZERO
				else:
					_put_down()


func _process(delta: float) -> void:
	if _candidate:
		_hold_time += delta
		if _hold_time >= HOLD_SECONDS:
			_lift()

	if not _held or _animating():
		return

	var surface := _held.rest_y + _lift_height(_held)
	var aim := _project(_cursor, surface)
	if _stamp_ready:
		aim = _project(_cursor, _held.rest_y)
	var target := _constrain(_held, aim + _grab_offset)
	var step_delta := target - _previous_target
	_previous_target = target
	if _can_rest(_held, target):
		_last_free = target

	var paper := _held.kind == DeskProp.Kind.PAPER
	var bend := 0.065 if paper else 0.023
	if paper:
		(_held.get_node("Flex") as PaperFlex).flutter(step_delta, delta)
	var tilt := Vector3(
		clampf(step_delta.y * 3.0, -bend, bend) - (0.022 if paper else 0.0),
		_held.rest_yaw,
		clampf(-step_delta.x * 3.0, -bend, bend)
	)
	var response := 1.0 - exp(-delta * (17.0 if paper else 26.0))
	_held.position = _held.position.lerp(Vector3(target.x, surface, target.y), response)
	_held.rotation = _held.rotation.lerp(tilt, response)


func _pick() -> DeskProp:
	var origin := camera.project_ray_origin(_cursor)
	var direction := camera.project_ray_normal(_cursor)
	var nearest := INF
	var selected: DeskProp
	for item in _props:
		var distance := item.hit_distance(origin, direction)
		if distance < nearest:
			selected = item
			nearest = distance
	return selected


func _lift() -> void:
	_held = _candidate
	_candidate = null
	_stamp_ready = false
	_last_free = Vector2(_held.position.x, _held.position.z)
	_previous_target = _last_free
	_grab_offset = _last_free - _project(_press_position, _held.rest_y + _lift_height(_held))


func _lift_height(item: DeskProp) -> float:
	if item.is_stamp():
		return 0.083
	return 0.045 if item.kind == DeskProp.Kind.PAPER else 0.037


func _project(point: Vector2, height: float) -> Vector2:
	var limit := Vector2(camera.get_viewport().get_visible_rect().size) - Vector2.ONE
	var local := point.clamp(Vector2.ZERO, limit)
	var ray := camera.project_ray_normal(local)
	var origin := camera.project_ray_origin(local)
	var hit: Vector3 = Plane(Vector3.UP, height).intersects_ray(origin, ray)
	return Vector2(hit.x, hit.z)


func _constrain(item: DeskProp, center: Vector2) -> Vector2:
	var extent := item.footprint(Vector2.ZERO).size * 0.5
	return center.clamp(TABLE.position + extent, TABLE.end - extent)


func _can_rest(item: DeskProp, center: Vector2) -> bool:
	var rect := item.footprint(center).grow(0.004)
	for other in _props:
		if other != item and rect.intersects(other.footprint(Vector2(other.position.x, other.position.z))):
			return false
	return true


func _put_down() -> void:
	if _animating():
		_motion.kill()
	var prop := _held
	var location := Vector3(_last_free.x, prop.rest_y, _last_free.y)
	_held = null
	_stamp_ready = false
	_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(prop, "position", location, 0.19)
	_motion.tween_property(prop, "rotation", Vector3(0.0, prop.rest_yaw, 0.0), 0.16)
	if prop.kind == DeskProp.Kind.PAPER:
		var flex := prop.get_node("Flex") as PaperFlex
		_motion.tween_method(flex.set_bend, flex.bend, Vector2.ZERO, 0.13)


func _strike() -> void:
	var target := _project(_cursor, _held.rest_y)
	if not TABLE.has_point(target):
		return
	var stamp := _held
	var texture := APPROVAL_INK if stamp.kind == DeskProp.Kind.APPROVAL else REJECTION_INK
	var origin := camera.project_ray_origin(_cursor)
	var direction := camera.project_ray_normal(_cursor)
	var contact := Vector3(target.x, stamp.rest_y, target.y)
	var document: DeskProp
	var document_hit := Vector3.ZERO
	for item in _props:
		if not item.is_stamp():
			var hit: Variant = item.print_point(origin, direction, texture.get_size() * INK_PIXEL_SIZE)
			if hit != null:
				document = item
				document_hit = hit
				contact = item.to_global(document_hit)
				break

	_motion = create_tween().set_trans(Tween.TRANS_QUAD)
	_motion.tween_property(stamp, "position", contact, 0.10).set_ease(Tween.EASE_IN)
	if document:
		_motion.tween_callback(_leave_ink.bind(document, document_hit, texture))
	_motion.tween_interval(0.045)
	_motion.tween_property(stamp, "position", contact + Vector3.UP * _lift_height(stamp), 0.15).set_ease(Tween.EASE_OUT)


func _leave_ink(document: DeskProp, local: Vector3, texture: Texture2D) -> void:
	var ink := Sprite3D.new()
	ink.name = "InkMark"
	ink.texture = texture
	ink.pixel_size = INK_PIXEL_SIZE
	ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	ink.rotation_degrees.x = -90.0
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.position = local + Vector3.UP * 0.0016
	document.add_child(ink, true)
	if document.kind == DeskProp.Kind.PAPER:
		(document.get_node("Flex") as PaperFlex).add_ink(ink)


func _animating() -> bool:
	return is_instance_valid(_motion) and _motion.is_running()
