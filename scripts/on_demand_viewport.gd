class_name OnDemandViewport
extends SubViewport

@export var reads_depth_texture := false

var _live := false


func _ready() -> void:
	# Android GLES can discard a multisampled depth texture before the outline samples it.
	if reads_depth_texture and OS.has_feature("android") and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		msaa_3d = MSAA_DISABLED
	size_changed.connect(request_frame)
	var container := get_parent() as SubViewportContainer
	container.visibility_changed.connect(_sync_visibility)
	_sync_visibility()


func request_frame() -> void:
	if not get_parent().is_visible_in_tree() or _live:
		return
	render_target_update_mode = UPDATE_ONCE
	if not RenderingServer.frame_post_draw.is_connected(_finish_frame):
		RenderingServer.frame_post_draw.connect(_finish_frame, CONNECT_ONE_SHOT)


# Use this during a camera, lighting, or character transition. Request a
# single frame after a discrete appearance change.
func set_live(active: bool) -> void:
	if _live == active:
		return
	_live = active
	_sync_visibility()


func _sync_visibility() -> void:
	if not get_parent().is_visible_in_tree():
		render_target_update_mode = UPDATE_DISABLED
	elif _live:
		render_target_update_mode = UPDATE_ALWAYS
	else:
		request_frame()


func _finish_frame() -> void:
	# The renderer consumes UPDATE_ONCE but the node property retains it.
	if not _live:
		render_target_update_mode = UPDATE_DISABLED
