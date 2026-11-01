class_name Toast
extends Control
## Kurze Meldung oberhalb der Fußzeile.

static func say(parent: Control, text: String, color := UI.VOLT) -> void:
	var t := Toast.new()
	parent.add_child(t)
	t.setup(text, color)

func setup(text: String, color: Color) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -420
	offset_right = 420
	offset_top = -150
	offset_bottom = -92
	var l := UI.label(text, UI.SIZE_BODY, UI.CARBON, "Bold", HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	add_child(l)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.12)
	tw.tween_interval(2.4)
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.tween_callback(queue_free)
