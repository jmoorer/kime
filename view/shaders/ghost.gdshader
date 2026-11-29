shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 color : source_color = vec4(0.4, 0.7, 1.0, 1.0);
uniform float alpha = 1.0;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = color.rgb;
	ALPHA = (0.15 + edge) * alpha;
}
