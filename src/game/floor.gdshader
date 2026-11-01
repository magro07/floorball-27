shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Lackierter Sportboden. SSR spiegelt nur, was im Bild ist; die Flutlichtfelder hängen aber über der
// Kamera. Darum spiegelt der Boden sie selbst: Blickstrahl am Boden reflektieren, mit der Lampenebene
// schneiden und in der Lampenkarte nachschlagen. Mikrofacetten ziehen die Lichter zum Betrachter lang.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D lamp_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D crest_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float crest_on = 0.0;
uniform float lamp_y = 14.0;
uniform float lamp_half = 64.0;
uniform float lamp_gain = 1.0;
uniform float lamp_stretch = 0.6;
uniform int lamp_steps = 5;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	if (crest_on > 0.0) {
		// Heimwappen im Mittelkreis, Ton in Ton aufgedruckt
		vec2 c = (wpos.xz - vec2(0.0)) / 5.2 + vec2(0.5);
		if (c.x > 0.0 && c.x < 1.0 && c.y > 0.0 && c.y < 1.0) {
			vec4 cr = texture(crest_tex, c);
			col = mix(col, cr.rgb, cr.a * crest_on);
		}
	}
	float rough = texture(rough_tex, UV).r;
	vec3 nm = texture(normal_tex, UV).xyz;
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.62;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.22;

	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec2 wob = (nm.xy - 0.5) * 0.10;
	vec3 n = normalize(vec3(wob.x, 1.0, wob.y));
	vec3 r = reflect(-v, n);
	float ry = max(r.y, 0.04);
	vec3 sum = vec3(0.0);
	float weight = 0.0;
	float lod = 1.0 + rough * 7.0;
	for (int i = 0; i < lamp_steps; i++) {
		float s = lamp_steps > 1 ? float(i) / float(lamp_steps - 1) : 0.0;
		float t = (lamp_y - wpos.y) / (ry + s * lamp_stretch);
		vec2 uv = (wpos.xz + r.xz * t) / (lamp_half * 2.0) + vec2(0.5);
		float w = 1.0 - s * 0.72;
		sum += textureLod(lamp_tex, uv, lod + s * 1.5).rgb * w;
		weight += w;
	}
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.045 + 0.955 * pow(1.0 - nv, 5.0);
	EMISSION = sum / weight * fres * lamp_gain * (1.0 - rough * 0.7);
}
