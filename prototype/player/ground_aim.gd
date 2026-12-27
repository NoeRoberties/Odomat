## Visée du joueur, à la souris ou au stick droit : direction du regard en permanence,
## et zone au sol pour les modules qui en ont besoin.
class_name GroundAim
extends MeshInstance3D

@export var player: Player
@export var color := Color(1.0, 0.45, 0.1, 0.8)
## Vitesse de la zone au stick droit, en mètres par seconde.
@export var stick_speed := 14.0
## Hauteur visée par le regard : placer la souris sur le corps d'un ennemi suffit à le viser.
@export var look_height := 0.85
## Sous cette distance entre la souris et le robot, le regard ne change pas.
@export var min_look_distance := 0.3

## Centre de la zone, au niveau des pieds du robot.
var target := Vector3.ZERO

var _max_distance := 10.0
var _using_gamepad := false
## Position de la zone par rapport au robot.
var _offset := Vector3.ZERO


func _ready() -> void:
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material_override = material


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_using_gamepad = true
	elif event is InputEventJoypadMotion:
		# Un stick qui dérive ne doit pas prendre la main sur la souris.
		if absf((event as InputEventJoypadMotion).axis_value) > 0.4:
			_using_gamepad = true
	elif event is InputEventMouse:
		_using_gamepad = false


func start(radius: float, max_distance: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.12
	ring.outer_radius = radius
	ring.rings = 64
	mesh = ring
	_max_distance = max_distance
	_offset = player.facing_direction * max_distance * 0.5
	visible = true
	_update(0.0)


func stop() -> void:
	visible = false


func is_aiming() -> bool:
	return visible


## Direction visée, ou zéro si rien n'est visé (stick droit relâché, souris sur le robot).
func get_look_direction() -> Vector3:
	if DevTools.free_camera:
		return Vector3.ZERO
	var look := Vector3.ZERO
	if is_aiming():
		look = _offset
	elif _using_gamepad:
		var stick := _get_stick()
		return Vector3(stick.x, 0.0, stick.y).normalized()
	else:
		look = _mouse_offset(look_height)
	return look.normalized() if look.length() > min_look_distance else Vector3.ZERO


## À la manette, sans stick droit, le robot regarde où il marche.
func follows_movement() -> bool:
	return _using_gamepad and not is_aiming()


func _physics_process(delta: float) -> void:
	if is_aiming():
		_update(delta)


func _update(delta: float) -> void:
	if _using_gamepad:
		var stick := _get_stick()
		_offset += Vector3(stick.x, 0.0, stick.y) * stick_speed * delta
	else:
		_offset = _mouse_offset(0.0)
	_offset = _offset.limit_length(_max_distance)
	target = player.global_position + _offset
	global_position = target + Vector3.UP * 0.05


func _get_stick() -> Vector2:
	return Input.get_vector("camera_look_left", "camera_look_right", "camera_look_up", "camera_look_down")


## Point sous la souris par rapport au robot, à une hauteur donnée au-dessus de ses pieds.
## Garde la dernière position si la souris vise le ciel.
func _mouse_offset(height: float) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return _offset
	var mouse := get_viewport().get_mouse_position()
	var ground := Plane(Vector3.UP, player.global_position.y + height)
	var point: Variant = ground.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if point == null:
		return _offset
	return (point as Vector3) - player.global_position - Vector3.UP * height
