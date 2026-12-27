// Traînée d'une lame. UV.x : le long du mouvement (0 = départ, 1 = arrivée).
// UV.y : largeur de la traînée (1 = bord extérieur, le plus lumineux).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.72, 0.3, 1.0, 1.0);
/** Avancée de la lame, de 0 à 1. */
uniform float progress = 1.0;
/** Part du parcours qui reste visible derrière la lame. */
uniform float tail = 1.2;
uniform float fade = 1.0;

void fragment() {
	float behind = progress - UV.x;
	float along = step(0.0, behind) * clamp(1.0 - behind / tail, 0.0, 1.0);
	float across = pow(UV.y, 1.5) * smoothstep(1.0, 0.94, UV.y);
	float edge = smoothstep(0.75, 0.93, UV.y);
	ALBEDO = mix(color.rgb, vec3(1.0, 0.9, 1.0), edge * 0.7);
	ALPHA = along * across * fade * color.a;
}
