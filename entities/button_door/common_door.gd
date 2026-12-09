class_name Door
extends Node2D

var tile_position: Vector2i
@export var direction := Blob.Directions.TOP
@export var open := false

@export_group("internal")
@export var animated_sprite: AnimatedSprite2D

var manager: ButtonDoorManager
	
func initialize() -> void:
	animated_sprite.sprite_frames.set_animation_loop(&"open", false)
	animated_sprite.sprite_frames.set_animation_loop(&"close", false)
	animated_sprite.animation = &"open" if not open else &"close"
	animated_sprite.frame = 0
	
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

# connected to button signal
func toggle_state() -> void:
	open = not open
	if open:
		animated_sprite.play(&"open")
	else:
		animated_sprite.play(&"close")
