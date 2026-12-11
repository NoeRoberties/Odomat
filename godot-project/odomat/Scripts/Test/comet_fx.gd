## Glowing "comet" projectile visual used by the boss: a white-hot core, a shell whose colour
## goes from the centre to the rim (with swirling bands), a soft halo, an ember trail and
## sparks. A palette is [core, mid, rim]; it can be changed on the fly (deflected orb).
extends RefCounted

const INFERNO: Array[Color] = [Color(1.0, 0.95, 0.75), Color(1.0, 0.42, 0.06), Color(0.62, 0.04, 0.22)]
const DEFLECT: Array[Color] = [Color(0.9, 1.0, 1.0), Color(0.2, 0.85, 1.0), Color(0.12, 0.2, 0.9)]
const SUPER: Array[Color] = [Color(1.0, 1.0, 0.85), Color(1.0, 0.8, 0.1), Color(1.0, 0.3, 0.05)]

const SHELL_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec4 inner : source_color = vec4(1.0, 0.9, 0.5, 1.0);
uniform vec4 outer : source_color = vec4(1.0, 0.4, 0.05, 1.0);
uniform vec4 rim : source_color = vec4(0.6, 0.05, 0.4, 1.0);
uniform float boost = 1.25;
void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float swirl = sin(UV.x * 6.2832 * 3.0 + UV.y * 9.0 - TIME * 10.0) * 0.5 + 0.5;
	float swirl2 = sin(UV.x * 6.2832 * 5.0 - UV.y * 6.0 + TIME * 7.0) * 0.5 + 0.5;
	vec3 c = mix(inner.rgb, outer.rgb, smoothstep(0.05, 0.55, f + (swirl - 0.5) * 0.25));
	c = mix(c, rim.rgb, smoothstep(0.5, 0.95, f + (swirl2 - 0.5) * 0.2));
	ALBEDO = c * boost * (0.8 + 0.35 * swirl);
	ALPHA = mix(0.85, 0.6, f);
}
"""

static var _shell_shader: Shader
static var _halo_tex: GradientTexture2D


## Builds the visual (not added to the tree). `size` is the shell radius.
static func build(size: float, palette: Array[Color]) -> Node3D:
	var root := Node3D.new()
	root.name = "Comet"

	if _shell_shader == null:
		_shell_shader = Shader.new()
		_shell_shader.code = SHELL_CODE
	var shell := MeshInstance3D.new()
	shell.name = "Shell"
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	shell.mesh = sm
	shell.material_override = ShaderMaterial.new()
	(shell.material_override as ShaderMaterial).shader = _shell_shader
	shell.scale = Vector3(1.0, 1.0, 1.45)  # stretched backwards (forward is -Z)
	shell.position.z = size * 0.3
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shell)

	var core := MeshInstance3D.new()
	core.name = "Core"
	var cm := SphereMesh.new()
	cm.radius = size * 0.45
	cm.height = size * 0.9
	cm.radial_segments = 12
	cm.rings = 6
	core.mesh = cm
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.material_override = core_mat
	core.position.z = -size * 0.15
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.9))
		g.set_color(1, Color(1, 1, 1, 0.0))
		g.add_point(0.35, Color(1, 1, 1, 0.35))
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(0.5, 0.0)
		_halo_tex.width = 64
		_halo_tex.height = 64
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size * 5.5
	halo.mesh = q
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.no_depth_test = false
	hm.albedo_texture = _halo_tex
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)

	root.add_child(_particles("Trail", size, 48, 0.5, false))
	root.add_child(_particles("Sparks", size, 16, 0.35, true))

	var light := OmniLight3D.new()
	light.name = "Light"
	light.omni_range = size * 9.0
	light.light_energy = 1.2
	root.add_child(light)

	set_palette(root, palette)
	return root


static func _particles(pname: String, size: float, amount: int, life: float, sparks: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = pname
	var m: PrimitiveMesh = SphereMesh.new() if not sparks else BoxMesh.new()
	if sparks:
		(m as BoxMesh).size = Vector3.ONE * size * 0.18
	else:
		(m as SphereMesh).radius = size * 0.7
		(m as SphereMesh).height = size * 1.4
		(m as SphereMesh).radial_segments = 8
		(m as SphereMesh).rings = 4
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.material = pm
	p.mesh = m
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * (0.5 if not sparks else 0.8)
	p.direction = Vector3(0, 0, 1)
	p.spread = 25.0 if not sparks else 180.0
	p.gravity = Vector3(0, 0.6, 0) if not sparks else Vector3(0, -3, 0)
	p.initial_velocity_min = 0.2 if not sparks else 2.0
	p.initial_velocity_max = 0.8 if not sparks else 4.5
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	return p


## Palette = [core, mid, rim].
static func set_palette(root: Node3D, palette: Array[Color]) -> void:
	var shell := root.get_node("Shell") as MeshInstance3D
	var sm := shell.material_override as ShaderMaterial
	sm.set_shader_parameter("inner", palette[0])
	sm.set_shader_parameter("outer", palette[1])
	sm.set_shader_parameter("rim", palette[2])
	var core := root.get_node("Core") as MeshInstance3D
	(core.material_override as StandardMaterial3D).albedo_color = palette[0] * 1.5
	var halo := root.get_node("Halo") as MeshInstance3D
	var h := palette[1].lerp(palette[2], 0.35)
	(halo.material_override as StandardMaterial3D).albedo_color = Color(h.r, h.g, h.b, 0.4)
	var g := Gradient.new()
	g.set_color(0, Color(palette[0], 1.0))
	g.set_color(1, Color(palette[2], 0.0))
	g.add_point(0.25, Color(palette[1], 0.9))
	g.add_point(0.65, Color(palette[2], 0.5))
	(root.get_node("Trail") as CPUParticles3D).color_ramp = g
	var gs := Gradient.new()
	gs.set_color(0, Color(palette[0], 1.0))
	gs.set_color(1, Color(palette[1], 0.0))
	(root.get_node("Sparks") as CPUParticles3D).color_ramp = gs
	(root.get_node("Light") as OmniLight3D).light_color = palette[1]


## Pulsing halo; the tween is bound to the node and dies with it.
static func animate(root: Node3D) -> void:
	var halo := root.get_node("Halo") as Node3D
	var tw := root.create_tween().set_loops()
	tw.tween_property(halo, "scale", Vector3.ONE * 1.25, 0.09)
	tw.tween_property(halo, "scale", Vector3.ONE * 0.9, 0.11)


## End of the projectile: the trail and sparks are left behind to fade out, plus a flash and
## a burst of embers at `pos`. Call before freeing `root`.
static func explode(root: Node3D, game: Node3D, pos: Vector3, palette: Array[Color], big := false) -> void:
	for n in ["Trail", "Sparks"]:
		var p := root.get_node_or_null(n) as CPUParticles3D
		if p:
			p.reparent(game, true)
			p.emitting = false
			game.get_tree().create_timer(p.lifetime + 0.1).timeout.connect(p.queue_free)
	var flash := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 12
	s.rings = 6
	flash.mesh = s
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(palette[1] * 1.8, 0.9)
	flash.material_override = m
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(flash)
	flash.global_position = pos
	flash.scale = Vector3.ONE * 0.3
	var k := 2.0 if big else 1.3
	var tw := flash.create_tween().set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * k, 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(flash.queue_free)
	game._burst(pos, palette[0], 6 if not big else 12, 3.0)
	game._burst(pos, palette[1], 10 if not big else 20, 5.0)
	game._burst(pos, palette[2], 6 if not big else 12, 4.0)
