class_name DeskDocuments
extends Node3D

const DESKTOP_HEIGHT := 1.91875
# Keep documents on the visible tabletop below the conversation panels.
const DRAG_AREA_MIN := Vector2(-1.76, -0.055)
const DRAG_AREA_MAX := Vector2(1.76, 0.84)
const LIFT := 0.13
const STACK_GAP := 0.005

@onready var camera: Camera3D = $"../DeskCamera"

var papers: Array[Node3D] = []
var rest_centers: Dictionary[Node3D, Vector2] = {}
var rest_angles: Dictionary[Node3D, float] = {}
var held: Node3D
var grab_offset := Vector2.ZERO
var target := Vector2.ZERO
var previous_target := Vector2.ZERO
var tilt := Vector3.ZERO


func _ready() -> void:
	for child in get_children():
		var paper := child as Node3D
		papers.append(paper)
		rest_angles[paper] = paper.rotation.y
		rest_centers[paper] = _surface_point(paper.position)
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		held = null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_pick_up(event.position)
		if held:
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not held:
		return
	# A held document follows the mouse even over a panel that normally handles clicks.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		held = null
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			held = null
			return
		var hit := _project_mouse(event.position, Plane(Vector3.UP, DESKTOP_HEIGHT + LIFT))
		target = _surface_point(hit) + grab_offset
		get_viewport().set_input_as_handled()

func paper_at(mouse: Vector2) -> Node3D:
	var selected: Node3D
	var ray_origin := camera.project_ray_origin(mouse)
	var ray_direction := camera.project_ray_normal(mouse)
	var nearest := INF
	for paper in papers:
		var surface := Plane(paper.global_basis.y.normalized(), paper.global_position)
		var hit: Variant = surface.intersects_ray(ray_origin, ray_direction)
		if hit == null:
			continue
		var local_hit := paper.to_local(hit)
		var half_size := _paper_size(paper) * 0.5
		if absf(local_hit.x) > half_size.x or absf(local_hit.z) > half_size.y:
			continue
		var distance := ray_origin.distance_squared_to(hit)
		if distance < nearest:
			nearest = distance
			selected = paper
	return selected


func _pick_up(mouse: Vector2) -> void:
	held = paper_at(mouse)
	if not held:
		return

	papers.erase(held)
	papers.append(held)
	target = _surface_point(held.global_position)
	previous_target = target
	var lifted_hit := _project_mouse(mouse, Plane(Vector3.UP, DESKTOP_HEIGHT + LIFT))
	grab_offset = target - _surface_point(lifted_hit)
	tilt = Vector3.ZERO
	set_process(true)


func _process(delta: float) -> void:
	var movement := target - previous_target
	previous_target = target
	var follow := 1.0 - exp(-23.0 * delta)
	var ease := 1.0 - exp(-14.0 * delta)
	var desired_tilt := Vector3(
		clampf(movement.y * 1.1, -0.08, 0.08) - 0.055,
		clampf(movement.x * 0.5, -0.04, 0.04),
		clampf(-movement.x, -0.10, 0.10)
	)
	tilt = tilt.lerp(desired_tilt, ease)
	var moving := held != null

	for index in papers.size():
		var paper := papers[index]
		var rest_height := DESKTOP_HEIGHT + 0.006 + index * STACK_GAP
		var center := rest_centers[paper]
		var destination := Vector3(center.x, rest_height, center.y)
		var orientation := Vector3(0.0, rest_angles[paper], 0.0)
		if paper == held:
			var half_size := _paper_size(paper) * 0.5
			var yaw := absf(rest_angles[paper]) + 0.04
			var margin := half_size * cos(yaw) + Vector2(half_size.y, half_size.x) * sin(yaw)
			var constrained := target.clamp(DRAG_AREA_MIN + margin, DRAG_AREA_MAX - margin)
			rest_centers[paper] = constrained
			destination = Vector3(constrained.x, rest_height + LIFT, constrained.y)
			orientation += tilt

		paper.position = paper.position.lerp(destination, follow)
		paper.rotation = paper.rotation.lerp(orientation, ease)
		if paper.position.distance_squared_to(destination) > 0.0000001 or paper.rotation.distance_squared_to(orientation) > 0.0000001:
			moving = true
		else:
			paper.position = destination
			paper.rotation = orientation

	if not moving:
		set_process(false)


func _project_mouse(mouse: Vector2, plane: Plane) -> Vector3:
	return plane.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))


func _surface_point(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _paper_size(paper: Node3D) -> Vector2:
	var surface := paper.get_node("PaperSurface") as MeshInstance3D
	return (surface.mesh as PlaneMesh).size
