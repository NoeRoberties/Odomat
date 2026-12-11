extends Node3D
## Playground for the 3D Player model (Assets/Player/3D/player.glb).
## Open Scenes/Test/Player3DTest.tscn and press F6.
##
## Left click: sword combo (3 hits)
## Right click: cannon. Each click fires a small shot (spam = machine gun).
## Hold to charge a big shot, release to fire it, then 2 s cooldown.
## Sword and cannon never run at the same time.
## Shift: dash   ZQSD / WASD: move   1 / 2: swap arm modules

const MODEL := preload("res://Assets/Player/3D/player.glb")
const SLASH_3D := preload("res://Scripts/Test/slash_3d.gd")
const CONTACT_SHADOW_SHADER := preload("res://Assets/Shaders/contact_shadow_2d.gdshader")

# --- feel
const MOVE_SPEED := 6.5
const ACCEL := 60.0
const DASH_SPEED := 22.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 0.45
const TAP_RATE := 0.09         # fastest rate for the small shots (spamming right click)
const TAP_LOCK := 0.12         # sword blocked briefly after a small shot
const HOLD_TO_CHARGE := 0.2    # keep right click down this long to start charging
const CHARGE_TIME := 1.0       # then this long for a full charge
const CANNON_COOLDOWN := 2.0   # after any shot, small or charged
const SHOT_LOCK := 0.3         # sword is blocked while the shot recoil plays
const COMBO_WINDOW := 0.45
const ARENA := 13.0

const COMBO := [&"attack_sword", &"attack_sword_2", &"attack_sword_3"]
const COMBO_HIT_TIME := [0.16, 0.16, 0.22]  # seconds until the blade connects
const COMBO_LENGTH := [0.36, 0.36, 0.55]
const COMBO_DAMAGE := [10, 12, 25]
const COMBO_KNOCK := [5.0, 6.0, 12.0]
const UPPER_BONES := ["spine", "neck", "head", "upperarm.L", "forearm.L", "hand.L",
	"upperarm.R", "forearm.R", "hand.R"]

const MAGENTA := Color(1.0, 0.15, 0.85)

var model: Node3D
var anim: AnimationPlayer
var tree: AnimationTree
var upper_anim: AnimationNodeAnimation
var full_anim: AnimationNodeAnimation
var skeleton: Skeleton3D
var cam: Camera3D
var meshes: Array[MeshInstance3D] = []

var velocity := Vector3.ZERO
var facing := 0.0
var aim_lock := 0.0
var dash_timer := 0.0
var dash_cd := 0.0
var dash_dir := Vector3.ZERO
var ghost_timer := 0.0
var cannon_cd := 0.0
var tap_cd := 0.0
var tap_queued := false
var shoot_was_held := false
var hold_time := -1.0
var tap_count := 0
var charging := false
var charge := 0.0
var shot_lock := 0.0
var charge_orb: MeshInstance3D
var charge_orb_mat: StandardMaterial3D
var cannon_bar: ProgressBar
var cannon_fill: StyleBoxFlat
var cannon_label: Label
var attack_timer := 0.0
var combo_step := -1
var combo_reset := 0.0
var queued_attack := false
var dead := false
var left_cannon := true
var right_sword := true

var shake := 0.0
var cam_offset := Vector3(0, 9.0, 7.5)
var cam_focus_cur := Vector3.ZERO
var cam_zoom_cur := 1.0
var display_2d = null  # Map2DDisplay host when running in 2D visual mode
var sun_light: DirectionalLight3D
var world_env: Environment
var contact_shadow: MeshInstance3D
var _player_outline_pairs: Array[Array] = []
var anim_fps := 0
var _anim_accum := 0.0
var dummies: Array[Dictionary] = []
var bullets: Array[Dictionary] = []
var combo_label: Label
var combo_count := 0
var combo_count_timer := 0.0

# pools / caches (nothing is allowed to pile up)
const MAX_BULLETS := 40
const MAX_BURSTS := 24
const MAX_NUMBERS := 20
const GHOST_POOL := 8
var ghosts: Array[Dictionary] = []
var ghost_next := 0
var burst_meshes := {}
var bullet_mesh: SphereMesh
var flash_light: OmniLight3D
var flash_tween: Tween
var active_bursts := 0
var active_numbers := 0
var hitstop_until := 0.0

# --autoplay (benchmark): godot --path . res://Scenes/Test/Player3DTest.tscn -- --autoplay
var autoplay := false
var auto_t := 0.0
var auto_dash := 0.0
var auto_attack := 0.0
var stats_t := 0.0
var frame_worst := 0.0


func _ready() -> void:
	_build_stage()
	model = MODEL.instantiate()
	add_child(model)
	anim = model.find_child("AnimationPlayer", true, false)
	skeleton = model.find_child("Skeleton3D", true, false)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		meshes.append(n)
	for n in ["idle", "run", "walk"]:
		if anim.has_animation(_a(n)):
			anim.get_animation(_a(n)).loop_mode = Animation.LOOP_LINEAR
	_toonify()
	_build_contact_shadow()
	_build_anim_tree()
	_build_ghost_pool()
	_build_charge_orb()
	_apply_modules()
	_place_player()
	_snap_camera(model.position)
	on_display_mode_changed(_is_2d())
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	_spawn_dummies()


# --- hooks: the 3D map scene (map_3d_test.gd) overrides these for terrain and relief
func _place_player() -> void:
	pass


func _spawn_dummies() -> void:
	for i in 6:
		var ang := TAU * i / 6.0
		_spawn_dummy(Vector3(cos(ang), 0, sin(ang)) * 6.0)


## Moves the player by velocity * delta. Flat arena: free movement clamped to the arena.
func _apply_motion(delta: float) -> void:
	model.position += velocity * delta
	model.position.x = clamp(model.position.x, -ARENA, ARENA)
	model.position.z = clamp(model.position.z, -ARENA, ARENA)


func _speed_mult() -> float:
	return 1.0


func _arena_limit() -> float:
	return ARENA


func _bullet_blocked(_from: Vector3, _to: Vector3) -> bool:
	return false


func _is_2d() -> bool:
	return display_2d != null and display_2d.is_2d_mode()


func _hud_parent() -> Node:
	return display_2d.hud_host if display_2d != null and display_2d.hud_host != null else self


func _capture_image() -> Image:
	if display_2d != null:
		return get_tree().root.get_texture().get_image()
	return get_viewport().get_texture().get_image()


func _shot_dir() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot-dir="):
			var d := arg.trim_prefix("--shot-dir=")
			DirAccess.make_dir_recursive_absolute(d)
			return d
	return OS.get_user_data_dir()


func on_display_mode_changed(is_2d: bool) -> void:
	for pair in _player_outline_pairs:
		(pair[0] as BaseMaterial3D).next_pass = null if is_2d else pair[1]
	if sun_light:
		if is_2d:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun_light.directional_shadow_max_distance = 75.0
		else:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 40.0
	if world_env:
		world_env.glow_intensity = 0.55 if is_2d else 0.8
		world_env.glow_bloom = 0.08 if is_2d else 0.15


func set_animation_fps(fps: int) -> void:
	anim_fps = maxi(fps, 0)
	_anim_accum = 0.0
	var mode := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if anim_fps > 0 \
			else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	if tree:
		tree.callback_mode_process = mode
	if anim:
		anim.callback_mode_process = mode


func _snap_anim_pose() -> void:
	if anim_fps <= 0:
		return
	if tree and tree.active:
		tree.advance(0.001)
	elif anim:
		anim.advance(0.001)


func _snap_camera(focus_pos: Vector3) -> void:
	cam_focus_cur = focus_pos
	cam_zoom_cur = 1.0
	if _is_2d():
		display_2d.apply_camera_2d(cam, cam_focus_cur, 1.0, 0.0)
	elif cam:
		if display_2d != null:
			display_2d.reset_sprite_for_3d()
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 50.0
		cam.position = focus_pos + cam_offset
		cam.look_at(focus_pos + Vector3(0, 0.8, 0))


# =====================================================================  stage
func _build_stage() -> void:
	_build_arena()
	_build_camera_and_hud()


func _build_lighting() -> DirectionalLight3D:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.05, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.56, 0.78)
	env.ambient_light_energy = 0.72
	env.glow_enabled = true
	env.glow_intensity = 0.55 if _is_2d() else 0.8
	env.glow_hdr_threshold = 1.3
	env.glow_bloom = 0.08 if _is_2d() else 0.15
	world_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if _is_2d() \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0 if _is_2d() else 30.0
	sun.rotation_degrees = Vector3(-60, -35, 0)
	sun_light = sun
	add_child(sun)
	return sun


## Flat training arena with a neon grid.
func _build_arena() -> void:
	_build_lighting()
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(ARENA * 2 + 4, ARENA * 2 + 4)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.2, 0.16, 0.28)
	gm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	ground.material_override = gm
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	# neon grid lines so speed is readable
	var lines := StandardMaterial3D.new()
	lines.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lines.albedo_color = Color(0.45, 0.1, 0.45)
	for i in range(-int(ARENA), int(ARENA) + 1, 2):
		for horizontal in [true, false]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(ARENA * 2, 0.01, 0.04) if horizontal else Vector3(0.04, 0.01, ARENA * 2)
			bar.mesh = bm
			bar.material_override = lines
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bar.position = Vector3(0, 0.005, i) if horizontal else Vector3(i, 0.005, 0)
			add_child(bar)


func _build_camera_and_hud() -> void:
	cam = Camera3D.new()
	cam.fov = 50
	add_child(cam)

	var layer := CanvasLayer.new()
	_hud_parent().add_child(layer)
	combo_label = Label.new()
	combo_label.position = Vector2(16, 110)
	combo_label.add_theme_font_size_override("font_size", 40)
	combo_label.add_theme_color_override("font_color", MAGENTA)
	combo_label.add_theme_color_override("font_outline_color", Color.BLACK)
	combo_label.add_theme_constant_override("outline_size", 10)
	if display_2d != null:
		display_2d.style_hud_label(combo_label)
	layer.add_child(combo_label)

	# cannon gauge (bottom centre): charge while holding, refill during the cooldown
	cannon_bar = ProgressBar.new()
	cannon_bar.show_percentage = false
	cannon_bar.max_value = 1.0
	cannon_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	cannon_bar.offset_left = -130
	cannon_bar.offset_right = 130
	cannon_bar.offset_top = -48
	cannon_bar.offset_bottom = -32
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.03, 0.08, 0.85)
	bg.set_border_width_all(2)
	bg.border_color = Color.BLACK
	bg.set_corner_radius_all(4)
	cannon_fill = StyleBoxFlat.new()
	cannon_fill.bg_color = MAGENTA
	cannon_fill.set_corner_radius_all(4)
	cannon_bar.add_theme_stylebox_override("background", bg)
	cannon_bar.add_theme_stylebox_override("fill", cannon_fill)
	layer.add_child(cannon_bar)
	cannon_label = Label.new()
	cannon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cannon_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	cannon_label.offset_left = -130
	cannon_label.offset_right = 130
	cannon_label.offset_top = -76
	cannon_label.offset_bottom = -50
	cannon_label.add_theme_color_override("font_outline_color", Color.BLACK)
	cannon_label.add_theme_constant_override("outline_size", 6)
	if display_2d != null:
		display_2d.style_hud_label(cannon_label)
	layer.add_child(cannon_label)


func _toonify() -> void:
	var use_2d := _is_2d()
	for mi in meshes:
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if not src is StandardMaterial3D:
				continue
			var mat := src.duplicate() as StandardMaterial3D
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.roughness = 0.08
			var outline := StandardMaterial3D.new()
			outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			outline.albedo_color = Color(0.02, 0.0, 0.04)
			outline.cull_mode = BaseMaterial3D.CULL_FRONT
			outline.grow = true
			outline.grow_amount = 0.012
			mat.next_pass = null if use_2d else outline
			_player_outline_pairs.append([mat, outline])
			mi.set_surface_override_material(i, mat)


func _build_contact_shadow() -> void:
	contact_shadow = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.05, 0.92)
	contact_shadow.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = CONTACT_SHADOW_SHADER
	contact_shadow.material_override = sm
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.rotation.x = -PI * 0.5
	contact_shadow.position.y = 0.055
	model.add_child(contact_shadow)


# =====================================================================  animation tree
# idle/run blend -> upper-body one-shot (sword/cannon, legs keep running) -> full-body one-shot (dash/hurt)
func _build_anim_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var idle := AnimationNodeAnimation.new()
	idle.animation = _a("idle")
	var run := AnimationNodeAnimation.new()
	run.animation = _a("run")
	var move := AnimationNodeBlend2.new()
	upper_anim = AnimationNodeAnimation.new()
	upper_anim.animation = &"shoot"
	var upper := AnimationNodeOneShot.new()
	upper.fadein_time = 0.04
	upper.fadeout_time = 0.15
	upper.filter_enabled = true
	full_anim = AnimationNodeAnimation.new()
	full_anim.animation = &"dash"
	var full := AnimationNodeOneShot.new()
	full.fadein_time = 0.03
	full.fadeout_time = 0.1
	var run_speed := AnimationNodeTimeScale.new()
	var upper_speed := AnimationNodeTimeScale.new()  # set to 0 to hold the aimed pose while charging

	bt.add_node("upper_speed", upper_speed, Vector2(400, 250))
	bt.add_node("idle", idle, Vector2(0, 0))
	bt.add_node("run", run, Vector2(0, 150))
	bt.add_node("run_speed", run_speed, Vector2(150, 150))
	bt.add_node("move", move, Vector2(300, 50))
	bt.add_node("upper_anim", upper_anim, Vector2(300, 250))
	bt.add_node("upper", upper, Vector2(500, 50))
	bt.add_node("full_anim", full_anim, Vector2(500, 250))
	bt.add_node("full", full, Vector2(700, 50))
	bt.connect_node("run_speed", 0, "run")
	bt.connect_node("move", 0, "idle")
	bt.connect_node("move", 1, "run_speed")
	bt.connect_node("upper", 0, "move")
	bt.connect_node("upper_speed", 0, "upper_anim")
	bt.connect_node("upper", 1, "upper_speed")
	bt.connect_node("full", 0, "upper")
	bt.connect_node("full", 1, "full_anim")
	bt.connect_node("output", 0, "full")

	# upper-body filter, using the track paths of the imported animations
	var ref := anim.get_animation(_a("idle"))
	for t in ref.get_track_count():
		var path := ref.track_get_path(t)
		if path.get_subname_count() > 0 and String(path.get_subname(0)) in UPPER_BONES:
			upper.set_filter_path(path, true)

	tree = AnimationTree.new()
	anim.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(anim)
	tree.tree_root = bt
	tree.active = true


func _a(base: String) -> StringName:
	for c in [base, base + "-loop", base + "_loop"]:
		if anim.has_animation(c):
			return StringName(c)
	return StringName(base)


func _fire_upper(anim_name: StringName) -> void:
	upper_anim.animation = anim_name
	tree.set("parameters/upper_speed/scale", 1.0)
	tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_snap_anim_pose()


func _fire_full(anim_name: StringName) -> void:
	full_anim.animation = anim_name
	tree.set("parameters/full/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_snap_anim_pose()


# =====================================================================  input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_try_attack()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SHIFT:
				_try_dash()
			KEY_H:
				if not dead:
					_fire_full(&"hurt")
					shake = 0.5
			KEY_X:
				_die()
			KEY_R:
				dead = false
				anim.stop()
				tree.active = true
			KEY_1:
				left_cannon = not left_cannon
				_apply_modules()
			KEY_2:
				right_sword = not right_sword
				_apply_modules()


func _try_attack() -> void:
	if dead or not right_sword or dash_timer > 0.0 or charging:
		return  # sword and cannon are exclusive: no swing while the cannon charges
	if attack_timer > 0.0 or shot_lock > 0.0:
		queued_attack = true  # buffered: chains as soon as the current swing ends
		return
	combo_step = (combo_step + 1) % COMBO.size() if combo_reset > 0.0 else 0
	attack_timer = COMBO_LENGTH[combo_step]
	combo_reset = COMBO_LENGTH[combo_step] + COMBO_WINDOW
	_face_mouse()
	_fire_upper(COMBO[combo_step])
	velocity += _forward() * (4.0 if combo_step < 2 else 7.0)  # small lunge
	var step := combo_step
	get_tree().create_timer(COMBO_HIT_TIME[step]).timeout.connect(func(): _sword_hit(step))


func _try_dash() -> void:
	if dead or dash_cd > 0.0:
		return
	_cancel_charge()  # dashing drops the charge, without starting the cooldown
	var input := _move_input()
	dash_dir = Vector3(input.x, 0, input.y).normalized() if input.length() > 0.1 else _forward()
	facing = atan2(dash_dir.x, dash_dir.z)
	model.rotation.y = facing
	dash_timer = DASH_TIME
	dash_cd = DASH_COOLDOWN
	attack_timer = 0.0
	queued_attack = false
	_fire_full(&"dash")
	_burst(model.position + Vector3(0, 0.2, 0), Color(0.9, 0.85, 1.0), 14, 3.0)


func _die() -> void:
	if dead:
		return
	_cancel_charge()
	dead = true
	tree.active = false
	anim.play(_a("death"), 0.1)
	_snap_anim_pose()
	shake = 0.8


# =====================================================================  loop
func _move_input() -> Vector2:
	if autoplay:
		return Vector2(cos(auto_t * 0.9), sin(auto_t * 0.9))
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


func _shoot_held() -> bool:
	if autoplay:  # 6 s cycle: hold (charge) 0-2 s, sword 2-4 s, spam clicks 4-6 s
		var t := fmod(auto_t, 6.0)
		return t < 2.0 or (t >= 4.0 and fmod(t, 0.1) < 0.05)
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


func _process(delta: float) -> void:
	Engine.time_scale = 0.05 if Time.get_ticks_msec() / 1000.0 < hitstop_until else 1.0
	_tick(delta)
	frame_worst = maxf(frame_worst, delta)
	if not autoplay:
		return
	auto_t += delta
	auto_dash -= delta
	auto_attack -= delta
	if auto_dash <= 0.0 and not charging:
		auto_dash = 0.5
		_try_dash()
	if auto_attack <= 0.0 and fmod(auto_t, 6.0) >= 2.0 and fmod(auto_t, 6.0) < 4.0:
		auto_attack = 0.15
		_try_attack()
	stats_t += delta
	if stats_t >= 5.0:
		stats_t = 0.0
		print("[bench] t=%.0fs fps=%d worst_frame=%.1fms nodes=%d objects=%d mem=%.1fMB vram=%.1fMB" % [
			auto_t, Engine.get_frames_per_second(), frame_worst * 1000.0,
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
		frame_worst = 0.0
	if "--shot" in OS.get_cmdline_user_args() and dash_timer > 0.0 and dash_timer < 0.05 and auto_t > 6.0 and not has_meta("shot"):
		set_meta("shot", true)
		await RenderingServer.frame_post_draw
		_capture_image().save_png(_shot_dir() + "/dash_shot.png")
	if "--spamshot" in OS.get_cmdline_user_args() and auto_t > 11.0 and not has_meta("shot"):
		set_meta("shot", true)
		await RenderingServer.frame_post_draw
		_capture_image().save_png(_shot_dir() + "/spam_shot.png")
	if "--chargeshot" in OS.get_cmdline_user_args() and charging and charge >= 1.0 and auto_t > 5.0 and not has_meta("shot"):
		set_meta("shot", true)
		await RenderingServer.frame_post_draw
		_capture_image().save_png(_shot_dir() + "/charge_shot.png")
	if auto_t > 75.0 or (has_meta("shot") and auto_t > 9.0):
		get_tree().quit()


## Gameplay runs every rendered frame (not at the fixed 60 Hz physics rate):
## there are no physics bodies here, and moving at 60 Hz on a 120+ Hz screen stutters.
func _tick(delta: float) -> void:
	_update_timers(delta)
	if not dead:
		_update_movement(delta)
		_update_shooting(delta)
		if queued_attack and attack_timer <= 0.0:
			queued_attack = false
			_try_attack()
	_step_animations(delta)
	_update_bullets(delta)
	_update_dummies(delta)
	_update_camera(delta)
	_update_hud()


func _step_animations(delta: float) -> void:
	if anim_fps <= 0:
		return
	_anim_accum += delta
	var step_dt := 1.0 / float(anim_fps)
	if _anim_accum >= step_dt:
		var adv := floorf(_anim_accum / step_dt) * step_dt
		_anim_accum -= adv
		if tree and tree.active:
			tree.advance(adv)
		elif anim:
			anim.advance(adv)


func _update_timers(delta: float) -> void:
	dash_cd = maxf(dash_cd - delta, 0.0)
	cannon_cd = maxf(cannon_cd - delta, 0.0)
	tap_cd = maxf(tap_cd - delta, 0.0)
	shot_lock = maxf(shot_lock - delta, 0.0)
	attack_timer = maxf(attack_timer - delta, 0.0)
	combo_reset = maxf(combo_reset - delta, 0.0)
	aim_lock = maxf(aim_lock - delta, 0.0)
	shake = maxf(shake - delta * 2.5, 0.0)
	combo_count_timer -= delta
	if combo_count_timer <= 0.0:
		combo_count = 0
		combo_label.text = ""


func _update_movement(delta: float) -> void:
	if dash_timer > 0.0:
		dash_timer -= delta
		velocity = dash_dir * DASH_SPEED
		ghost_timer -= delta
		if ghost_timer <= 0.0:
			ghost_timer = 0.03
			_spawn_ghost()
		if dash_timer <= 0.0:
			velocity = dash_dir * MOVE_SPEED
	else:
		var input := _move_input()
		var target := Vector3(input.x, 0, input.y) * MOVE_SPEED
		if attack_timer > 0.0:
			target *= 0.35  # slow down while swinging, keeps the hit readable
		elif charging:
			target *= lerpf(0.75, 0.45, charge)  # heavier as the shot grows
		target *= _speed_mult()
		velocity = velocity.move_toward(target, ACCEL * delta)
		if aim_lock > 0.0:
			pass  # keep the attack direction for a moment (re-aiming here would refresh the lock forever)
		elif target.length() > 0.1:
			facing = atan2(target.x, target.z)
		model.rotation.y = lerp_angle(model.rotation.y, facing, 1.0 - exp(-20.0 * delta))

	_apply_motion(delta)

	var speed := Vector2(velocity.x, velocity.z).length()
	tree.set("parameters/move/blend_amount", clamp(speed / MOVE_SPEED, 0.0, 1.0))
	tree.set("parameters/run_speed/scale", clamp(speed / MOVE_SPEED, 0.6, 1.3) * 1.25)


## A short right click fires a small shot when released (spam = machine gun).
## Keep it held and an orb starts charging at the muzzle (no small shot); release fires the big shot,
## which then puts the cannon on a 2 s cooldown. Nothing fires during a sword swing.
func _update_shooting(delta: float) -> void:
	var held := _shoot_held()
	var pressed := held and not shoot_was_held
	# a short click (released before the charge starts) fires a small shot on release
	var clicked := not held and shoot_was_held and not charging \
			and hold_time >= 0.0 and hold_time < HOLD_TO_CHARGE
	shoot_was_held = held
	if pressed:
		hold_time = 0.0
	elif held and hold_time >= 0.0:
		hold_time += delta
	else:
		hold_time = -1.0
	if charging:
		if not left_cannon or dash_timer > 0.0:
			_cancel_charge()
			return
		var was_full := charge >= 1.0
		charge = minf(charge + delta / CHARGE_TIME, 1.0)
		aim_lock = 0.3
		_face_mouse()
		_update_charge_fx(was_full)
		if not held:
			_release_shot()
		return
	var can_use := left_cannon and dash_timer <= 0.0 and cannon_cd <= 0.0 \
			and attack_timer <= 0.0 and not queued_attack
	if not can_use:
		tap_queued = false
		return
	if clicked:
		tap_queued = true  # a click slightly faster than TAP_RATE still fires right after
	if tap_queued and tap_cd <= 0.0:
		tap_queued = false
		_tap_shot()
	elif held and hold_time >= HOLD_TO_CHARGE and shot_lock <= 0.0:
		_start_charge()


func _tap_shot() -> void:
	tap_cd = TAP_RATE
	shot_lock = TAP_LOCK
	tap_count += 1
	aim_lock = 0.3
	_face_mouse()
	model.rotation.y = facing
	_fire_upper(&"shoot")
	_spawn_bullet(0.0, deg_to_rad(randf_range(-4.0, 4.0)))
	velocity -= _forward() * 1.0
	shake = maxf(shake, 0.1)


func _start_charge() -> void:
	charging = true
	charge = 0.0
	_face_mouse()
	_fire_upper(&"shoot")  # the shoot animation starts already aimed...
	tree.set("parameters/upper_speed/scale", 0.0)  # ...so freeze it there until release
	charge_orb.visible = true
	_update_charge_fx(false)


func _release_shot() -> void:
	var c := charge
	charging = false
	charge = 0.0
	charge_orb.visible = false
	cannon_cd = CANNON_COOLDOWN
	shot_lock = SHOT_LOCK
	model.rotation.y = facing
	tree.set("parameters/upper_speed/scale", 1.0)  # play the recoil
	_snap_anim_pose()
	_spawn_bullet(c)
	if autoplay:
		print("[shot] t=%.2fs charge=%.2f attack_timer=%.2f small_shots_so_far=%d" % [auto_t, c, attack_timer, tap_count])
	velocity -= _forward() * lerpf(1.5, 10.0, c)  # recoil
	shake = maxf(shake, lerpf(0.15, 0.65, c))
	if c >= 1.0:
		_hit_stop(0.04)
		_burst(_muzzle(), MAGENTA, 20, 7.0)


func _cancel_charge() -> void:
	if not charging:
		return
	charging = false
	charge = 0.0
	charge_orb.visible = false
	if flash_light:
		flash_light.light_energy = 0.0
	tree.set("parameters/upper_speed/scale", 1.0)
	tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func _update_charge_fx(was_full: bool) -> void:
	var pos := _muzzle()
	var t := Time.get_ticks_msec() / 1000.0
	var s := lerpf(0.5, 2.8, charge)
	if charge >= 1.0:
		s *= 1.0 + 0.12 * sin(t * 30.0)
		charge_orb_mat.emission_energy_multiplier = 9.0
		charge_orb_mat.albedo_color = Color(1, 0.85, 1)
		if not was_full:  # "ding": fully charged
			_burst(pos, Color(1, 0.8, 1), 16, 4.0)
			shake = maxf(shake, 0.25)
	else:
		s *= 1.0 + 0.06 * sin(t * 18.0)
		charge_orb_mat.emission_energy_multiplier = lerpf(2.0, 5.0, charge)
		charge_orb_mat.albedo_color = Color(1.0, 0.6, 1.0)
	charge_orb.global_position = pos
	charge_orb.scale = Vector3.ONE * s
	_light_at(pos, lerpf(0.5, 2.2, charge))


func _update_hud() -> void:
	if charging:
		cannon_bar.value = charge
		cannon_fill.bg_color = Color.WHITE if charge >= 1.0 else MAGENTA
		cannon_label.text = "CANON  MAX !" if charge >= 1.0 else "CANON  charge..."
	elif cannon_cd > 0.0:
		cannon_bar.value = 1.0 - cannon_cd / CANNON_COOLDOWN
		cannon_fill.bg_color = Color(0.4, 0.35, 0.45)
		cannon_label.text = "CANON  %.1f s" % cannon_cd
	else:
		cannon_bar.value = 1.0
		cannon_fill.bg_color = Color(0.35, 0.85, 0.95)
		cannon_label.text = "CANON  prêt"
	cannon_bar.visible = left_cannon
	cannon_label.visible = left_cannon


func _update_camera(delta: float) -> void:
	# Slight lead in the movement direction only: following the mouse made the camera
	# drift with every cursor move, which is nauseating.
	var lead := Vector3(velocity.x, 0, velocity.z).limit_length(MOVE_SPEED) * 0.08
	var want_focus := model.position + lead
	cam_focus_cur = cam_focus_cur.lerp(want_focus, 1.0 - exp(-8.0 * delta))
	cam_zoom_cur = lerpf(cam_zoom_cur, 1.0, 1.0 - exp(-6.0 * delta))
	if _is_2d():
		display_2d.apply_camera_2d(cam, cam_focus_cur, cam_zoom_cur, shake)
		return
	if display_2d != null:
		display_2d.reset_sprite_for_3d()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 50.0
	cam.position = cam_focus_cur + cam_offset
	cam.look_at(cam_focus_cur + Vector3(0, 0.8, 0))
	if shake > 0.0:
		var s := shake * shake * 0.35
		cam.position += Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))


# =====================================================================  helpers
func _forward() -> Vector3:
	return Vector3(sin(model.rotation.y), 0, cos(model.rotation.y))


func _mouse_ground() -> Vector3:
	var mp: Vector2 = display_2d.get_subviewport_mouse_pos() if display_2d != null else get_viewport().get_mouse_position()
	var from := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if abs(dir.y) < 0.001:
		return model.position
	var hit = Plane(Vector3.UP, model.position.y).intersects_ray(from, dir)
	return hit if hit != null else model.position


func _face_mouse() -> void:
	var to := _mouse_ground() - model.position
	to.y = 0
	if to.length() > 0.2:
		facing = atan2(to.x, to.z)
		# Hades-style: snap to the cursor at once when attacking/shooting (no turn
		# interpolation), so the swing, the lunge and the shot all go where you aim.
		model.rotation.y = facing
		aim_lock = maxf(aim_lock, 0.25)


func _apply_modules() -> void:
	for pair in [["LeftArm_Cannon", left_cannon], ["LeftArm_Default", not left_cannon],
			["RightArm_Sword", right_sword], ["RightArm_Default", not right_sword]]:
		var n := model.find_child(pair[0], true, false) as Node3D
		if n:
			n.visible = pair[1]


## Freeze-frame on impact. Driven by a real-time deadline checked every frame, so
## overlapping hits can never leave the game stuck in slow motion.
func _hit_stop(duration: float) -> void:
	hitstop_until = maxf(hitstop_until, Time.get_ticks_msec() / 1000.0 + duration)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _add_combo() -> void:
	combo_count += 1
	combo_count_timer = 1.2
	if combo_count >= 2:
		combo_label.text = "%d HITS!" % combo_count
		combo_label.scale = Vector2.ONE * 1.4
		create_tween().tween_property(combo_label, "scale", Vector2.ONE, 0.15)


# =====================================================================  sword
func _sword_hit(step: int) -> void:
	if dead:
		return
	_spawn_slash(step)
	var fwd := _forward()
	var reach := 2.2 if step < 2 else 2.8
	var any := false
	for d in dummies:
		if not d.alive:
			continue
		var to: Vector3 = d.node.position - model.position
		if absf(to.y) > 1.5:
			continue  # on another level (plateau, ravine...)
		to.y = 0
		var r: float = d.get("r", 0.0)  # big enemies are easier to reach
		if to.length() < reach + r and (to.length() < 0.6 + r or fwd.dot(to.normalized()) > 0.2):
			_damage(d, COMBO_DAMAGE[step], to.normalized() * COMBO_KNOCK[step])
			any = true
	if any:
		shake = maxf(shake, 0.35 if step < 2 else 0.7)
		_hit_stop(0.05 if step < 2 else 0.1)
	if step == 2:
		_burst(model.position + fwd * 1.6 + Vector3(0, 0.1, 0), MAGENTA, 24, 6.0)


func _spawn_slash(step: int) -> void:
	var slash := SLASH_3D.new()
	slash.strong = step == 2
	slash.follow = model  # stays on the player through the lunge
	if step < 2:
		# Horizontal swings, alternating direction like the arm animation.
		slash.radius = 1.7
		slash.thickness = 0.42
		slash.half_arc = deg_to_rad(80.0)
		slash.sweep = 0.11
		slash.fade = 0.14
		slash.sweep_dir = 1.0 if step == 0 else -1.0
		slash.follow_height = 0.75
	else:
		# Overhead chop: vertical arc in the attack plane, from above the head
		# (slightly behind) down to the ground in front of the player.
		slash.radius = 1.8
		slash.thickness = 0.6
		slash.half_arc = deg_to_rad(70.0)
		slash.arc_center = deg_to_rad(30.0)  # spans +100 deg (overhead) to -40 deg (ground)
		slash.sweep = 0.13
		slash.fade = 0.22
		slash.sweep_dir = -1.0  # top -> bottom
		slash.follow_height = 1.1
	add_child(slash)
	slash._follow_target()
	match step:
		0: slash.rotation.z = deg_to_rad(-25)
		1: slash.rotation.z = deg_to_rad(25)
		# Stand the arc up in the forward/up plane, leaned a bit sideways so the
		# top-down camera still sees its face instead of a thin line.
		2: slash.rotation.z = deg_to_rad(72)


# =====================================================================  cannon
func _muzzle() -> Vector3:
	# cannon sits on the left arm (+X when the model faces +Z)
	return model.global_transform * Vector3(0.4, 1.0, 0.95)


func _get_bullet_mesh() -> SphereMesh:
	if bullet_mesh == null:
		bullet_mesh = SphereMesh.new()
		bullet_mesh.radius = 0.12
		bullet_mesh.height = 0.24
		bullet_mesh.radial_segments = 12
		bullet_mesh.rings = 6
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.6, 1.0)
		mat.emission_enabled = true
		mat.emission = MAGENTA
		mat.emission_energy_multiplier = 4.0
		bullet_mesh.material = mat
	return bullet_mesh


func _build_charge_orb() -> void:
	charge_orb = MeshInstance3D.new()
	charge_orb.mesh = _get_bullet_mesh()
	charge_orb_mat = (_get_bullet_mesh().material as StandardMaterial3D).duplicate()
	charge_orb.material_override = charge_orb_mat
	charge_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	charge_orb.visible = false
	add_child(charge_orb)


## c = charge from 0 (quick tap) to 1 (full): bigger, slower, much stronger.
## A full charge pierces through every dummy on its path.
func _spawn_bullet(c: float, spread := 0.0) -> void:
	if bullets.size() >= MAX_BULLETS:
		bullets[0].node.queue_free()
		bullets.remove_at(0)
	var start := _muzzle()
	start.y = model.position.y + 1.0
	var dir := _forward().rotated(Vector3.UP, spread)
	var s := lerpf(1.0, 3.5, c)
	var mi := MeshInstance3D.new()
	mi.mesh = _get_bullet_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(0.8, 0.8, lerpf(2.2, 1.4, c)) * s
	add_child(mi)
	mi.position = start
	mi.look_at(start + dir)
	bullets.append({"node": mi, "dir": dir, "life": 1.4, "speed": lerpf(28.0, 20.0, c),
		"dmg": int(round(lerpf(6.0, 45.0, c))), "knock": lerpf(2.5, 14.0, c),
		"radius": 0.65 + 0.1 * s, "pierce": c >= 1.0, "hits": []})
	_flash(start, lerpf(6.0, 14.0, c))


func _update_bullets(delta: float) -> void:
	var i := bullets.size() - 1
	while i >= 0:
		var b: Dictionary = bullets[i]
		var prev: Vector3 = b.node.position
		b.node.position += b.dir * b.speed * delta
		b.life -= delta
		var done := false
		if _bullet_blocked(prev, b.node.position):
			_burst(prev, MAGENTA, 6, 3.0)
			b.life = 0.0
		for d in dummies:
			if not d.alive or b.hits.has(d.node):
				continue
			if b.node.position.distance_to(d.node.position + Vector3(0, 1.0, 0)) < b.radius + d.get("r", 0.0):
				b.hits.append(d.node)
				_damage(d, b.dmg, b.dir * b.knock)
				var big: bool = b.dmg >= 20
				_burst(b.node.position, MAGENTA, 20 if big else 8, 6.0 if big else 4.0)
				if big:
					shake = maxf(shake, 0.5)
					_hit_stop(0.06)
				if not b.pierce:
					done = true
					break
		if done or b.life <= 0.0:
			b.node.queue_free()
			bullets.remove_at(i)
		i -= 1


## One reusable light for every muzzle flash / charge glow instead of a new light per shot.
func _light_at(pos: Vector3, energy: float) -> void:
	if flash_light == null:
		flash_light = OmniLight3D.new()
		flash_light.light_color = MAGENTA
		flash_light.omni_range = 3.0
		add_child(flash_light)
	if flash_tween:
		flash_tween.kill()
		flash_tween = null
	flash_light.position = pos
	flash_light.light_energy = energy


func _flash(pos: Vector3, energy: float) -> void:
	_light_at(pos, energy)
	flash_tween = create_tween()
	flash_tween.tween_property(flash_light, "light_energy", 0.0, 0.1)


# =====================================================================  dash ghosts
## Afterimages come from a small pool of extra copies of the model. Spawning one only
## copies 17 bone poses, instead of rebuilding the whole skinned mesh on the CPU.
func _build_ghost_pool() -> void:
	for i in GHOST_POOL:
		var g := MODEL.instantiate() as Node3D
		add_child(g)
		g.visible = false
		var ap := g.find_child("AnimationPlayer", true, false)
		if ap:
			ap.queue_free()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(0.9, 0.2, 0.9, 0.0)
		for n in g.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghosts.append({"node": g, "skel": g.find_child("Skeleton3D", true, false), "mat": mat, "tween": null})
		# draw once (invisible) at startup so the ghost shader is compiled before the first dash
		g.visible = true
		get_tree().create_timer(0.3).timeout.connect(g.hide)


func _spawn_ghost() -> void:
	if ghosts.is_empty() or skeleton == null:
		return
	var gh: Dictionary = ghosts[ghost_next]
	ghost_next = (ghost_next + 1) % ghosts.size()
	var g: Node3D = gh.node
	var gs: Skeleton3D = gh.skel
	g.global_transform = model.global_transform
	for b in skeleton.get_bone_count():
		gs.set_bone_pose_position(b, skeleton.get_bone_pose_position(b))
		gs.set_bone_pose_rotation(b, skeleton.get_bone_pose_rotation(b))
	for mod_name in ["LeftArm_Cannon", "LeftArm_Default", "RightArm_Sword", "RightArm_Default"]:
		var src := model.find_child(mod_name, true, false) as Node3D
		var dst := g.find_child(mod_name, true, false) as Node3D
		if src and dst:
			dst.visible = src.visible
	g.visible = true
	if gh.tween:
		gh.tween.kill()
	gh.mat.albedo_color.a = 0.45
	var tw := create_tween()
	tw.tween_property(gh.mat, "albedo_color:a", 0.0, 0.25)
	tw.tween_callback(g.hide)
	gh.tween = tw


# =====================================================================  particles
func _burst(pos: Vector3, color: Color, amount: int, speed: float) -> void:
	if active_bursts >= MAX_BURSTS:
		return
	if not burst_meshes.has(color):
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * 0.08
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 3.0
		bm.material = mat
		burst_meshes[color] = bm
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.mesh = burst_meshes[color]
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = pos
	p.emitting = true
	active_bursts += 1
	p.finished.connect(func():
		active_bursts -= 1
		p.queue_free())


# =====================================================================  training dummies
func _spawn_dummy(pos: Vector3) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.75, 0.85)
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.1, 0.16)
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.45
	cyl.height = 0.2
	cyl.radial_segments = 16
	base.mesh = cyl
	base.material_override = dark
	base.position.y = 0.1
	root.add_child(base)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.3
	cap.radial_segments = 16
	cap.rings = 4
	body.mesh = cap
	body.material_override = mat
	body.position.y = 0.85
	root.add_child(body)
	var eye := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.4, 0.1, 0.1)
	eye.mesh = bx
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(1, 0.9, 0.3)
	eye.material_override = em
	eye.position = Vector3(0, 1.2, 0.32)
	root.add_child(eye)
	dummies.append({"node": root, "body": body, "mat": mat, "hp": 60, "alive": true,
		"vel": Vector3.ZERO, "tilt": Vector3.ZERO, "home": pos})


func _damage(d: Dictionary, amount: int, knock: Vector3) -> void:
	d.hp -= amount
	d.vel += knock
	d.tilt += Vector3(knock.z, 0, -knock.x) * 0.06
	d.mat.emission_enabled = true
	d.mat.emission = Color.WHITE
	d.mat.emission_energy_multiplier = 3.0
	create_tween().tween_property(d.mat, "emission_energy_multiplier", 0.0, 0.12)
	_burst(d.node.position + Vector3(0, 1.0, 0), Color(1, 0.9, 0.5), 6, 3.5)
	_damage_number(d.node.position + Vector3(0, 1.9, 0), amount)
	_add_combo()
	if d.hp <= 0:
		d.alive = false
		_burst(d.node.position + Vector3(0, 0.8, 0), Color(0.35, 0.75, 0.85), 30, 7.0)
		shake = maxf(shake, 0.6)
		var tw := create_tween()
		tw.tween_property(d.node, "scale", Vector3(1.4, 0.2, 1.4), 0.08)
		tw.tween_property(d.node, "scale", Vector3.ZERO, 0.1)
		tw.tween_interval(1.5)
		tw.tween_callback(func():
			d.hp = 60
			d.alive = true
			d.vel = Vector3.ZERO
			d.node.position = d.home)
		tw.tween_property(d.node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _damage_number(pos: Vector3, amount: int) -> void:
	if active_numbers >= MAX_NUMBERS:
		return
	active_numbers += 1
	if _is_2d():
		display_2d.spawn_damage_number(pos, amount)
		return
	var l := Label3D.new()
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.text = str(amount)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 72
	l.outline_size = 16
	l.modulate = Color(1, 0.95, 0.4) if amount >= 20 else Color.WHITE
	add_child(l)
	l.position = pos + Vector3(randf_range(-0.3, 0.3), 0, 0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", pos.y + 1.0, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.2)
	tw.chain().tween_callback(func():
		active_numbers -= 1
		l.queue_free())


func _update_dummies(delta: float) -> void:
	for d in dummies:
		if not d.alive or d.has("enemy"):  # real enemies move by themselves
			continue
		d.node.position += d.vel * delta
		d.vel = d.vel.move_toward(Vector3.ZERO, 30.0 * delta)
		var lim := _arena_limit()
		d.node.position.x = clamp(d.node.position.x, -lim, lim)
		d.node.position.z = clamp(d.node.position.z, -lim, lim)
		# springy wobble back to upright
		d.tilt = d.tilt.lerp(Vector3.ZERO, 1.0 - exp(-6.0 * delta))
		d.node.rotation = Vector3(d.tilt.x, 0, d.tilt.z)
