extends CharacterBody2D
class_name ChargerBoss

const MAX_HEALTH: float = 10.0
const PHASE2_HP_THRESHOLD: float = MAX_HEALTH / 2

# Phase 1 Parameters
const CHARGE_SPEED: float = 2000.0
const CHARGE_SELF_DAMAGE: float = 2
const CHARGE_CONTACT_DAMAGE: int = 15
const CHARGE_KNOCKBACK_FORCE: float = 280.0
const TELEGRAPH_DURATION: float = 0.65
const PIVOT_DURATION: float = 1.0
const TRAIL_INTERVAL: float = 0.22


# Phase 2 Parameters (Aegis Shield & Orb Deflection)
const P2_MOVE_SPEED: float = 115.0
const P2_PREFERRED_RANGE: float = 250.0
const P2_PRESSURE_DURATION: float = 2.4
const P2_PRESSURE_FIRE_INTERVAL: float = 1.1
const P2_ORB_TELEGRAPH_DURATION: float = 0.75
const P2_ORB_MAX_WAIT: float = 6.5
const P2_STUN_DURATION_NORMAL: float = 2.5
const P2_STUN_DURATION_SUPER: float = 3.2
const P2_SUPER_DEFLECT_DAMAGE: float = 2.0
const P2_MAX_DAMAGE_PER_WINDOW: float = 8.0
const P2_RECOVER_DURATION: float = 0.55
const P2_SHIELD_RADIUS: float = 36.0

enum Phase { PHASE1_CHARGING, PHASE2_AEGIS }
enum State {
	TELEGRAPH,
	CHARGE,
	PIVOT,
	P2_PRESSURE,
	P2_ORB_TELEGRAPH,
	P2_ORB_ACTIVE,
	P2_STUNNED,
	P2_RECOVER_PULSE
}

@export var projectile_scene: PackedScene = preload("res://Scenes/Enemies/ChargerBoss/BossProjectile.tscn")
@export var deflect_orb_scene: PackedScene = preload("res://Scenes/Enemies/ChargerBoss/DeflectOrb.tscn")
@export var charge_trail_scene: PackedScene = preload("res://Scenes/Enemies/Worm/Shockwave.tscn")
@export var arena_room_size: Vector2 = Vector2(970.0, 670.0)
@export var create_arena_visual: bool = true

var _current_phase: Phase = Phase.PHASE1_CHARGING
var _state: State = State.CHARGE
var _health: float = MAX_HEALTH
var _spawn_origin: Vector2 = Vector2.ZERO

var _charge_direction: Vector2 = Vector2.RIGHT
var _pivot_timer: float = 0.0
var _telegraph_timer: float = 0.0
var _trail_timer: float = 0.0

var _charge_warning: Line2D
var _shield_visual: Line2D

var _shield_active: bool = false
var _p2_state_timer: float = 0.0
var _p2_fire_timer: float = 0.0
var _p2_strafe_sign: float = 1.0
var _p2_damage_this_window: float = 0.0
var _active_orb: Node2D = null
var _orb_aim_direction: Vector2 = Vector2.RIGHT

var _player: CharacterBody2D = null

var _visual: CanvasItem
var _original_color: Color
var _base_visual_color: Color
var _blink_tween: Tween
var _impact_tween: Tween
var _shield_tween: Tween

const COLOR_PHASE1_CHARGE: Color = Color(1.0, 0.8, 0.0)      # Electric Gold/Yellow
const COLOR_PHASE1_PIVOT: Color  = Color(1.0, 0.5, 0.0)      # Orange Flash
const COLOR_PHASE2_SHIELDED: Color = Color(0.35, 0.55, 1.0)  # Armored Cobalt
const COLOR_PHASE2_TELEGRAPH: Color = Color(1.0, 0.2, 0.75)  # Magenta Orb Charge
const COLOR_PHASE2_VULNERABLE: Color = Color(0.2, 0.9, 1.0)  # Stunned Vulnerable Cyan
const COLOR_PHASE2_RECOVER: Color = Color(1.0, 0.4, 0.15)    # Recovery Surge Orange
const COLOR_SHIELD_RING: Color = Color(0.25, 0.85, 1.0, 0.85)


func _ready() -> void:
	_spawn_origin = global_position
	_visual = get_node_or_null("Visual") as CanvasItem
	if _visual and _visual is Control:
		(_visual as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _visual:
		_original_color = COLOR_PHASE1_CHARGE
		_visual.modulate = COLOR_PHASE1_CHARGE
	if create_arena_visual:
		_setup_visual_arena_room()
	_setup_charge_warning()
	_setup_shield_visual()
	_find_player()
	_begin_telegraph()



func _setup_visual_arena_room() -> void:
	var room_node = Node2D.new()
	room_node.name = "BossArenaVisual"
	room_node.global_position = _spawn_origin

	# Floor surface background
	var floor_rect = ColorRect.new()
	floor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floor_rect.size = arena_room_size
	floor_rect.position = -arena_room_size / 2.0
	floor_rect.color = Color(0.1, 0.08, 0.18, 0.2)
	room_node.add_child(floor_rect)


	# Wall border outline
	var line = Line2D.new()
	line.width = 6.0
	line.default_color = Color(1.0, 0.55, 0.1, 0.85)

	var half := arena_room_size / 2.0
	line.add_point(Vector2(-half.x, -half.y))
	line.add_point(Vector2(half.x, -half.y))
	line.add_point(Vector2(half.x, half.y))
	line.add_point(Vector2(-half.x, half.y))
	line.add_point(Vector2(-half.x, -half.y))
	room_node.add_child(line)

	var parent := get_parent()
	if parent:
		parent.call_deferred("add_child", room_node)


func _find_player() -> void:
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_player = players[0]


func _setup_charge_warning() -> void:
	_charge_warning = Line2D.new()
	_charge_warning.name = "ChargeWarning"
	_charge_warning.width = 5.0
	_charge_warning.default_color = Color(1.0, 0.8, 0.1, 0.75)
	_charge_warning.visible = false
	add_child(_charge_warning)


func _setup_shield_visual() -> void:
	_shield_visual = Line2D.new()
	_shield_visual.name = "AegisShieldVisual"
	_shield_visual.width = 4.0
	_shield_visual.default_color = COLOR_SHIELD_RING
	_shield_visual.closed = true
	_shield_visual.visible = false

	var segments := 24
	for i in range(segments):
		var angle := (TAU / float(segments)) * float(i)
		_shield_visual.add_point(Vector2.from_angle(angle) * P2_SHIELD_RADIUS)

	add_child(_shield_visual)


func _begin_telegraph() -> void:
	_state = State.TELEGRAPH
	_telegraph_timer = TELEGRAPH_DURATION
	velocity = Vector2.ZERO
	_charge_direction = _get_cycle_charge_direction()
	_set_visual_color(COLOR_PHASE1_PIVOT)

	if _charge_warning:
		_charge_warning.visible = true
		_charge_warning.clear_points()
		_charge_warning.add_point(Vector2.ZERO)
		_charge_warning.add_point(_charge_direction * 900.0)


func _get_cycle_charge_direction() -> Vector2:
	if _player == null:
		_find_player()

	if _player != null:
		var toward_player := _player.global_position - global_position
		if toward_player.length_squared() > 1.0:
			return toward_player.normalized()

	return Vector2.RIGHT


func _physics_process(delta: float) -> void:

	if _current_phase == Phase.PHASE1_CHARGING:
		_process_phase1(delta)
	else:
		_process_phase2(delta)


func _get_arena_rect() -> Rect2:
	var half := arena_room_size / 2.0
	return Rect2(_spawn_origin - half, arena_room_size)


func _process_phase1(delta: float) -> void:
	match _state:
		State.TELEGRAPH:
			velocity = Vector2.ZERO
			_telegraph_timer -= delta
			if _charge_warning:
				_charge_warning.modulate.a = 0.45 + 0.55 * (1.0 - clampf(_telegraph_timer / TELEGRAPH_DURATION, 0.0, 1.0))
			if _telegraph_timer <= 0.0:
				if _charge_warning:
					_charge_warning.visible = false
				_state = State.CHARGE
				_trail_timer = 0.0

		State.CHARGE:
			velocity = _charge_direction * CHARGE_SPEED
			_set_visual_color(COLOR_PHASE1_CHARGE)
			move_and_slide()
			_apply_phase1_contact_damage()
			_trail_timer -= delta
			if _trail_timer <= 0.0:
				_spawn_charge_trail()
				_trail_timer = TRAIL_INTERVAL

			var arena_rect := _get_arena_rect()
			var radius: float = 22.0
			var min_x := arena_rect.position.x + radius
			var max_x := arena_rect.end.x - radius
			var min_y := arena_rect.position.y + radius
			var max_y := arena_rect.end.y - radius

			var hit_wall := false
			var hit_normal := Vector2.ZERO

			if global_position.x <= min_x:
				global_position.x = min_x
				hit_wall = true
				hit_normal = Vector2.RIGHT
			elif global_position.x >= max_x:
				global_position.x = max_x
				hit_wall = true
				hit_normal = Vector2.LEFT

			if global_position.y <= min_y:
				global_position.y = min_y
				hit_wall = true
				hit_normal = Vector2.DOWN
			elif global_position.y >= max_y:
				global_position.y = max_y
				hit_wall = true
				hit_normal = Vector2.UP

			if hit_wall:
				_complete_charge_leg(hit_normal)

		State.PIVOT:
			velocity = Vector2.ZERO
			_pivot_timer -= delta
			if _pivot_timer <= 0.0:
				_begin_telegraph()


func _complete_charge_leg(hit_normal: Vector2 = Vector2.ZERO) -> void:
	# Deplete self HP per charge leg (wall impact)
	_health -= CHARGE_SELF_DAMAGE
	_play_wall_bounce_animation(hit_normal)

	if _health <= PHASE2_HP_THRESHOLD:
		_transition_to_phase2()
	else:
		_state = State.PIVOT
		_pivot_timer = PIVOT_DURATION


func _play_wall_bounce_animation(hit_normal: Vector2) -> void:
	if _visual:
		_visual.scale = Vector2(1.0, 1.0)
		_visual.position = Vector2(-20.0, -20.0)
		print(_health)

	if _impact_tween:
		_impact_tween.kill()

	# Rebound knockback away from wall
	var kb_target := global_position + hit_normal * 28.0
	_impact_tween = create_tween()

	# Red self-damage flash
	if _visual:
		_impact_tween.parallel().tween_property(_visual, "modulate", Color(1.0, 0.2, 0.2), 0.06)
		_impact_tween.chain().tween_property(_visual, "modulate", COLOR_PHASE1_PIVOT, 0.15)

	# Smooth knockback position rebound off wall
	_impact_tween.parallel().tween_property(self, "global_position", kb_target, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	_fire_impact_projectiles(hit_normal)
	_spawn_impact_shockwave()


func _spawn_charge_trail() -> void:
	if charge_trail_scene == null:
		return
	var trail: Area2D = charge_trail_scene.instantiate()
	trail.global_position = global_position
	trail.z_index = -1
	trail.scale = Vector2(0.25, 0.25)
	trail.set("grow_time", 0.12)
	trail.set("stay_time", 0.12)
	trail.set("fade_time", 0.20)
	trail.set("damage", 8)
	trail.set("knockback_force", 180.0)
	trail.set("attacker", self)
	get_tree().current_scene.add_child(trail)


func _fire_impact_projectiles(hit_normal: Vector2) -> void:
	if projectile_scene == null:
		return
	var base_angle := hit_normal.angle()
	for offset: float in [-0.45, 0.0, 0.45]:
		var bullet = projectile_scene.instantiate() as BossProjectile
		bullet.global_position = global_position
		bullet.direction = Vector2.from_angle(base_angle + offset)
		bullet.attacker = self
		get_parent().add_child(bullet)


func _spawn_impact_shockwave() -> void:
	if charge_trail_scene == null:
		return
	var shockwave: Area2D = charge_trail_scene.instantiate()
	shockwave.global_position = global_position
	shockwave.z_index = -1
	shockwave.scale = Vector2(0.65, 0.65)
	shockwave.set("grow_time", 0.18)
	shockwave.set("stay_time", 0.15)
	shockwave.set("fade_time", 0.30)
	shockwave.set("damage", 10)
	shockwave.set("knockback_force", 220.0)
	shockwave.set("attacker", self)
	get_tree().current_scene.add_child(shockwave)



func _apply_phase1_contact_damage() -> void:
	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		var collider := collision.get_collider()
		if collider is Node and (collider as Node).is_in_group("player") and collider.has_method("take_damage"):
			collider.take_damage(CHARGE_CONTACT_DAMAGE, global_position, CHARGE_KNOCKBACK_FORCE, self)
			break


func _transition_to_phase2() -> void:
	_current_phase = Phase.PHASE2_AEGIS
	_health = PHASE2_HP_THRESHOLD
	velocity = Vector2.ZERO
	_shield_active = true
	_p2_damage_this_window = 0.0

	if _charge_warning:
		_charge_warning.visible = false
	if _shield_visual:
		_shield_visual.visible = true
		_shield_visual.default_color = COLOR_SHIELD_RING

	_spawn_impact_shockwave()
	_begin_p2_pressure()


func _begin_p2_pressure() -> void:
	_state = State.P2_PRESSURE
	_p2_state_timer = P2_PRESSURE_DURATION
	_p2_fire_timer = 0.65
	_p2_strafe_sign = -_p2_strafe_sign
	if _charge_warning:
		_charge_warning.visible = false
	_set_visual_color(COLOR_PHASE2_SHIELDED)


func _begin_p2_orb_telegraph() -> void:
	_state = State.P2_ORB_TELEGRAPH
	_p2_state_timer = P2_ORB_TELEGRAPH_DURATION
	velocity = Vector2.ZERO
	_orb_aim_direction = _get_cycle_charge_direction()
	_set_visual_color(COLOR_PHASE2_TELEGRAPH)

	if _charge_warning:
		_charge_warning.visible = true
		_charge_warning.default_color = Color(1.0, 0.2, 0.75, 0.85)
		_charge_warning.clear_points()
		_charge_warning.add_point(Vector2.ZERO)
		_charge_warning.add_point(_orb_aim_direction * 420.0)


func _launch_deflect_orb() -> void:
	if _charge_warning:
		_charge_warning.visible = false

	_orb_aim_direction = _get_cycle_charge_direction()
	if deflect_orb_scene == null:
		_begin_p2_pressure()
		return

	var orb := deflect_orb_scene.instantiate() as DeflectOrb
	orb.global_position = global_position + _orb_aim_direction * 30.0
	var boss_volleys := 1 if _health <= PHASE2_HP_THRESHOLD * 0.5 else 0
	get_parent().add_child(orb)
	orb.setup(self, _player, _orb_aim_direction, _get_arena_rect(), boss_volleys)
	_active_orb = orb
	orb.tree_exited.connect(_on_active_orb_exited)

	_state = State.P2_ORB_ACTIVE
	_p2_state_timer = P2_ORB_MAX_WAIT
	_set_visual_color(COLOR_PHASE2_SHIELDED)


func _on_active_orb_exited() -> void:
	_active_orb = null
	if _current_phase == Phase.PHASE2_AEGIS and _state == State.P2_ORB_ACTIVE:
		_begin_p2_pressure()


func _begin_p2_recover_pulse() -> void:
	_state = State.P2_RECOVER_PULSE
	_p2_state_timer = P2_RECOVER_DURATION
	velocity = Vector2.ZERO
	_set_visual_color(COLOR_PHASE2_RECOVER)


func _process_phase2(delta: float) -> void:
	if _shield_visual and _shield_active:
		_shield_visual.rotation += delta * 1.4

	match _state:
		State.P2_PRESSURE:
			_move_phase2_tactical(delta, P2_MOVE_SPEED)
			_p2_fire_timer -= delta
			if _p2_fire_timer <= 0.0:
				_fire_p2_pressure_spread()
				_p2_fire_timer = P2_PRESSURE_FIRE_INTERVAL
			_p2_state_timer -= delta
			if _p2_state_timer <= 0.0:
				_begin_p2_orb_telegraph()

		State.P2_ORB_TELEGRAPH:
			velocity = Vector2.ZERO
			_orb_aim_direction = _get_cycle_charge_direction()
			_p2_state_timer -= delta
			if _charge_warning:
				_charge_warning.clear_points()
				_charge_warning.add_point(Vector2.ZERO)
				_charge_warning.add_point(_orb_aim_direction * 420.0)
				_charge_warning.modulate.a = 0.4 + 0.6 * (1.0 - clampf(_p2_state_timer / P2_ORB_TELEGRAPH_DURATION, 0.0, 1.0))
			if _p2_state_timer <= 0.0:
				_launch_deflect_orb()

		State.P2_ORB_ACTIVE:
			_move_phase2_tactical(delta, P2_MOVE_SPEED * 0.55)
			_p2_state_timer -= delta
			if _p2_state_timer <= 0.0 or not is_instance_valid(_active_orb):
				if is_instance_valid(_active_orb):
					_active_orb.queue_free()
				_active_orb = null
				_begin_p2_pressure()

		State.P2_STUNNED:
			velocity = Vector2.ZERO
			_p2_state_timer -= delta
			if _p2_state_timer <= 0.0:
				_begin_p2_recover_pulse()

		State.P2_RECOVER_PULSE:
			velocity = Vector2.ZERO
			_p2_state_timer -= delta
			if _p2_state_timer <= 0.0:
				_spawn_impact_shockwave()
				_shield_active = true
				_p2_damage_this_window = 0.0
				if _shield_visual:
					_shield_visual.visible = true
					_shield_visual.default_color = COLOR_SHIELD_RING
				_begin_p2_pressure()


func _move_phase2_tactical(_delta: float, speed: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_find_player()
	if _player == null:
		velocity = Vector2.ZERO
		return

	var to_player := _player.global_position - global_position
	var dist := to_player.length()
	var dir := to_player.normalized() if dist > 1.0 else Vector2.RIGHT
	var strafe := Vector2(-dir.y, dir.x) * _p2_strafe_sign

	var radial_weight := 0.0
	if dist > P2_PREFERRED_RANGE + 55.0:
		radial_weight = 0.85
	elif dist < P2_PREFERRED_RANGE - 55.0:
		radial_weight = -0.85

	var desired_dir := (dir * radial_weight + strafe * 0.75).normalized()
	velocity = desired_dir * speed
	move_and_slide()
	_clamp_to_arena()


func _clamp_to_arena() -> void:
	var arena_rect := _get_arena_rect()
	var radius := 24.0
	global_position.x = clampf(global_position.x, arena_rect.position.x + radius, arena_rect.end.x - radius)
	global_position.y = clampf(global_position.y, arena_rect.position.y + radius, arena_rect.end.y - radius)


func _fire_p2_pressure_spread() -> void:
	if projectile_scene == null:
		return
	var aim := _get_cycle_charge_direction()
	var base_angle := aim.angle()
	for offset: float in [-0.28, 0.0, 0.28]:
		var bullet := projectile_scene.instantiate() as BossProjectile
		bullet.global_position = global_position + Vector2.from_angle(base_angle + offset) * 24.0
		bullet.direction = Vector2.from_angle(base_angle + offset)
		bullet.attacker = self
		get_parent().add_child(bullet)


func on_orb_volley_returned() -> void:
	_flash_shield_color(Color(1.0, 0.55, 0.1, 1.0))


func on_deflected_orb_hit(is_super: bool) -> void:
	_active_orb = null
	_shield_active = false
	_p2_damage_this_window = 0.0

	if _shield_visual:
		_shield_visual.visible = false

	if is_super:
		_health -= P2_SUPER_DEFLECT_DAMAGE
		_p2_damage_this_window += P2_SUPER_DEFLECT_DAMAGE
		_animate_blink()
		if _health <= 0.0:
			_die()
			return

	_state = State.P2_STUNNED
	_p2_state_timer = P2_STUN_DURATION_SUPER if is_super else P2_STUN_DURATION_NORMAL
	velocity = Vector2.ZERO
	_set_visual_color(COLOR_PHASE2_VULNERABLE)


func take_damage(damage: float, _attacker_position: Vector2 = Vector2.ZERO, _knockback_force: float = 0.0) -> void:
	# Phase 1: High speed makes boss immune to direct player hits
	if _current_phase == Phase.PHASE1_CHARGING:
		return

	# Phase 2 while shielded: direct hits are blocked until the player deflects an orb
	if _shield_active:
		_flash_shield_color(Color.WHITE)
		return

	# Phase 2 stunned: boss takes real damage up to the per-window cap
	get_tree().call_group("player", "on_damage_dealt", ceili(clampf(damage, 0.0, maxf(_health, 0.0))))
	_health -= damage
	_p2_damage_this_window += damage
	_animate_blink()

	if _health <= 0.0:
		_die()
		return

	if _p2_damage_this_window >= P2_MAX_DAMAGE_PER_WINDOW and _state == State.P2_STUNNED:
		_begin_p2_recover_pulse()


func _die() -> void:
	if is_instance_valid(_active_orb):
		_active_orb.queue_free()
	queue_free()


func _flash_shield_color(flash_color: Color) -> void:
	if _shield_visual == null or not _shield_visual.visible:
		return
	if _shield_tween:
		_shield_tween.kill()
	_shield_tween = create_tween()
	_shield_tween.tween_property(_shield_visual, "default_color", flash_color, 0.05)
	_shield_tween.tween_property(_shield_visual, "default_color", COLOR_SHIELD_RING, 0.14)


func _set_visual_color(color: Color) -> void:
	_base_visual_color = color
	if _visual:
		_visual.modulate = color


func _animate_blink() -> void:
	if _visual == null:
		return
	if _blink_tween:
		_blink_tween.kill()

	var restore_col := _base_visual_color if _base_visual_color != Color() else _visual.modulate
	_blink_tween = create_tween()
	_blink_tween.set_parallel(false)

	for i in range(3):
		_blink_tween.tween_property(_visual, "modulate", Color.RED, 0.08)
		_blink_tween.tween_property(_visual, "modulate", restore_col, 0.08)
