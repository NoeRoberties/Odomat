extends "res://Scripts/Test/player_3d_test.gd"
## 3D desert map built from the 2D assets in Assets/Map, with the 3D player on it.
## Open Scenes/Test/Map3DTest.tscn and press F6.
## Same controls as the player test, plus E to open the chest on top of the mesa.
##
## The map comes from art-sources/map-3d/build_map_3d.py (Blender). Naming rules:
## "NC_*" meshes get no collision; Terrain / LabWall / Bridge / Boardwalk get a trimesh
## collision, other props a convex one. Empties: Spawn, Dummy_*, Light_*.

const MAP := preload("res://Assets/Map/3D/desert_map.glb")
const WATER_Y := -0.75
const GRAVITY := 30.0
const BOUND := 39.0

const TERRAIN_SHADER := preload("res://Assets/Map/3D/terrain_toon.gdshader")
const FADE_SHADER := preload("res://Assets/Map/3D/interior_fade.gdshader")
const LAB_INNER_R := 7.0   # inside the lab walls (matches build_map_3d.py LAB_R)
const LAB_VIEW_R := 7.85   # what stays visible when inside: floor + walls (outer wall radius 7.9)
const LAB_FLOOR_Y := 1.6
const TEX_DIR := "res://Assets/Map/3D/textures/"
## Other tiled materials: the 2D iso tiles, mapped in world space (2 m per tile).
const TILED_TINT := {"Wood": Color(1, 1, 1), "Water": Color(1, 1, 1, 0.8)}
const TRIMESH := ["Terrain", "LabWall", "Bridge", "Boardwalk"]
const ENEMY_SCRIPTS := {
	"scorpion": preload("res://Scripts/Test/scorpion_3d.gd"),
	"beetle": preload("res://Scripts/Test/beetle_3d.gd"),
	"worm": preload("res://Scripts/Test/worm_3d.gd"),
	"boss": preload("res://Scripts/Test/boss_3d.gd"),
}
const ENEMY_SPOTS := [  # Godot x, z (dropped onto the ground from above)
	["scorpion", Vector2(13, 13)], ["scorpion", Vector2(24, 22)], ["scorpion", Vector2(8, 30)],
	["beetle", Vector2(-10, 2)], ["beetle", Vector2(10, -6)], ["beetle", Vector2(-3, -14)], ["beetle", Vector2(-14, -30)],
	["worm", Vector2(2, 22)], ["worm", Vector2(30, 4)],
	["boss", Vector2(20, -29)],  # the ruins: the mesa cliffs and the border act as arena walls
]
const PLAYER_HUD := preload("res://Scenes/HUD/PlayerTemperature.tscn")
const PLAYER_MAX_HP := 100        # same numbers as Scripts/Player/player.gd
const HIT_INVULNERABILITY := 0.25
const REGEN_DELAY := 7.0
const REGEN_RATE := 5.0
const REGEN_CAP_RATIO := 0.6
const PLAYER_RESPAWN := 2.5

var map: Node3D
var body: CharacterBody3D
var fall_speed := 0.0
var water_mat: BaseMaterial3D
var furnace_light: OmniLight3D
var chest_lid: Node3D
var chest_open := false
var chest_hint: Label3D
var chest_pivot: Node3D       # chest base + lid, kept out of the tree until the boss dies
var chest_rest := Vector3.ZERO
var chest_revealed := false
var cutscene := false         # player frozen + invulnerable, camera driven by the cutscene
var cam_focus_on := false
var cam_focus := Vector3.ZERO  # what the camera looks at while cam_focus_on
var cam_focus_zoom := 1.0
var boss: Node3D               # spawned dormant (hidden, frozen) until every mob is dead
var boss_awake := false
var broken_pillars: Array[Node3D] = []
var pillar_burst_t := {}
var intro_done := false        # the "monsters invaded" cutscene, shown once when leaving the lab
var intro_was_inside := false
var mobs_label: Label
var letterbox: Array[ColorRect] = []
var splash_t := 0.0
var lab_center := Vector3.ZERO
var fade_quad: MeshInstance3D
var fade_mat: ShaderMaterial
var fade := 0.0
var lab_shell: Node3D
var lab_shell_mats: Array[StandardMaterial3D] = []
var lab_shell_outlines: Array[Material] = []
var _map_outline_pairs: Array[Array] = []
var lab_shell_alpha := 1.0
var _lab_shell_applied := -1.0
var enemies := {}  # kind -> Array of enemy nodes
var player_hp := PLAYER_MAX_HP
var invuln := 0.0
var respawn_t := 0.0
var since_damage := 0.0
var regen_progress := 0.0
var player_hud: CanvasLayer
var hurt_vignette: ColorRect
var boss_panel: Control
var boss_bar: ProgressBar
var boss_label: Label
var etest_t := 0.0
var etest_step := -1

# --tour: visits a few places and saves screenshots (user://tour_*.png), then quits
var tour := false
var tour_i := 0
var tour_t := 0.0
var overview := false
const TOUR := [  # Godot coordinates (Blender x, z, -y)
	Vector3(0, 0.3, 6.5),        # plaza / spawn
	Vector3(-20.5, 1.7, -21.5),  # old man's lab
	Vector3(-17.5, -0.4, 16.0),  # swamp boardwalk
	Vector3(27.2, 4.2, -15.8),   # top of the mesa, next to the chest
	Vector3(5.0, 0.5, -24.0),    # ravine bridge
	Vector3(23.0, 1.0, 20.0),    # dunes
]


# =====================================================================  build
func _build_arena() -> void:
	var sun := _build_lighting()
	sun.directional_shadow_max_distance = 75.0 if _is_2d() else 40.0
	map = MAP.instantiate()
	add_child(map)
	_setup_materials()
	_setup_collisions()
	_setup_lights()
	_build_bounds()


func _setup_materials() -> void:
	var cache := {}
	for n in map.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src == null:
				continue
			var key := src.resource_name
			if not cache.has(key):
				cache[key] = _convert_material(src, key)
			mi.set_surface_override_material(i, cache[key])
		if String(mi.name).begins_with("NC_Water") or String(mi.name).begins_with("NC_Rug"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _convert_material(src: BaseMaterial3D, key: String) -> Material:
	if key == "Terrain":
		var sm := ShaderMaterial.new()
		sm.shader = TERRAIN_SHADER
		sm.set_shader_parameter("ground_tex", load(TEX_DIR + "ground.png"))
		sm.set_shader_parameter("pave_tex", load(TEX_DIR + "pavement.png"))
		sm.set_shader_parameter("worn_tex", load(TEX_DIR + "pavement_worn.png"))
		return sm
	var mat := src.duplicate() as BaseMaterial3D
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.roughness = 0.08
	mat.metallic = 0.0
	if TILED_TINT.has(key) and mat.albedo_texture:
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.5
		mat.albedo_color = TILED_TINT[key]
		if key == "Water":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.emission_enabled = true
			mat.emission = Color(0.05, 0.14, 0.15)
			water_mat = mat
		return mat
	if key == "Rug":
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		return mat
	if mat.emission_enabled or key in ["LabFloor", "Void"]:
		return mat
	var outline := StandardMaterial3D.new()
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = Color(0.02, 0.0, 0.04)
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.grow = true
	outline.grow_amount = 0.02
	mat.next_pass = null if _is_2d() else outline
	_map_outline_pairs.append([mat, outline])
	return mat


func _setup_collisions() -> void:
	for n in map.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if nm.begins_with("NC_"):
			continue
		var trimesh := false
		for prefix in TRIMESH:
			if nm.begins_with(prefix):
				trimesh = true
		if trimesh:
			mi.create_trimesh_collision()
		else:
			mi.create_convex_collision(true, true)


func _setup_lights() -> void:
	for spec in [["Light_Furnace", Color(1.0, 0.55, 0.2), 6.0, 3.0],
			["Light_Lamp", Color(1.0, 0.9, 0.6), 4.0, 1.5],
			["Light_Lab", Color(1.0, 0.85, 0.7), 10.0, 0.5]]:
		var mk := map.find_child(spec[0], true, false) as Node3D
		if mk == null:
			continue
		var l := OmniLight3D.new()
		l.light_color = spec[1]
		l.omni_range = spec[2]
		l.light_energy = spec[3]
		add_child(l)
		l.global_position = mk.global_position
		if spec[0] == "Light_Furnace":
			furnace_light = l


## Invisible walls around the playable area.
func _build_bounds() -> void:
	var sb := StaticBody3D.new()
	add_child(sb)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1, 40, BOUND * 2 + 2) if side.x != 0 else Vector3(BOUND * 2 + 2, 40, 1)
		cs.shape = box
		cs.position = side * (BOUND + 0.5)
		sb.add_child(cs)


# =====================================================================  player on the terrain
func _place_player() -> void:
	body = CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1 | RUIN_LAYER  # broken ruins block the player, not the boss
	body.floor_max_angle = deg_to_rad(46)
	body.floor_snap_length = 0.6
	body.floor_constant_speed = true
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.5
	cs.shape = cap
	cs.position.y = 0.75
	body.add_child(cs)
	add_child(body)
	_teleport(_spawn_pos())
	_build_chest()
	_build_interior_fade()
	_build_lab_shell()


## Full-screen quad on the camera: blacks out everything outside the lab while the player is in it.
func _build_interior_fade() -> void:
	lab_center = _marker_pos("Light_Lab")
	fade_mat = ShaderMaterial.new()
	fade_mat.shader = FADE_SHADER
	fade_mat.render_priority = Material.RENDER_PRIORITY_MAX
	fade_mat.set_shader_parameter("center", lab_center)
	fade_mat.set_shader_parameter("radius", LAB_VIEW_R)
	fade_mat.set_shader_parameter("feather", 0.3)
	fade_quad = MeshInstance3D.new()
	fade_quad.mesh = QuadMesh.new()
	fade_quad.material_override = fade_mat
	fade_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fade_quad.extra_cull_margin = 16384.0  # the vertex shader moves it to the screen: never cull it
	fade_quad.visible = false
	cam.add_child(fade_quad)
	fade_quad.position = Vector3(0, 0, -1)


# =====================================================================  lab house shell
## The lab mesh is a cut-away (low front walls, no roof) so its interior reads from the
## camera. From outside it should look like a closed little house: this shell raises the
## front walls, adds a conical roof and a door frame on the entrance. It fades out when
## the player goes in, and turns see-through when the player walks behind the house.
## Visual only: the lab's own walls keep the collisions.
const LAB_WALL_TOP := 3.2       # back walls height in build_map_3d.py
const LAB_FRONT_TOP := 0.75     # cut-away front walls height
const LAB_SEGS := 56
const LAB_GAP_C := -45.0        # entrance (Blender angle, degrees)
const LAB_GAP_W := 17.0
const LAB_DOOR_H := 2.3
const LAB_ROOF_H := 2.8
const LAB_ROOF_OVERHANG := 0.7
const LAB_BEHIND_ALPHA := 0.25

func _build_lab_shell() -> void:
	lab_shell = Node3D.new()
	add_child(lab_shell)
	var floor_y := LAB_FLOOR_Y
	var c := Vector3(lab_center.x, floor_y, lab_center.z)
	var wall_r := LAB_VIEW_R + 0.05
	var mid_r := (LAB_INNER_R + wall_r) * 0.5
	var thick := wall_r - LAB_INNER_R
	var wall_mat := _shell_mat(Color(0.42, 0.29, 0.05))
	var wood_mat := _shell_mat(Color(0.3, 0.17, 0.07))
	var roof_mat := _shell_mat(Color(0.5, 0.24, 0.12))

	for k in LAB_SEGS:
		var a := TAU * (k + 0.5) / LAB_SEGS
		if sin(a) > -0.05:
			continue  # back half: the lab already has full-height walls there
		var da := wrapf(a - deg_to_rad(LAB_GAP_C), -PI, PI)
		var bottom := floor_y + LAB_FRONT_TOP - 0.1
		if absf(da) < deg_to_rad(LAB_GAP_W):
			bottom = floor_y + LAB_DOOR_H  # lintel over the entrance
		var h := floor_y + LAB_WALL_TOP - 0.1 - bottom
		var arc := TAU * mid_r / LAB_SEGS * 1.12
		_shell_box(Vector3(thick, h, arc), c + _lab_dir(a) * mid_r + Vector3(0, bottom + h * 0.5 - floor_y, 0), a, wall_mat)

	# wooden door frame around the entrance
	for side in [-1.0, 1.0]:
		var a := deg_to_rad(LAB_GAP_C + side * LAB_GAP_W)
		_shell_box(Vector3(thick + 0.15, LAB_DOOR_H, 0.25), c + _lab_dir(a) * mid_r + Vector3(0, LAB_DOOR_H * 0.5, 0), a, wood_mat)
	var gap_arc := TAU * mid_r * (2.0 * LAB_GAP_W / 360.0) + 0.4
	_shell_box(Vector3(thick + 0.15, 0.25, gap_arc), c + _lab_dir(deg_to_rad(LAB_GAP_C)) * mid_r + Vector3(0, LAB_DOOR_H, 0),
		deg_to_rad(LAB_GAP_C), wood_mat)

	# conical thatched roof in three bands (the ink outline between them shows the slope
	# from the top-down camera), with an overhang and a wooden tip
	var base_y := LAB_WALL_TOP - 0.15
	var radii := [wall_r + LAB_ROOF_OVERHANG, (wall_r + LAB_ROOF_OVERHANG) * 0.68, (wall_r + LAB_ROOF_OVERHANG) * 0.38, 0.25]
	var tints := [Color(0.46, 0.21, 0.1), Color(0.55, 0.27, 0.13), Color(0.62, 0.33, 0.16)]
	for i in 3:
		var t0 := float(i) / 3.0
		var t1 := float(i + 1) / 3.0
		var band := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = radii[i]
		cone.top_radius = radii[i + 1]
		cone.height = LAB_ROOF_H / 3.0
		cone.radial_segments = 40
		cone.rings = 1
		band.mesh = cone
		band.material_override = roof_mat if i == 0 else _shell_mat(tints[i])
		lab_shell.add_child(band)
		band.global_position = c + Vector3(0, base_y + LAB_ROOF_H * (t0 + t1) * 0.5, 0)
	roof_mat.albedo_color = tints[0]
	var tip := MeshInstance3D.new()
	var tip_mesh := CylinderMesh.new()
	tip_mesh.top_radius = 0.05
	tip_mesh.bottom_radius = 0.3
	tip_mesh.height = 0.6
	tip.mesh = tip_mesh
	tip.material_override = wood_mat
	lab_shell.add_child(tip)
	tip.global_position = c + Vector3(0, base_y + LAB_ROOF_H + 0.2, 0)


## Blender angle (CCW from east, seen from above) -> Godot horizontal direction.
func _lab_dir(a: float) -> Vector3:
	return Vector3(cos(a), 0, -sin(a))


func _shell_box(size: Vector3, pos: Vector3, a: float, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	lab_shell.add_child(mi)
	mi.global_position = pos
	mi.rotation.y = a


func _shell_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 0.08
	var outline := StandardMaterial3D.new()  # same ink outline as the map props
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = Color(0.02, 0.0, 0.04)
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.grow = true
	outline.grow_amount = 0.02
	m.next_pass = null if _is_2d() else outline
	lab_shell_mats.append(m)
	lab_shell_outlines.append(outline)
	return m


func _update_lab_shell(delta: float) -> void:
	if lab_shell == null:
		return
	var target := 1.0
	if _inside_lab():
		target = 0.0
	else:
		# behind the house (north of it, seen from the camera): let the player show through
		var p := model.global_position
		var dx := p.x - lab_center.x
		var dz := p.z - lab_center.z
		if dz < 0.0 and absf(dx) < LAB_VIEW_R + 1.5 and dz > -(LAB_VIEW_R + 5.0):
			target = LAB_BEHIND_ALPHA
	lab_shell_alpha = move_toward(lab_shell_alpha, target, delta * 3.0)
	if absf(lab_shell_alpha - _lab_shell_applied) < 0.0001:
		return
	_lab_shell_applied = lab_shell_alpha
	lab_shell.visible = lab_shell_alpha > 0.01
	var opaque := lab_shell_alpha >= 0.999
	for i in lab_shell_mats.size():
		var m := lab_shell_mats[i]
		m.albedo_color.a = lab_shell_alpha
		# Opaque when solid (correct sorting + outline), alpha blended only while fading.
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if opaque else BaseMaterial3D.TRANSPARENCY_ALPHA
		m.next_pass = lab_shell_outlines[i] if (opaque and not _is_2d()) else null
	for n in lab_shell.get_children():
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if opaque \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _inside_lab() -> bool:
	var p := model.global_position
	return Vector2(p.x - lab_center.x, p.z - lab_center.z).length() < LAB_INNER_R - 0.3 \
		and p.y > LAB_FLOOR_Y - 0.5


func _marker_pos(marker_name: String) -> Vector3:
	var mk := map.find_child(marker_name, true, false) as Node3D
	return mk.global_position if mk else Vector3.ZERO


func _teleport(p: Vector3) -> void:
	body.global_position = p + Vector3(0, 0.2, 0)
	body.velocity = Vector3.ZERO
	fall_speed = 0.0
	velocity = Vector3.ZERO
	model.global_position = body.global_position


## Physics movement: slopes, cliffs, walls and gravity are handled by the CharacterBody3D.
func _apply_motion(delta: float) -> void:
	if body.is_on_floor():
		fall_speed = 0.0
	else:
		fall_speed = minf(fall_speed + GRAVITY * delta, 40.0)
	var start := body.global_position
	var want := Vector3(velocity.x, 0, velocity.z)
	body.velocity = Vector3(velocity.x, -fall_speed, velocity.z)
	body.move_and_slide()
	velocity.x = body.velocity.x  # walls and cliffs stop the player
	velocity.z = body.velocity.z
	if body.is_on_floor() and body.is_on_wall() and want.length() > 0.5 and _step_up(start, want * delta):
		velocity.x = want.x  # climbed the ledge: keep the intended speed
		velocity.z = want.z
	model.global_position = body.global_position
	if body.global_position.y < -15.0:
		_teleport(_spawn_pos())


## CharacterBody3D does not climb steps: a plank end (bridge, boardwalk) a few cm
## high stops the capsule like a wall. Lift up, move forward, drop back down onto
## the ledge if it is walkable. Returns true when the player stepped up.
const STEP_HEIGHT := 0.35

func _step_up(from: Vector3, motion: Vector3) -> bool:
	var xf := Transform3D(body.global_transform.basis, from)
	var up := Vector3(0, STEP_HEIGHT, 0)
	if body.test_move(xf, up):
		return false  # no headroom
	xf.origin += up
	var fwd := motion.normalized() * maxf(motion.length(), 0.12)
	if body.test_move(xf, fwd):
		return false  # still blocked higher up: a real wall
	xf.origin += fwd
	var col := KinematicCollision3D.new()
	if not body.test_move(xf, -up * 1.5, col):
		return false  # nothing to stand on
	if col.get_normal().angle_to(Vector3.UP) > body.floor_max_angle:
		return false  # landed on a slope too steep to stand on
	xf.origin += col.get_travel()
	if xf.origin.y - from.y < 0.02:
		return false  # not actually a step
	body.global_position = xf.origin
	model.global_position = xf.origin
	return true


func _arena_limit() -> float:
	return BOUND


func _in_water() -> bool:
	return model.position.y < WATER_Y - 0.12


func _speed_mult() -> float:
	return 0.6 if _in_water() else 1.0


func _spawn_dummies() -> void:
	# (no training dummies on this map: the Dummy_* markers are ignored)
	for entry in ENEMY_SPOTS:
		var spot: Vector2 = entry[1]
		var p := Vector3(spot.x, 12.0, spot.y)
		var e = ENEMY_SCRIPTS[entry[0]].new()
		e.name = entry[0].capitalize() + str(enemies.get(entry[0], []).size())
		add_child(e)
		e.setup(self, p)
		e.set_animation_fps(anim_fps)
		if display_2d != null:
			display_2d.register_enemy_bar(e)
		enemies[entry[0]] = enemies.get(entry[0], []) + [e]
		e.respawns = false  # clear the map once: killing every mob summons the boss
		if entry[0] == "boss":
			boss = e
			var g := _ray(Vector3(p.x, 30.0, p.z), Vector3(p.x, -10.0, p.z))
			if not g.is_empty():
				e.global_position = g.position
			if "--enemies" in OS.get_cmdline_user_args():
				_wake_boss()
				boss.set_physics_process(true)
			else:
				e.visible = false
				e.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		# registered as a dummy: sword and cannon hit it like the training dummies
		dummies.append({"node": e, "enemy": e, "alive": true, "r": e.hit_radius()})


func _damage(d: Dictionary, amount: int, knock: Vector3) -> void:
	if not d.has("enemy"):
		super(d, amount, knock)
		return
	var counted: bool = d.enemy.hit(amount, knock)
	d.alive = d.enemy.alive()
	if not counted:
		return  # blocked (shield, armour) or deflected (boss orb)
	var top: float = d.enemy._bar_height() * 0.6
	_burst(d.node.position + Vector3(0, top * 0.6, 0), Color(0.45, 1.0, 0.3), 8, 4.0)
	_damage_number(d.node.position + Vector3(0, top, 0), amount)
	_add_combo()
	if not d.alive:
		_burst(d.node.position + Vector3(0, 0.5, 0), Color(0.8, 0.6, 0.3), 30, 7.0)
		shake = maxf(shake, 0.6)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


func _bullet_blocked(from: Vector3, to: Vector3) -> bool:
	return not _ray(from, to).is_empty()


## Knocked-back dummies follow the ground.
func _update_dummies(delta: float) -> void:
	super(delta)
	var i := dummies.size() - 1
	while i >= 0:  # drop temporary targets (boss orb) once they are gone
		var d: Dictionary = dummies[i]
		if d.has("enemy"):
			d.alive = d.enemy.alive()
			if d.has("transient") and not d.alive:
				dummies.remove_at(i)
		i -= 1
	for d in dummies:
		if d.has("enemy"):
			continue
		if not d.alive or d.vel.length() < 0.05:
			continue
		var p: Vector3 = d.node.position
		var hit := _ray(p + Vector3(0, 1.5, 0), p - Vector3(0, 6, 0))
		if not hit.is_empty():
			d.node.position.y = hit.position.y


func on_display_mode_changed(is_2d: bool) -> void:
	super(is_2d)
	for pair in _map_outline_pairs:
		(pair[0] as BaseMaterial3D).next_pass = null if is_2d else pair[1]
	_lab_shell_applied = -1.0  # force refresh of lab_shell outline state
	for kind in enemies:
		for e in enemies[kind]:
			if is_instance_valid(e) and e.has_method("set_hull_outlines"):
				e.set_hull_outlines(not is_2d)


func set_animation_fps(fps: int) -> void:
	super(fps)
	for kind in enemies:
		for e in enemies[kind]:
			if is_instance_valid(e) and e.has_method("set_animation_fps"):
				e.set_animation_fps(fps)


# =====================================================================  player health
func _build_camera_and_hud() -> void:
	super()
	var layer := cannon_bar.get_parent()
	# the thermometer HUD of the 2D game (Scenes/HUD/PlayerTemperature.tscn)
	player_hud = PLAYER_HUD.instantiate()
	_hud_parent().add_child(player_hud)
	player_hud.call_deferred("_on_health_changed", player_hp, PLAYER_MAX_HP)
	hurt_vignette = ColorRect.new()
	hurt_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_vignette.color = Color(0.8, 0.0, 0.1, 0.0)
	hurt_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hurt_vignette)
	# boss bar (top centre)
	boss_panel = VBoxContainer.new()
	boss_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	boss_panel.offset_left = -260
	boss_panel.offset_right = 260
	boss_panel.offset_top = 104
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_label = Label.new()
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.add_theme_font_size_override("font_size", 22)
	boss_label.add_theme_color_override("font_outline_color", Color.BLACK)
	boss_label.add_theme_constant_override("outline_size", 8)
	if display_2d != null:
		display_2d.style_hud_label(boss_label)
	boss_panel.add_child(boss_label)
	boss_bar = ProgressBar.new()
	boss_bar.show_percentage = false
	boss_bar.max_value = 1.0
	boss_bar.custom_minimum_size = Vector2(520, 18)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.02, 0.06, 0.85)
	bg.border_color = Color(0.25, 0.85, 1.0)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.2, 0.3)
	fill.set_corner_radius_all(3)
	boss_bar.add_theme_stylebox_override("background", bg)
	boss_bar.add_theme_stylebox_override("fill", fill)
	boss_panel.add_child(boss_bar)
	boss_panel.visible = false
	layer.add_child(boss_panel)


func set_boss_bar(on: bool, ratio := 1.0, text := "") -> void:
	boss_panel.visible = on
	if on:
		boss_bar.value = ratio
		boss_label.text = text


func boss_defeated(pos: Vector3) -> void:
	for i in 4:
		get_tree().create_timer(0.25 * i).timeout.connect(func():
			_burst(pos + Vector3(randf_range(-1, 1), 1.2, randf_range(-1, 1)), Color(0.3, 0.95, 1.0), 30, 9.0))
	shake = 1.0
	var l := Label.new()
	l.text = "BOSS VAINCU !"
	l.add_theme_font_size_override("font_size", 64)
	l.add_theme_color_override("font_color", Color(0.3, 0.95, 1.0))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 14)
	if display_2d != null:
		display_2d.style_hud_label(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cannon_bar.get_parent().add_child(l)
	var tw := create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)
	get_tree().create_timer(1.4).timeout.connect(_start_chest_cutscene)


func _set_player_hp(v: int) -> void:
	player_hp = clampi(v, 0, PLAYER_MAX_HP)
	player_hud._on_health_changed(player_hp, PLAYER_MAX_HP)


## Called by enemy attacks. Returns false when the attack should keep going (dash = dodge).
func player_hit(amount: int, dir: Vector3, knock_force := 6.0) -> bool:
	if dead or dash_timer > 0.0 or cutscene:
		return false
	if invuln > 0.0:
		return true
	_set_player_hp(player_hp - amount)
	invuln = HIT_INVULNERABILITY
	since_damage = 0.0
	regen_progress = 0.0
	velocity += Vector3(dir.x, 0, dir.z).normalized() * knock_force
	shake = maxf(shake, 0.45)
	_burst(model.position + Vector3(0, 1.0, 0), Color(1.0, 0.25, 0.3), 12, 4.0)
	_damage_number(model.position + Vector3(0, 2.1, 0), amount)
	hurt_vignette.color.a = 0.35
	create_tween().tween_property(hurt_vignette, "color:a", 0.0, 0.35)
	if player_hp <= 0:
		_die()
		respawn_t = PLAYER_RESPAWN
	else:
		_fire_full(&"hurt")
	return true


func _update_player_health(delta: float) -> void:
	invuln = maxf(invuln - delta, 0.0)
	since_damage += delta
	if respawn_t > 0.0:
		respawn_t -= delta
		if respawn_t <= 0.0:
			_teleport(_spawn_pos())
			dead = false
			anim.stop()
			tree.active = true
			_set_player_hp(PLAYER_MAX_HP)
			_burst(model.position + Vector3(0, 0.8, 0), Color(0.3, 0.95, 0.45), 20, 5.0)
		return
	# slow regeneration up to 60 % after 7 s without damage, like the 2D player
	var cap := int(PLAYER_MAX_HP * REGEN_CAP_RATIO)
	if dead or since_damage < REGEN_DELAY or player_hp >= cap:
		regen_progress = 0.0
		return
	regen_progress += REGEN_RATE * delta
	if regen_progress >= 1.0:
		var gained := int(regen_progress)
		regen_progress -= gained
		_set_player_hp(mini(player_hp + gained, cap))


# =====================================================================  chest
func _build_chest() -> void:
	chest_lid = map.find_child("ChestLid", true, false) as Node3D
	if chest_lid == null:
		return
	# The chest (with the module) only shows up once the boss is defeated: gather base +
	# lid under one pivot and keep it out of the scene (no mesh, no collision) until then.
	var base := map.find_child("Chest", true, false) as Node3D
	chest_pivot = Node3D.new()
	add_child(chest_pivot)
	chest_rest = base.global_position if base else chest_lid.global_position
	chest_pivot.global_position = chest_rest
	if base:
		base.reparent(chest_pivot, true)
	chest_lid.reparent(chest_pivot, true)
	chest_hint = Label3D.new()
	chest_hint.text = "E : ouvrir"
	chest_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	chest_hint.no_depth_test = true
	chest_hint.font_size = 48
	chest_hint.outline_size = 12
	chest_hint.visible = false
	add_child(chest_hint)
	chest_hint.global_position = chest_lid.global_position + Vector3(0, 1.1, 0.3)
	remove_child(chest_pivot)


func _near_chest() -> bool:
	return chest_revealed and chest_lid != null and not chest_open \
		and model.global_position.distance_to(chest_lid.global_position) < 2.6


func _unhandled_input(event: InputEvent) -> void:
	if cutscene:
		return  # no attacks / dash / E while the cutscene plays
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if _near_chest():
			_open_chest()
		return
	super(event)


func _spawn_pos() -> Vector3:
	# Start (and respawn) inside the old man's lab, just in front of the rug.
	var c := _marker_pos("Light_Lab")
	return Vector3(c.x, LAB_FLOOR_Y, c.z + 2.0)


func _move_input() -> Vector2:
	return Vector2.ZERO if cutscene else super()


func _shoot_held() -> bool:
	return false if cutscene else super()


## After the boss: freeze the player, pan the camera to the mesa, raise the chest out of
## the ground in a beam of light, then give the control back.
func _start_chest_cutscene() -> void:
	if chest_pivot == null or chest_revealed or cutscene:
		return
	_begin_cutscene(chest_rest)
	var tw := create_tween()
	tw.tween_interval(1.1)  # camera travels to the chest
	tw.tween_callback(_reveal_chest)
	tw.tween_interval(2.6)  # watch it appear
	tw.tween_callback(func(): cam_focus_on = false)
	tw.tween_interval(0.9)  # camera back on the player
	tw.tween_callback(_end_cutscene)


func _begin_cutscene(focus: Vector3, zoom := 1.0) -> void:
	cutscene = true
	cam_focus = focus
	cam_focus_zoom = zoom
	cam_focus_on = true
	queued_attack = false
	if charging:
		_cancel_charge()
	_set_letterbox(true)
	_freeze_mobs(true)


func _end_cutscene() -> void:
	cam_focus_on = false
	cutscene = false
	_set_letterbox(false)
	_freeze_mobs(false)


## Mobs stand still while a cutscene plays (the boss is handled by its own cutscene).
func _freeze_mobs(on: bool) -> void:
	for kind in enemies:
		if kind == "boss":
			continue
		for e in enemies[kind]:
			e.set_physics_process(not on)


# =====================================================================  intro
func _update_intro() -> void:
	if intro_done or cutscene or boss == null or boss_awake:
		return
	var args := OS.get_cmdline_user_args()
	if "--enemies" in args or "--tour" in args or tour:
		return
	if _inside_lab():
		intro_was_inside = true
	elif intro_was_inside:
		intro_done = true
		_start_intro_cutscene()


## First time out of the lab: the camera shows a few of the monsters around the map.
func _start_intro_cutscene() -> void:
	var spots: Array[Vector3] = []
	for kind in ["scorpion", "beetle", "worm"]:
		var best: Node3D = null
		var best_d := INF
		for e in enemies.get(kind, []):
			if e.dead:
				continue
			var dd: float = e.global_position.distance_to(model.global_position)
			if dd < best_d:
				best_d = dd
				best = e
		if best:
			spots.append(best.global_position)
	if spots.is_empty():
		return
	_begin_cutscene(spots[0], 0.85)
	var per := 1.7
	_title_card("Des monstres ont envahi les horizons !",
		"Débarrasse-toi de chacun d'entre eux", Color(1.0, 0.75, 0.35), per * spots.size() - 0.6, 42)
	var tw := create_tween()
	for i in spots.size():
		if i > 0:
			tw.tween_callback(func(): cam_focus = spots[i])
		tw.tween_interval(per)
	tw.tween_callback(func(): cam_focus_on = false)
	tw.tween_interval(0.9)
	tw.tween_callback(_end_cutscene)


## Black cinema bars sliding in from the top and bottom of the screen.
func _set_letterbox(on: bool) -> void:
	if letterbox.is_empty():
		var layer := cannon_bar.get_parent()
		for top in [true, false]:
			var r := ColorRect.new()
			r.color = Color.BLACK
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
			r.offset_top = 0.0
			r.offset_bottom = 0.0
			layer.add_child(r)
			letterbox.append(r)
	var h := 84.0 if on else 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(letterbox[0], "offset_bottom", h, 0.5)
	tw.tween_property(letterbox[1], "offset_top", -h, 0.5)


# =====================================================================  mobs -> boss
func _mobs_left() -> int:
	var n := 0
	for kind in enemies:
		if kind == "boss":
			continue
		for e in enemies[kind]:
			if not e.dead:  # (a burrowed worm is not alive() but still counts)
				n += 1
	return n


func _build_mobs_label() -> void:
	mobs_label = Label.new()
	mobs_label.position = Vector2(16, 16)
	mobs_label.add_theme_font_size_override("font_size", 26)
	mobs_label.add_theme_color_override("font_outline_color", Color.BLACK)
	mobs_label.add_theme_constant_override("outline_size", 8)
	if display_2d != null:
		display_2d.style_hud_label(mobs_label)
	cannon_bar.get_parent().add_child(mobs_label)


func _update_mobs(_delta: float) -> void:
	if boss == null or boss_awake:
		return
	var left := _mobs_left()
	if mobs_label == null:
		_build_mobs_label()
	mobs_label.text = "Ennemis restants : %d" % left
	if left == 0 and not cutscene:
		mobs_label.visible = false
		get_tree().create_timer(1.2).timeout.connect(_start_boss_cutscene)
		boss_awake = true  # only once


func _wake_boss() -> void:
	boss_awake = true
	boss.visible = true
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	boss.set_physics_process(false)  # frozen in place until the cutscene ends
	dummies.append({"node": boss, "enemy": boss, "alive": true, "r": boss.hit_radius()})


## Every mob is dead: the camera flies to the ruins, a shadow grows on the ground, the boss
## falls from the sky, the impact shakes everything and smashes the ruined pillars, then it
## roars and its name is shown before the fight can start.
func _start_boss_cutscene() -> void:
	if cutscene:  # e.g. still watching something else: try again a bit later
		get_tree().create_timer(0.5).timeout.connect(_start_boss_cutscene)
		return
	var c: Vector3 = boss.global_position
	var g := _ray(Vector3(c.x, 30.0, c.z), Vector3(c.x, -10.0, c.z))
	if not g.is_empty():
		c = g.position
		boss.global_position = c
	_begin_cutscene(c, 0.85)
	_title_card("Quelque chose approche...", "", Color(1.0, 0.85, 0.5), 1.8, 40)

	var tw := create_tween()
	tw.tween_interval(1.4)  # camera travels to the ruins
	tw.tween_callback(_boss_warn.bind(c))
	tw.tween_interval(1.5)
	tw.tween_callback(_boss_drop.bind(c))
	tw.tween_interval(BOSS_FALL_T)
	tw.tween_callback(_boss_impact.bind(c))
	tw.tween_interval(1.2)
	tw.tween_callback(_boss_roar.bind(c))
	tw.tween_interval(2.6)
	tw.tween_callback(func(): cam_focus_on = false)
	tw.tween_interval(0.9)
	tw.tween_callback(func():
		_end_cutscene()
		boss.set_physics_process(true))


const BOSS_FALL_T := 0.55
const RUIN_LAYER := 8  # physics layer of the smashed pillars (the player collides, enemies do not)
const BOSS_FALL_H := 24.0


## A dark shadow grows where the boss will land, with a faint tremor.
func _boss_warn(c: Vector3) -> void:
	var disk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.02
	cyl.radial_segments = 32
	disk.mesh = cyl
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0.0)
	disk.material_override = m
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disk)
	disk.global_position = c + Vector3(0, 0.05, 0)
	disk.scale = Vector3(0.2, 1, 0.2)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(disk, "scale", Vector3(2.4, 1, 2.4), 1.5 + BOSS_FALL_T).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "albedo_color:a", 0.6, 1.5 + BOSS_FALL_T).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(disk.queue_free)
	var st := create_tween()
	st.tween_method(func(v: float): shake = maxf(shake, v), 0.05, 0.3, 1.5 + BOSS_FALL_T)


## The boss drops from high above, trailing fire.
func _boss_drop(c: Vector3) -> void:
	_wake_boss()
	var m: Node3D = boss.model
	m.position.y = BOSS_FALL_H
	var tw := create_tween()
	tw.tween_property(m, "position:y", 0.0, BOSS_FALL_T).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var trail := CPUParticles3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.3
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bm.material = pm
	trail.mesh = bm
	trail.amount = 60
	trail.lifetime = 0.5
	trail.local_coords = false
	trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	trail.emission_sphere_radius = 0.9
	trail.gravity = Vector3(0, 4, 0)
	trail.initial_velocity_min = 0.5
	trail.initial_velocity_max = 2.0
	trail.scale_amount_min = 0.6
	trail.scale_amount_max = 1.4
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.9, 0.5))
	grad.set_color(1, Color(0.6, 0.15, 0.05, 0.0))
	trail.color_ramp = grad
	m.add_child(trail)
	trail.position.y = 1.0
	get_tree().create_timer(BOSS_FALL_T).timeout.connect(func():
		trail.emitting = false
		get_tree().create_timer(0.6).timeout.connect(trail.queue_free))


## Landing: hitstop, white flash, huge shake, shockwave, cracks, dust, and the ruins break.
func _boss_impact(c: Vector3) -> void:
	# hitstop (real time, ignores time_scale)
	Engine.time_scale = 0.05
	get_tree().create_timer(0.12, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)
	shake = 1.6
	# white flash
	var flash := ColorRect.new()
	flash.color = Color(1, 0.95, 0.85, 0.75)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	cannon_bar.get_parent().add_child(flash)
	var ft := create_tween()
	ft.tween_property(flash, "color:a", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	ft.tween_callback(flash.queue_free)
	# squash on landing
	var mdl: Node3D = boss.model
	var full: Vector3 = mdl.scale
	mdl.scale = Vector3(full.x * 1.25, full.y * 0.7, full.z * 1.25)
	create_tween().tween_property(mdl, "scale", full, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# shockwave + clods + dust
	_shock_ring(c, Color(1.4, 0.9, 0.5, 0.9), 13.0, 0.8)
	for i in 5:
		get_tree().create_timer(0.08 * i).timeout.connect(func():
			boss.earth_ring(c + Vector3(0, 0.1, 0), 1.2 + i * 1.6, 5.0 - i * 0.5, 1.6 - i * 0.2))
	_burst(c + Vector3(0, 0.4, 0), Color(0.75, 0.6, 0.4), 50, 11.0)
	_burst(c + Vector3(0, 0.8, 0), Color(1.0, 0.55, 0.2), 30, 8.0)
	_ground_cracks(c)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.5, 0.2)
	glow.omni_range = 10.0
	glow.light_energy = 7.0
	add_child(glow)
	glow.global_position = c + Vector3(0, 1.0, 0)
	var gt := create_tween()
	gt.tween_property(glow, "light_energy", 0.0, 1.2).set_ease(Tween.EASE_OUT)
	gt.tween_callback(glow.queue_free)
	_smash_ruins(c)


func _boss_roar(c: Vector3) -> void:
	boss.replay("roar", 0.1)
	shake = 1.0
	_shock_ring(c + Vector3(0, 0.3, 0), Color(0.4, 1.2, 1.6, 0.9), 11.0, 0.9)
	for i in 3:
		get_tree().create_timer(0.12 * i).timeout.connect(func():
			boss.earth_ring(c + Vector3(0, 0.1, 0), 2.5 + i * 2.4, 3.0, 1.0 - i * 0.15))
	_burst(c + Vector3(0, 2.0, 0), Color(0.3, 0.95, 1.0), 30, 8.0)
	get_tree().create_timer(0.3).timeout.connect(func():
		_title_card(boss.BOSS_NAME, "Gardien des ruines", Color(0.3, 0.95, 1.0), 2.6, 84))


func _shock_ring(c: Vector3, color: Color, size: float, time: float) -> void:
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.85
	tor.outer_radius = 1.0
	tor.rings = 48
	ring.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rm.albedo_color = color
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = c + Vector3(0, 0.3, 0)
	ring.scale = Vector3(0.5, 1.0, 0.5)
	var rt := create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(size, 3, size), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	rt.tween_property(rm, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	rt.chain().tween_callback(ring.queue_free)


## Glowing cracks spreading from c, fading out after a few seconds.
func _ground_cracks(c: Vector3) -> void:
	var cracks := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 10:
		var a := TAU * k / 10.0 + randf_range(-0.2, 0.2)
		var len := randf_range(2.4, 4.0)
		var p0 := Vector3.ZERO
		var segs := 4
		for j in segs:
			var t1 := float(j + 1) / segs
			var a1 := a + randf_range(-0.35, 0.35)
			var p1 := Vector3(sin(a1), 0, cos(a1)) * len * t1
			var w := 0.14 * (1.0 - float(j) / segs) + 0.03
			var side := (p1 - p0).cross(Vector3.UP).normalized() * w
			im.surface_add_vertex(p0 - side); im.surface_add_vertex(p0 + side); im.surface_add_vertex(p1 + side * 0.6)
			im.surface_add_vertex(p0 - side); im.surface_add_vertex(p1 + side * 0.6); im.surface_add_vertex(p1 - side * 0.6)
			p0 = p1
	im.surface_end()
	cracks.mesh = im
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.albedo_color = Color(1.6, 0.5, 0.15, 1.0)
	cracks.material_override = cm
	cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cracks)
	cracks.global_position = c + Vector3(0, 0.06, 0)
	cracks.scale = Vector3(0.05, 1, 0.05)
	var ct := create_tween()
	ct.tween_property(cracks, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	ct.tween_interval(2.5)
	ct.tween_property(cm, "albedo_color:a", 0.0, 1.5)
	ct.tween_callback(cracks.queue_free)


## The shockwave breaks the ruins: every pillar loses its top half (debris flying out and
## left on the ground as rubble), leans away from the impact, and the fallen column is
## blown to pieces. Collisions keep their footprint.
func _smash_ruins(c: Vector3) -> void:
	for nd in map.find_children("Pillar_ruins_*", "MeshInstance3D", true, false):
		var p := nd as MeshInstance3D
		var d := Vector3(p.global_position.x - c.x, 0, p.global_position.z - c.z)
		var dist := d.length()
		if dist > 9.0:
			continue
		var delay := dist * 0.025
		get_tree().create_timer(delay).timeout.connect(_break_pillar.bind(p, d.normalized() if dist > 0.01 else Vector3.RIGHT))
	var fallen := map.find_child("FallenColumn_ruins", true, false) as MeshInstance3D
	if fallen:
		var mat := fallen.get_active_material(0)
		var fp := fallen.global_position
		var away := Vector3(fp.x - c.x, 0, fp.z - c.z).normalized()
		for k in 9:
			var along := fallen.global_transform.basis.x.normalized() * (k / 8.0 * 3.0 - 1.5)
			_debris(fp + along + Vector3(0, 0.36, 0), away, mat, randf_range(0.25, 0.5), 4.0)
		fallen.queue_free()


func _break_pillar(p: MeshInstance3D, away: Vector3) -> void:
	var col := p.get_child(0) as Node3D
	if col:  # keep the collision where it was, but only for the player: the boss must
		col.reparent(map, true)  # never get stuck between the stumps
		if col is CollisionObject3D:
			(col as CollisionObject3D).collision_layer = RUIN_LAYER
	broken_pillars.append(p)
	var top := p.get_aabb().end.y
	var mat := p.get_active_material(0)
	var keep := randf_range(0.35, 0.55)
	# debris from the lost top part
	for k in 6:
		var y := lerpf(top * keep, top, randf())
		_debris(p.global_position + Vector3(0, y, 0), away, mat, randf_range(0.2, 0.4), 3.0)
	_burst(p.global_position + Vector3(0, top * keep, 0), Color(0.7, 0.65, 0.6), 14, 5.0)
	# lean away from the impact
	var axis := Vector3.UP.cross(away).normalized()
	var lean := Basis(axis, deg_to_rad(randf_range(7.0, 15.0)))
	var b0 := p.global_transform.basis
	var b1 := lean * b0.scaled(Vector3(1, 1, 1))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(p, "scale:y", p.scale.y * keep, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float):
		var s := p.scale
		p.global_transform.basis = b0.slerp(b1, t)
		p.scale = s, 0.0, 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# jagged broken top
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.4
	sm.height = 0.5
	sm.radial_segments = 6
	sm.rings = 3
	rock.mesh = sm
	rock.material_override = mat
	p.add_child(rock)
	rock.position = Vector3(0, top * 0.97, 0)
	rock.scale = Vector3(1.0, 0.5 / keep, 1.0)  # undo the pillar's vertical squash
	rock.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))


## The boss charges straight through the broken stumps: stones fly where it passes.
func _update_boss_vs_ruins(delta: float) -> void:
	if not boss_awake or broken_pillars.is_empty() or boss.dead:
		return
	for k in pillar_burst_t.keys():
		pillar_burst_t[k] -= delta
	var fast: bool = Vector2(boss.velocity.x, boss.velocity.z).length() > 6.0
	for p in broken_pillars:
		var d := Vector2(p.global_position.x - boss.global_position.x, p.global_position.z - boss.global_position.z)
		if d.length() < 1.6 and pillar_burst_t.get(p, 0.0) <= 0.0:
			pillar_burst_t[p] = 0.5 if fast else 1.2
			_burst(p.global_position + Vector3(0, 0.5, 0), Color(0.7, 0.65, 0.6), 18 if fast else 6, 6.0 if fast else 2.5)
			if fast:
				shake = maxf(shake, 0.35)
				var away := Vector3(boss.velocity.x, 0, boss.velocity.z).normalized()
				for i in 2:
					_debris(p.global_position + Vector3(0, 0.4, 0), away, p.get_active_material(0), randf_range(0.15, 0.3), 2.5)


## A stone chunk thrown along `away`, landing on the ground where it stays as rubble.
func _debris(from: Vector3, away: Vector3, mat: Material, size: float, power: float) -> void:
	var chunk := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size, size * randf_range(0.6, 1.0), size * randf_range(0.7, 1.2))
	chunk.mesh = bm
	chunk.material_override = mat
	add_child(chunk)
	chunk.global_position = from
	var dir := (away + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))).normalized()
	var land := from + dir * randf_range(1.0, 2.5) * power * 0.5
	var g := _ray(Vector3(land.x, from.y + 5.0, land.z), Vector3(land.x, from.y - 10.0, land.z))
	land.y = (g.position.y if not g.is_empty() else from.y - 1.0) + size * 0.3
	var peak := maxf(from.y, land.y) + randf_range(0.8, 2.0)
	var spin := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * TAU * 2.0
	var r0 := chunk.rotation
	var r1 := Vector3(randf_range(-0.5, 0.5), randf() * TAU, randf_range(-0.5, 0.5))
	var dur := randf_range(0.5, 0.8)
	create_tween().tween_method(func(t: float):
		var pos := from.lerp(land, t)
		pos.y = lerpf(lerpf(from.y, peak, t), lerpf(peak, land.y, t), t)  # quadratic arc
		chunk.global_position = pos
		chunk.rotation = r0.lerp(r1, t) + spin * t * (1.0 - t), 0.0, 1.0, dur)


## Big centred text (name + subtitle) that fades and slides in, then fades out.
func _title_card(title: String, subtitle: String, color: Color, hold: float, size := 84) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in 2:
		var txt := title if i == 0 else subtitle
		if txt == "":
			continue
		var l := Label.new()
		l.text = txt
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", size if i == 0 else int(size * 0.38))
		l.add_theme_color_override("font_color", color if i == 0 else Color(0.95, 0.95, 0.95))
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 16 if i == 0 else 8)
		if display_2d != null:
			display_2d.style_hud_label(l)
		box.add_child(l)
	cannon_bar.get_parent().add_child(box)
	box.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.35)
	tw.tween_interval(hold)
	tw.tween_property(box, "modulate:a", 0.0, 0.5)
	tw.tween_callback(box.queue_free)


func _reveal_chest() -> void:
	chest_revealed = true
	add_child(chest_pivot)
	chest_pivot.global_position = chest_rest + Vector3(0, -1.1, 0)
	chest_pivot.scale = Vector3.ONE * 0.3
	chest_pivot.rotation.y = -TAU * 1.25
	var up := create_tween().set_parallel(true)
	up.tween_property(chest_pivot, "global_position", chest_rest, 1.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	up.tween_property(chest_pivot, "scale", Vector3.ONE, 1.0) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	up.tween_property(chest_pivot, "rotation:y", 0.0, 1.3) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# beam of light
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.3
	cyl.bottom_radius = 0.65
	cyl.height = 14.0
	cyl.radial_segments = 24
	beam.mesh = cyl
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(1.0, 0.85, 0.45, 0.0)
	beam.material_override = bm
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	beam.global_position = chest_rest + Vector3(0, 7.0, 0)
	beam.scale = Vector3(0.2, 1.0, 0.2)
	var bt := create_tween()
	bt.set_parallel(true)
	bt.tween_property(bm, "albedo_color:a", 0.22, 0.35)
	bt.tween_property(beam, "scale", Vector3(1.0, 1.0, 1.0), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bt.chain().tween_interval(0.8)
	bt.chain().tween_property(bm, "albedo_color:a", 0.0, 0.8)
	bt.tween_property(beam, "scale", Vector3(0.05, 1.0, 0.05), 0.8).set_ease(Tween.EASE_IN)
	bt.chain().tween_callback(beam.queue_free)

	# light flash on the mesa
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.85, 0.5)
	flash.omni_range = 7.0
	flash.light_energy = 0.0
	add_child(flash)
	flash.global_position = chest_rest + Vector3(0, 1.5, 0)
	var ft := create_tween()
	ft.tween_property(flash, "light_energy", 4.0, 0.3)
	ft.tween_interval(1.2)
	ft.tween_property(flash, "light_energy", 0.0, 1.0)
	ft.tween_callback(flash.queue_free)

	# sparks while it rises, then a pop when it lands
	for i in 5:
		get_tree().create_timer(0.18 * i).timeout.connect(func():
			_burst(chest_rest + Vector3(randf_range(-0.6, 0.6), 0.2, randf_range(-0.6, 0.6)), Color(1.0, 0.85, 0.3), 10, 4.0))
	get_tree().create_timer(1.15).timeout.connect(func():
		_burst(chest_rest + Vector3(0, 0.6, 0), Color(1.0, 0.85, 0.3), 26, 7.0)
		_burst(chest_rest + Vector3(0, 0.6, 0), Color(0.4, 0.9, 1.0), 18, 5.0)
		shake = maxf(shake, 0.45)
		_floating_text("Un coffre est apparu !", chest_rest + Vector3(0, 1.6, 0), Color(1.0, 0.9, 0.4)))
	shake = maxf(shake, 0.3)


func _floating_text(text: String, at: Vector3, color: Color) -> void:
	if _is_2d():
		display_2d.spawn_floating_text(at, text, color, 1.2, 1.7, 26)
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64
	l.outline_size = 16
	l.modulate = color
	add_child(l)
	l.global_position = at
	var lt := create_tween().set_parallel(true)
	lt.tween_property(l, "global_position:y", at.y + 1.2, 1.6).set_ease(Tween.EASE_OUT)
	lt.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(1.2)
	lt.chain().tween_callback(l.queue_free)


func _open_chest() -> void:
	chest_open = true
	chest_hint.visible = false
	var tw := create_tween()
	tw.tween_property(chest_lid, "rotation:x", deg_to_rad(-115), 0.45) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var p := chest_lid.global_position + Vector3(0, 0.2, -0.3)
	_burst(p, Color(1.0, 0.85, 0.3), 24, 6.0)
	_burst(p, Color(0.4, 0.9, 1.0), 18, 5.0)
	shake = maxf(shake, 0.3)
	if _is_2d():
		display_2d.spawn_floating_text(p + Vector3(0, 1.0, 0), "Module trouvé !", Color(1.0, 0.9, 0.4), 1.2, 1.5, 26)
		return
	var l := Label3D.new()
	l.text = "Module trouvé !"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64
	l.outline_size = 16
	l.modulate = Color(1.0, 0.9, 0.4)
	add_child(l)
	l.global_position = p + Vector3(0, 1.0, 0)
	var lt := create_tween().set_parallel(true)
	lt.tween_property(l, "global_position:y", p.y + 2.2, 1.4).set_ease(Tween.EASE_OUT)
	lt.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(1.0)
	lt.chain().tween_callback(l.queue_free)


# =====================================================================  per frame
func _process(delta: float) -> void:
	super(delta)
	_update_player_health(delta)
	_update_mobs(delta)
	_update_intro()
	_update_boss_vs_ruins(delta)
	if water_mat:
		water_mat.uv1_offset += Vector3(0.03, 0.0, 0.018) * delta
	if furnace_light:
		var t := Time.get_ticks_msec() / 1000.0
		furnace_light.light_energy = 2.6 + 0.5 * sin(t * 13.0) + 0.3 * sin(t * 7.3)
	if chest_hint:
		chest_hint.visible = (not _is_2d()) and _near_chest()
	_update_lab_shell(delta)
	if fade_quad:
		fade = move_toward(fade, 1.0 if _inside_lab() and not cam_focus_on else 0.0, delta * 3.0)
		fade_quad.visible = fade > 0.0
		fade_mat.set_shader_parameter("amount", fade)
	# little splashes when walking in the swamp
	splash_t -= delta
	if _in_water() and Vector2(velocity.x, velocity.z).length() > 1.0 and splash_t <= 0.0:
		splash_t = 0.12
		_burst(Vector3(model.position.x, WATER_Y + 0.05, model.position.z), Color(0.55, 0.85, 0.85), 5, 2.0)
	if tour or "--tour" in OS.get_cmdline_user_args():
		_run_tour(delta)
	if "--enemies" in OS.get_cmdline_user_args():
		_run_enemy_test(delta)


## --enemies: visits a beetle, a worm and the boss, triggers their attacks and saves
## user://enemy_N.png screenshots, then quits.
const ETEST := [  # kind, offset from its home, duration, screenshot times
	["beetle", Vector3(-6, 0, 0), 2.6, [0.55, 1.15]],
	["worm", Vector3(0, 0, 0), 4.2, [0.75, 1.0, 1.45, 2.05, 3.3]],
	["boss", Vector3(0, 0, 9), 12.0, [1.9, 2.3, 5.2, 9.0, 10.6]],
]


func _run_enemy_test(delta: float) -> void:
	etest_t += delta
	if etest_step >= 0 and etest_step < ETEST.size() and etest_t >= ETEST[etest_step][2]:
		etest_step += 1
		etest_t = -100.0
	if etest_step == -1 and etest_t > 1.0:  # let everything land first
		etest_step = 0
		etest_t = -100.0
	if etest_step >= ETEST.size():
		print("[etest] done player_hp=%d" % player_hp)
		get_tree().quit()
		return
	if etest_t < -50.0 and etest_step >= 0:  # start of a step
		var st: Array = ETEST[etest_step]
		var e = enemies[st[0]][0]
		_teleport(e.home + st[1] + Vector3(0, 3, 0))
		_snap_camera(model.position)
		_set_player_hp(PLAYER_MAX_HP)
		if st[0] == "worm":
			e.state_t = 0.0
		etest_t = 0.0
		set_meta("shot_i", 0)
		return
	if etest_step < 0:
		return
	var st: Array = ETEST[etest_step]
	var e = enemies[st[0]][0]
	if st[0] == "worm" and etest_t > 2.9 and not has_meta("worm_hit"):
		set_meta("worm_hit", true)
		for d in dummies:
			if d.get("enemy") == e:
				_damage(d, 25, Vector3.ZERO)
	if st[0] == "boss":
		if etest_t > 4.0 and e.phase == 1:
			e.hp = 149
			e._start_roar()
		if e.orb_state == 1 and e.orb.global_position.distance_to(model.global_position) < 2.6:
			for d in dummies:
				if d.get("transient"):
					_damage(d, 25, Vector3.ZERO)
	var times: Array = st[3]
	var si: int = get_meta("shot_i", 0)
	if si < times.size() and etest_t >= times[si] and not has_meta("saving"):
		set_meta("saving", true)
		await RenderingServer.frame_post_draw
		var n := etest_step * 10 + si
		_capture_image().save_png(_shot_dir() + "/enemy_%d.png" % n)
		print("[etest] %s shot %d t=%.2f state=%d hp=%d player_hp=%d" % [st[0], n, etest_t, e.state, e.hp, player_hp])
		set_meta("shot_i", si + 1)
		remove_meta("saving")


func _update_camera(delta: float) -> void:
	if overview:
		if _is_2d():
			display_2d.apply_camera_2d(cam, Vector3(0.0, 0.0, -2.0), 7.2, 0.0)
		else:
			if display_2d != null:
				display_2d.reset_sprite_for_3d()
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 50.0
			cam.position = Vector3(0, 70, 52)
			cam.look_at(Vector3(0, 0, -3))
		return
	if cam_focus_on:
		cam_focus_cur = cam_focus_cur.lerp(cam_focus, 1.0 - exp(-3.0 * delta))
		cam_zoom_cur = lerpf(cam_zoom_cur, cam_focus_zoom, 1.0 - exp(-3.5 * delta))
		if _is_2d():
			display_2d.apply_camera_2d(cam, cam_focus_cur, cam_zoom_cur, shake)
		else:
			if display_2d != null:
				display_2d.reset_sprite_for_3d()
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 50.0
			var off := cam_offset * cam_focus_zoom
			cam.position = cam_focus_cur + off
			cam.look_at(cam_focus_cur + Vector3(0, 0.8, 0))
		return
	super(delta)


func _run_tour(delta: float) -> void:
	if not tour:
		tour = true
		tour_t = -0.5
		_teleport(TOUR[0])
		_snap_camera(model.position)
	tour_t += delta
	if tour_i == 3 and tour_t > 1.0 and _near_chest():
		_open_chest()
	if tour_t < 1.6 or has_meta("saving"):
		return
	set_meta("saving", true)
	await RenderingServer.frame_post_draw
	_capture_image().save_png(_shot_dir() + "/tour_%d.png" % tour_i)
	remove_meta("saving")
	tour_i += 1
	tour_t = 0.0
	if tour_i < TOUR.size():
		_teleport(TOUR[tour_i])
		_snap_camera(model.position)
	elif tour_i == TOUR.size():
		overview = true
	else:
		get_tree().quit()
