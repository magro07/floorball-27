shader_type canvas_item;
// Heller Rand um dunkle Wappen, damit sie auf Karbon lesbar bleiben.

uniform float radius = 0.024;
uniform float zoom = 1.08;
// Kleine Größen: helle Scheibe hinter dem Wappen, ein Rand reicht bei feinen Linien nicht.
uniform float chip = 0.0;
uniform vec3 halo = vec3(0.93, 0.94, 0.91);

// COLOR enthält im Fragment schon die Textur, nur die Modulation darf den Rand abblenden.
varying float fade;

void vertex() {
	fade = COLOR.a;
}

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
	float disc = chip > 0.0 ? 1.0 - smoothstep(chip - 0.015, chip, distance(UV, vec2(0.5))) : 0.0;
	COLOR = vec4(mix(halo, rgb, a), max(max(a, ring), disc) * fade);
}
