shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float alpha = 1.0;
uniform int shape = 0; // 0 starburst, 1 ring, 2 glow
uniform float seed = 0.0;
uniform bool billboard = true;

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz),
			MODEL_MATRIX[3]);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + seed;
	float v = 0.0;
	if (shape == 0) {
		float spikes = pow(abs(cos(a * 4.0)), 14.0) * 0.7 + pow(abs(cos(a * 7.0 + 1.7)), 30.0) * 0.5;
		v = smoothstep(0.34, 0.0, r) + spikes * smoothstep(1.0, 0.1, r);
	} else if (shape == 1) {
		v = smoothstep(0.2, 0.0, abs(r - 0.78));
	} else {
		v = pow(max(0.0, 1.0 - r), 2.0) * 1.4;
	}
	ALBEDO = mix(color.rgb, vec3(1.0), smoothstep(0.7, 1.3, v));
	ALPHA = clamp(v, 0.0, 1.0) * alpha;
}
