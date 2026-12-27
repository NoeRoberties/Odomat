## Explosion sphérique : touche chaque cible une fois et la repousse depuis son centre.
class_name Explosion
extends Hitbox

@export var radius := 1.6
@export var visual_time := 0.3

@onready var _visual: Node3D = $Visual


func _ready() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	($CollisionShape3D as CollisionShape3D).shape = sphere
	super()
	activate(0.1)
	_visual.scale = Vector3.ONE * radius * 0.2
	var tween := create_tween().set_parallel()
	tween.tween_property(_visual, "scale", Vector3.ONE * radius, visual_time) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	for mesh: MeshInstance3D in _visual.get_children():
		tween.tween_property(mesh, "transparency", 1.0, visual_time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property($Light, "light_energy", 0.0, visual_time)
	tween.chain().tween_callback(queue_free)
