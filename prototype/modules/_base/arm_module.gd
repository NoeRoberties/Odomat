## Module de bras qui se balance pendant la marche.
## Seul le nœud `Model` bouge : les hitbox placées à côté restent en place.
## La scène se construit pour le bras droit : à gauche, elle est mise en miroir.
class_name ArmModule
extends Module

@export_range(0.0, 90.0, 1.0, "degrees") var swing_angle := 28.0
@export_range(0.0, 90.0, 1.0, "degrees") var elbow_angle := 35.0
@export_range(1, 100, 1) var special_hits_to_fill := 5

var _model: Node3D
var _forearm: Node3D
var _special_hit_count := 0


func _ready() -> void:
	_model = get_node_or_null("Model")
	if _model != null:
		_forearm = _model.find_child("*Forearm", true, false)
	_connect_special_hitboxes(self)
	if slot == ModuleData.Slot.LEFT_ARM:
		_mirror()


func _on_special_pressed() -> void:
	if _special_hit_count < maxi(special_hits_to_fill, 1):
		return
	if _activate_special():
		_special_hit_count = 0


func get_special_charge_ratio() -> float:
	return clampf(
		float(_special_hit_count) / float(maxi(special_hits_to_fill, 1)),
		0.0,
		1.0
	)


func get_special_hit_count() -> int:
	return _special_hit_count


## À surcharger pour l'effet propre au module. Retourner true si l'activation réussit.
func _activate_special() -> bool:
	return false


## À appeler quand une attaque sans Hitbox intégrée touche effectivement un ennemi.
func register_special_hit() -> void:
	_special_hit_count = mini(_special_hit_count + 1, maxi(special_hits_to_fill, 1))


func _connect_special_hitboxes(node: Node) -> void:
	for child in node.get_children():
		var hitbox := child as Hitbox
		if hitbox != null and not hitbox.hit_landed.is_connected(_on_special_hit_landed):
			hitbox.hit_landed.connect(_on_special_hit_landed)
		_connect_special_hitboxes(child)


func _on_special_hit_landed(hurtbox: Hurtbox, _hit: Hit) -> void:
	var target := hurtbox.get_parent()
	while target != null:
		if target is Enemy:
			register_special_hit()
			return
		target = target.get_parent()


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
