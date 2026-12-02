// Turns everything drawn before it grey (the pause screens' backdrop).
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(vec3(g) * 0.85, 1.0);
}
