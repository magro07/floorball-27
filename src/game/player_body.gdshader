shader_type spatial;
// Haut, Haar, Schuhe, Schläger, Polster: ein Atlas, Färbung über die Maske.

uniform sampler2D map_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D map_mask : filter_linear_mipmap_anisotropic;
uniform vec3 col_skin : source_color = vec3(0.8, 0.6, 0.5);
uniform vec3 col_hair : source_color = vec3(0.2, 0.12, 0.07);
uniform vec3 col_accent : source_color = vec3(0.8, 0.1, 0.1);
uniform vec3 col_stick : source_color = vec3(1.0);
uniform vec3 col_shaft : source_color = vec3(0.1);
uniform float shaft_on = 0.0;  // Nur Schläger mit eigener Schaftfarbe
uniform vec3 gear_tint : source_color = vec3(1.0);  // Polster, Helm, Handschuhe: beim Torwart schwarz

varying float ao;

void vertex() {
	ao = COLOR.r;
}

void fragment() {
	vec3 a = texture(map_albedo, UV).rgb;
	vec4 m = texture(map_mask, UV);
	vec3 col = a;
	col = mix(col, a * col_skin, m.r);
	col = mix(col, a * col_hair, m.g);
	col = mix(col, col_accent * (0.45 + 0.55 * a), m.b);
	col = mix(col, a * col_stick, m.a);
	if (shaft_on > 0.5) {
		col = mix(col_shaft * (0.55 + 0.45 * dot(a, vec3(0.33))), col, m.a);
	}
	if (UV.y > 0.6 || (UV.x > 0.5 && UV.y > 0.25)) {
		col *= gear_tint;  // Zubehör und beim Torwart auch die Schuhe
	}
	float skin = m.r;
	float hair = m.g;
	ALBEDO = col * mix(1.0, ao, 0.75);
	ROUGHNESS = mix(mix(0.5, 0.56, skin), 0.44, hair);
	SPECULAR = mix(0.42, 0.5, hair);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	RIM = 0.12 * skin;
	RIM_TINT = 0.8;
}
