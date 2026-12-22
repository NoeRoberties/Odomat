## Module de jambes qui marche. Le modèle doit contenir, pour chaque côté (Right, Left),
## les nœuds Thigh > Shin > Foot et, si besoin, KneeCap sous Thigh.
## Pour des jambes sans marche (roues, lévitation), hériter de Module à la place.
class_name LegsModule
extends Module

@export_range(0.0, 60.0, 1.0, "degrees") var stride_angle := 34.0
@export_range(0.0, 60.0, 1.0, "degrees") var side_angle := 8.0
@export_range(0.0, 120.0, 1.0, "degrees") var knee_angle := 58.0

var _legs: Array[Dictionary] = []


func _ready() -> void:
	for side: String in ["Right", "Left"]:
		var leg := {}
		for part: String in ["Thigh", "Shin", "Foot", "KneeCap"]:
			leg[part] = find_child(side + part, true, false)
		if leg["Thigh"] == null or leg["Shin"] == null or leg["Foot"] == null:
			push_warning("%s : jambe %s incomplète, pas d'animation." % [name, side])
			_legs.clear()
			return
		_legs.append(leg)


func _animate_walk(gait: Gait) -> void:
	for index in _legs.size():
		var leg := _legs[index]
		var left := index == 1
		var swing := gait.swing(left)
		var thigh := deg_to_rad(stride_angle) * swing * gait.direction.y
		var knee := deg_to_rad(knee_angle) * (0.85 * gait.lift(left) + 0.15 * gait.amount)
		# La cuisse accompagne la levée du genou, pour que le pied passe devant.
		thigh += knee * 0.35
		(leg["Thigh"] as Node3D).rotation = Vector3(
			thigh, 0.0, deg_to_rad(side_angle) * swing * gait.direction.x)
		(leg["Shin"] as Node3D).rotation.x = -knee
		(leg["Foot"] as Node3D).rotation.x = (knee - thigh) * 0.6
		if leg["KneeCap"] != null:
			(leg["KneeCap"] as Node3D).rotation.x = -knee * 0.5
