extends Node

signal animations_finished

const default_move_time := 2.0/30.0
var queue_size = 0
var animating: 
	get():
		return queue_size > 0

func queue_move(node: Node, next_local_position: Vector2, time := 0.1, delay := 0.0) -> void:
	queue_size += 1

	var tween = get_tree().create_tween()
	tween.tween_interval(delay)
	tween.tween_property(node, "position", next_local_position, time)
	tween.finished.connect(
		func():
			queue_size -= 1
			if queue_size <= 0:
				animations_finished.emit()
	)
	
