class_name LegsBasicModule
extends Module

@onready var dash_timer: Timer = $DashTimer
@onready var dash_again_timer: Timer = $DashAgainTimer
@onready var dash_bar_1: TextureProgressBar = $DashUI/DashBar1
@onready var dash_bar_2: TextureProgressBar = $DashUI/DashBar2
@onready var dash_ui: HBoxContainer = $DashUI

const BASE_SPEED: float = 150.0
const DASH_SPEED: float = 520.0
const ACCEL_RATE: float = 1400.0
const DECEL_RATE: float = 1600.0
const MAX_DASH: int = 2

var _dashing: bool = false
var _dash_count: int = 0
var _dash_requested: bool = false
var _dash_velocity: Vector2 = Vector2.ZERO
var _last_move_dir: Vector2 = Vector2.LEFT


func _ready() -> void:
	super._ready()
	if dash_ui != null:
		dash_ui.z_index = 100
	_sprite.flip_h = false
	_sprite.animation = "idle_left"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dash"):
		_dash_requested = true


func _physics_process(delta: float) -> void:
	var player := get_parent() as Player
	if player == null:
		return

	var move_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if move_vec.length_squared() > 0.001:
		_last_move_dir = move_vec.normalized()

	if _dash_requested and _dash_count < MAX_DASH:
		var dash_dir := _last_move_dir
		if move_vec.length_squared() > 0.001:
			dash_dir = move_vec.normalized()
		_dash_count += 1
		_dashing = true
		_dash_velocity = dash_dir * DASH_SPEED
		dash_timer.start()
		if dash_again_timer.is_stopped():
			dash_again_timer.start()
	_dash_requested = false

	if not player.is_knocked_back:
		if _dashing:
			player.velocity = _dash_velocity
		else:
			var target_vel := move_vec * BASE_SPEED
			var rate := ACCEL_RATE if target_vel.length_squared() > 0.1 else DECEL_RATE
			player.velocity = player.velocity.move_toward(target_vel, rate * delta)
		player.move_and_slide()

	if _dashing:
		player.update_animation(_dash_velocity.normalized(), true, 1.0)
	else:
		var speed_ratio := player.velocity.length() / BASE_SPEED
		var anim_dir := move_vec if move_vec.length_squared() > 0.01 else Vector2.ZERO
		player.update_animation(anim_dir, false, speed_ratio)


func _process(_delta: float) -> void:
	_update_dash_ui()


func _update_dash_ui() -> void:
	var progress := 0.0
	if not dash_again_timer.is_stopped():
		progress = 1.0 - (dash_again_timer.time_left / dash_again_timer.wait_time)

	if _dash_count == 0:
		dash_bar_1.value = 1.0
		dash_bar_2.value = 1.0
	elif _dash_count == 1:
		dash_bar_1.value = 1.0
		dash_bar_2.value = progress
	elif _dash_count == 2:
		dash_bar_1.value = progress
		dash_bar_2.value = 0.0


func _on_dash_timer_timeout() -> void:
	_dashing = false
	_dash_velocity = Vector2.ZERO


func _on_dash_again_timer_timeout() -> void:
	if _dash_count > 0:
		_dash_count -= 1
		if _dash_count > 0:
			dash_again_timer.start()
