class_name ChipBlindageModule
extends Module


func on_equip(player: Player) -> void:
	player.damage_taken_multiplier *= module_data.damage_taken_multiplier
	player.speed_multiplier *= module_data.speed_multiplier
	player.attack_speed_multiplier *= module_data.attack_speed_multiplier


func on_unequip(player: Player) -> void:
	player.damage_taken_multiplier /= module_data.damage_taken_multiplier
	player.speed_multiplier /= module_data.speed_multiplier
	player.attack_speed_multiplier /= module_data.attack_speed_multiplier


func update_animation(_move_dir: Vector2) -> void:
	pass
