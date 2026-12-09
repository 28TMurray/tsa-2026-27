class_name ButtonDoorManager
extends Node

@export var environment_layer: TileMapLayer

func initialize() -> void:
	for child in get_children():
		if child is GameButton or child is Door:
			child.manager = self
			child.initialize()
