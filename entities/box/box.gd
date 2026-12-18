class_name Box
extends Node2D

var tile_position: Vector2i = Vector2i.ZERO

func save() -> Dictionary:
    return {
        "node": self,
        "tile_position": tile_position
    }


func load(state: Dictionary) -> void:
    tile_position = state["tile_position"]