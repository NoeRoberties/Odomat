## Pluie de roquettes sur une zone rectangulaire. L'avant de la zone est -Z.
## Seule la zone s'affiche jusqu'à l'appel de `launch()`.
class_name RocketRain
extends Node3D

## Largeur et longueur de la zone.
@export var size := Vector2(4.0, 7.0)
## La zone est découpée en cases, chacune reçoit une roquette.
@export var columns := 3
@export var rows := 5
## Temps entre le lancement et la première roquette.
@export var warning_time := 0.1
@export var duration := 1.3
@export var fall_height := 11.0
@export var fall_speed := 22.0

var rocket_scene: PackedScene
var source: Node = null

var _launched := false
var _elapsed := 0.0
var _impacts: Array[Vector3] = []
var _count := 0


func _ready() -> void:
	var cell := Vector2(size.x / columns, size.y / rows)
	for column in columns:
		for row in rows:
			var x := (column + randf_range(0.2, 0.8)) * cell.x - size.x / 2.0
			var z := (row + randf_range(0.2, 0.8)) * cell.y - size.y / 2.0
			_impacts.append(Vector3(x, 0.0, z))
	_impacts.shuffle()
	_count = _impacts.size()
	($Zone as Node3D).scale = Vector3(size.x, 1.0, size.y)


func launch() -> void:
	_launched = true


func _physics_process(delta: float) -> void:
	if not _launched:
		return
	_elapsed += delta
	var due := ceili((_elapsed - warning_time) / duration * _count)
	while not _impacts.is_empty() and _count - _impacts.size() < due:
		_drop(_impacts.pop_back())
	if _elapsed >= warning_time + duration + fall_height / fall_speed:
		queue_free()


func _drop(impact: Vector3) -> void:
	var rocket := rocket_scene.instantiate() as Rocket
	rocket.source = source
	rocket.direction = Vector3.DOWN
	rocket.speed = fall_speed
	rocket.position = to_global(impact + Vector3.UP * fall_height)
	get_tree().current_scene.add_child(rocket)
