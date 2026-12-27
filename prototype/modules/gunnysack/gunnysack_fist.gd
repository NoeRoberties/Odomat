## Poing de GunnySack : un coup lent, précédé d'un élan, qui fait très mal.
extends ArmModule

## Temps entre deux coups, élan compris.
@export var attack_interval := 1.2
## Durée de l'élan avant l'impact.
@export var windup := 0.35
@export var strike_duration := 0.12
@export_range(-180.0, 180.0, 1.0, "degrees") var windup_angle := -75.0
@export_range(-180.0, 180.0, 1.0, "degrees") var strike_angle := 85.0

## Temps depuis le début du coup.
var _elapsed := INF

@onready var _hitbox: Hitbox = $Hitbox


func _on_equipped() -> void:
	_hitbox.source = player


func _on_pressed() -> void:
	if _elapsed >= attack_interval:
		_elapsed = 0.0


func _physics_process(delta: float) -> void:
	var before := _elapsed
	_elapsed += delta
	if before < windup and _elapsed >= windup:
		_hitbox.activate(strike_duration)


func _animate_walk(gait: Gait) -> void:
	super(gait)
	if _elapsed >= attack_interval:
		return
	var rest := _model.rotation.x
	var back := deg_to_rad(windup_angle)
	var front := deg_to_rad(strike_angle)
	if _elapsed < windup:
		_model.rotation.x = lerpf(rest, back, ease(_elapsed / windup, 0.4))
	elif _elapsed < windup + strike_duration:
		_model.rotation.x = lerpf(back, front, (_elapsed - windup) / strike_duration)
	else:
		var recovery := (_elapsed - windup - strike_duration) / (attack_interval - windup - strike_duration)
		_model.rotation.x = lerpf(front, rest, ease(recovery, -2.0))
	_forearm.rotation.x = 0.0
