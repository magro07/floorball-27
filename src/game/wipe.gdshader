shader_type canvas_item;
// Schräge Sendeblende: fährt mit Farbkanten über das Bild und wieder hinaus.

uniform float cover = 0.0;
uniform float leave = 0.0;
uniform vec4 c1 = vec4(0.84, 0.07, 0.17, 1.0);
uniform vec4 c2 = vec4(1.0);
uniform vec4 base = vec4(0.03, 0.07, 0.15, 1.0);

void fragment() {
	float x = UV.x + (UV.y - 0.5) * 0.32;
	float f = cover * 1.75 - 0.32;
	float b = leave * 1.75 - 0.32;
	vec4 col = base;
	if (x > f - 0.03) {
		col = c2;
	} else if (x > f - 0.1) {
		col = c1;
	}
	if (x < b + 0.03) {
		col = c2;
	} else if (x < b + 0.1) {
		col = c1;
	}
	COLOR = col;
	COLOR.a = step(x, f) * step(b, x);
}
