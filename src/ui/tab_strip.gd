class_name TabStrip
extends HBoxContainer
## Reiter mit LB/RB bzw. Q/E. Auch per Maus. Der aktive Reiter trägt die schräge Volt-Fläche.

signal changed(index: int)

var items: Array = []
var index := 0
var _tabs: Array[Button] = []

func _init(names: Array, start := 0) -> void:
	items = names
	index = start
	add_theme_constant_override("separation", 6)

func _ready() -> void:
	add_child(Keycap.new("prev"))
	add_child(UI.spacer(0, 10))
	for i in items.size():
		var b := _TabButton.new()
		b.text = String(items[i])
		b.pressed.connect(select.bind(i))
		add_child(b)
		_tabs.append(b)
	add_child(UI.spacer(0, 10))
	add_child(Keycap.new("next"))
	_mark()

func step(d: int) -> void:
	select(posmod(index + d, items.size()))

func select(i: int) -> void:
	if i == index:
		return
	index = i
	Sfx.play("ui_move", -8.0)
	_mark()
	changed.emit(i)

func _mark() -> void:
	for i in _tabs.size():
		_tabs[i].on = i == index
		_tabs[i].add_theme_color_override("font_color", UI.CARBON if i == index else UI.CHALK)
		_tabs[i].add_theme_color_override("font_hover_color", UI.CARBON if i == index else UI.VOLT)
		_tabs[i].queue_redraw()

class _TabButton extends Button:
	var on := false

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_font_override("font", UI.font("ExtraBoldItalic"))
		add_theme_font_size_override("font_size", 30)
		custom_minimum_size = Vector2(0, 52)
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 26
		pad.content_margin_right = 26
		for s: String in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(s, pad)

	func _draw() -> void:
		if on:
			draw_set_transform(Vector2.ZERO)
			UI.fill_slab(self, UI.slab(size.x, size.y, 12.0), UI.VOLT)
			# Button zeichnet den Text vor _draw: darum hier noch einmal über die Fläche.
			var f: Font = UI.font("ExtraBoldItalic")
			var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
			draw_string(f, Vector2((size.x - ts.x) * 0.5, size.y * 0.5 + 10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UI.CARBON)
