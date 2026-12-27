## Robot joueur : déplacement, dash, esquive parfaite et interactions.
## Les actions des modules passent par `loadout`. Le joueur n'a pas de points de vie :
## un coup le repousse et émet `hit_taken`.
class_name Player
extends CharacterBody3D

signal hit_taken(hit: Hit)
## Un coup du joueur a touché une cible.
signal hit_dealt(hit: Hit)
signal perfect_dodged
signal interactable_changed(interactable: Interactable)

@export var move_speed := 6.0
@export var acceleration := 60.0
@export var gravity := 25.0
## Vitesse à laquelle le robot se tourne vers sa direction.
@export var turn_speed := 18.0
@export var invulnerability_after_hit := 0.4
## Durée pendant laquelle une riposte reste disponible après une esquive parfaite.
@export var riposte_duration := 1.2

## Direction dans laquelle agit le robot : la dernière direction de déplacement.
var facing_direction := Vector3.FORWARD
var riposte_time_left := 0.0
## Réglés par les modules : 1 = normal.
var speed_multiplier := 1.0
var knockback_multiplier := 1.0
## Taille du robot et de ses zones de collision : 1 = normale. Voir set_size().
var size := 1.0
var focused_interactable: Interactable = null

var _knockback := Vector3.ZERO
var _invulnerability := 0.0
var _dodged_this_dash := false
var _spawn_transform: Transform3D

@onready var dash: Dash = $Dash
@onready var loadout: Loadout = $Loadout
@onready var _robot: Robot = $Robot
## Forme commune au corps, à la hurtbox et au fantôme d'esquive.
@onready var _body_shape: CapsuleShape3D = $CollisionShape3D.shape
@onready var _base_radius := _body_shape.radius
@onready var _base_height := _body_shape.height
@onready var _interaction_area: Area3D = $InteractionArea
## Reste au point de départ du dash : quitter la zone d'un coup au dernier moment
## compte ainsi comme une esquive parfaite.
@onready var _dodge_ghost: Hurtbox = $DodgeGhost


func _ready() -> void:
	add_to_group("player")
	_spawn_transform = global_transform
	($Hurtbox as Hurtbox).hit_received.connect(_on_hit_received)
	_dodge_ghost.hit_received.connect(_on_ghost_hit)


func _unhandled_input(event: InputEvent) -> void:
	if DevTools.free_camera:
		return
	if event.is_action_pressed("dash"):
		start_dash()
	elif event.is_action_pressed("interact") and focused_interactable != null:
		get_viewport().set_input_as_handled()
		focused_interactable.interact(self)


func _physics_process(delta: float) -> void:
	_invulnerability = maxf(_invulnerability - delta, 0.0)
	riposte_time_left = maxf(riposte_time_left - delta, 0.0)
	_dodge_ghost.visible = dash.is_in_perfect_window()
	_update_facing(delta)
	_update_velocity(delta)
	move_and_slide()
	_robot.animate(get_real_velocity(), move_speed * speed_multiplier, dash.is_dashing(), delta)
	_update_interactable()
	if global_position.y < -10.0:
		respawn()


func start_dash() -> void:
	var direction := get_move_direction()
	if direction.is_zero_approx():
		direction = facing_direction
	if dash.try_start(direction):
		_dodged_this_dash = false
		_dodge_ghost.global_position = global_position


func get_move_direction() -> Vector3:
	if DevTools.free_camera:
		return Vector3.ZERO
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return Vector3(input.x, 0.0, input.y)


## Pour un module de bras : renvoie true et dépense la riposte si elle est disponible.
func consume_riposte() -> bool:
	var available := riposte_time_left > 0.0
	riposte_time_left = 0.0
	return available


func apply_knockback(impulse: Vector3) -> void:
	_knockback = impulse


## Agrandit le robot et ses zones de collision, les pieds restant au sol.
func set_size(value: float) -> void:
	size = value
	_robot.size = value
	_body_shape.height = _base_height * value
	_body_shape.radius = _base_radius * value
	for path: NodePath in [^"CollisionShape3D", ^"Hurtbox/CollisionShape3D", ^"DodgeGhost/CollisionShape3D"]:
		(get_node(path) as Node3D).position.y = _base_height * value / 2.0


func respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	riposte_time_left = 0.0
	dash.reset()


func _update_velocity(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if dash.is_dashing():
		horizontal = dash.direction * dash.speed
	else:
		var speed := move_speed * speed_multiplier
		horizontal = horizontal.limit_length(speed)
		horizontal = horizontal.move_toward(get_move_direction() * speed, acceleration * delta)
	if _knockback.length() > 0.1:
		horizontal = _knockback
		_knockback = _knockback.move_toward(Vector3.ZERO, 40.0 * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * delta


## Le robot se tourne vers sa direction de déplacement, ou de dash.
func _update_facing(delta: float) -> void:
	var target := dash.direction if dash.is_dashing() else get_move_direction()
	if target.length() > 0.1:
		facing_direction = target.normalized()
	var angle := atan2(-facing_direction.x, -facing_direction.z)
	_robot.rotation.y = lerp_angle(_robot.rotation.y, angle, 1.0 - exp(-turn_speed * delta))


func _update_interactable() -> void:
	var closest: Interactable = null
	var closest_distance := INF
	for area in _interaction_area.get_overlapping_areas():
		var candidate := area as Interactable
		if candidate == null or not candidate.enabled:
			continue
		var distance := global_position.distance_squared_to(candidate.global_position)
		if distance < closest_distance:
			closest = candidate
			closest_distance = distance
	if closest != focused_interactable:
		focused_interactable = closest
		interactable_changed.emit(closest)


func _on_hit_received(hit: Hit) -> void:
	if dash.is_dashing():
		_try_perfect_dodge(hit)
		return
	if _invulnerability > 0.0 or loadout.try_parry(hit):
		return
	_invulnerability = invulnerability_after_hit
	apply_knockback(hit.direction * hit.knockback * knockback_multiplier)
	FloatingText.spawn(self, "Touché", Color(1.0, 0.35, 0.3))
	hit_taken.emit(hit)


func _on_ghost_hit(hit: Hit) -> void:
	_try_perfect_dodge(hit)


func _try_perfect_dodge(hit: Hit) -> void:
	if not hit.is_heavy or not dash.is_in_perfect_window() or _dodged_this_dash:
		return
	_dodged_this_dash = true
	riposte_time_left = riposte_duration
	FloatingText.spawn(self, "Esquive parfaite !", Color(0.75, 0.5, 1.0))
	perfect_dodged.emit()
