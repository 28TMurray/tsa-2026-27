@tool
class_name Blob
extends CharacterBody2D

enum Directions { TOP, RIGHT, BOTTOM, LEFT }

@export var attached_starting_position := Vector2i.ZERO
@export var starting_direction := Directions.TOP
@export var jump_cast_tiles := 10

@export_group("nodes")
@export var tile_map_layer: TileMapLayer

@onready var attached_direction = starting_direction

@onready var attached_position: Vector2i = attached_starting_position
var attached_local_position: Vector2:
	get:
		return tile_map_layer.map_to_local(attached_position)

var attached_rotation: float:
	get:
		var attached_rotation = 0
		
		match attached_direction:
			Directions.RIGHT:
				return PI/2
			Directions.BOTTOM:
				return PI
			Directions.LEFT:
				return 3*PI/2

		return 0
		

var attached_tile_data: TileData

func _ready() -> void:
	position = attached_local_position
	rotation = attached_rotation


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		position = attached_local_position
		rotation = attached_rotation
		return

	if Input.is_action_just_pressed("right"):
		# all these are from the perspective of being the ground normally
		# `get_rotated_tile_position` and `tile_allows_direction` account for player rotation
		var forward_tile_data = tile_map_layer.get_cell_tile_data(get_rotated_tile_position(Vector2(1, 0)))
		var down_forward_tile_data = tile_map_layer.get_cell_tile_data(get_rotated_tile_position(Vector2(1, 1)))
		var down_tile_data = tile_map_layer.get_cell_tile_data(get_rotated_tile_position(Vector2(0, 1)))

		# facing right, if there's a tile in front, we want to rotate 90 CCW
		if forward_tile_data and tile_allows_direction(3*PI/2, forward_tile_data):
			attached_direction = get_rotated_direction(3*PI/2)
		# facing right, if there's a tile down in front, we want to stay facing right
		elif down_forward_tile_data and tile_allows_direction(0, down_forward_tile_data):
			attached_position += Vector2i(Vector2(1, 0).rotated(attached_rotation).round())
			attached_direction = get_rotated_direction(0)
		# facing right, if there's a tile below us, we want to rotate 90 CW
		elif down_tile_data and tile_allows_direction(PI/2, down_tile_data):
			attached_position += Vector2i(Vector2(1, 1).rotated(attached_rotation).round())
			attached_direction = get_rotated_direction(PI/2)

	if Input.is_action_just_pressed("left"):
		# like moving right, but flipped
		var forward_tile_data = tile_map_layer.get_cell_tile_data(get_rotated_tile_position(Vector2(-1, 0)))
		var down_forward_tile_data = tile_map_layer.get_cell_tile_data(get_rotated_tile_position(Vector2(-1, 1)))
		var down_tile_data = tile_map_layer.get_cell_tile_data(get_rotated_tile_position(Vector2(0, 1)))

		if forward_tile_data and tile_allows_direction(PI/2, forward_tile_data):
			attached_direction = get_rotated_direction(PI/2)
		elif down_forward_tile_data and tile_allows_direction(0, down_forward_tile_data):
			attached_position += Vector2i(Vector2(-1, 0).rotated(attached_rotation).round())
			attached_direction = get_rotated_direction(0)
		elif down_tile_data and tile_allows_direction(3*PI/2, down_tile_data):
			attached_position += Vector2i(Vector2(-1, 1).rotated(attached_rotation).round())
			attached_direction = get_rotated_direction(3*PI/2)

	if Input.is_action_just_pressed("jump"):
		for tile_distance in range(1, jump_cast_tiles + 1):
			var jump_tile_data = tile_map_layer.get_cell_tile_data(get_rotated_tile_position(Vector2(0, -tile_distance)))
			if jump_tile_data and tile_allows_direction(PI, jump_tile_data):
				attached_position += Vector2i((Vector2(0, -tile_distance) - Vector2(0, -1)).rotated(attached_rotation).round())
				attached_direction = get_rotated_direction(PI)
				break
			
	position = attached_local_position
	rotation = attached_rotation
		
func get_rotated_tile_position(check_offset: Vector2) -> Vector2i:
	return attached_position + Vector2i(check_offset.rotated(attached_rotation).round())


func tile_allows_direction(angle_delta: float, tile_data: TileData):
	var check_angle = fmod(angle_delta + attached_rotation, 2*PI)

	var direction_string = "top"

	match check_angle:
		PI:
			direction_string = "down"
		PI/2:
			direction_string = "right"
		3*PI/2:
			direction_string = "left"		

	return tile_data.get_custom_data(direction_string)


func get_rotated_direction(angle_delta: float):
	var check_angle = fmod(angle_delta + attached_rotation, 2*PI)

	var direction = Directions.TOP

	match check_angle:
		PI:
			direction = Directions.BOTTOM
		PI/2:
			direction = Directions.RIGHT
		3*PI/2:
			direction = Directions.LEFT

	return direction
