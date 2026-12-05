@tool
extends EditorScenePostImport


func _post_import(scene: Node) -> Object:
	# The desktop receives document shadows. Excluding the desk itself prevents
	# its tightly stacked planks and underside from shadowing the work surface.
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene
