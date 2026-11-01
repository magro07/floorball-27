class_name ScreenPause
extends Screen
## Pausenmenü: Spielstand oben, Einträge links, das Spiel steht unscharf dahinter.

var hud: MatchHud
var first: Tile

func _init(h: MatchHud) -> void:
	super()
	hud = h

func build() -> void:
	var s: MatchSim = hud.sim
	set_head("PAUSE", "%s  %d : %d  %s" % [s.teams[0].name, s.score[0], s.score[1], s.teams[1].name])
	var row := UI.grow(UI.hbox(30), true, true)
	body.add_child(row)
	var col := UI.vbox(10)
	col.custom_minimum_size.x = 540
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	first = _item(col, "WEITERSPIELEN", "play", hud.close_pause)
	var side := _side()
	if side >= 0:
		_item(col, "AUFSTELLUNG", "lineup", _lineup)
	_item(col, "STATISTIK", "stats", func(): host.open(func() -> Screen: return ScreenStats.new(hud.sim)))
	_item(col, "STEUERUNG", "pad", func(): host.open(ScreenControls.new))
	_item(col, "EINSTELLUNGEN", "gear", func(): host.open(func() -> Screen: return ScreenSettings.new(true)))
	_item(col, "AUFGEBEN", "flag", _give_up)
	row.add_child(UI.grow(UI.spacer()))
	var bug := UI.vbox(10)
	bug.alignment = BoxContainer.ALIGNMENT_CENTER
	bug.custom_minimum_size.x = 560
	row.add_child(bug)
	var sc := UI.hbox(26)
	sc.alignment = BoxContainer.ALIGNMENT_CENTER
	sc.add_child(UI.crest_rect(s.teams[0], 170))
	sc.add_child(UI.display("%d : %d" % [s.score[0], s.score[1]], 110, UI.VOLT))
	sc.add_child(UI.crest_rect(s.teams[1], 170))
	bug.add_child(sc)
	var t := maxf(s.clock, 0.0)
	var when := "Training" if s.free_play else "%d. Drittel · %02d:%02d" % [s.period, int(t) / 60, int(t) % 60]
	bug.add_child(UI.label(when, UI.SIZE_LEAD, UI.CHALK, "SemiBold", HORIZONTAL_ALIGNMENT_CENTER))

func _item(col: Control, t: String, ic: String, fn: Callable) -> Tile:
	var m := MenuTile.new(t, "", ic, Vector2(0, 92), 44)
	m.pressed.connect(fn)
	col.add_child(m)
	return m

func _side() -> int:
	var h: Array = hud.sim.cfg.humans
	return 0 if h[0] else (1 if h[1] else -1)

func _lineup() -> void:
	var side := _side()
	var idx: int = int(hud.sim.cfg.team_idx[side])
	host.open(func() -> Screen: return ScreenLineup.new(idx, side))

func _give_up() -> void:
	var season: bool = hud.sim.cfg.get("season", false)
	var tut: bool = hud.sim.cfg.get("tutorial", false)
	var text := "Die Partie wird beendet und zählt nicht."
	if season:
		text = "Die Partie wird als Niederlage mit 0:5 gewertet."
	elif tut:
		text = "Einführung beenden?"
	var box := ConfirmBox.new(text, "Aufgeben" if not tut else "Beenden", "Weiterspielen")
	add_child(box)
	box.closed.connect(func(yes: bool):
		if yes:
			hud.give_up())

func first_focus() -> Control:
	return first

func go_back() -> void:
	hud.close_pause()

func hints() -> Array:
	return [["accept", "Auswählen"], ["back", "Weiterspielen", go_back]]
