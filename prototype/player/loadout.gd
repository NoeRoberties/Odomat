## Équipe les modules sur le robot et leur transmet leur bouton.
class_name Loadout
extends Node

signal module_changed(slot: ModuleData.Slot, data: ModuleData)

const ACTIONS := {
	ModuleData.Slot.RIGHT_ARM: &"module_right_arm",
	ModuleData.Slot.LEFT_ARM: &"module_left_arm",
	ModuleData.Slot.LEGS: &"module_legs",
	ModuleData.Slot.CORE: &"module_core",
}
const SPECIAL_ACTIONS := {
	ModuleData.Slot.RIGHT_ARM: &"special_right_arm",
	ModuleData.Slot.LEFT_ARM: &"special_left_arm",
}

@export var player: Player
@export var robot: Robot

var _modules: Dictionary[ModuleData.Slot, Module] = {}
var _held_times: Dictionary[ModuleData.Slot, float] = {}


func _ready() -> void:
	for slot: ModuleData.Slot in ACTIONS:
		var data := ModuleCatalog.default_for(slot)
		if data != null:
			equip(data, slot)


func equip(data: ModuleData, slot: ModuleData.Slot) -> void:
	if not data.fits(slot):
		push_error("« %s » ne va pas sur cet emplacement." % data.display_name)
		return
	unequip(slot)
	var module := data.scene.instantiate() as Module
	if module == null:
		push_error("La racine de la scène de « %s » doit hériter de Module." % data.display_name)
		return
	module.data = data
	module.player = player
	module.slot = slot
	_modules[slot] = module
	robot.get_mount(slot).add_child(module)
	module._on_equipped()
	module_changed.emit(slot, data)


func unequip(slot: ModuleData.Slot) -> void:
	var module := get_module(slot)
	if module == null:
		return
	_release(slot)
	module._on_unequipped()
	_modules.erase(slot)
	module.queue_free()


func get_module(slot: ModuleData.Slot) -> Module:
	return _modules.get(slot)


func _unhandled_input(event: InputEvent) -> void:
	if DevTools.free_camera:
		return
	for slot: ModuleData.Slot in ACTIONS:
		if event.is_action_pressed(ACTIONS[slot]) and get_module(slot) != null:
			_held_times[slot] = 0.0
			get_module(slot)._on_pressed()
	for slot: ModuleData.Slot in SPECIAL_ACTIONS:
		if event.is_action_pressed(SPECIAL_ACTIONS[slot]) and get_module(slot) != null:
			get_module(slot)._on_special_pressed()


func _physics_process(delta: float) -> void:
	for slot: ModuleData.Slot in _held_times.keys():
		# Lire l'état réel évite un bouton « coincé » si le relâchement a lieu dans un menu.
		if DevTools.free_camera or not Input.is_action_pressed(ACTIONS[slot]):
			_release(slot)
			continue
		_held_times[slot] += delta
		get_module(slot)._on_held(_held_times[slot], delta)


func _release(slot: ModuleData.Slot) -> void:
	if not _held_times.has(slot):
		return
	var held_time := _held_times[slot]
	_held_times.erase(slot)
	get_module(slot)._on_released(held_time)
