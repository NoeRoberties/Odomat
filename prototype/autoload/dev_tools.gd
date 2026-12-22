## Options de test globales, pilotées par le panneau F1 (ui/dev_panel).
extends Node

signal changed

var ai_frozen := false:
	set(value):
		ai_frozen = value
		changed.emit()

var show_hitboxes := false:
	set(value):
		show_hitboxes = value
		changed.emit()

## Caméra libre : les commandes pilotent la caméra, plus le joueur.
var free_camera := false:
	set(value):
		if value == free_camera:
			return
		free_camera = value
		changed.emit()

var slow_motion := false:
	set(value):
		slow_motion = value
		Engine.time_scale = 0.25 if value else 1.0
		changed.emit()


## Remet tous les ennemis à leur position et à leurs PV de départ.
func reset_enemies() -> void:
	get_tree().call_group("enemies", "reset")
