shader_type spatial;
render_mode unshaded, cull_front;

uniform vec4 color : source_color = vec4(0.05, 0.03, 0.06, 1.0);
uniform float width = 0.008;

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = color.rgb;
}
