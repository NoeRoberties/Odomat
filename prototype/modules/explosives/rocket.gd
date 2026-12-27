## Roquette en ligne droite, qui explose au contact d'une cible ou d'un obstacle.
class_name Rocket
extends Area3D

@export var explosion_scene: PackedScene
@export var speed := 18.0
@export var max_distance := 14.0
@export var damage := 20
@export var explosion_radius := 1.6
@export var knockback := 5.0

var direction := Vector3.FORWARD
var source: Node = null

var _travelled := 0.0


func _ready() -> void:
	# Une roquette verticale a besoin d'un autre repère que le haut.
	var up := Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP
	look_at(global_position + direction, up)


func _physics_process(delta: float) -> void:
	if has_overlapping_areas() or has_overlapping_bodies() or _travelled >= max_distance:
		_explode()
		return
	global_position += direction * speed * delta
	_travelled += speed * delta


func _explode() -> void:
	var explosion := explosion_scene.instantiate() as Explosion
	explosion.source = source
	explosion.damage = damage
	explosion.radius = explosion_radius
	explosion.knockback = knockback
	explosion.position = global_position
	get_tree().current_scene.add_child(explosion)
	queue_free()
