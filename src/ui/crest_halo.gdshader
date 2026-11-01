shader_type canvas_item;
// Heller Rand um dunkle Wappen, damit sie auf Karbon lesbar bleiben.

uniform float radius = 0.024;
uniform float zoom = 1.08;
uniform vec3 halo = vec3(0.93, 0.94, 0.91);

float alpha_at(sampler2D tex, vec2 p) {
	if (p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0) {
		return 0.0;
	}
	return texture(tex, p).a;
}

void fragment() {
	vec2 uv = (UV - 0.5) * zoom + 0.5;
	float a = alpha_at(TEXTURE, uv);
	vec3 rgb = a > 0.0 ? texture(TEXTURE, uv).rgb : halo;
	float ring = 0.0;
	for (int i = 0; i < 16; i++) {
		float t = float(i) * 0.3927;
		ring = max(ring, alpha_at(TEXTURE, uv + vec2(cos(t), sin(t)) * radius));
	}
	COLOR = vec4(mix(halo, rgb, a), max(a, ring)) * COLOR.a;
}
