## Jambes de GunnySack : lourdes, elles ralentissent le robot. Pas d'action.
extends LegsModule

@export_range(0.1, 1.0, 0.05) var speed_multiplier := 0.6


func _on_equipped() -> void:
	player.speed_multiplier = speed_multiplier


func _on_unequipped() -> void:
	player.speed_multiplier = 1.0
