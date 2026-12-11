extends Node2D
## 2D Display & Stylization Pipeline for Map3DTest (Dead Cells / Hades / t3ssel8r architecture).
##
## Renders the full 3D gameplay & skeletal animations inside an orthographic SubViewport,
## snaps the 3D camera to the world pixel grid while shifting the 2D canvas by the sub-pixel
## remainder (eliminating pixel shimmer while keeping 60/120+ Hz smooth camera motion),
## applies 1-pixel colored-ink silhouettes + ridge highlights + Bayer-dithered cel grading,
## and draws crisp native-2D pixel-art health bars, damage numbers, and HUD on top.
##
## Live comparison hotkeys while playing:
##   F2 : Cycle 2D visual style (Dead Cells 360p Pixel-Art / Retro 270p 1:1 / Hades HD Ink)
##   F3 : Cycle animation cadence (Fluid 60+ FPS / 20 FPS Sprite Sheet / 12 FPS Hand-Drawn)
##   F4 : Toggle 2D Display vs Original 3D Perspective comparison

const WORLD_3D_SCRIPT := preload("res://Scripts/Test/map_3d_test.gd")
const WORLD_STYLIZER_SHADER := preload("res://Assets/Shaders/stylize_2d_world.gdshader")
const CANVAS_POST_SHADER := preload("res://Assets/Shaders/canvas_2d_post.gdshader")
const PIXEL_FONT := preload("res://Assets/Fonts/VCR_OSD_MONO_1.001.ttf")
const BAR_OVER_TEX := preload("res://Assets/HUD/EnemyHealthBar/EnemyHealthBarOver.png")
const BAR_FILL_TEX := preload("res://Assets/HUD/EnemyHealthBar/EnemyHealthBarProgress.png")

# 42 deg dimetric pitch matches Labo_vieuxfoue.png floor foreshortening (~0.67) and
# projects the 1.87 m player to ~45 px tall at 360p (matching Odomat's 2D sprites).
const ORTHO_PITCH_DEG := 42.0
const ORTHO_CAM_DIST := 45.0
const BASE_ORTHO_HEIGHT := 11.2

enum StylePreset {
	PIXEL_DEAD_CELLS,
	PIXEL_RETRO_24PX,
	HADES_HD_INK,
}

const STYLE_NAMES := [
	"2D Pixel-Art (Dead Cells 360p)",
	"2D Pixel-Art 1:1 (Retro 270p)",
	"2D Illustrated Ink (Hades HD)",
]

const ANIM_FPS_MODES := [0, 20, 12]
const ANIM_MODE_NAMES := [
	"Fluid 60+ FPS",
	"20 FPS Sprite Cadence",
	"12 FPS Hand-Drawn",
]

@export var style_preset: StylePreset = StylePreset.PIXEL_DEAD_CELLS
@export var anim_mode_index: int = 0
@export var raw_3d_comparison: bool = false

var world_viewport: SubViewport
var world_3d: Node3D
var backdrop: ColorRect
var viewport_sprite: Sprite2D
var canvas_post_mat: ShaderMaterial

var stylizer_quad: MeshInstance3D
var stylizer_mat: ShaderMaterial

var overlay_layer: CanvasLayer
var overlay_root: Control
var hud_host: Node
var chest_prompt_label: Label
var toast_panel: PanelContainer
var toast_label: Label
var toast_tween: Tween

var _visible_vp_size := Vector2i(640, 360)
var _padded_vp_size := Vector2i(642, 362)
var _sprite_scale := Vector2(2.5, 2.5)
var _use_subpixel_snap := true
var _enemy_bars := {}         # enemy Node3D -> Dictionary of 2D Control nodes
var _floating_items: Array[Dictionary] = []


func _ready() -> void:
	_parse_cli_overrides()
	_build_backdrop()
	_build_subviewport()
	_build_overlay_layer()
	_build_world_3d()
	_build_toast_ui()
	get_tree().root.size_changed.connect(_apply_visual_preset)
	_apply_visual_preset()
	_apply_anim_mode()
	if not _is_automated_run():
		_show_toast(4.2)


func _parse_cli_overrides() -> void:
	for arg in OS.get_cmdline_user_args():
		match arg:
			"--style=pixel":
				style_preset = StylePreset.PIXEL_DEAD_CELLS
				raw_3d_comparison = false
			"--style=retro":
				style_preset = StylePreset.PIXEL_RETRO_24PX
				raw_3d_comparison = false
			"--style=hades":
				style_preset = StylePreset.HADES_HD_INK
				raw_3d_comparison = false
			"--style=3d":
				raw_3d_comparison = true
			"--anim=20":
				anim_mode_index = 1
			"--anim=12":
				anim_mode_index = 2


func _is_automated_run() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg in ["--tour", "--enemies", "--autoplay", "--shot", "--spamshot", "--chargeshot"]:
			return true
	return false


# =====================================================================  2D display tree
func _build_backdrop() -> void:
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	backdrop = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.07, 0.05, 0.10, 1.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_layer.add_child(backdrop)


func _build_subviewport() -> void:
	world_viewport = SubViewport.new()
	world_viewport.name = "WorldViewport"
	world_viewport.own_world_3d = true
	world_viewport.handle_input_locally = false
	world_viewport.audio_listener_enable_3d = true
	world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world_viewport.positional_shadow_atlas_size = 4096
	add_child(world_viewport)

	canvas_post_mat = ShaderMaterial.new()
	canvas_post_mat.shader = CANVAS_POST_SHADER

	viewport_sprite = Sprite2D.new()
	viewport_sprite.name = "ViewportSprite"
	viewport_sprite.centered = false
	viewport_sprite.texture = world_viewport.get_texture()
	viewport_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	viewport_sprite.material = canvas_post_mat
	add_child(viewport_sprite)


func _build_overlay_layer() -> void:
	overlay_layer = CanvasLayer.new()
	overlay_layer.name = "WorldOverlay2D"
	overlay_layer.layer = 0
	add_child(overlay_layer)

	overlay_root = Control.new()
	overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	overlay_layer.add_child(overlay_root)

	chest_prompt_label = _make_pixel_label("E : ouvrir", 22, Color(1.0, 0.94, 0.55), 6)
	chest_prompt_label.visible = false
	overlay_root.add_child(chest_prompt_label)

	hud_host = Node.new()
	hud_host.name = "HUDHost"
	add_child(hud_host)


func _build_world_3d() -> void:
	world_3d = WORLD_3D_SCRIPT.new()
	world_3d.name = "World3D"
	world_3d.set("display_2d", self)
	world_viewport.add_child(world_3d)
	_attach_world_stylizer(world_3d.get("cam") as Camera3D)


func _attach_world_stylizer(cam: Camera3D) -> void:
	if cam == null:
		return
	stylizer_mat = ShaderMaterial.new()
	stylizer_mat.shader = WORLD_STYLIZER_SHADER
	# Run right after opaque 3D pass (-10), before transparent additive slashes/water/comets (0)
	# and before interior_fade (RENDER_PRIORITY_MAX = 127).
	stylizer_mat.render_priority = -10

	stylizer_quad = MeshInstance3D.new()
	stylizer_quad.name = "Stylizer2DQuad"
	stylizer_quad.mesh = QuadMesh.new()
	stylizer_quad.material_override = stylizer_mat
	stylizer_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stylizer_quad.extra_cull_margin = 16384.0
	cam.add_child(stylizer_quad)
	stylizer_quad.position = Vector3(0.0, 0.0, -1.0)


func _build_toast_ui() -> void:
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)

	toast_panel = PanelContainer.new()
	toast_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	toast_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toast_panel.offset_right = -16
	toast_panel.offset_top = 16
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.03, 0.08, 0.84)
	sb.border_color = Color(0.95, 0.2, 0.82, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	toast_panel.add_theme_stylebox_override("panel", sb)

	toast_label = _make_pixel_label("", 15, Color(0.95, 0.94, 1.0), 4)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toast_panel.add_child(toast_label)
	toast_panel.modulate.a = 0.0
	ui_layer.add_child(toast_panel)


# =====================================================================  presets & hotkeys
func is_2d_mode() -> bool:
	return not raw_3d_comparison


func current_anim_fps() -> int:
	return ANIM_FPS_MODES[anim_mode_index]


func _apply_visual_preset() -> void:
	var win_size := Vector2(get_tree().root.get_visible_rect().size)
	if win_size.x < 64.0 or win_size.y < 64.0:
		win_size = Vector2(1600.0, 900.0)
	var aspect := win_size.x / win_size.y

	if raw_3d_comparison:
		_use_subpixel_snap = false
		_visible_vp_size = Vector2i(int(win_size.x), int(win_size.y))
		_padded_vp_size = _visible_vp_size
		world_viewport.size = _padded_vp_size
		world_viewport.msaa_3d = Viewport.MSAA_2X
		world_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		viewport_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		viewport_sprite.material = null
		if stylizer_quad:
			stylizer_quad.visible = false
	else:
		if stylizer_quad:
			stylizer_quad.visible = true
		match style_preset:
			StylePreset.PIXEL_DEAD_CELLS:
				_configure_pixel_viewport(360, aspect)
				_set_stylizer_params(0.97, 1.0, 0.20, 0.15, 0.30, 0.40, 0.34, 14.0)
				_set_canvas_post_params(28.0, 0.36, 1.08, 1.04)
			StylePreset.PIXEL_RETRO_24PX:
				_configure_pixel_viewport(270, aspect)
				_set_stylizer_params(0.96, 1.0, 0.22, 0.16, 0.34, 0.38, 0.34, 12.0)
				_set_canvas_post_params(22.0, 0.44, 1.10, 1.05)
			StylePreset.HADES_HD_INK:
				_use_subpixel_snap = false
				_visible_vp_size = Vector2i(int(win_size.x), int(win_size.y))
				_padded_vp_size = _visible_vp_size
				world_viewport.size = _padded_vp_size
				world_viewport.msaa_3d = Viewport.MSAA_2X
				world_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
				viewport_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				viewport_sprite.material = canvas_post_mat
				var thick := clampf(win_size.y / 620.0, 1.15, 2.2)
				_set_stylizer_params(0.95, thick, 0.18, 0.14, 0.20, 0.46, 0.32, 18.0)
				_set_canvas_post_params(0.0, 0.0, 1.10, 1.05)

	_sprite_scale = win_size / Vector2(_visible_vp_size)
	viewport_sprite.scale = _sprite_scale
	if world_3d and world_3d.has_method("on_display_mode_changed"):
		world_3d.on_display_mode_changed(is_2d_mode())


func _configure_pixel_viewport(target_h: int, aspect: float) -> void:
	_use_subpixel_snap = true
	var target_w := maxi(int(round(float(target_h) * aspect)), 64)
	_visible_vp_size = Vector2i(target_w, target_h)
	_padded_vp_size = _visible_vp_size + Vector2i(2, 2)
	world_viewport.size = _padded_vp_size
	world_viewport.msaa_3d = Viewport.MSAA_DISABLED
	world_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	viewport_sprite.material = canvas_post_mat


func _set_stylizer_params(outline_str: float, thickness: float, depth_th: float, min_gap: float,
		ridge_hi: float, crevice: float, norm_th: float, posterize: float) -> void:
	if stylizer_mat == null:
		return
	stylizer_mat.set_shader_parameter("outline_strength", outline_str)
	stylizer_mat.set_shader_parameter("outline_thickness", thickness)
	stylizer_mat.set_shader_parameter("depth_threshold", depth_th)
	stylizer_mat.set_shader_parameter("min_depth_gap", min_gap)
	stylizer_mat.set_shader_parameter("ridge_highlight", ridge_hi)
	stylizer_mat.set_shader_parameter("crevice_darken", crevice)
	stylizer_mat.set_shader_parameter("normal_threshold", norm_th)
	stylizer_mat.set_shader_parameter("cel_posterize", posterize)


func _set_canvas_post_params(levels: float, dither: float, sat: float, con: float) -> void:
	if canvas_post_mat == null:
		return
	canvas_post_mat.set_shader_parameter("color_levels", levels)
	canvas_post_mat.set_shader_parameter("dither_strength", dither)
	canvas_post_mat.set_shader_parameter("saturation", sat)
	canvas_post_mat.set_shader_parameter("contrast", con)


func _apply_anim_mode() -> void:
	if world_3d and world_3d.has_method("set_animation_fps"):
		world_3d.set_animation_fps(current_anim_fps())


func _show_toast(hold := 2.6) -> void:
	if toast_panel == null or _is_automated_run():
		return
	var mode_txt: String = "Original 3D Perspective (Comparison)" if raw_3d_comparison else String(STYLE_NAMES[style_preset])
	var anim_txt: String = String(ANIM_MODE_NAMES[anim_mode_index])
	toast_label.text = "%s  |  %s\n[F2] Style 2D   [F3] Anim FPS   [F4] 2D / 3D" % [mode_txt, anim_txt]
	if toast_tween:
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.16)
	toast_tween.tween_interval(hold)
	toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.45)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F2:
				raw_3d_comparison = false
				style_preset = ((int(style_preset) + 1) % STYLE_NAMES.size()) as StylePreset
				_apply_visual_preset()
				_show_toast()
				get_viewport().set_input_as_handled()
				return
			KEY_F3:
				anim_mode_index = (anim_mode_index + 1) % ANIM_FPS_MODES.size()
				_apply_anim_mode()
				_show_toast()
				get_viewport().set_input_as_handled()
				return
			KEY_F4:
				raw_3d_comparison = not raw_3d_comparison
				_apply_visual_preset()
				_show_toast()
				get_viewport().set_input_as_handled()
				return
	if world_viewport:
		world_viewport.push_input(event, true)


# =====================================================================  orthographic camera & sub-pixel snap
## Positions the 3D camera in exact orthographic dimetric space, snaps it to the world pixel
## grid when in pixel-art mode, and shifts the 2D display sprite by the fractional remainder.
func apply_camera_2d(cam: Camera3D, focus_world: Vector3, zoom_mult := 1.0, shake_amount := 0.0) -> void:
	var win_size := Vector2(get_tree().root.get_visible_rect().size)
	if win_size.x < 64.0 or win_size.y < 64.0:
		win_size = Vector2(1600.0, 900.0)
	_sprite_scale = win_size / Vector2(_visible_vp_size)

	var basis := Basis.from_euler(Vector3(-deg_to_rad(ORTHO_PITCH_DEG), 0.0, 0.0))
	var anchor := focus_world + Vector3(0.0, 0.8, 0.0)
	var unsnapped_pos := anchor + basis.z * ORTHO_CAM_DIST

	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 0.5
	cam.far = 150.0

	var shake_px := Vector2.ZERO
	if shake_amount > 0.0:
		var amp := shake_amount * shake_amount * 11.0 * (win_size.y / 900.0)
		shake_px = Vector2(randf_range(-amp, amp), randf_range(-amp, amp))

	var visible_ortho_h := BASE_ORTHO_HEIGHT * maxf(zoom_mult, 0.2)
	if _use_subpixel_snap:
		var px_world := visible_ortho_h / float(_visible_vp_size.y)
		cam.size = px_world * float(_padded_vp_size.y)

		var right := basis.x
		var up := basis.y
		var back := basis.z
		var u := unsnapped_pos.dot(right)
		var v := unsnapped_pos.dot(up)
		var w := unsnapped_pos.dot(back)
		var u_snap := roundf(u / px_world) * px_world
		var v_snap := roundf(v / px_world) * px_world
		var rem_x := (u - u_snap) / px_world
		var rem_y := (v - v_snap) / px_world

		cam.global_transform = Transform3D(basis, right * u_snap + up * v_snap + back * w)
		viewport_sprite.scale = _sprite_scale
		viewport_sprite.position = Vector2(-1.0 - rem_x, -1.0 + rem_y) * _sprite_scale + shake_px
	else:
		cam.size = visible_ortho_h
		cam.global_transform = Transform3D(basis, unsnapped_pos)
		viewport_sprite.scale = _sprite_scale
		viewport_sprite.position = shake_px


## Resets the 2D sprite offset when F4 raw 3D perspective comparison mode drives the camera directly.
func reset_sprite_for_3d() -> void:
	var win_size := Vector2(get_tree().root.get_visible_rect().size)
	if win_size.x >= 64.0 and win_size.y >= 64.0:
		_sprite_scale = win_size / Vector2(_visible_vp_size)
	viewport_sprite.scale = _sprite_scale
	viewport_sprite.position = Vector2.ZERO


## Converts main-window mouse coordinates into exact SubViewport pixel coordinates
## (cancelling the sub-pixel sprite shift so aiming rays never stair-step).
func get_subviewport_mouse_pos() -> Vector2:
	var win_mp := get_tree().root.get_mouse_position()
	return (win_mp - viewport_sprite.position) / viewport_sprite.scale


## Projects a 3D world position onto exact 2D main-window pixel coordinates.
func world_to_screen(world_pos: Vector3) -> Vector2:
	var cam := world_3d.get("cam") as Camera3D
	if cam == null or cam.is_position_behind(world_pos):
		return Vector2(-9999.0, -9999.0)
	var vp_pt := cam.unproject_position(world_pos)
	return viewport_sprite.position + vp_pt * viewport_sprite.scale


# =====================================================================  crisp 2D overlays
func _process(delta: float) -> void:
	_update_floating_items(delta)
	_update_enemy_bars()
	_update_chest_prompt()


func _make_pixel_label(txt: String, font_size: int, color: Color, outline_px: int) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", PIXEL_FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.04, 1.0))
	l.add_theme_constant_override("outline_size", outline_px)
	return l


func style_hud_label(l: Label) -> void:
	if l == null:
		return
	l.add_theme_font_override("font", PIXEL_FONT)


## Spawns a crisp native-2D floating text label anchored to a 3D world position.
func spawn_floating_text(world_pos: Vector3, txt: String, color: Color,
		rise_y := 1.0, duration := 0.55, base_font_size := 24) -> void:
	var win_h := maxf(get_tree().root.get_visible_rect().size.y, 720.0)
	var scaled_size := maxi(int(round(base_font_size * (win_h / 900.0))), 12)
	var outline_px := maxi(int(round(scaled_size * 0.25)), 3)
	var l := _make_pixel_label(txt, scaled_size, color, outline_px)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_root.add_child(l)
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2.ONE * 1.25
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_floating_items.append({
		"label": l,
		"start": world_pos,
		"rise": rise_y,
		"t": 0.0,
		"dur": duration,
	})
	_position_floating_item(_floating_items[_floating_items.size() - 1])


func _update_floating_items(delta: float) -> void:
	var i := _floating_items.size() - 1
	while i >= 0:
		var item: Dictionary = _floating_items[i]
		var t_next: float = float(item["t"]) + delta
		item["t"] = t_next
		var k: float = clampf(t_next / float(item["dur"]), 0.0, 1.0)
		var lbl := item["label"] as Label
		if k >= 1.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			if world_3d and bool(item.get("is_dmg", false)):
				world_3d.active_numbers = maxi(int(world_3d.active_numbers) - 1, 0)
			_floating_items.remove_at(i)
		else:
			_position_floating_item(item)
		i -= 1


func _position_floating_item(item: Dictionary) -> void:
	var l := item["label"] as Label
	var k: float = clampf(float(item["t"]) / float(item["dur"]), 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - k, 2.2)
	var start_pos: Vector3 = item["start"]
	var wpos: Vector3 = start_pos + Vector3(0.0, float(item["rise"]) * eased, 0.0)
	var sp: Vector2 = world_to_screen(wpos)
	l.position = sp - l.size * 0.5
	l.modulate.a = 1.0 if k < 0.45 else clampf(1.0 - (k - 0.45) / 0.55, 0.0, 1.0)


func spawn_damage_number(world_pos: Vector3, amount: int) -> void:
	var col := Color(1.0, 0.95, 0.4) if amount >= 20 else Color.WHITE
	var fsize := 28 if amount >= 20 else 22
	spawn_floating_text(world_pos + Vector3(randf_range(-0.28, 0.28), 0.0, 0.0), str(amount), col, 1.05, 0.55, fsize)
	if not _floating_items.is_empty():
		_floating_items[_floating_items.size() - 1]["is_dmg"] = true


## Registers an enemy for a crisp 2D pixel-art health bar using EnemyHealthBar textures.
func register_enemy_bar(enemy: Node3D) -> void:
	if _enemy_bars.has(enemy):
		return
	var root_ctrl := Control.new()
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root_ctrl.custom_minimum_size = Vector2(64, 12)
	root_ctrl.size = Vector2(64, 12)
	root_ctrl.visible = false

	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.02, 0.06, 0.88)
	bg.position = Vector2(2, 1)
	bg.size = Vector2(60, 10)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bg)

	var bar := TextureProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = 1.0
	bar.texture_progress = BAR_FILL_TEX
	bar.texture_over = BAR_OVER_TEX
	root_ctrl.add_child(bar)

	overlay_root.add_child(root_ctrl)
	_enemy_bars[enemy] = {"root": root_ctrl, "bar": bar}


func _update_enemy_bars() -> void:
	var win_h := maxf(get_tree().root.get_visible_rect().size.y, 720.0)
	var bar_scale := maxf(roundf((win_h / 900.0) * 2.0), 1.0)
	for enemy in _enemy_bars.keys():
		if not is_instance_valid(enemy):
			var stale: Control = _enemy_bars[enemy].root
			if is_instance_valid(stale):
				stale.queue_free()
			_enemy_bars.erase(enemy)
			continue
		var entry: Dictionary = _enemy_bars[enemy]
		var ctrl: Control = entry.root
		var prog: TextureProgressBar = entry.bar
		var show_2d: bool = is_2d_mode() and enemy.visible and not enemy.dead \
				and enemy.hp < enemy.max_hp and enemy.hp > 0 \
				and enemy.get("shield_mesh") == null \
				and (enemy.model == null or enemy.model.visible)
		if enemy.bar:
			enemy.bar.visible = (not is_2d_mode()) and enemy.visible and not enemy.dead \
					and enemy.hp < enemy.max_hp and enemy.get("shield_mesh") == null \
					and (enemy.model == null or enemy.model.visible)
		ctrl.visible = show_2d
		if show_2d:
			var e_node := enemy as Node3D
			prog.value = clampf(float(enemy.hp) / float(maxi(int(enemy.max_hp), 1)), 0.0, 1.0)
			ctrl.scale = Vector2.ONE * bar_scale
			var sp: Vector2 = world_to_screen(e_node.global_position + Vector3(0.0, float(enemy._bar_height()), 0.0))
			ctrl.position = (sp - Vector2(32.0, 6.0) * bar_scale).round()


func _update_chest_prompt() -> void:
	if chest_prompt_label == null or world_3d == null:
		return
	var show_hint: bool = is_2d_mode() and world_3d.has_method("_near_chest") and bool(world_3d._near_chest())
	chest_prompt_label.visible = show_hint
	var hint_3d := world_3d.get("chest_hint") as Node3D
	if hint_3d:
		hint_3d.visible = (not is_2d_mode()) and bool(world_3d._near_chest())
	var lid := world_3d.get("chest_lid") as Node3D
	if show_hint and lid:
		chest_prompt_label.reset_size()
		var sp: Vector2 = world_to_screen(lid.global_position + Vector3(0.0, 1.15, 0.2))
		chest_prompt_label.position = (sp - chest_prompt_label.size * 0.5).round()
