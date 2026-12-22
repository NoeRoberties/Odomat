## Mannequin immobile qui frappe autour de lui à intervalle régulier.
extends Enemy

const STRIKE_DURATION := 0.12

var _time := 0.0

@onready var _hitbox: Hitbox = $Hitbox
@onready var _telegraph: MeshInstance3D = $Telegraph


func _on_ready() -> void:
	_hitbox.source = self
	_hitbox.damage = data.attack_damage
	_hitbox.knockback = data.attack_knockback
	_hitbox.is_heavy = data.attack_is_heavy
	_on_reset()


func _ai(delta: float) -> void:
	_time += delta
	var windup_start := data.attack_interval - data.attack_windup
	var progress := clampf((_time - windup_start) / data.attack_windup, 0.0, 1.0)
	_telegraph.visible = progress > 0.0
	_telegraph.scale = Vector3(maxf(progress, 0.01), 1.0, maxf(progress, 0.01))
	if _time >= data.attack_interval:
		_strike()


func _strike() -> void:
	_time = 0.0
	_hitbox.activate(STRIKE_DURATION)
	_visual.rotation.y = 0.0
	create_tween().tween_property(_visual, "rotation:y", TAU, 0.3)


func _on_reset() -> void:
	_time = 0.0
	_hitbox.deactivate()
	_telegraph.visible = false
