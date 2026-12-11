extends "res://Scripts/Test/enemy_3d.gd"
## 3D Beetle, same behaviour as the 2D Beetle: wanders around, rears up when it spots
## the player, then rushes in a straight line to where the player was, and is dizzy
## for a moment afterwards (the time to punish it).

const MODEL := preload("res://Assets/Enemy/3D/beetle.glb")
const SPEED := 2.0
const RUSH_SPEED := 16.0       # 2D: 75 px/s x 10
const RUSH_MAX_TIME := 1.1
const DETECT_RANGE := 9.0      # 2D: 350 px
const WANDER_RADIUS := 6.0
const ALERT_TIME := 0.75
const RECOVER_TIME := 2.0      # 2D RECOVERING_TIME
const DAMAGE := 12
const PURPLE := Color(0.75, 0.35, 0.9)

enum State { WANDER, ALERT, RUSH, RECOVER, HURT }

var state := State.WANDER
var state_t := 0.0
var wander_to := Vector3.ZERO
var wander_wait := 0.0
var rush_to := Vector3.ZERO
var rush_dir := Vector3.ZERO
var rush_hit := false
var paw_t := 0.0


func _model_scene() -> PackedScene:
	return MODEL

func _config() -> void:
	max_hp = 45
	knock_mult = 1.4

func _model_scale() -> float:
	return 1.2

func _body_size() -> Vector2:
	return Vector2(0.6, 0.9)

func _bar_height() -> float:
	return 1.6

func hit_radius() -> float:
	return 0.35


func _on_hit(_amount: int) -> void:
	state = State.HURT
	state_t = 0.4
	replay("hurt")


func _on_die() -> void:
	super()
	vanish(2.2)


func _on_respawn() -> void:
	state = State.WANDER
	wander_to = home


func _think(delta: float, to: Vector3, dist: float, player_ok: bool) -> Vector3:
	if not has_meta("ready"):
		set_meta("ready", true)
		wander_to = home
	state_t -= delta
	var move := Vector3.ZERO
	anim.speed_scale = 1.0
	match state:
		State.WANDER:
			if player_ok and dist < DETECT_RANGE and not game._bullet_blocked(global_position + Vector3(0, 0.6, 0), game.model.global_position + Vector3(0, 0.6, 0)):
				state = State.ALERT
				state_t = ALERT_TIME
				face(to)
				replay("alert", 0.1)
				paw_t = 0.0
			else:
				var d := _flat(wander_to - global_position)
				if d.length() > 0.6:
					move = d.normalized() * SPEED
					face(d)
					play("walk")
				else:
					play("idle")
					wander_wait -= delta
					if wander_wait <= 0.0:
						wander_wait = randf_range(0.5, 2.0)
						var a := randf() * TAU
						wander_to = home + Vector3(cos(a), 0, sin(a)) * randf_range(1.5, WANDER_RADIUS)
				if is_on_wall():
					wander_to = home
		State.ALERT:
			face(to)
			play("alert", 0.1)
			# paws the ground: little clouds of dust kicked backwards
			paw_t -= delta
			if paw_t <= 0.0:
				paw_t = 0.18
				var back := -Vector3(sin(rotation.y), 0, cos(rotation.y))
				earth(global_position + back * 0.6 + Vector3(0, 0.1, 0), 7, 3.5, (back + Vector3.UP * 0.8).normalized(), 30.0, 0.9, 0.55)
			if state_t <= 0.0:
				state = State.RUSH
				state_t = RUSH_MAX_TIME
				rush_dir = to.normalized()
				rush_to = global_position + rush_dir * clampf(dist + 1.5, 2.0, 14.0)
				rush_hit = false
				earth(global_position + Vector3(0, 0.1, 0), 12, 4.0, (-rush_dir + Vector3.UP).normalized(), 40.0, 0.8)
		State.RUSH:
			play("rush", 0.05)
			anim.speed_scale = 1.8
			paw_t -= delta
			if paw_t <= 0.0:  # dust trail
				paw_t = 0.08
				earth(global_position + Vector3(0, 0.1, 0), 3, 2.0, (-rush_dir + Vector3.UP).normalized(), 40.0, 0.6, 0.45)
			var left := _flat(rush_to - global_position)
			move = rush_dir * minf(RUSH_SPEED, left.length() / maxf(delta, 0.001))
			if not rush_hit and player_ok and dist < 1.3:
				rush_hit = game.player_hit(DAMAGE, rush_dir, 12.0)
			if left.dot(rush_dir) <= 0.2 or state_t <= 0.0 or rush_hit or (is_on_wall() and state_t < RUSH_MAX_TIME - 0.1):
				state = State.RECOVER
				state_t = RECOVER_TIME
				if is_on_wall():
					game._burst(global_position + rush_dir * 0.8 + Vector3(0, 0.5, 0), Color(1, 0.9, 0.5), 12, 4.0)
					game.shake = maxf(game.shake, 0.3)
		State.RECOVER:
			play("dizzy", 0.2)
			if fmod(state_t, 0.6) < delta:
				game._burst(global_position + Vector3(0, 1.4, 0), Color(1, 0.95, 0.4), 3, 1.2)
			if state_t <= 0.0:
				state = State.WANDER
				wander_to = global_position
		State.HURT:
			if state_t <= 0.0:
				state = State.WANDER
				wander_to = global_position
	return move

