## Fiche d'un module. Tout fichier .tres de ce type placé sous res://modules/
## apparaît automatiquement dans le menu des modules.
class_name ModuleData
extends Resource

## Emplacements du robot.
enum Slot { RIGHT_ARM, LEFT_ARM, LEGS, CORE }
## Nature du module. Un module de bras se monte à droite comme à gauche.
enum Type { ARM, LEGS, CORE }

@export var display_name := "Module"
@export_multiline var description := ""
@export var type := Type.ARM
## Scène dont la racine porte un script héritant de Module.
@export var scene: PackedScene
## Module équipé au démarrage. Un seul par type.
@export var is_default := false
## Décocher pour un module monté seulement par un ultime : il n'apparaît pas dans le menu.
@export var in_menu := true


func fits(slot: Slot) -> bool:
	match slot:
		Slot.RIGHT_ARM, Slot.LEFT_ARM:
			return type == Type.ARM
		Slot.LEGS:
			return type == Type.LEGS
		_:
			return type == Type.CORE
