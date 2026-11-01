class_name ScreenInterview
extends Screen
## Interview: Reporterfigur, Frage, Antworten mit Ton. Danach zeigt die Karte die Wirkung.

const NAMES := {"moral": "Moral", "trainer": "Trainer", "mates": "Mitspieler", "fans": "Fans"}

var card: Dictionary
var reporter: Dictionary
var tiles: Array[Tile] = []
var answers_box: VBoxContainer
var result: Control
var done := false

func _init() -> void:
	super()
	plate_blur = 5.0
	plate_dim = 0.84

func _ready() -> void:
	card = Game.career.next_step()
	reporter = Career.world.reporters[int(card.get("reporter", 0))]
	plate_left = Color(Color(String(reporter.c)), 0.28)
	super()

func build() -> void:
	set_head("INTERVIEW", "%s · %s" % [reporter.name, reporter.medium])
	var row := UI.grow(UI.hbox(36), true, true)
	body.add_child(row)
	var v := UI.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var fig := LookPreview.new(Vector2(380, 460), true)
	fig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fig.mic = Color(String(reporter.c))
	fig.yaw = -0.18
	v.add_child(fig)
	var woman: bool = (Career.world.names.first_f as Array).has(String(reporter.name).get_slice(" ", 0))
	var hair := {"hair": String(reporter.hair), "style": "bob" if woman else "side", "beard": 0.0}
	fig.show_look(hair, String(reporter.name), woman, 0, "", {"id": "presse", "name": "Presse", "c1": "#272b34", "c2": "#3d424e"}, true)
	v.add_child(UI.label(String(reporter.name), UI.SIZE_LEAD, UI.CHALK, "Bold", HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label(String(reporter.medium), UI.SIZE_SMALL, UI.MUTED, "Medium", HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(v)
	var col := UI.grow(UI.vbox(16), true, true)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var q := UI.label("„%s“" % card.text, UI.SIZE_H2 - 8, UI.CHALK, "Bold")
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.custom_minimum_size.x = 1000
	col.add_child(q)
	col.add_child(UI.spacer(10))
	answers_box = UI.vbox(10)
	col.add_child(answers_box)
	for i in (card.answers as Array).size():
		var a: Dictionary = card.answers[i]
		var t := RowTile.new([[String(a.tone_name).to_upper(), 210, RowTile.LEFT, UI.VOLT, "ExtraBoldItalic"], [String(a.text), 0]], false, 92.0)
		t.pressed.connect(_pick.bind(i))
		answers_box.add_child(t)
		tiles.append(t)
	result = UI.vbox(10)
	result.visible = false
	col.add_child(result)

func _pick(i: int) -> void:
	if done:
		return
	done = true
	var a: Dictionary = card.answers[i]
	var fx: Dictionary = Game.career.answer(i)
	answers_box.visible = false
	var said := UI.label(String(a.text), UI.SIZE_LEAD, UI.MUTED, "Medium")
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = 1000
	result.add_child(said)
	var chips := UI.hbox(14)
	for k: String in NAMES.keys():
		var v := int(fx.get(k, 0))
		if v == 0:
			continue
		chips.add_child(UI.label("%s %+d" % [NAMES[k], v], UI.SIZE_BODY, UI.WIN if v > 0 else UI.SIGNAL, "Bold"))
	result.add_child(chips)
	var go := PrimaryTile.new("WEITER", Vector2(420, 84), 42)
	go.pressed.connect(func(): host.back())
	result.add_child(go)
	result.visible = true
	refresh_hints()
	go.grab_focus.call_deferred()

func first_focus() -> Control:
	return tiles[0] if not tiles.is_empty() else null

## Ein Interview wird nicht weggeklickt, die Antwort gehört dazu.
func go_back() -> void:
	if done:
		host.back()

func hints() -> Array:
	return [["accept", "Weiter" if done else "Antworten"]]
