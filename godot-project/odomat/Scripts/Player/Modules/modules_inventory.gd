## Singleton (AutoLoad) qui gère les modules équipés du robot et son inventaire.
##
## Accès depuis n'importe quel script :
##   ModulesInventory.equip(module_scene)
##   var slot_content : PackedScene = ModulesInventory.equipped["right_arm"]
extends Node


## Émis quand un module est équipé. Paramètres : clé du slot, ModuleData.
signal module_equipped(slot: String, module: ModuleData)

## Émis quand un module est retiré. Paramètre : clé du slot.
signal module_unequipped(slot: String)

## Dossier des scènes des modules.
const CHIPS_SCENES_DIR := "res://Scenes/Player/Modules/Chips"
const LEFT_ARMS_SCENES_DIR := "res://Scenes/Player/Modules/LeftArms"
const RIGHT_ARMS_SCENES_DIR := "res://Scenes/Player/Modules/RightArms"
const LEGS_SCENES_DIR := "res://Scenes/Player/Modules/Legs"
const CORES_SCENES_DIR := "res://Scenes/Player/Modules/Cores"

## Modules équipés au démarrage en priorité (sinon : premier module par ordre alphabétique).
const DEFAULT_MODULE_PATHS: Array[String] = [
	"res://Scenes/Player/Modules/RightArms/RightArmSword.tscn",
]

## Modules (scènes) actuellement équipés. Valeur null = emplacement vide.
var equipped: Dictionary = {
	"right_arm":  null,
	"left_arm":   null,
	"legs":       null,
	"brain_chip": null,
	"core":       null,
}

## Tous les modules que le joueur possède (son "sac") sous forme de scènes.
var inventory: Array[PackedScene] = []

## Modules remplacés par les linked_modules du core équipé : slot → { linked, previous }.
var _replaced_by_core: Dictionary = {}


func _instantiate_module(module_scene: PackedScene) -> Module:
	if module_scene == null:
		return null

	var instance := module_scene.instantiate()
	if instance is Module:
		return instance as Module

	if instance is Node:
		(instance as Node).queue_free()
	push_warning("Ignored scene that does not inherit Module: %s" % module_scene.resource_path)
	return null


func _ready() -> void:
	_load_modules_from_dir(CHIPS_SCENES_DIR)
	_load_modules_from_dir(LEFT_ARMS_SCENES_DIR)
	_load_modules_from_dir(RIGHT_ARMS_SCENES_DIR)
	_load_modules_from_dir(LEGS_SCENES_DIR)
	_load_modules_from_dir(CORES_SCENES_DIR)
	inventory.sort_custom(func(a: PackedScene, b: PackedScene) -> bool:
		var data_a := get_module_data(a)
		var data_b := get_module_data(b)
		if data_a == null:
			return false
		if data_b == null:
			return true
		return data_a.module_name.nocasecmp_to(data_b.module_name) < 0
	)
	_equip_default_modules()


# ── API publique ──────────────────────────────────────────────────────────────

## Équipe un module sur son emplacement. Remplace le module déjà présent.
func equip(module_scene: PackedScene) -> void:
	var data := get_module_data(module_scene)
	if data == null:
		return

	var slot := slot_key(data.slot)
	if slot == "core":
		_restore_replaced_modules()
	equipped[slot] = module_scene
	module_equipped.emit(slot, data)
	for linked_scene in data.linked_modules:
		_equip_linked_module(linked_scene)


## Retire le module de l'emplacement donné (clé string).
func unequip(slot: String) -> void:
	equipped[slot] = null
	module_unequipped.emit(slot)
	if slot == "core":
		_restore_replaced_modules()


func _equip_linked_module(module_scene: PackedScene) -> void:
	var slot := slot_key(get_module_data(module_scene).slot)
	_replaced_by_core[slot] = { "linked": module_scene, "previous": equipped[slot] }
	equip(module_scene)


## Ne touche pas aux emplacements que le joueur a changés depuis.
func _restore_replaced_modules() -> void:
	var replaced := _replaced_by_core
	_replaced_by_core = {}
	for slot: String in replaced:
		if equipped[slot] != replaced[slot].linked:
			continue
		if replaced[slot].previous == null:
			unequip(slot)
		else:
			equip(replaced[slot].previous)


func get_module_data(module_scene: PackedScene) -> ModuleData:
	var module_instance := _instantiate_module(module_scene)
	if module_instance == null:
		return null

	var data := module_instance.module_data
	module_instance.queue_free()
	return data


func get_equipped_module_data(slot: String) -> ModuleData:
	return get_module_data(equipped.get(slot, null) as PackedScene)


func create_equipped_module_instance(slot: String) -> Module:
	return _instantiate_module(equipped.get(slot, null) as PackedScene)


## Convertit un enum ModuleData.Slot en clé string utilisée dans equipped/SLOTS.
func slot_key(slot_enum: ModuleData.Slot) -> String:
	match slot_enum:
		ModuleData.Slot.RIGHT_ARM:  return "right_arm"
		ModuleData.Slot.LEFT_ARM:   return "left_arm"
		ModuleData.Slot.LEGS:       return "legs"
		ModuleData.Slot.BRAIN_CHIP: return "brain_chip"
		ModuleData.Slot.CORE:       return "core"
	return ""


# ── Inventaire de test ────────────────────────────────────────────────────────
## Supprime ou remplace cette fonction quand tu implémentes la sauvegarde.
func _load_modules_from_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return

	dir.list_dir_begin()
	while true:
		var file_name := dir.get_next()
		if file_name == "":
			break
		if dir.current_is_dir():
			continue
		if not file_name.ends_with(".tscn"):
			continue

		var res_path := "%s/%s" % [dir_path, file_name]
		var module_res := load(res_path)
		if module_res is PackedScene:
			inventory.append(module_res)
		else:
			push_warning("Ignored non-module scene resource: %s" % res_path)
	dir.list_dir_end()


func _equip_default_modules() -> void:
	for scene_path in DEFAULT_MODULE_PATHS:
		equip(load(scene_path) as PackedScene)
	for module_scene: PackedScene in inventory:
		var module_data := get_module_data(module_scene)
		if module_data == null:
			continue
		var slot := slot_key(module_data.slot)
		if equipped[slot] == null and slot != "core":  # Le core est optionnel
			equip(module_scene)
