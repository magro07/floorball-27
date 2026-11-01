class_name ScreenCareerCard
extends Screen
## Eine Entscheidung oder Nachricht der Karriere: Angebot, Saisonbilanz, Karriereende.

var card: Dictionary
var first: Tile

func _init() -> void:
	super()
	plate_blur = 4.5
	plate_dim = 0.84

func _ready() -> void:
	card = Game.career.next_step()
	if card.kind == "offer":
		plate_left = Color(UI.team_color(Game.teams[int(card.club)]), 0.36)
	super()

func build() -> void:
	match String(card.kind):
		"offer":
			_offer()
		"summary":
			_summary()
		"retire_ask":
			_retire()

func _row(parent: Control, a: String, b: String) -> void:
	var r := UI.hbox(14)
	r.custom_minimum_size.x = 760
	r.add_child(UI.grow(UI.label(a, UI.SIZE_BODY, UI.MUTED, "Medium")))
	r.add_child(UI.label(b, UI.SIZE_BODY, UI.CHALK, "Bold"))
	parent.add_child(r)

func _buttons(yes: String, no: String, on_yes: Callable, on_no: Callable) -> Control:
	var row := UI.hbox(14)
	first = PrimaryTile.new(yes, Vector2(420, 96), 44)
	first.pressed.connect(on_yes)
	row.add_child(first)
	if no != "":
		var n := MenuTile.new(no, "", "", Vector2(320, 96), 36)
		n.pressed.connect(on_no)
		row.add_child(n)
	return row

func _offer() -> void:
	var t: Dictionary = Game.teams[int(card.club)]
	set_head("VERLÄNGERUNG" if card.own else "VERTRAGSANGEBOT", "%s · %s" % [t.name, Game.league_name(Game.career._league_of(int(card.club)))])
	head_right.add_child(UI.crest_rect(t, 84))
	var row := UI.grow(UI.hbox(50), true, true)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(row)
	var cr := UI.crest_rect(t, 300)
	cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cr)
	var v := UI.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(v)
	v.add_child(UI.display(String(t.name).to_upper(), 56, UI.CHALK))
	_row(v, "Laufzeit", "%d Jahr%s" % [int(card.years), "e" if int(card.years) > 1 else ""])
	_row(v, "Gehalt im Monat", "%d €" % int(card.salary))
	_row(v, "Rolle", String(card.role))
	_row(v, "Gesprächspartner", String(card.from))
	v.add_child(UI.spacer(18))
	v.add_child(_buttons("UNTERSCHREIBEN", "ABLEHNEN", _answer.bind(true), _answer.bind(false)))

func _answer(yes: bool) -> void:
	Game.career.answer_offer(yes)
	host.back()

func _summary() -> void:
	var r: Dictionary = card.row
	set_head("SAISONBILANZ %d" % int(r.year), "%s · %s" % [r.team, r.league])
	var v := UI.grow(UI.vbox(10), true, true)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(v)
	v.add_child(UI.display("PLATZ %d" % int(r.rank), 96, UI.VOLT, HORIZONTAL_ALIGNMENT_CENTER))
	var box := UI.vbox(8)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(box)
	_row(box, "Spiele", str(int(r.gp)))
	_row(box, "Tore / Vorlagen", "%d / %d" % [int(r.g), int(r.a)])
	_row(box, "Durchschnittsnote", "%.1f" % float(r.rate))
	for a: String in r.awards:
		box.add_child(UI.label(a, UI.SIZE_BODY, UI.VOLT, "Bold"))
	for e: String in r.events:
		box.add_child(UI.label({"aufstieg": "Aufstieg", "abstieg": "Abstieg", "meister": "Meister"}.get(e, e), UI.SIZE_BODY, UI.CHALK, "Bold"))
	v.add_child(UI.spacer(16))
	var b := _buttons("WEITER", "", func():
		Game.career.dismiss()
		host.back(), Callable())
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(b)

func _retire() -> void:
	var c: Career = Game.career
	set_head("KARRIEREENDE?", "%d Jahre alt, %d Spiele, %d Tore" % [int(c.d.player.age), int(c.d.stats.gp), int(c.d.stats.g)])
	var v := UI.grow(UI.vbox(16), true, true)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(v)
	var t := UI.label("Möchtest du die Laufbahn beenden oder noch ein Jahr dranhängen?", UI.SIZE_LEAD, UI.CHALK, "Medium", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(t)
	var b := _buttons("WEITERSPIELEN", "AUFHÖREN", _stop.bind(false), _stop.bind(true))
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(b)

func _stop(yes: bool) -> void:
	Game.career.answer_retire(yes)
	host.back()

func first_focus() -> Control:
	return first

## Entscheidungen brauchen eine Antwort.
func go_back() -> void:
	pass

func hints() -> Array:
	return [["accept", "Auswählen"]]
