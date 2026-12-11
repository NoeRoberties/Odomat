extends "res://Scripts/Test/enemy_3d.gd"
## 3D Worm, same behaviour as the 2D Worm: hides underground, comes out next to the
## player, slams the ground (shockwave), then stays confused for 3 s - the only moment
## it can be hurt - and dives back.

const MODEL := preload("res://Assets/Enemy/3D/worm.glb")
const ZONE := 15.0             # wakes up when the player is this close to its home
const MIN_WAIT := 1.0          # 2D MIN_WAIT_TIME / MAX_WAIT_TIME
const MAX_WAIT := 3.0
const WARN_TIME := 0.9
const EMERGE_TIME := 0.45
const SLAM_TIME := 0.95
const SLAM_IMPACT := 0.6
const GETUP_TIME := 0.65
const CONFUSED_TIME := 3.0     # 2D CONFUSED_TIME
const DIVE_TIME := 0.5
const DEPTH := 3.6
const WAVE_DAMAGE := 20

enum State { HIDDEN, WARN, EMERGE, SLAM, GETUP, CONFUSED, DIVE }

var state := State.HIDDEN
var state_t := 1.0
var slammed := false
var hurt_t := 0.0
var spout_t := 0.0


func _model_scene() -> PackedScene:
	return MODEL

func _config() -> void:
	max_hp = 90
	knock_mult = 0.0  # rooted in the ground
	turn_speed = 6.0

func _model_scale() -> float:
	return 1.1

func _body_size() -> Vector2:
	return Vector2(0.45, 2.6)

func _bar_height() -> float:
	return 3.9

func hit_radius() -> float:
	return 0.35

func _respawn_time() -> float:
	return 10.0


func alive() -> bool:
	return not dead and state != State.HIDDEN and state != State.WARN


func _vulnerable() -> bool:
	return state == State.CONFUSED or state == State.GETUP


func _on_hit(_amount: int) -> void:
	hurt_t = 0.35  # stays confused, the timer keeps running
	replay("hurt")


func _on_die() -> void:
	super()
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(model, "position:y", -DEPTH, 0.8).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): model.visible = false)


func _on_respawn() -> void:
	_hide()


func _hide() -> void:
	state = State.HIDDEN
	state_t = randf_range(MIN_WAIT, MAX_WAIT)
	model.visible = false
	model.position.y = -DEPTH
	bar.visible = false


func _think(delta: float, to: Vector3, dist: float, player_ok: bool) -> Vector3:
	if not has_meta("ready"):
		set_meta("ready", true)
		_hide()
	state_t -= delta
	hurt_t -= delta
	anim.speed_scale = 1.0
	match state:
		State.HIDDEN:
			if state_t <= 0.0:
				state_t = 0.5
				var p: Vector3 = game.model.global_position
				if player_ok and _flat(p - home).length() < ZONE:
					_pick_spot(p)
		State.WARN:
			# the ground starts spitting earth, more and more, then the worm bursts out
			var k := 1.0 - clampf(state_t / WARN_TIME, 0.0, 1.0)
			spout_t -= delta
			if spout_t <= 0.0:
				spout_t = lerpf(0.16, 0.06, k)
				var jitter := Vector3(randf_range(-0.4, 0.4), 0.05, randf_range(-0.4, 0.4))
				earth(global_position + jitter, int(lerpf(8, 16, k)), lerpf(3.0, 6.5, k), Vector3.UP, 35.0, lerpf(1.0, 1.6, k), 0.8)
			if player_ok:
				face(to)
			if state_t <= 0.0:
				state = State.EMERGE
				state_t = EMERGE_TIME
				model.visible = true
				play("idle", 0.0)
				create_tween().tween_property(model, "position:y", 0.0, EMERGE_TIME) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				earth(global_position + Vector3(0, 0.2, 0), 26, 8.0, Vector3.UP, 55.0, 1.4, 0.9)
				game.shake = maxf(game.shake, 0.3)
		State.EMERGE:
			if player_ok:
				face(to)
			if state_t <= 0.0:
				state = State.SLAM
				state_t = SLAM_TIME
				slammed = false
				replay("slam", 0.1)
		State.SLAM:
			if not slammed and state_t < SLAM_TIME - SLAM_IMPACT:
				slammed = true
				var front := global_position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * 2.6 * _model_scale()
				var g = ground_at(front.x, front.z, global_position.y)
				if g != null:
					front = g
				spawn_wave(front, 5.5, 0.9, WAVE_DAMAGE, Color(1.0, 0.6, 0.3), 11.0, true)
				earth(front + Vector3(0, 0.2, 0), 24, 7.0, Vector3.UP, 60.0, 1.2)
				game.shake = maxf(game.shake, 0.6)
			if state_t <= 0.0:
				state = State.GETUP
				state_t = GETUP_TIME
				replay("getting_up", 0.05)
		State.GETUP:
			if state_t <= 0.0:
				_confused()
		State.CONFUSED:
			if hurt_t <= 0.0:
				play("confused", 0.2)
			if fmod(state_t, 0.5) < delta:  # little stars over the head
				game._burst(global_position + Vector3(0, 3.4, 0), Color(1, 0.95, 0.4), 3, 1.0)
			if state_t <= 0.0:
				state = State.DIVE
				state_t = DIVE_TIME
				bar.visible = false
				create_tween().tween_property(model, "position:y", -DEPTH, DIVE_TIME).set_ease(Tween.EASE_IN)
				earth(global_position + Vector3(0, 0.2, 0), 18, 5.0, Vector3.UP, 50.0, 1.1)
		State.DIVE:
			if state_t <= 0.0:
				_hide()
	return Vector3.ZERO


func _confused() -> void:
	state = State.CONFUSED
	state_t = CONFUSED_TIME
	if hp < max_hp:
		bar.visible = true


## Picks a spot 2-4 m around the player, on solid ground at the player's level.
func _pick_spot(p: Vector3) -> void:
	for i in 6:
		var a := randf() * TAU
		var r := randf_range(2.2, 4.0)
		var g = ground_at(p.x + cos(a) * r, p.z + sin(a) * r, p.y)
		if g == null or absf(g.y - p.y) > 1.0 or g.y < -0.7:
			continue  # cliff, ravine or swamp water
		global_position = g
		velocity = Vector3.ZERO
		face(_flat(p - g))
		rotation.y = facing
		state = State.WARN
		state_t = WARN_TIME
		spout_t = 0.0
		return

