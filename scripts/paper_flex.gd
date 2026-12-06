class_name PaperFlex
extends Node

const SHADER := preload("res://materials/paper_flex.gdshader")

var bend := Vector2.ZERO
var _phase := 0.0
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	var paper := get_parent() as Node3D
	for mesh: MeshInstance3D in paper.find_children("*", "MeshInstance3D", true, false):
		var surface := mesh.get_active_material(0) as StandardMaterial3D
		_apply(mesh, surface.albedo_texture)


func flutter(movement: Vector2, delta: float) -> void:
	_phase += delta * 11.0
	var velocity := movement / maxf(delta, 0.001)
	var desired := Vector2(
		sin(_phase) * 0.0040 + clampf(velocity.y * 0.006, -0.005, 0.005),
		cos(_phase * 0.86) * 0.0025 - clampf(velocity.x * 0.004, -0.004, 0.004)
	)
	set_bend(bend.lerp(desired, 1.0 - exp(-13.0 * delta)))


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
