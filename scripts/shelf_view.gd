extends SubViewportContainer

@export var desk_viewport: OnDemandViewport

@onready var _shelf_viewport: OnDemandViewport = $ShelfViewport
@onready var _camera: Camera3D = $ShelfViewport/ShelfCamera
@onready var _desk_view := desk_viewport.get_parent() as SubViewportContainer


func _ready() -> void:
	_shelf_viewport.world_3d = desk_viewport.find_world_3d()
	desk_viewport.size_changed.connect(_sync_camera)
	_shelf_viewport.size_changed.connect(_sync_camera)
	_sync_camera()


func _sync_camera() -> void:
	var desk_camera := desk_viewport.get_camera_3d()
	var desk_size := Vector2(desk_viewport.size)
	var shelf_size := Vector2(_shelf_viewport.size)
	var crop_origin := get_global_rect().position - _desk_view.get_global_rect().position
	var shift := crop_origin + (shelf_size - desk_size) * 0.5
	var units_per_pixel := 2.0 * desk_camera.near / (desk_camera.get_camera_projection().x.x * desk_size.x)

	# Render a crop of the desk camera's projection, including an eight-pixel
	# margin below the seam so the depth outline can sample across it.
	_camera.global_transform = desk_camera.get_camera_transform()
	_camera.set_frustum(shelf_size.y * units_per_pixel,
			Vector2(shift.x, -shift.y) * units_per_pixel, desk_camera.near, desk_camera.far)
	_shelf_viewport.request_frame()
