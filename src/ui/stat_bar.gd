class_name StatBar
extends Control
## Waagrechter Wertebalken mit Zahl (0..100).

var title: String
var value := 0.0
var color := UI.VOLT
var shown := 0.0

func _init(t: String, v: float, c := UI.VOLT) -> void:
	title = t
	value = v
	color = c
	custom_minimum_size = Vector2(0, 40)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float):
		shown = v
		queue_redraw(), 0.0, value, 0.3)

func set_value(v: float) -> void:
	value = v
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(x: float):
		shown = x
		queue_redraw(), shown, value, 0.18)

func _draw() -> void:
	var f := UI.font("Medium")
	var fb := UI.font("Bold")
	draw_string(f, Vector2(0, 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.SIZE_SMALL, UI.MUTED)
	var num := str(roundi(value))
	draw_string(fb, Vector2(size.x - 44, 20), num, HORIZONTAL_ALIGNMENT_RIGHT, 44, UI.SIZE_BODY - 2, UI.CHALK)
	var y := size.y - 8.0
	draw_rect(Rect2(0, y, size.x, 6), Color(1, 1, 1, 0.1))
	draw_rect(Rect2(0, y, size.x * clampf(shown / 100.0, 0.0, 1.0), 6), color)
