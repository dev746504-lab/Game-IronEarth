// Alpha-cut foliage cards (rice, tree canopies) that sway in the wind. UV.y = 1 at the base (anchored).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D card_texture : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float sway = 0.12;
uniform float sway_speed = 1.6;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * sway_speed + world.x * 0.35 + world.z * 0.27)
		+ 0.4 * sin(TIME * sway_speed * 1.9 + world.z * 0.8);
	float bend = (1.0 - UV.y) * (1.0 - UV.y);  // tips move, base stays put
	VERTEX.x += gust * sway * bend;
	VERTEX.z += gust * sway * 0.5 * bend;
}

void fragment() {
	vec4 c = texture(card_texture, UV);
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.25, 0.3, 0.12);  // light through the leaves
}
