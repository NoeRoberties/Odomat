## Base de tous les ennemis : PV, recul, mort, réapparition et gel de l'IA.
## Le comportement se code dans `_ai`. Voir docs/configurer-un-ennemi.md.
class_name Enemy
extends CharacterBody3D

signal hit_taken(hit: Hit)
signal died

const GRAVITY := 25.0

@export var data: EnemyData

var health: Health

var _knockback := Vector3.ZERO
var _pending_launch_velocity := 0.0
var _spawn_transform: Transform3D
var _respawn_left := 0.0
var _hit_tween: Tween

@onready var _hurtbox: Hurtbox = $Hurtbox
@onready var _visual: Node3D = $Visual
@onready var _label: Label3D = $HealthLabel


func _ready() -> void:
	add_to_group("enemies")
	_spawn_transform = global_transform
	health = Health.new()
	health.maximum = data.max_health
	health.changed.connect(_update_label)
	health.died.connect(_die)
	add_child(health)
	_hurtbox.hit_received.connect(_on_hit_received)
	_on_ready()


func _physics_process(delta: float) -> void:
	if health.is_dead():
		_wait_for_respawn(delta)
		return
	velocity.x = 0.0
	velocity.z = 0.0
	if not DevTools.ai_frozen:
		_ai(delta)
	if _knockback.length() > 0.1:
		velocity.x = _knockback.x
		velocity.z = _knockback.z
		_knockback = _knockback.move_toward(Vector3.ZERO, 40.0 * delta)
	if _pending_launch_velocity > 0.0:
		velocity.y = maxf(velocity.y, _pending_launch_velocity)
		_pending_launch_velocity = 0.0
	elif is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()


## À surcharger : initialisation propre à l'ennemi.
func _on_ready() -> void:
	pass


## À surcharger : comportement. Pour se déplacer, écrire velocity.x et velocity.z.
## N'est pas appelé quand l'IA est figée ou que l'ennemi est mort.
func _ai(_delta: float) -> void:
	pass


## À surcharger : annuler ici les attaques en cours (mort ou réinitialisation).
func _on_reset() -> void:
	pass


## Joueur actuel, ou null s'il n'y en a pas.
func get_player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func reset() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	_pending_launch_velocity = 0.0
	_set_alive(true)
	health.reset()
	_on_reset()


func _on_hit_received(hit: Hit) -> void:
	if health.is_dead():
		return
	FloatingText.spawn(self, str(hit.damage), Color(1.0, 0.85, 0.3))
	_knockback = hit.direction * hit.knockback * data.knockback_factor
	_pending_launch_velocity = maxf(
		_pending_launch_velocity,
		hit.launch_velocity * data.launch_factor)
	_play_hit_feedback()
	hit_taken.emit(hit)
	health.take(hit.damage)


func _die() -> void:
	_on_reset()
	died.emit()
	if data.respawn_delay < 0.0:
		queue_free()
		return
	_respawn_left = data.respawn_delay
	_set_alive(false)


func _wait_for_respawn(delta: float) -> void:
	_respawn_left -= delta
	if _respawn_left <= 0.0:
		reset()


func _set_alive(alive: bool) -> void:
	visible = alive
	($CollisionShape3D as CollisionShape3D).set_deferred("disabled", not alive)
	_hurtbox.set_deferred("monitorable", alive)


func _update_label(current: int, maximum: int) -> void:
	_label.text = "%s\n%d / %d" % [data.display_name, current, maximum]


func _play_hit_feedback() -> void:
	if _hit_tween != null:
		_hit_tween.kill()
	_visual.scale = Vector3(1.2, 0.85, 1.2)
	_hit_tween = create_tween()
	_hit_tween.tween_property(_visual, "scale", Vector3.ONE, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
