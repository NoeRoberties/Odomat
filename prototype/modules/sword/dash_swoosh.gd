## Long coup de lame qui couvre tout le trajet d'une ruée, depuis son point de départ.
## Pendant ce temps le robot traverse les ennemis, sinon le premier l'arrêterait.
class_name DashSwoosh
extends Node3D

const ENEMY_BODY_LAYER := 3
const HIT_HEIGHT := 1.4
const FADE_TIME := 0.25
## Portée devant le robot, en mètres.
const REACH := 0.8
## Laisse à la physique le temps de voir la position finale.
const END_MARGIN := 0.05

var hitbox := Hitbox.new()

var _player: Player
var _start: Vector3
var _width: float
var _after_dash := 0.0
var _shape := BoxShape3D.new()
var _visuals: Array[MeshInstance3D] = []
var _material: ShaderMaterial


## `start` : position du robot au début de la ruée.
func _init(player: Player, start: Vector3, damage: int, knockback: float, width: float) -> void:
	_player = player
	_start = start
	_width = width
	hitbox.source = player
	hitbox.damage = damage
	hitbox.knockback = knockback


func _ready() -> void:
	_player.set_collision_mask_value(ENEMY_BODY_LAYER, false)
	hitbox.collision_layer = 0
	hitbox.collision_mask = Swoosh.HITTABLE_MASK
	var collision := CollisionShape3D.new()
	collision.shape = _shape
	hitbox.add_child(collision)
	add_child(hitbox)
	_material = Swoosh.make_material()
	for side: float in [-1.0, 1.0]:
		var visual := MeshInstance3D.new()
		visual.mesh = _half_ribbon(side)
		visual.material_override = _material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(visual)
		_visuals.append(visual)
	_stretch()
	hitbox.activate(INF)


func _exit_tree() -> void:
	_player.set_collision_mask_value(ENEMY_BODY_LAYER, true)


func _physics_process(delta: float) -> void:
	if _player.dash.is_dashing():
		_stretch()
		return
	if _after_dash == 0.0:
		_player.set_collision_mask_value(ENEMY_BODY_LAYER, true)
		_stretch()
	_after_dash += delta
	if hitbox.is_active() and _after_dash > END_MARGIN:
		hitbox.deactivate()
	_material.set_shader_parameter("fade", maxf(1.0 - _after_dash / FADE_TIME, 0.0))
	if _after_dash >= FADE_TIME:
		queue_free()


## Étire la zone et le ruban du point de départ jusque devant le robot.
func _stretch() -> void:
	var direction := _player.dash.direction
	var length := maxf((_player.global_position - _start).dot(direction), 0.0) + REACH
	global_basis = Basis.looking_at(direction)
	global_position = _start + direction * length / 2.0 + Vector3.UP * 0.9
	_shape.size = Vector3(_width, HIT_HEIGHT, length)
	for visual in _visuals:
		visual.scale = Vector3(1.0, 1.0, length)


## Moitié du ruban, longue de 1 m, en pointe vers l'avant.
func _half_ribbon(side: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in Swoosh.SEGMENTS + 1:
		var ratio := float(index) / Swoosh.SEGMENTS
		var half_width := _width / 2.0 * sqrt(1.0 - ratio ** 4)
		surface.set_uv(Vector2(ratio, 0.0))
		surface.add_vertex(Vector3(0.0, 0.0, 0.5 - ratio))
		surface.set_uv(Vector2(ratio, 1.0))
		surface.add_vertex(Vector3(side * half_width, 0.0, 0.5 - ratio))
	return surface.commit()
