class_name ScreenSeasonStart
extends Screen
## Saisonstart: bei null beginnen oder ab dem echten Tabellenstand weiterspielen.

var idx: int
var first: Tile

func _init(i: int) -> void:
	super()
	idx = i
	plate_blur = 4.5
	plate_dim = 0.8

func _ready() -> void:
	plate_left = Color(UI.team_color(Game.teams[idx]), 0.36)
	super()

func build() -> void:
	var t: Dictionary = Game.teams[idx]
	set_head("SAISON STARTEN", "%s · %s" % [t.name, Game.league_name(int(t.league))])
	head_right.add_child(UI.crest_rect(t, 84))
	var n: int = Game.league_teams(int(t.league)).size()
	var total: int = 2 * (n - 1)
	var tb: Dictionary = t.table
	var row := UI.grow(UI.hbox(22), true, true)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(row)
	first = _choice(row, "AB DEM ECHTEN STAND", "Platz %d mit %d Punkten nach %d Spielen. Noch %d Spieltage, Tabelle und Scorer vom %s." % [int(tb.rank), int(tb.pts), int(tb.g), maxi(0, total - int(tb.g)), _date()], true)
	_choice(row, "BEI NULL STARTEN", "Alle %d Teams mit null Punkten, %d Spieltage mit Hin- und Rückrunde." % [n, total], false)

func _date() -> String:
	var p: PackedStringArray = Game.data_stand.split("-")
	return "%s.%s.%s" % [p[2], p[1], p[0]] if p.size() == 3 else Game.data_stand

func _choice(row: Control, title: String, text: String, real: bool) -> Tile:
	var t := MenuTile.new(title, text, "flag" if real else "ball", Vector2(600, 330), 54)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.pressed.connect(func():
		Game.new_season(idx, real)
		host.replace_all(func() -> Screen: return ScreenSeason.new()))
	row.add_child(t)
	return t

func first_focus() -> Control:
	return first
