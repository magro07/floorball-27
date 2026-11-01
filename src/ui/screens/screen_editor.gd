class_name ScreenEditor
extends Screen
## Spieler-Editor: Person, Gesicht, Körper, Ausrüstung, rechts das echte 3D-Modell.
## Neu: führt weiter zur Vereinswahl. Sonst ändert er die laufende Karriere.

const TABS := ["Person", "Gesicht", "Körper", "Ausrüstung"]
const STYLES_M := ["crop", "side", "buzz", "quiff", "messy", "spike"]
const STYLES_F := ["ponytail", "bun", "bob", "long", "braid"]
const STYLE_NAMES := {"crop": "Kurz", "side": "Seitenscheitel", "buzz": "Stoppeln", "quiff": "Tolle", "messy": "Wuschelig", "spike": "Stacheln",
	"ponytail": "Pferdeschwanz", "bun": "Dutt", "bob": "Bob", "long": "Lang", "braid": "Zopf"}
const SKIN_NAMES := ["Hell 1", "Hell 2", "Hell 3", "Mittel 1", "Mittel 2", "Hell 4", "Mittel 3", "Dunkel 1", "Hell 5", "Dunkel 2"]
const HAIR_NAMES := ["Dunkelbraun", "Braun", "Hellbraun", "Dunkelblond", "Blond", "Schwarz", "Rot", "Kastanie"]
const COLORS := ["#e8e9ee", "#14151a", "#e0342c", "#1d56c9", "#f2c21a", "#17a35c", "#ee6a1d", "#b93ad0", "#ff2a8a", "#26b8ff"]
const COLOR_NAMES := ["Weiß", "Schwarz", "Rot", "Blau", "Gelb", "Grün", "Orange", "Lila", "Pink", "Himmelblau"]
const BEARDS := [0.0, 0.35, 0.95]
const BEARD_NAMES := ["Kein Bart", "Stoppeln", "Vollbart"]
const FACE := [["jaw", "Kiefer"], ["chin", "Kinn"], ["nose", "Nase"], ["cheek", "Wangen"], ["brow", "Brauen"], ["lips", "Lippen"]]

static var draft: Dictionary = {}  ## Neue Figur, bleibt beim Zurück aus der Vereinswahl erhalten.

var is_new: bool
var f: Dictionary = {}
var tabs: TabStrip
var page: VBoxContainer
var preview: LookPreview
var first: Control
var name_edit: LineEdit
var _keep_row := 0

func _init(new_career := true) -> void:
	super()
	is_new = new_career
	plate_blur = 4.5
	plate_dim = 0.84

func _ready() -> void:
	Career.load_world()
	if is_new and not draft.is_empty():
		f = draft
	elif is_new:
		var r := RandomNumberGenerator.new()
		r.randomize()
		var woman := false
		draft = {"first": _rand(r, Career.world.names.first_m), "last": _rand(r, Career.world.names.last), "num": r.randi_range(2, 99), "pos": "C", "hand": "R", "woman": woman,
			"look": {"skin": PlayerKit.SKINS[0], "hair": PlayerKit.HAIRS[0], "style": STYLES_M[0], "beard": 0.0, "shoe": COLORS[0], "stick": COLORS[8], "shaft": COLORS[1], "sock": COLORS[0],
				"height": 1.0, "build": 0.0, "jubel": "celebrate", "morph": {}}}
		f = draft
	else:
		f = Game.career.d.player
	super()

static func _rand(r: RandomNumberGenerator, list: Array) -> String:
	return list[r.randi_range(0, list.size() - 1)]

func build() -> void:
	set_head("NEUE FIGUR" if is_new else "FIGUR BEARBEITEN", "Aussehen, Ausrüstung und Jubel, später jederzeit änderbar")
	var row := UI.grow(UI.hbox(30), true, true)
	body.add_child(row)
	var left := UI.grow(UI.vbox(10), true, true)
	row.add_child(left)
	tabs = TabStrip.new(TABS, 0)
	tabs.changed.connect(_tab)
	left.add_child(tabs)
	var scroll := UI.grow(ScrollContainer.new(), true, true)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	left.add_child(scroll)
	page = UI.grow(UI.vbox(8))
	scroll.add_child(page)
	var go := PrimaryTile.new("WEITER ZUM VEREIN" if is_new else "FERTIG", Vector2(0, 88), 42)
	go.pressed.connect(_done)
	left.add_child(go)
	var v := UI.vbox(4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	preview = LookPreview.new(Vector2(600, 800))
	v.add_child(preview)
	v.add_child(UI.label("Ziehen oder R und F zum Drehen", UI.SIZE_TINY, UI.MUTED, "Medium", HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(v)
	_tab(0)
	_redraw()

func _team() -> Dictionary:
	if not is_new:
		return Game.career.team()
	var list: Array = Career.START_LEAGUES[bool(f.woman)]
	return Game.teams[Game.league_teams(list[0])[0]]

func _redraw() -> void:
	preview.show_look(f.look, "%s %s" % [f.first, f.last], f.woman, int(f.num), String(f.last), _team())

func _set_look(k: String, v: Variant) -> void:
	f.look[k] = v
	_redraw()

func _idx(list: Array, v: Variant) -> int:
	return maxi(0, list.find(v))

func _add(r: Control) -> void:
	page.add_child(r)
	if first == null:
		first = r

func _tab(i: int) -> void:
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()
	first = null
	match i:
		0:
			_person()
		1:
			_face()
		2:
			_bodyshape()
		3:
			_gear()
	refresh_hints()
	_grab_first.call_deferred()

func _person() -> void:
	var n: Dictionary = Career.world.names
	if is_new:
		_add(OptionRow.choice("Figur", ["Mann", "Frau"], int(f.woman), func(i: int):
			f.woman = i == 1
			var styles: Array = STYLES_F if f.woman else STYLES_M
			f.look.style = styles[0]
			f.first = _rand_name()
			_tab(0)
			_redraw()))
	var firsts: Array = (n.first_f if f.woman else n.first_m).duplicate()
	if not firsts.has(f.first):
		firsts.push_front(f.first)
	var lasts: Array = (n.last as Array).duplicate()
	if not lasts.has(f.last):
		lasts.push_front(f.last)
	_add(OptionRow.choice("Vorname", firsts, firsts.find(f.first), func(i: int):
		f.first = firsts[i]
		_redraw()))
	_add(OptionRow.choice("Nachname", lasts, lasts.find(f.last), func(i: int):
		f.last = lasts[i]
		_redraw()))
	var own := MenuTile.new("EIGENEN NAMEN EINGEBEN", "", "", Vector2(0, 66), 26)
	own.pressed.connect(_type_name)
	page.add_child(own)
	var nums: Array = range(1, 100).map(func(x): return str(x))
	_add(OptionRow.choice("Nummer", nums, int(f.num) - 1, func(i: int):
		f.num = i + 1
		_redraw()))
	var pos_names: Array = Career.POSITIONS.map(func(p): return Career.POS_NAMES[p])
	_add(OptionRow.choice("Position", pos_names, Career.POSITIONS.find(f.pos), func(i: int): f.pos = Career.POSITIONS[i]))
	_add(OptionRow.choice("Schusshand", ["Rechts", "Links"], 0 if f.hand == "R" else 1, func(i: int): f.hand = "R" if i == 0 else "L"))
	var jub: Array = Career.world.jubel
	var ids: Array = jub.map(func(j): return j.id)
	_add(OptionRow.choice("Torjubel", jub.map(func(j): return j.name), _idx(ids, f.look.get("jubel", "celebrate")), func(i: int):
		_set_look("jubel", ids[i])
		preview.cheer.call_deferred(ids[i])))

func _rand_name() -> String:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return _rand(r, Career.world.names.first_f if f.woman else Career.world.names.first_m)

## Tastatur: freie Eingabe. Am Gamepad bleiben die Namenslisten.
func _type_name() -> void:
	if name_edit != null:
		return
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Vorname Nachname, Enter zum Übernehmen"
	name_edit.text = "%s %s" % [f.first, f.last]
	name_edit.max_length = 28
	name_edit.custom_minimum_size.y = 66
	page.add_child(name_edit)
	page.move_child(name_edit, 0)
	name_edit.grab_focus()
	name_edit.text_submitted.connect(func(t: String):
		var parts := t.strip_edges().split(" ", false)
		if parts.size() >= 2:
			f.first = parts[0]
			f.last = " ".join(parts.slice(1))
		name_edit = null
		_tab(0)
		_redraw())

func _face() -> void:
	f.look.merge({"morph": {}})
	var skins: Array = PlayerKit.SKINS
	_add(OptionRow.choice("Hautton", SKIN_NAMES, _idx(skins, f.look.get("skin", "")), func(i: int): _set_look("skin", skins[i])))
	var styles: Array = STYLES_F if f.woman else STYLES_M
	_add(OptionRow.choice("Frisur", styles.map(func(s): return STYLE_NAMES[s]), _idx(styles, f.look.get("style", "")), func(i: int): _set_look("style", styles[i])))
	var hairs: Array = PlayerKit.HAIRS
	_add(OptionRow.choice("Haarfarbe", HAIR_NAMES, _idx(hairs, f.look.get("hair", "")), func(i: int): _set_look("hair", hairs[i])))
	if not f.woman:
		_add(OptionRow.choice("Bart", BEARD_NAMES, _idx(BEARDS, float(f.look.get("beard", 0.0))), func(i: int): _set_look("beard", BEARDS[i])))
	for row: Array in FACE:
		var k: String = row[0]
		_add(OptionRow.percent(row[1], float(f.look.morph.get(k, 0.4)), func(v: float):
			f.look.morph[k] = v
			_redraw()))

func _bodyshape() -> void:
	# Regler 0..1 auf echte Maße: 165 bis 200 cm, schmal bis kräftig.
	_add(OptionRow.percent("Körpergröße", remap(float(f.look.get("height", 1.0)), 0.92, 1.08, 0.0, 1.0), func(v: float): _set_look("height", lerpf(0.92, 1.08, v))))
	_add(OptionRow.percent("Statur", remap(float(f.look.get("build", 0.0)), -1.0, 1.0, 0.0, 1.0), func(v: float): _set_look("build", lerpf(-1.0, 1.0, v))))

func _gear() -> void:
	for row: Array in [["Schläger", "shaft"], ["Schaufel", "stick"], ["Schuhe", "shoe"], ["Stutzen", "sock"]]:
		var k: String = row[1]
		_add(OptionRow.choice(row[0], COLOR_NAMES, _idx(COLORS, f.look.get(k, "")), func(i: int): _set_look(k, COLORS[i])))

func on_tab(d: int) -> void:
	tabs.step(d)

func on_alt() -> void:
	preview.rotate_by(-0.5)

func on_info() -> void:
	preview.rotate_by(0.5)

func first_focus() -> Control:
	return first

func _done() -> void:
	f.name = "%s %s" % [f.first, f.last]
	if is_new:
		host.open(func() -> Screen: return ScreenCareerNew.new(f))
	else:
		Game.career.save()
		host.back()

func hints() -> Array:
	return [["prev", "Bereich wechseln"], ["alt", "Drehen", on_alt], ["start", "Weiter" if is_new else "Fertig", _done], ["back", "Zurück", go_back]]

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("menu_start") and is_visible_in_tree():
		_done()
		get_viewport().set_input_as_handled()
		return
	super(e)

func go_back() -> void:
	if not is_new:
		f.name = "%s %s" % [f.first, f.last]
		Game.career.save()
	super()
