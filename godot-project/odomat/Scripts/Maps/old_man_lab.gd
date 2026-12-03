extends Node2D

const EXIT_SCENE: String = "res://Scenes/Maps/World.tscn"

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_attach_prop_shadows()


func _attach_prop_shadows() -> void:
	var prop_configs: Array[Dictionary] = [
		{"node": $Workbench, "offset": Vector2(0.0, 52.0), "radii": Vector2(118.0, 26.0), "alpha": 0.32, "rot": 0.0},
		{"node": $Table, "offset": Vector2(0.0, 22.0), "radii": Vector2(44.0, 15.0), "alpha": 0.34, "rot": 0.14},
		{"node": $Shelf, "offset": Vector2(-2.0, 42.0), "radii": Vector2(52.0, 17.0), "alpha": 0.36, "rot": 0.44},
		{"node": $Chimney, "offset": Vector2(0.0, 64.0), "radii": Vector2(38.0, 15.0), "alpha": 0.36, "rot": -0.32},
		{"node": $OperationTable, "offset": Vector2(-6.0, 22.0), "radii": Vector2(126.0, 20.0), "alpha": 0.32, "rot": 0.0},
	]
	for cfg: Dictionary in prop_configs:
		var node := cfg["node"] as Node2D
		if node != null:
			DropShadow.attach(node, cfg["offset"], cfg["radii"], cfg["alpha"], cfg["rot"])


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_exit_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		get_tree().change_scene_to_file(EXIT_SCENE)
