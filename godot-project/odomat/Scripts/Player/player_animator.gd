class_name PlayerAnimator
extends Node2D

## Procedural animation layer for the modular player.
##
## Every equipped module (legs, arms, brain chip) is a Node2D child of the Player.
## Each frame this node computes a small pose (offset / rotation / squash) for every
## slot and applies it on top of the module's base transform, so the frame-by-frame
## sprites get: a walk bob synced to the distance travelled, an idle breathing loop,
## a lean in the movement direction, springy squash & stretch on start / stop / dash / hit,
## dash afterimages and dust puffs at the feet.

## Point (in player space) the body pivots around: the feet, where the drop shadow is.
@export var feet_position: Vector2 = Vector2(0.0, 27.0)
## Reference speed (the walk speed of the legs module).
@export var walk_speed: float = 150.0

@export_group("Walk")
## Distance (px) covered by one step: one bob up-and-down.
@export var stride_length: float = 34.0
@export var bob_height: float = 2.0
## Max lean angle (degrees) when moving horizontally at walk speed.
@export var lean_degrees: float = 5.0
@export var arm_swing_degrees: float = 6.0
## Sprite animation speed multiplier at walk speed (sprite frames run at 5 fps).
@export var walk_anim_speed_scale: float = 1.6

@export_group("Idle")
@export var breath_speed: float = 2.4
@export var breath_amount: float = 0.025

@export_group("Squash & stretch")
@export var spring_stiffness: float = 420.0
@export var spring_damping: float = 16.0
@export var start_stretch: Vector2 = Vector2(0.93, 1.07)
@export var stop_squash: Vector2 = Vector2(1.08, 0.93)
@export var dash_stretch: float = 0.24
@export var hit_squash: Vector2 = Vector2(1.18, 0.84)

@export_group("Dash afterimages")
@export var ghost_interval: float = 0.035
@export var ghost_lifetime: float = 0.22
@export var ghost_color: Color = Color(0.55, 0.85, 1.0, 0.55)

## Per-slot weights: [bob, lean, swing, squash]. Legs stay planted, the upper body moves most.
const SLOT_WEIGHTS: Dictionary = {
	"legs":       [0.0, 0.35, 0.0, 1.0],
	"brain_chip": [1.0, 1.0, 0.0, 1.0],
	"left_arm":   [1.15, 1.0, 1.0, 1.0],
	"right_arm":  [1.15, 1.0, -1.0, 1.0],
}
const MOVE_THRESHOLD: float = 12.0
const META_BASE_TRANSFORM := &"_anim_base_transform"
## Afterimages are y-sorted this many pixels "above" the player so that, in a y-sorted
## world, they always draw behind the player whatever the dash direction.
const GHOST_SORT_BIAS: float = 48.0

var _player: Player
var _step_phase: float = 0.0
var _idle_time: float = 0.0
var _moving: bool = false
var _move_blend: float = 0.0
var _lean: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _squash_velocity: Vector2 = Vector2.ZERO
var _dash_time_left: float = 0.0
var _ghost_timer: float = 0.0
var _dust: CPUParticles2D


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		push_warning("PlayerAnimator must be a direct child of the Player.")
		set_process(false)
		return
	_player.dashed.connect(_on_player_dashed)
	_player.hurt.connect(_on_player_hurt)
	_dust = _create_dust()
	add_child(_dust)


func _process(delta: float) -> void:
	var velocity := _player.velocity
	var speed := velocity.length()
	var speed_ratio := clampf(speed / walk_speed, 0.0, 2.5)

	_update_locomotion_state(speed, delta)
	_update_squash_spring(delta)

	var target_lean := clampf(velocity.x / walk_speed, -1.5, 1.5) * deg_to_rad(lean_degrees)
	_lean = lerpf(_lean, target_lean, 1.0 - exp(-12.0 * delta))

	_step_phase = fmod(_step_phase + speed * delta / stride_length * PI, TAU)
	_idle_time += delta

	var walk_blend := _move_blend * minf(speed_ratio, 1.0)
	for slot: String in _player._equipped_modules:
		var module := _player._equipped_modules[slot] as Node2D
		if module == null:
			continue
		_apply_pose(module, slot, walk_blend)
		_update_sprite_speed(module, speed_ratio)

	_update_dash_effects(delta)
	_dust.emitting = _moving and speed > walk_speed * 0.6
	_dust.direction = -velocity.normalized() if speed > 1.0 else Vector2.UP


func _update_locomotion_state(speed: float, delta: float) -> void:
	var now_moving := speed > MOVE_THRESHOLD
	if now_moving and not _moving:
		_kick_squash(start_stretch)
		_step_phase = 0.0
	elif not now_moving and _moving and _dash_time_left <= 0.0:
		_kick_squash(stop_squash)
		_idle_time = 0.0
	_moving = now_moving
	_move_blend = move_toward(_move_blend, 1.0 if _moving else 0.0, delta * 6.0)


func _update_squash_spring(delta: float) -> void:
	var accel := (Vector2.ONE - _squash) * spring_stiffness - _squash_velocity * spring_damping
	_squash_velocity += accel * delta
	_squash += _squash_velocity * delta
	_squash = _squash.clamp(Vector2(0.6, 0.6), Vector2(1.5, 1.5))


func _kick_squash(target: Vector2) -> void:
	_squash = target
	_squash_velocity = Vector2.ZERO


func _apply_pose(module: Node2D, slot: String, walk_blend: float) -> void:
	if not module.has_meta(META_BASE_TRANSFORM):
		module.set_meta(META_BASE_TRANSFORM, module.transform)
	var base: Transform2D = module.get_meta(META_BASE_TRANSFORM)
	var weights: Array = SLOT_WEIGHTS.get(slot, [1.0, 1.0, 0.0, 1.0])

	# Walk: two bobs per cycle (one per foot), arms swing in opposition.
	var bob := -absf(sin(_step_phase)) * bob_height * walk_blend * float(weights[0])
	var swing := sin(_step_phase) * deg_to_rad(arm_swing_degrees) * walk_blend * float(weights[2])

	# Idle: slow breathing on the upper body, fading out while walking.
	var breath := sin(_idle_time * breath_speed) * breath_amount * (1.0 - _move_blend)
	var breath_scale := Vector2(1.0 - breath * 0.4, 1.0 + breath) if weights[0] > 0.0 else Vector2.ONE

	var squash_weight := float(weights[3])
	var squash := Vector2.ONE.lerp(_squash, squash_weight) * breath_scale
	var rot := _lean * float(weights[1]) + swing

	# Rotate and scale around the feet so the character stays planted on its shadow.
	var feet := feet_position - base.origin
	var pivot_shift := feet - (feet * squash).rotated(rot)
	var pose := Transform2D(rot, squash, 0.0, pivot_shift + Vector2(0.0, bob))
	module.transform = base * pose

	# Keep the dash gauge readable: cancel the deformation on UI children.
	var ui := module.get_node_or_null("DashUI") as Control
	if ui != null:
		ui.scale = Vector2.ONE / squash
		ui.rotation = -rot


func _update_sprite_speed(module: Node2D, speed_ratio: float) -> void:
	var sprite := module.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if sprite == null:
		return
	if String(sprite.animation).begins_with("attack"):
		sprite.speed_scale = 1.0
		return
	sprite.speed_scale = maxf(0.5, speed_ratio * walk_anim_speed_scale)


func _update_dash_effects(delta: float) -> void:
	if _dash_time_left <= 0.0:
		return
	_dash_time_left -= delta
	_ghost_timer -= delta
	if _ghost_timer <= 0.0:
		_ghost_timer = ghost_interval
		_spawn_afterimage()


func _on_player_dashed(direction: Vector2, duration: float) -> void:
	_dash_time_left = duration
	_ghost_timer = 0.0
	var stretch := Vector2(1.0 + dash_stretch, 1.0 - dash_stretch * 0.75)
	if absf(direction.y) > absf(direction.x):
		stretch = Vector2(1.0 - dash_stretch * 0.75, 1.0 + dash_stretch)
	_kick_squash(stretch)
	_burst_dust(direction)


func _on_player_hurt() -> void:
	_kick_squash(hit_squash)


func _spawn_afterimage() -> void:
	var world := _player.get_parent()
	if world == null:
		return
	for slot: String in _player._equipped_modules:
		var module := _player._equipped_modules[slot] as Node2D
		if module == null:
			continue
		var sprite := module.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
		if sprite == null or sprite.sprite_frames == null or not sprite.visible:
			continue
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture == null:
			continue
		# The holder is what the y-sorted world sorts on; the sprite is offset back in place.
		var holder := Node2D.new()
		holder.z_index = _player.z_index
		holder.modulate = ghost_color
		world.add_child(holder)
		holder.global_position = sprite.global_position - Vector2(0.0, GHOST_SORT_BIAS)
		var ghost := Sprite2D.new()
		ghost.texture = texture
		ghost.centered = sprite.centered
		ghost.offset = sprite.offset
		ghost.flip_h = sprite.flip_h
		ghost.flip_v = sprite.flip_v
		ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(ghost)
		ghost.global_transform = sprite.global_transform
		var tween := holder.create_tween()
		tween.tween_property(holder, "modulate:a", 0.0, ghost_lifetime).set_ease(Tween.EASE_OUT)
		tween.tween_callback(holder.queue_free)


func _burst_dust(direction: Vector2) -> void:
	var burst := _create_dust()
	burst.one_shot = true
	burst.amount = 10
	burst.explosiveness = 0.9
	burst.direction = -direction
	burst.spread = 50.0
	burst.initial_velocity_min = 40.0
	burst.initial_velocity_max = 80.0
	# Child of the animator: drawn with the player, behind the module sprites
	# (particles still live in world space thanks to local_coords = false).
	add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


func _create_dust() -> CPUParticles2D:
	var dust := CPUParticles2D.new()
	dust.name = "Dust"
	dust.position = feet_position
	dust.show_behind_parent = true
	dust.local_coords = false
	dust.emitting = false
	dust.amount = 8
	dust.lifetime = 0.45
	dust.spread = 35.0
	dust.gravity = Vector2(0.0, -18.0)
	dust.initial_velocity_min = 10.0
	dust.initial_velocity_max = 25.0
	dust.damping_min = 20.0
	dust.damping_max = 40.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(8.0, 2.0)
	dust.scale_amount_min = 2.0
	dust.scale_amount_max = 4.0
	var size_curve := Curve.new()
	size_curve.add_point(Vector2(0.0, 0.6))
	size_curve.add_point(Vector2(0.3, 1.0))
	size_curve.add_point(Vector2(1.0, 0.2))
	dust.scale_amount_curve = size_curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.85, 0.82, 0.78, 0.55))
	ramp.set_color(1, Color(0.85, 0.82, 0.78, 0.0))
	dust.color_ramp = ramp
	return dust
