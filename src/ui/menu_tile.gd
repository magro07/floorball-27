class_name MenuTile
extends Tile
## Große Kachel im Hauptmenü: Symbol, Titel, Unterzeile. Der Titel wandert beim Fokus leicht ein.

var title: String
var sub: String
var glyph: String
var title_size: int
var crest_team: Dictionary = {}
var _title: Label
var _sub: Label
var _icon: UiIcon
var _box: VBoxContainer

func _init(t: String, s: String, ic: String, size_px := Vector2(300, 220), tsize := UI.SIZE_H2) -> void:
	super()
	title = t
	sub = s
	glyph = ic
	title_size = tsize
	custom_minimum_size = size_px
	zoom = 1.04

func build() -> void:
	if not crest_team.is_empty():
		var cr := UI.crest_rect(crest_team, 92)
		cr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		cr.position = Vector2(size.x - 124, 26)
		add_child(cr)
	elif glyph != "":
		_icon = UiIcon.new(glyph)
		_icon.custom_minimum_size = Vector2(64, 64)
		_icon.position = Vector2(32, 26)
		_icon.size = Vector2(64, 64)
		add_child(_icon)
	var m := UI.margin(34, 18, 30, 20)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	_box = UI.vbox(0)
	_box.alignment = BoxContainer.ALIGNMENT_END
	m.add_child(_box)
	_title = UI.display(title, title_size)
	_box.add_child(_title)
	_sub = UI.label(sub, UI.SIZE_SMALL, UI.MUTED, "Medium")
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_sub)

func focused(on: bool) -> void:
	if _title != null:
		_title.add_theme_color_override("font_color", UI.VOLT if on else UI.CHALK)
		_sub.add_theme_color_override("font_color", UI.CHALK if on else UI.MUTED)
	if _icon != null:
		_icon.color = UI.VOLT if on else UI.CHALK
		_icon.queue_redraw()
