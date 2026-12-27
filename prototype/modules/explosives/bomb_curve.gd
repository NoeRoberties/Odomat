## Trajectoire de la bombe affichée pendant la visée : un ruban en pointillés face à la caméra.
class_name BombCurve
extends MeshInstance3D

@export var color := Color(1.0, 0.6, 0.2, 0.9)
@export var width := 0.12
@export var dashes := 14
## Part de chaque tiret qui est dessinée, le reste étant vide.
@export_range(0.1, 1.0, 0.05) var dash_fill := 0.6

const STEPS_PER_DASH := 3

var _ribbon := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _ribbon
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	material_override = material


func draw_arc(start: Vector3, target: Vector3, height: float) -> void:
	_ribbon.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	visible = camera != null
	if not visible:
		return
	for dash in dashes:
		_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for step in STEPS_PER_DASH + 1:
			# Le dernier tiret finit exactement au point d'impact.
			var progress := (dash + dash_fill * step / STEPS_PER_DASH) / (dashes - 1 + dash_fill)
			var point := Bomb.arc_point(start, target, height, progress)
			var tangent := Bomb.arc_point(start, target, height, progress + 0.01) - point
			var across := tangent.cross(camera.global_position - point).normalized() * width * 0.5
			_ribbon.surface_add_vertex(point - across)
			_ribbon.surface_add_vertex(point + across)
		_ribbon.surface_end()
