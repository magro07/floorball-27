shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Publikum als MultiMesh. INSTANCE_CUSTOM: x Phase, y Temperament, z Tempo, w Lager (0 Heim, 1 Gast).
// Mesh-UV2: x Armgewicht, y Beine. Grundstimmung excite, Torjubel je Lager, Raunen bei Chancen.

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
	float temper = INSTANCE_CUSTOM.y;
	float t = TIME * INSTANCE_CUSTOM.z;
	float side = INSTANCE_CUSTOM.w;
	float cheer = mix(cheer_home, cheer_away, side);
	cheer *= smoothstep(temper * 0.75, temper * 0.75 + 0.2, cheer + 0.04);
	float mood = clamp(excite - temper * 0.42, 0.0, 1.0);

	// Aufstehen und Springen; die Beine bleiben am Platz.
	float up = 1.0 - UV2.y;
	float stand = smoothstep(0.02, 0.45, cheer);
	float jump = max(0.0, sin(t * 7.5 + own)) * cheer * 0.2;
	float sway = sin(t * 1.3 + own) * (0.015 + 0.05 * mood);

	float arm = step(0.0005, UV2.x);
	if (arm > 0.5) {
		float s = sign(VERTEX.x);
		vec3 pivot = vec3(s * 0.2, 0.5, -0.04);
		vec3 v = VERTEX - pivot;
		// Klatschen bei guter Stimmung, Hände hoch beim Jubel und beim Raunen.
		float clap = mood * (0.9 + 0.22 * sin(t * 10.0 + own));
		// Jeder jubelt anders: mancher reißt nur einen Arm hoch, mancher klatscht über dem Kopf.
		float style = fract(own * 3.71);
		float one_arm = style < 0.3 && s * (style - 0.15) < 0.0 ? 0.35 : 1.0;
		float beat = 0.8 + 0.2 * sin(t * mix(6.0, 10.0, style) + own + s * style * 3.0);
		float raise = max(cheer * mix(2.2, 3.0, fract(own * 7.3)) * one_arm * beat, gasp * mix(1.4, 2.4, style));
		float a = max(clap, raise);
		float c = cos(a);
		float sn = sin(a);
		float inward = max(0.3 * clamp(clap * 2.0, 0.0, 1.0) * (1.0 - cheer), (1.0 - abs(sin(t * 9.0 + own))) * 0.5 * cheer * step(0.55, style));
		v = vec3(v.x - s * inward * 0.3, v.y * c + v.z * sn, -v.y * sn + v.z * c);
		VERTEX = pivot + v;
	}
	VERTEX.y += up * (stand * 0.42 + jump);
	VERTEX.z += up * stand * 0.12;
	VERTEX.x += sway * clamp(VERTEX.y + 0.2, 0.0, 1.0);
	tint = COLOR.rgb;

	// Die Halle wird nach hinten dunkler; die Ränge sollen das Spielfeld nicht überstrahlen.
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float back = length(max(abs(w.xz) - vec2(21.0, 11.0), vec2(0.0)));
	shade = mix(1.0, 0.42, smoothstep(2.0, 15.0, back)) * (0.82 + 0.3 * INSTANCE_CUSTOM.x) * lift;
}

void fragment() {
	vec3 tex = texture(fan_tex, UV).rgb;
	vec3 c = UV.x < 0.5 ? tex * tint : tex;
	ALBEDO = c * shade;
	ROUGHNESS = 0.9;
}
