## Charges de dash, riposte et jauges des modules, affichées au-dessus de la tête du joueur.
extends Control

const PIP_SIZE := Vector2(26.0, 7.0)
const PIP_GAP := 5.0
const FULL_COLOR := Color(0.8, 0.5, 1.0)
const CHARGING_COLOR := Color(0.8, 0.5, 1.0, 0.45)
const GAUGE_HEIGHT := 5.0
const GAUGE_GAP := 5.0
const GAUGE_COLOR := Color(1.0, 0.75, 0.3)
const EMPTY_COLOR := Color(0.0, 0.0, 0.0, 0.55)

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
	_draw_gauges(total)


## Une barre par module qui possède une jauge, sous les charges de dash.
func _draw_gauges(width: float) -> void:
	var corner := Vector2(-width / 2.0, GAUGE_GAP)
	for slot: ModuleData.Slot in ModuleData.Slot.values():
		var module := player.loadout.get_module(slot)
		if module == null or module.get_gauge() < 0.0:
			continue
		var bar := Vector2(width, GAUGE_HEIGHT)
		draw_rect(Rect2(corner - Vector2.ONE * 1.5, bar + Vector2.ONE * 3.0), EMPTY_COLOR)
		draw_rect(Rect2(corner, Vector2(width * module.get_gauge(), GAUGE_HEIGHT)), GAUGE_COLOR)
		corner.y += GAUGE_HEIGHT + GAUGE_GAP
