class_name Player

extends CharacterBody2D

signal health_changed

@export var max_health: int = 100

var _npc_to_interact: NPC = null
var _equipped_modules: Dictionary = {
	"right_arm":  null,
	"left_arm":   null,
	"legs":       null,
	"brain_chip": null,
}

const EquipmentMenuScene: PackedScene = preload("res://Scenes/UI/EquipmentMenu/EquipmentMenu.tscn")
const InGameMenuScene: PackedScene = preload("res://Scenes/UI/InGameMenu/InGameMenu.tscn")

var _health := max_health
var _hit_invulnerability: float = 0.0

const HIT_INVULNERABILITY_DURATION: float = 0.25
const REGEN_DELAY: float = 7.0
const REGEN_RATE: float = 5.0
const REGEN_CAP_RATIO: float = 0.6

var _time_since_damage: float = 0.0
var _regen_progress: float = 0.0

var is_knocked_back := false
var _knockback_velocity := Vector2.ZERO
var _knockback_timer := 0.0
const KNOCKBACK_DURATION := 0.18
var hud_scene: PackedScene = preload("res://Scenes/HUD/PlayerTemperature.tscn")

const SHADOW_BASE_RADII := Vector2(18.0, 7.5)
const DASH_GHOST_INTERVAL := 0.042
const DASH_GHOST_LIFETIME := 0.18
const DASH_GHOST_COLOR := Color(0.92, 0.32, 1.0, 0.46)

var _facing_h: String = "left"
var _facing_v: String = "down"
var _facing_quadrant: String = "left"
var _locomotion_state: String = "idle"
var _locomotion_speed_scale: float = 1.0
var _dash_ghost_timer: float = 0.0
var _shadow: DropShadow = null


func _ready() -> void:
	ModulesInventory.module_equipped.connect(_on_module_equipped)
	ModulesInventory.module_unequipped.connect(_on_module_unequipped)
	_shadow = DropShadow.attach(self, Vector2(0.0, 27.0), SHADOW_BASE_RADII)
	_refresh_all_modules()
	_apply_quadrant_z_order()
	_sync_all_modules()
	var root = get_tree().root
	var hud = hud_scene.instantiate()
	root.call_deferred("add_child", hud)
	# Emit initial health for HUD
	emit_signal("health_changed", _health, max_health)


func _exit_tree() -> void:
	for slot: String in _equipped_modules:
		var module := _equipped_modules[slot] as Module
		if module != null:
			module.on_unequip(self)
			module.queue_free()
			_equipped_modules[slot] = null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("escape_inventory"):
		_open_in_game_menu()
		return
	if event.is_action_pressed("open_inventory"):
		_open_equipment_menu()
		return
	if event.is_action_pressed("interact_npc") and _npc_to_interact != null:
		_npc_to_interact._launch_dialogue()


func _open_equipment_menu() -> void:
	_open_menu(EquipmentMenuScene, "EquipmentMenu")


func _open_in_game_menu() -> void:
	_open_menu(InGameMenuScene, "InGameMenu")


func _open_menu(menu_scene: PackedScene, menu_node_name: String) -> void:
	if get_tree().root.get_node_or_null(menu_node_name) != null:
		return
	var menu := menu_scene.instantiate()
	menu.name = menu_node_name
	get_tree().root.add_child(menu)


func _process(delta: float) -> void:
	_hit_invulnerability = maxf(0.0, _hit_invulnerability - delta)
	_time_since_damage += delta
	_regenerate(delta)
	_update_dynamic_shadow_and_trail(delta)


func _regenerate(delta: float) -> void:
	var cap := int(max_health * REGEN_CAP_RATIO)
	if _time_since_damage < REGEN_DELAY or _health >= cap:
		_regen_progress = 0.0
		return
	_regen_progress += REGEN_RATE * delta
	var gained := int(_regen_progress)
	if gained == 0:
		return
	_regen_progress -= gained
	_health = mini(_health + gained, cap)
	emit_signal("health_changed", _health, max_health)


func _physics_process(delta: float) -> void:
	if is_knocked_back:
		_knockback_timer -= delta
		velocity = _knockback_velocity
		move_and_slide()
		if _knockback_timer <= 0.0:
			is_knocked_back = false
			_knockback_velocity = Vector2.ZERO


func _play_damage_blink() -> void:
	for slot in _equipped_modules:
		if (_equipped_modules[slot] == null):
			continue
		_equipped_modules[slot]._animate_blink()


func _on_hitbox_body_entered(body: Node2D) -> void:
	if body is NPC:
		_npc_to_interact = body


func _on_hitbox_body_exited(body: Node2D) -> void:
	if body == _npc_to_interact:
		_npc_to_interact = null


func _on_module_equipped(slot: String, _module: ModuleData) -> void:
	_refresh_module_slot(slot)


func _on_module_unequipped(slot: String) -> void:
	_refresh_module_slot(slot)


func _refresh_all_modules() -> void:
	for slot: String in _equipped_modules:
		_refresh_module_slot(slot)


func _refresh_module_slot(slot: String) -> void:
	if not _equipped_modules.has(slot):
		return
	var old_module := _equipped_modules[slot] as Module
	if old_module != null:
		old_module.on_unequip(self)
		old_module.queue_free()
	var next_module := ModulesInventory.create_equipped_module_instance(slot)
	_equipped_modules[slot] = next_module
	if next_module != null:
		add_child(next_module)
		next_module.on_equip(self)
		_apply_quadrant_z_order()
		sync_module_to_locomotion(next_module)


func take_damage(damage: int, attacker_position: Vector2 = Vector2.ZERO, knockback_force: float = 0.0) -> void:
	if _hit_invulnerability > 0.0:
		return
	_hit_invulnerability = HIT_INVULNERABILITY_DURATION
	_time_since_damage = 0.0
	_health -= damage
	# Notify listeners (HUD)
	emit_signal("health_changed", _health, max_health)
	_play_damage_blink()
	if attacker_position != Vector2.ZERO:
		var dir := (global_position - attacker_position).normalized()
		apply_knockback(dir * knockback_force)
	if _health <= 0:
		queue_free()


func apply_knockback(knockback_velocity: Vector2) -> void:
	_knockback_velocity = knockback_velocity
	_knockback_timer = KNOCKBACK_DURATION
	is_knocked_back = true


func get_facing_quadrant() -> String:
	return _facing_quadrant


func quadrant_from_vector(dir: Vector2) -> String:
	var h := _facing_h
	if dir.x < -0.15:
		h = "left"
	elif dir.x > 0.15:
		h = "right"
	var v := "up" if dir.y < -0.25 else "down"
	if v == "up":
		return "up_left" if h == "left" else "up_right"
	return h


func set_facing_from_vector(dir: Vector2) -> String:
	if dir == Vector2.ZERO:
		return _facing_quadrant
	var q := quadrant_from_vector(dir)
	_facing_h = "left" if q.ends_with("left") else "right"
	_facing_v = "up" if q.begins_with("up_") else "down"
	if _facing_quadrant != q:
		_facing_quadrant = q
		_apply_quadrant_z_order()
		_sync_all_modules()
	return _facing_quadrant


func update_animation(move_dir: Vector2, is_dashing: bool = false, speed_ratio: float = 1.0) -> void:
	if move_dir != Vector2.ZERO:
		if move_dir.x < -0.05:
			_facing_h = "left"
		elif move_dir.x > 0.05:
			_facing_h = "right"

		if move_dir.y < -0.05:
			_facing_v = "up"
		elif move_dir.y > 0.05:
			_facing_v = "down"
		else:
			# Pure horizontal movement shows front 3/4 view so visor & 'IV' emblem stay visible
			_facing_v = "down"

	var next_quadrant := ("up_" + _facing_h) if _facing_v == "up" else _facing_h
	var next_state := "dash" if is_dashing else ("walk" if move_dir != Vector2.ZERO else "idle")
	var next_speed := clampf(speed_ratio, 0.78, 1.35) if next_state == "walk" else 1.0

	var changed := (next_quadrant != _facing_quadrant) or (next_state != _locomotion_state)
	_facing_quadrant = next_quadrant
	_locomotion_state = next_state
	_locomotion_speed_scale = next_speed

	if changed:
		_apply_quadrant_z_order()
	_sync_all_modules()


func _get_locomotion_anim_name() -> String:
	return "%s_%s" % [_locomotion_state, _facing_quadrant]


func _apply_quadrant_z_order() -> void:
	# All module z_index values stay >= 1 so they always render above DropShadow (0) and IsoTiles (-1).
	var left_facing := _facing_quadrant.ends_with("left")
	var z_map := {
		"right_arm":  1 if left_facing else 4,
		"legs":       2,
		"brain_chip": 3,
		"left_arm":   4 if left_facing else 1,
	}
	for slot: String in z_map:
		var mod := _equipped_modules.get(slot, null) as Module
		if mod != null:
			mod.z_index = z_map[slot]


func _find_reference_clock(target_anim: String) -> Dictionary:
	for slot: String in ["legs", "brain_chip", "left_arm", "right_arm"]:
		var mod := _equipped_modules.get(slot, null) as Module
		if mod == null or mod.is_playing_action_animation():
			continue
		var sp := mod.get_sprite()
		if sp != null and sp.animation == target_anim and sp.is_playing():
			return {"frame": sp.frame, "progress": sp.frame_progress}
	return {}


func _sync_all_modules() -> void:
	var target_anim := _get_locomotion_anim_name()
	var clock := _find_reference_clock(target_anim)
	var ref_frame: int = clock.get("frame", 0)
	var ref_prog: float = clock.get("progress", 0.0)
	var has_clock := not clock.is_empty()

	for slot: String in _equipped_modules:
		var mod := _equipped_modules[slot] as Module
		if mod == null:
			continue
		var sp := mod.get_sprite()
		var was_same := (sp != null and sp.animation == target_anim and sp.is_playing() and not mod.is_playing_action_animation())
		mod.apply_locomotion_animation(target_anim, _facing_quadrant, _locomotion_speed_scale)
		if not was_same and not mod.is_playing_action_animation() and sp != null and sp.animation == target_anim:
			if has_clock:
				sp.set_frame_and_progress(ref_frame, ref_prog)
			else:
				has_clock = true
				ref_frame = sp.frame
				ref_prog = sp.frame_progress


func sync_module_to_locomotion(mod: Module) -> void:
	if mod == null:
		return
	var target_anim := _get_locomotion_anim_name()
	var clock := _find_reference_clock(target_anim)
	mod.apply_locomotion_animation(target_anim, _facing_quadrant, _locomotion_speed_scale)
	var sp := mod.get_sprite()
	if sp != null and sp.animation == target_anim and not clock.is_empty():
		sp.set_frame_and_progress(clock["frame"], clock["progress"])


func _update_dynamic_shadow_and_trail(delta: float) -> void:
	# Subtle ground shadow response matching stride bounce & dash height
	if _shadow != null:
		var legs_mod := _equipped_modules.get("legs", null) as Module
		var scale_factor := 1.0
		if _locomotion_state == "dash":
			scale_factor = 0.88
		elif _locomotion_state == "walk" and legs_mod != null and legs_mod.get_sprite() != null:
			var f := legs_mod.get_sprite().frame % 4
			# f==1: down contact (slightly wider shadow), f==3: aerial drive (slightly tighter shadow)
			if f == 1:
				scale_factor = 1.06
			elif f == 3:
				scale_factor = 0.90
		_shadow.radii = SHADOW_BASE_RADII * scale_factor

	# Spawn crisp pixel-art dash afterimages while dashing
	if _locomotion_state == "dash":
		_dash_ghost_timer -= delta
		if _dash_ghost_timer <= 0.0:
			_dash_ghost_timer = DASH_GHOST_INTERVAL
			_spawn_dash_afterimage()
	else:
		_dash_ghost_timer = 0.0


func _spawn_dash_afterimage() -> void:
	var host := get_parent()
	if host == null:
		return

	var ghost_root := Node2D.new()
	ghost_root.global_position = global_position
	ghost_root.global_scale = global_scale
	ghost_root.modulate = DASH_GHOST_COLOR

	var left_facing := _facing_quadrant.ends_with("left")
	var ordered_slots: Array[String] = (
		["right_arm", "legs", "brain_chip", "left_arm"]
		if left_facing
		else ["left_arm", "legs", "brain_chip", "right_arm"]
	)

	var added := 0
	for slot: String in ordered_slots:
		var mod := _equipped_modules.get(slot, null) as Module
		if mod == null:
			continue
		var sp := mod.get_sprite()
		if sp == null or sp.sprite_frames == null:
			continue
		var tex := sp.sprite_frames.get_frame_texture(sp.animation, sp.frame)
		if tex == null:
			continue
		var snap := Sprite2D.new()
		snap.texture = tex
		snap.position = sp.position
		snap.offset = sp.offset
		snap.scale = sp.scale
		snap.flip_h = sp.flip_h
		ghost_root.add_child(snap)
		added += 1

	if added == 0:
		ghost_root.queue_free()
		return

	host.add_child(ghost_root)
	var tw := ghost_root.create_tween()
	tw.tween_property(ghost_root, "modulate:a", 0.0, DASH_GHOST_LIFETIME)
	tw.tween_callback(ghost_root.queue_free)
