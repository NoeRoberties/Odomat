class_name ChipBlindageModule
extends Module

const DAMAGE_TAKEN_MULTIPLIER: float = 0.8
const SPEED_MULTIPLIER: float = 0.9
const ATTACK_SPEED_MULTIPLIER: float = 0.9


func on_equip(player: Player) -> void:
	player.damage_taken_multiplier *= DAMAGE_TAKEN_MULTIPLIER
	player.speed_multiplier *= SPEED_MULTIPLIER
	player.attack_speed_multiplier *= ATTACK_SPEED_MULTIPLIER


func on_unequip(player: Player) -> void:
	player.damage_taken_multiplier /= DAMAGE_TAKEN_MULTIPLIER
	player.speed_multiplier /= SPEED_MULTIPLIER
	player.attack_speed_multiplier /= ATTACK_SPEED_MULTIPLIER


func update_animation(_move_dir: Vector2) -> void:
	pass
