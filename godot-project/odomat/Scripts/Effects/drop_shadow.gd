class_name DropShadow
extends Node2D

## Procedural elliptical drop shadow rendered behind an entity.

@export var radii: Vector2 = Vector2(20.0, 9.0):
	set(value):
		radii = Vector2(maxf(value.x, 1.0), maxf(value.y, 1.0))
		queue_redraw()

@export var shadow_color: Color = Color(0.0, 0.0, 0.0, 0.36):
	set(value):
		shadow_color = value
		queue_redraw()

@export var softness_layers: int = 3:
	set(value):
		softness_layers = maxi(value, 1)
		queue_redraw()


## Creates and attaches a DropShadow as the first child of target so it renders behind it.
static func attach(
	target: Node2D,
	offset: Vector2 = Vector2.ZERO,
	shadow_radii: Vector2 = Vector2(20.0, 9.0),
	alpha: float = 0.36,
	shadow_rotation: float = 0.0
) -> DropShadow:
	if target == null:
		return null
	var existing := target.get_node_or_null("DropShadow") as DropShadow
	if existing != null:
		existing.position = offset
		existing.rotation = shadow_rotation
		existing.radii = shadow_radii
		existing.shadow_color = Color(0.0, 0.0, 0.0, alpha)
		return existing

	var shadow := DropShadow.new()
	shadow.name = "DropShadow"
	shadow.position = offset
	shadow.rotation = shadow_rotation
	shadow.radii = shadow_radii
	shadow.shadow_color = Color(0.0, 0.0, 0.0, alpha)
	shadow.show_behind_parent = true
	shadow.z_as_relative = true
	shadow.z_index = 0
	target.add_child(shadow)
	target.move_child(shadow, 0)
	return shadow


func _draw() -> void:
	if radii.x <= 0.0 or radii.y <= 0.0:
		return

	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, radii.y / radii.x))

	var layer_alpha := shadow_color.a / float(softness_layers)
	for i in range(softness_layers):
		var t := float(softness_layers - i) / float(softness_layers)
		var layer_radius := radii.x * lerpf(0.62, 1.0, t)
		var color := Color(shadow_color.r, shadow_color.g, shadow_color.b, layer_alpha * (1.0 + 0.35 * (1.0 - t)))
		draw_circle(Vector2.ZERO, layer_radius, color)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
