// Stepped 2D contact drop-shadow ellipse placed beneath characters so they stay grounded
// in 2D orthographic view (matching Scripts/Effects/drop_shadow.gd from the 2D scenes),
// even indoors or inside cliff shadows.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 shadow_color : source_color = vec4(0.03, 0.01, 0.06, 0.38);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Two crisp pixel-art concentric alpha steps like DropShadow in 2D.
	float outer = 1.0 - step(0.95, r);
	float inner = 1.0 - step(0.60, r);
	float a = shadow_color.a * (outer * 0.62 + inner * 0.38);
	if (a < 0.02) {
		discard;
	}
	ALBEDO = shadow_color.rgb;
	ALPHA = a;
}
