extends CanvasLayer

var _lines: PackedStringArray = []
var _index := 0

@onready var _speaker: Label = %Speaker
@onready var _text: Label = %Text


func _ready() -> void:
	visible = false
	GameEvents.dialogue_requested.connect(_start)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")):
		return
	get_viewport().set_input_as_handled()
	_index += 1
	if _index < _lines.size():
		_text.text = _lines[_index]
	else:
		visible = false
		get_tree().paused = false


func _start(speaker: String, lines: PackedStringArray) -> void:
	if lines.is_empty():
		return
	_lines = lines
	_index = 0
	_speaker.text = speaker
	_text.text = lines[0]
	visible = true
	get_tree().paused = true
