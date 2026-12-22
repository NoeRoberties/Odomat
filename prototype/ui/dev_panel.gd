## Panneau d'outils de test (F1) et raccourcis F2 à F6.
extends CanvasLayer

## Touche -> [libellé, propriété de DevTools].
const TOGGLES := {
	KEY_F2: ["F2  Figer les ennemis", "ai_frozen"],
	KEY_F3: ["F3  Afficher les hitbox", "show_hitboxes"],
	KEY_F4: ["F4  Caméra libre", "free_camera"],
	KEY_F5: ["F5  Ralenti (x0,25)", "slow_motion"],
}

@onready var _rows: VBoxContainer = %Rows


func _ready() -> void:
	visible = false
	for key: Key in TOGGLES:
		var property: String = TOGGLES[key][1]
		var check := CheckButton.new()
		check.text = TOGGLES[key][0]
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(pressed: bool) -> void: DevTools.set(property, pressed))
		DevTools.changed.connect(func() -> void:
			check.set_pressed_no_signal(DevTools.get(property)))
		_rows.add_child(check)
	var reset := Button.new()
	reset.text = "F6  Réinitialiser les ennemis"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(DevTools.reset_enemies)
	_rows.add_child(reset)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_panel"):
		visible = not visible
		return
	if event.is_action_pressed("free_camera"):
		DevTools.free_camera = not DevTools.free_camera
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if TOGGLES.has(key.keycode):
		var property: String = TOGGLES[key.keycode][1]
		DevTools.set(property, not DevTools.get(property))
	elif key.keycode == KEY_F6:
		DevTools.reset_enemies()
