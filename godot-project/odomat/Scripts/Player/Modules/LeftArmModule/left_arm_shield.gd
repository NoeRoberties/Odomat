class_name LeftArmShieldModule
extends Module

## Hold "cannon_fire" to raise the shield toward the mouse. Hits coming from that side are
## mostly absorbed, and part of their damage is sent back to the attacker.

const BLOCK_HALF_ANGLE: float = deg_to_rad(75.0)
const DAMAGE_TAKEN_RATIO: float = 0.2
const THORNS_RATIO: float = 0.5
const THORNS_KNOCKBACK: float = 200.0

const RAISED_DISTANCE: float = 20.0
const MOVE_SPEED: float = 15.0
const FLASH_COLOR := Color(3.0, 3.0, 3.0)
const FLASH_TIME: float = 0.25

var _player: Player = null
var _raised := false
var _direction := Vector2.RIGHT
var _flash_tween: Tween

@onready var _shield: Sprite2D = $Shield
@onready var _rest_position: Vector2 = _shield.position


func on_equip(player: Player) -> void:
	_player = player


func _process(delta: float) -> void:
	_raised = Input.is_action_pressed("cannon_fire")
	var target := _rest_position
	if _raised:
		_direction = _player.global_position.direction_to(_player.get_global_mouse_position())
		target = _direction * RAISED_DISTANCE
	_shield.position = _shield.position.lerp(target, minf(MOVE_SPEED * delta, 1.0))


func filter_damage(damage: int, attacker_position: Vector2, attacker: Node) -> int:
	if not _raised or not _is_facing(attacker_position):
		return damage
	_flash()
	if attacker != null and attacker.has_method("take_damage"):
		attacker.take_damage(ceili(damage * THORNS_RATIO), _player.global_position, THORNS_KNOCKBACK)
	return floori(damage * DAMAGE_TAKEN_RATIO)


func _is_facing(attacker_position: Vector2) -> bool:
	if attacker_position == Vector2.ZERO:  # Unknown origin, see Player.take_damage()
		return false
	var to_attacker := _player.global_position.direction_to(attacker_position)
	return absf(_direction.angle_to(to_attacker)) <= BLOCK_HALF_ANGLE


func _flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_shield.modulate = FLASH_COLOR
	_flash_tween = create_tween()
	_flash_tween.tween_property(_shield, "modulate", Color.WHITE, FLASH_TIME)
