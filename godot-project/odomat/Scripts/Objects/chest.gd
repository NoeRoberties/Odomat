class_name Chest
extends StaticBody2D

signal opened

var _is_open := false
var _player_nearby := false

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D


func _ready() -> void:
	DropShadow.attach(self, Vector2(0.0, 23.0), Vector2(26.0, 7.0))


func _unhandled_input(event: InputEvent) -> void:
	if _player_nearby and not _is_open and event.is_action_pressed("interact_npc"):
		open()


func open() -> void:
	if _is_open:
		return
	_is_open = true
	_sprite.play("open")


func _on_animated_sprite_2d_animation_finished() -> void:
	if _sprite.animation == &"open":
		_sprite.play("opened")
		opened.emit()


func _on_interaction_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_nearby = true


func _on_interaction_area_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_nearby = false
