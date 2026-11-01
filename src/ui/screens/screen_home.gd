class_name ScreenHome
extends Screen
## Hauptmenü: Wortmarke über der Halle, darunter die Kacheln.

var first: Tile

func _init() -> void:
	super()
	plate_blur = 0.0
	plate_dim = 0.1
	plate_sat = 1.0

func _ready() -> void:
	super()
	Sfx.loop("menu_music_loop", "Music", 0.0)
	if not bool(Game.settings.tutorial_done) and not Game.dev_mode:
		_welcome.call_deferred()

## Erster Start: Einführung anbieten, einmalig.
func _welcome() -> void:
	var box := ConfirmBox.new("Willkommen bei Floorball 27. Die Einführung zeigt dir die Steuerung direkt auf dem Feld und dauert nur ein paar Minuten.", "Los geht's", "Später")
	add_child(box)
	box.closed.connect(func(yes: bool):
		Game.set_setting("tutorial_done", true)
		if yes:
			_tutorial())

func _header() -> Control:
	var h := UI.vbox(0)
	h.custom_minimum_size.y = 0
	return h

func build() -> void:
	var scrim := _Scrim.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.show_behind_parent = true
	add_child(scrim)
	move_child(scrim, 0)
	body.add_child(_wordmark())
	body.add_child(UI.grow(UI.spacer(), false, true))
	var big := UI.hbox(14)
	var season_sub := "Alle vier Ligen, Spielplan, Scorerliste"
	var season_team := {}
	if not Game.season.is_empty():
		var me: Dictionary = Game.teams[int(Game.season.team)]
		season_team = me
		if Game.season_finished():
			season_sub = "%s · Saison beendet, Platz %d" % [me.name, Game.season_rank(int(Game.season.team))]
		else:
			season_sub = "%s · Spieltag %d · Platz %d" % [me.name, Game.season_matchday(), Game.season_rank(int(Game.season.team))]
	first = _tile(big, "SCHNELLSPIEL", "Du gegen die CPU, alle 38 Teams", "ball", Vector2(440, 300), 62, _pick.bind("quick", [true, false]))
	var sea := _tile(big, "LIGA-SAISON", season_sub, "table", Vector2(360, 300), 50, _season)
	sea.crest_team = season_team
	var running := FileAccess.file_exists(Game.data_dir + Career.SAVE_FILE)
	_tile(big, "KARRIERE", "Laufbahn fortsetzen" if running else "Eigene Figur, von der 2. Liga nach oben", "flag", Vector2(330, 300), 54, _career)
	var col := UI.vbox(14)
	_tile(col, "PENALTYSCHIESSEN", "Mann gegen Torwart", "goal", Vector2(310, 143), 27, _pick.bind("shootout", [true, false]))
	_tile(col, "TRAINING", "Ohne Uhr und Fouls", "cone", Vector2(310, 143), 32, _pick.bind("training", [true, false]))
	big.add_child(col)
	var col2 := UI.vbox(14)
	_tile(col2, "2 SPIELER", "Tastatur gegen Gamepad", "two", Vector2(310, 143), 32, _pick.bind("quick", [true, true]))
	_tile(col2, "EINFÜHRUNG", "Steuerung in drei Minuten", "pad", Vector2(310, 143), 32, _tutorial)
	big.add_child(col2)
	body.add_child(big)
	body.add_child(UI.spacer(14))
	var small := UI.hbox(14)
	var s1 := _tile(small, "EINSTELLUNGEN", "", "", Vector2(0, 76), 34, func(): host.open(ScreenSettings.new))
	var s2 := _tile(small, "STEUERUNG", "", "", Vector2(0, 76), 34, func(): host.open(ScreenControls.new))
	var s3 := _tile(small, "BEENDEN", "", "", Vector2(0, 76), 34, func(): get_tree().quit())
	for s: MenuTile in [s1, s2, s3]:
		UI.grow(s)
	body.add_child(small)
	body.add_child(UI.spacer(10))

func _tile(parent: Control, t: String, s: String, ic: String, sz: Vector2, ts: int, fn: Callable) -> MenuTile:
	var m := MenuTile.new(t, s, ic, sz, ts)
	m.pressed.connect(fn)
	parent.add_child(m)
	return m

func _wordmark() -> Control:
	var row := UI.hbox(18)
	row.custom_minimum_size.y = 150
	var a := UI.display("FLOORBALL", 124, UI.CHALK)
	var b := UI.display("27", 124, UI.VOLT)
	row.add_child(a)
	row.add_child(b)
	return row

func first_focus() -> Control:
	return first

func hints() -> Array:
	return [["accept", "Auswählen"]]

func go_back() -> void:
	pass

func _pick(mode: String, humans: Array) -> void:
	host.select.mode = mode
	host.select.humans = humans
	host.open(func() -> Screen: return ScreenTeams.new("match"))

func _career() -> void:
	var c := Career.load_saved()
	if c == null:
		host.open(func() -> Screen: return ScreenEditor.new(true))
		return
	Game.enter_career(c)
	host.open(func() -> Screen: return ScreenCareer.new())

func _season() -> void:
	if Game.season.is_empty():
		host.open(func() -> Screen: return ScreenTeams.new("season"))
	else:
		host.open(func() -> Screen: return ScreenSeason.new())

func _tutorial() -> void:
	host.start_tutorial()

class _Scrim extends Control:
	func _draw() -> void:
		# Verlauf nach unten: Kacheln stehen lesbar auf der Halle.
		var h := size.y
		var w := size.x
		var cols := PackedColorArray([Color(UI.CARBON, 0.0), Color(UI.CARBON, 0.0), Color(UI.CARBON, 0.9), Color(UI.CARBON, 0.9)])
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.2), Vector2(w, h * 0.2), Vector2(w, h * 0.72), Vector2(0, h * 0.72)]), cols)
		draw_rect(Rect2(0, h * 0.72, w, h * 0.28), Color(UI.CARBON, 0.9))
		var top := PackedColorArray([Color(UI.CARBON, 0.75), Color(UI.CARBON, 0.75), Color(UI.CARBON, 0.0), Color(UI.CARBON, 0.0)])
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.28), Vector2(0, h * 0.28)]), top)
