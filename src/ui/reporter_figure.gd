class_name ReporterFigure
extends Control
## Reporterin oder Reporter als gezeichnete Brustfigur mit Mikrofon. Frei erfundene Personen.

var info: Dictionary

func _init(r: Dictionary) -> void:
	info = r
	custom_minimum_size = Vector2(360, 460)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var w := size.x
	var h := size.y
	var c := Color(String(info.get("c", "#d6ff3a")))
	var cx := w * 0.5
	UI.fill_slab(self, UI.slab(w, h, 18.0), Color(UI.GRAPHITE, 0.9))
	# Oberkörper in der Senderfarbe
	var top := h * 0.56
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 130, h), Vector2(cx - 118, top + 26), Vector2(cx - 44, top), Vector2(cx + 44, top), Vector2(cx + 118, top + 26), Vector2(cx + 130, h)]), UI.STEEL)
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 30, top), Vector2(cx + 30, top), Vector2(cx, top + 72)]), UI.CHALK)
	# Kopf und Haare
	draw_circle(Vector2(cx, top - 66), 66.0, Color("#e9b995"))
	draw_arc(Vector2(cx, top - 72), 64.0, PI, TAU, 28, Color(String(info.get("hair", "#2c1d13"))), 26.0, true)
	draw_rect(Rect2(cx - 16, top - 12, 32, 24), Color("#e9b995"))
	# Mikrofon mit Würfel in Senderfarbe
	var mic := Vector2(cx + 96, top + 44)
	draw_line(mic, mic + Vector2(-60, 108), UI.CARBON, 16.0, true)
	draw_rect(Rect2(mic.x - 28, mic.y - 8, 56, 50), c)
	draw_circle(mic + Vector2(0, -22), 26.0, UI.CARBON)
	var f := UI.font("ExtraBold")
	var tag := String(info.get("medium", "")).substr(0, 1)
	draw_string(f, Vector2(mic.x - 11, mic.y + 30), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UI.ink_on(c))
