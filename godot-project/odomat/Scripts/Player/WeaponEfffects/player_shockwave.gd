class_name PlayerShockwave
extends Node2D

## Expanding ring that hits every enemy it crosses, once each.

const SPEED: float = 900.0
const FADE_TIME: float = 0.2
## Enemies are tested by their center: this accounts for the size of their body.
const BODY_MARGIN: float = 20.0

var _max_radius := 0.0
var _damage := 0
var _knockback := 0.0
var _radius := 0.0
var _already_hit: Array[Node2D] = []


static func spawn(world: Node, center: Vector2, max_radius: float, damage: int, knockback: float) -> void:
	var wave := PlayerShockwave.new()
	wave._max_radius = max_radius
	wave._damage = damage
	wave._knockback = knockback
	wave.z_index = 60
	world.add_child(wave)
	wave.global_position = center


func _physics_process(delta: float) -> void:
	_radius = minf(_radius + SPEED * delta, _max_radius)
	_hit_crossed_enemies()
	queue_redraw()
	if _radius >= _max_radius:
		set_physics_process(false)
		var tween := create_tween()
		tween.tween_property(self, "modulate:a", 0.0, FADE_TIME)
		tween.tween_callback(queue_free)


func _hit_crossed_enemies() -> void:
	for enemy: Node2D in get_tree().get_nodes_in_group("enemies"):
		if enemy in _already_hit or not enemy.has_method("take_damage"):
			continue
		if global_position.distance_to(enemy.global_position) <= _radius + BODY_MARGIN:
			_already_hit.append(enemy)
			enemy.take_damage(_damage, global_position, _knockback)


func _draw() -> void:
	draw_circle(Vector2.ZERO, _radius, Color(1.0, 0.45, 0.95, 0.15))
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 96, Color(1.0, 0.35, 0.92, 0.9), 8.0)
	draw_arc(Vector2.ZERO, _radius * 0.93, 0.0, TAU, 96, Color(1.0, 0.9, 1.0, 0.7), 3.0)
