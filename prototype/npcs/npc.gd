## PNJ immobile avec un dialogue linéaire, configuré par un NpcData.
class_name Npc
extends StaticBody3D

@export var data: NpcData


func _ready() -> void:
	($NameLabel as Label3D).text = data.display_name
	var material := StandardMaterial3D.new()
	material.albedo_color = data.color
	($Visual/Body as MeshInstance3D).material_override = material
	($Interactable as Interactable).interacted.connect(_on_interacted)


func _on_interacted(_player: Player) -> void:
	GameEvents.dialogue_requested.emit(data.display_name, data.lines)
