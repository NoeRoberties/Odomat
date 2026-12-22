## Fiche d'un module. Tout fichier .tres de ce type placé sous res://modules/
## apparaît automatiquement dans le menu des modules.
class_name ModuleData
extends Resource

enum Slot { RIGHT_ARM, LEFT_ARM, LEGS, CORE }

@export var display_name := "Module"
@export_multiline var description := ""
@export var slot := Slot.RIGHT_ARM
## Scène dont la racine porte un script héritant de Module.
@export var scene: PackedScene
## Module équipé au démarrage. Un seul par emplacement.
@export var is_default := false
