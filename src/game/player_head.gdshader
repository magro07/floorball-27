shader_type spatial;
// Gesicht: Hautton, Brauen, Bart und Stoppelhaar sind Masken; die Form kommt aus Blend Shapes.

uniform sampler2D map_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D map_mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 col_skin : source_color = vec3(0.8, 0.6, 0.5);
uniform vec3 col_hair : source_color = vec3(0.2, 0.12, 0.07);
uniform float beard = 0.0;
uniform float buzz = 1.0;
uniform float brow = 1.0;

void fragment() {
	vec3 a = texture(map_albedo, UV).rgb;
	vec4 m = texture(map_mask, UV);
	vec3 col = mix(a, a * col_skin, m.r);
	col = mix(col, a * col_hair * 0.82, m.g * brow);
	col = mix(col, a * col_hair * 0.7, clamp(m.b * beard * 1.25, 0.0, 1.0));
	col = mix(col, a * col_hair * 0.72, m.a * buzz);
	ALBEDO = col;
	ROUGHNESS = mix(0.5, 0.62, m.a * buzz);
	SPECULAR = 0.42;
	RIM = 0.14;
	RIM_TINT = 0.8;
}
