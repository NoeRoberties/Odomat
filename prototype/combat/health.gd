class_name Health
extends Node

signal changed(current: int, maximum: int)
signal died

@export var maximum := 100

var current := 0


func _ready() -> void:
	reset()


func is_dead() -> bool:
	return current <= 0


func take(amount: int) -> void:
	if is_dead():
		return
	current = maxi(current - amount, 0)
	changed.emit(current, maximum)
	if is_dead():
		died.emit()


func reset() -> void:
	current = maximum
	changed.emit(current, maximum)
