@tool
class_name ModuleData
extends Resource


## Les emplacements disponibles sur le robot.
enum Slot {
	RIGHT_ARM,
	LEFT_ARM,
	LEGS,
	BRAIN_CHIP,
	CORE,
}

## Nom affiché dans l'interface.
@export var module_name: String = "Module"

## Emplacement sur lequel ce module se monte.
@export var slot: Slot = Slot.RIGHT_ARM

## Description courte affichée dans l'interface.
@export_multiline var description: String = ""

## Icône optionnelle affichée dans l'inventaire.
@export var item_texture: Texture2D = null

## Modules équipés en même temps que celui-ci. L'équipement précédent revient quand on le retire.
@export var linked_modules: Array[PackedScene] = []

## Champs de stats optionnels conservés pour l'affichage UI.
@export var speed_bonus: float = 0.0
@export var damage_bonus: int = 0
@export var range_bonus: float = 0.0
@export var cooldown_multiplier: float = 1.0
