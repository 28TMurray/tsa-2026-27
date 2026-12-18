class_name Blob
extends CharacterBody2D

enum Directions { TOP, RIGHT, BOTTOM, LEFT }
enum AllowsMoveStatus { ALLOW, NONEXISTENT, DENY }

@export var attached_starting_position := Vector2i.ZERO
@export var starting_direction := Directions.TOP
@export var jump_cast_tiles := 50
@export var can_jump := true
@export var can_hold := true

@export_group("nodes")
@export var tile_map_layer: TileMapLayer
@export var box_manager: BoxManager
@export var button_door_manager: ButtonDoorManager
@export var normal_animated_sprite: AnimatedSprite2D
@export var corner_animated_sprite: AnimatedSprite2D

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

var action_buffer: Array[Callable]
var held_box: Box
var last_horizontal_direction := 1
var pending_push_box: Box
var pending_push_direction := Vector2i.ZERO
var animate_movement := true


func _process(_delta: float) -> void:
	update_held_box()


func _ready() -> void:
	assert(button_door_manager, "Need to set button/door manager")
	assert(tile_map_layer, "Need to set environment tile map layer")
	assert(box_manager, "Need to set the box manager layer")
	box_manager.button_door_manager = button_door_manager
	position = attached_local_position
	rotation = attached_rotation
	if button_door_manager != null and not Engine.is_editor_hint():
		button_door_manager.initialize_button_states(attached_position, box_manager.boxes)
	
	GameStateManager.call_deferred("save_state")


func _unhandled_input(event: InputEvent) -> void:
	var action
	if event.is_action_pressed("jump") and can_jump and is_holding_box() == false:
		action = try_jump
	elif event.is_action_pressed("right"):
		action = try_horizontal_move.bind(1)
	elif event.is_action_pressed("left"):
		action = try_horizontal_move.bind(-1)
	elif event.is_action_pressed("undo"):
		GameStateManager.undo()
		button_door_manager.check_button_states(attached_position, box_manager.boxes)
		box_manager.refresh_boxes()
		action_buffer.clear()
		return

	if action is Callable:
		if action_buffer.size() < 2:
			action_buffer.push_back(action)
		
		if not AnimationManager.animating:
			
			pop_buffers()



func update_held_box() -> void:
	if not Input.is_action_pressed("hold") or not can_hold:
		held_box = null
		return

	if is_instance_valid(held_box) or AnimationManager.animating:
		return

	var preferred_offset := Vector2(last_horizontal_direction, 0)
	for offset in [preferred_offset, -preferred_offset]:
		var candidate := box_manager.get_box_at(get_rotated_tile_position(offset))
		if candidate != null:
			held_box = candidate
			return


func is_holding_box() -> bool:
	return Input.is_action_pressed("hold") and is_instance_valid(held_box)


func pop_buffers():
	if action_buffer.is_empty():
		return

	# Do the action and all its side effects
	action_buffer.pop_front().call()
	GameStateManager.save_state()

	# Queue the animation
	if animate_movement:
		AnimationManager.queue_move(self, attached_local_position, AnimationManager.default_move_time, 0)
	else:
		AnimationManager.queue_move(self, attached_local_position, 0, AnimationManager.default_move_time)

	# After effects of the move
	AnimationManager.animations_finished.connect(
		func():
			button_door_manager.check_button_states(attached_position, box_manager.boxes)
			button_door_manager.win_if_on_door_at(attached_position, attached_direction)
			animate_movement = true
			rotation = attached_rotation
			normal_animated_sprite.play(&"default")
			# Continue to the next action
			pop_buffers(),
		CONNECT_ONE_SHOT
	)
	
	var reset_helper = func():
			normal_animated_sprite.visible = true
			corner_animated_sprite.visible = false

	normal_animated_sprite.animation_finished.connect(reset_helper, CONNECT_ONE_SHOT)
	corner_animated_sprite.animation_finished.connect(reset_helper, CONNECT_ONE_SHOT)
	
# This is like 75% AI generated slop that keeps polluting
# the class with a bunch of functions that i dont care to
# wrap my head around right now. i apologize probably me
# in a month or something
func try_horizontal_move(horizontal_direction: int) -> void:
	update_held_box()
	pending_push_box = null
	pending_push_direction = Vector2i.ZERO

	var forward_offset := Vector2(horizontal_direction, 0)
	var down_forward_offset := Vector2(horizontal_direction, 1)
	var down_offset := Vector2(0, 1)
	# 90deg CCW if moving right, otherwise 90deg CW if moving left
	var forward_turn := 3 * PI / 2 if horizontal_direction == 1 else PI / 2
	# Vice-versa
	var down_turn := PI / 2 if horizontal_direction == 1 else 3 * PI / 2
	var old_position := attached_position
	var holding_box := held_box if is_holding_box() else null

	var status := tile_allows_move(forward_offset, forward_turn)
	if status == AllowsMoveStatus.DENY:
		return
	elif status == AllowsMoveStatus.ALLOW:
		if holding_box != null:
			if not held_box_corner_is_clear(false, horizontal_direction):
				return
			var box_offset := holding_box.tile_position - old_position
			var box_target := old_position + box_offset
			if not move_held_box_to(holding_box, box_target):
				return
		attached_direction = get_rotated_direction(forward_turn)
		normal_animated_sprite.play(&"inner_corner")
		record_horizontal_success(horizontal_direction)
		return

	status = tile_allows_move(down_forward_offset, 0.0)
	if status == AllowsMoveStatus.DENY:
		return
	elif status == AllowsMoveStatus.ALLOW:
		if holding_box != null:
			var move_offset := rotate_grid_offset(forward_offset)
			if box_is_in_front(holding_box, horizontal_direction):
				if not push_held_box_forward(holding_box, move_offset):
					return
			elif box_is_above_blob(holding_box):
				if not move_held_box_by(holding_box, move_offset):
					return
			else:
				if not move_held_box_to(holding_box, old_position):
					return
		if not commit_pending_box_push():
			return
		attached_position += rotate_grid_offset(forward_offset)
		attached_direction = get_rotated_direction(0.0)
		normal_animated_sprite.play(&"move")
		record_horizontal_success(horizontal_direction)
		return

	status = tile_allows_move(down_offset, down_turn)
	if status == AllowsMoveStatus.DENY:
		return
	elif status == AllowsMoveStatus.ALLOW:
		var next_position := old_position + rotate_grid_offset(down_forward_offset)
		var next_direction := get_rotated_direction(down_turn)
		if holding_box != null:
			if not held_box_corner_is_clear(true, horizontal_direction):
				return
			var box_offset := holding_box.tile_position - old_position
			var box_target := next_position + box_offset
			if not move_held_box_to(holding_box, box_target):
				return
		if not commit_pending_box_push():
			return
		attached_position = next_position
		attached_direction = next_direction

		normal_animated_sprite.visible = false
		corner_animated_sprite.visible = true
		animate_movement = false
		corner_animated_sprite.play(&"outer_corner")
		record_horizontal_success(horizontal_direction)


func record_horizontal_success(horizontal_direction: int) -> void:
	if not is_holding_box():
		if horizontal_direction != last_horizontal_direction:
			normal_animated_sprite.flip_h = !normal_animated_sprite.flip_h
			corner_animated_sprite.flip_h = !corner_animated_sprite.flip_h
			corner_animated_sprite.offset.x = -corner_animated_sprite.offset.x
		last_horizontal_direction = horizontal_direction


func commit_pending_box_push() -> bool:
	if pending_push_box == null:
		return true
	if not is_instance_valid(pending_push_box):
		pending_push_box = null
		return false

	var push_status := box_manager.try_push_box(pending_push_box, pending_push_direction)
	pending_push_box = null
	return push_status == AllowsMoveStatus.NONEXISTENT


func box_is_in_front(box: Box, horizontal_direction: int) -> bool:
	var expected_position := attached_position + rotate_grid_offset(Vector2(horizontal_direction, 0))
	return box.tile_position == expected_position


func box_is_above_blob(box: Box) -> bool:
	return box.tile_position == attached_position + rotate_grid_offset(Vector2(0, -1))


func held_box_corner_is_clear(is_outer_corner: bool, horizontal_direction: int) -> bool:
	if not is_holding_box():
		return true

	var box_local_offset := Vector2(held_box.tile_position - attached_position)
	box_local_offset = box_local_offset.rotated(-attached_rotation).round()
	if is_outer_corner and is_equal_approx(box_local_offset.y, 0.0):
		if box_local_offset.x * horizontal_direction < 0:
			return false

	if is_outer_corner:
		var forward_position := held_box.tile_position + rotate_grid_offset(Vector2(horizontal_direction, 0))
		var forward_down_position := held_box.tile_position + rotate_grid_offset(Vector2(horizontal_direction, 1))
		return is_box_destination_clear(forward_position, held_box) and is_box_destination_clear(forward_down_position, held_box)

	var above_box_position := held_box.tile_position + rotate_grid_offset(Vector2(0, -1))
	return is_box_destination_clear(above_box_position, held_box)


func is_box_destination_clear(tile_position: Vector2i, moving_box: Box) -> bool:
	if tile_map_layer.get_cell_tile_data(tile_position) != null:
		return false
	if button_door_manager != null and button_door_manager.get_closed_game_door_at(tile_position) != null:
		return false
	var box_at_destination := box_manager.get_box_at(tile_position)
	return box_at_destination == null or box_at_destination == moving_box


func move_held_box_to(box: Box, tile_position: Vector2i) -> bool:
	if box.tile_position == tile_position:
		return true
	if not is_box_destination_clear(tile_position, box):
		return false
	box_manager.set_box_position(box, tile_position)
	return true


func move_held_box_by(box: Box, movement_offset: Vector2i) -> bool:
	return box_manager.try_move_held_box_one_tile(box, movement_offset)


func push_held_box_forward(box: Box, movement_offset: Vector2i) -> bool:
	return box_manager.try_move_held_box_one_tile(box, movement_offset)

		
func try_jump() -> void:
	for tile_distance in range(1, jump_cast_tiles + 1):
		var jump_offset := Vector2(0, -tile_distance)
		var wall_position := get_rotated_tile_position(jump_offset)
		var wall_data := tile_map_layer.get_cell_tile_data(wall_position)
		var closed_door = button_door_manager.get_closed_game_door_at(wall_position)
		if wall_data == null and closed_door == null:
			continue
		if closed_door == null and not tile_allows_direction(PI, wall_data):
			return

		var jump_direction := rotate_grid_offset(Vector2(0, -1))
		attached_position = box_manager.stack_boxes_for_jump(
			attached_position,
			wall_position,
			jump_direction
		)
		attached_direction = get_rotated_direction(PI)
		record_horizontal_success(-last_horizontal_direction)
		break


func tile_allows_move(move_position: Vector2, angle_delta: float) -> AllowsMoveStatus:
	var world_tile_position := get_rotated_tile_position(move_position)
	if button_door_manager != null and button_door_manager.get_closed_game_door_at(world_tile_position) != null:
		return AllowsMoveStatus.DENY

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
	if box == held_box and is_holding_box():
		return box_manager.can_move_held_box_one_tile(box, push_direction)

	if box_manager.box_should_be_surface(box, push_direction, false):
		return AllowsMoveStatus.ALLOW

	var push_status := box_manager.can_push_box(box, push_direction)
	if push_status == AllowsMoveStatus.NONEXISTENT:
		pending_push_box = box
		pending_push_direction = push_direction
	return push_status

		
func get_rotated_tile_position(check_offset: Vector2) -> Vector2i:
	return attached_position + rotate_grid_offset(check_offset)


func tile_allows_direction(angle_delta: float, tile_data: TileData) -> bool:
	var direction_string := direction_property(direction_from_angle(angle_delta + attached_rotation))
	return bool(tile_data.get_custom_data(direction_string))


func get_rotated_direction(angle_delta: float) -> Directions:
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


func save() -> Dictionary:
	return {
		"node": self,
		"attached_position": attached_position,
		"attached_direction": attached_direction	
	}


func load(state: Dictionary) -> void:
	attached_position = state["attached_position"]
	attached_direction = state["attached_direction"]
	position = attached_local_position
	rotation = attached_rotation

	button_door_manager.call_deferred("check_button_states", attached_position, box_manager.boxes)
	box_manager.call_deferred("refresh_boxes")
