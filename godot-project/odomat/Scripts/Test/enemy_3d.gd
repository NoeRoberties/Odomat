extends CharacterBody3D
## Base for the 3D enemies of the map test (scorpion, beetle, worm, boss).
## Handles the model, toon materials, the health bar (2D EnemyHealthBar textures),
## damage flash, knockback, gravity, respawn, projectiles and shockwaves.
## The game (map_3d_test.gd) registers each enemy in `dummies`, so the sword and the
## cannon hit it through hit() / alive().

const BAR_OVER := preload("res://Assets/HUD/EnemyHealthBar/EnemyHealthBarOver.png")
const BAR_PROGRESS := preload("res://Assets/HUD/EnemyHealthBar/EnemyHealthBarProgress.png")
const CONTACT_SHADOW_SHADER := preload("res://Assets/Shaders/contact_shadow_2d.gdshader")
const GRAVITY := 30.0
const BAR_SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled;
uniform sampler2D over_tex : source_color, filter_nearest;
uniform sampler2D progress_tex : source_color, filter_nearest;
uniform float ratio = 1.0;
void vertex() {  // billboard
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec4 o = texture(over_tex, UV);
	vec4 p = texture(progress_tex, UV);
	p.a *= step(UV.x, ratio);
	vec4 c = p.a > 0.5 ? p : vec4(0.08, 0.02, 0.06, 0.85 * step(0.08, UV.y) * step(UV.y, 0.92));
	c = o.a > 0.5 ? o : c;
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""
static var bar_shader: Shader
static var shared_meshes := {}

var game  # map_3d_test.gd (untyped: we call its helpers)
var home := Vector3.ZERO
var max_hp := 50
var hp := 50
var dead := false
var respawn_t := 0.0
var respawns := true  # false: stays dead once killed
var facing := 0.0
var turn_speed := 14.0
var knock := Vector3.ZERO
var knock_mult := 1.0
var fall := 0.0
var landed := false  # home snaps to the ground on the first landing

var model: Node3D
var anim: AnimationPlayer
var skeleton: Skeleton3D
var mats: Array[StandardMaterial3D] = []
var _outline_pairs: Array[Array] = []
var _contact_shadow: MeshInstance3D
var _anim_fps := 0
var _anim_accum := 0.0
var bar: MeshInstance3D
var bar_mat: ShaderMaterial

var shots: Array[Dictionary] = []
var waves: Array[Dictionary] = []


# =====================================================================  to override
func _model_scene() -> PackedScene:
	return null

func _config() -> void:  # set max_hp, sizes... before the model is built
	pass

func _model_scale() -> float:
	return 1.0

func _body_size() -> Vector2:  # collision cylinder radius, height
	return Vector2(0.5, 0.8)

func _bar_height() -> float:
	return 1.8

func hit_radius() -> float:  # extra reach for the sword / cannon on big enemies
	return 0.0

func _respawn_time() -> float:
	return 8.0

func _think(_delta: float, _to: Vector3, _dist: float, _player_ok: bool) -> Vector3:
	return Vector3.ZERO  # desired horizontal velocity

func _vulnerable() -> bool:
	return true

func _on_hit(_amount: int) -> void:
	pass

func _on_die() -> void:
	anim.play("death", 0.08)

func _on_respawn() -> void:
	pass


# =====================================================================  setup
func setup(g, pos: Vector3) -> void:
	game = g
	home = pos
	_config()
	hp = max_hp
	collision_layer = 4
	collision_mask = 1  # map only: enemies never block the player
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.5
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	var size := _body_size()
	sh.radius = size.x
	sh.height = size.y
	cs.shape = sh
	cs.position.y = size.y / 2.0 + 0.05
	add_child(cs)
	model = _model_scene().instantiate()
	add_child(model)
	model.scale = Vector3.ONE * _model_scale()
	anim = model.find_child("AnimationPlayer", true, false)
	skeleton = model.find_child("Skeleton3D", true, false)
	for n in anim.get_animation_list():
		if n in ["idle", "walk", "aim", "alert", "rush", "dizzy", "confused", "telegraph", "charge", "stunned"]:
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_toonify()
	_build_contact_shadow()
	_build_bar()
	global_position = pos
	facing = randf() * TAU
	rotation.y = facing
	play("idle", 0.0)


func _toonify() -> void:
	var use_2d: bool = game != null and game.has_method("_is_2d") and game._is_2d()
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if not src is StandardMaterial3D:
				continue
			var mat := src.duplicate() as StandardMaterial3D
			if not mat.emission_enabled:
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 0.08
				mat.emission = Color.WHITE
				mat.emission_energy_multiplier = 0.0
				mat.emission_enabled = true
				mats.append(mat)
			var outline := StandardMaterial3D.new()
			outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			outline.albedo_color = Color(0.03, 0.0, 0.03)
			outline.cull_mode = BaseMaterial3D.CULL_FRONT
			outline.grow = true
			outline.grow_amount = 0.014 * _model_scale()
			mat.next_pass = null if use_2d else outline
			_outline_pairs.append([mat, outline])
			mi.set_surface_override_material(i, mat)


func _build_contact_shadow() -> void:
	_contact_shadow = MeshInstance3D.new()
	var qm := QuadMesh.new()
	var r := _body_size().x * 2.25
	qm.size = Vector2(r, r * 0.88)
	_contact_shadow.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = CONTACT_SHADOW_SHADER
	_contact_shadow.material_override = sm
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow.rotation.x = -PI * 0.5
	_contact_shadow.position.y = 0.055
	add_child(_contact_shadow)


func set_hull_outlines(enabled: bool) -> void:
	for pair in _outline_pairs:
		(pair[0] as BaseMaterial3D).next_pass = pair[1] if enabled else null


func set_animation_fps(fps: int) -> void:
	_anim_fps = maxi(fps, 0)
	_anim_accum = 0.0
	if anim:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if _anim_fps > 0 \
				else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE


func _snap_anim_pose() -> void:
	if _anim_fps > 0 and anim:
		anim.advance(0.001)


func _build_bar() -> void:
	if bar_shader == null:
		bar_shader = Shader.new()
		bar_shader.code = BAR_SHADER
	bar_mat = ShaderMaterial.new()
	bar_mat.shader = bar_shader
	bar_mat.render_priority = 2
	bar_mat.set_shader_parameter("over_tex", BAR_OVER)
	bar_mat.set_shader_parameter("progress_tex", BAR_PROGRESS)
	var qm := QuadMesh.new()
	qm.size = Vector2(1.28, 0.24)  # 64 x 12 px texture
	bar = MeshInstance3D.new()
	bar.mesh = qm
	bar.material_override = bar_mat
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.extra_cull_margin = 2.0
	add_child(bar)
	bar.position.y = _bar_height()
	bar.visible = false


func play(n: String, blend := 0.15) -> void:
	if anim.current_animation != n:
		anim.play(n, blend)
		_snap_anim_pose()


func replay(n: String, blend := 0.05) -> void:
	anim.play(n, blend)
	anim.seek(0.0, true)
	_snap_anim_pose()


func alive() -> bool:
	return not dead


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func face(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		facing = atan2(dir.x, dir.z)


# =====================================================================  damage
## Returns true if the hit counted (damage number + combo), false if blocked / ignored.
func hit(amount: int, kb: Vector3) -> bool:
	if dead:
		return false
	if not _vulnerable():
		game._burst(global_position + Vector3(0, _bar_height() * 0.5, 0), Color(0.7, 0.9, 1.0), 6, 3.0)
		return false
	hp -= amount
	if not (game != null and game.has_method("_is_2d") and game._is_2d()):
		bar.visible = true
	bar_mat.set_shader_parameter("ratio", maxf(hp, 0) / float(max_hp))
	flash(Color.WHITE)
	knock = _flat(kb) * knock_mult
	if hp <= 0:
		kill()
		return true
	_on_hit(amount)
	return true


func kill() -> void:
	dead = true
	respawn_t = _respawn_time()
	bar.visible = false
	_on_die()


func flash(color: Color, energy := 2.5) -> void:
	for m in mats:
		m.emission = color
		m.emission_energy_multiplier = energy
		create_tween().tween_property(m, "emission_energy_multiplier", 0.0, 0.15)


func vanish(delay: float) -> void:
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(model, "scale", Vector3(1.15, 0.05, 1.15) * _model_scale(), 0.25)
	tw.tween_property(model, "scale", Vector3.ZERO, 0.1)


func _respawn() -> void:
	dead = false
	hp = max_hp
	bar_mat.set_shader_parameter("ratio", 1.0)
	bar.visible = false
	global_position = home + Vector3(0, 0.5, 0)
	velocity = Vector3.ZERO
	knock = Vector3.ZERO
	model.scale = Vector3.ONE * 0.01
	create_tween().tween_property(model, "scale", Vector3.ONE * _model_scale(), 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	play("idle", 0.0)
	game._burst(global_position + Vector3(0, 0.4, 0), Color(0.45, 1.0, 0.3), 16, 4.0)
	_on_respawn()


# =====================================================================  loop
func _process(delta: float) -> void:
	if _contact_shadow != null:
		_contact_shadow.visible = model != null and model.visible and model.scale.x > 0.05
	if _anim_fps > 0 and anim != null:
		_anim_accum += delta
		var step_dt := 1.0 / float(_anim_fps)
		if _anim_accum >= step_dt:
			var adv := floorf(_anim_accum / step_dt) * step_dt
			_anim_accum -= adv
			anim.advance(adv)


func _physics_process(delta: float) -> void:
	_update_shots(delta)
	_update_waves(delta)
	var move := Vector3.ZERO
	if not landed:
		if is_on_floor():
			landed = true
			home = global_position
	elif dead:
		if respawns:
			respawn_t -= delta
			if respawn_t <= 0.0:
				_respawn()
	else:
		var target: Vector3 = game.model.global_position
		var to := _flat(target - global_position)
		var player_ok: bool = not game.dead and absf(target.y - global_position.y) < 3.5
		move = _think(delta, to, to.length(), player_ok)
	knock = knock.move_toward(Vector3.ZERO, 25.0 * delta)
	fall = 0.0 if is_on_floor() else minf(fall + GRAVITY * delta, 30.0)
	var h := move + knock
	velocity = Vector3(h.x, -fall, h.z)
	move_and_slide()
	if global_position.y < -12.0 and (respawns or not dead):
		_respawn()
	rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-turn_speed * delta))


# =====================================================================  projectiles
func mesh(key: String) -> Mesh:
	if not shared_meshes.has(key):
		match key:
			"dart":
				var c := CapsuleMesh.new()
				c.radius = 0.07
				c.height = 0.55
				c.radial_segments = 8
				c.rings = 2
				shared_meshes[key] = c
			"ball":
				var s := SphereMesh.new()
				s.radius = 0.22
				s.height = 0.44
				s.radial_segments = 12
				s.rings = 6
				shared_meshes[key] = s
			"ring":
				var t := TorusMesh.new()
				t.inner_radius = 0.9
				t.outer_radius = 1.0
				t.rings = 32
				t.ring_segments = 6
				shared_meshes[key] = t
			"plane":
				var p := PlaneMesh.new()
				p.size = Vector2.ONE
				shared_meshes[key] = p
	return shared_meshes[key]


func glow_mat(color: Color, additive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if additive or color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


func fire_shot(start: Vector3, dir: Vector3, kind: String, color: Color, speed: float, damage: int,
		radius := 0.5, life := 2.5, knock_force := 6.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(kind)
	mi.material_override = glow_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(mi)
	mi.global_position = start
	if kind == "dart":
		mi.look_at(start + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		mi.rotate_object_local(Vector3.RIGHT, PI / 2)  # capsule is Y-aligned
	shots.append({"node": mi, "dir": dir, "speed": speed, "dmg": damage, "r": radius, "life": life,
		"knock": knock_force, "color": color})


## Same as fire_shot with a ready-made visual node; `on_end(pos)` runs when the shot ends
## (wall, player, timeout), before the node is freed.
func fire_node(node: Node3D, start: Vector3, dir: Vector3, color: Color, speed: float, damage: int,
		radius := 0.5, life := 2.5, knock_force := 6.0, on_end := Callable()) -> void:
	game.add_child(node)
	node.global_position = start
	var d := {"node": node, "dir": dir, "speed": speed, "dmg": damage, "r": radius, "life": life,
		"knock": knock_force, "color": color}
	if on_end.is_valid():
		d["end"] = on_end
	shots.append(d)


func _update_shots(delta: float) -> void:
	var i := shots.size() - 1
	while i >= 0:
		var d: Dictionary = shots[i]
		var prev: Vector3 = d.node.global_position
		var nxt: Vector3 = prev + d.dir * d.speed * delta
		d.node.global_position = nxt
		d.life -= delta
		var done: bool = d.life <= 0.0
		if not done and game._bullet_blocked(prev, nxt):
			if not d.has("end"):
				game._burst(prev, d.color, 5, 2.0)
			done = true
		if not done and not game.dead:
			var p: Vector3 = game.model.global_position + Vector3(0, 0.8, 0)
			if Geometry3D.get_closest_point_to_segment(p, prev, nxt).distance_to(p) < d.r:
				done = game.player_hit(d.dmg, d.dir, d.knock)
		if done:
			if d.has("end"):
				d.end.call(d.node.global_position)
			d.node.queue_free()
			shots.remove_at(i)
		i -= 1


## Expanding ring on the ground: hurts the player once when it sweeps over them (dash = dodge).
## `earthy`: instead of the glowing ring mesh, the wave is a ring of earth clods
## bursting out of the ground as it travels (same clods as `earth()`).
func spawn_wave(center: Vector3, max_r: float, time: float, damage: int, color: Color, knock_force := 9.0, earthy := false) -> void:
	var mi: MeshInstance3D = null
	var m: StandardMaterial3D = null
	if not earthy:
		mi = MeshInstance3D.new()
		mi.mesh = mesh("ring")
		m = glow_mat(Color(color.r, color.g, color.b, 0.9), true)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.add_child(mi)
		mi.global_position = center + Vector3(0, 0.15, 0)
		mi.scale = Vector3(0.1, 0.4, 0.1)
		game._burst(center + Vector3(0, 0.2, 0), color, 14, 5.0)
	waves.append({"node": mi, "mat": m, "c": center, "max_r": max_r, "time": time, "t": 0.0, "dmg": damage,
		"knock": knock_force, "done": false, "earthy": earthy, "last_r": 0.0})
	game.shake = maxf(game.shake, 0.35)


func _update_waves(delta: float) -> void:
	var i := waves.size() - 1
	while i >= 0:
		var w: Dictionary = waves[i]
		w.t += delta
		var k: float = clampf(w.t / w.time, 0.0, 1.0)
		var r: float = lerpf(0.2, w.max_r, 1.0 - pow(1.0 - k, 2.0))
		if w.earthy:
			# Spawn a new band of clods each time the front moved far enough.
			if r - w.last_r >= EARTH_RING_STEP or (k >= 1.0 and r > w.last_r + 0.05):
				var fade := 1.0 - k * 0.6
				earth_ring(w.c + Vector3(0, 0.1, 0), r, lerpf(3.5, 2.0, k), 1.1 * fade)
				w.last_r = r
		else:
			w.node.scale = Vector3(r, 0.4 + r * 0.1, r)
			w.mat.albedo_color.a = 0.9 * (1.0 - k)
		if not w.done and not game.dead:
			var p: Vector3 = game.model.global_position
			var dist := _flat(p - w.c).length()
			if absf(dist - r) < 0.55 and absf(p.y - w.c.y) < 1.2:
				var away := _flat(p - w.c).normalized()
				if game.player_hit(w.dmg, away, w.knock):
					w.done = true
		if k >= 1.0:
			if w.node != null:
				w.node.queue_free()
			waves.remove_at(i)
		i -= 1


## Lit (non glowing) clods of earth / dust thrown out of the ground: the only warning
## the enemies give before an attack. `dir` = main direction, `spread` in degrees.
static var earth_mesh: BoxMesh
static var earth_ramp: Gradient
static var active_earth := 0
const EARTH_RING_STEP := 0.45  # metres the earthy wave travels between two bands of clods

func earth(pos: Vector3, amount: int, speed: float, dir := Vector3.UP, spread := 25.0, size := 1.0, life := 0.7) -> void:
	if active_earth >= 60:
		return
	_ensure_earth_mesh()
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.5 * size
	p.scale_amount_max = 1.4 * size
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25 * size
	_launch_earth(p, pos)


## One band of clods popping out of the ground along a circle of `radius`
## (used by earthy shockwaves). Not limited by the `earth()` cap: a wave is short.
func earth_ring(center: Vector3, radius: float, speed: float, size := 1.0) -> void:
	_ensure_earth_mesh()
	var p := CPUParticles3D.new()
	p.amount = clampi(int(radius * TAU * 3.5), 14, 96)
	p.lifetime = 0.55
	p.direction = Vector3.UP
	p.spread = 30.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.5 * size
	p.scale_amount_max = 1.3 * size
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius
	p.emission_ring_inner_radius = maxf(radius - 0.35, 0.0)
	p.emission_ring_height = 0.1
	_launch_earth(p, center, false)


func _launch_earth(p: CPUParticles3D, pos: Vector3, counted := true) -> void:
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.85
	p.randomness = 0.5
	p.gravity = Vector3(0, -16, 0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.color_initial_ramp = earth_ramp
	p.mesh = earth_mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(p)
	p.global_position = pos
	p.emitting = true
	if counted:
		active_earth += 1
	p.finished.connect(func():
		if counted:
			active_earth -= 1
		p.queue_free())


func _ensure_earth_mesh() -> void:
	if earth_mesh == null:
		earth_mesh = BoxMesh.new()
		earth_mesh.size = Vector3.ONE * 0.15
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.roughness = 1.0
		earth_mesh.material = m
		earth_ramp = Gradient.new()
		earth_ramp.set_color(0, Color(0.2, 0.11, 0.05))
		earth_ramp.set_color(1, Color(0.42, 0.26, 0.13))
		earth_ramp.add_point(0.5, Color(0.3, 0.18, 0.08))


func ground_at(x: float, z: float, near_y: float) -> Variant:
	var hit_info: Dictionary = game._ray(Vector3(x, near_y + 6.0, z), Vector3(x, near_y - 8.0, z))
	return null if hit_info.is_empty() else hit_info.position


func _exit_tree() -> void:
	for d in shots:
		if is_instance_valid(d.node):
			d.node.queue_free()
	for w in waves:
		if is_instance_valid(w.node):
			w.node.queue_free()
