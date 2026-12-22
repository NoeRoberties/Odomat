## Borne qui réinitialise tous les ennemis. Sert aussi d'exemple d'élément interactif.
extends Interactable


func _on_interact(_player: Player) -> void:
	DevTools.reset_enemies()
	FloatingText.spawn(self, "Mannequins réinitialisés", Color(0.5, 0.9, 1.0))
