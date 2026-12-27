## Core GunnySack. Son ultime transforme le robot en armure géante : poing lourd, bouclier
## à épines et jambes lourdes. Les dégâts pris et infligés remplissent une jauge,
## libérée à la fin en une onde de choc proportionnelle.
extends Module

@export_group("Ultime")
@export var duration := 8.0
## Temps de recharge, compté à partir de la fin de l'ultime.
@export var cooldown := 15.0
@export var size := 2.0
@export var transform_time := 0.35
## Part du recul encore subie pendant l'ultime.
@export_range(0.0, 1.0, 0.05) var knockback_taken := 0.15

@export_group("Modules de l'ultime")
@export var right_arm: ModuleData
@export var left_arm: ModuleData
@export var legs: ModuleData

@export_group("Onde de choc")
@export var shockwave_scene: PackedScene
## Dégâts cumulés pour remplir la jauge.
@export var gauge_max := 300.0
## Dégâts et rayon de l'onde quand la jauge est pleine.
@export var shockwave_damage := 600.0
@export var shockwave_radius := 14.0

var gauge := 0.0
var time_left := 0.0
var cooldown_left := 0.0

var _size_tween: Tween

@onready var _armor: Node3D = $Armor


func _on_equipped() -> void:
	player.hit_taken.connect(_fill_gauge)
	player.hit_dealt.connect(_fill_gauge)


func _on_unequipped() -> void:
	if is_active():
		_end()
	if _size_tween != null:
		_size_tween.kill()
		player.set_size(1.0)


func is_active() -> bool:
	return time_left > 0.0


func _on_pressed() -> void:
	if is_active() or cooldown_left > 0.0:
		return
	time_left = duration
	gauge = 0.0
	_armor.visible = true
	player.knockback_multiplier = knockback_taken
	player.loadout.override_module(right_arm, ModuleData.Slot.RIGHT_ARM)
	player.loadout.override_module(left_arm, ModuleData.Slot.LEFT_ARM)
	player.loadout.override_module(legs, ModuleData.Slot.LEGS)
	_resize(size)


func _physics_process(delta: float) -> void:
	if not is_active():
		cooldown_left = maxf(cooldown_left - delta, 0.0)
		return
	time_left -= delta
	if not is_active():
		_end()
		_release_shockwave()
		_resize(1.0)


## Rend au robot son équipement normal.
func _end() -> void:
	time_left = 0.0
	cooldown_left = cooldown
	_armor.visible = false
	player.knockback_multiplier = 1.0
	for slot: ModuleData.Slot in [ModuleData.Slot.RIGHT_ARM, ModuleData.Slot.LEFT_ARM, ModuleData.Slot.LEGS]:
		player.loadout.restore_module(slot)


func _release_shockwave() -> void:
	if gauge <= 0.0:
		return
	var ratio := gauge / gauge_max
	var wave := shockwave_scene.instantiate() as GunnysackShockwave
	wave.source = player
	wave.damage = ceili(shockwave_damage * ratio)
	wave.max_radius = shockwave_radius * ratio
	get_tree().current_scene.add_child(wave)
	wave.global_position = player.global_position
	gauge = 0.0


func _resize(target: float) -> void:
	if _size_tween != null:
		_size_tween.kill()
	_size_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_size_tween.tween_method(player.set_size, player.size, target, transform_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _fill_gauge(hit: Hit) -> void:
	if is_active():
		gauge = minf(gauge + hit.damage, gauge_max)
