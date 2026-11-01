shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Hallenboden aus Grundfarbe, Linienbild der Halle und kleinen Kacheln, alles in Weltkoordinaten.
// SSR spiegelt nur, was im Bild ist; die Lampen hängen aber über der Kamera. Darum spiegelt der Boden sie
// selbst: Blickstrahl am Boden reflektieren, mit der Lampenebene schneiden, in der Lampenkarte nachschlagen.

uniform vec3 base_color : source_color = vec3(0.55, 0.63, 0.69);
uniform sampler2D lines_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lamp_tex : filter_linear_mipmap, repeat_disable;
uniform vec2 floor_half = vec2(24.0, 13.5);
uniform float detail_tile = 3.0;
uniform float rough_base = 0.36;
uniform float lamp_y = 14.0;
uniform float lamp_half = 64.0;
uniform float lamp_gain = 1.0;
uniform float lamp_stretch = 0.6;
uniform int lamp_steps = 5;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

void fragment() {
	vec4 l = texture(lines_tex, wpos.xz / (floor_half * 2.0) + vec2(0.5));
	vec3 detail = texture(detail_tex, wpos.xz / detail_tile).rgb * 2.0;
	float wear = texture(wear_tex, wpos.xz / 23.0).r - 0.5;
	vec3 nm = texture(normal_tex, wpos.xz / 4.0).xyz;
	ALBEDO = mix(base_color, l.rgb, l.a) * detail * (1.0 + wear * 0.08);
	float rough = rough_base + wear * 0.09 + (1.0 - detail.g) * 0.5;
	ROUGHNESS = rough * 0.8;
	SPECULAR = 0.66;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.14;

	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec2 wob = (nm.xy - 0.5) * 0.035;
	vec3 n = normalize(vec3(wob.x, 1.0, wob.y));
	vec3 r = reflect(-v, n);
	float ry = max(r.y, 0.04);
	vec3 sum = vec3(0.0);
	float weight = 0.0;
	float lod = 1.6 + rough * 3.6;
	for (int i = 0; i < lamp_steps; i++) {
		float s = lamp_steps > 1 ? float(i) / float(lamp_steps - 1) : 0.0;
		float t = (lamp_y - wpos.y) / (ry + s * lamp_stretch);
		vec2 uv = (wpos.xz + r.xz * t) / (lamp_half * 2.0) + vec2(0.5);
		float w = 1.0 - s * 0.72;
		sum += textureLod(lamp_tex, uv, lod + s * 1.2).rgb * w;
		weight += w;
	}
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.045 + 0.955 * pow(1.0 - nv, 5.0);
	EMISSION = sum / weight * fres * lamp_gain;
}
