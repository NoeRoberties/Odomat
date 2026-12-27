## Bombe lancée en cloche, qui explose en touchant le centre de la zone visée.
class_name Bomb
extends Node3D

@export var flight_time := 0.65

var arc_height := 3.5
var target := Vector3.ZERO
var explosion: Explosion

var _start := Vector3.ZERO
var _elapsed := 0.0


func _ready() -> void:
	_start = global_position


func _physics_process(delta: float) -> void:
	_elapsed += delta
	var progress := minf(_elapsed / flight_time, 1.0)
	global_position = arc_point(_start, target, arc_height, progress)
	rotate_x(-9.0 * delta)
	if progress >= 1.0:
		explosion.position = target
		get_tree().current_scene.add_child(explosion)
		explosion = null
		queue_free()


## Point de la trajectoire, pour `progress` de 0 (départ) à 1 (arrivée).
static func arc_point(start: Vector3, end: Vector3, height: float, progress: float) -> Vector3:
	return start.lerp(end, progress) + Vector3.UP * height * 4.0 * progress * (1.0 - progress)


func _exit_tree() -> void:
	if explosion != null:
		explosion.free()
