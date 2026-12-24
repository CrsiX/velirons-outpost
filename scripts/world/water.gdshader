// The water layer's shimmer (WaterLayer): a slow wave of brightness across the
// surface. Its strength and speed come from the material (water_material.tres,
// lava_material.tres), not from defaults here.
shader_type canvas_item;

uniform float strength;
uniform float speed;

varying vec2 wpos;

void vertex() {
	wpos = VERTEX;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float w = sin(TIME * speed + wpos.x * 0.021 + wpos.y * 0.034) * 0.5
		+ sin(TIME * speed * 0.63 - wpos.x * 0.013 + wpos.y * 0.017) * 0.5;
	c.rgb *= 1.0 + strength * w;
	COLOR = c;
}
