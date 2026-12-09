class_name WinDoor
extends Door

@export_file("*.tscn") var next_scene_path: String
@onready var scene: PackedScene = load(ResourceUID.uid_to_path(next_scene_path))


func win():
	get_tree().change_scene_to_packed(scene)
