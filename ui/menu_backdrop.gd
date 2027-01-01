class_name MenuBackdrop
extends ColorRect
## A quiet sunset road that breathes behind the menus.


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	material.shader = preload("res://ui/menu_backdrop.gdshader")
