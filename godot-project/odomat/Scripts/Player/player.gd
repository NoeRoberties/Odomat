class_name Player

extends CharacterBody2D

signal health_changed
## Health actually lost, after blocks.
signal damage_taken(amount: int)
## Health actually removed from an enemy.
signal damage_dealt(amount: int)

@export var max_health: int = 100

var _npc_to_interact: NPC = null
var _equipped_modules: Dictionary = {
	"right_arm":  null,
	"left_arm":   null,
	"legs":       null,
	"brain_chip": null,
	"core":       null,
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

var knockback_multiplier: float = 1.0
var is_knocked_back := false
var _knockback_velocity := Vector2.ZERO
var _knockback_timer := 0.0
const KNOCKBACK_DURATION := 0.18
var hud_scene: PackedScene = preload("res://Scenes/HUD/PlayerTemperature.tscn")

func _ready() -> void:
	ModulesInventory.module_equipped.connect(_on_module_equipped)
	ModulesInventory.module_unequipped.connect(_on_module_unequipped)
	_refresh_all_modules()
	DropShadow.attach(self, Vector2(0.0, 27.0), Vector2(18.0, 7.5))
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
	_update_body_visibility()


## The core replaces the default head and chest, which are drawn by the brain chip.
func _update_body_visibility() -> void:
	var default_body: Node = _equipped_modules["brain_chip"]
	if default_body != null:
		(default_body as Node2D).visible = _equipped_modules["core"] == null


## Changes the maximum health while keeping the same health percentage.
func set_max_health(value: int) -> void:
	_health = ceili(float(_health) * value / max_health)
	max_health = value
	health_changed.emit(_health, max_health)


## Called by the enemies (through the "player" group) when they lose health.
func on_damage_dealt(amount: int) -> void:
	damage_dealt.emit(amount)


func take_damage(
	damage: int,
	attacker_position: Vector2 = Vector2.ZERO,
	knockback_force: float = 0.0,
	attacker: Node = null
) -> void:
	if _hit_invulnerability > 0.0:
		return
	_hit_invulnerability = HIT_INVULNERABILITY_DURATION
	_time_since_damage = 0.0
	var received := damage
	for module: Module in _equipped_modules.values():
		if module != null:
			received = module.filter_damage(received, attacker_position, attacker)
	var blocked := received < damage

	_health -= received
	damage_taken.emit(received)
	# Notify listeners (HUD)
	emit_signal("health_changed", _health, max_health)
	if not blocked:
		_play_damage_blink()
	if attacker_position != Vector2.ZERO and not blocked:
		var dir := (global_position - attacker_position).normalized()
		apply_knockback(dir * knockback_force)
	if _health <= 0:
		queue_free()


func apply_knockback(knockback_velocity: Vector2) -> void:
	_knockback_velocity = knockback_velocity * knockback_multiplier
	_knockback_timer = KNOCKBACK_DURATION
	is_knocked_back = true


func update_animation(move_dir: Vector2) -> void:
	for slot in _equipped_modules:
		if _equipped_modules[slot] != null:
			_equipped_modules[slot].update_animation(move_dir)
