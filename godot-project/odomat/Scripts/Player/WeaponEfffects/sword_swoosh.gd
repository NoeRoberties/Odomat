extends Node2D
## Procedural sword slash: a thick crescent whose head races along an arc while
## its tail chases it, drawn in additive layers (glow, body, white-hot edge).

const STEP_ROTATION_OFFSET: Array[float] = [0.0, -PI / 2.0, -PI / 2.0, -PI / 2.0]
const STEP_MIRRORED: Array[bool] = [false, false, true, false]
## Local axis pointing away from the player for each combo step (matches the hit shapes).
const STEP_OUTWARD: Array[Vector2] = [Vector2.LEFT, Vector2.UP, Vector2.UP, Vector2.UP]

# --- Shape ---
const SEGMENTS: int = 32
const RADIUS: float = 46.0
const STRONG_RADIUS: float = 52.0
const CENTER_DIST: float = 30.0
const HALF_ARC: float = deg_to_rad(78.0)
const STRONG_HALF_ARC: float = deg_to_rad(105.0)
const THICKNESS: float = 18.0
const STRONG_THICKNESS: float = 25.0

# --- Timing ---
const SWEEP_DURATION: float = 0.10
const STRONG_SWEEP_DURATION: float = 0.15
const FADE_DURATION: float = 0.13
const STRONG_FADE_DURATION: float = 0.22
const TAIL_DELAY: float = 0.35 ## fraction of the sweep before the tail starts chasing
const ECHO_DELAY: float = 0.045

# --- Colors (additive) ---
const GLOW_COLOR: Color = Color(0.9, 0.25, 1.0, 0.7)
const FAN_COLOR: Color = Color(0.8, 0.3, 1.0, 0.15)
const BODY_COLOR: Color = Color(1.0, 0.35, 0.85, 0.95)
const CORE_COLOR: Color = Color(1.0, 0.95, 1.0, 1.0)
const ECHO_COLOR: Color = Color(1.0, 0.75, 0.3, 0.8)

# --- Impact feedback ---
const HITSTOP_DURATION: float = 0.045
const STRONG_HITSTOP_DURATION: float = 0.11
const HITSTOP_TIME_SCALE: float = 0.05
const SHAKE_STRENGTH: float = 3.0
const STRONG_SHAKE_STRENGTH: float = 9.0
const SHAKE_DURATION: float = 0.12
const STRONG_SHAKE_DURATION: float = 0.22

static var _hitstop_end_ms: int = 0

var _damage = 0.0
var _attack_position: Vector2
var _knockback_force: float = 0.0
var _is_strong := false
var _has_hit := false
var _started := false

var _t := 0.0
var _out := Vector2.LEFT
var _radius := RADIUS
var _half_arc := HALF_ARC
var _thickness := THICKNESS
var _sweep := SWEEP_DURATION
var _fade := FADE_DURATION
var _trail: CPUParticles2D

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _shapes: Array[CollisionShape2D] = [
	$Area2D/Hit1Shape,
	$Area2D/Hit2Shape,
	$Area2D/Hit3Shape,
	$Area2D/Hit4Shape,
]


func trigger_hit(damage: float, attack_position: Vector2, knockback_force: float, combo_step: int = 0, is_strong: bool = false) -> void:
	_damage = damage
	_attack_position = attack_position
	_knockback_force = knockback_force
	_is_strong = is_strong

	var step := clampi(combo_step, 0, _shapes.size() - 1)
	rotation += STEP_ROTATION_OFFSET[step]
	if STEP_MIRRORED[step]:
		scale.x = -scale.x
	for i in _shapes.size():
		_shapes[i].disabled = i != step

	_out = STEP_OUTWARD[step]
	_radius = STRONG_RADIUS if is_strong else RADIUS
	_half_arc = STRONG_HALF_ARC if is_strong else HALF_ARC
	_thickness = STRONG_THICKNESS if is_strong else THICKNESS
	_sweep = STRONG_SWEEP_DURATION if is_strong else SWEEP_DURATION
	_fade = STRONG_FADE_DURATION if is_strong else FADE_DURATION

	_sprite.visible = false
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	_trail = _make_trail()
	add_child(_trail)
	_trail.position = _arc_point(0.0, _radius)
	_trail.emitting = true
	_started = true
	queue_redraw()


func _process(delta: float) -> void:
	if not _started:
		return
	_t += delta
	var head := _head_at(_t)
	if _trail:
		_trail.position = _arc_point(head, _radius + _thickness * 0.2)
		if head >= 1.0:
			_trail.emitting = false
	var total := _sweep + _fade + (ECHO_DELAY if _is_strong else 0.0)
	if _t >= total + 0.3:
		queue_free()
	queue_redraw()


# --- Arc math -------------------------------------------------------------

func _arc_point(u: float, r: float) -> Vector2:
	var a := lerpf(-_half_arc, _half_arc, u)
	return -_out * CENTER_DIST + _out.rotated(a) * r


func _head_at(t: float) -> float:
	var x := clampf(t / _sweep, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


func _tail_at(t: float) -> float:
	var start := _sweep * TAIL_DELAY
	var x := clampf((t - start) / (_sweep - start + _fade), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


# --- Drawing --------------------------------------------------------------

func _draw() -> void:
	if not _started:
		return
	var fade_alpha := 1.0
	var fade_t := _t - _sweep
	if fade_t > 0.0:
		fade_alpha = clampf(1.0 - fade_t / _fade, 0.0, 1.0)
	var flash := clampf(1.0 - _t / (_sweep * 0.8), 0.0, 1.0)

	if _is_strong:
		var et := _t - ECHO_DELAY
		if et > 0.0:
			var echo_alpha := clampf(1.0 - maxf(et - _sweep, 0.0) / _fade, 0.0, 1.0)
			_draw_slash(_tail_at(et), _head_at(et), _radius * 1.22, _thickness * 0.55,
				ECHO_COLOR, ECHO_COLOR, echo_alpha * 0.8, 0.0)

	_draw_slash(_tail_at(_t), _head_at(_t), _radius, _thickness,
		GLOW_COLOR, BODY_COLOR, fade_alpha, flash)

	# Small white-hot tip while sweeping.
	var head := _head_at(_t)
	if head < 1.0:
		draw_circle(_arc_point(head, _radius), _thickness * 0.18, CORE_COLOR)


func _draw_slash(u0: float, u1: float, radius: float, thickness: float,
		glow: Color, body: Color, alpha: float, flash: float) -> void:
	if u1 - u0 < 0.005 or alpha <= 0.0:
		return
	var body_col := body.lerp(CORE_COLOR, flash)
	var clear := Color(glow, 0.0)
	# The swept fan collapses into a radial streak as the arc closes: fade it with the span.
	var fan_k := clampf((u1 - u0) / 0.35, 0.0, 1.0)
	fan_k *= fan_k
	# Thin the blade too, so the last sliver stays a sliver along the arc
	# instead of turning into a short radial streak.
	var width_k := clampf((u1 - u0) / 0.3, 0.0, 1.0)
	var prev := {}
	for i in SEGMENTS + 1:
		var s := float(i) / SEGMENTS
		var u := lerpf(u0, u1, s)
		# Fat just behind the head, pointed at both ends.
		var w := thickness * width_k * sin(PI * pow(s, 1.6))
		var a := alpha * pow(s, 0.7)
		var cur := {
			"fan_in": _arc_point(u, radius * 0.45),
			"glow_out": _arc_point(u, radius + w * 1.1),
			"mid": _arc_point(u, radius - w * 0.2),
			"glow_in": _arc_point(u, radius - w * 1.8),
			"out": _arc_point(u, radius + w * 0.3),
			"in": _arc_point(u, radius - w * 0.7),
			"core_in": _arc_point(u, radius - w * 0.1),
			"a": a,
		}
		if i > 0:
			var pa: float = prev.a
			# Faint swept "wind" filling the area behind the blade.
			var fan_p := Color(FAN_COLOR, FAN_COLOR.a * pa * fan_k)
			var fan_c := Color(FAN_COLOR, FAN_COLOR.a * a * fan_k)
			_quad(prev.fan_in, cur.fan_in, cur.glow_in, prev.glow_in,
				Color(FAN_COLOR, 0.0), Color(FAN_COLOR, 0.0), fan_c, fan_p)
			# Soft glow fading out on both sides of the blade.
			var gp := Color(glow, glow.a * pa)
			var gc := Color(glow, glow.a * a)
			_quad(prev.mid, cur.mid, cur.glow_out, prev.glow_out, gp, gc, clear, clear)
			_quad(prev.mid, cur.mid, cur.glow_in, prev.glow_in, gp, gc, clear, clear)
			# Blade body and white-hot leading edge.
			var bp := Color(body_col, body_col.a * pa)
			var bc := Color(body_col, body_col.a * a)
			_quad(prev.out, cur.out, cur["in"], prev["in"], bp, bc, bc, bp)
			_quad(prev.out, cur.out, cur.core_in, prev.core_in,
				Color(CORE_COLOR, pa), Color(CORE_COLOR, a), Color(CORE_COLOR, a), Color(CORE_COLOR, pa))
		prev = cur


func _quad(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
		c0: Color, c1: Color, c2: Color, c3: Color) -> void:
	draw_polygon(PackedVector2Array([p0, p1, p2, p3]), PackedColorArray([c0, c1, c2, c3]))


# --- Particles ------------------------------------------------------------

func _additive() -> CanvasItemMaterial:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return mat


func _make_trail() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.local_coords = false
	p.material = _additive()
	p.amount = 28 if _is_strong else 18
	p.lifetime = 0.3
	p.direction = _out
	p.spread = 120.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 110.0
	p.damping_min = 150.0
	p.damping_max = 300.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	ramp.set_color(1, Color(0.9, 0.2, 1.0, 0.0))
	p.color_ramp = ramp
	return p


# --- Impact ---------------------------------------------------------------

func _on_area_2d_body_entered(body) -> void:
	if body.is_in_group("enemies") and body.has_method("take_damage"):
		body.take_damage(_damage, _attack_position, _knockback_force)
		_on_impact(body)


func _on_impact(body: Node2D) -> void:
	var impact_dir := (body.global_position - _attack_position).normalized()
	_spawn_sparks(body.global_position - impact_dir * 10.0, impact_dir)
	# Only one freeze/shake per swing, even when hitting a group.
	if _has_hit:
		return
	_has_hit = true
	_hit_stop(STRONG_HITSTOP_DURATION if _is_strong else HITSTOP_DURATION)
	_shake_camera(
		STRONG_SHAKE_STRENGTH if _is_strong else SHAKE_STRENGTH,
		STRONG_SHAKE_DURATION if _is_strong else SHAKE_DURATION
	)


func _spawn_sparks(at: Vector2, dir: Vector2) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var sparks := CPUParticles2D.new()
	sparks.material = _additive()
	sparks.one_shot = true
	sparks.emitting = false
	sparks.amount = 18 if _is_strong else 10
	sparks.lifetime = 0.3
	sparks.explosiveness = 1.0
	sparks.direction = dir
	sparks.spread = 60.0
	sparks.gravity = Vector2.ZERO
	sparks.initial_velocity_min = 150.0
	sparks.initial_velocity_max = 340.0 if _is_strong else 250.0
	sparks.damping_min = 500.0
	sparks.damping_max = 800.0
	sparks.scale_amount_min = 2.0
	sparks.scale_amount_max = 4.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	ramp.set_color(1, Color(1.0, 0.3, 0.9, 0.0))
	sparks.color_ramp = ramp
	sparks.z_index = 10
	parent.add_child(sparks)
	sparks.global_position = at
	sparks.emitting = true
	sparks.get_tree().create_timer(sparks.lifetime + 0.2, true, false, true).timeout.connect(sparks.queue_free)


func _hit_stop(duration: float) -> void:
	var now := Time.get_ticks_msec()
	_hitstop_end_ms = maxi(_hitstop_end_ms, now + int(duration * 1000.0))
	Engine.time_scale = HITSTOP_TIME_SCALE
	get_tree().create_timer(duration, true, false, true).timeout.connect(_release_hit_stop)


static func _release_hit_stop() -> void:
	if Time.get_ticks_msec() >= _hitstop_end_ms - 2:
		Engine.time_scale = 1.0


func _shake_camera(strength: float, duration: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var steps := 6
	var t := cam.create_tween()
	t.set_ignore_time_scale(true)
	for i in steps:
		var falloff := 1.0 - float(i) / steps
		var off := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength * falloff
		t.tween_property(cam, "offset", off, duration / (steps + 1))
	t.tween_property(cam, "offset", Vector2.ZERO, duration / (steps + 1))
