class_name PaperFlex
extends Node

const SHADER := preload("res://materials/paper_flex.gdshader")

var bend := Vector2.ZERO
var _phase := 0.0
var _bend_speed := Vector2.ZERO
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	var paper := get_parent() as Node3D
	for mesh: MeshInstance3D in paper.find_children("*", "MeshInstance3D", true, false):
		var surface := mesh.get_active_material(0) as StandardMaterial3D
		_apply(mesh, surface.albedo_texture)


func flutter(velocity: Vector2, acceleration: Vector2, settings: DeskMotionProfile, delta: float) -> void:
	var speed := velocity.length()
	var gust := smoothstep(0.45, settings.speed_limit, speed)
	_phase = fposmod(_phase + delta * (11.0 + speed * 8.0) * gust, TAU)
	var drag := velocity * 0.005 + acceleration * 0.00035
	var desired := Vector2(-drag.y, drag.x) + Vector2(sin(_phase), cos(_phase)) * gust * settings.flutter_strength
	desired = desired.limit_length(settings.max_bend)
	var tick := minf(delta, 0.20)
	var count := maxi(1, ceili(tick * 120.0))
	var step := tick / count
	var next := bend
	var spring := settings.bend_recovery
	for i in count:
		_bend_speed += ((desired - next) * spring * spring - _bend_speed * spring * 1.14) * step
		next = (next + _bend_speed * step).limit_length(settings.max_bend)
	if desired.length_squared() < 0.00000001 and next.length_squared() < 0.00000001 and _bend_speed.length_squared() < 0.00000025:
		next = Vector2.ZERO
		reset_flutter()
	set_bend(next)


func reset_flutter() -> void:
	_bend_speed = Vector2.ZERO
	_phase = 0.0


func deform_point(point: Vector3) -> Vector3:
	var span := point.z / 0.20
	var side := point.x / 0.147
	point.y += bend.x * (span * span + 0.22 * side * side) + bend.y * side * span
	return point


func set_bend(amount: Vector2) -> void:
	if amount == bend:
		return
	bend = amount
	for material in _materials:
		material.set_shader_parameter("bend", bend)


func add_ink(layer: MeshInstance3D, texture: Texture2D) -> void:
	_apply(layer, texture, true)


func remove_ink(layer: MeshInstance3D) -> void:
	_materials.erase(layer.material_override)


func _apply(surface: GeometryInstance3D, texture: Texture2D, ink := false) -> void:
	var paper := get_parent() as Node3D
	var local := paper.global_transform.affine_inverse() * surface.global_transform
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("paper_texture", texture)
	material.set_shader_parameter("paper_from_mesh", local)
	material.set_shader_parameter("mesh_from_paper", local.affine_inverse())
	material.set_shader_parameter("ink", ink)
	material.set_shader_parameter("bend", bend)
	surface.material_override = material
	_materials.append(material)
