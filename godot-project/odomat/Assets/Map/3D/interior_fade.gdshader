// Full-screen fade used when the player is inside a building (the old man's lab):
// everything farther than `radius` from `center` (horizontally) fades to black.
// Put it on a 2x2 QuadMesh in front of the camera; it rebuilds world positions from the depth buffer.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 center = vec3(0.0);
uniform float radius = 8.0;
uniform float feather = 0.8;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.0);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);  // cover the whole screen, on the near plane
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).x;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	float outside = smoothstep(radius, radius + feather, length(world.xz - center.xz));
	ALBEDO = tint;
	ALPHA = outside * amount;
}
