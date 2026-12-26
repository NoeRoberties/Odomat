## Dash commun à tous les robots, indépendant des modules.
class_name Dash
extends Node

signal charges_changed(charges: int)

@export var max_charges := 2
@export var speed := 16.0
@export var duration := 0.2
## Temps pour récupérer une charge.
@export var recharge_time := 0.9
## Début du dash pendant lequel un coup puissant donne une esquive parfaite.
@export var perfect_window := 0.15

var charges := 0
var direction := Vector3.ZERO

var _elapsed := INF
var _recharge := 0.0


func _ready() -> void:
	charges = max_charges


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if charges >= max_charges:
		return
	_recharge += delta
	if _recharge >= recharge_time:
		_recharge = 0.0
		_set_charges(charges + 1)


func is_dashing() -> bool:
	return _elapsed < duration


func get_remaining_duration() -> float:
	if not is_dashing():
		return 0.0
	return maxf(duration - _elapsed, 0.0)


func is_in_perfect_window() -> bool:
	return _elapsed <= perfect_window


## Progression de la charge en cours de récupération, de 0 à 1.
func get_recharge_ratio() -> float:
	return clampf(_recharge / recharge_time, 0.0, 1.0)


func try_start(new_direction: Vector3) -> bool:
	if is_dashing() or charges <= 0 or new_direction.is_zero_approx():
		return false
	direction = new_direction.normalized()
	_elapsed = 0.0
	_set_charges(charges - 1)
	return true


## À appeler par un module pour son attaque dashée. Le dash en cours a déjà coûté
## une charge ; la seconde est dépensée ici, soit 2 au total.
func try_dash_attack() -> bool:
	if not is_dashing() or charges <= 0:
		return false
	_set_charges(charges - 1)
	return true


func reset() -> void:
	_elapsed = INF
	_recharge = 0.0
	_set_charges(max_charges)


func _set_charges(value: int) -> void:
	charges = clampi(value, 0, max_charges)
	charges_changed.emit(charges)
