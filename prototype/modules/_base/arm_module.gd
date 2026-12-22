## Module de bras qui se balance pendant la marche.
## Seul le nœud `Model` bouge : les hitbox placées à côté restent en place.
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


func _animate_walk(gait: Gait) -> void:
	if _model == null:
		return
	# Le bras part à l'opposé de la jambe du même côté.
	var swing := gait.swing(data.slot == ModuleData.Slot.RIGHT_ARM) * gait.direction.y
	_model.rotation.x = deg_to_rad(swing_angle) * swing
	if _forearm != null:
		_forearm.rotation.x = deg_to_rad(elbow_angle) * (0.7 * gait.amount + 0.3 * swing)
