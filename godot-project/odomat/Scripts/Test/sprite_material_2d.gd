extends RefCounted
## Builds the 2D "sprite" version of a model material (Assets/Shaders/sprite_model_2d.gdshader)
## and swaps model surfaces between it and their original toon material when the display
## switches between the 2D view and the F4 3D comparison.

const SHADER := preload("res://Assets/Shaders/sprite_model_2d.gdshader")


## True for plain opaque lit materials. Glowing (emissive), unshaded and transparent ones
## (visor, eyes, blades, water, glass...) are left untouched.
static func can_convert(src: Material) -> bool:
	var m := src as BaseMaterial3D
	return m != null and not m.emission_enabled \
			and m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
			and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


static func from_standard(src: BaseMaterial3D) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = SHADER
	sm.set_shader_parameter("albedo", src.albedo_color)
	if src.albedo_texture:
		sm.set_shader_parameter("albedo_tex", src.albedo_texture)
		sm.set_shader_parameter("use_tex", true)
	return sm


## swaps: Array of [MeshInstance3D, surface index, 3D material, 2D material]
static func apply(swaps: Array, is_2d: bool) -> void:
	for s in swaps:
		var mi := s[0] as MeshInstance3D
		if is_instance_valid(mi):
			mi.set_surface_override_material(s[1], s[3] if is_2d else s[2])
