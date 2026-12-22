## Zone avec laquelle le joueur peut interagir. S'utilise seule (signal `interacted`)
## ou en héritant et en surchargeant `_on_interact`.
class_name Interactable
extends Area3D

signal interacted(player: Player)

## Texte affiché après la touche, par exemple « Parler ».
@export var prompt := "Interagir"
@export var enabled := true


func interact(player: Player) -> void:
	_on_interact(player)
	interacted.emit(player)


func _on_interact(_player: Player) -> void:
	pass
