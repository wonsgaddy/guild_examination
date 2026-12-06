class_name DeskProp
extends Node3D

enum Kind { PAPER, CARD, APPROVAL, REJECTION }

@export var kind: Kind
@export var dimensions: Vector3 = Vector3(0.2, 0.01, 0.15)

@onready var home_position := position
@onready var rest_center := Vector2(position.x, position.z)
@onready var rest_y := position.y
@onready var rest_yaw := rotation.y


func is_stamp() -> bool:
	return kind == Kind.APPROVAL or kind == Kind.REJECTION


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
	var flat := Vector2(dimensions.x * scale.x, dimensions.z * scale.z) * 0.5
	var extent := flat * absf(cos(rest_yaw)) + Vector2(flat.y, flat.x) * absf(sin(rest_yaw))
	return Rect2(center - extent, extent * 2.0)


func print_point(origin: Vector3, direction: Vector3, ink_size: Vector2) -> Variant:
	var face := Plane(global_basis.y.normalized(), to_global(Vector3.UP * dimensions.y))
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
