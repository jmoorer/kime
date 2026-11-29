shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 flash_color : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform vec4 rim_color : source_color = vec4(1.0, 0.9, 0.75, 1.0);
uniform float rim = 0.35;

void fragment() {
	ALBEDO = albedo.rgb;
	float edge = step(0.68, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	EMISSION = mix(rim_color.rgb * edge * rim + albedo.rgb * 0.08, flash_color.rgb * 1.6, flash);
}

void light() {
	float n = dot(NORMAL, LIGHT) * ATTENUATION;
	float band = smoothstep(0.0, 0.04, n) * 0.55 + smoothstep(0.55, 0.59, n) * 0.45;
	DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
}
