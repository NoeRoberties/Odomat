## Menu de composition du robot. Se remplit seul à partir du ModuleCatalog.
extends CanvasLayer

const SLOT_LABELS := {
	ModuleData.Slot.RIGHT_ARM: "Bras droit  [clic gauche / X]",
	ModuleData.Slot.LEFT_ARM: "Bras gauche  [clic droit / Y]",
	ModuleData.Slot.LEGS: "Jambes  [Espace / B]",
	ModuleData.Slot.CORE: "Core  [R / LB]",
}

@export var player: Player

var _first_choice: OptionButton

@onready var _rows: VBoxContainer = %Rows


func _ready() -> void:
	visible = false
	for slot: ModuleData.Slot in SLOT_LABELS:
		_add_row(slot)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("open_modules"):
		if visible:
			_close()
		elif not get_tree().paused:
			_open()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _open() -> void:
	DevTools.free_camera = false  # rend le curseur au menu
	visible = true
	get_tree().paused = true
	_first_choice.grab_focus()


func _close() -> void:
	visible = false
	get_tree().paused = false


func _add_row(slot: ModuleData.Slot) -> void:
	var title := Label.new()
	title.text = SLOT_LABELS[slot]
	_rows.add_child(title)

	var choice := OptionButton.new()
	_rows.add_child(choice)
	if _first_choice == null:
		_first_choice = choice

	var description := Label.new()
	description.modulate = Color(1.0, 1.0, 1.0, 0.6)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(description)

	var modules := ModuleCatalog.for_slot(slot)
	var equipped := player.loadout.get_module(slot)
	for index in modules.size():
		choice.add_item(modules[index].display_name)
		if equipped != null and equipped.data == modules[index]:
			choice.select(index)
			description.text = modules[index].description
	choice.item_selected.connect(func(index: int) -> void:
		player.loadout.equip(modules[index], slot)
		description.text = modules[index].description)
