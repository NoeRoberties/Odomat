## Onde de choc de GunnySack : une zone qui s'étend et touche chaque cible une fois.
class_name GunnysackShockwave
extends Hitbox

## Vitesse d'expansion, en mètres par seconde.
@export var speed := 28.0
@export var fade_time := 0.25

var max_radius := 5.0

var _radius := 0.0
var _finished := false
var _shape: CylinderShape3D

@onready var _visual: Node3D = $Visual


func _ready() -> void:
	super()
	_shape = ($CollisionShape3D as CollisionShape3D).shape
	_set_radius(0.1)
	activate(INF)


func _physics_process(delta: float) -> void:
	super(delta)
	if _finished:
		return
	if _radius >= max_radius:
		_finish()
	else:
		_set_radius(minf(_radius + speed * delta, max_radius))


func _set_radius(value: float) -> void:
	_radius = value
	_shape.radius = value
	_visual.scale = Vector3(value, minf(value, 2.0), value)


func _finish() -> void:
	_finished = true
	# Laisse à la physique le temps de détecter les cibles tout au bord.
	_time_left = 0.05
	var tween := create_tween().set_parallel()
	for mesh: MeshInstance3D in _visual.get_children():
		tween.tween_property(mesh, "transparency", 1.0, fade_time)
	tween.chain().tween_callback(queue_free)
