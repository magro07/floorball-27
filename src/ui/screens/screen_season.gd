class_name ScreenSeason
extends Screen
## Saison-Zentrale: Übersicht, Tabelle, Spielplan, Ergebnisse, Scorer.

const TABS := ["Übersicht", "Tabelle", "Spielplan", "Ergebnisse", "Scorer"]

var tabs: TabStrip
var page: Control
var first: Control
var start_tab := 0
var view_round := -1
var me: int

func _init(tab := 0) -> void:
	super()
	start_tab = tab
	plate_blur = 4.5
	plate_dim = 0.82

func _ready() -> void:
	me = int(Game.season.team)
	plate_left = Color(UI.team_color(Game.teams[me]), 0.3)
	view_round = (Game.season.results as Array).size() - 1
	super()

func build() -> void:
	var t: Dictionary = Game.teams[me]
	var sub := "%s · %s" % [t.name, Game.league_name(int(t.league))]
	if Game.season.get("mode", "neu") == "real":
		sub += " · ab dem echten Stand"
	set_head("LIGA-SAISON", sub)
	head_right.add_child(_status())
	head_right.add_child(UI.crest_rect(t, 84))
	tabs = TabStrip.new(TABS, start_tab)
	tabs.changed.connect(_tab)
	body.add_child(tabs)
	body.add_child(UI.spacer(12))
	page = UI.grow(Control.new(), true, true)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(page)
	_tab(start_tab)
	if Game.season_note != "":
		Toast.say(self, Game.season_note, UI.SIGNAL)
		Game.season_note = ""

func _status() -> Control:
	var v := UI.vbox(-4)
	var day := "SAISON BEENDET" if Game.season_finished() else "SPIELTAG %d / %d" % [Game.season_matchday(), Game.season_total_days()]
	v.add_child(UI.label(day, UI.SIZE_SMALL, UI.MUTED, "SemiBold", HORIZONTAL_ALIGNMENT_RIGHT))
	v.add_child(UI.label("PLATZ %d" % Game.season_rank(me), UI.SIZE_LEAD, UI.VOLT, "BlackItalic", HORIZONTAL_ALIGNMENT_RIGHT))
	return v

func on_tab(d: int) -> void:
	tabs.step(d)

func _tab(i: int) -> void:
	for c in page.get_children():
		c.queue_free()
	first = null
	match i:
		0:
			_overview()
		1:
			_table()
		2:
			_fixtures()
		3:
			_results()
		4:
			_scorers()
	refresh_hints()
	_grab_first.call_deferred()

func first_focus() -> Control:
	return first

func hints() -> Array:
	var h: Array = [["prev", "Ansicht wechseln"]]
	if tabs != null and tabs.index == 3:
		h.append(["alt", "Spieltag zurück", on_alt])
		h.append(["info", "Spieltag vor", on_info])
	h.append(["back", "Hauptmenü", go_back])
	return h

func go_back() -> void:
	Sfx.play("ui_back", -5.0)
	host.home()

func on_alt() -> void:
	if tabs.index == 3 and view_round > 0:
		view_round -= 1
		_tab(3)

func on_info() -> void:
	if tabs.index == 3 and view_round < (Game.season.results as Array).size() - 1:
		view_round += 1
		_tab(3)

func _scroll() -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	page.add_child(sc)
	var pad := UI.grow(UI.margin(6, 6, 12, 6))
	sc.add_child(pad)
	var v := UI.vbox(6)
	pad.add_child(v)
	return v

# ---------------------------------------------------------------- Übersicht

func _overview() -> void:
	var row := UI.hbox(24)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_child(row)
	var left := UI.grow(UI.vbox(14), true, true)
	row.add_child(left)
	if Game.season_finished():
		_end_card(left)
	else:
		_next_card(left)
	var right := UI.vbox(8)
	right.custom_minimum_size.x = 640
	row.add_child(right)
	right.add_child(UI.label("TABELLE", UI.SIZE_SMALL, UI.MUTED))
	var t := Game.sorted_table()
	var at := Game.season_rank(me) - 1
	var from := clampi(at - 2, 0, maxi(0, t.size() - 5))
	for i in range(from, mini(from + 5, t.size())):
		var r: Dictionary = t[i]
		var tm: Dictionary = Game.teams[int(r.team)]
		var c := _Static.new([[str(i + 1), 32, RowTile.RIGHT, UI.MUTED], [tm, 40], [String(tm.name), 0], [str(int(r.p)), 40, RowTile.RIGHT, UI.MUTED], [str(int(r.pts)), 50, RowTile.RIGHT, UI.CHALK, "ExtraBold"]], int(r.team) == me)
		right.add_child(c)
	right.add_child(UI.spacer(14))
	right.add_child(UI.label("FORM", UI.SIZE_SMALL, UI.MUTED))
	var form := _Form.new(Game.own_form(5))
	form.custom_minimum_size.y = 52
	right.add_child(form)
	right.add_child(UI.spacer(14))
	right.add_child(UI.label("TOP-SCORER DER LIGA", UI.SIZE_SMALL, UI.MUTED))
	for e: Dictionary in Game.top_scorers(3):
		var tm: Dictionary = Game.teams[int(e.team)]
		right.add_child(_Static.new([[tm, 40], [String(e.name), 0], [str(int(e.g) + int(e.a)), 50, RowTile.RIGHT, UI.VOLT, "ExtraBold"]], false))

func _next_card(left: Control) -> void:
	var g := Game.season_next_game()
	var home: Dictionary = Game.teams[g[0]]
	var away: Dictionary = Game.teams[g[1]]
	left.add_child(UI.label("NÄCHSTES SPIEL · SPIELTAG %d" % Game.season_matchday(), UI.SIZE_SMALL, UI.MUTED))
	var m := UI.grow(_Panel.new(), true, true)
	left.add_child(m)
	var r := UI.hbox(20)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(r)
	r.add_child(_mini_side(home))
	r.add_child(UI.display("GEGEN", UI.SIZE_LEAD, UI.VOLT, HORIZONTAL_ALIGNMENT_CENTER))
	r.add_child(_mini_side(away))
	var go := MenuTile.new("SPIEL STARTEN", "", "", Vector2(0, 104), 58)
	go.base = Color(UI.VOLT, 1.0)
	go.hot = Color(UI.CHALK, 1.0)
	go.pressed.connect(func(): host.play_season_game(g))
	left.add_child(go)
	go.ready.connect(func():
		go._title.add_theme_color_override("font_color", UI.CARBON)
		go._title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER)
	go.focus_entered.connect(func(): go._title.add_theme_color_override("font_color", UI.CARBON), CONNECT_DEFERRED)
	go.focus_exited.connect(func(): go._title.add_theme_color_override("font_color", UI.CARBON), CONNECT_DEFERRED)
	first = go
	var bt := UI.hbox(14)
	var lu := MenuTile.new("AUFSTELLUNG", "", "", Vector2(0, 78), 34)
	lu.pressed.connect(func(): host.open(func() -> Screen: return ScreenLineup.new(me)))
	bt.add_child(UI.grow(lu))
	var q := MenuTile.new("SAISON ABBRECHEN", "", "", Vector2(0, 78), 34)
	q.pressed.connect(_abort)
	bt.add_child(UI.grow(q))
	left.add_child(bt)

func _mini_side(t: Dictionary) -> Control:
	var v := UI.vbox(8)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size.x = 400
	var cr := UI.crest_rect(t, 190)
	cr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(cr)
	var n := UI.label(String(t.name), UI.SIZE_LEAD, UI.CHALK, "Bold", HORIZONTAL_ALIGNMENT_CENTER)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(n)
	var rank := Game.season_rank(Game.teams.find(t))
	v.add_child(UI.label("Platz %d · Stärke %d" % [rank, Game.team_rating(t)], UI.SIZE_SMALL, UI.MUTED, "Medium", HORIZONTAL_ALIGNMENT_CENTER))
	return v

func _end_card(left: Control) -> void:
	var rank := Game.season_rank(me)
	var t := Game.sorted_table()
	var champ: Dictionary = Game.teams[int(t[0].team)]
	left.add_child(UI.label("SAISONENDE", UI.SIZE_SMALL, UI.MUTED))
	var m := UI.grow(_Panel.new(), true, true)
	left.add_child(m)
	var v := UI.vbox(10)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(v)
	var cr := UI.crest_rect(champ, 220)
	cr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(cr)
	v.add_child(UI.display("MEISTER!" if rank == 1 else "PLATZ %d" % rank, UI.SIZE_H1, UI.VOLT, HORIZONTAL_ALIGNMENT_CENTER))
	var line := "Du holst den Titel mit %d Punkten." % int(t[0].pts) if rank == 1 else "Meister wird %s mit %d Punkten." % [champ.name, int(t[0].pts)]
	v.add_child(UI.label(line, UI.SIZE_LEAD, UI.CHALK, "SemiBold", HORIZONTAL_ALIGNMENT_CENTER))
	var bt := UI.hbox(14)
	var again := MenuTile.new("NEUE SAISON", "", "", Vector2(0, 90), 40)
	again.pressed.connect(func():
		Game.delete_season()
		host.home.call_deferred()
		host.open.call_deferred(func() -> Screen: return ScreenTeams.new("season")))
	bt.add_child(UI.grow(again))
	var same := MenuTile.new("MIT %s WEITER" % String(Game.teams[me].abbr), "", "", Vector2(0, 90), 40)
	same.pressed.connect(func():
		Game.new_season(me, false)
		host.replace_all(func() -> Screen: return ScreenSeason.new()))
	bt.add_child(UI.grow(same))
	left.add_child(bt)
	first = same

func _abort() -> void:
	var box := ConfirmBox.new("Die Saison wird gelöscht und lässt sich nicht wiederherstellen.", "Saison löschen")
	add_child(box)
	box.closed.connect(func(yes: bool):
		if yes:
			Game.delete_season()
			host.home())

# ---------------------------------------------------------------- Tabelle

func _table() -> void:
	var cols := [["#", 36, RowTile.RIGHT], ["@", 40], ["Team", 0], ["Sp", 50, RowTile.RIGHT], ["S", 50, RowTile.RIGHT], ["SnV", 50, RowTile.RIGHT], ["NnV", 50, RowTile.RIGHT], ["N", 50, RowTile.RIGHT], ["Tore", 100, RowTile.RIGHT], ["Diff", 70, RowTile.RIGHT], ["Pkt", 70, RowTile.RIGHT]]
	var wrap := UI.vbox(4)
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_child(wrap)
	wrap.add_child(RowTile.header(cols))
	var rank := 0
	var mine: Control = null
	var hgt: float = 56.0 if (Game.season.table as Array).size() <= 10 else 50.0
	for r: Dictionary in Game.sorted_table():
		rank += 1
		var tm: Dictionary = Game.teams[int(r.team)]
		var d: int = int(r.gf) - int(r.ga)
		var row := RowTile.new([[str(rank), 36, RowTile.RIGHT, UI.MUTED], [tm, 40], [String(tm.name), 0], [int(r.p), 50, RowTile.RIGHT], [int(r.w), 50, RowTile.RIGHT], [int(r.otw), 50, RowTile.RIGHT], [int(r.otl), 50, RowTile.RIGHT], [int(r.l), 50, RowTile.RIGHT], ["%d:%d" % [int(r.gf), int(r.ga)], 100, RowTile.RIGHT], ["%+d" % d, 70, RowTile.RIGHT, UI.MUTED], [int(r.pts), 70, RowTile.RIGHT, UI.VOLT, "ExtraBold"]], int(r.team) == me, hgt)
		wrap.add_child(row)
		if int(r.team) == me:
			mine = row
	first = mine

# ---------------------------------------------------------------- Spielplan

func _fixtures() -> void:
	var v := _scroll()
	var next: Control = null
	for e: Dictionary in Game.own_fixtures():
		var h: Dictionary = Game.teams[int(e.home)]
		var a: Dictionary = Game.teams[int(e.away)]
		var score := "–:–"
		var col := UI.MUTED
		if e.played:
			score = "%d:%d%s" % [e.gh, e.ga, " n.V." if e.extra else ""]
			var mine: int = e.gh if e.home == me else e.ga
			var other: int = e.ga if e.home == me else e.gh
			col = UI.WIN if mine > other else UI.SIGNAL
		var row := RowTile.new([["ST %d" % Game.season_matchday(int(e.round)), 90, RowTile.LEFT, UI.MUTED], [String(h.name), 0, RowTile.RIGHT], [h, 40], [score, 130, RowTile.CENTER, col, "ExtraBold"], [a, 40], [String(a.name), 0]], not e.played and next == null)
		v.add_child(row)
		if not e.played and next == null:
			next = row
		if first == null:
			first = row
	if next != null:
		first = next

# ---------------------------------------------------------------- Ergebnisse

func _results() -> void:
	var res: Array = Game.season.results
	if res.is_empty():
		page.add_child(_note("Noch kein Spieltag gespielt."))
		return
	view_round = clampi(view_round, 0, res.size() - 1)
	var wrap := UI.vbox(6)
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_child(wrap)
	wrap.add_child(UI.label("SPIELTAG %d" % Game.season_matchday(view_round), UI.SIZE_LEAD, UI.CHALK, "ExtraBoldItalic"))
	wrap.add_child(UI.spacer(4))
	for g: Array in res[view_round]:
		var h: Dictionary = Game.teams[int(g[0])]
		var a: Dictionary = Game.teams[int(g[1])]
		var mine: bool = int(g[0]) == me or int(g[1]) == me
		var row := RowTile.new([[String(h.name), 0, RowTile.RIGHT], [h, 54], ["%d:%d" % [int(g[2]), int(g[3])], 140, RowTile.CENTER, UI.VOLT, "ExtraBold"], [a, 54], [String(a.name), 0], ["n.V." if bool(g[4]) else "", 60, RowTile.RIGHT, UI.MUTED]], mine, 64.0)
		wrap.add_child(row)
		if first == null or mine:
			first = row

# ---------------------------------------------------------------- Scorer

func _scorers() -> void:
	var list := Game.top_scorers(30)
	if list.is_empty():
		page.add_child(_note("Noch keine Tore in dieser Saison."))
		return
	var cols := [["#", 36, RowTile.RIGHT], ["@", 40], ["Spieler", 0], ["Team", 260], ["Sp", 50, RowTile.RIGHT], ["T", 50, RowTile.RIGHT], ["V", 50, RowTile.RIGHT], ["Pkt", 70, RowTile.RIGHT]]
	page.add_child(RowTile.header(cols))
	var v := _scroll()
	(v.get_parent().get_parent() as Control).offset_top = 38
	var rank := 0
	for e: Dictionary in list:
		rank += 1
		var tm: Dictionary = Game.teams[int(e.team)]
		var mine := int(e.team) == me
		var row := RowTile.new([[str(rank), 36, RowTile.RIGHT, UI.MUTED], [tm, 40], [String(e.name), 0], [String(tm.abbr), 260, RowTile.LEFT, UI.MUTED], [Game.scorer_games(e), 50, RowTile.RIGHT], [int(e.g), 50, RowTile.RIGHT], [int(e.a), 50, RowTile.RIGHT], [int(e.g) + int(e.a), 70, RowTile.RIGHT, UI.VOLT, "ExtraBold"]], mine)
		v.add_child(row)
		if first == null:
			first = row

func _note(t: String) -> Control:
	var l := UI.label(t, UI.SIZE_LEAD, UI.MUTED, "Medium", HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	return l

class _Panel extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 18.0), Color(UI.GRAPHITE, 0.92))

## Zeile ohne Fokus für die Übersicht.
class _Static extends RowTile:
	func _init(c: Array, is_mine: bool) -> void:
		super(c, is_mine, 48.0)
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

class _Form extends Control:
	var items: Array

	func _init(list: Array) -> void:
		items = list
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UI.font("ExtraBold")
		if items.is_empty():
			draw_string(UI.font("Medium"), Vector2(0, 32), "Noch keine Spiele", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.SIZE_SMALL, UI.DIM)
		for i in items.size():
			var s: String = items[i]
			var c: Color = UI.WIN if s.begins_with("S") else UI.SIGNAL
			UI.fill_slab(self, UI.slab(72, 46, 8, i * 80.0, 0), c)
			draw_string(f, Vector2(i * 80.0, 32), s, HORIZONTAL_ALIGNMENT_CENTER, 72, UI.SIZE_SMALL, UI.CARBON)
