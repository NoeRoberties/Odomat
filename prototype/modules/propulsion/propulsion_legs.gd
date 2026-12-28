class_name PropulsionLegs
extends LegsModule

@export_range(0.0, 20.0, 0.1) var lift_speed := 4.5
@export_range(0.0, 2.0, 0.05) var lift_duration := 0.6
@export_range(0.0, 40.0, 0.5) var dive_speed := 14.0
@export_range(0, 100, 1) var impact_damage := 25
@export_range(0.0, 30.0, 0.5) var impact_knockback := 8.0
## Réserve de vol maximale, en secondes.
@export_range(0.1, 15.0, 0.1) var flight_capacity := 3.0
## Temps nécessaire pour recharger une réserve vide au sol.
@export_range(0.1, 15.0, 0.1) var recharge_duration := 2.0

var _propulsion_held := false
var _diving := false
var _block_propulsion_until_release := false
var fuel_remaining := 0.0

@onready var _impact_hitbox: Hitbox = $ImpactHitbox


func _ready() -> void:
	super()
	fuel_remaining = flight_capacity


func get_fuel_ratio() -> float:
	return clampf(fuel_remaining / flight_capacity, 0.0, 1.0)


func _on_equipped() -> void:
	_impact_hitbox.source = player
	_impact_hitbox.damage = impact_damage
	_impact_hitbox.knockback = impact_knockback


func _on_pressed() -> void:
	if _diving or _block_propulsion_until_release or fuel_remaining <= 0.0:
		return
	_propulsion_held = true
	player.start_module_propulsion(lift_speed, lift_duration)


func _on_released(_held_time: float) -> void:
	_propulsion_held = false
	_block_propulsion_until_release = false
	if not _diving:
		player.release_module_propulsion()


func _try_intercept_module_press(pressed_slot: ModuleData.Slot) -> bool:
	if pressed_slot not in [ModuleData.Slot.RIGHT_ARM, ModuleData.Slot.LEFT_ARM]:
		return false
	if player.is_on_floor():
		return false
	if _diving:
		return true
	_diving = true
	_block_propulsion_until_release = _propulsion_held
	_propulsion_held = false
	player.start_module_dive(dive_speed)
	return true


func _physics_process(_delta: float) -> void:
	if player.is_on_floor():
		fuel_remaining = minf(fuel_remaining + flight_capacity / recharge_duration * _delta, flight_capacity)
	else:
		fuel_remaining = maxf(fuel_remaining - _delta, 0.0)
		if fuel_remaining <= 0.0 and _propulsion_held:
			_propulsion_held = false
			player.release_module_propulsion()

	if not _diving or not player.is_on_floor():
		return
	_diving = false
	player.stop_module_vertical_control()
	_impact_hitbox.activate(0.18)


func _on_unequipped() -> void:
	_propulsion_held = false
	_diving = false
	_block_propulsion_until_release = false
	_impact_hitbox.deactivate()
	player.stop_module_vertical_control()
