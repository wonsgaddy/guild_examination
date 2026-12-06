@tool
extends EditorScenePostImport


func _post_import(scene: Node) -> Object:
	var wood: StandardMaterial3D
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		# Keep the desk as a shadow receiver. Its adjoining planks otherwise self-shadow.
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if wood == null:
			wood = mesh.get_active_material(0).duplicate() as StandardMaterial3D
			wood.albedo_color = Color(0.78, 0.73, 0.79)
			wood.roughness = 1.0
			wood.metallic_specular = 0.0
		mesh.material_override = wood
	return scene
