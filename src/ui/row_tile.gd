class_name RowTile
extends Tile
## Tabellenzeile. cells: [[text, breite, ausrichtung, farbe, schnitt], …];
## Breite 0 füllt den Rest, ein Dictionary als text setzt das Wappen dieses Teams.

const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const CENTER := HORIZONTAL_ALIGNMENT_CENTER

var cells: Array
var mine := false

func _init(c: Array, is_mine := false, height := 50.0) -> void:
	super()
	cells = c
	mine = is_mine
	custom_minimum_size.y = height
	slant = 8.0
	zoom = 1.008
	base = Color(UI.VOLT, 0.12) if mine else Color(UI.GRAPHITE, 0.72)
	hot = Color(UI.VOLT, 0.22) if mine else Color(UI.STEEL, 0.96)

func build() -> void:
	var row := UI.hbox(14)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 22
	row.offset_right = -22
	add_child(row)
	for c: Array in cells:
		var w: float = c[1]
		if c[0] is Dictionary:
			var cr := UI.crest_rect(c[0], custom_minimum_size.y - 10.0)
			cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(cr)
			continue
		var l := UI.label(str(c[0]), UI.SIZE_BODY - 2, c[3] if c.size() > 3 else UI.CHALK, c[4] if c.size() > 4 else "SemiBold", c[2] if c.size() > 2 else LEFT)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if w <= 0.0:
			UI.grow(l)
			l.custom_minimum_size.x = 60
		else:
			l.custom_minimum_size.x = w
		row.add_child(l)

## Kopfzeile passend zu den Spalten einer Tabelle.
static func header(c: Array) -> Control:
	var row := UI.hbox(14)
	row.custom_minimum_size.y = 36
	var m := UI.margin(28, 0, 34, 0)
	m.add_child(row)
	for e: Array in c:
		var w: float = e[1]
		if e[0] is Dictionary or String(e[0]) == "@":
			row.add_child(UI.spacer(0, w))
			continue
		var l := UI.label(str(e[0]), UI.SIZE_TINY, UI.MUTED, "SemiBold", e[2] if e.size() > 2 else LEFT)
		if w <= 0.0:
			UI.grow(l)
		else:
			l.custom_minimum_size.x = w
		row.add_child(l)
	return m
