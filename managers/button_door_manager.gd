class_name ButtonDoorManager
extends Node

# most of this is AI

@export var environment_layer: TileMapLayer

var buttons: Array[GameButton] = []
var game_doors: Array[GameDoor] = []
var win_doors: Array[WinDoor] = []

var _button_pressed_states: Dictionary = {}


func _enter_tree() -> void:
	# Child _ready() methods need their manager reference before they run.
	for child in get_children():
		if child is GameButton or child is Door:
			child.manager = self


func _ready() -> void:
	buttons.clear()
	game_doors.clear()
	win_doors.clear()

	for child in get_children():
		if child is GameButton:
			buttons.append(child as GameButton)
		elif child is GameDoor:
			game_doors.append(child as GameDoor)
		elif child is WinDoor:
			win_doors.append(child as WinDoor)

	if buttons.is_empty() and game_doors.is_empty() and win_doors.is_empty():
		return
	assert(environment_layer, "Set environment tile layer in button door manager")

	for door in game_doors:
		door.initialize()
	for door in win_doors:
		door.initialize()


func initialize_button_states(blob_position: Vector2i, boxes: Array[Box]) -> void:
	_button_pressed_states.clear()
	for button in buttons:
		if is_instance_valid(button):
			_button_pressed_states[button] = _button_is_occupied(button, blob_position, boxes)


func check_button_states(blob_position: Vector2i, boxes: Array[Box]) -> void:
	for button in buttons:
		if not is_instance_valid(button):
			continue

		var is_pressed := _button_is_occupied(button, blob_position, boxes)
		var was_pressed: bool = _button_pressed_states.get(button, false)
		if is_pressed != was_pressed:
			button.toggled.emit()
		_button_pressed_states[button] = is_pressed


func _button_is_occupied(button: GameButton, blob_position: Vector2i, boxes: Array[Box]) -> bool:
	if button.tile_position == blob_position:
		return true

	for box in boxes:
		if is_instance_valid(box) and box.tile_position == button.tile_position:
			return true
	return false


func get_closed_game_door_at(tile_position: Vector2i) -> GameDoor:
	for door in game_doors:
		if is_instance_valid(door) and not door.open and door.tile_position == tile_position:
			return door
	return null
	
func win_if_on_door_at(tile_position: Vector2i, direction: Blob.Directions) -> WinDoor:
	for door in win_doors:
		if is_instance_valid(door) and door.open and door.tile_position == tile_position and door.direction == direction:
			door.win()
	return null
	
