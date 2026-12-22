## Élément d'énigme à deux états. Un script hérité appelle `set_active`
## quand sa condition est remplie. Voir docs/creer-une-enigme.md.
class_name PuzzleElement
extends Node3D

signal state_changed(active: bool)

var is_active := false


func set_active(active: bool) -> void:
	if active == is_active:
		return
	is_active = active
	_on_state_changed()
	state_changed.emit(active)


## À surcharger : retour visuel et sonore du changement d'état.
func _on_state_changed() -> void:
	pass
