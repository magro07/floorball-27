shader_type canvas_item;
// Hintergrund aller Menüs: unscharfe Halle, Abdunkelung, Teamfarben, Lochmuster des Balls.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float blur : hint_range(0.0, 6.0) = 3.0;
uniform float dim : hint_range(0.0, 1.0) = 0.7;
uniform float sat : hint_range(0.0, 1.0) = 0.3;
uniform vec4 base_color : source_color = vec4(0.03, 0.035, 0.04, 1.0);
uniform vec4 left_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 right_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform float dots : hint_range(0.0, 1.0) = 0.5;
uniform float aspect = 1.7778;

// Mipmaps allein wirken blockig: acht Abtastungen im Kreis glätten sie.
vec3 soft_hall(vec2 uv, vec2 px) {
	vec3 sum = textureLod(screen_tex, uv, blur).rgb;
	vec2 r = px * pow(2.0, blur) * 0.9;
	for (int i = 0; i < 8; i++) {
		float t = float(i) * 0.7854;
		sum += textureLod(screen_tex, uv + vec2(cos(t), sin(t)) * r, blur).rgb;
	}
	return sum / 9.0;
}

void fragment() {
	vec3 hall = blur > 0.05 ? soft_hall(SCREEN_UV, SCREEN_PIXEL_SIZE) : texture(screen_tex, SCREEN_UV).rgb;
	hall = mix(vec3(dot(hall, vec3(0.3, 0.59, 0.11))), hall, sat);
	float vig = smoothstep(0.35, 1.05, distance(UV, vec2(0.5, 0.45)));
	vec3 c = mix(hall, base_color.rgb, clamp(dim + vig * 0.35, 0.0, 1.0));
	// Teamfarben laufen schräg von den Rändern herein.
	float slant = UV.x + (UV.y - 0.5) * 0.1;
	c = mix(c, left_color.rgb, left_color.a * smoothstep(0.62, 0.0, slant));
	c = mix(c, right_color.rgb, right_color.a * smoothstep(0.38, 1.0, slant));
	// Lochraster wie beim Floorball, unten links am stärksten.
	vec2 g = vec2(UV.x * aspect, UV.y) * 34.0;
	g.x += mod(floor(g.y), 2.0) * 0.5;
	float hole = 1.0 - smoothstep(0.14, 0.19, distance(fract(g), vec2(0.5)));
	float fade = smoothstep(0.75, 0.0, distance(UV * vec2(1.0, 1.0), vec2(0.0, 1.0)));
	c += vec3(0.06) * hole * fade * dots;
	COLOR = vec4(c, 1.0);
}
