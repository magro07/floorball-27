class_name ScreenLineup
extends Screen
## Aufstellung: Reihen und Positionen per Karten tauschen. Wählen, zum Ziel gehen, wählen.
## Die Reihenfolge landet in Game.lineups; im Spiel zusätzlich in Game.match_cfg (siehe commit()).

var team_idx: int
var live_side := -1
var team: Dictionary
var field: Array = []
var keepers: Array = []
var cards: Array[PlayerCard] = []
var held: PlayerCard = null
var rows: VBoxContainer
var detail: VBoxContainer
var bars: Array[StatBar] = []
var focus_slot := 0
var focus_keeper := false

func _init(idx: int, side := -1) -> void:
	super()
	team_idx = idx
	live_side = side
	plate_blur = 4.5
	plate_dim = 0.8

func _ready() -> void:
	team = Game.match_cfg.teams[live_side] if live_side >= 0 else Game.team_for_match(team_idx)
	field = (team.players as Array).slice(1) + (team.bench as Array)
	keepers = [team.players[0]] + (team.get("spare_keepers", []) as Array)
	plate_left = Color(UI.team_color(team), 0.3)
	super()

func build() -> void:
	set_head("AUFSTELLUNG", String(team.name))
	head_right.add_child(UI.crest_rect(team, 84))
	var row := UI.grow(UI.hbox(26), true, true)
	body.add_child(row)
	rows = UI.grow(UI.vbox(12), true, true)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(rows)
	row.add_child(_detail_panel())
	_fill()

func _line_row(title: String, sub: String) -> HBoxContainer:
	var r := UI.hbox(10)
	var c := UI.vbox(-4)
	c.custom_minimum_size.x = 124
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(UI.label(title, UI.SIZE_BODY, UI.CHALK, "ExtraBoldItalic"))
	c.add_child(UI.label(sub, UI.SIZE_TINY, UI.MUTED, "Medium"))
	r.add_child(c)
	rows.add_child(r)
	return r

func _fill() -> void:
	for c in rows.get_children():
		c.queue_free()
	cards.clear()
	var kr := _line_row("TOR", "Ersatz daneben")
	for i in keepers.size():
		_card(kr, keepers[i], 0, i, true)
	for line in 3:
		var from := line * 5
		var sum := 0.0
		var n := 0
		for i in range(from, mini(from + 5, field.size())):
			sum += Game.player_fit(field[i], i % 5 + 1)
			n += 1
		var r := _line_row("%d. REIHE" % (line + 1), "Stärke %d" % roundi(sum / maxf(n, 1) * 100.0) if n > 0 else "offen")
		for i in range(from, from + 5):
			if i < field.size():
				_card(r, field[i], i % 5 + 1, i, false)
			else:
				var ph := _Empty.new()
				ph.custom_minimum_size = Vector2(226, 122)
				r.add_child(ph)
	if field.size() > 15:
		var r := _line_row("ERSATZ", "")
		for i in range(15, field.size()):
			_card(r, field[i], 3, i, false)

func _card(parent: Control, p: Dictionary, role: int, slot: int, keeper: bool) -> void:
	var c := PlayerCard.new(p, role, slot, keeper)
	c.focus_entered.connect(_show_player.bind(c))
	c.pressed.connect(_choose.bind(c))
	parent.add_child(c)
	cards.append(c)

func _detail_panel() -> Control:
	var p := _Panel.new()
	p.custom_minimum_size = Vector2(390, 0)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var m := UI.margin(34, 24, 30, 20)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.add_child(m)
	detail = UI.vbox(2)
	m.add_child(detail)
	return p

func _show_player(c: PlayerCard) -> void:
	focus_slot = c.slot
	focus_keeper = c.keeper
	for n in detail.get_children():
		n.queue_free()
	var p: Dictionary = c.player
	detail.add_child(UI.label("#%d" % int(p.num), UI.SIZE_H2, UI.VOLT, "BlackItalic"))
	var n := UI.label(String(p.name), UI.SIZE_LEAD + 2, UI.CHALK, "Bold")
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(n)
	detail.add_child(UI.label(Game.ROLE_LONG[c.role], UI.SIZE_SMALL, UI.MUTED, "Medium"))
	detail.add_child(UI.spacer(12))
	var attrs: Array = [["Tempo", "spd"], ["Schuss", "sho"], ["Pass", "pas"], ["Zweikampf", "tkl"], ["Dribbling", "dri"]]
	if c.keeper:
		attrs = [["Torwart", "kpr"]] + attrs
	for a: Array in attrs:
		detail.add_child(StatBar.new(a[0], float(p.get(a[1], 0.5)) * 100.0))
	detail.add_child(UI.spacer(14))
	detail.add_child(UI.label("SAISON", UI.SIZE_TINY, UI.MUTED))
	var row := UI.hbox(0)
	for pair: Array in [["SPIELE", int(p.gp)], ["TORE", int(p.goals)], ["VORLAGEN", int(p.assists)], ["PUNKTE", int(p.goals) + int(p.assists)]]:
		var col := UI.grow(UI.vbox(-4))
		col.add_child(UI.label(pair[0], UI.SIZE_TINY - 1, UI.MUTED))
		col.add_child(UI.label(str(pair[1]), UI.SIZE_LEAD, UI.CHALK, "ExtraBold"))
		row.add_child(col)
	detail.add_child(row)

func _choose(c: PlayerCard) -> void:
	if held == null:
		held = c
		c.set_held(true)
		refresh_hints()
		return
	if held == c:
		_drop()
		return
	if held.keeper != c.keeper:
		Toast.say(self, "Torhüter tauschen nur mit Torhütern.", UI.SIGNAL)
		return
	var list: Array = keepers if c.keeper else field
	var a := held.slot
	var b := c.slot
	var x: Variant = list[a]
	list[a] = list[b]
	list[b] = x
	focus_slot = b
	focus_keeper = c.keeper
	held = null
	commit()
	_rebuild()

func _drop() -> void:
	if held != null:
		held.set_held(false)
		held = null
		refresh_hints()

func _rebuild() -> void:
	_fill()
	refresh_hints()
	_focus_slot.call_deferred()

func _focus_slot() -> void:
	for c in cards:
		if c.slot == focus_slot and c.keeper == focus_keeper:
			c.quiet = true
			c.grab_focus()
			return

## Speichert die Aufstellung. players[0..5] folgt SimPlayer.Role, bench[0..4] ist die 2. Reihe.
## Im laufenden Spiel steht sie in Game.match_cfg.teams[seite] und in match_cfg.lineup_rev.
func commit() -> void:
	var players: Array = [keepers[0]] + field.slice(0, 5)
	var bench: Array = field.slice(5)
	var spare: Array = keepers.slice(1)
	Game.set_lineup(team_idx, players, bench, spare)
	if live_side >= 0:
		team.players = players
		team.bench = bench
		team.spare_keepers = spare
		Game.match_cfg["lineup_rev"] = int(Game.match_cfg.get("lineup_rev", 0)) + 1
		var hud := get_parent()
		while hud != null and not hud is MatchHud:
			hud = hud.get_parent()
		if hud != null:
			hud.lineup_changed(live_side, players, bench)

## Ordnet alle Spieler nach Stärke auf ihrer Position, beste Reihe zuerst.
func on_alt() -> void:
	var pool: Array = field.duplicate()
	var out: Array = []
	while not pool.is_empty():
		var role := out.size() % 5 + 1
		var best := 0
		for i in pool.size():
			if Game.player_fit(pool[i], role) > Game.player_fit(pool[best], role):
				best = i
		out.append(pool[best])
		pool.remove_at(best)
	field = out
	keepers.sort_custom(func(a, b): return float(a.get("kpr", 0.5)) > float(b.get("kpr", 0.5)))
	held = null
	commit()
	Toast.say(self, "Beste Aufstellung gesetzt")
	_rebuild()

func on_info() -> void:
	if live_side >= 0:
		return
	Game.reset_lineup(team_idx)
	team = Game.team_for_match(team_idx)
	field = (team.players as Array).slice(1) + (team.bench as Array)
	keepers = [team.players[0]] + (team.get("spare_keepers", []) as Array)
	held = null
	Toast.say(self, "Standardaufstellung wiederhergestellt")
	_rebuild()

func go_back() -> void:
	if held != null:
		_drop()
		return
	super()

func first_focus() -> Control:
	for c in cards:
		if not c.keeper and c.slot == 2:
			return c
	return cards[0]

func hints() -> Array:
	var h: Array = []
	h.append(["accept", "Tauschen mit …" if held != null else "Spieler aufnehmen"])
	h.append(["alt", "Beste Aufstellung", on_alt])
	if live_side < 0:
		h.append(["info", "Standard", on_info])
	h.append(["back", "Aufnahme lösen" if held != null else "Fertig", go_back])
	return h

class _Panel extends Control:
	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 18.0), Color(UI.GRAPHITE, 0.92))

class _Empty extends Control:
	func _draw() -> void:
		UI.outline_slab(self, UI.slab(size.x, size.y, 10.0), Color(1, 1, 1, 0.09), 1.5)
		var f := UI.font("Medium")
		draw_string(f, Vector2(0, size.y * 0.5 + 8), "frei", HORIZONTAL_ALIGNMENT_CENTER, size.x, UI.SIZE_SMALL, UI.DIM)
