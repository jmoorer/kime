shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform float excitement = 0.0;
varying vec3 tint;

void vertex() {
	float id = float(INSTANCE_ID);
	tint = COLOR.rgb;
	float hop = abs(sin(TIME * (3.0 + mod(id, 5.0) * 0.7) + id * 1.7));
	VERTEX.y += hop * (0.05 + excitement * 0.35);
}

void fragment() {
	ALBEDO = tint;
}
