class_name UiIcon
extends Control
## Kleine Vektorsymbole, gezeichnet statt als Bilddatei.

var kind: String
var color := UI.CHALK
var width := 4.0

func _init(k: String) -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _line(a: Vector2, b: Vector2) -> void:
	draw_line(a * size, b * size, color, width, true)

func _poly(pts: Array) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(p * size)
	draw_polyline(out, color, width, true)

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	match kind:
		"ball":
			draw_arc(c, r * 0.9, 0, TAU, 40, color, width, true)
			for a in 6:
				draw_circle(c + Vector2.from_angle(a * TAU / 6.0) * r * 0.52, r * 0.12, color)
			draw_circle(c, r * 0.12, color)
		"table":
			for i in 4:
				var y := 0.18 + i * 0.22
				draw_circle(Vector2(0.12, y) * size, r * 0.08, color)
				_line(Vector2(0.28, y), Vector2(0.92 - i * 0.12, y))
		"goal":
			_poly([Vector2(0.08, 0.86), Vector2(0.08, 0.22), Vector2(0.92, 0.22), Vector2(0.92, 0.86)])
			_line(Vector2(0.02, 0.86), Vector2(0.98, 0.86))
			draw_circle(Vector2(0.5, 0.56) * size, r * 0.18, color)
		"cone":
			_poly([Vector2(0.22, 0.82), Vector2(0.5, 0.14), Vector2(0.78, 0.82)])
			_line(Vector2(0.08, 0.82), Vector2(0.92, 0.82))
			_line(Vector2(0.37, 0.46), Vector2(0.63, 0.46))
		"two":
			draw_arc(Vector2(0.34, 0.32) * size, r * 0.26, 0, TAU, 24, color, width, true)
			draw_arc(Vector2(0.72, 0.32) * size, r * 0.26, 0, TAU, 24, color, width, true)
			_poly([Vector2(0.06, 0.86), Vector2(0.14, 0.62), Vector2(0.54, 0.62), Vector2(0.62, 0.86)])
			_poly([Vector2(0.72, 0.62), Vector2(0.86, 0.62), Vector2(0.96, 0.86)])
		"gear":
			draw_arc(c, r * 0.32, 0, TAU, 24, color, width, true)
			draw_arc(c, r * 0.68, 0, TAU, 32, color, width, true)
			for a in 8:
				var d := Vector2.from_angle(a * TAU / 8.0)
				draw_line(c + d * r * 0.68, c + d * r * 0.96, color, width + 2.0, true)
		"pad":
			_poly([Vector2(0.2, 0.3), Vector2(0.8, 0.3), Vector2(0.96, 0.78), Vector2(0.78, 0.8), Vector2(0.66, 0.62), Vector2(0.34, 0.62), Vector2(0.22, 0.8), Vector2(0.04, 0.78), Vector2(0.2, 0.3)])
			_line(Vector2(0.24, 0.45), Vector2(0.4, 0.45))
			_line(Vector2(0.32, 0.37), Vector2(0.32, 0.53))
			draw_circle(Vector2(0.7, 0.45) * size, r * 0.08, color)
		"exit":
			_poly([Vector2(0.56, 0.14), Vector2(0.14, 0.14), Vector2(0.14, 0.86), Vector2(0.56, 0.86)])
			_line(Vector2(0.38, 0.5), Vector2(0.92, 0.5))
			_poly([Vector2(0.74, 0.32), Vector2(0.92, 0.5), Vector2(0.74, 0.68)])
		"play":
			_poly([Vector2(0.24, 0.12), Vector2(0.84, 0.5), Vector2(0.24, 0.88), Vector2(0.24, 0.12)])
		"lineup":
			for p: Vector2 in [Vector2(0.5, 0.82), Vector2(0.22, 0.56), Vector2(0.78, 0.56), Vector2(0.5, 0.38), Vector2(0.24, 0.14), Vector2(0.76, 0.14)]:
				draw_circle(p * size, r * 0.13, color)
		"stats":
			for i in 3:
				var h := [0.4, 0.7, 0.52][i] as float
				var x := 0.14 + i * 0.28
				draw_rect(Rect2(Vector2(x, 0.9 - h) * size, Vector2(0.18, h) * size), color)
		"flag":
			_line(Vector2(0.2, 0.06), Vector2(0.2, 0.96))
			_poly([Vector2(0.2, 0.12), Vector2(0.88, 0.12), Vector2(0.72, 0.34), Vector2(0.88, 0.56), Vector2(0.2, 0.56)])
