class_name HintBar
extends HBoxContainer
## Fußzeile: Tastensymbole mit Beschriftung. Jeder Eintrag ist auch per Maus klickbar.

func _init() -> void:
	add_theme_constant_override("separation", 30)

## items: [[taste, text, callable], …]. Ohne callable ist der Eintrag nur ein Hinweis.
func set_hints(items: Array) -> void:
	for c in get_children():
		c.queue_free()
	for it: Array in items:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 44
		var row := UI.hbox(10)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.add_child(Keycap.new(String(it[0])))
		var l := UI.label(String(it[1]), UI.SIZE_SMALL, UI.CHALK, "SemiBold")
		row.add_child(l)
		b.add_child(row)
		add_child(b)
		row.minimum_size_changed.connect(func(): b.custom_minimum_size.x = row.get_combined_minimum_size().x)
		b.custom_minimum_size.x = row.get_combined_minimum_size().x
		if it.size() > 2 and (it[2] as Callable).is_valid():
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.pressed.connect(it[2])
		else:
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
