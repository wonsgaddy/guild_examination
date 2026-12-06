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
@onready var evidence: EvidenceReview = $EvidenceReview

var _stack_order: Array[DeskProp] = []
var _held: DeskProp
var _cursor := Vector2.ZERO
var _screen_cursor := Vector2.ZERO
var _motion := DeskMotion.new()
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
	evidence.configure(_stack_order, view, room_view, inspection)
	desk_viewport.size_changed.connect(_invalidate_projection)
	get_viewport().size_changed.connect(_invalidate_projection)
	set_process(false)


func _invalidate_projection() -> void:
	_aim_point = Vector2.INF
	_back_point = Vector2.INF
	if is_instance_valid(_held):
		_motion.reset(_project(_cursor, _held.rest_y))
		set_process(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(_held):
		_motion.reset(_project(_cursor, _held.rest_y))
		_put_down(_held.is_stamp())
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and is_instance_valid(_held):
		_invalidate_projection()


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	var root_point: Vector2 = event.position
	_screen_cursor = root_point
	if evidence.active:
		evidence.set_pointer(root_point)
	if event is InputEventMouseMotion and not is_instance_valid(_held):
		return
	_cursor = view.get_global_transform_with_canvas().affine_inverse() * root_point
	_over_desk = view.get_global_rect().has_point(root_point) and not room_view.get_global_rect().has_point(root_point)
	if is_instance_valid(_held):
		set_process(true)
	# Observe release even when another UI element handled the mouse event.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_charge = -1.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("review_evidence"):
		_charge = -1.0
		evidence.toggle(_screen_cursor)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton or not event.pressed:
		return
	if not is_instance_valid(_held):
		_held = null
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if evidence.active and evidence.try_select(_screen_cursor):
				get_viewport().set_input_as_handled()
				return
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
	elif _held.is_stamp() and not evidence.active:
		if _over_desk and not _striking():
			_charge = 0.0
			set_process(true)


func _wheel(direction: int, amount: float) -> void:
	set_process(true)
	match _held.kind:
		DeskProp.Kind.CARD:
			if not _card_drop_pending:
				_card_roll_target = clampf(_card_roll_target + direction * amount * CARD_WHEEL_ANGLE, 0.0, PI)
		DeskProp.Kind.PAPER:
			_motion.reset(_project(_cursor, _held.rest_y))
			(_held.get_node("Flex") as PaperFlex).reset_flutter()
			inspection.inspect(_held, direction)
			desk_viewport.request_frame()


func _process(delta: float) -> void:
	var settling := is_instance_valid(_settle_motion) and _settle_motion.is_running()
	if _striking() or settling:
		desk_viewport.request_frame()
	if not is_instance_valid(_held):
		_held = null
		_card_drop_pending = false
		_charge = -1.0
		if not settling:
			set_process(false)
		return
	if _striking():
		return
	if inspection.visible:
		set_process(settling)
		return

	var previous_transform := _held.transform
	var card := _held.kind == DeskProp.Kind.CARD
	var flex := _held.get_node_or_null("Flex") as PaperFlex
	var profile: DeskMotionProfile = _held.motion_profile
	if card:
		_card_roll = lerpf(_card_roll, _card_roll_target, 1.0 - exp(-CARD_ROTATION_RESPONSE * delta))
		if absf(_card_roll - _card_roll_target) < 0.006:
			_card_roll = _card_roll_target
		if _card_drop_pending and is_equal_approx(_card_roll, _card_roll_target):
			_put_down()
			return

	var pointer := _card_drop_cursor if _card_drop_pending else _cursor
	var raw_target := _project(pointer, _held.rest_y)
	if _charge >= 0.0:
		if not _over_desk or evidence.active:
			_charge = -1.0
		else:
			_charge += delta
			if _charge >= STAMP_CHARGE_TIME:
				_charge = -1.0
				_strike()
				return

	var charge_ratio := clampf(_charge / STAMP_CHARGE_TIME, 0.0, 1.0)
	_motion.update(raw_target, delta, profile, 1.0 - smoothstep(0.0, 0.66, charge_ratio))
	var rest_pose := Basis.from_euler(Vector3(0, _held.rest_yaw, _card_roll if card else 0.0))
	var edge_gap := _boundary_gap(raw_target, _held.pose_bounds(rest_pose))
	var edge_weight := lerpf(0.34, 1.0, smoothstep(0.0, maxf(0.001, profile.edge_soft_range), edge_gap))
	var tilt := _motion.tilt * edge_weight
	var charge_shake := sin(_charge * 65.0) * 0.021 * charge_ratio
	var pose := Basis.from_euler(Vector3(tilt.x, 0, tilt.y + charge_shake)) * rest_pose
	var old_bend := flex.bend if flex else Vector2.ZERO
	if flex:
		flex.flutter(_motion.velocity, _motion.acceleration, profile, delta)
	var bend_margin := (absf(flex.bend.x) * 1.22 + absf(flex.bend.y)) if flex else 0.0
	var bounds := _held.pose_bounds(pose, bend_margin)
	var lift := profile.lift + 0.085 * charge_ratio
	var raised_aim := (lift + bounds.size.y * 0.5) * profile.aim_lift_fraction
	var aim := _project(pointer, _held.rest_y + raised_aim) if raised_aim > 0.0 else raw_target
	if profile.camera_pull != 0.0:
		var toward_camera := camera.global_basis.z
		aim += Vector2(toward_camera.x, toward_camera.z).normalized() * profile.camera_pull
	var next := _clamp_bounds(aim, bounds)
	var surface := _support_height(_held, next, bounds)
	var height := surface - bounds.position.y + lift
	next = _keep_face_visible(_held, next, bounds, height)
	height = _support_height(_held, next, bounds) - bounds.position.y + lift
	_target = next

	var response := 1.0 - exp(-delta * profile.follow_speed)
	var position_target := Vector3(next.x, height, next.y)
	var position_now := _held.position.lerp(position_target, response)
	if position_now.distance_squared_to(position_target) < 0.00000009:
		position_now = position_target
	var horizontal := _clamp_bounds(Vector2(position_now.x, position_now.z), bounds)
	# While rolling, enforce clearance using the full rotated shape, including the edge.
	var floor_clearance := _support_height(_held, horizontal, bounds) - bounds.position.y
	position_now.y = maxf(position_now.y, floor_clearance)
	_held.transform = Transform3D(pose.scaled_local(_held.model_scale), Vector3(horizontal.x, position_now.y, horizontal.y))
	var changed := not _held.transform.is_equal_approx(previous_transform) or (flex and flex.bend != old_bend)
	if changed:
		desk_viewport.request_frame()
	elif not settling and _charge < 0.0 and is_equal_approx(_card_roll, _card_roll_target) \
			and _motion.is_idle() and (not flex or flex.bend == Vector2.ZERO):
		set_process(false)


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
		_motion.reset(_project(_cursor, _held.rest_y))
		var flex := _held.get_node_or_null("Flex") as PaperFlex
		if flex:
			flex.reset_flutter()
		_resettle()


func _lift_height(item: DeskProp) -> float:
	return item.motion_profile.lift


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


func _clamp_bounds(center: Vector2, bounds: AABB) -> Vector2:
	return center.clamp(TABLE.position - Vector2(bounds.position.x, bounds.position.z),
		TABLE.end - Vector2(bounds.end.x, bounds.end.z))


func _boundary_gap(center: Vector2, bounds: AABB) -> float:
	var clamped := _clamp_bounds(center, bounds)
	var footprint := Rect2(clamped + Vector2(bounds.position.x, bounds.position.z),
		Vector2(bounds.size.x, bounds.size.z))
	var gap := (footprint.position - TABLE.position).min(TABLE.end - footprint.end)
	return minf(gap.x, gap.y)


func _keep_face_visible(item: DeskProp, center: Vector2, bounds: AABB, height: float) -> Vector2:
	if not item.is_stamp():
		var visible_back := _visible_back_at(height + bounds.end.y + 0.018)
		center.y = maxf(center.y, visible_back - bounds.position.z)
	return _clamp_bounds(center, bounds)


func _constrain(item: DeskProp, center: Vector2, height := 0.0) -> Vector2:
	var bounds := item.pose_bounds(Basis.from_euler(item.resting_rotation()))
	return _keep_face_visible(item, center, bounds, height) if height > 0.0 else _clamp_bounds(center, bounds)


func _support_height(item: DeskProp, center: Vector2, bounds := AABB()) -> float:
	var height := item.rest_y
	var footprint := item.footprint(center) if bounds == AABB() else Rect2(
		center + Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	for prop in _stack_order:
		if is_instance_valid(prop) and prop != item and footprint.intersects(prop.footprint(prop.rest_center)):
			height = maxf(height, prop.position.y + prop.top_offset() + 0.001)
	return height


func _put_down(return_home := false) -> void:
	set_process(true)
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
	_motion.reset(Vector2.ZERO)
	_card_roll = 0.0
	_card_roll_target = 0.0
	_charge = -1.0
	if return_home:
		prop.rest_center = Vector2(prop.home_position.x, prop.home_position.z)
	elif inspection.visible or prop.motion_profile.aim_lift_fraction > 0.0:
		prop.rest_center = _constrain(prop, _target)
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
		var start := prop.position
		var start_pose := prop.quaternion
		var level_pose := Basis.from_euler(prop.resting_rotation()).get_rotation_quaternion()
		_settle_motion.tween_method(_settle_prop.bind(prop, start, landing, start_pose, level_pose), 0.0, 1.0, 0.21)
	if placed and placed.kind == DeskProp.Kind.PAPER:
		var flex := placed.get_node("Flex") as PaperFlex
		flex.reset_flutter()
		_settle_motion.tween_method(flex.set_bend, flex.bend, Vector2.ZERO, 0.13)
	_settle_motion.finished.connect(desk_viewport.request_frame)


func _settle_prop(weight: float, prop: DeskProp, start: Vector3, landing: Vector3,
		start_pose: Quaternion, level_pose: Quaternion) -> void:
	if not is_instance_valid(prop):
		return
	var pose := Basis(start_pose.slerp(level_pose, weight))
	var point := start.lerp(landing, weight)
	var flex := prop.get_node_or_null("Flex") as PaperFlex
	var margin := absf(flex.bend.x) * 1.22 + absf(flex.bend.y) if flex else 0.0
	var bounds := prop.pose_bounds(pose, margin)
	var center := _clamp_bounds(Vector2(point.x, point.z), bounds)
	point.y = maxf(point.y, prop.rest_y - bounds.position.y)
	prop.transform = Transform3D(pose.scaled_local(prop.model_scale), Vector3(center.x, point.y, center.y))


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

	var normal := Vector3.UP
	if document:
		normal = document.global_basis.y.normalized() * (-1.0 if document.back_up else 1.0)
	var level_pose := Quaternion(Vector3.UP, normal) * Quaternion(Vector3.UP, stamp.rest_yaw)
	var contact_bounds := stamp.pose_bounds(Basis(level_pose))
	var safe := _clamp_bounds(Vector2(contact.x, contact.z), contact_bounds)
	contact.x = safe.x
	contact.z = safe.y
	if document:
		document_hit = document.to_local(contact)
		document_hit.y = 0.0 if document.back_up else document.dimensions.y
		contact = document.to_global(document_hit)
	_motion.reset(_project(_cursor, stamp.rest_y))
	desk_viewport.request_frame()
	_strike_motion = create_tween().set_trans(Tween.TRANS_QUAD)
	_strike_motion.finished.connect(desk_viewport.request_frame)
	_strike_motion.tween_method(
		_settle_prop.bind(stamp, stamp.position, contact, stamp.quaternion, level_pose),
		0.0, 1.0, 0.10).set_ease(Tween.EASE_IN)
	if document:
		_strike_motion.tween_callback(_leave_ink.bind(document, document_hit, texture))
	_strike_motion.tween_interval(0.045)
	_strike_motion.tween_method(
		_settle_prop.bind(stamp, contact, contact + Vector3.UP * _lift_height(stamp), level_pose, level_pose),
		0.0, 1.0, 0.15).set_ease(Tween.EASE_OUT)


func _leave_ink(document: DeskProp, local: Vector3, texture: Texture2D) -> void:
	if not is_instance_valid(document) or document.is_queued_for_deletion():
		return
	var face := document.get_node_or_null("Face") as DeskDocumentFace
	if face:
		face.stamp(local, texture)


func _striking() -> bool:
	return is_instance_valid(_strike_motion) and _strike_motion.is_running()
