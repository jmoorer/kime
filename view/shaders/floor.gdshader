shader_type spatial;

uniform vec4 stone : source_color = vec4(0.78, 0.72, 0.62, 1.0);
uniform vec4 groove : source_color = vec4(0.35, 0.29, 0.25, 1.0);
uniform vec4 accent : source_color = vec4(0.75, 0.18, 0.12, 1.0);
uniform float half_size = 6.0;
varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec2 cell = floor(p / 1.5);
	vec2 f = abs(fract(p / 1.5) - 0.5);
	float line = smoothstep(0.482, 0.496, max(f.x, f.y));
	vec3 c = stone.rgb * (0.9 + 0.14 * hash(cell)) * (0.96 + 0.05 * hash(floor(p * 18.0)));
	float r = length(p);
	float emblem = max(smoothstep(0.09, 0.05, abs(r - 2.2)), smoothstep(0.05, 0.02, abs(r - 1.9)));
	float a = atan(p.y, p.x);
	emblem = max(emblem, step(r, 1.4) * step(0.55, r * (0.75 + 0.25 * cos(a * 8.0))));
	c = mix(c, accent.rgb, emblem * 0.75);
	c = mix(c, groove.rgb, line);
	float edge = max(abs(p.x), abs(p.y));
	c = mix(c, accent.rgb, step(half_size - 0.45, edge));
	c = mix(c, vec3(0.95, 0.85, 0.55), step(half_size - 0.55, edge) * step(edge, half_size - 0.45));
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
