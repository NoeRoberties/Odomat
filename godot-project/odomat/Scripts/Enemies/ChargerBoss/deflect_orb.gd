extends CharacterBody2D
class_name DeflectOrb

enum OrbState { TOWARD_PLAYER, TOWARD_BOSS }

const BASE_PLAYER_SPEED: float = 195.0
const DEFLECT_SPEED_NORMAL: float = 420.0
const DEFLECT_SPEED_SUPER: float = 580.0
const BOSS_VOLLEY_SPEED: float = 300.0
const CONTACT_DAMAGE: int = 15
const CONTACT_KNOCKBACK: float = 240.0
const MAX_LIFETIME: float = 7.0
const ORB_RADIUS: float = 14.0

var _state: OrbState = OrbState.TOWARD_PLAYER
var _direction: Vector2 = Vector2.RIGHT
var _speed: float = BASE_PLAYER_SPEED
var _boss: Node2D = null
var _player: Node2D = null
var _arena_rect: Rect2 = Rect2()
var _has_arena_bounds: bool = false
var _boss_volleys_left: int = 0
var _is_super_deflect: bool = false
var _lifetime: float = 0.0
var _pulse_time: float = 0.0
var _parry_cooldown: float = 0.0
var _consumed: bool = false

@onready var _hitbox: Area2D = $Hitbox


func setup(
	boss: Node2D,
	player: Node2D,
	direction: Vector2,
	arena_rect: Rect2 = Rect2(),
	boss_volleys_left: int = 0
) -> void:
	_boss = boss
	_player = player
	_direction = direction.normalized() if direction.length_squared() > 0.001 else Vector2.RIGHT
	_arena_rect = arena_rect
	_has_arena_bounds = arena_rect.size.length_squared() > 0.0
	_boss_volleys_left = boss_volleys_left
	_set_toward_player(BASE_PLAYER_SPEED)


func _ready() -> void:
	add_to_group("enemies")
	collision_mask = 0
	if _hitbox:
		_hitbox.body_entered.connect(_on_hitbox_body_entered)


func _physics_process(delta: float) -> void:
	_lifetime += delta
	_pulse_time += delta
	if _parry_cooldown > 0.0:
		_parry_cooldown = maxf(0.0, _parry_cooldown - delta)

	if _lifetime >= MAX_LIFETIME:
		queue_free()
		return

	# Gentle homing on deflected orb so clean parries reliably connect with the boss
	if _state == OrbState.TOWARD_BOSS and is_instance_valid(_boss):
		var to_boss := _boss.global_position - global_position
		if to_boss.length_squared() > 1.0:
			var target_dir := to_boss.normalized()
			_direction = _direction.lerp(target_dir, minf(1.0, delta * 10.0)).normalized()

	global_position += _direction * _speed * delta
	queue_redraw()

	if _state == OrbState.TOWARD_BOSS and is_instance_valid(_boss):
		if global_position.distance_to(_boss.global_position) <= 34.0:
			_handle_boss_hit(_boss)
			return

	if _has_arena_bounds and not _arena_rect.grow(24.0).has_point(global_position):
		queue_free()


func _draw() -> void:
	var pulse := 1.0 + 0.14 * sin(_pulse_time * 12.0)
	var outer_color: Color
	var inner_color: Color

	if _state == OrbState.TOWARD_PLAYER:
		outer_color = Color(1.0, 0.2, 0.75, 0.9)
		inner_color = Color(1.0, 0.9, 0.95, 1.0)
	elif _is_super_deflect:
		outer_color = Color(1.0, 0.85, 0.15, 0.95)
		inner_color = Color(1.0, 1.0, 1.0, 1.0)
	else:
		outer_color = Color(0.2, 0.95, 1.0, 0.95)
		inner_color = Color(0.9, 1.0, 1.0, 1.0)

	draw_circle(Vector2.ZERO, ORB_RADIUS * 1.45 * pulse, Color(outer_color.r, outer_color.g, outer_color.b, 0.28))
	draw_circle(Vector2.ZERO, ORB_RADIUS * pulse, outer_color)
	draw_circle(Vector2.ZERO, ORB_RADIUS * 0.52 * pulse, inner_color)


func take_damage(damage: float, _attacker_position: Vector2 = Vector2.ZERO, knockback_force: float = 0.0) -> void:
	if _consumed or _state != OrbState.TOWARD_PLAYER or _parry_cooldown > 0.0:
		return

	# Sword strikes (damage >= 1.0, kb 200) & charged cannon shots (damage >= 1.0) trigger a super deflect
	_is_super_deflect = damage >= 1.0 or knockback_force >= 180.0
	var next_speed := DEFLECT_SPEED_SUPER if _is_super_deflect else DEFLECT_SPEED_NORMAL

	_set_toward_boss(next_speed)
	_lifetime = 0.0
	_parry_cooldown = 0.12


func _set_toward_player(speed: float) -> void:
	_state = OrbState.TOWARD_PLAYER
	_speed = speed
	_is_super_deflect = false
	collision_layer = 1
	if not is_in_group("enemies"):
		add_to_group("enemies")
	if is_instance_valid(_player):
		var to_player := _player.global_position - global_position
		if to_player.length_squared() > 1.0:
			_direction = to_player.normalized()


func _set_toward_boss(speed: float) -> void:
	_state = OrbState.TOWARD_BOSS
	_speed = speed
	# Stop intercepting subsequent player bullets/slashes while flying back to the boss
	collision_layer = 0
	if is_in_group("enemies"):
		remove_from_group("enemies")
	if is_instance_valid(_boss):
		var to_boss := _boss.global_position - global_position
		if to_boss.length_squared() > 1.0:
			_direction = to_boss.normalized()


func _on_hitbox_body_entered(body: Node2D) -> void:
	if _state == OrbState.TOWARD_PLAYER:
		if body.is_in_group("player") and body.has_method("take_damage"):
			body.take_damage(CONTACT_DAMAGE, global_position, CONTACT_KNOCKBACK, _boss if is_instance_valid(_boss) else null)
			queue_free()
	elif _state == OrbState.TOWARD_BOSS:
		if body == _boss or body.has_method("on_deflected_orb_hit"):
			_handle_boss_hit(body)


func _handle_boss_hit(boss_node: Node2D) -> void:
	if _consumed:
		return
	if _boss_volleys_left > 0:
		_boss_volleys_left -= 1
		if boss_node.has_method("on_orb_volley_returned"):
			boss_node.on_orb_volley_returned()
		_set_toward_player(BOSS_VOLLEY_SPEED)
		_lifetime = 0.0
		_parry_cooldown = 0.1
	else:
		_consumed = true
		if boss_node.has_method("on_deflected_orb_hit"):
			boss_node.on_deflected_orb_hit(_is_super_deflect)
		queue_free()
