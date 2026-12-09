class_name GameButton
extends Node2D

signal toggled

@export var doors: Array[Door]

var tile_position: Vector2i
@export var direction := Blob.Directions.TOP

@export_group("internal")
@export var sprite: AnimatedSprite2D

var manager: ButtonDoorManager

func _ready() -> void:
	for door in doors:
		toggled.connect(door.toggle_state)
		door.self_modulate = self_modulate

	tile_position = manager.environment_layer.local_to_map(manager.environment_layer.to_local(global_position))
	global_position = manager.environment_layer.to_global(manager.environment_layer.map_to_local(tile_position))
	match direction:
		Blob.Directions.RIGHT:
			rotation = PI/2
		Blob.Directions.BOTTOM:
			rotation = PI
		Blob.Directions.LEFT:
			rotation = 3*PI/2
		_:
			rotation = 0
