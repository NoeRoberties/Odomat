class_name LegsBasicModule
extends Module

@onready var dash_timer: Timer = $DashTimer
@onready var dash_again_timer: Timer = $DashAgainTimer
@onready var dash_ui: HBoxContainer = $DashUI

const BASE_SPEED: float = 150.0
const DASH_SPEED: float = 520.0
const MAX_DASH: int = 2
const ISO_DIRS: Dictionary = {
	"move_up": Vector2(0.0, -1.0),
	"move_right": Vector2(1.0, 0.0),
	"move_down": Vector2(0.0, 1.0),
	"move_left": Vector2(-1.0, 0.0),
}

var _dashing: bool = false
var _dash_count: int = 0
var _dash_requested: bool = false
var _dash_velocity: Vector2 = Vector2.ZERO
var _last_move_dir: Vector2 = Vector2.RIGHT
var _dash_bars: Array[TextureProgressBar] = []
var _dash_recharge_base_time: float = 0.0
var _dash_ui_center_x: float = 0.0


func _ready() -> void:
	if dash_ui != null:
		dash_ui.z_index = 100
	for bar in dash_ui.get_children():
		_dash_bars.append(bar as TextureProgressBar)
	_dash_ui_center_x = dash_ui.position.x + dash_ui.size.x / 2.0
	_dash_recharge_base_time = dash_again_timer.wait_time
	_sprite = $AnimatedSprite2D
	_sprite.flip_h = false
	_original_color = _sprite.self_modulate


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dash"):
		_dash_requested = true


func _physics_process(_delta: float) -> void:
	var player: Player = get_parent()
	if player == null:
		return

	var move_dir := Vector2.ZERO
	for action: String in ISO_DIRS:
		if Input.is_action_pressed(action):
			move_dir += ISO_DIRS[action]
	if move_dir != Vector2.ZERO:
		_last_move_dir = move_dir.normalized()
	player.update_animation(move_dir)

	if _dash_requested and _dash_count < _max_dash(player):
		var dash_dir := _last_move_dir
		if move_dir != Vector2.ZERO:
			dash_dir = move_dir.normalized()
		_dash_count += 1
		_dashing = true
		_dash_velocity = dash_dir * DASH_SPEED
		dash_timer.start()
		if dash_again_timer.is_stopped():
			_start_dash_recharge(player)
	_dash_requested = false

	if _dashing:
		player.velocity = _dash_velocity
	else:
		player.velocity = move_dir.normalized() * (BASE_SPEED + player.speed_bonus) * player.speed_multiplier if move_dir != Vector2.ZERO else Vector2.ZERO
	player.move_and_slide()


func _max_dash(player: Player) -> int:
	return maxi(MAX_DASH + player.dash_charges_bonus, 1)


func _start_dash_recharge(player: Player) -> void:
	dash_again_timer.start(_dash_recharge_base_time * player.dash_recharge_multiplier)


func _process(_delta: float) -> void:
	var player := get_parent() as Player
	if player == null:
		return
	var max_dash := _max_dash(player)
	_dash_count = mini(_dash_count, max_dash)
	_resize_dash_bars(max_dash)
	_update_dash_ui(max_dash)


func _resize_dash_bars(count: int) -> void:
	if _dash_bars.size() == count:
		return
	while _dash_bars.size() < count:
		var bar := _dash_bars[0].duplicate() as TextureProgressBar
		dash_ui.add_child(bar)
		_dash_bars.append(bar)
	while _dash_bars.size() > count:
		var removed: TextureProgressBar = _dash_bars.pop_back()
		dash_ui.remove_child(removed)
		removed.queue_free()
	dash_ui.reset_size()
	dash_ui.position.x = _dash_ui_center_x - dash_ui.get_combined_minimum_size().x / 2.0


func _update_dash_ui(max_dash: int) -> void:
	var progress := 0.0
	if not dash_again_timer.is_stopped():
		progress = 1.0 - (dash_again_timer.time_left / dash_again_timer.wait_time)

	var available := max_dash - _dash_count
	for i in _dash_bars.size():
		if i < available:
			_dash_bars[i].value = 1.0
		elif i == available:
			_dash_bars[i].value = progress
		else:
			_dash_bars[i].value = 0.0


func _on_dash_timer_timeout() -> void:
	_dashing = false
	_dash_velocity = Vector2.ZERO


func _on_dash_again_timer_timeout() -> void:
	if _dash_count > 0:
		_dash_count -= 1
		if _dash_count > 0:
			_start_dash_recharge(get_parent() as Player)

func update_animation(move_dir: Vector2) -> void:
	if move_dir == Vector2.ZERO:
		_sprite.stop()
		return
	if move_dir.x < 0.0:
		_sprite.play("walk")
		_sprite.flip_h = false
		return
	if move_dir.x > 0.0:
		_sprite.play("walk")
		_sprite.flip_h = true
		return
	if move_dir.y > 0.0:
		_sprite.play()
		return
	if move_dir.y < 0.0:
		_sprite.play()
		return
