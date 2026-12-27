class_name RightArmHeavyFistModule
extends Module

## "sword_attack" throws a slow but devastating punch.

const DAMAGE: int = 8
const KNOCKBACK: float = 450.0
const COOLDOWN: float = 1.3
const WINDUP_TIME: float = 0.3
const PUNCH_TIME: float = 0.08
const RECOVERY_TIME: float = 0.25

# Distances for a normal-sized robot, multiplied by the player's scale.
const REACH: float = 42.0
const IMPACT_RADIUS: float = 36.0
const WINDUP_OFFSET: float = -5.0
const PUNCH_OFFSET: float = 16.0

var _player: Player = null
var _cooldown_remaining := 0.0
var _last_move_dir := Vector2.DOWN
var _using_gamepad := false


func on_equip(player: Player) -> void:
	_player = player


func _process(delta: float) -> void:
	_cooldown_remaining = maxf(_cooldown_remaining - delta, 0.0)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_using_gamepad = true
	elif event is InputEventMouse:
		_using_gamepad = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("sword_attack") and _cooldown_remaining <= 0.0:
		_punch(_get_aim_direction())


func _get_aim_direction() -> Vector2:
	if _using_gamepad:
		return _last_move_dir
	return _player.global_position.direction_to(_player.get_global_mouse_position())


func _punch(direction: Vector2) -> void:
	_cooldown_remaining = COOLDOWN
	var tween := create_tween()
	tween.tween_property(_sprite, "position", direction * WINDUP_OFFSET, WINDUP_TIME)
	tween.tween_property(_sprite, "position", direction * PUNCH_OFFSET, PUNCH_TIME)
	tween.tween_callback(_hit.bind(direction))
	tween.tween_property(_sprite, "position", Vector2.ZERO, RECOVERY_TIME)


func _hit(direction: Vector2) -> void:
	var size := _player.scale.x
	var center := _player.global_position + direction * REACH * size
	PlayerShockwave.spawn(_player.get_parent(), center, IMPACT_RADIUS * size, DAMAGE, KNOCKBACK)


func update_animation(move_dir: Vector2) -> void:
	super.update_animation(move_dir)
	if move_dir != Vector2.ZERO:
		_last_move_dir = move_dir.normalized()
