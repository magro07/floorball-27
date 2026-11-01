class_name OptionRow
extends Tile
## Einstellungszeile: Links und Rechts verändern den Wert, Maus über die Pfeile oder den Balken.

var title: String
var values: Array = []
var index := 0
var slider := false
var value := 0.0
var step_size := 0.05
var on_change: Callable
var info := ""  ## Erklärung für die Beschreibungsfläche
var _lbl: Label
var _val: Label

static func choice(t: String, vals: Array, idx: int, fn: Callable, why := "") -> OptionRow:
	var r := OptionRow.new()
	r.title = t
	r.values = vals
	r.index = idx
	r.on_change = fn
	r.info = why
	return r

static func toggle(t: String, on: bool, fn: Callable, why := "") -> OptionRow:
	return choice(t, ["Aus", "An"], int(on), func(i: int): fn.call(i == 1), why)

static func percent(t: String, v: float, fn: Callable, why := "") -> OptionRow:
	var r := OptionRow.new()
	r.title = t
	r.slider = true
	r.value = v
	r.on_change = fn
	r.info = why
	return r

func _init() -> void:
	super()
	custom_minimum_size = Vector2(0, 70)
	slant = 10.0
	zoom = 1.012
	base = Color(UI.GRAPHITE, 0.72)

func build() -> void:
	var row := UI.hbox(0)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 30
	row.offset_right = -30
	add_child(row)
	_lbl = UI.label(title, UI.SIZE_BODY, UI.CHALK, "SemiBold")
	row.add_child(UI.grow(_lbl))
	_val = UI.label("", UI.SIZE_BODY, UI.CHALK, "Bold", HORIZONTAL_ALIGNMENT_CENTER)
	_val.custom_minimum_size.x = 300
	row.add_child(_val)
	_show()

func _show() -> void:
	if _val == null:
		return
	_val.text = "%d %%" % roundi(value * 100.0) if slider else String(values[index])
	queue_redraw()

func focused(on: bool) -> void:
	_lbl.add_theme_color_override("font_color", UI.VOLT if on else UI.CHALK)
	if on:
		var scr := _screen()
		if scr != null:
			scr.show_info(title, info)

func _screen() -> Screen:
	var n := get_parent()
	while n != null:
		if n is Screen:
			return n
		n = n.get_parent()
	return null

func nudge(d: int) -> void:
	if slider:
		value = clampf(snappedf(value + d * step_size, step_size), 0.0, 1.0)
		on_change.call(value)
	else:
		index = posmod(index + d, values.size())
		on_change.call(index)
	Sfx.play("ui_move", -9.0, 0.08)
	_show()

func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_left", true):
		nudge(-1)
		accept_event()
	elif e.is_action_pressed("ui_right", true):
		nudge(1)
		accept_event()
	elif (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
		nudge(-1 if e.position.x < size.x - 180.0 else 1)
		accept_event()

func _pressed() -> void:
	nudge(1)

func draw_inside() -> void:
	var cx := size.x - 180.0
	var a := Color(UI.CHALK, 0.35 + focus_t * 0.65)
	var y := size.y * 0.5
	if slider:
		var w := 250.0
		var x := cx - w * 0.5
		var by := size.y - 13.0
		draw_rect(Rect2(x, by, w, 5), Color(1, 1, 1, 0.14))
		draw_rect(Rect2(x, by, w * value, 5), UI.VOLT if focus_t > 0.5 else UI.CHALK)
	for s: int in [-1, 1]:
		var tip := Vector2(cx + s * 166.0, y)
		draw_polyline(PackedVector2Array([tip + Vector2(-s * 9, -11), tip, tip + Vector2(-s * 9, 11)]), a, 3.0, true)
