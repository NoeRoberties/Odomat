## Énigme résolue quand tous ses éléments sont actifs en même temps.
class_name Puzzle
extends Node3D

signal solved

@export var elements: Array[PuzzleElement] = []

var is_solved := false


func _ready() -> void:
	for element in elements:
		element.state_changed.connect(_on_element_changed)


func reset() -> void:
	is_solved = false
	for element in elements:
		element.set_active(false)


func _on_element_changed(_active: bool) -> void:
	if is_solved or not elements.all(func(e: PuzzleElement) -> bool: return e.is_active):
		return
	is_solved = true
	solved.emit()
