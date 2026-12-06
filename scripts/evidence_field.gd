class_name EvidenceField
extends Resource

enum Source { TITLE, PHOTO, BODY, REGION }

@export var id: StringName
@export var source: Source
@export var phrase: String
@export_range(0, 20) var occurrence := 0
@export var back := false
@export var region_uv: Rect2
@export var display_text: String
@export var display_image: Texture2D
