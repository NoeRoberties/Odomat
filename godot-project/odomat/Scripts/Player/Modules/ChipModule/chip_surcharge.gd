class_name ChipSurchargeModule
extends Module

const DASH_CHARGES_BONUS: int = 1
const DASH_RECHARGE_MULTIPLIER: float = 1.3


func on_equip(player: Player) -> void:
	player.dash_charges_bonus += DASH_CHARGES_BONUS
	player.dash_recharge_multiplier *= DASH_RECHARGE_MULTIPLIER


func on_unequip(player: Player) -> void:
	player.dash_charges_bonus -= DASH_CHARGES_BONUS
	player.dash_recharge_multiplier /= DASH_RECHARGE_MULTIPLIER


func update_animation(_move_dir: Vector2) -> void:
	pass
