class_name TouchHelp
extends RefCounted
## Ersetzt auf Touch-Geräten die Tastentabelle unter „Steuerung“ und öffnet den Anordnungs-Editor.

const ROWS := [
	["Laufen", "Linker Daumen: Stick, folgt dem Finger"],
	["Pass, Schuss", "Halten lädt auf, Loslassen führt aus"],
	["Wischen rechts", "Schuss: Länge gibt die Härte, oben oder unten die Ecke"],
	["Lupfer, Steil", "Hoher Pass und Pass in den Lauf"],
	["Ohne Ball", "Tasten wechseln zu Stock, Block und Wechsel"],
	["Move", "Tippen dreht, Ziehen: oben Zorro, unten Tunnel, Seite Drag"],
]

static func adapt(s: ScreenControls) -> void:
	s.set_head("STEUERUNG", "Touch: Tasten im Spiel frei anordnen")
	for c in s.body.get_children():
		c.visible = false
	var v := UI.grow(UI.vbox(6), true, true)
	s.body.add_child(v)
	for r: Array in ROWS:
		var h := UI.hbox(24)
		h.custom_minimum_size.y = 58
		var a := UI.label(r[0], UI.SIZE_BODY, UI.VOLT, "Bold")
		a.custom_minimum_size.x = 280
		h.add_child(a)
		h.add_child(UI.label(r[1], UI.SIZE_BODY, UI.CHALK, "Medium"))
		v.add_child(h)
	var t := MenuTile.new("TASTEN ANORDNEN", "", "", Vector2(0, 92), 36)
	t.pressed.connect(func() -> void: s.add_child(TouchEditor.new()))
	s.body.add_child(t)
	s.first = t
