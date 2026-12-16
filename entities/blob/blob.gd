class_name Blob
extends CharacterBody2D

enum Directions { TOP, RIGHT, BOTTOM, LEFT }
enum AllowsMoveStatus { ALLOW, NONEXISTENT, DENY }

@export var attached_starting_position := Vector2i.ZERO
@export var starting_direction := Directions.TOP
@export var jump_cast_tiles := 50
@export var can_jump := true

@export_group("nodes")
@export var tile_map_layer: TileMapLayer
@export var box_manager: BoxManager
@export var button_door_manager: ButtonDoorManager

@onready var attached_direction = starting_direction
@onready var attached_position: Vector2i = attached_starting_position

var attached_local_position: Vector2:
	get:
		return tile_map_layer.map_to_local(attached_position)

var attached_rotation: float:
	get:
		match attached_direction:
			Directions.RIGHT:
				return PI / 2
			Directions.BOTTOM:
				return PI
			Directions.LEFT:
				return 3 * PI / 2
		return 0.0

var move_buffer: Array[Vector2]
var direction_buffer: Array[Directions]

func _ready() -> void:
	assert(button_door_manager, "Need to set button/door manager")
	assert(tile_map_layer, "Need to set environment tile map layer")
	assert(box_manager, "Need to set the box manager layer")
	position = attached_local_position
	rotation = attached_rotation
	if button_door_manager != null and not Engine.is_editor_hint():
		button_door_manager.initialize_button_states(attached_position, box_manager.boxes)


func _unhandled_input(event: InputEvent) -> void:
	if AnimationManager.animating: return

	var handled_action := false
	if event.is_action_pressed("jump") and can_jump:
		try_jump()
		handled_action = true
	elif event.is_action_pressed("right"):
		try_horizontal_move(1)
		handled_action = true
	elif event.is_action_pressed("left"):
		try_horizontal_move(-1)
		handled_action = true

	if handled_action:
		button_door_manager.check_button_states(attached_position, box_manager.boxes)
		button_door_manager.win_if_on_door_at(attached_position, attached_direction)

	AnimationManager.queue_move(self, attached_local_position, 0.1, 0)
	AnimationManager.animations_finished.connect(func(): rotation = attached_rotation, CONNECT_ONE_SHOT)

func pop_buffers():
	assert(move_buffer.size() == direction_buffer.size(), "Move and direction buffers got mismatched")
	var move: Vector2 = move_buffer.pop_back()
	var direction: Directions = direction_buffer.pop_back()

func try_horizontal_move(horizontal_direction: int) -> void:
	var forward_offset := Vector2(horizontal_direction, 0)
	var down_forward_offset := Vector2(horizontal_direction, 1)
	var down_offset := Vector2(0, 1)
	# 90deg CCW if moving right, otherwise 90deg CW if moving left
	var forward_turn := 3 * PI / 2 if horizontal_direction == 1 else PI / 2
	# Vice-versa
	var down_turn := PI / 2 if horizontal_direction == 1 else 3 * PI / 2

	# they shouldnt give me the copy/paste buttons if they didnt want me to use them
	# (id do this in a loop if i didnt only have three)
	var status: AllowsMoveStatus
	
	status = tile_allows_move(forward_offset, forward_turn)
	if status == AllowsMoveStatus.DENY:
		return
	elif status == AllowsMoveStatus.ALLOW:
		attached_direction = get_rotated_direction(forward_turn)
		return

	status = tile_allows_move(down_forward_offset, 0.0)
	if status == AllowsMoveStatus.DENY:
		return
	elif status == AllowsMoveStatus.ALLOW:
		attached_position += rotate_grid_offset(forward_offset)
		attached_direction = get_rotated_direction(0.0)
		return

	status = tile_allows_move(down_offset, down_turn)
	if status == AllowsMoveStatus.DENY:
		return
	elif status == AllowsMoveStatus.ALLOW:
		attached_position += rotate_grid_offset(down_forward_offset)
		attached_direction = get_rotated_direction(down_turn)
		return

		
func try_jump() -> void:
	for tile_distance in range(1, jump_cast_tiles + 1):
		var jump_offset := Vector2(0, -tile_distance)
		var wall_position := get_rotated_tile_position(jump_offset)
		var wall_data := tile_map_layer.get_cell_tile_data(wall_position)
		var closed_door: GameDoor
		if button_door_manager != null:
			closed_door = button_door_manager.get_closed_game_door_at(wall_position)
		if wall_data == null and closed_door == null:
			continue
		if closed_door == null and not tile_allows_direction(PI, wall_data):
			return

		var jump_direction := rotate_grid_offset(Vector2(0, -1))
		if box_manager != null:
			attached_position = box_manager.stack_boxes_for_jump(
				attached_position,
				wall_position,
				jump_direction
			)
		else:
			attached_position = wall_position - jump_direction
		attached_direction = get_rotated_direction(PI)
		break


func tile_allows_move(move_position: Vector2, angle_delta: float) -> AllowsMoveStatus:
	var world_tile_position := get_rotated_tile_position(move_position)
	if button_door_manager != null and button_door_manager.get_closed_game_door_at(world_tile_position) != null:
		# A closed game door acts like an environment surface on every side.
		return AllowsMoveStatus.ALLOW

	var tile_data := tile_map_layer.get_cell_tile_data(world_tile_position)
	if not tile_data == null:
		if tile_allows_direction(angle_delta, tile_data):
			return AllowsMoveStatus.ALLOW
		else:
			return AllowsMoveStatus.DENY

	var box := box_manager.get_box_at(world_tile_position)
	if box == null:
		return AllowsMoveStatus.NONEXISTENT

	# Only the forward movement check can initiate a push. Other box contacts
	# are support/turning surfaces and must leave the box stationary.
	var is_forward_push := is_zero_approx(move_position.y) and not is_zero_approx(move_position.x)
	if not is_forward_push:
		return AllowsMoveStatus.ALLOW

	var push_direction := rotate_grid_offset(move_position).sign()
	if box_manager.box_should_be_surface(box, push_direction, false):
		return AllowsMoveStatus.ALLOW

	return box_manager.try_push_box(box, push_direction)

		
func get_rotated_tile_position(check_offset: Vector2) -> Vector2i:
	return attached_position + rotate_grid_offset(check_offset)


func tile_allows_direction(angle_delta: float, tile_data: TileData) -> bool:
	var direction_string := direction_property(direction_from_angle(angle_delta + attached_rotation))
	return bool(tile_data.get_custom_data(direction_string))


func get_rotated_direction(angle_delta: float) -> int:
	var world_direction := direction_from_angle(angle_delta + attached_rotation)
	match world_direction:
		Vector2i.UP:
			return Directions.TOP
		Vector2i.RIGHT:
			return Directions.RIGHT
		Vector2i.DOWN:
			return Directions.BOTTOM
		Vector2i.LEFT:
			return Directions.LEFT
	return Directions.TOP


func rotate_grid_offset(offset: Vector2) -> Vector2i:
	return Vector2i(offset.rotated(attached_rotation).round())


func direction_from_angle(angle: float) -> Vector2i:
	var direction := Vector2.UP.rotated(angle).round()
	return Vector2i(direction)


func direction_property(direction: Vector2i) -> String:
	match direction:
		Vector2i.UP:
			return "top"
		Vector2i.RIGHT:
			return "right"
		Vector2i.DOWN:
			return "down"
		Vector2i.LEFT:
			return "left"
	return "top"
