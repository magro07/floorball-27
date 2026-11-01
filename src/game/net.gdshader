shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_lambert, specular_disabled, depth_draw_opaque;
// Tornetz. Nah sind die Maschen sichtbar, auf Distanz bleibt über die Mipmaps ein heller Schleier.
// hit_* lässt das Netz nach einem Treffer um die Einschlagstelle ausbeulen und nachschwingen.

uniform sampler2D net_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 hit_pos = vec3(-0.5, 0.4, 0.0);
uniform float hit_amp = 0.0;
uniform float hit_phase = 0.0;

void vertex() {
	float free_ = UV2.x;
	if (hit_amp > 0.0005) {
		float d = distance(VERTEX, hit_pos);
		float fall = exp(-d * d * 7.0);
		float ripple = cos(d * 11.0 - hit_phase);
		vec3 out_dir = normalize(VERTEX - vec3(-0.12, 0.52, 0.0));
		VERTEX += out_dir * free_ * (fall * 0.8 + 0.2) * ripple * hit_amp;
	}
}

void fragment() {
	float a = texture(net_tex, UV).a;
	// Auf Distanz mitteln die Mipmaps die Maschen weg; der Schleier gleicht das aus.
	float far_k = smoothstep(0.004, 0.06, fwidth(UV.x) + fwidth(UV.y));
	ALBEDO = vec3(0.93, 0.94, 0.95);
	ALPHA = clamp(a * mix(1.0, 3.2, far_k), 0.0, 0.85);
	ROUGHNESS = 0.8;
}
