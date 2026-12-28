## Charges de dash et riposte, affichées au-dessus de la tête du joueur.
extends Control

const PIP_SIZE := Vector2(26.0, 7.0)
const PIP_GAP := 5.0
const FULL_COLOR := Color(0.8, 0.5, 1.0)
const CHARGING_COLOR := Color(0.8, 0.5, 1.0, 0.45)
const EMPTY_COLOR := Color(0.0, 0.0, 0.0, 0.55)
const FUEL_BAR_SIZE := Vector2(72.0, 6.0)
const FUEL_COLOR := Color(0.3, 0.85, 1.0)
const FUEL_BACKGROUND := Color(0.0, 0.0, 0.0, 0.7)

## Hauteur au-dessus des pieds du robot, en mètres.
@export var height := 2.05

var player: Player
var _propulsion: PropulsionLegs

@onready var _riposte: Label = $Riposte
@onready var _fuel_label: Label = $FlightFuelLabel


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var anchor := player.global_position + Vector3.UP * height
	visible = camera != null and not camera.is_position_behind(anchor)
	_propulsion = player.loadout.get_module(ModuleData.Slot.LEGS) as PropulsionLegs
	_fuel_label.visible = _propulsion != null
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
	if _propulsion != null:
		var origin := Vector2(-FUEL_BAR_SIZE.x / 2.0, 3.0)
		draw_rect(Rect2(origin - Vector2.ONE, FUEL_BAR_SIZE + Vector2.ONE * 2.0), EMPTY_COLOR)
		draw_rect(Rect2(origin, FUEL_BAR_SIZE), FUEL_BACKGROUND)
		draw_rect(Rect2(origin, Vector2(FUEL_BAR_SIZE.x * _propulsion.get_fuel_ratio(), FUEL_BAR_SIZE.y)),
				FUEL_COLOR)
