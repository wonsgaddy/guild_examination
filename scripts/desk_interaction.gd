extends Control

const TABLE := Rect2(-0.78, -0.265, 1.56, 0.635)
const STAMP_CHARGE_TIME := 0.46
const CARD_WHEEL_ANGLE := PI / 12.0
const CARD_ROTATION_RESPONSE := 23.0
const INK_PIXEL_SIZE := DocumentInk.TEXEL_SIZE * 2.0
const APPROVAL_INK := preload("res://assets/approval_imprint.png")
const REJECTION_INK := preload("res://assets/rejection_imprint.png")

@onready var view: SubViewportContainer = $DeskView
@onready var room_view: Control = $RoomView
@onready var desk_viewport: OnDemandViewport = $DeskView/DeskViewport
@onready var camera: Camera3D = $DeskView/DeskViewport/Desk/DeskCamera
@onready var desk: Node3D = $DeskView/DeskViewport/Desk
@onready var inspection: PaperInspection = $PaperInspection

var _stack_order: Array[DeskProp] = []
var _held: DeskProp
var _cursor := Vector2.ZERO
var _over_desk := false
var _aim_point := Vector2.INF
var _aim_origin := Vector3.ZERO
var _aim_direction := Vector3.ZERO
var _back_point := Vector2.INF
var _back_origin := Vector3.ZERO
var _back_direction := Vector3.ZERO
var _target := Vector2.ZERO
var _charge := -1.0
var _card_roll := 0.0
var _card_roll_target := 0.0
var _card_drop_pending := false
var _card_drop_cursor := Vector2.ZERO
var _strike_motion: Tween
var _settle_motion: Tween


func _ready() -> void:
	for group_path in ["Documents", "Stamps"]:
		for item: DeskProp in desk.get_node(group_path).get_children():
			_stack_order.append(item)
	desk_viewport.size_changed.connect(_invalidate_projection)
	set_process(false)


func _invalidate_projection() -> void:
	_aim_point = Vector2.INF
	_back_point = Vector2.INF


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(_held):
		_put_down(_held.is_stamp())


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	if event is InputEventMouseMotion and not is_instance_valid(_held):
		return
	var root_point: Vector2 = event.position
	_cursor = view.get_global_transform_with_canvas().affine_inverse() * root_point
	_over_desk = view.get_global_rect().has_point(root_point) and not room_view.get_global_rect().has_point(root_point)
	# Observe release even when another UI element handled the mouse event.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_charge = -1.0


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if not is_instance_valid(_held):
		_held = null
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_left_press()
		MOUSE_BUTTON_RIGHT:
			if _held:
				_put_down(_held.is_stamp())
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if _held:
				var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				_wheel(direction, event.factor if event.factor > 0.0 else 1.0)


func _left_press() -> void:
	if not _held:
		if _over_desk:
			_pick_up()
	elif _held.is_stamp():
		if _over_desk and not _striking():
			_charge = 0.0
	else:
		_put_down()


func _wheel(direction: int, amount: float) -> void:
	match _held.kind:
		DeskProp.Kind.CARD:
			if not _card_drop_pending:
				_card_roll_target = clampf(_card_roll_target + direction * amount * CARD_WHEEL_ANGLE, 0.0, PI)
		DeskProp.Kind.PAPER:
			inspection.inspect(_held, direction)
			desk_viewport.request_frame()


func _process(delta: float) -> void:
	if _striking() or (is_instance_valid(_settle_motion) and _settle_motion.is_running()):
		desk_viewport.request_frame()
	if not is_instance_valid(_held):
		_held = null
		_card_drop_pending = false
		_charge = -1.0
		if not is_instance_valid(_settle_motion) or not _settle_motion.is_running():
			set_process(false)
		return
	if inspection.visible or _striking():
		return

	var previous_transform := _held.transform
	var card := _held.kind == DeskProp.Kind.CARD
	if card:
		_card_roll = lerpf(_card_roll, _card_roll_target, 1.0 - exp(-CARD_ROTATION_RESPONSE * delta))
		if absf(_card_roll - _card_roll_target) < 0.006:
			_card_roll = _card_roll_target
		if _card_drop_pending and is_equal_approx(_card_roll, _card_roll_target):
			_held.rotation = _held.resting_rotation()
			_put_down()
			return
	var pointer := _card_drop_cursor if _card_drop_pending else _cursor
	var next := _constrain(_held, _project(pointer, _held.rest_y))
	if _charge >= 0.0:
		if not _over_desk:
			_charge = -1.0
		else:
			_charge += delta
			if _charge >= STAMP_CHARGE_TIME:
				_charge = -1.0
				_strike()
				return

	var charge_ratio := clampf(_charge / STAMP_CHARGE_TIME, 0.0, 1.0)
	var lift := _lift_height(_held) + 0.085 * charge_ratio
	var flip_clearance := absf(sin(_card_roll)) * _held.dimensions.x * _held.scale.x * 0.5 if card else 0.0
	lift += flip_clearance
	var height := _support_height(_held, next) + lift
	var visible_target := _constrain(_held, next, height, flip_clearance)
	if next != visible_target:
		next = visible_target
		height = _support_height(_held, next) + lift
	var movement := next - _target
	_target = next
	var paper := _held.kind == DeskProp.Kind.PAPER
	var response := 1.0 - exp(-delta * (17.0 if paper else 26.0))
	_held.position = _held.position.lerp(Vector3(next.x, height, next.y), response)
	if card:
		_held.position.y = maxf(_held.position.y, height - 0.016)
		_held.rotation = Vector3(0, _held.rest_yaw, _card_roll)
		if not _held.transform.is_equal_approx(previous_transform):
			desk_viewport.request_frame()
		return

	if paper:
		(_held.get_node("Flex") as PaperFlex).flutter(movement, delta)
	var bend_limit := 0.065 if paper else 0.023
	var pitch := clampf(movement.y * 3.0, -bend_limit, bend_limit)
	var roll := clampf(-movement.x * 3.0, -bend_limit, bend_limit)
	if charge_ratio > 0.0:
		roll += sin(_charge * 65.0) * 0.032 * charge_ratio
	_held.rotation = _held.rotation.lerp(Vector3(pitch, _held.rest_yaw, roll), response)
	if paper or not _held.transform.is_equal_approx(previous_transform):
		desk_viewport.request_frame()


func _pick_up() -> void:
	_cache_aim_ray(_cursor)
	var origin := _aim_origin
	var direction := _aim_direction
	var nearest := INF
	for item in _stack_order:
		if not is_instance_valid(item):
			continue
		var distance := item.hit_distance(origin, direction)
		if distance < nearest:
			_held = item
			nearest = distance
	if _held:
		_target = _held.rest_center
		_card_roll = _held.resting_rotation().z
		_card_roll_target = _card_roll
		_resettle()


func _lift_height(item: DeskProp) -> float:
	if item.is_stamp():
		return 0.083
	return 0.045 if item.kind == DeskProp.Kind.PAPER else 0.037


func _cache_aim_ray(point: Vector2) -> void:
	var limit := Vector2(desk_viewport.get_visible_rect().size) - Vector2.ONE
	var local := point.clamp(Vector2.ZERO, limit)
	if local != _aim_point:
		_aim_point = local
		_aim_origin = camera.project_ray_origin(local)
		_aim_direction = camera.project_ray_normal(local)


func _project(point: Vector2, height: float) -> Vector2:
	_cache_aim_ray(point)
	var hit: Vector3 = Plane(Vector3.UP, height).intersects_ray(_aim_origin, _aim_direction)
	return Vector2(hit.x, hit.z)


func _visible_back_at(height: float) -> float:
	var top := room_view.get_global_rect().end.y - view.get_global_rect().position.y
	var point := Vector2(view.size.x * 0.5, top + 6.0)
	if point != _back_point:
		_back_point = point
		_back_origin = camera.project_ray_origin(point)
		_back_direction = camera.project_ray_normal(point)
	var hit: Vector3 = Plane(Vector3.UP, height).intersects_ray(_back_origin, _back_direction)
	return hit.z


func _constrain(item: DeskProp, center: Vector2, height := 0.0, flip_clearance := 0.0) -> Vector2:
	var extent := item.footprint(Vector2.ZERO).size * 0.5
	var first := TABLE.position + extent
	var last := TABLE.end - extent
	if height > 0.0 and not item.is_stamp():
		# Reserve room for the lifted, tilted face below the upper character viewport.
		var face_y := height + flip_clearance + item.dimensions.y * item.scale.y + 0.022
		var visible_back := _visible_back_at(face_y)
		first.y = clampf(visible_back + extent.y, first.y, last.y)
	return center.clamp(first, last)


func _support_height(item: DeskProp, center: Vector2) -> float:
	var height := item.rest_y
	var footprint := item.footprint(center)
	for prop in _stack_order:
		if is_instance_valid(prop) and prop != item and footprint.intersects(prop.footprint(prop.rest_center)):
			height = maxf(height, prop.position.y + prop.top_offset() + 0.001)
	return height + item.bottom_offset()


func _put_down(return_home := false) -> void:
	if _held.kind == DeskProp.Kind.CARD:
		if not _card_drop_pending:
			_held.back_up = _card_roll >= PI * 0.5
			_card_roll_target = _held.resting_rotation().z
		if not is_equal_approx(_card_roll, _card_roll_target):
			if not _card_drop_pending:
				_card_drop_cursor = _cursor
				_card_drop_pending = true
			return
	var pointer := _card_drop_cursor if _card_drop_pending else _cursor
	_card_drop_pending = false
	if _striking():
		_strike_motion.kill()
	var prop := _held
	_held = null
	_charge = -1.0
	if return_home:
		prop.rest_center = Vector2(prop.home_position.x, prop.home_position.z)
	elif inspection.visible:
		prop.rest_center = _target
	else:
		var landing := _constrain(prop, _project(pointer, prop.rest_y))
		prop.rest_center = _constrain(prop, landing, _support_height(prop, landing))

	if inspection.visible:
		inspection.close()
	_stack_order.erase(prop)
	if return_home:
		_stack_order.push_front(prop)
	else:
		_stack_order.append(prop)
	_resettle(prop)


func _resettle(placed: DeskProp = null) -> void:
	set_process(true)
	desk_viewport.request_frame()
	if is_instance_valid(_settle_motion):
		_settle_motion.kill()
	_settle_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var heights: Dictionary[DeskProp, float] = {}
	for prop in _stack_order:
		if not is_instance_valid(prop) or prop == _held:
			continue
		var height := prop.rest_y
		var footprint := prop.footprint(prop.rest_center)
		for support in heights:
			if footprint.intersects(support.footprint(support.rest_center)):
				height = maxf(height, heights[support] + support.top_offset() + 0.001)
		height += prop.bottom_offset()
		heights[prop] = height
		var landing := Vector3(prop.rest_center.x, height, prop.rest_center.y)
		_settle_motion.tween_property(prop, "position", landing, 0.21)
		_settle_motion.tween_property(prop, "rotation", prop.resting_rotation(), 0.17)
	if placed and placed.kind == DeskProp.Kind.PAPER:
		var flex := placed.get_node("Flex") as PaperFlex
		_settle_motion.tween_method(flex.set_bend, flex.bend, Vector2.ZERO, 0.13)
	_settle_motion.finished.connect(desk_viewport.request_frame)


func _strike() -> void:
	var stamp := _held
	var target := _constrain(stamp, _project(_cursor, stamp.rest_y))
	var texture := APPROVAL_INK if stamp.kind == DeskProp.Kind.APPROVAL else REJECTION_INK
	_cache_aim_ray(_cursor)
	var origin := _aim_origin
	var direction := _aim_direction
	var contact := Vector3(target.x, _support_height(stamp, target), target.y)
	var document: DeskProp
	var document_hit := Vector3.ZERO
	var nearest := INF
	for item in _stack_order:
		if not is_instance_valid(item) or item.is_stamp():
			continue
		var hit: Variant = item.print_point(origin, direction, texture.get_size() * INK_PIXEL_SIZE)
		if hit == null:
			continue
		var point := item.to_global(hit)
		var distance := origin.distance_squared_to(point)
		if distance < nearest:
			nearest = distance
			document = item
			document_hit = hit
			contact = point

	desk_viewport.request_frame()
	_strike_motion = create_tween().set_trans(Tween.TRANS_QUAD)
	_strike_motion.finished.connect(desk_viewport.request_frame)
	_strike_motion.tween_property(stamp, "position", contact, 0.10).set_ease(Tween.EASE_IN)
	if document:
		_strike_motion.tween_callback(_leave_ink.bind(document, document_hit, texture))
	_strike_motion.tween_interval(0.045)
	_strike_motion.tween_property(stamp, "position", contact + Vector3.UP * _lift_height(stamp), 0.15).set_ease(Tween.EASE_OUT)


func _leave_ink(document: DeskProp, local: Vector3, texture: Texture2D) -> void:
	if not is_instance_valid(document) or document.is_queued_for_deletion():
		return
	var face := document.get_node_or_null("Face") as DeskDocumentFace
	if face:
		face.stamp(local, texture)


func _striking() -> bool:
	return is_instance_valid(_strike_motion) and _strike_motion.is_running()
