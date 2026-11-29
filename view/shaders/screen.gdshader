shader_type canvas_item;

uniform float lines = 0.0;
uniform float dim = 0.0;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform vec4 line_color : source_color = vec4(1.0);

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.17);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.78, 1.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float slot = floor(a * 38.0);
	float t = floor(TIME * 24.0);
	float streak = step(0.72, hash(slot + t * 13.0)) * smoothstep(0.32 + hash(slot * 3.0 + t) * 0.3, 0.9, r);
	vec4 c = vec4(0.02, 0.0, 0.08, dim * smoothstep(0.05, 0.8, r));
	c = mix(c, line_color, clamp(streak * lines, 0.0, 1.0));
	c = mix(c, flash_color, flash);
	COLOR = c;
}
