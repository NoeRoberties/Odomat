## Charges de dash et riposte, affichées au-dessus de la tête du joueur.
extends Control

const PIP_SIZE := Vector2(26.0, 7.0)
const PIP_GAP := 5.0
const FULL_COLOR := Color(0.8, 0.5, 1.0)
const CHARGING_COLOR := Color(0.8, 0.5, 1.0, 0.45)
const EMPTY_COLOR := Color(0.0, 0.0, 0.0, 0.55)
const SPECIAL_BAR_SIZE := Vector2(26.0, 5.0)
const RIGHT_SPECIAL_COLOR := Color(1.0, 0.55, 0.25)
const LEFT_SPECIAL_COLOR := Color(0.25, 0.75, 1.0)

## Hauteur au-dessus des pieds du robot, en mètres.
@export var height := 2.05

var player: Player

@onready var _riposte: Label = $Riposte


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var anchor := player.global_position + Vector3.UP * height
	visible = camera != null and not camera.is_position_behind(anchor)
	if not visible:
		return
	position = camera.unproject_position(anchor)
	_riposte.visible = player.riposte_time_left > 0.0
	queue_redraw()


func _draw() -> void:
	var dash := player.dash
	var total := dash.max_charges * PIP_SIZE.x + (dash.max_charges - 1) * PIP_GAP
	for index in dash.max_charges:
		var corner := Vector2(index * (PIP_SIZE.x + PIP_GAP) - total / 2.0, -PIP_SIZE.y)
		draw_rect(Rect2(corner - Vector2.ONE * 1.5, PIP_SIZE + Vector2.ONE * 3.0), EMPTY_COLOR)
		if index < dash.charges:
			draw_rect(Rect2(corner, PIP_SIZE), FULL_COLOR)
		elif index == dash.charges:
			var filled := Vector2(PIP_SIZE.x * dash.get_recharge_ratio(), PIP_SIZE.y)
			draw_rect(Rect2(corner, filled), CHARGING_COLOR)
	_draw_special_gauge(ModuleData.Slot.RIGHT_ARM, "D", RIGHT_SPECIAL_COLOR, 1)
	_draw_special_gauge(ModuleData.Slot.LEFT_ARM, "G", LEFT_SPECIAL_COLOR, -1)


func _draw_special_gauge(slot: ModuleData.Slot, label: String, color: Color, index: int) -> void:
	var module := player.loadout.get_module(slot) as ArmModule
	if module == null:
		return
	var total_width := SPECIAL_BAR_SIZE.x * 2.0 + PIP_GAP
	var x := -total_width / 2.0 + (SPECIAL_BAR_SIZE.x + PIP_GAP) * (index + 1) / 2.0
	var bar_position := Vector2(x, 10.0)
	draw_rect(Rect2(bar_position - Vector2.ONE, SPECIAL_BAR_SIZE + Vector2.ONE * 2.0), EMPTY_COLOR)
	draw_rect(
		Rect2(bar_position, Vector2(SPECIAL_BAR_SIZE.x * module.get_special_charge_ratio(), SPECIAL_BAR_SIZE.y)),
		color
	)
	draw_string(
		ThemeDB.fallback_font,
		Vector2(x, 27.0),
		label,
		HORIZONTAL_ALIGNMENT_CENTER,
		SPECIAL_BAR_SIZE.x,
		10,
		Color.WHITE
	)
