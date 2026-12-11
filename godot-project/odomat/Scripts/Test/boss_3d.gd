extends "res://Scripts/Test/enemy_3d.gd"
## 3D Charger Boss (the mechanical cat of boss_cat.png), same fight as the 2D ChargerBoss:
## Phase 1: crouches and scrapes the ground, charges in a straight line. Hitting the arena edge hurts it,
##          throws 3 projectiles and a shockwave. It is open to hits right after a charge.
## Phase 2 (half HP): shield. Strafes and fires 3-shot spreads, then launches an orb:
##          hit the orb back (sword or charged shot = super deflect) to break the shield
##          and stun it. Damage per stun window is capped.

const MODEL := preload("res://Assets/Enemy/3D/boss.glb")
const COMET := preload("res://Scripts/Test/comet_fx.gd")
const BOSS_NAME := "CHAT-CHARGEUR"
const ARENA_R := 16.0
const ENGAGE_R := 14.0
const LOSE_R := 30.0
# phase 1
const TELEGRAPH_TIME := 0.8
const CHARGE_SPEED := 22.0
const CHARGE_MAX_TIME := 1.2
const CHARGE_DAMAGE := 15
const WALL_SELF_DAMAGE := 25
const WALL_STUN := 1.8
const PIVOT_TIME := 1.1
const TRAIL_EVERY := 0.18
# phase 2
const P2_SPEED := 3.2
const P2_RANGE := 7.0
const PRESSURE_TIME := 2.4
const FIRE_EVERY := 1.1
const ORB_TELEGRAPH := 0.75
const ORB_MAX_WAIT := 6.5
const ORB_SPEED := 5.5
const ORB_BACK_SPEED := 15.0
const ORB_SUPER_SPEED := 20.0
const ORB_DAMAGE := 15
const STUN_NORMAL := 2.5
const STUN_SUPER := 3.2
const SUPER_DAMAGE := 25
const WINDOW_CAP := 70
const RECOVER_TIME := 0.55

const GOLD := Color(1.0, 0.8, 0.0)
const CYAN := Color(0.25, 0.85, 1.0)
const MAGENTA := Color(1.0, 0.2, 0.75)
const EMBER := Color(1.0, 0.42, 0.06)  # boss projectiles (see comet_fx.gd)
const RED := Color(1.0, 0.25, 0.2)

enum State { WAIT, INTRO, TELEGRAPH, CHARGE, PIVOT, WALL_STUN, ROAR, PRESSURE, ORB_TELEGRAPH, ORB_ACTIVE, STUNNED, RECOVER, HOME }


class OrbProxy:
	## Registered in game.dummies so the sword / cannon can hit the orb.
	var boss
	func hit(amount: int, _kb: Vector3) -> bool:
		boss._deflect(amount)
		return false
	func alive() -> bool:
		return boss.orb_state == 1
	func hit_radius() -> float:
		return 0.4


var state := State.WAIT
var state_t := 0.0
var phase := 1
var engaged := false
var shield := false
var window_damage := 0
var charge_dir := Vector3.ZERO
var charge_hit := false
var trail_t := 0.0
var fire_t := 0.0
var strafe := 1.0
var scrape_t := 0.0
var shield_mesh: MeshInstance3D
var shield_mat: StandardMaterial3D
var posts: Array[MeshInstance3D] = []
var orb: Node3D
var orb_mat: StandardMaterial3D
var orb_state := 0  # 0 none, 1 toward the player, 2 back to the boss
var orb_dir := Vector3.ZERO
var orb_super := false
var orb_life := 0.0
var orb_entry: Dictionary
var tail_bone := -1


func _model_scene() -> PackedScene:
	return MODEL

func _config() -> void:
	max_hp = 300
	knock_mult = 0.15
	turn_speed = 8.0

func _model_scale() -> float:
	return 1.15

func _body_size() -> Vector2:
	return Vector2(1.0, 1.9)

func _bar_height() -> float:
	return 3.6

func hit_radius() -> float:
	return 1.1

func _respawn_time() -> float:
	return 30.0


func _vulnerable() -> bool:
	if phase == 1:
		return state in [State.PIVOT, State.WALL_STUN, State.WAIT, State.HOME]
	return not shield


func _on_hit(amount: int) -> void:
	_engage()
	if phase == 2:
		window_damage += amount
		if state == State.STUNNED and window_damage >= WINDOW_CAP:
			_start_recover()
	elif hp <= max_hp * 0.5:
		_start_roar()
	if state != State.STUNNED and state != State.WALL_STUN:
		replay("hurt", 0.05)
	_update_boss_bar()


func _on_die() -> void:
	super()
	shield_mesh.visible = false
	_kill_orb()
	_show_posts(false)
	engaged = false
	game.set_boss_bar(false)
	game.boss_defeated(global_position)
	vanish(3.0)


func _on_respawn() -> void:
	_reset()


func _reset() -> void:
	phase = 1
	shield = false
	hp = max_hp
	bar_mat.set_shader_parameter("ratio", 1.0)
	state = State.WAIT
	engaged = false
	shield_mesh.visible = false
	_kill_orb()
	_show_posts(false)
	game.set_boss_bar(false)


func _engage() -> void:
	if engaged:
		return
	engaged = true
	_show_posts(true)
	_update_boss_bar()
	if state == State.WAIT:
		state = State.INTRO
		state_t = 1.3
		replay("roar", 0.1)


func _update_boss_bar() -> void:
	game.set_boss_bar(true, maxf(hp, 0) / float(max_hp), BOSS_NAME + ("  -  BOUCLIER" if shield else ""))


# =====================================================================  brain
func _think(delta: float, to: Vector3, dist: float, player_ok: bool) -> Vector3:
	if shield_mesh == null:
		_build_fx()
	state_t -= delta
	anim.speed_scale = 1.0
	bar.visible = false  # the boss uses the big bar at the top of the screen
	_update_orb(delta)
	if shield:
		shield_mat.albedo_color.a = 0.22 + 0.06 * sin(Time.get_ticks_msec() * 0.008)
		shield_mesh.rotate_y(delta * 1.4)
	var player_home := _flat(game.model.global_position - home).length()
	if not engaged:
		if state == State.WAIT and player_ok and player_home < ENGAGE_R:
			_engage()
		elif state == State.HOME:
			return _go_home()
		else:
			play("idle")
			return Vector3.ZERO
	elif game.dead or player_home > LOSE_R:
		_reset()
		state = State.HOME
		return Vector3.ZERO

	var move := Vector3.ZERO
	match state:
		State.INTRO:
			face(to)
			if state_t <= 0.0:
				_start_telegraph()
		State.TELEGRAPH:
			play("telegraph", 0.12)
			var k := 1.0 - clampf(state_t / TELEGRAPH_TIME, 0.0, 1.0)
			if k < 0.7:  # follows the player, then locks
				face(to)
				charge_dir = to.normalized()
			scrape_t -= delta
			if scrape_t <= 0.0:  # back paws scrape the ground, faster and faster
				scrape_t = lerpf(0.2, 0.07, k)
				var back := -Vector3(sin(rotation.y), 0, cos(rotation.y))
				var side := Vector3(-back.z, 0, back.x) * (0.5 if randf() < 0.5 else -0.5)
				earth(global_position + back * 0.8 + side + Vector3(0, 0.1, 0), 6, 4.0, (back + Vector3.UP * 0.7).normalized(), 25.0, 1.3, 0.6)
			if state_t <= 0.0:
				state = State.CHARGE
				state_t = CHARGE_MAX_TIME
				charge_hit = false
				trail_t = 0.0
				earth(global_position + Vector3(0, 0.1, 0), 18, 6.0, (-charge_dir + Vector3.UP).normalized(), 45.0, 1.2)
		State.CHARGE:
			play("charge", 0.05)
			anim.speed_scale = 1.6
			move = charge_dir * CHARGE_SPEED
			trail_t -= delta
			if trail_t <= 0.0:
				trail_t = TRAIL_EVERY
				spawn_wave(global_position, 1.6, 0.35, 8, GOLD, 6.0)
			if not charge_hit and player_ok and dist < 2.0:
				charge_hit = game.player_hit(CHARGE_DAMAGE, charge_dir, 14.0)
			var out := _flat(global_position + charge_dir * 0.5 - home).length() > ARENA_R
			if out or (is_on_wall() and state_t < CHARGE_MAX_TIME - 0.1):
				_wall_impact()
			elif state_t <= 0.0:
				state = State.PIVOT
				state_t = PIVOT_TIME
				replay("idle", 0.2)
		State.PIVOT:
			play("idle", 0.2)
			move = charge_dir * maxf(0.0, state_t - PIVOT_TIME + 0.4) * 20.0  # skid
			if state_t <= 0.0:
				_start_telegraph()
		State.WALL_STUN:
			play("stunned", 0.15)
			if state_t <= 0.0:
				_start_telegraph()
		State.ROAR:
			if state_t <= 0.0:
				_start_pressure()
		State.PRESSURE:
			move = _strafe(to, dist, P2_SPEED)
			play("walk")
			fire_t -= delta
			if fire_t <= 0.0:
				fire_t = FIRE_EVERY
				_fire_spread(to)
			if state_t <= 0.0:
				state = State.ORB_TELEGRAPH
				state_t = ORB_TELEGRAPH
				replay("roar", 0.1)
				anim.speed_scale = 2.0
		State.ORB_TELEGRAPH:
			face(to)
			anim.speed_scale = 2.0
			if fmod(state_t, 0.12) < delta:  # energy gathers in the tail orb
				game._burst(_tail_tip(), EMBER if randf() < 0.6 else COMET.INFERNO[2], 4, 1.5)
			if state_t <= 0.0:
				_launch_orb(to)
				state = State.ORB_ACTIVE
				state_t = ORB_MAX_WAIT
		State.ORB_ACTIVE:
			move = _strafe(to, dist, P2_SPEED * 0.55)
			play("walk")
			if state_t <= 0.0 or orb_state == 0:
				_kill_orb()
				_start_pressure()
		State.STUNNED:
			play("stunned", 0.15)
			if fmod(state_t, 0.5) < delta:
				game._burst(global_position + Vector3(0, 2.8, 0), Color(1, 0.95, 0.4), 4, 1.5)
			if state_t <= 0.0:
				_start_recover()
		State.RECOVER:
			play("roar", 0.1)
			if state_t <= 0.0:
				shield = true
				shield_mesh.visible = true
				window_damage = 0
				spawn_wave(global_position, 6.0, 0.6, 10, CYAN, 10.0)
				_update_boss_bar()
				_start_pressure()
	return move


func _go_home() -> Vector3:
	var back := _flat(home - global_position)
	if back.length() < 1.0:
		state = State.WAIT
		return Vector3.ZERO
	face(back)
	play("walk")
	return back.normalized() * 5.0


func _strafe(to: Vector3, dist: float, speed: float) -> Vector3:
	face(to)
	var dir := to.normalized()
	var side := Vector3(-dir.z, 0, dir.x) * strafe
	var radial := 0.0
	if dist > P2_RANGE + 1.5:
		radial = 0.85
	elif dist < P2_RANGE - 1.5:
		radial = -0.85
	var want := (dir * radial + side * 0.75).normalized()
	if _flat(global_position + want - home).length() > ARENA_R - 1.0:
		want = _flat(home - global_position).normalized()
		strafe = -strafe
	return want * speed


func _start_telegraph() -> void:
	state = State.TELEGRAPH
	state_t = TELEGRAPH_TIME
	scrape_t = 0.0


func _wall_impact() -> void:
	game.shake = maxf(game.shake, 0.8)
	hp -= WALL_SELF_DAMAGE  # same as the 2D boss: charging into the wall hurts it
	flash(RED, 3.0)
	game._damage_number(global_position + Vector3(0, 3.0, 0), WALL_SELF_DAMAGE)
	knock = -charge_dir * 8.0
	for off in [-0.45, 0.0, 0.45]:
		var d := (-charge_dir).rotated(Vector3.UP, off)
		fire_shot(global_position + Vector3(0, 1.1, 0) + d, d, "ball", GOLD * 1.4, 10.0, 10, 0.7)
	spawn_wave(global_position, 4.5, 0.5, 10, GOLD, 10.0)
	_update_boss_bar()
	if hp <= 0:
		kill()
		return
	if hp <= max_hp * 0.5:
		_start_roar()
	else:
		state = State.WALL_STUN
		state_t = WALL_STUN
		replay("stunned", 0.1)


func _start_roar() -> void:
	if phase == 2:
		return
	phase = 2
	hp = mini(hp, int(max_hp * 0.5))
	shield = true
	shield_mesh.visible = true
	state = State.ROAR
	state_t = 1.3
	replay("roar", 0.1)
	spawn_wave(global_position, 7.0, 0.7, 12, CYAN, 12.0)
	_update_boss_bar()


func _start_pressure() -> void:
	state = State.PRESSURE
	state_t = PRESSURE_TIME
	fire_t = 0.65
	strafe = -strafe


func _start_recover() -> void:
	state = State.RECOVER
	state_t = RECOVER_TIME


func _fire_spread(to: Vector3) -> void:
	replay("shoot", 0.05)
	var start := _tail_tip()
	var aim: Vector3 = game.model.global_position + Vector3(0, 0.8, 0) - start
	aim = aim.normalized()
	for off in [-0.28, 0.0, 0.28]:
		var dir := aim.rotated(Vector3.UP, off)
		var fx: Node3D = COMET.build(0.26, COMET.INFERNO)
		fire_node(fx, start, dir, EMBER, 11.0, 10, 0.65, 2.5, 6.0,
			func(pos: Vector3): COMET.explode(fx, game, pos, COMET.INFERNO))
		fx.look_at(start + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		COMET.animate(fx)
	# muzzle flash at the tail tip
	game._burst(start, COMET.INFERNO[0], 6, 3.0)
	game._burst(start, EMBER, 12, 4.5)
	game._burst(start, COMET.INFERNO[2], 6, 3.5)


func _tail_tip() -> Vector3:
	if tail_bone < 0:
		tail_bone = skeleton.find_bone("tail6")
	return (skeleton.global_transform * skeleton.get_bone_global_pose(tail_bone)).origin


# =====================================================================  deflect orb
func _launch_orb(to: Vector3) -> void:
	orb_dir = to.normalized()
	orb.global_position = global_position + orb_dir * 1.6
	orb.visible = true
	orb_state = 1
	orb_super = false
	orb_life = 7.0
	COMET.set_palette(orb.get_child(0), COMET.INFERNO)
	if orb_entry.is_empty():
		var p := OrbProxy.new()
		p.boss = self
		orb_entry = {"node": orb, "enemy": p, "alive": true, "transient": true}
	orb_entry.alive = true
	if not game.dummies.has(orb_entry):
		game.dummies.append(orb_entry)


func _deflect(amount: int) -> void:
	if orb_state != 1:
		return
	orb_super = amount >= 20  # big sword hits and charged shots
	orb_state = 2
	orb_life = 4.0
	COMET.set_palette(orb.get_child(0), COMET.SUPER if orb_super else COMET.DEFLECT)
	game._burst(orb.global_position + Vector3(0, 1.1, 0), GOLD if orb_super else CYAN, 16, 6.0)
	game._hit_stop(0.06)


func _update_orb(delta: float) -> void:
	if orb_state == 0:
		return
	orb_life -= delta
	var p: Vector3 = orb.global_position
	var player: Vector3 = game.model.global_position
	if orb_state == 1:
		var want := _flat(player - p).normalized()
		orb_dir = orb_dir.slerp(want, minf(1.0, delta * 0.8)).normalized()  # slight homing
		p += orb_dir * ORB_SPEED * delta
		if not game.dead and _flat(player - p).length() < 0.8 and absf(player.y - p.y) < 1.6:
			if game.player_hit(ORB_DAMAGE, orb_dir, 10.0):
				_kill_orb()
				return
	else:
		var want := _flat(global_position - p).normalized()
		orb_dir = orb_dir.slerp(want, minf(1.0, delta * 10.0)).normalized()
		p += orb_dir * (ORB_SUPER_SPEED if orb_super else ORB_BACK_SPEED) * delta
		if _flat(global_position - p).length() < 1.6:
			_orb_hits_boss()
			return
	var g = ground_at(p.x, p.z, p.y)
	p.y = g.y if g != null else p.y
	orb.global_position = p
	if orb_dir.length_squared() > 0.01:  # the comet's tail points backwards
		orb.look_at(p + _flat(orb_dir), Vector3.UP)
	var s := 1.0 + 0.14 * sin(Time.get_ticks_msec() * 0.02)
	orb.get_child(0).scale = Vector3.ONE * s
	if orb_life <= 0.0:
		_kill_orb()


func _orb_hits_boss() -> void:
	_kill_orb()
	shield = false
	shield_mesh.visible = false
	window_damage = 0
	game._burst(global_position + Vector3(0, 1.5, 0), CYAN, 30, 8.0)
	game.shake = maxf(game.shake, 0.7)
	state = State.STUNNED
	state_t = STUN_SUPER if orb_super else STUN_NORMAL
	replay("stunned", 0.1)
	if orb_super:
		hit(SUPER_DAMAGE, Vector3.ZERO)
		game._damage_number(global_position + Vector3(0, 3.0, 0), SUPER_DAMAGE)
	_update_boss_bar()


func _kill_orb() -> void:
	if orb == null:
		return
	if orb_state != 0:
		var pal: Array[Color] = COMET.INFERNO if orb_state == 1 else (COMET.SUPER if orb_super else COMET.DEFLECT)
		COMET.explode(orb.get_child(0), game, orb.global_position + Vector3(0, 1.1, 0), pal, true)
		_rebuild_orb_fx()
	orb_state = 0
	orb.visible = false  # the game drops the dummy entry once it is no longer alive


# =====================================================================  visuals
## The orb is a big comet (child 0 of `orb`, scaled by _update_orb for the pulse). Rebuilt
## after it explodes, since the explosion takes its trail away.
func _rebuild_orb_fx() -> void:
	for c in orb.get_children():
		orb.remove_child(c)
		c.queue_free()
	var fx: Node3D = COMET.build(0.4, COMET.INFERNO)
	fx.position.y = 1.1
	orb.add_child(fx)
	COMET.animate(fx)


func _build_fx() -> void:
	shield_mat = glow_mat(Color(CYAN.r, CYAN.g, CYAN.b, 0.25), true)
	shield_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.3
	sm.height = 3.6
	sm.radial_segments = 24
	sm.rings = 12
	shield_mesh.mesh = sm
	shield_mesh.material_override = shield_mat
	shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mesh.position.y = 1.4
	shield_mesh.visible = false
	add_child(shield_mesh)
	orb = Node3D.new()
	game.add_child(orb)
	orb.visible = false
	_rebuild_orb_fx()
	# light posts marking the arena edge (the 2D boss had walls)
	var post_mat := glow_mat(Color(CYAN.r, CYAN.g, CYAN.b, 0.55), true)
	var pm := CylinderMesh.new()
	pm.top_radius = 0.08
	pm.bottom_radius = 0.14
	pm.height = 2.4
	pm.radial_segments = 6
	for i in 24:
		var a := i / 24.0 * TAU
		var x := home.x + cos(a) * ARENA_R
		var z := home.z + sin(a) * ARENA_R
		var g = ground_at(x, z, home.y + 3.0)
		var post := MeshInstance3D.new()
		post.mesh = pm
		post.material_override = post_mat
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		post.visible = false
		game.add_child(post)
		post.global_position = (g if g != null else Vector3(x, home.y, z)) + Vector3(0, 1.2, 0)
		posts.append(post)


func _show_posts(on: bool) -> void:
	for p in posts:
		p.visible = on


func _exit_tree() -> void:
	super()
	if orb:
		orb.queue_free()
	for p in posts:
		p.queue_free()
