extends ArmModule

@export_range(0, 100, 1) var damage := 20
@export_range(0.0, 20.0, 0.5) var knockback := 7.0
@export_range(0.1, 5.0, 0.1) var impact_distance := 1.0
@export_range(0.1, 5.0, 0.1) var impact_radius := 1.25
@export_range(0.1, 5.0, 0.1) var charged_max_radius := 3.0
@export_range(0, 100, 1) var charged_max_damage := 50
@export_range(0.0, 20.0, 0.5) var charged_max_knockback := 12.0
@export_range(0.1, 2.0, 0.05) var impact_height := 0.9
@export_range(0.05, 1.0, 0.05) var charge_threshold := 0.2
@export_range(0.1, 5.0, 0.1) var full_charge_time := 1.5
@export_range(0.05, 1.0, 0.01) var hit_duration := 0.18
@export_range(0.1, 5.0, 0.05) var cooldown := 0.9
@export_range(0.0, 120.0, 1.0, "degrees") var simple_windup_angle := 40.0
@export_range(0.0, 150.0, 1.0, "degrees") var charged_windup_angle := 90.0
@export_range(-180.0, 0.0, 1.0, "degrees") var simple_slam_angle := -75.0
@export_range(-180.0, 0.0, 1.0, "degrees") var charged_slam_angle := -110.0
@export_range(0.01, 0.5, 0.01) var simple_windup_duration := 0.12
@export_range(0.01, 0.5, 0.01) var charged_windup_duration := 0.16
@export_range(0.01, 0.5, 0.01) var strike_duration := 0.1
@export_range(0.01, 0.5, 0.01) var recovery_duration := 0.22
@export_range(0.1, 30.0, 0.1) var charge_follow_speed := 12.0

@onready var _hitbox: Hitbox = $Hitbox
@onready var _impact_shape: CylinderShape3D = $Hitbox/CollisionShape3D.shape as CylinderShape3D
@onready var _attack_pivot: Node3D = $Model/AttackPivot
@onready var _aoe_preview: MeshInstance3D = $AoEPreview

var _cooldown_left := 0.0
var _attack_ready := false
var _aoe_mesh: CylinderMesh
var _attack_tween: Tween


func _ready() -> void:
	super()
	_aoe_mesh = CylinderMesh.new()
	_aoe_mesh.height = 0.04
	_aoe_preview.mesh = _aoe_mesh
	_set_aoe_radius(impact_radius)


func _on_equipped() -> void:
	_hitbox.source = player
	_set_aoe_radius(impact_radius)


func _on_unequipped() -> void:
	_attack_ready = false
	if _attack_tween != null and _attack_tween.is_running():
		_attack_tween.kill()
	_attack_pivot.rotation = Vector3.ZERO
	_aoe_preview.visible = false
	_hitbox.deactivate()


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


func _on_pressed() -> void:
	_attack_ready = _cooldown_left <= 0.0
	if not _attack_ready:
		return
	if _attack_tween != null and _attack_tween.is_running():
		_attack_tween.kill()
	_attack_pivot.rotation = Vector3.ZERO
	_aoe_preview.visible = false


func _on_held(held_time: float, delta: float) -> void:
	if not _attack_ready or held_time < charge_threshold:
		return

	var charge_ratio := _charge_ratio(held_time)
	_set_attack_power(charge_ratio)
	_set_aoe_preview(player.global_position)
	_aoe_preview.visible = true
	var target_angle := deg_to_rad(charged_windup_angle) * charge_ratio
	var follow := 1.0 - exp(-charge_follow_speed * delta)
	_attack_pivot.rotation.x = lerpf(_attack_pivot.rotation.x, target_angle, follow)


func _on_released(held_time: float) -> void:
	if not _attack_ready:
		return
	_attack_ready = false

	_cooldown_left = cooldown
	var charged := held_time >= charge_threshold
	var charge_ratio := _charge_ratio(held_time) if charged else 0.0
	_set_attack_power(charge_ratio)

	var direction := Vector3(player.facing_direction.x, 0.0, player.facing_direction.z).normalized()
	var impact_position := player.global_position + Vector3.UP * impact_height
	if not charged:
		impact_position += direction * impact_distance
	_hitbox.global_position = impact_position
	_set_aoe_preview(impact_position)
	_aoe_preview.visible = true
	_play_attack_animation(charged, charge_ratio)


func _charge_ratio(held_time: float) -> float:
	var charge_span := maxf(full_charge_time - charge_threshold, 0.01)
	return clampf((held_time - charge_threshold) / charge_span, 0.0, 1.0)


func _set_attack_power(charge_ratio: float) -> void:
	_set_aoe_radius(lerpf(impact_radius, charged_max_radius, charge_ratio))
	_hitbox.damage = roundi(lerpf(damage, charged_max_damage, charge_ratio))
	_hitbox.knockback = lerpf(knockback, charged_max_knockback, charge_ratio)


func _set_aoe_radius(radius: float) -> void:
	_impact_shape.radius = radius
	_aoe_mesh.top_radius = radius
	_aoe_mesh.bottom_radius = radius


func _set_aoe_preview(impact_position: Vector3) -> void:
	_aoe_preview.global_position = Vector3(
		impact_position.x,
		player.global_position.y + 0.04,
		impact_position.z)


func _play_attack_animation(charged: bool, charge_ratio: float) -> void:
	if _attack_tween != null and _attack_tween.is_running():
		_attack_tween.kill()

	_attack_tween = create_tween()
	if charged:
		var windup_angle := deg_to_rad(charged_windup_angle) * charge_ratio
		_attack_tween.tween_property(
			_attack_pivot, "rotation:x", windup_angle, charged_windup_duration
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_attack_tween.tween_property(
			_attack_pivot, "rotation:x", deg_to_rad(simple_windup_angle), simple_windup_duration
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	var slam_angle := lerpf(simple_slam_angle, charged_slam_angle, charge_ratio)
	_attack_tween.tween_property(
		_attack_pivot, "rotation:x", deg_to_rad(slam_angle), strike_duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_attack_tween.tween_callback(_hitbox.activate.bind(hit_duration))
	_attack_tween.tween_property(
		_attack_pivot, "rotation:x", 0.0, recovery_duration
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_attack_tween.tween_callback(func() -> void: _aoe_preview.visible = false)
