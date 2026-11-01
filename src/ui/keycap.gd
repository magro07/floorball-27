class_name Keycap
extends Control
## Tastensymbol, das zum zuletzt benutzten Gerät passt. Xbox-Namen, bei DualSense die Formen.

const KEYS := {"accept": "Enter", "back": "Esc", "prev": "Q", "next": "E", "alt": "R", "info": "F", "move": "Pfeile", "start": "C"}
const PADS := {"accept": "A", "back": "B", "prev": "LB", "next": "RB", "alt": "X", "info": "Y", "move": "L", "start": "Start"}

var what: String
var text := ""
var sony := false

func _init(w: String) -> void:
	what = w
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	Game.device_changed.connect(_refresh)
	_refresh(Game.pad_active)

func _refresh(pad: bool) -> void:
	text = String((PADS if pad else KEYS).get(what, "?"))
	sony = pad and Input.get_connected_joypads().size() > 0 and _is_sony()
	var f := UI.font("Bold")
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.SIZE_TINY).x
	custom_minimum_size = Vector2(maxf(34.0, w + 20.0), 34)
	queue_redraw()

func _is_sony() -> bool:
	var n := Input.get_joy_name(Input.get_connected_joypads()[0]).to_lower()
	return n.contains("dualsense") or n.contains("playstation") or n.contains("ps5") or n.contains("ps4") or n.contains("wireless controller")

func _draw() -> void:
	var c := size * 0.5
	var pad := Game.pad_active
	var round_cap := pad and text.length() == 1
	if round_cap:
		draw_circle(c, 17.0, UI.CHALK)
		draw_circle(c, 15.5, UI.CARBON)
	else:
		var sb := StyleBoxFlat.new()
		sb.bg_color = UI.CARBON
		sb.border_color = UI.CHALK
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
	if sony and round_cap and _shape(c):
		return
	var f := UI.font("Bold")
	var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.SIZE_TINY)
	draw_string(f, Vector2((size.x - ts.x) * 0.5, c.y + 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.SIZE_TINY, UI.CHALK)

func _shape(c: Vector2) -> bool:
	match text:
		"A":
			draw_line(c + Vector2(-7, -7), c + Vector2(7, 7), UI.CHALK, 2.5, true)
			draw_line(c + Vector2(7, -7), c + Vector2(-7, 7), UI.CHALK, 2.5, true)
		"B":
			draw_arc(c, 7.5, 0, TAU, 20, UI.CHALK, 2.5, true)
		"X":
			draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), UI.CHALK, false, 2.5)
		"Y":
			draw_polyline(PackedVector2Array([c + Vector2(0, -8), c + Vector2(8, 6), c + Vector2(-8, 6), c + Vector2(0, -8)]), UI.CHALK, 2.5, true)
		_:
			return false
	return true
