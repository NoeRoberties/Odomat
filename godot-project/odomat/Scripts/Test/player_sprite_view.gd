extends MeshInstance3D
## Shows the 3D test player as pre-rendered pixel-art sprites (Dead Cells style).
##
## The sprites come from art-sources/player-3d/render_sprites.py: one atlas per module variant,
## action and pass (rows = 8 directions, columns = frames) plus sprites.json. The hidden 3D
## robot keeps running the gameplay (animation tree, bones, hit timings) and casts the shadow;
## this camera-facing quad shows the matching frame, lit by the scene through the baked
## camera-space normal map.

const DIR := "res://Assets/Player/Sprites3D/"
const GHOSTS := 6

var info: Dictionary = {}
var mat: StandardMaterial3D
var cols := 1
var rows := 8
var fps := 24.0
var step := 2
var key := ""
var ghost_pool: Array[MeshInstance3D] = []
var ghost_next := 0

# animation clock, fed by the player script
var cur_action := &""
var cur_t := 0.0


func setup() -> bool:
	var f := FileAccess.open(DIR + "sprites.json", FileAccess.READ)
	if f == null:
		return false
	info = JSON.parse_string(f.get_as_text())
	fps = info.fps
	step = int(info.frame_step)
	rows = info.angles.size()
	var px: float = info.pixel_size
	var q := QuadMesh.new()
	q.size = Vector2(info.cell[0] * px, info.cell[1] * px)
	mesh = q
	mat = StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.normal_enabled = true
	mat.normal_scale = 1.0
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON      # light steps stay crisp, like the pixels
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.roughness = 1.0
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # the hidden 3D robot casts it
	for i in GHOSTS:
		var g := MeshInstance3D.new()
		g.mesh = q
		var gm := StandardMaterial3D.new()
		gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.albedo_color = Color(0.9, 0.25, 0.9, 0.0)
		g.material_override = gm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible = false
		g.top_level = true
		add_child(g)
		ghost_pool.append(g)
	return true


## Picks the atlas cell for `action` at `t` seconds, seen with the given facing (radians,
## relative to the camera: 0 = facing the camera, +PI/2 = facing screen-right).
func show_frame(variant: String, action: StringName, t: float, rel_yaw: float, loop: bool) -> void:
	# Godot's glTF import drops the "-loop" suffix of looping actions ("idle-loop" -> "idle")
	var aname := String(action)
	if not info.actions.has(aname):
		aname += "-loop"
	var a: Dictionary = info.actions.get(aname, {})
	if a.is_empty():
		return
	var k := variant + "/" + aname
	if k != key:
		var d := load(DIR + k + "_diffuse.png") as Texture2D
		var n := load(DIR + k + "_normal.png") as Texture2D
		if d == null:
			return
		key = k
		mat.albedo_texture = d
		mat.normal_texture = n
		cols = int(a.frames)
		mat.uv1_scale = Vector3(1.0 / cols, 1.0 / rows, 1.0)
	var span := float(a.last - a.first + 1)
	var src_frame := t * fps
	src_frame = fposmod(src_frame, span) if loop else clampf(src_frame, 0.0, span - 1.0)
	var col := mini(int(src_frame / step), cols - 1)
	var row := posmod(roundi(rel_yaw / (TAU / rows)), rows)
	mat.uv1_offset = Vector3(float(col) / cols, float(row) / rows, 0.0)


func spawn_ghost() -> void:
	if ghost_pool.is_empty() or mat.albedo_texture == null:
		return
	var g := ghost_pool[ghost_next]
	ghost_next = (ghost_next + 1) % ghost_pool.size()
	var gm := g.material_override as StandardMaterial3D
	gm.albedo_texture = mat.albedo_texture
	gm.uv1_scale = mat.uv1_scale
	gm.uv1_offset = mat.uv1_offset
	g.global_transform = global_transform
	g.visible = true
	gm.albedo_color.a = 0.55
	var tw := g.create_tween()
	tw.tween_property(gm, "albedo_color:a", 0.0, 0.25)
	tw.tween_callback(g.hide)
