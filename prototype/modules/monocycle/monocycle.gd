## Monoroue. Maintenir le bouton en roulant consomme la jauge de boost et accélère
## progressivement. Après `ram_delay` secondes de boost, le robot percute les ennemis
## sur son chemin et les traverse, jusqu'à la fin du boost.
extends Module

const ENEMY_BODY_LAYER := 3

@export_group("Boost")
## Durée de boost avec une jauge pleine, en secondes.
@export var boost_duration := 3.0
## Temps pour remplir une jauge vide, en secondes.
@export var recharge_duration := 4.0
## Attente après un boost avant que la jauge ne remonte.
@export var recharge_delay := 0.6
## Vitesse ajoutée au maximum à celle du robot, en m/s.
@export var max_speed_bonus := 8.0
## Vitesse gagnée par seconde de boost.
@export var boost_acceleration := 4.0
## Vitesse perdue par seconde après le boost.
@export var boost_deceleration := 16.0
## Sous cette vitesse réelle (arrêt, mur, demi-tour), l'élan est perdu.
@export var min_speed := 3.0

@export_group("Percussion")
## Durée de boost sans interruption avant de percuter les ennemis.
@export var ram_delay := 1.2
@export var ram_damage := 25
@export var ram_knockback := 10.0

@export_group("Visuel")
@export var wheel_radius := 0.285
@export var ram_glow_energy := 1.5

## Boost restant, de 0 à 1.
var gauge := 1.0

var _held := false
var _boost_time := 0.0
var _since_boost := INF
var _is_ramming := false

@onready var _hitbox: Hitbox = $Hitbox
@onready var _glow: OmniLight3D = $RamGlow
@onready var _wheel: Node3D = $Model.find_child("Wheel", true, false)


func _on_equipped() -> void:
	_hitbox.source = player
	_hitbox.damage = ram_damage
	_hitbox.knockback = ram_knockback
	player.loadout.robot.is_rolling = true


func _on_unequipped() -> void:
	_set_ramming(false)
	player.speed_bonus = 0.0
	player.loadout.robot.is_rolling = false


func _on_pressed() -> void:
	_held = true


func _on_released(_held_time: float) -> void:
	_held = false


func get_gauge() -> float:
	return gauge


func is_ramming() -> bool:
	return _is_ramming


func _physics_process(delta: float) -> void:
	if _can_boost():
		_boost(delta)
	else:
		_recover(delta)
	_set_ramming(_boost_time >= ram_delay)
	_glow.light_energy = ram_glow_energy * (1.0 if _is_ramming else 0.3 * _boost_time / ram_delay)
	# L'avant est -Z : la roue tourne dans le sens négatif autour de X.
	var forward_speed := player.get_real_velocity().dot(-global_basis.z)
	_wheel.rotation.x = wrapf(_wheel.rotation.x - forward_speed * delta / wheel_radius, -PI, PI)


func _can_boost() -> bool:
	var velocity := player.get_real_velocity()
	var speed := Vector2(velocity.x, velocity.z).length()
	return _held and speed >= min_speed and not player.get_move_direction().is_zero_approx()


func _boost(delta: float) -> void:
	_boost_time += delta
	_since_boost = 0.0
	player.speed_bonus = minf(player.speed_bonus + boost_acceleration * delta, max_speed_bonus)
	gauge = maxf(gauge - delta / boost_duration, 0.0)
	if gauge <= 0.0:
		# Jauge vide : il faut relâcher puis appuyer de nouveau.
		_held = false


func _recover(delta: float) -> void:
	_boost_time = 0.0
	_since_boost += delta
	player.speed_bonus = maxf(player.speed_bonus - boost_deceleration * delta, 0.0)
	if _since_boost >= recharge_delay:
		gauge = minf(gauge + delta / recharge_duration, 1.0)


## Chaque ennemi est touché une seule fois par percussion.
func _set_ramming(active: bool) -> void:
	if active == _is_ramming:
		return
	_is_ramming = active
	# Sans cela, le robot s'arrêterait net contre le premier ennemi.
	player.set_collision_mask_value(ENEMY_BODY_LAYER, not active)
	if active:
		_hitbox.activate(INF)
	else:
		_hitbox.deactivate()
