class_name ScreenControls
extends Screen
## Steuerung auf einen Blick, immer passend zur aktuellen Belegung.

var first: Control

func _init() -> void:
	super()
	plate_blur = 4.5
	plate_dim = 0.82

func build() -> void:
	set_head("STEUERUNG", "Aktuelle Belegung für Tastatur und Gamepad")
	var row := UI.grow(UI.hbox(26), true, true)
	body.add_child(row)
	var move := "%s %s %s %s" % [Game.key_label(Game.key_for("up")), Game.key_label(Game.key_for("left")), Game.key_label(Game.key_for("down")), Game.key_label(Game.key_for("right"))]
	row.add_child(_block("MIT BALL", [
		["Laufen", move, "Linker Stick"],
		["Sprint", _k("sprint"), _p("sprint")],
		["Pass (halten = härter)", _k("pass"), _p("pass")],
		["Schuss (halten = härter)", _k("shot"), _p("shot")],
		["Lupfer über die Stöcke", _k("lob"), _p("lob")],
		["Steilpass in den Lauf", _k("through"), _p("through")],
	]))
	row.add_child(_block("OHNE BALL", [
		["Stocheinsatz", _k("shot"), _p("shot")],
		["Blocken", _k("lob"), _p("lob")],
		["Spieler wechseln", "%s oder %s" % [_k("pass"), _k("switch")], "%s oder %s" % [_p("pass"), _p("switch")]],
		["Bully: beim Pfiff drücken", _k("pass"), _p("pass")],
		["Pause", "Esc", "Start"],
	]))
	var moves: Array = []
	for a: Dictionary in Game.BIND_ACTIONS:
		if a.get("group", "") == "move":
			moves.append([a.name, _k(a.id), _p(a.id)])
	row.add_child(_block("MOVES", moves))
	var t := MenuTile.new("BELEGUNG ÄNDERN", "", "", Vector2(0, 80), 36)
	t.pressed.connect(_change)
	body.add_child(t)
	body.add_child(UI.spacer(8))
	first = t

func _change() -> void:
	host.open(func() -> Screen: return ScreenSettings.new(host.has_method("kickoff") == false, 4))

func _k(a: String) -> String:
	return Game.key_label(Game.key_for(a))

func _p(a: String) -> String:
	return Game.pad_label(Game.pad_for(a))

func _block(title: String, rows: Array) -> Control:
	var v := UI.grow(UI.vbox(6), true, true)
	v.add_child(UI.display(title, UI.SIZE_LEAD, UI.VOLT))
	v.add_child(UI.spacer(4))
	var cols := [["", 0], ["Tastatur", 124, RowTile.CENTER], ["Gamepad", 104, RowTile.CENTER]]
	v.add_child(RowTile.header(cols))
	for r: Array in rows:
		var c := _Plain.new([[r[0], 0], [r[1], 124, RowTile.CENTER, UI.CHALK, "Bold"], [r[2], 104, RowTile.CENTER, UI.CHALK, "Bold"]])
		v.add_child(c)
	return v

func first_focus() -> Control:
	return first

func hints() -> Array:
	return [["accept", "Belegung ändern"], ["back", "Zurück", go_back]]

class _Plain extends RowTile:
	func _init(c: Array) -> void:
		super(c, false, 62.0)
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
