class_name Career
extends RefCounted
## Spielerkarriere über mehrere Saisons. Reine Logik: d ist ein JSON-fähiger Spielstand, die
## Oberfläche fragt mit next_step() nach dem nächsten Schritt und meldet Entscheidungen zurück.
##
## Echte Personen: Interviews, Nachrichten, Verletzungen und Gerüchte betreffen nur die eigene
## Figur. Schlagzeilen über andere nennen nur simulierte Ergebnisse und Tabellenstände von
## Vereinen. Trainer, Reporter, Berater und Funktionäre stammen aus career_world.json.

const VERSION := 1
const SAVE_FILE := "career.json"
const WORLD_PATH := "res://assets/data/career_world.json"
const POSITIONS := ["C", "LW", "RW", "LD", "RD"]
const POS_NAMES := {"C": "Center", "LW": "Linker Stürmer", "RW": "Rechter Stürmer", "LD": "Linker Verteidiger", "RD": "Rechter Verteidiger"}
const ROLE_OF := {"LD": 1, "RD": 2, "C": 3, "LW": 4, "RW": 5}
const MEN_LEAGUES := [9001, 2447, 2449, 2450]
const WOMEN_LEAGUES := [9003, 2448, 9002]
const START_LEAGUES := {false: [2449, 2450], true: [9002]}
const TIER := {9001: 0, 9003: 0, 2447: 1, 2448: 1, 2449: 2, 2450: 2, 9002: 2}
const ATTRS := ["spd", "sho", "pas", "tkl", "dri"]
const ATTR_NAMES := {"spd": "Tempo", "sho": "Schuss", "pas": "Pass", "tkl": "Zweikampf", "dri": "Dribbling"}
const ROLES := ["Perspektivspieler", "Rotation", "Stammspieler", "Führungsspieler"]
const ROLE_BONUS := [-0.1, 0.0, 0.1, 0.2]
const SUMMER_MOVES := [10, 16]
const WINTER_MOVES := [3, 5]
const MIN_FIELD := 9  ## So viele Feldspieler bleiben einem Verein mindestens
const MAX_FIELD := 16
const RETIRE_ASK := 34
const RETIRE_FORCE := 40
const MILESTONES := {"g": [1, 10, 25, 50, 100, 150, 200, 300], "p": [50, 100, 200, 300, 500], "gp": [50, 100, 200, 300]}

static var world: Dictionary = {}

var d: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _incoming: Dictionary = {}  ## Verein-ID -> zugegangene Spieler, aus d.market.moved
var _built := false

# ---------------------------------------------------------------- Welt

## Lädt die erfundene Welt und hängt ihre Vereine einmalig hinten an Game.teams an.
static func load_world() -> void:
	if world.is_empty():
		world = JSON.parse_string(FileAccess.get_file_as_string(WORLD_PATH))
	CareerTalk.load_data()
	for lid: String in (world.clubs as Dictionary).keys():
		for c: Dictionary in world.clubs[lid]:
			if Game.teams.any(func(t): return t.id == c.id):
				continue
			Game.teams.append(_fictional_team(c, int(lid)))
	Game.extra_leagues = world.leagues

static func _fictional_team(c: Dictionary, league: int) -> Dictionary:
	var t: Dictionary = c.duplicate()
	var woman := league == 9002 or league == 9003
	t.league = league
	t.fictional = true
	t.female = woman
	var r := RandomNumberGenerator.new()
	r.seed = PlayerKit.stable_hash(String(c.id))
	var first: Array = world.names.first_f if woman else world.names.first_m
	var last: Array = world.names.last
	var make := func(num: int, kpr: float) -> Dictionary:
		var f: String = first[r.randi_range(0, first.size() - 1)]
		var l: String = last[r.randi_range(0, last.size() - 1)]
		var v := func() -> float: return clampf(float(c.rating) + r.randf_range(-0.07, 0.06), 0.35, 0.95)
		return {"num": num, "name": "%s %s" % [f, l], "last": l, "gp": 0, "goals": 0, "assists": 0,
			"spd": v.call(), "sho": v.call(), "pas": v.call(), "tkl": v.call(), "dri": v.call(), "kpr": kpr}
	var pl: Array = [make.call(1, float(c.rating) + 0.04)]
	for i in 5:
		pl.append(make.call(i + 2, 0.5))
	var bench: Array = []
	for i in 10:
		bench.append(make.call(i + 7, 0.5))
	t.players = pl
	t.bench = bench
	t.spare_keepers = [make.call(30, float(c.rating) - 0.04)]
	t.table = {"rank": 1, "g": 0, "w": 0, "otw": 0, "otl": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0}
	return t

# ---------------------------------------------------------------- Anlegen, Laden, Speichern

## setup: first, last, num, pos, hand, woman, look, team (Index), mode ("figur" oder "team").
static func create(setup: Dictionary) -> Career:
	load_world()
	var c := Career.new()
	var seed_: int = int(setup.get("seed", randi() % 1000000000))
	var woman: bool = setup.woman
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var pos: String = setup.pos
	var attrs := {}
	for a: String in ATTRS:
		attrs[a] = r.randf_range(0.5, 0.58)
	attrs["sho" if pos in ["C", "LW", "RW"] else "tkl"] += 0.05
	var agent: Array = world.agents
	c.d = {
		"version": VERSION, "seed": seed_, "tick": 0, "mode": setup.get("mode", "figur"),
		"player": {"first": setup.first, "last": setup.last, "name": "%s %s" % [setup.first, setup.last], "num": int(setup.num),
			"pos": pos, "hand": setup.hand, "woman": woman, "age": 18, "attrs": attrs, "pot": r.randf_range(0.82, 0.93),
			"form": 0.0, "fit": 100.0, "moves": ["drag", "backhand"], "move_xp": 0.0, "look": setup.get("look", {}),
			"injury": 0, "injury_name": "", "injury_len": 0, "back": false},
		"rel": {"moral": 60.0, "trainer": 50.0, "mates": 50.0, "fans": 40.0},
		"team": int(setup.team), "year": int(setup.get("year", 2026)), "season_no": 1, "ids": [],
		"leagues": {}, "season": {}, "contract": {"years": 2, "salary": 900, "role": "Talent"}, "next_team": -1, "transfer_note": "",
		"phase": "training", "todo": [], "mail": [], "news": [], "log": [], "line": 3,
		"stats": {"gp": 0, "g": 0, "a": 0, "mvp": 0, "best": 0}, "ss": {"gp": 0, "g": 0, "a": 0, "rate": 0.0},
		"history": [], "awards": [], "records": [], "national": {"caps": 0, "goals": 0, "called": false},
		"streak": {"loss": 0, "goal": 0, "nogoal": 0, "low": 0}, "tones": [], "asked": [], "asked_a": [],
		"market": {"moved": {}, "log": [], "delta": {}}, "scouts": {}, "wish": false, "window": "", "loan": {}, "plan": "kader", "broken": 0,
		"agent": agent[r.randi_range(0, agent.size() - 1)], "official": int(r.randi_range(0, 3)), "club_games": 0, "retired": false, "ended": false,
	}
	c.d.leagues = c._initial_leagues()
	return c

func _initial_leagues() -> Dictionary:
	var out := {}
	var list: Array = WOMEN_LEAGUES if d.player.woman else MEN_LEAGUES
	for lid: int in list:
		out[str(lid)] = Game.league_teams(lid)
	return out

## Beginn: erste Saison anlegen. Getrennt von create(), weil Game.enter_career zuerst laufen muss.
func begin() -> void:
	_tick()
	_mail("start")
	_start_season(true)
	save()

## Lädt den Stand oder liefert null. Rechnet Team-Indizes über die IDs um, falls teams.json neu ist.
static func load_saved() -> Career:
	load_world()
	for suffix: String in ["", ".bak"]:
		var v: Variant = Game._read_json(SAVE_FILE + suffix)
		if v is Dictionary:
			var c := from_dict(v)
			if c != null:
				return c
	return null

static func exists() -> bool:
	return load_saved() != null

static func from_dict(v: Dictionary) -> Career:
	if int(v.get("version", 0)) != VERSION:
		return null
	for k: String in ["player", "rel", "team", "leagues", "season", "phase", "todo", "stats"]:
		if not v.has(k):
			return null
	var c := Career.new()
	c.d = v
	c._built = false
	for lid: String in (v.leagues as Dictionary).keys():
		v.leagues[lid] = (v.leagues[lid] as Array).map(func(x): return int(x))
	if not c._remap():
		return null
	return c

func _remap() -> bool:
	var old: Array = d.get("ids", [])
	var now: Array = Game.teams.map(func(t): return String(t.id))
	if old.is_empty() or old == now:
		return true
	var to := {}
	for i in old.size():
		var j := now.find(String(old[i]))
		if j >= 0:
			to[i] = j
	if not to.has(int(d.team)):
		return false
	d.team = to[int(d.team)]
	if int(d.next_team) >= 0:
		d.next_team = to.get(int(d.next_team), -1)
	if not (d.loan as Dictionary).is_empty():
		d.loan.parent = to.get(int(d.loan.parent), int(d.team))
	for lid: String in (d.leagues as Dictionary).keys():
		d.leagues[lid] = (d.leagues[lid] as Array).map(func(x): return to.get(int(x), -1)).filter(func(x): return x >= 0)
	for card: Dictionary in d.todo:
		if card.has("club"):
			card.club = to.get(int(card.club), int(d.team))
	if not (d.season as Dictionary).is_empty():
		d.season.ids = old
		d.season = Game._remap_ids(d.season)
	d.ids = now
	return true

func save() -> void:
	d.ids = Game.teams.map(func(t): return String(t.id))
	d.season = Game.season
	Game._write_json(SAVE_FILE, d)

static func delete_saved() -> void:
	Game.delete_file(SAVE_FILE)

# ---------------------------------------------------------------- Abfragen

func me() -> Dictionary:
	return d.player

func team() -> Dictionary:
	return Game.teams[int(d.team)]

func league_id() -> int:
	return int(d.season.get("league", int(team().league)))

func tier() -> int:
	return int(TIER.get(league_id(), 2))

## Gesamtwert 0..100 aus den Werten, gewichtet nach Position.
func ovr() -> int:
	return roundi(Game.player_fit(d.player.attrs, int(ROLE_OF[d.player.pos])) * 100.0)

func injured() -> bool:
	return int(d.player.injury) > 0

func unread() -> int:
	return (d.mail as Array).filter(func(m): return not m.read).size()

func trainer_name(idx := -1) -> String:
	var i: int = int(d.team) if idx < 0 else idx
	var list: Array = world.trainers
	return list[PlayerKit.stable_hash("%s#%d" % [Game.teams[i].id, int(d.seed)]) % list.size()]

## Reihe aus Leistung, Form, Vertrauen und Moral. 1 ist die erste Reihe.
func line_for() -> int:
	var s: float = (float(ovr()) / 100.0 - Game.rating_of(int(d.team))) * 7.0
	s += float(ROLE_BONUS[maxi(0, ROLES.find(String(d.contract.role)))])
	s += float(d.player.form) * 0.35 + (float(d.rel.trainer) - 50.0) / 90.0 + (float(d.rel.moral) - 50.0) / 220.0
	if s > 0.15:
		return 1
	return 2 if s > -0.45 else 3

func ice_share() -> float:
	var base: float = [0.0, 0.42, 0.34, 0.22][int(d.line)]
	return clampf(base + float(d.player.form) * 0.04, 0.12, 0.5)

func is_derby(a: int, b: int) -> bool:
	var ca: String = Game.teams[a].city
	var cb: String = Game.teams[b].city
	if ca == cb:
		return true
	for reg: Array in world.regions:
		if reg.has(ca) and reg.has(cb):
			return true
	return false

## Was jetzt ansteht. kind: interview, offer, summary, retire_ask, training, match, new_season, ended.
func next_step() -> Dictionary:
	if not (d.todo as Array).is_empty():
		return d.todo[0]
	if d.ended:
		return {"kind": "ended"}
	match String(d.phase):
		"training":
			return {"kind": "training"}
		"spiel":
			return {"kind": "match", "game": Game.season_next_game()}
		"sommer":
			return {"kind": "new_season"}
	return {"kind": "ended"}

## Eigene Partien mit Trainings- und Länderspielwochen für den Kalender.
func calendar() -> Array:
	var out: Array = []
	var s: Dictionary = d.season
	for r in (s.rounds as Array).size():
		for g: Array in s.rounds[r]:
			if int(g[0]) != int(d.team) and int(g[1]) != int(d.team):
				continue
			var e := {"round": r, "day": Game.season_matchday(r), "home": int(g[0]), "away": int(g[1]), "done": r < int(s.round), "next": r == int(s.round)}
			if r < (s.results as Array).size():
				for res: Array in s.results[r]:
					if int(res[0]) == int(g[0]) and int(res[1]) == int(g[1]):
						e.gh = int(res[2])
						e.ga = int(res[3])
						e.extra = bool(res[4])
			for l: Dictionary in d.log:
				if int(l.round) == r:
					e.g = int(l.g)
					e.a = int(l.a)
					e.rate = float(l.rate)
			e.derby = is_derby(int(g[0]), int(g[1]))
			out.append(e)
	return out

# ---------------------------------------------------------------- Woche

func _tick() -> void:
	d.tick = int(d.tick) + 1
	rng.seed = hash([int(d.seed), int(d.tick)])

## Training vor dem Spieltag. Bei Verletzung zählt nur Erholung.
func train(focus: String) -> void:
	_tick()
	if d.window == "winter":
		d.window = ""
	var plan: Dictionary = {}
	for t: Dictionary in world.training:
		if t.id == focus:
			plan = t
	if injured():
		plan = {}
	var p: Dictionary = d.player
	for a: String in plan.get("attrs", {}).keys():
		_grow(a, 0.0042 * float(plan.attrs[a]))
	for a: String in ATTRS:
		_grow(a, 0.0006)
	p.fit = clampf(float(p.fit) + 8.0 + float(plan.get("fit", 0)), 30.0, 100.0)
	_rel("moral", float(plan.get("moral", 0)))
	if plan.has("moves"):
		p.move_xp = float(p.move_xp) + 1.0
		_unlock_moves()
	d.last_focus = focus
	d.phase = "spiel"
	_pre_game()
	save()

func _grow(a: String, step: float) -> void:
	var p: Dictionary = d.player
	var v := float(p.attrs[a])
	var room := clampf((float(p.pot) - v) / 0.3, 0.0, 1.0)
	var age_f := clampf((31.0 - float(p.age)) / 8.0, 0.0, 1.0)
	p.attrs[a] = minf(v + step * (0.35 + room) * age_f, 0.99)

func _unlock_moves() -> void:
	var p: Dictionary = d.player
	for m: Dictionary in world.moves:
		if (p.moves as Array).has(m.id):
			continue
		if float(p.move_xp) >= float(m.cost) and float(p.attrs.dri) >= float(m.dri):
			p.moves.append(m.id)
			_mail("move", {"move": m.name})
			return

func _pre_game() -> void:
	var g: Array = Game.season_next_game()
	if g.is_empty():
		return
	var other: int = int(g[1]) if int(g[0]) == int(d.team) else int(g[0])
	var f := _facts(other, g)
	if (f.derby and rng.randf() < 0.6) or ((f.spitze or f.abstieg) and rng.randf() < 0.25):
		_interview("vor_spiel", f)

func _facts(other: int, g: Array) -> Dictionary:
	var rank := Game.season_rank(int(d.team))
	var n: int = (d.season.table as Array).size()
	var orank := Game.season_rank(other)
	var form := "hoch" if float(d.player.form) > 0.55 else "normal"
	var rep: int = rng.randi_range(0, (world.reporters as Array).size() - 1)
	var f := {"figur": d.player.name, "nachname": d.player.last, "verein": team().name, "gegner": Game.teams[other].name,
		"trainer": trainer_name(), "platz": rank, "liga": Game.league_name(league_id()), "nummer": int(d.player.num), "alter": int(d.player.age),
		"saison": int(d.season_no), "reihe": int(d.line), "reporter_idx": rep, "tore_saison": int(d.ss.g),
		"derby": is_derby(int(d.team), other), "heim": int(g[0]) == int(d.team) if not g.is_empty() else true, "form": form,
		"rolle": "sturm" if d.player.pos in ["C", "LW", "RW"] else "abwehr", "hist": _hist(),
		"gegner_rang": orank,
		"spitze": int(d.season.round) > 2 and rank <= 3 and orank <= 3,
		"abstieg": int(d.season.round) > 4 and rank > n - 2,
		"tor": [], "serie": 0, "vorlagen": 0, "tore": 0, "wochen": int(d.player.injury_len), "verletzt": injured(), "comeback": false,
	}
	var gap := Game.rating_of(other) - Game.rating_of(int(d.team))
	f.staerke = "stark" if gap > 0.05 else ("schwach" if gap < -0.06 else "gleich")
	return f

func _hist() -> Array:
	var out: Array = []
	var t: Array = d.tones
	if int(d.club_games) < 5:
		out.append("neu")
	if t.slice(-3).filter(func(x): return x == "a").size() >= 2:
		out.append("grossmaul")
	if t.size() >= 6 and t.slice(-6).all(func(x): return x == "b" or x == "t"):
		out.append("leise")
	return out

func _interview(ctx: String, f: Dictionary) -> void:
	var q := CareerTalk.pick(ctx, f, d, rng)
	if not q.is_empty():
		(d.todo as Array).append(q)

## Antwort i auf die erste Karte im Stapel.
func answer(i: int) -> Dictionary:
	var card: Dictionary = d.todo[0]
	var a: Dictionary = card.answers[i]
	for k: String in a.fx.keys():
		_rel(k, float(a.fx[k]))
	d.tones.append(a.tone)
	while (d.tones as Array).size() > 12:
		d.tones.pop_front()
	d.todo.pop_front()
	save()
	return a.fx

func _rel(k: String, v: float) -> void:
	d.rel[k] = clampf(float(d.rel[k]) + v, 0.0, 100.0)

# ---------------------------------------------------------------- Spiel

## Für Match und Master-Session: Die Sperre auf die Figur liest cfg.career_player.
func player_cfg(side: int) -> Dictionary:
	var p: Dictionary = d.player
	return {"side": side, "team": side, "name": p.name, "num": int(p.num), "role": int(ROLE_OF[p.pos]), "line": int(d.line),
		"ice_share": ice_share(), "control": d.mode, "moves": p.moves, "hand": p.hand, "real": false, "woman": p.woman}

func match_cfg() -> Dictionary:
	var g: Array = Game.season_next_game()
	var side := 0 if int(g[0]) == int(d.team) else 1
	var cfg := Game.make_match_cfg(g[0], g[1], [side == 0, side == 1], {"season": true, "career": true, "final": Game.is_final_game(), "career_player": player_cfg(side)})
	return cfg

## Figur in die Teamkopie einsetzen: gewählte Reihe, gewählte Position.
func dress_team(t: Dictionary) -> Dictionary:
	var p: Dictionary = d.player
	var a: Dictionary = p.attrs
	var fig := {"num": int(p.num), "name": p.name, "last": p.last, "gp": int(d.ss.gp), "goals": int(d.ss.g), "assists": int(d.ss.a),
		"spd": a.spd, "sho": a.sho, "pas": a.pas, "tkl": a.tkl, "dri": a.dri, "kpr": 0.3, "career": true, "look": p.look, "hand": p.hand}
	var players: Array = (t.players as Array).duplicate()
	var bench: Array = (t.bench as Array).duplicate()
	var role: int = ROLE_OF[p.pos]
	if injured():
		t.players = players
		t.bench = bench
		return t
	if int(d.line) <= 1:
		var old: Dictionary = players[role]
		players[role] = fig
		bench.insert(0, old)
	else:
		var i: int = (int(d.line) - 2) * 5 + role - 1
		bench.insert(mini(i, bench.size()), fig)
	t.players = players
	t.bench = bench
	return _unique_numbers(t)

## Doppelte Rückennummern vermeiden: Die Figur behält ihre, der Mitspieler weicht aus.
func _unique_numbers(t: Dictionary) -> Dictionary:
	var used := {}
	var lists: Array = [t.players, t.bench]
	for list: Array in lists:
		for q: Dictionary in list:
			if q.get("career", false):
				used[int(q.num)] = true
	for list: Array in lists:
		for j in list.size():
			var q: Dictionary = list[j]
			if q.get("career", false):
				continue
			if used.has(int(q.num)):
				q = q.duplicate()
				while used.has(int(q.num)):
					q.num = int(q.num) % 98 + 1
				list[j] = q
			used[int(q.num)] = true
	return t

## Figur aus der gespeicherten Aufstellung nehmen und wieder dorthin setzen, wo der Trainer sie will.
func place_figure(t: Dictionary) -> Dictionary:
	var players: Array = t.players
	var bench: Array = t.bench
	for i in players.size():
		if players[i].get("career", false) and not bench.is_empty():
			players[i] = bench.pop_front()
	t.bench = bench.filter(func(q): return not q.get("career", false))
	t["tribune"] = (t.get("tribune", []) as Array).filter(func(q): return not q.get("career", false))
	return dress_team(t)

## Echtes Spiel beendet. res: score, winner, extra wie Match.finished, goals aus sim.goal_log.
func finish_match(res: Dictionary, goals: Array) -> void:
	var c: Dictionary = res.cfg
	var sh: int = res.score[0]
	var sa: int = res.score[1]
	if sh == sa:
		if res.winner == 0:
			sh += 1
		else:
			sa += 1
	var side := 0 if int(c.team_idx[0]) == int(d.team) else 1
	var g := 0
	var a := 0
	for e: Dictionary in goals:
		if e.get("own", false) or int(e.team) != side:
			continue
		if e.get("name", "") == d.player.name:
			g += 1
		elif e.get("assist", "") == d.player.name:
			a += 1
	_book([c.team_idx[0], c.team_idx[1], sh, sa, res.extra], goals, g, a, true, false)

## Aufgeben im eigenen Spiel: 0:5 oder der höhere Rückstand. Kostet Vertrauen.
func forfeit(c: Dictionary, score: Array, goals: Array) -> void:
	var side := 0 if int(c.team_idx[0]) == int(d.team) else 1
	var s: Array = [int(score[0]), int(score[1])]
	s[1 - side] = maxi(s[1 - side], s[side] + 5)
	_rel("trainer", -6.0)
	_book([c.team_idx[0], c.team_idx[1], s[0], s[1], false], goals, 0, 0, true, false)

## Partie nur rechnen. Verletzt zählt sie automatisch so.
func sim_match() -> void:
	_tick()
	var g: Array = Game.season_next_game()
	var side := 0 if int(g[0]) == int(d.team) else 1
	var r: Dictionary = Game.sim_game(int(d.season.get("seed", 1)), int(d.season.round), int(g[0]), int(g[1]))
	var own_goals: int = r.gh if side == 0 else r.ga
	var mine := 0
	var help := 0
	var log_: Array = []
	if not injured():
		var share: float = ice_share() * (0.62 if d.player.pos in ["C", "LW", "RW"] else 0.26)
		share *= 0.7 + float(ovr()) / 100.0 + float(d.player.form) * 0.2 - Game.rating_of(int(d.team))
		for i in own_goals:
			var roll := rng.randf()
			if roll < share:
				mine += 1
				log_.append({"team": side, "name": d.player.name, "assist": "", "own": false})
			elif roll < share * 2.0:
				help += 1
				log_.append({"team": side, "name": "", "assist": d.player.name, "own": false})
	_book([g[0], g[1], r.gh, r.ga, r.extra], log_, mine, help, not injured(), true)

func _book(result: Array, goals: Array, g: int, a: int, played: bool, simulated: bool) -> void:
	_tick()
	var home := int(result[0])
	var side := 0 if home == int(d.team) else 1
	var other := int(result[1 - side])
	var my_score: int = result[2 + side]
	var op_score: int = result[3 - side]
	var won := my_score > op_score
	var extra: bool = result[4]
	var pre := _facts(other, [result[0], result[1]])
	Game.simulate_round_after_user(result, goals)
	var p: Dictionary = d.player
	var rate := 0.0
	if played:
		rate = clampf(5.8 + g * 0.95 + a * 0.6 + (0.5 if won else -0.4) + float(p.form) * 0.4 + rng.randf_range(-0.45, 0.45), 1.0, 10.0)
		p.form = clampf(float(p.form) * 0.8 + (rate - 6.3) * 0.13, -1.0, 1.0)
		p.fit = clampf(float(p.fit) - rng.randf_range(10.0, 18.0), 30.0, 100.0)
		_rel("trainer", (rate - 6.2) * 1.1)
		_rel("fans", (rate - 6.2) * 0.8 + (1.0 if won else -0.6))
		_rel("moral", (rate - 6.2) * 1.2 + (1.5 if won else -1.5))
		_rel("mates", 0.5 if won else -0.3)
		_scout(rate)
		d.ss.gp = int(d.ss.gp) + 1
		d.ss.g = int(d.ss.g) + g
		d.ss.a = int(d.ss.a) + a
		d.ss.rate = float(d.ss.rate) + rate
		d.stats.gp = int(d.stats.gp) + 1
		d.stats.g = int(d.stats.g) + g
		d.stats.a = int(d.stats.a) + a
		d.stats.best = maxi(int(d.stats.best), g + a)
		d.club_games = int(d.club_games) + 1
	(d.log as Array).append({"round": int(d.season.round) - 1, "g": g, "a": a, "rate": rate, "line": int(d.line), "played": played, "sim": simulated})
	d.streak.loss = 0 if won else int(d.streak.loss) + 1
	if played:
		d.streak.goal = int(d.streak.goal) + 1 if g > 0 else 0
		d.streak.nogoal = 0 if g > 0 else int(d.streak.nogoal) + 1
	d.streak.low = int(d.streak.low) + 1 if int(d.line) == 3 else 0
	_news_round(result, g, my_score, op_score)
	var f := pre
	f.ergebnis = "sieg" if won else "niederlage"
	f.diff = absi(my_score - op_score)
	f.extra = extra
	f.stand = "%d:%d" % [int(result[2]), int(result[3])]
	f.tore = g
	f.vorlagen = a
	f.serie = int(d.streak.goal)
	f.platz = Game.season_rank(int(d.team))
	_after_game(f, g, a, won, my_score, op_score, played)
	if Game.season_finished():
		_season_end()
	else:
		d.phase = "training"
		_mid_season()
	save()

func _after_game(f: Dictionary, g: int, a: int, won: bool, my: int, op: int, played: bool) -> void:
	var p: Dictionary = d.player
	# Rückkehr aus der Verletzung
	if int(p.injury) > 0:
		p.injury = int(p.injury) - 1
		if int(p.injury) == 0:
			p.back = true
	elif bool(p.back) and played:
		p.back = false
		f.comeback = true
		_interview("verletzung", f)
	# Tor-Interview hat Vorrang vor dem normalen
	var tor: Array = []
	if g > 0 and int(d.stats.g) == g:
		tor.append("erstes")
	if g >= 3:
		tor.append("hattrick")
	elif g == 2:
		tor.append("doppel")
	if g > 0 and won and my - op == 1:
		tor.append("sieg")
	if int(d.streak.goal) >= 4:
		f.serie = int(d.streak.goal)
		tor.append("serie")
	if a >= 3:
		tor.append("vorlagen")
	f.tor = tor
	# Höchstens ein Gespräch nach dem Abpfiff, Besonderes immer, Alltag nur manchmal.
	var big: bool = tor.has("erstes") or tor.has("hattrick") or tor.has("serie")
	if played and (big or (not tor.is_empty() and rng.randf() < 0.6)):
		_interview("nach_tor", f)
	elif played and rng.randf() < 0.3:
		_interview("nach_spiel", f)
	# Krisen
	if int(d.streak.loss) >= 4 and int(d.streak.loss) % 2 == 0:
		f.krise = "team"
		f.serie = int(d.streak.loss)
		_interview("krise", f)
	elif played and int(d.streak.nogoal) >= 6 and int(d.streak.nogoal) % 3 == 0 and d.player.pos in ["C", "LW", "RW"]:
		f.krise = "torlos"
		f.serie = int(d.streak.nogoal)
		_interview("krise", f)
		_headline("eigene_krise", {})
	elif int(d.streak.low) >= 6 and int(d.streak.low) % 6 == 0:
		f.krise = "bank"
		_interview("krise", f)
	_milestones(f)
	# Verletzung
	if played and not injured() and rng.randf() < 0.012 + (100.0 - float(p.fit)) / 6000.0:
		var names: Array = world.injuries
		p.injury_len = rng.randi_range(1, 6)
		p.injury = int(p.injury_len)
		p.injury_name = names[rng.randi_range(0, names.size() - 1)]
		_mail("verletzung", {"verletzung": p.injury_name, "wochen": int(p.injury_len)})
		_headline("verletzung", {"verletzung": p.injury_name, "wochen": int(p.injury_len)})
		f.verletzt = true
		f.wochen = int(p.injury_len)
		_interview("verletzung", f)
	# Reihe neu festlegen
	var was := int(d.line)
	d.line = line_for()
	var promised := int(d.contract.get("line", 0))
	if promised > 0 and played and int(d.line) > promised:
		d.broken = int(d.broken) + 1
		if int(d.broken) >= 5:
			d.broken = 0
			_rel("moral", -4.0)
			_mail("zusage")
	if int(d.line) < was:
		_mail("trainer_rauf", {"reihe": int(d.line)})
	elif int(d.line) > was:
		_mail("trainer_runter", {"reihe": int(d.line)})

func _milestones(f: Dictionary) -> void:
	var s: Dictionary = d.stats
	var pts: int = int(s.g) + int(s.a)
	var checks := {"g": int(s.g), "p": pts, "gp": int(s.gp)}
	var label := {"g": "%d Karrieretore", "p": "%d Karrierepunkte", "gp": "%d Karrierespiele"}
	for k: String in checks.keys():
		for m: int in MILESTONES[k]:
			var key := "%s%d" % [k, m]
			if checks[k] >= m and not (d.records as Array).has(key) and m > 1:
				d.records.append(key)
				f.rekord = label[k] % m
				_interview("rekord", f)
				_headline("rekord", {"rekord": f.rekord})
			elif checks[k] >= m and m == 1 and not (d.records as Array).has(key):
				d.records.append(key)

func _mid_season() -> void:
	var total: int = (d.season.rounds as Array).size()
	var r := int(d.season.round)
	if r == total / 2:
		var pts: int = int(d.ss.g) + int(d.ss.a)
		var per: float = float(pts) / maxf(1.0, float(d.ss.gp))
		var key := "gut" if per > 0.9 else ("mittel" if per > 0.4 else "schlecht")
		_mail("halbzeit", {"tore": int(d.ss.g), "vorlagen": int(d.ss.a), "kommentar": world.kommentare[key]})
		if per > 0.9:
			var who := _clubs_for(1)
			if not who.is_empty():
				_headline("geruecht", {"verein": Game.teams[who[0]].name})
		if int(d.contract.years) <= 1:
			var f := _facts(_any_rival(), [])
			_interview("vertrag", f)
	if r == total / 3 or r == total * 2 / 3:
		_national_game()
	if r == total / 2:
		_open_window("winter")

func _any_rival() -> int:
	for i: Variant in d.leagues[str(league_id())]:
		if int(i) != int(d.team):
			return int(i)
	return int(d.team)

## Nominierung nach Leistung; das Länderspiel wird gerechnet.
func _national_game() -> void:
	if injured() or ovr() < 74 or float(d.player.form) < -0.2 or tier() > 1 and ovr() < 80:
		return
	var lands: Array = world.national
	var land: String = lands[rng.randi_range(0, lands.size() - 1)]
	var first: bool = not d.national.called
	d.national.called = true
	_mail("national", {"land": land})
	var gf := rng.randi_range(2, 7)
	var ga := rng.randi_range(2, 7)
	var mine := 0
	for i in gf:
		if rng.randf() < 0.16:
			mine += 1
	d.national.caps = int(d.national.caps) + 1
	d.national.goals = int(d.national.goals) + mine
	_mail("national_res", {"land": land, "stand": "%d:%d" % [gf, ga], "einsaetze": int(d.national.caps), "ltore": int(d.national.goals)})
	if first:
		_headline("national", {})
		var f := _facts(_any_rival(), [])
		f.land = land
		_interview("national", f)

# ---------------------------------------------------------------- Saisonende

func _sim_table(ids: Array, salt: int) -> Array:
	var pts := {}
	for i: Variant in ids:
		pts[int(i)] = 0.0
	var seed_: int = hash([int(d.seed), int(d.year), salt])
	var rounds: Array = Game._double_round_robin(ids.map(func(x): return int(x)))
	for r in rounds.size():
		for g: Array in rounds[r]:
			var s: Dictionary = Game.sim_game(seed_, r, int(g[0]), int(g[1]))
			var home_win: bool = s.gh > s.ga
			var w: int = 2 if s.extra else 3
			var l: int = 1 if s.extra else 0
			pts[int(g[0])] += (w if home_win else l) + float(s.gh - s.ga) * 0.001
			pts[int(g[1])] += (l if home_win else w) + float(s.ga - s.gh) * 0.001
	var out: Array = pts.keys()
	out.sort_custom(func(a, b): return pts[a] > pts[b])
	return out

## Aufsteiger up wandert in die obere Liste, Absteiger down in die untere.
func _swap(up_list: Array, down_list: Array, up: int, down: int) -> void:
	up_list.erase(down)
	down_list.erase(up)
	up_list.append(up)
	down_list.append(down)

## Tabelle jeder Liga der Laufbahn, die eigene aus dem echten Saisonverlauf.
func _final_tables() -> Dictionary:
	var out := {}
	var own := str(league_id())
	for lid: String in (d.leagues as Dictionary).keys():
		if lid == own:
			out[lid] = Game.sorted_table().map(func(r): return int(r.team))
		else:
			out[lid] = _sim_table(d.leagues[lid], int(lid))
	return out

func _season_end() -> void:
	_tick()
	d.phase = "sommer"
	var tables := _final_tables()
	var lid := league_id()
	var rank := Game.season_rank(int(d.team))
	var events: Array = []
	var f := _facts(_any_rival(), [])
	f.platz = rank
	f.tore_saison = int(d.ss.g)
	f.termin = "ende"
	var ups: Array = []
	var downs: Array = []
	if d.player.woman:
		var top: Array = tables["2448"]
		var low: Array = tables["9002"]
		ups.append(low[0])
		downs.append(top[top.size() - 1])
		_swap(d.leagues["2448"], d.leagues["9002"], low[0], top[top.size() - 1])
	else:
		var top: Array = tables["2447"]
		var n: int = top.size()
		_swap(d.leagues["2447"], d.leagues["2449"], tables["2449"][0], top[n - 1])
		_swap(d.leagues["2447"], d.leagues["2450"], tables["2450"][0], top[n - 2])
		ups.append_array([tables["2449"][0], tables["2450"][0]])
		downs.append_array([top[n - 1], top[n - 2]])
	var me_team := int(d.team)
	if rank == 1:
		events.append("meister")
		_headline("meister", {"liga": Game.league_name(lid)})
	if ups.has(me_team):
		events.append("aufstieg")
		_mail("aufstieg")
		_headline("aufstieg", {})
	if downs.has(me_team):
		events.append("abstieg")
		_mail("abstieg")
		_headline("abstieg", {})
	for e: String in events:
		f.saison_ereignis = e
		_interview("saison", f)
	var awards := _awards(rank)
	f.erase("saison_ereignis")
	if events.is_empty() or int(d.player.age) >= 31:
		_interview("saison", f)
	var avg: float = float(d.ss.rate) / maxf(1.0, float(d.ss.gp))
	var row := {"year": int(d.year), "no": int(d.season_no), "team": String(team().name), "team_idx": int(d.team), "league": Game.league_name(lid), "rank": rank,
		"gp": int(d.ss.gp), "g": int(d.ss.g), "a": int(d.ss.a), "rate": snappedf(avg, 0.1), "age": int(d.player.age), "events": events, "awards": awards}
	d.history.append(row)
	(d.todo as Array).append({"kind": "summary", "row": row})
	_age()
	d.contract.years = int(d.contract.years) - 1
	if not (d.loan as Dictionary).is_empty():
		_end_loan()
	if int(d.player.age) >= RETIRE_FORCE:
		_retire()
		return
	if int(d.player.age) >= RETIRE_ASK:
		(d.todo as Array).append({"kind": "retire_ask"})
	_open_window("sommer")

func _awards(rank: int) -> Array:
	var out: Array = []
	var top: Array = Game.top_scorers(3)
	var name_: String = d.player.name
	var avg: float = float(d.ss.rate) / maxf(1.0, float(d.ss.gp))
	if not top.is_empty() and top[0].name == name_:
		out.append("Topscorer der Liga")
	if top.any(func(e): return e.name == name_) and avg >= 7.0:
		out.append("Spieler der Saison")
	if int(d.player.age) <= 21 and int(d.ss.g) + int(d.ss.a) >= int(d.ss.gp) / 2 and int(d.ss.gp) >= 8:
		out.append("Nachwuchs des Jahres")
	if rank == 1:
		out.append("Meister %s %d" % [Game.league_name(league_id(), true), int(d.year)])
	for a: String in out:
		d.awards.append({"name": a, "year": int(d.year)})
		_mail("auszeichnung", {"preis": a})
		_headline("preis", {"preis": a})
	return out

func _age() -> void:
	var p: Dictionary = d.player
	p.age = int(p.age) + 1
	var age := int(p.age)
	if age >= 31:
		for a: String in ATTRS:
			var loss := rng.randf_range(0.004, 0.012) * (1.6 if a == "spd" else 1.0) * (1.0 + float(age - 31) * 0.25)
			p.attrs[a] = maxf(0.35, float(p.attrs[a]) - loss)
	p.fit = 100.0
	p.form = 0.0

func _clubs_for(level: int) -> Array:
	var my := float(ovr()) / 100.0
	var hi := my + 0.02 + 0.03 * level
	var lo := my - 0.1
	var all: Array = []
	for lid: String in (d.leagues as Dictionary).keys():
		if int(TIER[int(lid)]) == 0 and my < 0.72:
			continue
		for i: Variant in d.leagues[lid]:
			var idx := int(i)
			var r := Game.rating_of(idx)
			if idx != int(d.team) and r >= lo and r <= hi:
				all.append(idx)
	all.sort_custom(func(a, b):
		var ra := Game.rating_of(a)
		var rb := Game.rating_of(b)
		return ra > rb or (ra == rb and a < b))
	return all

func _salary(club: int) -> int:
	return int(snappedf(300.0 + float(ovr()) * 14.0 * (0.6 + Game.rating_of(club)), 50.0))

# ---------------------------------------------------------------- Transfers

## Marktwert in Euro aus Stärke, Alter und Leistung. Ohne Alter (echte Spieler) neutral.
static func value_of(strength: float, age: int, perf: float) -> int:
	var base := pow(clampf((strength - 0.35) / 0.6, 0.03, 1.0), 3.0) * 90000.0
	var young := 1.0
	if age > 0:
		young = 1.25 - absf(float(age) - 25.0) * 0.035 if age <= 30 else maxf(0.25, 1.05 - float(age - 30) * 0.14)
	return maxi(500, int(snappedf(base * young * clampf(0.75 + perf, 0.7, 1.6), 500.0)))

func my_value() -> int:
	var gp := maxf(1.0, float(d.ss.gp))
	var perf: float = (float(d.ss.rate) / gp - 6.2) * 0.25 if int(d.ss.gp) > 0 else 0.0
	return value_of(float(ovr()) / 100.0, int(d.player.age), perf)

func player_value(p: Dictionary, role: int) -> int:
	var perf: float = (float(p.get("goals", 0)) + float(p.get("assists", 0))) / maxf(1.0, float(p.get("gp", 1))) * 0.25
	return value_of(Game.player_fit(p, role), 0, perf)

## Stammverein, an den die Figur nach der Leihe oder dem Sommerwechsel gehört.
func _home_club() -> int:
	return int(d.next_team) if int(d.next_team) >= 0 else int(d.team)

## Beste Rolle eines Feldspielers.
static func best_role(p: Dictionary) -> int:
	var best := 1
	for r in range(2, 6):
		if Game.player_fit(p, r) > Game.player_fit(p, best):
			best = r
	return best

## Kader im Spielstand: Original minus Abgänge plus Zugänge. Die Originaldaten bleiben unberührt.
func squad(t: Dictionary) -> Dictionary:
	_index_market()
	var id := String(t.id)
	var moved: Dictionary = d.market.moved
	var keep := func(p: Dictionary) -> bool: return not moved.has("%s|%s" % [id, p.name])
	var bench: Array = (t.bench as Array).filter(keep)
	var players: Array = (t.players as Array).duplicate()
	var gain: Array = _incoming.get(id, [])
	for p: Dictionary in gain:
		var r: int = best_role(p)
		if Game.player_fit(p, r) > Game.player_fit(players[r], r):
			bench.append(players[r])
			players[r] = p
		else:
			bench.append(p)
	bench.sort_custom(func(a, b): return Game.player_fit(a, best_role(a)) > Game.player_fit(b, best_role(b)))
	var out := t.duplicate()
	out.players = players
	out.bench = bench
	return _unique_numbers(out)

func _index_market() -> void:
	if _built:
		return
	_built = true
	_incoming = {}
	var moved: Dictionary = d.market.moved
	var keys: Array = moved.keys()
	keys.sort()  # JSON sortiert beim Laden um, die Reihenfolge darf nichts ändern.
	for key: String in keys:
		var from := key.get_slice("|", 0)
		var who := key.get_slice("|", 1)
		var to := String(moved[key])
		for t: Dictionary in Game.teams:
			if t.id == from:
				for p: Dictionary in t.bench:
					if p.name == who:
						if not _incoming.has(to):
							_incoming[to] = []
						_incoming[to].append(p)
				break

func _universe() -> Array:
	var out: Array = []
	for lid: String in (d.leagues as Dictionary).keys():
		out.append_array(d.leagues[lid])
	out = out.map(func(x): return int(x))
	out.sort()
	return out

## Spieler, die im Kader hinter der ersten Wahl stehen und auf dem Markt sind. Nur lesend.
func transfer_list(limit := 40) -> Array:
	var out: Array = []
	for i: int in _universe():
		var t := squad(Game.teams[i])
		var bench: Array = t.bench
		if bench.size() + 5 <= MIN_FIELD:
			continue
		for p: Dictionary in bench.slice(-2):
			if p.get("career", false):
				continue
			var r := best_role(p)
			out.append({"name": p.name, "club": String(t.name), "role": Game.ROLE_NAMES[r], "ovr": roundi(Game.player_fit(p, r) * 100.0), "value": player_value(p, r)})
	out.sort_custom(func(a, b): return a.value > b.value)
	return out.slice(0, limit)

## Marktwerte des eigenen Kaders, absteigend.
func squad_values() -> Array:
	var t := Game.team_for_match(int(d.team))
	var out: Array = []
	for p: Dictionary in (t.players as Array).slice(1) + (t.bench as Array):
		var r := best_role(p)
		out.append({"name": p.name, "role": Game.ROLE_NAMES[r], "ovr": roundi(Game.player_fit(p, r) * 100.0),
			"value": my_value() if p.get("career", false) else player_value(p, r), "me": p.get("career", false)})
	out.sort_custom(func(a, b): return a.value > b.value)
	return out

## Vereine kaufen dort, wo ihre Startfünf am schwächsten ist. Kein Grund, keine Aussage: nur der Wechsel.
func _ai_transfers(range_: Array, window: String) -> void:
	var clubs := _universe()
	var want := rng.randi_range(range_[0], range_[1])
	var done := 0
	var tries := 0
	while done < want and tries < want * 6:
		tries += 1
		var buyer: int = clubs[rng.randi_range(0, clubs.size() - 1)]
		var bt := squad(Game.teams[buyer])
		if (bt.bench as Array).size() + 5 >= MAX_FIELD:
			continue
		var role := 1
		for r in range(2, 6):
			if Game.player_fit(bt.players[r], r) < Game.player_fit(bt.players[role], role):
				role = r
		var seller: int = clubs[rng.randi_range(0, clubs.size() - 1)]
		var st: Dictionary = Game.teams[seller]
		if seller == buyer or bool(st.get("fictional", false)) != bool(bt.get("fictional", false)):
			continue
		var cur := squad(st)
		if (cur.bench as Array).size() + 5 <= MIN_FIELD:
			continue
		# Nur Original-Bankspieler sind wechselbar: Sie lassen sich über den Schlüssel eindeutig finden.
		var pool: Array = (st.bench as Array).filter(func(p): return not d.market.moved.has("%s|%s" % [st.id, p.name]))
		if pool.is_empty():
			continue
		var p: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		var gain: float = Game.player_fit(p, role) - Game.player_fit(bt.players[role], role)
		if gain < -0.04:
			continue
		var key := "%s|%s" % [st.id, p.name]
		d.market.moved[key] = String(bt.id)
		_built = false
		var value := player_value(p, best_role(p))
		_shift(String(bt.id), clampf(gain * 0.06, 0.0, 0.012))
		_shift(String(st.id), -0.003)
		(d.market.log as Array).push_front({"name": p.name, "from": String(st.name), "to": String(bt.name), "value": value, "year": int(d.year), "window": window})
		while (d.market.log as Array).size() > 120:
			d.market.log.pop_back()
		if buyer == int(d.team) or seller == int(d.team) or done == 0:
			_headline("transfer", {"spieler": p.name, "von": String(st.name), "zu": String(bt.name)})
		done += 1

func _shift(id: String, v: float) -> void:
	d.market.delta[id] = clampf(float(d.market.delta.get(id, 0.0)) + v, -0.05, 0.05)

## Stärkeänderung eines Vereins durch Transfers, von Game.rating_of gelesen.
func rating_delta(id: String) -> float:
	return float(d.market.delta.get(id, 0.0))

func _scout(rate: float) -> void:
	if rate < 7.4:
		return
	var list := _clubs_for(2)
	if list.is_empty():
		return
	var club: int = list[rng.randi_range(0, list.size() - 1)]
	var id := String(Game.teams[club].id)
	var was := float(d.scouts.get(id, 0.0))
	d.scouts[id] = minf(100.0, was + 10.0 + (rate - 7.4) * 8.0)
	if was < 30.0 and float(d.scouts[id]) >= 30.0:
		_mail("scout", {"verein2": Game.teams[club].name})

## Vereine mit dem größten Interesse zuerst.
func scout_list() -> Array:
	var out: Array = []
	for id: String in (d.scouts as Dictionary).keys():
		for i: int in _universe():
			if Game.teams[i].id == id:
				out.append({"club": i, "level": float(d.scouts[id])})
	out.sort_custom(func(a, b): return a.level > b.level or (a.level == b.level and a.club < b.club))
	return out

func _update_plan() -> void:
	var was := String(d.plan)
	if int(d.line) == 3 and float(d.rel.trainer) < 40.0:
		d.plan = "abgabe"
	elif int(d.line) == 1 and float(d.rel.trainer) >= 50.0:
		d.plan = "schluessel"
	else:
		d.plan = "kader"
	if d.plan != was and d.plan != "kader":
		_mail("plan_" + String(d.plan))

## Wechselwunsch der Figur. Kostet Ansehen, bringt im nächsten Fenster mehr Angebote.
func request_transfer(on: bool) -> void:
	_tick()
	if on and not d.wish:
		_rel("trainer", -4.0)
		_rel("fans", -3.0)
		_headline("wechselwunsch")
	d.wish = on
	save()

func _open_window(kind: String) -> void:
	d.window = kind
	_update_plan()
	_ai_transfers(SUMMER_MOVES if kind == "sommer" else WINTER_MOVES, kind)
	_mail("fenster_" + kind, {"wert": my_value()})
	if kind == "sommer":
		var ends := int(d.contract.years) <= 0 and (d.loan as Dictionary).is_empty()
		_summer_offers(ends)
		if ends and d.plan != "abgabe":
			(d.todo as Array).append(_offer(_home_club()))
		for id: String in (d.scouts as Dictionary).keys():
			d.scouts[id] = float(d.scouts[id]) * 0.5
		for id: String in (d.market.delta as Dictionary).keys():
			d.market.delta[id] = float(d.market.delta[id]) * 0.7
	elif (d.loan as Dictionary).is_empty() and (bool(d.wish) or d.plan == "abgabe" or rng.randf() < 0.2):
		_summer_offers(false, 1)

## Erst Interessenten, dann passende Vereine. Wer kaum spielt, bekommt auch Leihangebote.
func _summer_offers(ends: bool, limit := 2) -> void:
	var picks: Array = []
	for e: Dictionary in scout_list():
		if float(e.level) >= 20.0 and int(e.club) != _home_club():
			picks.append(int(e.club))
	var list := _clubs_for(1)
	for c: int in list:
		if picks.size() >= limit + (1 if d.wish else 0):
			break
		if c != _home_club() and not picks.has(c) and (ends or d.wish or rng.randf() < 0.55):
			picks.append(c)
	for c: int in picks.slice(0, limit + (1 if d.wish else 0)):
		(d.todo as Array).append(_offer(c))
	var young: bool = int(d.player.age) <= 23 and int(d.line) >= 2 and rng.randf() < 0.5
	if (d.loan as Dictionary).is_empty() and (int(d.line) == 3 or d.plan == "abgabe" or young):
		var low := _loan_clubs()
		if not low.is_empty():
			(d.todo as Array).push_front(_offer(low[rng.randi_range(0, low.size() - 1)], true))

## Schwächere Vereine, bei denen die Figur spielen würde.
func _loan_clubs() -> Array:
	var my := float(ovr()) / 100.0
	return _universe().filter(func(i): return i != _home_club() and Game.rating_of(i) <= my + 0.02 and Game.rating_of(i) >= my - 0.14)

func _offer(club: int, loan := false) -> Dictionary:
	var own := club == _home_club()
	var r := Game.rating_of(club)
	var fit := float(ovr()) / 100.0 - r
	var role_i := 2 if fit > 0.0 else (1 if fit > -0.05 else 0)
	if fit > 0.06:
		role_i = 3
	var salary := _salary(club)
	var fee := 0
	if not own and not loan and int(d.contract.years) > 0:
		fee = int(snappedf(float(my_value()) * (0.7 + 0.25 * float(d.contract.years)) * (1.4 if d.plan == "schluessel" else 1.0), 500.0))
	return {"kind": "offer", "club": club, "years": 1 if loan else rng.randi_range(1, 3), "salary": salary, "role": ROLES[role_i], "line": 0, "own": own, "from": _official(),
		"loan": loan, "fee": fee, "talks": 0, "note": "",
		"cap": {"salary": int(snappedf(float(salary) * rng.randf_range(1.08, 1.35), 50.0)), "role": mini(3, role_i + 1), "line": clampi(3 - role_i, 1, 3)}}

## Forderung an den Verein. Rückgabe: ok (zugesagt), final (keine weitere Runde).
## want: salary, years, role (Index in ROLES), line (0 keine Zusage, sonst zugesagte Reihe).
func negotiate(want: Dictionary) -> Dictionary:
	_tick()
	var card: Dictionary = d.todo[0]
	var cap: Dictionary = card.cap
	card.talks = int(card.talks) + 1
	var line := int(want.line)
	var fits_line: bool = line == 0 or line >= int(cap.line)
	var ok: bool = int(want.salary) <= int(cap.salary) and int(want.role) <= int(cap.role) and fits_line
	card.years = clampi(int(want.years), 1, 1 if card.loan else 3)
	card.salary = mini(int(want.salary), int(cap.salary))
	card.role = ROLES[mini(int(want.role), int(cap.role))]
	card.line = line if fits_line else int(cap.line)
	var final := int(card.talks) >= 3
	var talk: Dictionary = world.verhandlung
	var pool: Array = talk.ok if ok else (talk.final if final else talk.gegen)
	card.note = String(pool[rng.randi_range(0, pool.size() - 1)])
	card.final = final or ok
	save()
	return {"ok": ok, "final": final, "text": card.note}

func _official() -> String:
	return world.officials[int(d.official) % (world.officials as Array).size()]

func answer_offer(accept: bool) -> void:
	_tick()
	var card: Dictionary = d.todo.pop_front()
	if accept:
		var club: int = card.club
		var terms := {"years": int(card.years), "salary": int(card.salary), "role": card.role, "line": int(card.line)}
		if card.loan:
			d.loan = {"parent": _home_club(), "contract": d.contract}
			d.contract = terms
			_mail("leihe", {"verein2": Game.teams[club].name})
			_headline("leihe", {"verein": Game.teams[club].name})
			_join(club)
		elif card.own:
			d.contract = terms
		else:
			d.contract = terms
			d.wish = false
			_mail("wechsel", {"verein": Game.teams[club].name})
			_headline("wechsel", {"verein": Game.teams[club].name})
			_join(club)
		# Andere offene Angebote dieses Fensters verfallen.
		d.todo = (d.todo as Array).filter(func(c): return c.kind != "offer")
	save()

## Im Sommer gilt der Wechsel zur neuen Saison, im Winter sofort.
func _join(club: int) -> void:
	if d.window == "winter":
		_winter_move(club)
	else:
		d.next_team = club

## Rückrunde beim neuen Verein: Dessen Liga wird bis zum gleichen Spieltag vorgerechnet.
func _winter_move(club: int) -> void:
	var at := int(d.season.round)
	d.team = club
	d.club_games = 0
	var lid := _league_of(club)
	Game.new_season(club, false, (d.leagues[str(lid)] as Array).map(func(x): return int(x)), lid)
	Game.season.seed = hash([int(d.seed), int(d.year), 11]) % 1000000000
	var total: int = (Game.season.rounds as Array).size()
	while int(Game.season.round) < mini(at, total / 2):
		Game.simulate_round_after_user([])
	d.season = Game.season
	d.log = []
	d.streak.loss = 0
	d.line = line_for()

func _end_loan() -> void:
	d.contract = d.loan.contract
	d.contract.years = int(d.contract.years) - 1
	d.next_team = int(d.loan.parent)
	d.loan = {}
	_mail("leihe_ende")

func answer_retire(stop: bool) -> void:
	_tick()
	d.todo.pop_front()
	if stop:
		_retire()
	save()

func _retire() -> void:
	d.retired = true
	d.ended = true
	d.todo = (d.todo as Array).filter(func(c): return c.kind == "summary" or c.kind == "interview")
	_headline("ende", {})

## Zusammenfassung gelesen.
func dismiss() -> void:
	d.todo.pop_front()
	save()

## Sommer vorbei: Vereinswechsel anwenden, nächste Saison anlegen.
func next_season() -> void:
	_tick()
	d.window = ""
	if int(d.next_team) < 0 and int(d.contract.years) <= 0:
		d.contract = {"years": 1, "salary": _salary(int(d.team)), "role": d.contract.role, "line": 0}
		_mail("vertrag_auto")
	d.year = int(d.year) + 1
	d.season_no = int(d.season_no) + 1
	_start_season(false)
	save()

func _league_of(idx: int) -> int:
	for lid: String in (d.leagues as Dictionary).keys():
		for i: Variant in d.leagues[lid]:
			if int(i) == idx:
				return int(lid)
	return int(Game.teams[idx].league)

func _start_season(first: bool) -> void:
	var moved := int(d.next_team) >= 0
	var abroad := false
	if moved:
		d.team = int(d.next_team)
		d.next_team = -1
		d.club_games = 0
		abroad = tier() != 0 and int(TIER[_league_of(int(d.team))]) == 0
	var lid := _league_of(int(d.team))
	var ids: Array = (d.leagues[str(lid)] as Array).map(func(x): return int(x))
	Game.new_season(int(d.team), false, ids, lid)
	Game.season.seed = hash([int(d.seed), int(d.year), 7]) % 1000000000  # Laden darf nichts ändern
	d.season = Game.season
	d.ss = {"gp": 0, "g": 0, "a": 0, "rate": 0.0}
	d.log = []
	d.streak.loss = 0
	d.line = line_for()
	d.phase = "training"
	var f := _facts(_any_rival(), [])
	f.termin = "start"
	if abroad:
		f.saison_ereignis = "ausland"
	elif moved:
		f.saison_ereignis = "wechsel"
	_interview("saison", f)

# ---------------------------------------------------------------- Post und Schlagzeilen

func _vals(extra := {}) -> Dictionary:
	var v := {"vorname": d.player.first, "figur": d.player.name, "verein": team().name, "agent": d.agent, "trainer": trainer_name(),
		"funktionaer": _official(), "liga": Game.league_name(league_id())}
	v.merge(extra, true)
	return v

func _mail(key: String, extra := {}) -> void:
	var list: Array = world.mail[key]
	var m: Dictionary = list[rng.randi_range(0, list.size() - 1)]
	var v := _vals(extra)
	(d.mail as Array).push_front({"from": _fill(world.von[m.von], v), "subject": _fill(m.betreff, v), "text": _fill(m.text, v), "read": false,
		"year": int(d.year), "day": Game.season_matchday() if not (d.season as Dictionary).is_empty() else 1})
	while (d.mail as Array).size() > 60:
		d.mail.pop_back()

func _headline(key: String, extra := {}) -> void:
	var list: Array = world.news[key]
	var v := _vals(extra)
	if not extra.has("verein"):
		v.verein = team().name
	(d.news as Array).push_front({"text": _fill(list[rng.randi_range(0, list.size() - 1)], v), "kind": key, "year": int(d.year)})
	while (d.news as Array).size() > 40:
		d.news.pop_back()

## Schlagzeilen zum Spieltag: Ergebnisse von Vereinen, keine Personen außer der eigenen Figur.
func _news_round(result: Array, g: int, my: int, op: int) -> void:
	var results: Array = d.season.results
	if results.is_empty():
		return
	var last: Array = results[results.size() - 1]
	var best: Array = []
	var spread := -1
	for r: Array in last:
		if int(r[0]) == int(result[0]):
			continue
		var s: int = absi(int(r[2]) - int(r[3]))
		if s > spread:
			spread = s
			best = r
	if not best.is_empty():
		var hw: bool = int(best[2]) > int(best[3])
		_headline("ergebnis", {"sieger": Game.teams[int(best[0] if hw else best[1])].name, "verlierer": Game.teams[int(best[1] if hw else best[0])].name,
			"stand": "%d:%d" % [maxi(int(best[2]), int(best[3])), mini(int(best[2]), int(best[3]))]})
	var table := Game.sorted_table()
	if not table.is_empty() and int(d.season.round) % 3 == 0:
		_headline("spitze", {"team": Game.teams[int(table[0].team)].name, "spieltag": Game.season_matchday(int(d.season.round) - 1)})
	if g > 0:
		_headline("eigenes_tor", {"tore": g, "stand": "%d:%d" % [int(result[2]), int(result[3])]})

static func _fill(s: String, v: Dictionary) -> String:
	for k: String in v.keys():
		var x: Variant = v[k]
		s = s.replace("{%s}" % k, str(int(x)) if x is float else str(x))
	return s
