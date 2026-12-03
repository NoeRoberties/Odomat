extends CharacterBody2D
class_name NPC

@export var _dialogues: Array[String]
@export var _sprite_frames: SpriteFrames
@export var _name: String

var _dialogue_box_scene: PackedScene = preload("res://Scenes/UI/Dialogues/DialogBox.tscn")

func _ready() -> void:
	%AnimatedSprite2D.sprite_frames = _sprite_frames
	if %AnimatedSprite2D.sprite_frames.has_animation("default"):
		%AnimatedSprite2D.play("default")
	DropShadow.attach(self, Vector2(-2.0, 28.0), Vector2(19.0, 8.0))


func _launch_dialogue() -> void:
	if _dialogues.size() == 0 or _name == "":
		return
	var dialogue_box_instance = _dialogue_box_scene.instantiate()
	dialogue_box_instance._dialogues = _dialogues
	dialogue_box_instance._speaker = _name
	get_tree().root.add_child.call_deferred(dialogue_box_instance)
