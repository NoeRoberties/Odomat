## Affiche les formes de collision d'une zone quand DevTools.show_hitboxes est actif.
class_name DebugShape
extends RefCounted


static func attach(area: Area3D, color: Color) -> Array[MeshInstance3D]:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var meshes: Array[MeshInstance3D] = []
	for child in area.get_children():
		var collision := child as CollisionShape3D
		if collision == null or collision.shape == null:
			continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = _solid_mesh(collision.shape)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visible = DevTools.show_hitboxes
		collision.add_child(mesh)
		# Une forme propre à sa scène peut être redimensionnée en jeu (ultime, onde de choc).
		if collision.shape.resource_local_to_scene:
			collision.shape.changed.connect(func() -> void: mesh.mesh = _solid_mesh(collision.shape))
		meshes.append(mesh)

	var refresh := func() -> void:
		for mesh in meshes:
			mesh.visible = DevTools.show_hitboxes
	DevTools.changed.connect(refresh)
	area.tree_exiting.connect(func() -> void:
		if DevTools.changed.is_connected(refresh):
			DevTools.changed.disconnect(refresh))
	return meshes


static func _solid_mesh(shape: Shape3D) -> Mesh:
	if shape is BoxShape3D:
		var box := BoxMesh.new()
		box.size = shape.size
		return box
	if shape is SphereShape3D:
		var sphere := SphereMesh.new()
		sphere.radius = shape.radius
		sphere.height = shape.radius * 2.0
		return sphere
	if shape is CapsuleShape3D:
		var capsule := CapsuleMesh.new()
		capsule.radius = shape.radius
		capsule.height = shape.height
		return capsule
	if shape is CylinderShape3D:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = shape.radius
		cylinder.bottom_radius = shape.radius
		cylinder.height = shape.height
		return cylinder
	return shape.get_debug_mesh()
