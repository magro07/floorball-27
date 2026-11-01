shader_type spatial;
// Trikot, Hose, Stutzen: Vereinsfarben, Wappen, Rückennummer und Name in einem Durchgang.
// UV-Lage: tools/blender_chars/kit.py. vup = 1 - UV.y entspricht Blenders v.

uniform sampler2D map_detail : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D map_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D map_zones : filter_linear_mipmap_anisotropic;
uniform sampler2D tex_crest : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_print : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 col_main : source_color = vec3(0.7, 0.1, 0.1);
uniform vec3 col_second : source_color = vec3(1.0);
uniform vec3 col_short : source_color = vec3(0.1);
uniform vec3 col_short2 : source_color = vec3(1.0);
uniform vec3 col_text : source_color = vec3(1.0);
uniform vec3 col_edge : source_color = vec3(0.0);
uniform vec4 design = vec4(1.0, 0.0, 0.0, 0.0);
uniform float gloss = 0.5;

varying float ao;

const float KS = 0.8333;
const float Z0 = 0.85;
const float PANEL_V = 0.40;

float panel_v(float z) {
	return PANEL_V + (z - Z0) * KS;
}

uniform vec3 col_sock : source_color = vec3(1.0);
uniform float sock_on = 0.0;  // Eigene Stutzenfarbe aus dem Editor
uniform float plain = 0.0;  // Schiedsrichter: einfarbiges Hemd, dunkle Stutzen, kein Wappen, kein Druck

void vertex() {
	ao = COLOR.r;
}

float text_mask(vec2 p, float lo) {
	float d = texture(tex_print, p).r;
	float w = max(fwidth(d), 0.04);
	return smoothstep(lo - w, lo + w, d);
}

void fragment() {
	float vup = 1.0 - UV.y;
	vec4 z = texture(map_zones, UV);
	float w = dot(z, design);
	bool shorts = vup < 0.40 && UV.x > 0.5;
	vec3 col = shorts ? mix(col_short, col_short2, w) : mix(col_main, col_second, w);
	if (sock_on > 0.5 && UV.x < 0.25 && vup < 0.22) {
		col = col_sock;
	}
	if (plain > 0.5) {
		col = shorts || (UV.x < 0.25 && vup < 0.22) ? col_short : col_main;
	} else if (vup > PANEL_V) {
		if (UV.x < 0.5) {
			// Wappen links auf der Brust, kleine Nummer rechts
			vec2 c = vec2(0.25 + 0.088 * KS, panel_v(1.348));
			vec2 q = vec2(UV.x - c.x, c.y - vup) / (0.098 * KS) + 0.5;
			if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
				vec4 cr = texture(tex_crest, q);
				col = mix(col, cr.rgb, cr.a);
			}
			vec2 c2 = vec2(0.25 - 0.088 * KS, panel_v(1.348));
			vec2 q2 = vec2(UV.x - c2.x, c2.y - vup) / (0.082 * KS) + 0.5;
			if (q2.x > 0.0 && q2.x < 1.0 && q2.y > 0.0 && q2.y < 1.0) {
				vec2 p = vec2(q2.x, 0.25 + 0.75 * q2.y);
				col = mix(col, col_edge, text_mask(p, 0.24));
				col = mix(col, col_text, text_mask(p, 0.5));
			}
		} else {
			// Rücken: oben Name, darunter die Nummer (mind. 200 mm laut IFF)
			vec2 q = vec2((UV.x - 0.75) / (0.40 * KS) + 0.5, (panel_v(1.462) - vup) / (0.40 * KS));
			if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
				col = mix(col, col_edge, text_mask(q, 0.24));
				col = mix(col, col_text, text_mask(q, 0.5));
			}
		}
	}
	vec3 det = texture(map_detail, UV).rgb;
	ALBEDO = col * det * mix(1.0, ao, 0.72);
	NORMAL_MAP = texture(map_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 0.68 - 0.16 * gloss;
	SPECULAR = 0.34;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	RIM = 0.18;
	RIM_TINT = 0.6;
}
