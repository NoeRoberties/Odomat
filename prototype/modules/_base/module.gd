## Base de tous les modules. Les bras ont une commande d'attaque et une de spécial.
## Voir docs/ajouter-un-module.md.
class_name Module
extends Node3D

var player: Player
var data: ModuleData
## Emplacement où le module est monté.
var slot: ModuleData.Slot


## Appelé une fois le module monté sur le robot.
func _on_equipped() -> void:
	pass


## Appelé juste avant le retrait : annuler ici tout effet encore actif.
func _on_unequipped() -> void:
	pass


## Le bouton vient d'être enfoncé.
func _on_pressed() -> void:
	pass


## Le bouton est maintenu. `held_time` : durée du maintien en secondes.
func _on_held(_held_time: float, _delta: float) -> void:
	pass


## Le bouton est relâché.
func _on_released(_held_time: float) -> void:
	pass


## Le bouton de spécial du bras vient d'être enfoncé.
func _on_special_pressed() -> void:
	pass


## Appelé à chaque frame physique pour l'animation de marche. Purement visuel.
func _animate_walk(_gait: Gait) -> void:
	pass
