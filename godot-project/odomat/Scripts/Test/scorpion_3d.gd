extends "res://Scripts/Test/enemy_3d.gd"
## 3D Scorpion (Assets/Enemy/3D/scorpion.glb), same behaviour as the 2D Scorpio:
## keeps its distance, dashes closer when the player is too far, dashes away when
## the player gets too close, cocks its tail and shoots a dart.

const MODEL := preload("res://Assets/Enemy/3D/scorpion.glb")
const SPEED := 2.6
const DASH_SPEED := 11.0
const DASH_TIME := 0.24
const DETECT_RANGE := 13.0     # 2D: 500 px
const SHOOT_RANGE := 9.0       # 2D: 350 px
const DANGER_RANGE := 3.6      # 2D: 150 px
const LEASH := 18.0
const AIM_TIME := 0.8
const SHOOT_COOLDOWN := 1.3
const HURT_TIME := 0.45
const DART_SPEED := 17.0
const DART_DAMAGE := 10
const GREEN := Color(0.45, 1.0, 0.3)

enum State { IDLE, APPROACH, DASH, AIM, SHOOT, HURT, HOME }

var state := State.IDLE
var state_t := 0.0
var shoot_cd := 0.0
var dash_dir := Vector3.ZERO
var has_shot := false
var sting_bone := -1


func _model_scene() -> PackedScene:
	return MODEL

func _config() -> void:
	max_hp = 70
	knock_mult = 1.2

func _model_scale() -> float:
	return 1.35

func _body_size() -> Vector2:
	return Vector2(0.7, 0.9)

func _bar_height() -> float:
	return 2.4

func hit_radius() -> float:
	return 0.3

func _respawn_time() -> float:
	return 6.0


func _on_hit(_amount: int) -> void:
	state = State.HURT
	state_t = HURT_TIME
	has_shot = false
	replay("hurt")


func _on_die() -> void:
	super()
	vanish(2.5)


func _on_respawn() -> void:
	state = State.IDLE
	shoot_cd = SHOOT_COOLDOWN


func _think(delta: float, to: Vector3, dist: float, player_ok: bool) -> Vector3:
	if sting_bone < 0:
		sting_bone = skeleton.find_bone("stinger")
	shoot_cd = maxf(shoot_cd - delta, 0.0)
	state_t -= delta
	var sees := player_ok and dist < DETECT_RANGE
	var move := Vector3.ZERO
	anim.speed_scale = 1.0
	match state:
		State.HURT:
			if state_t <= 0.0:
				shoot_cd = maxf(shoot_cd, 0.5)
				state = State.IDLE
		State.IDLE, State.APPROACH:
			if _flat(home - global_position).length() > LEASH:
				state = State.HOME
			elif sees and dist < DANGER_RANGE:
				_start_dash(-to.normalized())  # flee
			elif sees and dist > SHOOT_RANGE:
				if randf() < 0.012:
					_start_dash(to.normalized())
				else:
					state = State.APPROACH
					move = to.normalized() * SPEED
					face(to)
			elif sees:
				state = State.IDLE
				facing = lerp_angle(facing, atan2(to.x, to.z), 1.0 - exp(-8.0 * delta))
				if shoot_cd <= 0.0 and _clear_shot():
					state = State.AIM
					state_t = AIM_TIME
					has_shot = false
			else:
				state = State.IDLE
			play("walk" if move != Vector3.ZERO else "idle")
		State.DASH:
			move = dash_dir * DASH_SPEED
			if state_t <= 0.0:
				state = State.IDLE
			play("walk", 0.05)
			anim.speed_scale = 2.5
		State.AIM:
			facing = lerp_angle(facing, atan2(to.x, to.z), 1.0 - exp(-10.0 * delta))
			play("aim", 0.12)
			if not player_ok:
				state = State.IDLE
			elif state_t <= 0.0:
				state = State.SHOOT
				state_t = 0.5
				anim.play("shoot", 0.03)
		State.SHOOT:
			if not has_shot and state_t < 0.42:  # tail whips forward
				has_shot = true
				shoot_cd = SHOOT_COOLDOWN
				var start := _sting_pos()
				var aim: Vector3 = game.model.global_position + Vector3(0, 0.9, 0) - start
				fire_shot(start, aim.normalized(), "dart", Color(0.5, 1.4, 0.35), DART_SPEED, DART_DAMAGE, 0.55)
				game._burst(start, GREEN, 6, 2.5)
			if state_t <= 0.0:
				state = State.IDLE
				if player_ok and dist < DANGER_RANGE:
					_start_dash(-to.normalized())
		State.HOME:
			var back := _flat(home - global_position)
			if back.length() < 1.0 or (sees and dist < SHOOT_RANGE):
				state = State.IDLE
			else:
				move = back.normalized() * SPEED * 1.3
				face(back)
			play("walk")
			anim.speed_scale = 1.6
	return move


func _start_dash(dir: Vector3) -> void:
	# a bit sideways so it doesn't just back into a wall
	dash_dir = dir.rotated(Vector3.UP, randf_range(-0.6, 0.6)).normalized()
	face(dash_dir)
	state = State.DASH
	state_t = DASH_TIME
	game._burst(global_position + Vector3(0, 0.15, 0), Color(0.85, 0.7, 0.45), 8, 2.5)


func _clear_shot() -> bool:
	return not game._bullet_blocked(global_position + Vector3(0, 1.9, 0), game.model.global_position + Vector3(0, 0.9, 0))


func _sting_pos() -> Vector3:
	return (skeleton.global_transform * skeleton.get_bone_global_pose(sting_bone)).origin
