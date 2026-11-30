class_name ChipSurchargeModule
extends Module


func on_equip(player: Player) -> void:
	player.dash_charges_bonus += module_data.dash_charges_bonus
	player.dash_recharge_multiplier *= module_data.dash_recharge_multiplier


func on_unequip(player: Player) -> void:
	player.dash_charges_bonus -= module_data.dash_charges_bonus
	player.dash_recharge_multiplier /= module_data.dash_recharge_multiplier


func update_animation(_move_dir: Vector2) -> void:
	pass
