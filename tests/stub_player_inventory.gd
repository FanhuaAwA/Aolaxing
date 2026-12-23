extends Node

var pet_backpack: Array = []
var _owned_pet_paths: Dictionary = {}
var _player_pet_states: Dictionary = {}

func can_enter_game_with_player_save() -> bool:
	return true

func get_player_save_error() -> String:
	return ""

func get_unequipped_equipment() -> Dictionary:
	return {}

func reset_player_save_to_default() -> bool:
	return true
