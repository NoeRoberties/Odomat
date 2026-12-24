## Module de bras qui se balance pendant la marche.
## Seul le nœud `Model` bouge : les hitbox placées à côté restent en place.
## La scène se construit pour le bras droit : à gauche, elle est mise en miroir.
class_name ArmModule
extends Module

@export_range(0.0, 90.0, 1.0, "degrees") var swing_angle := 28.0
@export_range(0.0, 90.0, 1.0, "degrees") var elbow_angle := 35.0

var _model: Node3D
var _forearm: Node3D


func _ready() -> void:
	_model = get_node_or_null("Model")
	if _model != null:
		_forearm = _model.find_child("*Forearm", true, false)
	if slot == ModuleData.Slot.LEFT_ARM:
		_mirror()


func _mirror() -> void:
	var flip := Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3.ZERO)
	for child in get_children():
		var node := child as Node3D
		if node == null:
			continue
		if node == _model:
			node.position.x *= -1.0
			node.scale.x *= -1.0
		else:
			# Position et orientation en miroir, sans échelle négative : la physique ne la gère pas.
			node.transform = flip * node.transform * flip


func _animate_walk(gait: Gait) -> void:
	if _model == null:
		return
	# Le bras part à l'opposé de la jambe du même côté.
	var swing := gait.swing(slot == ModuleData.Slot.RIGHT_ARM) * gait.direction.y
	_model.rotation.x = deg_to_rad(swing_angle) * swing
	if _forearm != null:
		_forearm.rotation.x = deg_to_rad(elbow_angle) * (0.7 * gait.amount + 0.3 * swing)
