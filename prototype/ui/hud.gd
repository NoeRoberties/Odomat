extends CanvasLayer

const GAME_HELP := "Tab / Back : modules      F1 / Start : outils de test      F4 / clic stick droit : caméra libre"
const CAMERA_HELP := "CAMÉRA LIBRE      ZQSD : bouger      souris : regarder      E / A : monter / descendre      Maj : vite      molette : vitesse      F4 ou Échap : quitter"

@export var player: Player

@onready var _prompt: Label = %Prompt
@onready var _help: Label = %Help


func _ready() -> void:
	$DashIndicator.player = player
	player.interactable_changed.connect(_on_interactable_changed)
	DevTools.changed.connect(_update_help)
	_update_help()


func _process(_delta: float) -> void:
	_prompt.visible = (player.focused_interactable != null
			and not get_tree().paused and not DevTools.free_camera)


func _update_help() -> void:
	_help.text = CAMERA_HELP if DevTools.free_camera else GAME_HELP


func _on_interactable_changed(interactable: Interactable) -> void:
	if interactable != null:
		_prompt.text = "[E / RB]  %s" % interactable.prompt
