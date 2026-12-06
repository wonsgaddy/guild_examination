class_name DocumentInk
extends RefCounted

# Two texels per original imprint texel keep placement precise without
# increasing the number of meshes as more imprints are applied.
const TEXEL_SIZE := 0.00113 * 0.5

static var _imprints: Dictionary[Texture2D, Image] = {}
static var _paper_imprints: Dictionary[Texture2D, Image] = {}

var _images: Dictionary[bool, Image] = {}
var _textures: Dictionary[bool, ImageTexture] = {}
var _layers: Dictionary[bool, MeshInstance3D] = {}


func stamp(document: DeskProp, local: Vector3, imprint: Texture2D) -> void:
	var back := document.back_up
	var is_paper := document.kind == DeskProp.Kind.PAPER
	if not _layers.has(back):
		_create_layer(document, back, is_paper, local.y)
	var image := _images[back]
	var mark := _imprint_image(imprint, is_paper)
	var center := Vector2(local.x, -local.z if back else local.z)
	var top_left := Vector2(image.get_size() - mark.get_size()) * 0.5 + center / TEXEL_SIZE
	image.blend_rect(mark, Rect2i(Vector2i.ZERO, mark.get_size()), Vector2i(top_left.round()))
	_textures[back].update(image)


func clear(document: DeskProp) -> void:
	var flex := document.get_node_or_null("Flex") as PaperFlex
	for layer in _layers.values():
		if flex:
			flex.remove_ink(layer)
		document.remove_child(layer)
		layer.queue_free()
	_layers.clear()
	_textures.clear()
	_images.clear()


func _create_layer(document: DeskProp, back: bool, is_paper: bool, face_height: float) -> void:
	var size_px := Vector2i((Vector2(document.dimensions.x, document.dimensions.z) / TEXEL_SIZE).ceil())
	var image := Image.create_empty(size_px.x, size_px.y, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(image)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size_px) * TEXEL_SIZE
	var layer := MeshInstance3D.new()
	layer.name = "BackInk" if back else "FrontInk"
	layer.mesh = plane
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.position.y = face_height + (-0.0016 if back else 0.0016)
	layer.rotation.x = PI if back else 0.0
	document.add_child(layer)
	if is_paper:
		# Keep the same surface density as the editable document face.
		plane.subdivide_width = 12
		plane.subdivide_depth = 16
		(document.get_node("Flex") as PaperFlex).add_ink(layer, texture)
	else:
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		layer.material_override = material
	_images[back] = image
	_textures[back] = texture
	_layers[back] = layer


static func _imprint_image(texture: Texture2D, is_paper: bool) -> Image:
	var cache := _paper_imprints if is_paper else _imprints
	if not cache.has(texture):
		var image := texture.get_image()
		image.convert(Image.FORMAT_RGBA8)
		if is_paper:
			# The paper shader used alpha cutout, with the last visible ink on top.
			for y in image.get_height():
				for x in image.get_width():
					var color := image.get_pixel(x, y)
					color.a = 1.0 if color.a >= 0.30 else 0.0
					image.set_pixel(x, y, color)
		image.resize(image.get_width() * 2, image.get_height() * 2, Image.INTERPOLATE_NEAREST)
		cache[texture] = image
	return cache[texture]
