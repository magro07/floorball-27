class_name BindRow
extends Tile
## Zeile der Tastenbelegung mit zwei Feldern: Tastatur und Gamepad.

signal chosen(row: BindRow, col: int)

const KEY_X := 350.0
const PAD_X := 150.0

var action: Dictionary
var col := 0

func _init(a: Dictionary) -> void:
	super()
	action = a
	custom_minimum_size.y = 58
	slant = 8.0
	zoom = 1.008
	base = Color(UI.GRAPHITE, 0.72)

func build() -> void:
	var l := UI.label(String(action.name), UI.SIZE_BODY - 1, UI.CHALK, "SemiBold")
	l.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	l.offset_left = 30
	l.offset_right = 520
	add_child(l)

func refresh() -> void:
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if action.pad and (e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right")):
		col = 1 - col
		Sfx.play("ui_move", -10.0)
		queue_redraw()
		accept_event()
	elif (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
		if action.pad:
			col = 1 if e.position.x > size.x - PAD_X - 30.0 else 0
		_on_press()
		chosen.emit(self, col)
		accept_event()

func _pressed() -> void:
	chosen.emit(self, col)

func draw_inside() -> void:
	_cell(size.x - KEY_X - 40.0, 190.0, Game.key_label(Game.key_for(action.id)), col == 0)
	if action.pad:
		_cell(size.x - PAD_X - 30.0, 140.0, Game.pad_label(Game.pad_for(action.id)), col == 1)
	else:
		var f := UI.font("Medium")
		draw_string(f, Vector2(size.x - PAD_X - 30.0, size.y * 0.5 + 8), "Stick", HORIZONTAL_ALIGNMENT_CENTER, 140, UI.SIZE_SMALL, UI.DIM)

func _cell(x: float, w: float, text: String, sel: bool) -> void:
	var on := sel and focus_t > 0.5
	var r := Rect2(x, 8, w, size.y - 16)
	draw_rect(r, UI.VOLT if on else Color(1, 1, 1, 0.07))
	var f := UI.font("Bold")
	draw_string(f, Vector2(x, size.y * 0.5 + 9), text, HORIZONTAL_ALIGNMENT_CENTER, w, UI.SIZE_BODY - 2, UI.CARBON if on else UI.CHALK)
