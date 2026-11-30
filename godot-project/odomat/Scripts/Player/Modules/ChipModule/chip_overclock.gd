class_name ChipOverclockModule
extends Module


func _ready() -> void:
	super._ready()
	_sprite.animation = "walk_left"


func on_equip(player: Player) -> void:
	player.speed_multiplier *= module_data.speed_multiplier


func on_unequip(player: Player) -> void:
	player.speed_multiplier /= module_data.speed_multiplier
