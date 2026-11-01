shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Mobilfassung von crowd.gdshader: gleiche Uniforms und Instanzdaten. Aufstehen, Springen und
// erhobene Arme bleiben, Klatschen und Einzelstile entfallen, gerechnet wird je Eckpunkt.

uniform float excite = 0.15;
uniform float cheer_home = 0.0;
uniform float cheer_away = 0.0;
uniform float gasp = 0.0;
uniform float lift = 1.0;
uniform sampler2D fan_tex : source_color, filter_linear_mipmap;

varying vec3 tint;
varying float shade;

void vertex() {
	float own = INSTANCE_CUSTOM.x * 6.283;
	float t = TIME * INSTANCE_CUSTOM.z;
	float cheer = mix(cheer_home, cheer_away, INSTANCE_CUSTOM.w);
	cheer *= smoothstep(INSTANCE_CUSTOM.y * 0.75, INSTANCE_CUSTOM.y * 0.75 + 0.2, cheer + 0.04);
	float up = 1.0 - UV2.y;
	float stand = smoothstep(0.02, 0.45, cheer);
	float jump = max(0.0, sin(t * 7.5 + own)) * cheer * 0.2;
	if (UV2.x > 0.0005) {
		float s = sign(VERTEX.x);
		vec3 pivot = vec3(s * 0.2, 0.5, -0.04);
		vec3 v = VERTEX - pivot;
		float a = max(cheer * 2.5, gasp * 1.8);
		float c = cos(a);
		float sn = sin(a);
		VERTEX = pivot + vec3(v.x, v.y * c + v.z * sn, -v.y * sn + v.z * c);
	}
	VERTEX.y += up * (stand * 0.42 + jump);
	VERTEX.z += up * stand * 0.12;
	tint = COLOR.rgb;
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float back = length(max(abs(w.xz) - vec2(21.0, 11.0), vec2(0.0)));
	shade = mix(1.0, 0.42, smoothstep(2.0, 15.0, back)) * (0.82 + 0.3 * INSTANCE_CUSTOM.x) * lift;
}

void fragment() {
	vec3 tex = texture(fan_tex, UV).rgb;
	ALBEDO = (UV.x < 0.5 ? tex * tint : tex) * shade;
	ROUGHNESS = 0.9;
}
