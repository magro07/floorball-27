shader_type spatial;
render_mode unshaded;
// LED-Band an der Stirnwand: laufende Werbung, bei Toren in den Farben des Schützenteams.

uniform sampler2D led_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float flash = 0.0;
uniform vec3 flash_a = vec3(1.0);
uniform vec3 flash_b = vec3(1.0);
uniform float scroll = 0.006;
uniform float gain = 1.15;

void fragment() {
	vec3 c = texture(led_tex, UV + vec2(TIME * scroll, 0.0)).rgb;
	float chase = step(0.5, fract(UV.x * 14.0 - TIME * 2.6));
	vec3 tor = mix(flash_a, flash_b, chase) * 1.4;
	ALBEDO = mix(c * gain, tor, flash);
}
