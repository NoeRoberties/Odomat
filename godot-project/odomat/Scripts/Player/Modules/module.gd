class_name Module
extends Node2D


@export var module_data: ModuleData
var _sprite: AnimatedSprite2D
var _original_color: Color
var _blink_tween: Tween
var _current_quadrant: String = "left"


func _ready() -> void:
	_sprite = $AnimatedSprite2D
	_original_color = _sprite.self_modulate


func on_equip(_player: Player) -> void:
	pass


func on_unequip(_player: Player) -> void:
	pass


func handle_input(_player: Player, _event: InputEvent) -> void:
	pass


func handle_physics(_player: Player, _delta: float) -> void:
	pass


func handle_process(_player: Player, _delta: float) -> void:
	pass


func get_sprite() -> AnimatedSprite2D:
	return _sprite


func is_playing_action_animation() -> bool:
	return false


func _on_quadrant_changed(_quadrant: String) -> void:
	pass


func _animate_blink() -> void:
	if _blink_tween:
		_blink_tween.kill()

	_sprite.self_modulate = _original_color

	_blink_tween = create_tween()
	_blink_tween.set_parallel(false)

	for i in range(4):
		_blink_tween.tween_property(_sprite, "self_modulate", Color.RED, 0.08)
		_blink_tween.tween_property(_sprite, "self_modulate", _original_color, 0.08)


func apply_locomotion_animation(anim_name: String, quadrant: String, speed_scale: float = 1.0) -> void:
	if _current_quadrant != quadrant:
		_current_quadrant = quadrant
		_on_quadrant_changed(quadrant)
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if is_playing_action_animation():
		_sprite.speed_scale = 1.0
		return
	_sprite.speed_scale = speed_scale
	if _sprite.sprite_frames.has_animation(anim_name):
		if _sprite.animation != anim_name or not _sprite.is_playing():
			_sprite.play(anim_name)


func update_animation(move_dir: Vector2) -> void:
	var quadrant := _current_quadrant
	if move_dir.x < -0.05:
		quadrant = "up_left" if move_dir.y < -0.05 else "left"
	elif move_dir.x > 0.05:
		quadrant = "up_right" if move_dir.y < -0.05 else "right"
	elif move_dir.y < -0.05:
		quadrant = "up_left" if quadrant.ends_with("left") else "up_right"
	elif move_dir.y > 0.05:
		quadrant = "left" if quadrant.ends_with("left") else "right"
	var state := "idle" if move_dir == Vector2.ZERO else "walk"
	apply_locomotion_animation("%s_%s" % [state, quadrant], quadrant, 1.0)
