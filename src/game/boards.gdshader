shader_type spatial;
// Bande: Der Atlas enthält Schrift und Abrieb als Grauwert, Grund- und Schriftfarbe bestimmt die Halle.

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 col_bg : source_color = vec3(0.05);
uniform vec3 col_text : source_color = vec3(0.95);

void fragment() {
	float a = clamp((texture(atlas, UV).r - 0.08) / 0.8, 0.0, 1.0);
	ALBEDO = mix(col_bg, col_text, a);
	ROUGHNESS = 0.4;
	SPECULAR = 0.5;
}
