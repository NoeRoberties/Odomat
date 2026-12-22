shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.2, 0.21, 0.25);
uniform vec3 line_color : source_color = vec3(0.32, 0.34, 0.4);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Un carreau = 1 mètre.
void fragment() {
	vec2 p = world_position.xz;
	vec2 d = abs(fract(p - 0.5) - 0.5) / fwidth(p);
	float line = 1.0 - min(min(d.x, d.y), 1.0);
	ALBEDO = mix(base_color, line_color, line);
	ROUGHNESS = 0.9;
}
