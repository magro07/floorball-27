class_name HudRadar
extends Control
## Kleines Spielfeld: alle aktiven Spieler, Ball, eigener Spieler mit Ring.

const W := 320.0
const H := 160.0

var sim: MatchSim
var colors: Array[Color] = []

func setup(s: MatchSim) -> void:
	sim = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -W - 44.0
	offset_right = -44.0
	offset_top = 34
	offset_bottom = 34 + H
	var a := UI.team_color(sim.teams[0])
	var b := UI.team_color(sim.teams[1])
	# Ähnliche Vereinsfarben: Gast weicht auf die Zweitfarbe oder Kreide aus.
	if Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.4:
		b = Color(sim.teams[1].c2)
		if Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.4:
			b = UI.CHALK
	colors = [UI.bright(a), UI.bright(b)]

func _map(x: float, z: float) -> Vector2:
	return Vector2((x / Rink.HX * 0.5 + 0.5) * size.x, (z / Rink.HZ * 0.5 + 0.5) * size.y)

func _draw() -> void:
	if sim == null:
		return
	var w := size.x
	var h := size.y
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UI.CARBON, 0.74)
	sb.border_color = Color(1, 1, 1, 0.5)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(Rink.CORNER / Rink.HZ * 0.5 * h))
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(0, 0, w, h))
	var ln := Color(1, 1, 1, 0.26)
	draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, h), ln, 1.5)
	draw_arc(Vector2(w, h) * 0.5, h * 0.15, 0, TAU, 28, ln, 1.5, true)
	for s: int in [-1, 1]:
		var a := _map(s * Rink.CREASE_X, -Rink.CREASE_HZ)
		var b := _map(s * Rink.HX, Rink.CREASE_HZ)
		draw_rect(Rect2(minf(a.x, b.x), a.y, absf(b.x - a.x), b.y - a.y), ln, false, 1.5)
		var g := _map(s * Rink.GOAL_X, 0.0)
		draw_line(g + Vector2(0, -7), g + Vector2(0, 7), Color(1, 1, 1, 0.8), 3.0)
	for p: SimPlayer in sim.players:
		if not p.active:
			continue
		var q := _map(p.pos.x, p.pos.y)
		draw_circle(q, 8.0, Color(0, 0, 0, 0.75))
		draw_circle(q, 6.2, colors[p.team])
		if p.human_control:
			draw_arc(q, 11.0, 0, TAU, 20, UI.VOLT, 2.5, true)
	var bp := _map(sim.ball.pos.x, sim.ball.pos.z)
	draw_circle(bp, 5.5, Color(0, 0, 0, 0.7))
	draw_circle(bp, 4.2, UI.VOLT)
