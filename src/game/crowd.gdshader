shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform float excite = 0.15;
uniform sampler2D fan_tex : source_color, filter_linear_mipmap;

varying vec3 tint;

void vertex() {
	float t = TIME * INSTANCE_CUSTOM.z;
	float own = INSTANCE_CUSTOM.x * 6.283;
	// Aufspringen bei Toren, sonst leichtes Wippen.
	float jump = max(0.0, sin(t * 7.0 + own)) * excite * step(INSTANCE_CUSTOM.y, 0.2 + excite);
	VERTEX.y += jump * 0.28;
	VERTEX.x += sin(t * 1.3 + own) * 0.02 * VERTEX.y;
	tint = COLOR.rgb;
}

void fragment() {
	vec3 tex = texture(fan_tex, UV).rgb;
	// Linke Texturhälfte ist das Hemd und nimmt die Instanzfarbe an.
	ALBEDO = UV.x < 0.5 ? tex * tint : tex;
	ROUGHNESS = 0.9;
}
