## Petit texte qui monte puis disparaît (dégâts, esquive parfaite…).
class_name FloatingText
extends Label3D


static func spawn(at: Node3D, content: String, color: Color) -> void:
	var label := FloatingText.new()
	label.text = content
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 64
	label.outline_size = 16
	at.get_tree().current_scene.add_child(label)
	label.global_position = at.global_position + Vector3(randf_range(-0.3, 0.3), 1.9, 0.0)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y + 1.0, 0.8)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.3).set_delay(0.5)
	tween.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.3).set_delay(0.5)
	tween.tween_callback(label.queue_free)
