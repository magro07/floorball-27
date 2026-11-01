shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Lochball. Der Rand wird dunkler, damit der weiße Ball auch vor Linien und Bande lesbar bleibt.

uniform vec3 tone = vec3(0.96, 0.96, 0.93);
uniform float rim_dark = 0.5;
uniform float glow = 0.16;

void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = mix(1.0 - rim_dark, 1.0, smoothstep(0.05, 0.6, nv));
	ALBEDO = tone * rim;
	ROUGHNESS = 0.42;
	EMISSION = tone * glow * rim;
}
