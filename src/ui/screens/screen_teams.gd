class_name ScreenTeams
extends Screen
## Teamwahl: Liga über Reiter, Team über Karten. Zwei Schritte im Spiel, einer für die Saison.

var purpose := "match"  ## match, season oder favorite
var then_tutorial := false  ## Nach der Wahl des Lieblingsteams direkt in die Einführung
var step := 0
var leagues: Array = []
var tabs: TabStrip
var grid: GridContainer
var panel: TeamPanel
var cards: Array[TeamCard] = []
var want_focus := -1

func _init(p := "match", s := 0) -> void:
	super()
	purpose = p
	step = s
	plate_blur = 4.5
	plate_dim = 0.8

func build() -> void:
	leagues = Game.league_ids()
	_update_head()
	var row := UI.grow(UI.hbox(24), true, true)
	body.add_child(row)
	var left := UI.grow(UI.vbox(16), true, true)
	row.add_child(left)
	var names: Array = leagues.map(func(l): return Game.league_name(l, true))
	var sel: int = host.select.get("step_league", {}).get(step, _start_league())
	tabs = TabStrip.new(names, maxi(0, leagues.find(sel)))
	tabs.changed.connect(_league)
	left.add_child(tabs)
	var sc := UI.grow(ScrollContainer.new(), true, true) as ScrollContainer
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	left.add_child(sc)
	var pad := UI.grow(UI.margin(12, 12, 16, 12), true, true)
	sc.add_child(pad)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	pad.add_child(grid)
	panel = TeamPanel.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(panel)
	_fill()

func _start_league() -> int:
	return int(Game.teams[int(host.select.home if step == 0 else host.select.away)].league)

func _update_head() -> void:
	if purpose == "season":
		set_head("LIGA-SAISON", "Wähle dein Team")
	elif purpose == "favorite":
		set_head("DEIN LIEBLINGSTEAM", "Mit diesem Team spielst du die Einführung und startest künftig im Menü")
	else:
		var t: String = {"quick": "SCHNELLSPIEL", "shootout": "PENALTYSCHIESSEN", "training": "TRAINING"}[host.select.mode]
		set_head(t, "Schritt 1 von 2: Heimteam" if step == 0 else "Schritt 2 von 2: Gastteam")
	if step == 1 and head_right != null:
		for c in head_right.get_children():
			c.queue_free()
		var t: Dictionary = Game.teams[int(host.select.home)]
		head_right.add_child(UI.label("HEIM", UI.SIZE_SMALL, UI.MUTED))
		head_right.add_child(UI.label(String(t.name), UI.SIZE_BODY, UI.CHALK, "Bold"))
		head_right.add_child(UI.crest_rect(t, 64))

func _league(i: int) -> void:
	_fill()
	first_focus().grab_focus()
	host.select["league"] = leagues[i]

func _fill() -> void:
	for c in cards:
		c.queue_free()
	cards.clear()
	var ids := Game.league_teams(leagues[tabs.index])
	for i: int in ids:
		var c := TeamCard.new(i)
		if purpose == "match" and step == 1 and i == int(host.select.home):
			c.taken = "HEIM"
		c.focus_entered.connect(panel.show_team.bind(i))
		c.pressed.connect(_pick.bind(i))
		grid.add_child(c)
		cards.append(c)

func first_focus() -> Control:
	var pick: int = int(host.select.home if step == 0 else host.select.away)
	for c in cards:
		if c.idx == pick and c.taken == "":
			return c
	for c in cards:
		if c.taken == "":
			return c
	return cards[0]

func _pick(i: int) -> void:
	if purpose == "favorite":
		Game.set_favorite(i)
		host.select.home = i
		host.select.away = Game.rival_of(i)
		if then_tutorial:
			host.start_tutorial()
		else:
			go_back()
		return
	if purpose == "season":
		host.open(func() -> Screen: return ScreenSeasonStart.new(i))
		return
	if step == 0:
		host.select.home = i
		if int(host.select.away) == i:
			host.select.away = Game.league_teams(int(Game.teams[i].league)).filter(func(x): return x != i)[0]
		host.open(func() -> Screen: return ScreenTeams.new("match", 1))
	else:
		if i == int(host.select.home):
			return
		host.select.away = i
		host.open(ScreenMatchup.new)

func on_tab(d: int) -> void:
	tabs.step(d)

func hints() -> Array:
	return [["prev", "Liga wechseln"], ["accept", "Team wählen"], ["back", "Zurück", go_back]]
