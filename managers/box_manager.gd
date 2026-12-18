class_name BoxManager
extends TileMapLayer

@export var environment_tile_layer: TileMapLayer
@export_range(1, 1000, 1) var edge_search_limit := 100

var button_door_manager: ButtonDoorManager

var boxes: Array[Box] = []

const DIRECTIONS := [
	Vector2i.UP,
	Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.LEFT,
]

func _ready() -> void:
	update_internals()
	refresh_boxes()
	assert(environment_tile_layer, "Set environment tile layer in box manager")
	

func refresh_boxes() -> void:
	boxes.clear()
	for child in get_children():
		if child is Box:
			var box := child as Box
			boxes.append(box)
			box.tile_position = local_to_map(to_local(box.global_position))
			box.position = map_to_local(box.tile_position)


func get_box_at(tile_position: Vector2i) -> Box:
	for box in boxes:
		if is_instance_valid(box) and box.tile_position == tile_position:
			return box
	return null


func box_should_be_surface(box: Box, push_direction: Vector2i, is_being_walked_on: bool) -> bool:
	if is_being_walked_on:
		return true
	return environment_surface_at(box.tile_position + push_direction, -push_direction)


func try_push_box(
	box: Box,
	push_direction: Vector2i,
	blocked_is_denied := false
) -> Blob.AllowsMoveStatus:
	var plan := plan_push_box(box, push_direction, blocked_is_denied)
	var status: Blob.AllowsMoveStatus = plan.status
	if status != Blob.AllowsMoveStatus.NONEXISTENT:
		return status

	commit_push_plan(plan)
	return status


func can_push_box(
	box: Box,
	push_direction: Vector2i,
	blocked_is_denied := false
) -> Blob.AllowsMoveStatus:
	return plan_push_box(box, push_direction, blocked_is_denied).status


func can_move_held_box_one_tile(box: Box, move_direction: Vector2i) -> Blob.AllowsMoveStatus:
	if box == null or not is_instance_valid(box):
		return Blob.AllowsMoveStatus.DENY
	if abs(move_direction.x) + abs(move_direction.y) != 1:
		return Blob.AllowsMoveStatus.DENY

	var destination := box.tile_position + move_direction
	if intersects_environment_wall(destination, move_direction):
		return Blob.AllowsMoveStatus.DENY

	var blocking_box := get_box_at(destination)
	if blocking_box == null:
		return Blob.AllowsMoveStatus.NONEXISTENT
	return can_push_box(blocking_box, move_direction, true)


func try_move_held_box_one_tile(box: Box, move_direction: Vector2i) -> bool:
	if can_move_held_box_one_tile(box, move_direction) != Blob.AllowsMoveStatus.NONEXISTENT:
		return false

	var destination := box.tile_position + move_direction
	var blocking_box := get_box_at(destination)
	if blocking_box != null:
		if try_push_box(blocking_box, move_direction, true) != Blob.AllowsMoveStatus.NONEXISTENT:
			return false

	set_box_position(box, destination)
	return true


func plan_push_box(
	box: Box,
	push_direction: Vector2i,
	blocked_is_denied := false
) -> Dictionary:
	if box == null or not is_instance_valid(box):
		return {"status": Blob.AllowsMoveStatus.DENY, "positions": {}}

	# Gather the line of boxes in the push direction. Side-adjacent boxes are
	# deliberately excluded: they are not part of this push.
	var push_chain: Array[Box] = [box]
	var next_position := box.tile_position + push_direction
	var next_box := get_box_at(next_position)
	while next_box != null and not push_chain.has(next_box):
		push_chain.append(next_box)
		next_position += push_direction
		next_box = get_box_at(next_position)

	var planned_positions: Dictionary = {}
	var blocked_status := Blob.AllowsMoveStatus.DENY if blocked_is_denied else Blob.AllowsMoveStatus.ALLOW

	# Resolve from the front of the chain backwards, so each box can stop
	# adjacent to the final position of the box ahead of it.
	for chain_index in range(push_chain.size() - 1, -1, -1):
		var chain_box := push_chain[chain_index]
		var proposed_position := chain_box.tile_position + push_direction

		if intersects_environment_wall(proposed_position, push_direction):
			return {"status": blocked_status, "positions": {}}

		var resolution := resolve_pushed_position(
			proposed_position,
			push_direction,
			chain_box,
			planned_positions
		)
		match resolution.status:
			"surface":
				return {"status": blocked_status, "positions": {}}
			"deny":
				return {"status": Blob.AllowsMoveStatus.DENY, "positions": {}}
			"position":
				planned_positions[chain_box] = resolution.position

	return {
		"status": Blob.AllowsMoveStatus.NONEXISTENT,
		"positions": planned_positions,
	}


func commit_push_plan(plan: Dictionary) -> void:
	var planned_positions: Dictionary = plan.get("positions", {})
	for box: Box in planned_positions:
		if is_instance_valid(box):
			set_box_position(box, planned_positions[box])


func stack_boxes_for_jump(
	player_position: Vector2i,
	wall_position: Vector2i,
	jump_direction: Vector2i
) -> Vector2i:
	var boxes_between: Array[Box] = []
	var boxes_distances: PackedInt32Array
	var distance := 1
	var candidate_position := player_position + jump_direction
	while candidate_position != wall_position:
		var box := get_box_at(candidate_position)
		if box != null:
			boxes_between.push_back(box)
			boxes_distances.push_back(distance)
		distance += 1
		candidate_position = player_position + jump_direction * distance

	var player_distance = distance - 1 - boxes_between.size()

	for stack_index in range(boxes_between.size()):
		var target_position := wall_position - jump_direction * (boxes_between.size() - stack_index)
		# calculate delay and travel time
		var delay_distance = boxes_distances[stack_index] - 1 - stack_index
		var delay_time = (delay_distance as float)/player_distance * AnimationManager.default_move_time
		var travel_time = AnimationManager.default_move_time - delay_time
		set_box_position(boxes_between[stack_index], target_position, travel_time, delay_time)

	# player ends up at the end of the stack
	return wall_position - jump_direction * (boxes_between.size() + 1)


func resolve_pushed_position(
	start_position: Vector2i,
	push_direction: Vector2i,
	moving_box: Box,
	planned_positions: Dictionary
) -> Dictionary:
	var candidate := start_position
	# hacking tghis behavior in
	# Pir by autechre is an incredible song listen to that instead of looking at my and copilots code
	var adjacent_stop_status: Dictionary
	if position_is_occupied_by_other_box(candidate, moving_box, planned_positions):
		return {"status": "surface"}
	if intersects_environment_wall(candidate, push_direction):
		return {"status": "surface"}
	for _step in range(edge_search_limit):
		match has_adjacent_stop_condition(candidate, push_direction, moving_box, planned_positions):
			"allow":
				return {"status": "position", "position": candidate}
			"deny":
				break # feels evil
		candidate += push_direction

	return {"status": "deny"}


func has_adjacent_stop_condition(
	candidate: Vector2i,
	push_direction: Vector2i,
	moving_box: Box,
	planned_positions: Dictionary
) -> String:
	var perpendicular := Vector2i(-push_direction.y, push_direction.x)
	var sides := [push_direction, perpendicular, -perpendicular]

	# only denies if adjacent is truly invalid and there's no early return "allow"
	var return_status = "continue"
	
	for side: Vector2i in sides:
		var neighbor_position: Vector2i = candidate + side
		if environment_surface_at(neighbor_position, -side):
			return "allow"

		if side == push_direction:
			if box_at_planned_position(neighbor_position, moving_box, planned_positions):
				return "allow"
			if intersects_environment_wall(neighbor_position, side) and not environment_surface_at(neighbor_position, -side):
				return_status = "deny"

		
	return return_status


func environment_surface_at(tile_position: Vector2i, facing_direction: Vector2i) -> bool:
	var tile_data := environment_tile_layer.get_cell_tile_data(tile_position)
	if tile_data == null:
		return false
	return bool(tile_data.get_custom_data(_direction_property(facing_direction)))


func intersects_environment_wall(tile_position: Vector2i, movement_direction: Vector2i) -> bool:
	if button_door_manager != null and button_door_manager.get_closed_game_door_at(tile_position) != null:
		return true
	var tile_data := environment_tile_layer.get_cell_tile_data(tile_position)
	return tile_data != null


func _direction_property(direction: Vector2i) -> String:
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


func position_is_occupied_by_other_box(
	position: Vector2i,
	moving_box: Box,
	planned_positions: Dictionary
) -> bool:
	return box_at_planned_position(position, moving_box, planned_positions)


func box_at_planned_position(
	position: Vector2i,
	moving_box: Box,
	planned_positions: Dictionary
) -> bool:
	for box in boxes:
		if not is_instance_valid(box) or box == moving_box:
			continue
		var box_position: Variant = planned_positions.get(box, box.tile_position)
		if box_position != null and box_position == position:
			return true
	return false


func set_box_position(box: Box, tile_position: Vector2i, time = AnimationManager.default_move_time, delay := 0.0) -> void:
	box.tile_position = tile_position
	AnimationManager.queue_move(box, map_to_local(tile_position), time, delay)


func save() -> Dictionary:
	var box_saves: Array[Dictionary]
	for box in boxes:
		box_saves.push_back({
			"node": box,
			"tile_position": box.tile_position
		})	
	
	return {
		"node": self,
		"box_saves": box_saves
	}


func load(state: Dictionary) -> void:
	for box_save in state["box_saves"]:
		var box = box_save["node"]
		box.tile_position = state["tile_position"]
		box.position = map_to_local(box.tile_position)
	
