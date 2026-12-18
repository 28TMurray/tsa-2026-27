extends Node

# Array of array of dictionaries
# Dictionary should have { "node": ... } so it can call load() function
var states: Array[Array]

func save_state() -> void:
	var state: Array
	for node in get_tree().get_nodes_in_group("dynamic"):
		state.push_back(node.save())
	states.push_back(state)
	print(states)


func undo() -> void:
	if states.size() <= 1: return
	states.pop_back()
	load_state()


func reset() -> void:
	states = states.slice(0, 1)
	load_state()


func load_state(idx = -1) -> void:
	for state: Dictionary in states[idx]:
		state["node"].load(state)
