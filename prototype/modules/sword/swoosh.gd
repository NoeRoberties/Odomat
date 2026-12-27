## Coup de lame en arc de cercle. Il blesse sur toute sa surface, une fois par ennemi.
## Immobile, il suit son parent ; avec une vitesse, il avance jusqu'à un mur.
## L'avant est -Z.
class_name Swoosh
extends Node3D

const SHADER := preload("res://modules/sword/swoosh.gdshader")
const HITTABLE_MASK := 16
const WORLD_MASK := 1
const HIT_HEIGHT := 1.4
const FADE_TIME := 0.14
const SEGMENTS := 24

var hitbox := Hitbox.new()

var _radius: float
var _angle: float
var _duration: float
var _sweep_time: float
var _velocity := Vector3.ZERO
var _reversed: bool
var _elapsed := 0.0
var _material: ShaderMaterial


## `angle` en degrés, 180 au maximum. `reversed` : de gauche à droite.
func _init(source: Node3D, damage: int, knockback: float, radius: float, angle: float,
		duration: float, reversed := false) -> void:
	_radius = radius
	_angle = deg_to_rad(minf(angle, 180.0))
	_duration = duration
	_sweep_time = duration
	_reversed = reversed
	hitbox.source = source
	hitbox.damage = damage
	hitbox.knockback = knockback


## Transforme le coup en projectile. À appeler avant de l'ajouter à la scène.
func launch(velocity: Vector3) -> void:
	_velocity = velocity
	_sweep_time = 0.08


func _ready() -> void:
	hitbox.collision_layer = 0
	hitbox.collision_mask = HITTABLE_MASK
	var collision := CollisionShape3D.new()
	collision.shape = _sector_shape()
	hitbox.add_child(collision)
	add_child(hitbox)
	hitbox.activate(_duration)

	_material = make_material()
	_material.set_shader_parameter("progress", 0.0)
	var visual := MeshInstance3D.new()
	visual.mesh = _arc_mesh()
	visual.material_override = _material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)


static func make_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	return material


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if not _velocity.is_zero_approx() and _elapsed < _duration:
		var motion := _velocity * delta
		if _hits_wall(motion):
			hitbox.deactivate()
			_duration = _elapsed
		else:
			global_position += motion
	_material.set_shader_parameter("progress", minf(_elapsed / _sweep_time, 1.0))
	_material.set_shader_parameter("fade", clampf(1.0 - (_elapsed - _duration) / FADE_TIME, 0.0, 1.0))
	if _elapsed >= _duration + FADE_TIME:
		queue_free()


func _hits_wall(motion: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + motion, WORLD_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Point de l'arc, `ratio` allant de la droite (0) à la gauche (1).
func _arc_point(ratio: float, radius: float) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, (ratio - 0.5) * _angle) * radius


func _sector_shape() -> ConvexPolygonShape3D:
	var points := PackedVector3Array()
	for y: float in [-HIT_HEIGHT / 2.0, HIT_HEIGHT / 2.0]:
		points.append(Vector3(0.0, y, 0.0))
		for index in 13:
			points.append(_arc_point(index / 12.0, _radius) + Vector3.UP * y)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


func _arc_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in SEGMENTS + 1:
		var ratio := float(index) / SEGMENTS
		# Croissant : plus épais au milieu qu'aux extrémités.
		var inner := _radius * (1.0 - 0.55 * sin(ratio * PI))
		var along := 1.0 - ratio if _reversed else ratio
		surface.set_uv(Vector2(along, 0.0))
		surface.add_vertex(_arc_point(ratio, inner))
		surface.set_uv(Vector2(along, 1.0))
		surface.add_vertex(_arc_point(ratio, _radius))
	return surface.commit()
