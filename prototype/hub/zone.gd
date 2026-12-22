## Zone colorée au sol avec un titre, purement visuelle. Réglable dans l'éditeur.
@tool
class_name HubZone
extends Node3D

@export var title := "Zone":
	set(value):
		title = value
		_refresh()
@export var size := Vector2(10.0, 10.0):
	set(value):
		size = value
		_refresh()
@export var color := Color(0.4, 0.5, 0.9, 0.35):
	set(value):
		color = value
		_refresh()


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	var plane := PlaneMesh.new()
	plane.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plane.material = material
	($Floor as MeshInstance3D).mesh = plane
	var label := $Title as Label3D
	label.text = title
	label.position = Vector3(0.0, 0.03, -size.y / 2.0 + 0.8)
