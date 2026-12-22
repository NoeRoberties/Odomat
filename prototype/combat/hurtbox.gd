## Zone qui reçoit les coups. Son propriétaire écoute `hit_received`.
## Couche de collision : player_hurtbox pour le joueur, hittable pour tout le reste.
class_name Hurtbox
extends Area3D

signal hit_received(hit: Hit)


func _ready() -> void:
	DebugShape.attach(self, Color(0.2, 0.9, 0.4, 0.25))


func receive(hit: Hit) -> void:
	hit_received.emit(hit)
