## Module factice : enregistre les appels reçus.
extends Module

var calls: Array[String] = []


func _on_equipped() -> void:
	calls.append("equipped")


func _on_pressed() -> void:
	calls.append("pressed")


func _on_released(_held_time: float) -> void:
	calls.append("released")


func _on_special_pressed() -> void:
	calls.append("special_pressed")
