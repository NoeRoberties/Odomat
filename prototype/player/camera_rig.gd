## Caméra en plongée qui suit une cible, avec un mode libre (DevTools.free_camera)
## pour observer la scène pendant que le jeu continue.
class_name CameraRig
extends Camera3D

@export var target: Node3D
@export var offset := Vector3(0.0, 11.0, 7.5)
@export var smoothing := 8.0

@export_group("Caméra libre")
@export var fly_speed := 8.0
@export var fast_multiplier := 3.0
@export var mouse_sensitivity := 0.003
@export var stick_sensitivity := 2.5

var _follow_basis: Basis


func _ready() -> void:
	global_position = target.global_position + offset
	look_at(target.global_position + Vector3.UP * 0.8)
	_follow_basis = global_basis
	DevTools.changed.connect(_update_mouse)


func _exit_tree() -> void:
	DevTools.free_camera = false


func _update_mouse() -> void:
	var wanted := Input.MOUSE_MODE_CAPTURED if DevTools.free_camera else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted


func _physics_process(delta: float) -> void:
	if DevTools.free_camera:
		return
	var weight := 1.0 - exp(-smoothing * delta)
	global_position = global_position.lerp(target.global_position + offset, weight)
	global_basis = global_basis.orthonormalized().slerp(_follow_basis, weight)


func _process(delta: float) -> void:
	if not DevTools.free_camera:
		return
	# Vitesse constante, même au ralenti.
	var real_delta := delta / Engine.time_scale
	_look(Input.get_vector("camera_look_left", "camera_look_right", "camera_look_up", "camera_look_down") * stick_sensitivity * real_delta)
	var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var motion := global_basis * Vector3(move.x, 0.0, move.y)
	motion += Vector3.UP * Input.get_axis("camera_down", "camera_up")
	var speed := fly_speed * (fast_multiplier if Input.is_action_pressed("dash") else 1.0)
	global_position += motion.limit_length() * speed * real_delta


func _unhandled_input(event: InputEvent) -> void:
	if not DevTools.free_camera:
		return
	if event is InputEventMouseMotion:
		_look((event as InputEventMouseMotion).relative * mouse_sensitivity)
	elif event is InputEventMouseButton and event.is_pressed():
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			fly_speed = minf(fly_speed * 1.2, 60.0)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			fly_speed = maxf(fly_speed / 1.2, 1.0)
	elif event.is_action_pressed("ui_cancel") and event is InputEventKey:
		DevTools.free_camera = false
		get_viewport().set_input_as_handled()


func _look(amount: Vector2) -> void:
	rotation.y -= amount.x
	rotation.x = clampf(rotation.x - amount.y, -1.55, 1.55)
	rotation.z = 0.0
