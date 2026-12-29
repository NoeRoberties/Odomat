class_name Albert
extends NPC

## Plays a one-shot animation ("thumbs_up", "laugh", "think"), then returns to idle.
func play_emote(emote: StringName) -> void:
	%AnimatedSprite2D.play(emote)


func _on_animated_sprite_2d_animation_finished() -> void:
	%AnimatedSprite2D.play("default")
