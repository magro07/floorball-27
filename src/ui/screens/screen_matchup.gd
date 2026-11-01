class_name ScreenMatchup
extends Screen
## Spielvorbereitung: beide Teams, wer spielt was, Regeln, Aufstellung, Anpfiff.

const SIDES := ["Du spielst Heim", "Du spielst Gast", "2 Spieler", "CPU gegen CPU"]

var go: Tile

func _init() -> void:
	super()
	plate_blur = 4.0
	plate_dim = 0.78

func _ready() -> void:
	var t0: Dictionary = Game.teams[int(host.select.home)]
	var t1: Dictionary = Game.teams[int(host.select.away)]
	plate_left = Color(UI.team_color(t0), 0.42)
	plate_right = Color(UI.team_color(t1), 0.42)
	super()

func build() -> void:
	var s: Dictionary = host.select
	set_head({"quick": "SPIELVORBEREITUNG", "shootout": "PENALTYSCHIESSEN", "training": "TRAINING"}[s.mode], "%s gegen %s" % [Game.teams[int(s.home)].name, Game.teams[int(s.away)].name])
	var row := UI.grow(UI.hbox(30), true, true)
	body.add_child(row)
	row.add_child(_side(int(s.home), "HEIM"))
	var mid := UI.grow(UI.vbox(10))
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(mid)
	mid.add_child(OptionRow.choice("Teams", SIDES, _human_mode(), _set_human_mode))
	mid.add_child(OptionRow.choice("Schwierigkeit", Game.LEVELS, int(Game.settings.difficulty), func(i: int): Game.set_setting("difficulty", i)))
	if s.mode == "quick":
		var lens: Array = Game.LENGTHS.map(func(x): return "%d Minuten" % roundi(x / 60.0))
		mid.add_child(OptionRow.choice("Drittellänge", lens, int(Game.settings.length_idx), func(i: int): Game.set_setting("length_idx", i)))
	if s.mode != "shootout":
		var cams: Array = Game.CAMERAS.map(func(c): return Game.CAMERA_NAMES[c])
		mid.add_child(OptionRow.choice("Kamera", cams, Game.CAMERAS.find(Game.settings.camera), func(i: int): Game.set_setting("camera", Game.CAMERAS[i])))
	mid.add_child(UI.spacer(10))
	var lu := UI.hbox(10)
	var a := MenuTile.new("AUFSTELLUNG HEIM", "", "", Vector2(0, 74), 30)
	a.pressed.connect(_lineup.bind(int(s.home)))
	lu.add_child(UI.grow(a))
	var b := MenuTile.new("AUFSTELLUNG GAST", "", "", Vector2(0, 74), 30)
	b.pressed.connect(_lineup.bind(int(s.away)))
	lu.add_child(UI.grow(b))
	mid.add_child(lu)
	mid.add_child(UI.spacer(10))
	go = _Kick.new("ANPFIFF", "", "", Vector2(0, 124), 76)
	go.pressed.connect(func(): host.kickoff())
	mid.add_child(go)
	row.add_child(_side(int(s.away), "GAST"))

func _side(i: int, tag: String) -> Control:
	var t: Dictionary = Game.teams[i]
	var v := UI.vbox(6)
	v.custom_minimum_size.x = 400
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(UI.label(tag, UI.SIZE_BODY, UI.CHALK, "ExtraBoldItalic", HORIZONTAL_ALIGNMENT_CENTER))
	var cr := UI.crest_rect(t, 250)
	cr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(cr)
	var n := UI.display(String(t.name).to_upper(), 42, UI.CHALK, HORIZONTAL_ALIGNMENT_CENTER)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(n)
	v.add_child(UI.label("%s · Platz %d" % [Game.league_name(int(t.league), true), int(t.table.rank)], UI.SIZE_SMALL, UI.CHALK, "Medium", HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.spacer(6))
	var attrs: Dictionary = Game.team_attrs(t)
	v.add_child(StatBar.new("Gesamt", Game.team_rating(t)))
	for k: String in attrs.keys():
		v.add_child(StatBar.new(k, attrs[k]))
	return v

func _human_mode() -> int:
	var h: Array = host.select.humans
	if h[0] and h[1]:
		return 2
	if h[0]:
		return 0
	if h[1]:
		return 1
	return 3

func _set_human_mode(m: int) -> void:
	host.select.humans = [[true, false], [false, true], [true, true], [false, false]][m]

func _lineup(i: int) -> void:
	host.open(func() -> Screen: return ScreenLineup.new(i))

func first_focus() -> Control:
	return go

func hints() -> Array:
	return [["move", "Ändern"], ["accept", "Auswählen"], ["back", "Zurück", go_back]]

class _Kick extends MenuTile:
	func _init(t: String, s: String, ic: String, sz: Vector2, ts: int) -> void:
		super(t, s, ic, sz, ts)
		base = Color(UI.VOLT, 1.0)
		hot = Color(UI.CHALK, 1.0)

	func build() -> void:
		super()
		_title.add_theme_color_override("font_color", UI.CARBON)
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	func focused(_on: bool) -> void:
		_title.add_theme_color_override("font_color", UI.CARBON)
