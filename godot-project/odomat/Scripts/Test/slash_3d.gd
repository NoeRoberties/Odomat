extends MeshInstance3D
## Procedural 3D sword slash: a thick crescent whose head races along an arc
## (in the local XZ plane, facing +Z) while its tail chases it. Drawn in additive
## layers: soft glow, blade body and white-hot leading edge, plus a faint swept fan.
## The mesh is rebuilt every frame, so Engine.time_scale (hit-stop) freezes it too.

const SEGMENTS := 36
const TAIL_DELAY := 0.35  # fraction of the sweep before the tail starts chasing

const GLOW_COLOR := Color(0.9, 0.2, 1.0, 0.75)
const BODY_COLOR := Color(1.0, 0.3, 0.85, 1.0)
const CORE_COLOR := Color(1.0, 0.95, 1.0, 1.0)
const FAN_COLOR := Color(0.8, 0.25, 1.0, 0.18)
const ECHO_COLOR := Color(1.0, 0.7, 0.25, 0.85)
const HDR_BOOST := 1.6  # > 1 so the environment glow blooms the blade

var radius := 1.7
var thickness := 0.4
var half_arc := deg_to_rad(80.0)
var sweep := 0.11
var fade := 0.14
var sweep_dir := 1.0  # -1 sweeps right-to-left
var arc_center := 0.0  # rotates the whole arc around its axis (radians)
var strong := false
var echo_delay := 0.045
## When set, the slash stays glued to this node (position + facing) while it plays,
## so lunges and turns during the swing carry the slash along.
var follow: Node3D
var follow_height := 0.75

var _t := 0.0
var _im := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
var _trail: CPUParticles3D


func _ready() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.no_depth_test = false
	_mat.albedo_color = Color(HDR_BOOST, HDR_BOOST, HDR_BOOST, 1.0)
	_trail = _make_trail()
	add_child(_trail)
	_trail.position = _arc_point(0.0, radius)
	_trail.emitting = true
	_rebuild()


func _process(delta: float) -> void:
	_t += delta
	_follow_target()
	var head := _head_at(_t)
	_trail.position = _arc_point(head, radius + thickness * 0.2)
	if head >= 1.0:
		_trail.emitting = false
	if _t > sweep + fade + echo_delay + 0.35:
		queue_free()
		return
	_rebuild()


func _follow_target() -> void:
	if not is_instance_valid(follow):
		return
	global_position = follow.global_position + Vector3(0, follow_height, 0)
	rotation.y = follow.global_rotation.y


# --- arc math --------------------------------------------------------------

func _arc_point(u: float, r: float) -> Vector3:
	var a := lerpf(-half_arc, half_arc, u) * sweep_dir + arc_center
	return Vector3(sin(a), 0.0, cos(a)) * r


func _head_at(t: float) -> float:
	var x := clampf(t / sweep, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


func _tail_at(t: float) -> float:
	var start := sweep * TAIL_DELAY
	var x := clampf((t - start) / (sweep - start + fade), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


# --- drawing ---------------------------------------------------------------

func _rebuild() -> void:
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	var drew := false
	var fade_alpha := clampf(1.0 - maxf(_t - sweep, 0.0) / fade, 0.0, 1.0)
	var flash := clampf(1.0 - _t / (sweep * 0.8), 0.0, 1.0)
	if strong:
		var et := _t - echo_delay
		if et > 0.0:
			var ea := clampf(1.0 - maxf(et - sweep, 0.0) / fade, 0.0, 1.0)
			drew = _band(_tail_at(et), _head_at(et), radius * 1.2, thickness * 0.55,
				ECHO_COLOR, ECHO_COLOR, ea * 0.8, 0.0, false) or drew
	drew = _band(_tail_at(_t), _head_at(_t), radius, thickness,
		GLOW_COLOR, BODY_COLOR, fade_alpha, flash, true) or drew
	if not drew:
		# ImmediateMesh refuses empty surfaces: emit one invisible triangle.
		for i in 3:
			_im.surface_set_color(Color(0, 0, 0, 0))
			_im.surface_add_vertex(Vector3.ZERO)
	_im.surface_end()


func _band(u0: float, u1: float, r: float, w_max: float, glow: Color, body: Color,
		alpha: float, flash: float, with_fan: bool) -> bool:
	if u1 - u0 < 0.005 or alpha <= 0.0:
		return false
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
		var w := w_max * width_k * sin(PI * pow(s, 1.6))  # fat just behind the head, pointed ends
		var a := alpha * pow(s, 0.7)
		var cur := {
			"fan_in": _arc_point(u, r * 0.4),
			"glow_out": _arc_point(u, r + w * 1.1),
			"mid": _arc_point(u, r - w * 0.2),
			"glow_in": _arc_point(u, r - w * 1.8),
			"out": _arc_point(u, r + w * 0.3),
			"in": _arc_point(u, r - w * 0.7),
			"core_in": _arc_point(u, r - w * 0.1),
			"a": a,
		}
		if i > 0:
			var pa: float = prev.a
			if with_fan:
				_quad(prev.fan_in, cur.fan_in, cur.glow_in, prev.glow_in,
					Color(FAN_COLOR, 0.0), Color(FAN_COLOR, 0.0),
					Color(FAN_COLOR, FAN_COLOR.a * a * fan_k), Color(FAN_COLOR, FAN_COLOR.a * pa * fan_k))
			var gp := Color(glow, glow.a * pa)
			var gc := Color(glow, glow.a * a)
			_quad(prev.mid, cur.mid, cur.glow_out, prev.glow_out, gp, gc, clear, clear)
			_quad(prev.mid, cur.mid, cur.glow_in, prev.glow_in, gp, gc, clear, clear)
			var bp := Color(body_col, body_col.a * pa)
			var bc := Color(body_col, body_col.a * a)
			_quad(prev.out, cur.out, cur["in"], prev["in"], bp, bc, bc, bp)
			_quad(prev.out, cur.out, cur.core_in, prev.core_in,
				Color(CORE_COLOR, pa), Color(CORE_COLOR, a), Color(CORE_COLOR, a), Color(CORE_COLOR, pa))
		prev = cur
	return true


func _quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		c0: Color, c1: Color, c2: Color, c3: Color) -> void:
	for v in [[p0, c0], [p1, c1], [p2, c2], [p0, c0], [p2, c2], [p3, c3]]:
		_im.surface_set_color(v[1])
		_im.surface_add_vertex(v[0])


# --- sparks along the blade tip ----------------------------------------------

func _make_trail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.amount = 40 if strong else 26
	p.lifetime = 0.35
	p.direction = Vector3(0, 0.3, 1)
	p.spread = 70.0
	p.gravity = Vector3(0, -2.0, 0)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 3.0
	p.damping_min = 3.0
	p.damping_max = 6.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	ramp.set_color(1, Color(0.9, 0.2, 1.0, 0.0))
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(2.0, 2.0, 2.0, 1.0)
	quad.material = mat
	p.mesh = quad
	return p
