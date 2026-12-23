extends Node

var last_scene: String = ""

func open_root_scene(scene_path: String) -> void:
	last_scene = scene_path
	print("[SceneRouter] open_root_scene -> ", scene_path)
