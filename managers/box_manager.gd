class_name BoxManager
extends TileMapLayer

@export var environment_tile_layer: TileMapLayer
var boxes: Array

func _ready() -> void:
	update_internals()
	boxes = get_children().filter(func(child): return child is Box)
	
