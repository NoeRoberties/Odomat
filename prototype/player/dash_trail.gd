## Traînée lumineuse laissée par le dash : un ruban toujours tourné vers la caméra.
class_name DashTrail
extends MeshInstance3D

@export var player: Player
@export var color := Color(0.72, 0.3, 1.0, 0.55)
## Durée de vie de la traînée, en secondes.
@export var lifetime := 0.35
@export var width := 0.9
## Hauteur du ruban par rapport aux pieds du robot.
@export var height := 0.85

## Du plus ancien au plus récent.
var _points: Array[Vector3] = []
var _ages: Array[float] = []
## 1 pendant un dash, 0 sinon : sépare deux dashs rapprochés.
var _strengths: Array[float] = []
var _ribbon := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _ribbon
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material_override = material


func is_showing() -> bool:
	return _strengths.has(1.0)


func _physics_process(delta: float) -> void:
	for index in _ages.size():
		_ages[index] += delta
	while not _ages.is_empty() and _ages[0] > lifetime:
		_points.pop_front()
		_ages.pop_front()
		_strengths.pop_front()
	_points.append(player.global_position + Vector3.UP * height * player.size)
	_ages.append(0.0)
	_strengths.append(1.0 if player.dash.is_dashing() else 0.0)


func _process(_delta: float) -> void:
	_ribbon.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if camera == null or _points.size() < 2 or not is_showing():
		return
	var first := _strengths.find(1.0)
	var last := _strengths.rfind(1.0)
	# Deux bandes, du centre vers chaque bord, qui s'estompent sur les côtés.
	for side: float in [-1.0, 1.0]:
		_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var across := Vector3.ZERO
		for index in _points.size():
			var point := _points[index]
			var tangent := _points[mini(index + 1, _points.size() - 1)] - _points[maxi(index - 1, 0)]
			var direction := tangent.cross(camera.global_position - point)
			if direction.length_squared() > 0.0001:
				across = direction.normalized()
			# S'estompe avec le temps, et s'affine vers la queue.
			var taper := clampf(float(index - first) / maxi(last - first, 1), 0.0, 1.0)
			var life := (1.0 - _ages[index] / lifetime) * taper
			var center_color := Color(color, color.a * life * _strengths[index])
			_ribbon.surface_set_color(center_color)
			_ribbon.surface_add_vertex(point)
			_ribbon.surface_set_color(Color(color, 0.0))
			_ribbon.surface_add_vertex(point + across * side * width * player.size * 0.5 * (0.15 + 0.85 * life))
		_ribbon.surface_end()
