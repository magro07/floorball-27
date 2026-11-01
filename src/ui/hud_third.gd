class_name HudThird
extends Control
## Bauchbinde: allgemeine Meldungen und die große Tor-Einblendung mit Schütze und Vorlage.

var plate: _Plate
var crest_box: Control
var big: Label
var small: Label
var tag: Label
var left := 0.0
var tw: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 64
	offset_right = 64
	offset_top = -180
	offset_bottom = -180
	grow_vertical = Control.GROW_DIRECTION_BEGIN

func _ready() -> void:
	plate = _Plate.new()
	add_child(plate)
	var m := UI.margin(46, 12, 60, 14)
	plate.add_child(m)
	var row := UI.hbox(22)
	m.add_child(row)
	crest_box = UI.hbox(0)
	row.add_child(crest_box)
	var col := UI.vbox(-6)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	tag = UI.label("", UI.SIZE_SMALL, UI.VOLT, "ExtraBoldItalic")
	tag.visible = false
	col.add_child(tag)
	big = UI.display("", 58, UI.CHALK)
	col.add_child(big)
	small = UI.label("", UI.SIZE_BODY + 2, UI.CHALK, "SemiBold")
	col.add_child(small)
	plate.visible = false

func say(b: String, s: String, time: float, team := {}, t := "", fill := Color(UI.CARBON, 0.92), accent := UI.VOLT, big_size := 58) -> void:
	big.text = b
	big.add_theme_font_size_override("font_size", big_size)
	big.add_theme_color_override("font_color", UI.ink_on(fill) if fill.a > 0.95 else UI.CHALK)
	small.text = s
	small.visible = s != ""
	small.add_theme_color_override("font_color", UI.ink_on(fill) if fill.a > 0.95 else UI.CHALK)
	tag.text = t
	tag.visible = t != ""
	tag.add_theme_color_override("font_color", accent if fill.a <= 0.95 else UI.ink_on(fill))
	for c in crest_box.get_children():
		c.queue_free()
	if not team.is_empty():
		crest_box.add_child(UI.crest_rect(team, 118.0 if big_size > 60 else 84.0))
	plate.fill = fill
	plate.accent = accent
	plate.visible = true
	plate.reset_size()
	left = time
	if tw != null:
		tw.kill()
	plate.position = Vector2(-90, -plate.size.y)
	plate.modulate.a = 0.0
	tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(plate, "modulate:a", 1.0, 0.16)
	tw.tween_property(plate, "position:x", 0.0, 0.26)
	plate.sweep()

func hide_now() -> void:
	left = 0.0
	plate.visible = false

func tick(dt: float) -> void:
	if left <= 0.0:
		return
	left -= dt
	if left <= 0.0:
		if tw != null:
			tw.kill()
		tw = create_tween().set_parallel()
		tw.tween_property(plate, "modulate:a", 0.0, 0.22)
		tw.tween_property(plate, "position:x", -60.0, 0.22)

class _Plate extends MarginContainer:
	var fill := Color(UI.CARBON, 0.92)
	var accent := UI.VOLT
	var sweep_t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func sweep() -> void:
		var tw := create_tween()
		tw.tween_method(func(v: float):
			sweep_t = v
			queue_redraw(), 1.0, 0.0, 0.5)

	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 18.0), fill)
		UI.fill_slab(self, UI.slab(24.0, size.y, 18.0, 0.0), accent)
		if sweep_t > 0.0:
			UI.fill_slab(self, UI.slab(size.x * sweep_t, size.y, 18.0, size.x * (1.0 - sweep_t)), Color(accent, 0.75))
