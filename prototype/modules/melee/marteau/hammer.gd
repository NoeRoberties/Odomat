extends ArmModule

@export_range(0, 100, 1) var damage := 20
@export_range(0.0, 20.0, 0.5) var knockback := 7.0
@export_range(0.1, 5.0, 0.1) var impact_distance := 1.0
@export_range(0.1, 5.0, 0.1) var impact_radius := 1.25
@export_range(0.1, 2.0, 0.05) var impact_height := 0.9
@export_range(0.05, 1.0, 0.01) var hit_duration := 0.18
@export_range(0.1, 5.0, 0.05) var cooldown := 0.9

@onready var _hitbox: Hitbox = $Hitbox
@onready var _impact_shape: CylinderShape3D = $Hitbox/CollisionShape3D.shape as CylinderShape3D

var _cooldown_left := 0.0


func _on_equipped() -> void:
	_hitbox.source = player
	_impact_shape.radius = impact_radius


func _on_unequipped() -> void:
	_hitbox.deactivate()


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


func _on_pressed() -> void:
	if _cooldown_left > 0.0:
		return

	_cooldown_left = cooldown
	_hitbox.damage = damage
	_hitbox.knockback = knockback
	var direction := Vector3(player.facing_direction.x, 0.0, player.facing_direction.z).normalized()
	_hitbox.global_position = player.global_position + direction * impact_distance + Vector3.UP * impact_height
	_hitbox.activate(hit_duration)
