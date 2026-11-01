shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Mobilfassung von floor.gdshader: gleiche Uniforms, kein Normal Map, nur eine Lampenprobe.
// Die Lampen bleiben sichtbar, weil die Spiegelung den Hallenboden erst nach Boden aussehen lässt.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D lamp_tex : filter_linear_mipmap, repeat_disable;
uniform float lamp_y = 14.0;
uniform float lamp_half = 64.0;
uniform float lamp_gain = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rough = texture(rough_tex, UV).r;
	ALBEDO = texture(albedo_tex, UV).rgb;
	ROUGHNESS = rough * 0.8;
	SPECULAR = 0.5;
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 r = reflect(-v, vec3(0.0, 1.0, 0.0));
	float t = (lamp_y - wpos.y) / max(r.y, 0.04);
	vec2 uv = (wpos.xz + r.xz * t) / (lamp_half * 2.0) + vec2(0.5);
	float nv = clamp(v.y, 0.0, 1.0);
	float q = 1.0 - nv;
	float fres = 0.045 + 0.955 * q * q * q * q * q;
	EMISSION = textureLod(lamp_tex, uv, 1.6 + rough * 3.6).rgb * fres * lamp_gain;
}
