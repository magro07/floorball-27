class_name ScreenLineup
extends Screen
## Aufstellung: Reihen, Tribüne und Spezialreihen per Karten tauschen. Wählen, zum Ziel gehen, wählen.
## Die Reihenfolge landet je Team in Game.lineups; im Spiel zusätzlich in Game.match_cfg (siehe commit()).

const LINES := 15
const SLOTS := 20  ## Drei Reihen und fünf Plätze auf der Tribüne
const SIZES := [0, 5, 4]  ## Überzahl, Unterzahl: Feldspieler der Spezialreihe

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
var tabs: TabStrip
var units := [[], [], []]  ## Index 1 Überzahl, 2 Unterzahl: Namen

func _init(idx: int, side := -1) -> void:
	super()
	team_idx = idx
	live_side = side
	plate_blur = 4.5
	plate_dim = 0.8

func _ready() -> void:
	team = Game.match_cfg.teams[live_side] if live_side >= 0 else Game.team_for_match(team_idx)
	_load_slots()
	keepers = [team.players[0]] + (team.get("spare_keepers", []) as Array)
	plate_left = Color(UI.team_color(team), 0.3)
	super()

## Plätze aus dem Speicher, sonst der Reihe nach. Fehlt ein Name, rückt der Spieler auf einen freien Platz.
func _load_slots() -> void:
	var pool: Array = (team.players as Array).slice(1) + (team.bench as Array) + (team.get("tribune", []) as Array)
	var saved: Dictionary = Game.lineups.get(String(team.id), {})
	var slots: Array = saved.get("slots", [])
	field = []
	field.resize(SLOTS)
	field.fill({})
	for i in mini(slots.size(), SLOTS):
		for p: Dictionary in pool:
			if String(p.name) == String(slots[i]):
				field[i] = p
				pool.erase(p)
				break
	var at := 0
	for p: Dictionary in pool:
		while at < SLOTS and not field[at].is_empty():
			at += 1
		if at >= SLOTS:
			break
		field[at] = p
	units[1] = saved.get("pp", [])
	units[2] = saved.get("pk", [])
	for k in [1, 2]:
		if units[k].size() != SIZES[k]:
			units[k] = _best_unit(k)

func _best_unit(k: int) -> Array:
	var list := field.filter(func(p): return not p.is_empty())
	var score := func(p: Dictionary) -> float:
		return float(p.sho) + float(p.pas) if k == 1 else float(p.tkl) + float(p.spd) * 0.5
	list.sort_custom(func(a, b): return score.call(a) > score.call(b))
	return list.slice(0, SIZES[k]).map(func(p): return String(p.name))

func build() -> void:
	set_head("AUFSTELLUNG", String(team.name))
	head_right.add_child(UI.crest_rect(team, 84))
	tabs = TabStrip.new(["Reihen", "Überzahl", "Unterzahl"], 0)
	tabs.changed.connect(func(_i: int):
		_drop()
		_rebuild())
	body.add_child(tabs)
	body.add_child(UI.spacer(6))
	var row := UI.grow(UI.hbox(26), true, true)
	body.add_child(row)
	rows = UI.grow(UI.vbox(4 if Platform.touch else 10), true, true)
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
		rows.remove_child(c)
		c.queue_free()
	cards.clear()
	if tabs.index > 0:
		_fill_unit(tabs.index)
		return
	var kr := _line_row("TOR", "Ersatz daneben")
	for i in keepers.size():
		_card(kr, keepers[i], 0, i, true)
	for line in 3:
		var from := line * 5
		var sum := 0.0
		var n := 0
		for i in range(from, from + 5):
			if not field[i].is_empty():
				sum += Game.player_fit(field[i], i % 5 + 1)
				n += 1
		var r := _line_row("%d. REIHE" % (line + 1), "Stärke %d" % roundi(sum / maxf(n, 1) * 100.0) if n > 0 else "offen")
		for i in range(from, from + 5):
			_card(r, field[i], i % 5 + 1, i, false)
	var t := _line_row("TRIBÜNE", "spielt nicht")
	for i in range(LINES, SLOTS):
		_card(t, field[i], 3, i, false)

## Spezialreihe oben, darunter alle Spieler des Spieltags zur Auswahl.
func _fill_unit(k: int) -> void:
	var r := _line_row("ÜBERZAHL" if k == 1 else "UNTERZAHL", "%d Feldspieler" % SIZES[k])
	for i in SIZES[k]:
		_card(r, _by_name(units[k][i]), 3, 100 + i, false)
	var free: Array = []
	for i in LINES:
		if not field[i].is_empty() and not units[k].has(String(field[i].name)):
			free.append(i)
	var row: HBoxContainer = null
	for n in free.size():
		if n % 5 == 0:
			row = _line_row("KADER" if n == 0 else "", "")
		_card(row, field[free[n]], free[n] % 5 + 1, free[n], false)

func _by_name(n: String) -> Dictionary:
	for p: Dictionary in field:
		if not p.is_empty() and String(p.name) == n:
			return p
	return {}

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
	if p.is_empty():
		detail.add_child(UI.label("Freier Platz", UI.SIZE_LEAD, UI.MUTED, "Bold"))
		return
	detail.add_child(UI.label("#%d" % int(p.num), UI.SIZE_H2, UI.VOLT, "BlackItalic"))
	var n := UI.label(String(p.name), UI.SIZE_LEAD + 2, UI.CHALK, "Bold")
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(n)
	detail.add_child(UI.label(Game.ROLE_LONG[c.role], UI.SIZE_SMALL, UI.MUTED, "Medium"))
	detail.add_child(UI.spacer(12))
	for a: Array in PlayerStats.rows(p, c.keeper):
		detail.add_child(StatBar.new(a[0], float(a[1])))
	detail.add_child(UI.spacer(8))
	detail.add_child(UI.label("SAISON", UI.SIZE_TINY, UI.MUTED))
	var row := UI.hbox(0)
	for pair: Array in [["SPIELE", int(p.gp)], ["TORE", int(p.goals)], ["VORLAGEN", int(p.assists)], ["PUNKTE", int(p.goals) + int(p.assists)]]:
		var col := UI.grow(UI.vbox(-4))
		col.add_child(UI.label(pair[0], UI.SIZE_TINY - 1, UI.MUTED))
		col.add_child(UI.label(str(pair[1]), UI.SIZE_LEAD, UI.CHALK, "ExtraBold"))
		row.add_child(col)
	detail.add_child(row)
	detail.add_child(UI.spacer(6))
	var note := UI.label(PlayerStats.NOTE, UI.SIZE_TINY - 1, UI.MUTED, "Medium")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(note)

func _choose(c: PlayerCard) -> void:
	if tabs.index > 0 and held != null and held != c:
		_swap_unit(held, c)
		return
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

## Spezialreihe: Reihenplatz gegen Kaderspieler oder zwei Reihenplätze tauschen.
func _swap_unit(a: PlayerCard, b: PlayerCard) -> void:
	var k: int = tabs.index
	var list: Array = units[k]
	var in_a := a.slot >= 100
	var in_b := b.slot >= 100
	if in_a and in_b:
		var x: Variant = list[a.slot - 100]
		list[a.slot - 100] = list[b.slot - 100]
		list[b.slot - 100] = x
	elif in_a or in_b:
		var unit_card := a if in_a else b
		var pool_card := b if in_a else a
		list[unit_card.slot - 100] = String(pool_card.player.name)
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
	if field.slice(0, 5).any(func(p): return p.is_empty()):
		return  # Erste Reihe unvollständig: go_back() meldet das, gespeichert wird erst mit voller Reihe.
	var players: Array = [keepers[0]] + field.slice(0, 5)
	var bench: Array = field.slice(5, LINES).filter(func(p): return not p.is_empty())
	var tribune: Array = field.slice(LINES).filter(func(p): return not p.is_empty())
	var spare: Array = keepers.slice(1)
	var slots: Array = field.map(func(p): return "" if p.is_empty() else String(p.name))
	# Auf die Tribüne Geschickte fliegen aus den Spezialreihen.
	for k in [1, 2]:
		for i in units[k].size():
			if not bench.any(func(p): return p.name == units[k][i]) and not players.any(func(p): return p.name == units[k][i]):
				units[k] = _best_unit(k)
				break
	Game.set_lineup(team_idx, players, bench, spare, tribune, slots, units[1], units[2])
	if live_side >= 0:
		team.players = players
		team.bench = bench
		team.spare_keepers = spare
		team["tribune"] = tribune
		team["pp"] = units[1]
		team["pk"] = units[2]
		Game.match_cfg["lineup_rev"] = int(Game.match_cfg.get("lineup_rev", 0)) + 1
		var hud := get_parent()
		while hud != null and not hud is MatchHud:
			hud = hud.get_parent()
		if hud != null:
			hud.lineup_changed(live_side, players, bench)

## Ordnet alle Spieler nach Stärke auf ihrer Position, beste Reihe zuerst.
func on_alt() -> void:
	var pool: Array = field.filter(func(p): return not p.is_empty())
	var out: Array = []
	while not pool.is_empty():
		var role := out.size() % 5 + 1
		var best := 0
		for i in pool.size():
			if Game.player_fit(pool[i], role) > Game.player_fit(pool[best], role):
				best = i
		out.append(pool[best])
		pool.remove_at(best)
	out.resize(SLOTS)
	field = out.map(func(p): return {} if p == null else p)
	units[1] = _best_unit(1)
	units[2] = _best_unit(2)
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
	_load_slots()
	keepers = [team.players[0]] + (team.get("spare_keepers", []) as Array)
	held = null
	Toast.say(self, "Standardaufstellung wiederhergestellt")
	_rebuild()

func on_tab(d: int) -> void:
	tabs.step(d)

func go_back() -> void:
	if held != null:
		_drop()
		return
	if field.slice(0, 5).any(func(p): return p.is_empty()):
		Toast.say(self, "Die erste Reihe braucht fünf Spieler.", UI.SIGNAL)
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
	h.append(["prev", "Reihen, Überzahl, Unterzahl"])
	h.append(["alt", "Automatisch aufstellen", on_alt])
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
