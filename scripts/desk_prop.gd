class_name DeskProp
extends Node3D

enum Kind { PAPER, CARD, APPROVAL, REJECTION }

@export var kind: Kind
@export var dimensions: Vector3 = Vector3(0.2, 0.01, 0.15)
@export var motion_profile := DeskMotionProfile.new()

var back_up := false
var _footprint_dimensions := Vector3.ZERO
var _footprint_scale := Vector2.ZERO
var _footprint_yaw := INF
var _half_footprint := Vector2.ZERO

@onready var home_position := position
@onready var model_scale := scale
@onready var rest_center := Vector2(position.x, position.z)
@onready var rest_y := position.y
@onready var rest_yaw := rotation.y


func is_stamp() -> bool:
	return kind == Kind.APPROVAL or kind == Kind.REJECTION


func resting_rotation() -> Vector3:
	return Vector3(0, rest_yaw, PI if back_up else 0.0)


func bottom_offset() -> float:
	return (dimensions.y + 0.004) * scale.y if back_up else 0.0


func top_offset() -> float:
	return 0.0 if back_up else dimensions.y * scale.y


func pose_bounds(pose: Basis, bend_margin := 0.0) -> AABB:
	var half := Vector2(dimensions.x, dimensions.z) * 0.5
	var local := AABB(Vector3(-half.x, -bend_margin, -half.y),
		Vector3(dimensions.x, dimensions.y + bend_margin * 2.0, dimensions.z))
	return Transform3D(pose.scaled_local(model_scale), Vector3.ZERO) * local


func hit_distance(origin: Vector3, direction: Vector3) -> float:
	var local_origin := to_local(origin)
	var local_direction := global_basis.inverse() * direction
	var half := dimensions * 0.5
	var bounds := AABB(
		Vector3(-half.x, -0.006, -half.z),
		Vector3(dimensions.x, dimensions.y + 0.012, dimensions.z)
	)
	var hit: Variant = bounds.intersects_ray(local_origin, local_direction)
	if hit == null:
		return INF
	return origin.distance_squared_to(to_global(hit))


func footprint(center: Vector2) -> Rect2:
	var ground_scale := Vector2(scale.x, scale.z)
	if dimensions != _footprint_dimensions or ground_scale != _footprint_scale or rest_yaw != _footprint_yaw:
		_footprint_dimensions = dimensions
		_footprint_scale = ground_scale
		_footprint_yaw = rest_yaw
		var flat := Vector2(dimensions.x, dimensions.z) * ground_scale * 0.5
		_half_footprint = flat * absf(cos(rest_yaw)) + Vector2(flat.y, flat.x) * absf(sin(rest_yaw))
	return Rect2(center - _half_footprint, _half_footprint * 2.0)


func print_point(origin: Vector3, direction: Vector3, ink_size: Vector2) -> Variant:
	var face_height := 0.0 if back_up else dimensions.y
	var face := Plane(global_basis.y.normalized(), to_global(Vector3.UP * face_height))
	var hit: Variant = face.intersects_ray(origin, direction)
	if hit == null:
		return null
	var local := to_local(hit)
	var half := Vector2(dimensions.x, dimensions.z) * 0.5
	if absf(local.x) > half.x or absf(local.z) > half.y:
		return null
	var room := half - ink_size * 0.5 - Vector2(0.008, 0.008)
	local.x = clampf(local.x, -room.x, room.x)
	local.z = clampf(local.z, -room.y, room.y)
	return local
