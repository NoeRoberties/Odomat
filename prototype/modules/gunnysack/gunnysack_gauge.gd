## Jauge de GunnySack en haut de l'écran : dégâts cumulés et temps restant
## pendant l'ultime, puis temps de recharge.
extends Control

const FILL_COLOR := Color(0.85, 0.3, 1.0)
const RECHARGE_COLOR := Color(0.6, 0.6, 0.7, 0.7)
const BACK_COLOR := Color(0.0, 0.0, 0.0, 0.55)

@onready var _core := owner
@onready var _label: Label = $Label


func _process(_delta: float) -> void:
	if _core.is_active():
		_label.text = "GunnySack   %d / %d   %.1f s" % [_core.gauge, _core.gauge_max, _core.time_left]
	elif _core.cooldown_left > 0.0:
		_label.text = "GunnySack   %d s" % ceili(_core.cooldown_left)
	else:
		_label.text = "GunnySack prêt   [R / LB]"
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size).grow(3.0), BACK_COLOR)
	if _core.is_active():
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * _core.gauge / _core.gauge_max, size.y)), FILL_COLOR)
		var time_width: float = size.x * _core.time_left / _core.duration
		draw_rect(Rect2(0.0, size.y - 3.0, time_width, 3.0), Color.WHITE)
	else:
		var ready_ratio: float = 1.0 - _core.cooldown_left / _core.cooldown
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * ready_ratio, size.y)), RECHARGE_COLOR)
