class_name ScreenCareer
extends Screen
## Karrierezentrale: Nächster Schritt, Kalender, Postfach, Schlagzeilen, Profil, Tabelle.

const TABS := ["Zentrale", "Kalender", "Postfach", "Schlagzeilen", "Transfers", "Profil", "Tabelle"]
const PLANS := {"schluessel": "Fest eingeplant", "kader": "Teil des Kaders", "abgabe": "Darf gehen"}

var c: Career
var tabs: TabStrip
var page: Control
var first: Control
var start_tab := 0
var mail_text: Label
var mail_head: Label

func _init(tab := 0) -> void:
	super()
	start_tab = tab
	plate_blur = 4.5
	plate_dim = 0.84

func _ready() -> void:
	c = Game.career
	plate_left = Color(UI.team_color(c.team()), 0.3)
	super()

func build() -> void:
	var p: Dictionary = c.d.player
	set_head("KARRIERE", "%s · #%d · %s · %s" % [p.name, int(p.num), c.team().name, Game.league_name(c.league_id())])
	var st := UI.vbox(-4)
	st.add_child(UI.label("SAISON %d · %d" % [int(c.d.season_no), int(c.d.year)], UI.SIZE_SMALL, UI.MUTED, "SemiBold", HORIZONTAL_ALIGNMENT_RIGHT))
	st.add_child(UI.label("PLATZ %d" % Game.season_rank(int(c.d.team)), UI.SIZE_LEAD, UI.VOLT, "BlackItalic", HORIZONTAL_ALIGNMENT_RIGHT))
	head_right.add_child(st)
	head_right.add_child(UI.crest_rect(c.team(), 84))
	tabs = TabStrip.new(TABS, start_tab)
	tabs.changed.connect(_tab)
	body.add_child(tabs)
	body.add_child(UI.spacer(12))
	page = UI.grow(Control.new(), true, true)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(page)
	_tab(start_tab)

func on_tab(d: int) -> void:
	tabs.step(d)

func _tab(i: int) -> void:
	for n in page.get_children():
		page.remove_child(n)
		n.queue_free()
	first = null
	match i:
		0:
			_hub()
		1:
			_calendar()
		2:
			_mail()
		3:
			_news()
		4:
			_transfers()
		5:
			_profile()
		6:
			_table()
	refresh_hints()
	_grab_first.call_deferred()

func first_focus() -> Control:
	return first

func _fill(n: Control) -> Control:
	n.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_child(n)
	n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return n

func _scroll() -> VBoxContainer:
	var s: ScrollContainer = _fill(ScrollContainer.new())
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = true
	var v := UI.grow(UI.vbox(6))
	s.add_child(v)
	return v

# ---------------------------------------------------------------- Zentrale

## Text und Ziel des großen Knopfes.
func _step_text(s: Dictionary) -> Array:
	match String(s.kind):
		"interview":
			return ["INTERVIEW", Career.world.reporters[int(s.get("reporter", 0))].name + " wartet auf dich"]
		"offer":
			return ["VERTRAGSANGEBOT", String(Game.teams[int(s.club)].name)]
		"summary":
			return ["SAISONBILANZ", "Das Jahr im Rückblick"]
		"retire_ask":
			return ["ZUKUNFT", "Weiterspielen oder aufhören?"]
		"training":
			return ["TRAINING", "Schwerpunkt der Woche wählen"]
		"match":
			var g: Array = s.game
			return ["SPIELTAG %d" % Game.season_matchday(), "%s gegen %s" % [Game.teams[int(g[0])].name, Game.teams[int(g[1])].name]]
		"new_season":
			return ["NÄCHSTE SAISON", "Vorbereitung auf %d" % (int(c.d.year) + 1)]
	return ["KARRIERE BEENDET", "Danke für die Laufbahn"]

func _hub() -> void:
	var row: Control = _fill(UI.hbox(26))
	var left := UI.grow(UI.vbox(12), true, true)
	left.size_flags_stretch_ratio = 1.5
	row.add_child(left)
	var s := c.next_step()
	var txt := _step_text(s)
	var go := MenuTile.new(String(txt[0]), String(txt[1]), "play", Vector2(0, 240), 70)
	go.pressed.connect(_go)
	left.add_child(go)
	first = go
	left.add_child(_status())
	left.add_child(UI.spacer(4))
	left.add_child(UI.label("LETZTE SPIELE", UI.SIZE_TINY, UI.MUTED))
	var done: Array = c.calendar().filter(func(e): return e.done)
	for e: Dictionary in done.slice(-3):
		var mine: bool = int(e.home) == int(c.d.team)
		var other: Dictionary = Game.teams[int(e.away if mine else e.home)]
		var own := "%d T, %d V, Note %.1f" % [int(e.g), int(e.a), float(e.rate)] if e.has("g") and float(e.rate) > 0.0 else "nicht gespielt"
		left.add_child(UI.label("ST %d  %s  %d:%d  %s" % [int(e.day), other.name, int(e.gh), int(e.ga), own], UI.SIZE_SMALL, UI.CHALK, "Medium"))
	if done.is_empty():
		left.add_child(UI.label("Noch kein Spiel", UI.SIZE_SMALL, UI.MUTED, "Medium"))
	if c.d.ended:
		var fresh := MenuTile.new("NEUE KARRIERE", "Der Spielstand wird ersetzt", "flag", Vector2(0, 120), 40)
		fresh.pressed.connect(_fresh)
		left.add_child(fresh)
	var right := UI.grow(UI.vbox(10), true, true)
	row.add_child(right)
	right.add_child(_game_card())
	right.add_child(UI.label("SCHLAGZEILEN", UI.SIZE_TINY, UI.MUTED))
	for n: Dictionary in (c.d.news as Array).slice(0, 5):
		var l := UI.label(String(n.text), UI.SIZE_BODY - 2, UI.CHALK, "SemiBold")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(l)
	var u := c.unread()
	if u > 0:
		right.add_child(UI.spacer(6))
		right.add_child(UI.label("%d ungelesene Nachricht%s" % [u, "en" if u > 1 else ""], UI.SIZE_BODY - 2, UI.VOLT, "Bold"))

func _status() -> Control:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 26)
	var r: Dictionary = c.d.rel
	var p: Dictionary = c.d.player
	var list: Array = [["Moral", r.moral], ["Trainer", r.trainer], ["Mitspieler", r.mates], ["Fans", r.fans], ["Form", (float(p.form) + 1.0) * 50.0], ["Kraft", p.fit]]
	for e: Array in list:
		var b := StatBar.new(e[0], float(e[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(b)
	return g

func _game_card() -> Control:
	var v := UI.vbox(4)
	var g: Array = Game.season_next_game()
	if g.is_empty():
		v.add_child(UI.label("Saison beendet", UI.SIZE_LEAD, UI.MUTED, "Bold"))
		return v
	var h := UI.hbox(14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(UI.crest_rect(Game.teams[int(g[0])], 96))
	h.add_child(UI.display("GEGEN", 34, UI.MUTED))
	h.add_child(UI.crest_rect(Game.teams[int(g[1])], 96))
	v.add_child(h)
	var info := "Reihe %d · %s" % [int(c.d.line), "verletzt" if c.injured() else ("Derby" if c.is_derby(int(g[0]), int(g[1])) else "Liga")]
	v.add_child(UI.label(info, UI.SIZE_SMALL, UI.MUTED, "Medium", HORIZONTAL_ALIGNMENT_CENTER))
	return v

func _go() -> void:
	var s := c.next_step()
	match String(s.kind):
		"interview":
			host.open(ScreenInterview.new)
		"offer", "summary", "retire_ask":
			host.open(ScreenCareerCard.new)
		"training":
			host.open(ScreenTraining.new)
		"match":
			if c.injured():
				c.sim_match()
				Toast.say(self, "Verletzt: Spiel wird ohne dich gewertet.", UI.SIGNAL)
				_tab(0)
			else:
				host.prepare_career_game()
		"new_season":
			c.next_season()
			host.replace(func() -> Screen: return ScreenCareer.new())

func _fresh() -> void:
	var box := ConfirmBox.new("Neue Karriere beginnen? Dieser Spielstand wird gelöscht.", "Neu beginnen", "Abbrechen")
	add_child(box)
	box.closed.connect(func(yes: bool):
		if yes:
			Game.leave_career()
			Career.delete_saved()
			host.replace(func() -> Screen: return ScreenEditor.new(true)))

# ---------------------------------------------------------------- Listen

func _calendar() -> void:
	var v := _scroll()
	for e: Dictionary in c.calendar():
		var mine: bool = e.next
		var home: bool = int(e.home) == int(c.d.team)
		var other: Dictionary = Game.teams[int(e.away if home else e.home)]
		var res := "–"
		if e.has("gh"):
			res = "%d:%d%s" % [int(e.gh), int(e.ga), " n.V." if e.get("extra", false) else ""]
		var own := ""
		if e.has("g"):
			own = "%d T %d V · Note %.1f" % [int(e.g), int(e.a), float(e.rate)]
		var label := "Nächstes Spiel" if mine else ("Derby" if e.derby else "")
		var t := RowTile.new([["ST %d" % int(e.day), 90, RowTile.LEFT, UI.MUTED], [other, 0], [String(other.name), 0], ["Heim" if home else "Gast", 80, RowTile.LEFT, UI.MUTED],
			[res, 120, RowTile.CENTER, UI.VOLT, "ExtraBold"], [own, 240, RowTile.LEFT, UI.MUTED], [label, 170, RowTile.LEFT, UI.VOLT]], mine, 50.0)
		v.add_child(t)
		if mine or first == null:
			first = t

func _mail() -> void:
	var row: Control = _fill(UI.hbox(24))
	var s := UI.grow(ScrollContainer.new(), true, true)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = true
	row.add_child(s)
	var v := UI.grow(UI.vbox(6))
	s.add_child(v)
	var box := UI.grow(UI.vbox(10), true, true)
	row.add_child(box)
	mail_head = UI.label("", UI.SIZE_LEAD, UI.CHALK, "Bold")
	mail_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(mail_head)
	mail_text = UI.label("", UI.SIZE_BODY, UI.CHALK, "Medium")
	mail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(mail_text)
	for m: Dictionary in c.d.mail:
		var t := RowTile.new([[String(m.subject), 0, RowTile.LEFT, UI.CHALK if m.read else UI.VOLT, "Bold"], [String(m.from), 300, RowTile.LEFT, UI.MUTED]], false, 56.0)
		t.focus_entered.connect(_open_mail.bind(m))
		v.add_child(t)
		if first == null:
			first = t
	if first == null:
		mail_head.text = "Keine Nachrichten"

func _open_mail(m: Dictionary) -> void:
	m.read = true
	mail_head.text = String(m.subject)
	mail_text.text = "%s\n\n%s" % [m.from, m.text]

func _news() -> void:
	var v := _scroll()
	for n: Dictionary in c.d.news:
		var t := RowTile.new([[String(n.text), 0], [str(int(n.year)), 90, RowTile.RIGHT, UI.MUTED]], false, 52.0)
		v.add_child(t)
		if first == null:
			first = t
	if first == null:
		v.add_child(UI.label("Noch keine Schlagzeilen", UI.SIZE_BODY, UI.MUTED, "Medium"))

func _money(v: int) -> String:
	return "%d €" % v

## Eigener Markt, Transferliste mit Marktwerten, Wechsel der Spielwelt.
func _transfers() -> void:
	var row: Control = _fill(UI.hbox(24))
	var left := UI.vbox(8)
	left.custom_minimum_size.x = 430
	row.add_child(left)
	left.add_child(UI.label("MARKTWERT", UI.SIZE_TINY, UI.MUTED))
	left.add_child(UI.display(_money(c.my_value()), 58, UI.VOLT))
	var ct: Dictionary = c.d.contract
	var fenster: String = {"sommer": "Sommerfenster offen", "winter": "Winterfenster offen"}.get(String(c.d.window), "Fenster geschlossen")
	left.add_child(_para("STATUS", "%s · %s · Vertrag noch %d Jahr(e)" % [fenster, PLANS.get(String(c.d.plan), ""), int(ct.years)]))
	if not (c.d.loan as Dictionary).is_empty():
		left.add_child(_para("LEIHE", "Stammverein: %s" % Game.teams[int(c.d.loan.parent)].name))
	var wish := OptionRow.choice("Wechselwunsch", ["Nein", "Ja"], int(c.d.wish), func(i: int): c.request_transfer(i == 1))
	left.add_child(wish)
	first = wish
	left.add_child(UI.spacer(6))
	left.add_child(UI.label("SCOUTS", UI.SIZE_TINY, UI.MUTED))
	var scouts := c.scout_list()
	if scouts.is_empty():
		left.add_child(UI.label("Noch kein Interesse", UI.SIZE_SMALL, UI.MUTED, "Medium"))
	for e: Dictionary in scouts.slice(0, 5):
		left.add_child(StatBar.new(String(Game.teams[int(e.club)].name), float(e.level)))
	left.add_child(UI.spacer(6))
	left.add_child(UI.label(PlayerStats.NOTE, UI.SIZE_TINY - 1, UI.MUTED, "Medium"))
	row.add_child(_list_box("TRANSFERLISTE", c.transfer_list(30).map(func(e): return [String(e.name), "%s · %s %d" % [e.club, e.role, int(e.ovr)], _money(int(e.value))])))
	var log_: Array = (c.d.market.log as Array).slice(0, 30).map(func(e): return [String(e.name), "%s → %s · %d" % [e.from, e.to, int(e.year)], _money(int(e.value))])
	row.add_child(_list_box("WECHSEL IN DER SPIELWELT", log_))

func _list_box(head: String, rows_: Array) -> Control:
	var box := UI.grow(UI.vbox(6), true, true)
	box.add_child(UI.label(head, UI.SIZE_TINY, UI.MUTED))
	var s := UI.grow(ScrollContainer.new(), true, true)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = true
	box.add_child(s)
	var v := UI.grow(UI.vbox(4))
	s.add_child(v)
	for r: Array in rows_:
		var e := UI.vbox(-3)
		var top := UI.hbox(8)
		var n := UI.grow(UI.label(String(r[0]), UI.SIZE_SMALL, UI.CHALK, "Bold"))
		n.clip_text = true
		top.add_child(n)
		top.add_child(UI.label(String(r[2]), UI.SIZE_SMALL, UI.VOLT, "Bold"))
		e.add_child(top)
		var sub := UI.label(String(r[1]), UI.SIZE_TINY, UI.MUTED, "Medium")
		sub.clip_text = true
		e.add_child(sub)
		v.add_child(e)
		var tile := RowTile.new([], false, 8.0)
		tile.custom_minimum_size.y = 8
		v.add_child(tile)
	if rows_.is_empty():
		v.add_child(UI.label("Noch nichts", UI.SIZE_SMALL, UI.MUTED, "Medium"))
	return box

func _table() -> void:
	var v := _scroll()
	var rank := 0
	for r: Dictionary in Game.sorted_table():
		rank += 1
		var t: Dictionary = Game.teams[int(r.team)]
		var mine := int(r.team) == int(c.d.team)
		var tile := RowTile.new([[str(rank), 50, RowTile.CENTER, UI.MUTED], [t, 0], [String(t.name), 0], [str(int(r.p)), 70, RowTile.CENTER],
			["%d:%d" % [int(r.gf), int(r.ga)], 130, RowTile.CENTER], [str(int(r.pts)), 80, RowTile.CENTER, UI.VOLT, "ExtraBold"]], mine, 50.0)
		v.add_child(tile)
		if mine:
			first = tile

func _profile() -> void:
	var row: Control = _fill(UI.hbox(26))
	var p: Dictionary = c.d.player
	var prev := LookPreview.new(Vector2(380, 640))
	row.add_child(prev)
	prev.show_look(p.look, p.name, p.woman, int(p.num), String(p.last), c.team())
	var mid := UI.vbox(4)
	mid.custom_minimum_size.x = 430
	row.add_child(mid)
	mid.add_child(UI.label("%d · %d Jahre · %s · %s" % [c.ovr(), int(p.age), p.pos, "Links" if p.hand == "L" else "Rechts"], UI.SIZE_LEAD, UI.VOLT, "ExtraBold"))
	for a: String in Career.ATTRS:
		mid.add_child(StatBar.new(Career.ATTR_NAMES[a], float(p.attrs[a]) * 100.0))
	mid.add_child(UI.spacer(8))
	var moves: Array = (Career.world.moves as Array).map(func(m):
		return (("✓ " if (p.moves as Array).has(m.id) else "· ") + String(m.name)).replace(" ", "\u00a0"))
	mid.add_child(_para("MOVES", "   ".join(PackedStringArray(moves))))
	var ct: Dictionary = c.d.contract
	mid.add_child(_para("VERTRAG", "%s, noch %d Jahr(e), %d € im Monat" % [ct.role, int(ct.years), int(ct.salary)]))
	var edit := MenuTile.new("FIGUR BEARBEITEN", "", "", Vector2(0, 66), 26)
	edit.pressed.connect(func(): host.open(func() -> Screen: return ScreenEditor.new(false)))
	mid.add_child(edit)
	first = edit
	var ctrl := OptionRow.choice("Im Spiel", ["Nur deine Figur", "Ganzes Team"], 0 if c.d.mode == "figur" else 1, func(i: int): c.d.mode = "figur" if i == 0 else "team")
	mid.add_child(ctrl)
	var lu := MenuTile.new("KADER UND REIHEN", "", "", Vector2(0, 66), 26)
	lu.pressed.connect(func(): host.open(func() -> Screen: return ScreenLineup.new(int(c.d.team))))
	mid.add_child(lu)
	var right := UI.grow(UI.vbox(4), true, true)
	row.add_child(right)
	var s: Dictionary = c.d.stats
	right.add_child(_para("KARRIERE", "%d Spiele · %d Tore · %d Vorlagen · %d Länderspiele" % [int(s.gp), int(s.g), int(s.a), int(c.d.national.caps)]))
	right.add_child(UI.spacer(6))
	right.add_child(UI.label("AUSZEICHNUNGEN", UI.SIZE_TINY, UI.MUTED))
	for a: Dictionary in (c.d.awards as Array).slice(-6):
		right.add_child(UI.label("%d  %s" % [int(a.year), a.name], UI.SIZE_SMALL, UI.CHALK, "SemiBold"))
	right.add_child(UI.spacer(6))
	right.add_child(UI.label("LAUFBAHN", UI.SIZE_TINY, UI.MUTED))
	for h: Dictionary in (c.d.history as Array).slice(-8):
		right.add_child(UI.label("%d  %s  Pl. %d  %d T %d V" % [int(h.year), h.team, int(h.rank), int(h.g), int(h.a)], UI.SIZE_SMALL, UI.CHALK, "Medium"))

func _para(head: String, text: String) -> Control:
	var v := UI.vbox(-2)
	v.add_child(UI.label(head, UI.SIZE_TINY, UI.MUTED))
	var l := UI.label(text, UI.SIZE_SMALL, UI.CHALK, "SemiBold")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return v

func go_back() -> void:
	Game.leave_career()
	super()

func hints() -> Array:
	return [["prev", "Bereich wechseln"], ["accept", "Auswählen"], ["back", "Speichern und Hauptmenü", go_back]]
