extends Node
## Teams, Einstellungen, Tastenbelegung, Aufstellungen, Saisonstand. Autoload "Game".

signal settings_changed
signal device_changed(pad: bool)

const SAVE_FILE := "saison.json"
const SETTINGS_FILE := "einstellungen.json"
const LINEUP_FILE := "aufstellungen.json"
const SEASON_VERSION := 3

const LEVELS := ["Amateur", "Profi", "Weltklasse", "Legende"]
const LENGTHS := [120.0, 180.0, 300.0, 480.0, 1200.0]
const CAMERAS := ["tv", "tief", "hinter_tor"]
const CAMERA_NAMES := {"tv": "TV-Kamera", "tief": "Tief und nah", "hinter_tor": "Hinter dem Tor"}
const QUALITIES := ["Niedrig", "Mittel", "Hoch"]
const RESOLUTIONS := ["1280x720", "1600x900", "1920x1080", "2560x1440"]

## Rollen in der Reihenfolge von SimPlayer.Role.
const ROLE_NAMES := ["TW", "LV", "RV", "C", "LS", "RS"]
const ROLE_LONG := ["Torwart", "Linker Verteidiger", "Rechter Verteidiger", "Center", "Linker Stürmer", "Rechter Stürmer"]

## Belegbare Aktionen. Pause bleibt fest auf Esc und Start.
const BIND_ACTIONS := [
	{"id": "up", "name": "Laufen: hoch", "pad": false},
	{"id": "down", "name": "Laufen: runter", "pad": false},
	{"id": "left", "name": "Laufen: links", "pad": false},
	{"id": "right", "name": "Laufen: rechts", "pad": false},
	{"id": "sprint", "name": "Sprint", "pad": true},
	{"id": "pass", "name": "Pass / Spieler wechseln", "pad": true},
	{"id": "shot", "name": "Schuss / Stocheinsatz", "pad": true},
	{"id": "lob", "name": "Lupfer / Blocken", "pad": true},
	{"id": "through", "name": "Steilpass", "pad": true},
	{"id": "switch", "name": "Spieler wechseln", "pad": true},
	{"id": "shot_fake", "name": "Schussfinte", "pad": true, "group": "move"},
	{"id": "zorro", "name": "Zorro", "pad": true, "group": "move"},
	{"id": "tunnel", "name": "Tunnel", "pad": true, "group": "move"},
	{"id": "spin", "name": "Drehung", "pad": true, "group": "move"},
	{"id": "drag", "name": "Ball vorbeiziehen", "pad": true, "group": "move"},
	{"id": "backhand", "name": "Rückhand", "pad": true, "group": "move"},
	{"id": "bauer", "name": "Bauerntrick", "pad": true, "group": "move"},
	{"id": "bank", "name": "Bandenpass", "pad": true},
	{"id": "line_change", "name": "Reihenwechsel", "pad": true},
	{"id": "pull_keeper", "name": "Torwart raus", "pad": true},
]
const NEW_BINDINGS := ["bauer", "bank", "line_change", "pull_keeper"]  ## Später dazugekommen
const DEFAULT_KEYS := {
	"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "sprint": KEY_SHIFT,
	"pass": KEY_J, "shot": KEY_K, "lob": KEY_L, "through": KEY_U, "switch": KEY_Q,
	"shot_fake": KEY_I, "zorro": KEY_O, "tunnel": KEY_P, "spin": KEY_N, "drag": KEY_M, "backhand": KEY_H,
	"bauer": KEY_B, "bank": KEY_E, "line_change": KEY_R, "pull_keeper": KEY_T,
}
## Gamepad: Werte unter PAD_AXIS sind JoyButton, ab PAD_AXIS Achsen (PAD_AXIS + JoyAxis).
const PAD_AXIS := 200
const AXIS_THRESHOLD := 0.4
const DEFAULT_PADS := {
	"sprint": PAD_AXIS + JOY_AXIS_TRIGGER_RIGHT, "pass": JOY_BUTTON_A, "shot": JOY_BUTTON_X,
	"lob": JOY_BUTTON_B, "through": JOY_BUTTON_Y, "switch": JOY_BUTTON_LEFT_SHOULDER,
	"shot_fake": PAD_AXIS + JOY_AXIS_TRIGGER_LEFT, "spin": JOY_BUTTON_RIGHT_SHOULDER,
	"tunnel": JOY_BUTTON_LEFT_STICK, "drag": JOY_BUTTON_RIGHT_STICK,
	"zorro": -1, "backhand": -1,
	"bauer": JOY_BUTTON_DPAD_RIGHT, "bank": JOY_BUTTON_DPAD_LEFT, "line_change": JOY_BUTTON_DPAD_DOWN, "pull_keeper": JOY_BUTTON_DPAD_UP,
}

const TEAMS_PATH := "res://assets/data/teams.json"

var teams: Array = []
var leagues: Dictionary = {}
var data_stand := ""
var settings := default_settings()
var lineups: Dictionary = {}
var season: Dictionary = {}
var career = null  ## Laufende Karriere (Career). Ohne Typ, damit Testskripte ohne Autoload kompilieren.
var extra_leagues: Dictionary = {}  ## Erfundene Ligen der Karriere
var _season_stash: Dictionary = {}
var season_note := ""  ## Hinweis, falls ein Spielstand repariert oder verworfen wurde
var match_cfg: Dictionary = {}
var data_dir := "user://"
var dev_mode := false  ## Standbilder, Tests: Fenster und Spielstände bleiben unberührt
var pad_active := false

var _echo_action := ""
var _echo_t := 0.0

static func default_settings() -> Dictionary:
	return {
		"difficulty": 1, "length_idx": 1,
		"music": 0.7, "sound": 1.0, "sfx": 1.0, "crowd": 0.8,
		"camera": "tv", "quality": 2, "replays": true,
		"assist_shot": 0.5, "assist_pass": 0.7, "show_aim": true,
		"fullscreen": true, "resolution": "1920x1080",
		"show_radar": true, "show_names": true,
		"bindings": {"key": DEFAULT_KEYS.duplicate(), "pad": DEFAULT_PADS.duplicate()},
		"tutorial_done": false,
		"favorite_team": "",
	}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--profil="):
			data_dir = a.substr(9).trim_suffix("/") + "/"
			DirAccess.make_dir_recursive_absolute(data_dir)
		if a in ["--demo", "--human", "--careertest"] or a.begins_with("--menushot") or a.begins_with("--uishot") or a.begins_with("--uitest") or a.begins_with("--hudshot"):
			dev_mode = true
	_build_teams()
	_menu_actions()
	_load_settings()
	_load_lineups()
	_load_season()
	apply_audio()
	apply_video()

## Echte Teams aus tools/data/build_teams.py (Stand siehe data_stand).
func _build_teams() -> void:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEAMS_PATH))
	teams = v.teams
	leagues = v.leagues
	data_stand = v.stand

func league_ids() -> Array:
	var out: Array = []
	for k in leagues.keys():
		out.append(int(k))
	out.sort()
	return out

func league_name(id: int, short := false) -> String:
	var l: Dictionary = leagues.get(str(id), extra_leagues.get(str(id), {}))
	return String(l.get("short" if short else "name", "Liga"))

func league_teams(league_id: int) -> Array:
	var out: Array = []
	for i in teams.size():
		if int(teams[i].league) == league_id:
			out.append(i)
	return out

func team_rating(t: Dictionary) -> int:
	return roundi(t.rating * 100.0)

func team_index(id: String) -> int:
	for i in teams.size():
		if String(teams[i].id) == id:
			return i
	return -1

## Stärke einer Figur auf ihrer Position (0..1). Bewertet, was die Position wirklich braucht.
static func player_fit(p: Dictionary, role: int) -> float:
	match role:
		0:
			return float(p.get("kpr", 0.5))
		1, 2:
			return p.tkl * 0.45 + p.pas * 0.25 + p.spd * 0.2 + p.dri * 0.1
		3:
			return p.pas * 0.35 + p.dri * 0.25 + p.tkl * 0.2 + p.sho * 0.2
		_:
			return p.sho * 0.45 + p.dri * 0.25 + p.spd * 0.2 + p.pas * 0.1

## Vier Kennzahlen für Teamkarten (0..100).
func team_attrs(t: Dictionary) -> Dictionary:
	var pl: Array = t.players
	var fw: Array = [pl[3], pl[4], pl[5]]
	var df: Array = [pl[1], pl[2]]
	var avg := func(list: Array, keys: Array) -> float:
		var s := 0.0
		for p: Dictionary in list:
			for k: String in keys:
				s += float(p.get(k, 0.5))
		return s / float(list.size() * keys.size())
	return {
		"Angriff": roundi(avg.call(fw, ["sho", "dri"]) * 100.0),
		"Abwehr": roundi(avg.call(df, ["tkl", "pas"]) * 100.0),
		"Tempo": roundi(avg.call(fw + df, ["spd"]) * 100.0),
		"Torwart": roundi(float(pl[0].get("kpr", 0.5)) * 100.0),
	}

func team_scorers(t: Dictionary, n := 3) -> Array:
	var all: Array = (t.players as Array) + (t.bench as Array)
	all.sort_custom(func(a, b):
		var pa: int = int(a.goals) + int(a.assists)
		var pb: int = int(b.goals) + int(b.assists)
		if pa != pb:
			return pa > pb
		return int(a.goals) > int(b.goals))
	return all.slice(0, n)

# ---------------------------------------------------------------- Partie

func make_match_cfg(home_idx: int, away_idx: int, humans: Array, extra := {}) -> Dictionary:
	var diff_level: int = settings.difficulty
	var c := {
		"teams": [team_for_match(home_idx), team_for_match(away_idx)],
		"team_idx": [home_idx, away_idx],
		"humans": humans,  # [true,false]
		"diff": [-1 if humans[0] else diff_level, -1 if humans[1] else diff_level],
		"period_sec": LENGTHS[settings.length_idx],
	}
	c.merge(extra, true)
	match_cfg = c
	return c

# ---------------------------------------------------------------- Aufstellung

## Kopie des Teams mit gespeicherter Aufstellung. players[0..5] folgt SimPlayer.Role,
## bench[0..4] ist die 2. Reihe, bench[5..] die 3. Reihe und Ersatz.
func team_for_match(idx: int) -> Dictionary:
	var t: Dictionary = (teams[idx] as Dictionary).duplicate()
	if career != null:  # Transfers gelten nur im Spielstand.
		t = career.squad(t)
	var own: bool = career != null and idx == int(career.d.team)
	if own:
		t = career.dress_team(t)
	_apply_saved(t, lineups.get(String(t.id), {}))
	if own and career.d.mode != "team":  # Mit nur der eigenen Figur entscheidet der Trainer über deren Reihe.
		t = career.place_figure(t)
	return t

func _apply_saved(t: Dictionary, saved: Dictionary) -> void:
	t["tribune"] = []
	if saved.is_empty():
		return
	var pool: Dictionary = {}
	for p: Dictionary in (t.players as Array) + (t.bench as Array) + (t.get("spare_keepers", []) as Array):
		pool[String(p.name)] = p
	var take := func(names: Array) -> Array:
		var out: Array = []
		for n in names:
			if pool.has(String(n)):
				out.append(pool[String(n)])
				pool.erase(String(n))
		return out
	var pl: Array = take.call(saved.get("players", []))
	var be: Array = take.call(saved.get("bench", []))
	var sp: Array = take.call(saved.get("spare", []))
	var tr: Array = take.call(saved.get("tribune", []))
	if pl.size() != 6:  # Kader hat sich geändert: Standard behalten
		return
	# Neue Spieler aus einem geänderten Kader hinten anstellen.
	for k: String in pool.keys():
		be.append(pool[k])
	t.players = pl
	t.bench = be
	t.spare_keepers = sp
	t.tribune = tr
	t["lined"] = true
	t["pp"] = saved.get("pp", [])
	t["pk"] = saved.get("pk", [])

## slots: 20 Plätze (15 in Reihen, 5 Tribüne) mit "" für freie, pp und pk: Namen der Spezialreihen.
func set_lineup(idx: int, players: Array, bench: Array, spare: Array, tribune: Array = [], slots: Array = [], pp: Array = [], pk: Array = []) -> void:
	var names := func(list: Array) -> Array:
		return list.map(func(p): return String(p.name))
	lineups[String(teams[idx].id)] = {"players": names.call(players), "bench": names.call(bench), "spare": names.call(spare),
		"tribune": names.call(tribune), "slots": slots, "pp": pp, "pk": pk}
	_write_json(LINEUP_FILE, lineups)

func reset_lineup(idx: int) -> void:
	lineups.erase(String(teams[idx].id))
	_write_json(LINEUP_FILE, lineups)

func _load_lineups() -> void:
	var v: Variant = _read_json(LINEUP_FILE)
	if v is Dictionary:
		lineups = v

# ---------------------------------------------------------------- Liga

## Spieltage eines doppelten Rundenturniers, Rutschsystem mit wechselndem Heimrecht.
func _double_round_robin(ids: Array) -> Array:
	var rot: Array = ids.duplicate()
	if rot.size() % 2 == 1:
		rot.append(-1)
	var n := rot.size()
	var rounds: Array = []
	for r in n - 1:
		var games: Array = []
		for i in n / 2:
			var a: int = rot[i]
			var b: int = rot[n - 1 - i]
			if a < 0 or b < 0:
				continue
			games.append([a, b] if (r + i) % 2 == 0 else [b, a])
		rounds.append(games)
		rot.insert(1, rot.pop_back())
	var back: Array = []
	for g: Array in rounds:
		back.append(g.map(func(x): return [x[1], x[0]]))
	rounds.append_array(back)
	return rounds

## Die Karriere gibt Liga und Teilnehmer selbst vor (Auf- und Abstieg).
func new_season(team_idx: int, from_table := false, fixed_ids: Array = [], fixed_league := -1) -> void:
	var league := int(teams[team_idx].league) if fixed_league < 0 else fixed_league
	var ids: Array = league_teams(league) if fixed_ids.is_empty() else fixed_ids
	var rounds := _double_round_robin(ids)
	var total: int = 2 * (ids.size() - 1)
	var table: Array = []
	var scorers := {}
	for i: int in ids:
		var row := {"team": i, "p": 0, "w": 0, "otw": 0, "otl": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0, "p0": 0, "rank0": 99}
		if from_table:
			var src: Dictionary = teams[i].table
			row.merge({"p": int(src.g), "w": int(src.w), "otw": int(src.otw), "otl": int(src.otl), "l": int(src.l),
				"gf": int(src.gf), "ga": int(src.ga), "pts": int(src.pts), "p0": int(src.g), "rank0": int(src.rank)}, true)
			for p: Dictionary in (teams[i].players as Array) + (teams[i].bench as Array):
				if int(p.goals) + int(p.assists) > 0:
					_scorer_entry(scorers, i, p).merge({"g": int(p.goals), "a": int(p.assists), "gp0": int(p.gp)}, true)
		table.append(row)
	if from_table:
		var need := {}
		for row: Dictionary in table:
			need[int(row.team)] = maxi(0, total - int(row.p))
		rounds = _remaining_rounds(rounds, need)
	season = {"version": SEASON_VERSION, "team": team_idx, "league": league, "mode": "real" if from_table else "neu",
		"rounds": rounds, "round": 0, "table": table, "results": [], "scorers": scorers, "total_rounds": total, "seed": randi() % 1000000000,
		"ids": teams.map(func(t): return String(t.id)), "stand": data_stand}
	_skip_byes()
	save_season()

## Restprogramm ab dem echten Stand: Der echte Spielplan fehlt in den Daten, also wird das Ende
## des Rundenturniers so ausgedünnt, dass jedes Team genau seine fehlenden Spiele bekommt.
func _remaining_rounds(rounds: Array, need: Dictionary) -> Array:
	var left: Dictionary = need.duplicate()
	var picked: Array = []
	for r in range(rounds.size() - 1, -1, -1):
		var keep: Array = []
		for g: Array in rounds[r]:
			if int(left[g[0]]) > 0 and int(left[g[1]]) > 0:
				keep.append(g)
				left[g[0]] = int(left[g[0]]) - 1
				left[g[1]] = int(left[g[1]]) - 1
		if not keep.is_empty():
			picked.push_front(keep)
	# Reste (ungerade Bedarfe) als Nachholspiele an den Anfang.
	var open: Array = left.keys().filter(func(k): return int(left[k]) > 0)
	while open.size() >= 2:
		var a: int = open.pop_back()
		var b: int = open.pop_back()
		picked.push_front([[a, b]])
		left[a] = int(left[a]) - 1
		left[b] = int(left[b]) - 1
		open = left.keys().filter(func(k): return int(left[k]) > 0)
	return picked

func season_next_game() -> Array:
	if season.is_empty() or season.round >= season.rounds.size():
		return []
	for g: Array in season.rounds[int(season.round)]:
		if int(g[0]) == int(season.team) or int(g[1]) == int(season.team):
			return [int(g[0]), int(g[1])]
	return []

func season_finished() -> bool:
	return not season.is_empty() and season.round >= season.rounds.size()

func season_rank(team: int) -> int:
	var t := sorted_table()
	for i in t.size():
		if int(t[i].team) == team:
			return i + 1
	return 0

## Anzeige-Nummer des aktuellen Spieltags (beim echten Stand zählt die bisherige Saison mit).
func season_matchday(round_idx := -1) -> int:
	var r: int = int(season.round) if round_idx < 0 else round_idx
	return int(season.get("total_rounds", season.rounds.size())) - season.rounds.size() + r + 1

func season_total_days() -> int:
	return int(season.get("total_rounds", season.rounds.size()))

func record_result(home: int, away: int, gh: int, ga: int, extra: bool) -> void:
	var a := _row(home)
	var b := _row(away)
	a.p += 1
	b.p += 1
	a.gf += gh
	a.ga += ga
	b.gf += ga
	b.ga += gh
	var w: Dictionary = a if gh > ga else b
	var l: Dictionary = b if gh > ga else a
	if extra:
		w.otw += 1
		w.pts += 2
		l.otl += 1
		l.pts += 1
	else:
		w.w += 1
		w.pts += 3
		l.l += 1

func _row(team: int) -> Dictionary:
	for r: Dictionary in season.table:
		if int(r.team) == team:
			return r
	return {}

## user_result: [heim, gast, tore_h, tore_g, extra]. goals: Einträge aus MatchSim.goal_log.
func simulate_round_after_user(user_result: Array, goals: Array = []) -> void:
	_simulate_round(user_result, goals)
	season.round += 1
	_skip_byes()
	save_season()

func _simulate_round(user_result: Array, goals: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(season.get("seed", 1)), int(season.round), 5])
	var round_res: Array = []
	for g: Array in season.rounds[int(season.round)]:
		var h := int(g[0])
		var w := int(g[1])
		if not user_result.is_empty() and h == int(user_result[0]) and w == int(user_result[1]):
			record_result(h, w, user_result[2], user_result[3], user_result[4])
			round_res.append(user_result)
			_book_user_goals(h, w, goals)
			continue
		var sim := sim_game(int(season.get("seed", 1)), int(season.round), h, w)
		var gh: int = sim.gh
		var ga: int = sim.ga
		record_result(h, w, gh, ga, sim.extra)
		round_res.append([h, w, gh, ga, sim.extra])
		_book_sim_goals(rng, h, gh)
		_book_sim_goals(rng, w, ga)
	season.results.append(round_res)

## Ergebnis einer CPU-Partie. Hängt nur vom Samen ab: Die Zwischenstände in der Drittelpause
## und das spätere Ergebnis stimmen dadurch überein. periods: Drittel jedes Tores je Team.
## Letztes Spiel eines Wettbewerbs mit Finale. Ligen entscheidet die Tabelle: Bisher setzt keiner
## season.has_final, ein Pokal oder Playoffs bekämen damit die Finalhalle.
func is_final_game() -> bool:
	return bool(season.get("has_final", false)) and int(season.round) >= (season.rounds as Array).size() - 1

## Stärke eines Vereins, in der Karriere mit den Transfers aus dem Spielstand.
func rating_of(idx: int) -> float:
	var r: float = teams[idx].rating
	return r if career == null else r + float(career.rating_delta(String(teams[idx].id)))

func sim_game(seed_: int, round_idx: int, h: int, w: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_, round_idx, h, w])
	var rh: float = rating_of(h) + 0.03
	var rw: float = rating_of(w)
	var gh := _poisson(rng, 4.2 * rh / rw)
	var ga := _poisson(rng, 4.2 * rw / rh)
	var when := func(n: int) -> Array:
		var out: Array = []
		for i in n:
			out.append(rng.randi_range(1, 3))
		return out
	var periods: Array = [when.call(gh), when.call(ga)]
	var extra := gh == ga
	if extra:
		var side := 0 if rng.randf() < 0.5 else 1
		periods[side].append(4)
		gh += 1 - side
		ga += side
	return {"gh": gh, "ga": ga, "extra": extra, "periods": periods}

## Spieltag rund um eine Partie: echte Paarungen in der Saison, sonst die übrigen Teams der Liga.
## Liefert {"title", "games": [{"home", "away", "time", "day", "hour", "user", "sim"}]}.
func matchday_for(cfg: Dictionary) -> Dictionary:
	if cfg.has("matchday"):
		return cfg.matchday
	var ti: Array = cfg.team_idx
	var pairs: Array = []
	var seed_ := randi()
	var round_idx := 0
	var title := "SPIELTAG"
	if cfg.get("season", false) and not season.is_empty():
		round_idx = int(season.round)
		seed_ = int(season.get("seed", 1))
		pairs = (season.rounds[round_idx] as Array).duplicate()
		title = "SPIELTAG %d" % season_matchday()
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_
		var rest := league_teams(int(teams[ti[0]].league)).filter(func(i): return i != ti[0] and i != ti[1])
		for i in range(rest.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var x: int = rest[i]
			rest[i] = rest[j]
			rest[j] = x
		pairs.append([ti[0], ti[1]])
		for i in range(0, rest.size() - 1, 2):
			pairs.append([rest[i], rest[i + 1]])
		title = "SPIELTAG · %s" % league_name(int(teams[ti[0]].league), true)
	# Die eigene Partie liegt im 18-Uhr-Block: Frühe Spiele sind durch, parallele laufen,
	# das Sonntagsspiel steht noch aus. So zeigt die Tafel alle drei Zustände wie im Stream.
	var n := pairs.size()
	for i in n:
		if int(pairs[i][0]) == int(ti[0]) and int(pairs[i][1]) == int(ti[1]):
			var own: Array = pairs.pop_at(i)
			pairs.insert(clampi(2, 0, maxi(0, n - 2)), own)
			break
	var hours := [16, 17, 18, 18, 18, 18]
	var games: Array = []
	for i in n:
		var sunday := i == n - 1 and n > 1
		var h: int = int(pairs[i][0])
		var a: int = int(pairs[i][1])
		var user := h == int(ti[0]) and a == int(ti[1])
		var hour: int = 16 if sunday else int(hours[mini(i, hours.size() - 1)])
		games.append({"home": h, "away": a, "time": "%d:00" % hour, "day": 1 if sunday else 0, "hour": hour + (24 if sunday else 0),
			"user": user, "sim": {} if user else sim_game(seed_, round_idx, h, a)})
	var md := {"title": title, "games": games}
	cfg["matchday"] = md
	return md

## Stand einer anderen Partie, wenn die eigene gerade das Drittel beendet hat. Eine spätere
## Anstoßzeit liegt zurück, eine frühere voraus. state: "offen", "laeuft" oder "ende".
func matchday_score(game: Dictionary, user_hour: int, period: int) -> Dictionary:
	var s: Dictionary = game.sim
	var at: int = period + user_hour - int(game.hour)
	if at <= 0:
		return {"state": "offen"}
	if at >= 3:
		var over: int = int(period >= 3 or at >= 4)
		if over > 0 or not s.extra:
			return {"state": "ende", "gh": s.gh, "ga": s.ga, "extra": s.extra}
	var count := func(list: Array) -> int:
		return list.filter(func(x): return int(x) <= at).size()
	return {"state": "laeuft", "gh": count.call(s.periods[0]), "ga": count.call(s.periods[1])}

## Spieltage ohne eigenes Spiel laufen automatisch durch.
func _skip_byes() -> void:
	while not season_finished() and season_next_game().is_empty():
		_simulate_round([], [])
		season.round += 1

func _poisson(rng: RandomNumberGenerator, lam: float) -> int:
	var l := exp(-lam)
	var k := 0
	var p := 1.0
	while true:
		k += 1
		p *= rng.randf()
		if p <= l:
			break
	return k - 1

func _scorer_entry(store: Dictionary, team: int, p: Dictionary) -> Dictionary:
	var key := "%d:%s" % [team, p.name]
	if not store.has(key):
		store[key] = {"team": team, "name": p.name, "num": int(p.num), "g": 0, "a": 0, "gp0": 0}
	return store[key]

func _weighted(rng: RandomNumberGenerator, list: Array, weight: Callable) -> Dictionary:
	var sum := 0.0
	for p: Dictionary in list:
		sum += float(weight.call(p))
	var r := rng.randf() * sum
	for p: Dictionary in list:
		r -= float(weight.call(p))
		if r <= 0.0:
			return p
	return list.back()

## Torschützen der CPU-Spiele: Wahrscheinlichkeit folgt Schusswert und echter Trefferquote.
func _book_sim_goals(rng: RandomNumberGenerator, team: int, n: int) -> void:
	var t: Dictionary = teams[team] if career == null else career.squad(teams[team])
	var field: Array = (t.players as Array).slice(1) + (t.bench as Array)
	for i in n:
		var s := _weighted(rng, field, func(p): return (float(p.goals) + 1.0) * float(p.sho))
		_scorer_entry(season.scorers, team, s).g += 1
		if rng.randf() < 0.72:
			var others := field.filter(func(p): return p != s)
			var a := _weighted(rng, others, func(p): return (float(p.assists) + 1.0) * float(p.pas))
			_scorer_entry(season.scorers, team, a).a += 1

func _book_user_goals(home: int, away: int, goals: Array) -> void:
	for e: Dictionary in goals:
		if e.get("own", false) or e.get("name", "") == "Eigentor":
			continue
		var team: int = home if int(e.team) == 0 else away
		var t: Dictionary = team_for_match(team)
		var all: Array = (t.players as Array) + (t.bench as Array)
		for p: Dictionary in all:
			if p.name == e.name:
				_scorer_entry(season.scorers, team, p).g += 1
			elif p.name == e.get("assist", ""):
				_scorer_entry(season.scorers, team, p).a += 1

func top_scorers(n := 20) -> Array:
	var list: Array = season.get("scorers", {}).values()
	list.sort_custom(func(a, b):
		var pa: int = int(a.g) + int(a.a)
		var pb: int = int(b.g) + int(b.a)
		if pa != pb:
			return pa > pb
		if int(a.g) != int(b.g):
			return int(a.g) > int(b.g)
		return String(a.name) < String(b.name))
	return list.slice(0, n)

func scorer_games(e: Dictionary) -> int:
	var r := _row(int(e.team))
	return int(e.get("gp0", 0)) + int(r.get("p", 0)) - int(r.get("p0", 0))

## Eigene Partien, gespielt und offen, in Spieltagsreihenfolge.
func own_fixtures() -> Array:
	var out: Array = []
	var me := int(season.team)
	for r in season.rounds.size():
		for g: Array in season.rounds[r]:
			if int(g[0]) != me and int(g[1]) != me:
				continue
			var e := {"round": r, "home": int(g[0]), "away": int(g[1]), "played": false}
			if r < season.results.size():
				for res: Array in season.results[r]:
					if int(res[0]) == int(g[0]) and int(res[1]) == int(g[1]):
						e.merge({"played": true, "gh": int(res[2]), "ga": int(res[3]), "extra": bool(res[4])}, true)
			out.append(e)
	return out

## Letzte Ergebnisse aus eigener Sicht: "S", "SnV", "NnV", "N" (älteste zuerst).
func own_form(n := 5) -> Array:
	var me := int(season.team)
	var form: Array = []
	for e: Dictionary in own_fixtures():
		if e.played:
			var mine: int = e.gh if e.home == me else e.ga
			var other: int = e.ga if e.home == me else e.gh
			var won := mine > other
			form.append(("S" if won else "N") + ("nV" if e.extra else ""))
	return form.slice(maxi(0, form.size() - n))

func sorted_table() -> Array:
	var t: Array = season.table.duplicate()
	t.sort_custom(func(a, b):
		if a.pts != b.pts:
			return a.pts > b.pts
		var da: int = a.gf - a.ga
		var db: int = b.gf - b.ga
		if da != db:
			return da > db
		if a.gf != b.gf:
			return a.gf > b.gf
		return int(a.get("rank0", 99)) < int(b.get("rank0", 99)))
	return t

func save_season() -> void:
	if season.is_empty():
		return
	if career != null:  # Saison gehört gerade zur Karriere
		career.save()
		return
	_write_json(SAVE_FILE, season)

func _load_season() -> void:
	for suffix: String in ["", ".bak"]:
		var v: Variant = _read_json(SAVE_FILE + suffix)
		if v == null:
			continue
		if v is Dictionary:
			var s := _migrate_season(v)
			if not s.is_empty():
				season = s
				if suffix != "":
					season_note = "Spielstand aus der Sicherung wiederhergestellt."
					save_season()
				return
		season_note = "Der Spielstand war beschädigt und wurde verworfen."

## Prüft einen geladenen Stand und hebt ältere Versionen an. Leer heißt: unbrauchbar.
func _migrate_season(v: Dictionary) -> Dictionary:
	var version := int(v.get("version", 1))
	if version < 2 or version > SEASON_VERSION:
		return {}
	for k: String in ["team", "rounds", "round", "table", "results"]:
		if not v.has(k):
			return {}
	if version == 2:
		v.merge({"version": SEASON_VERSION, "mode": "neu", "scorers": {}, "league": int(teams[int(v.team)].league)}, true)
		v.ids = teams.map(func(t): return String(t.id))
		v.total_rounds = (v.rounds as Array).size()
	v = _remap_ids(v)
	if v.is_empty():
		return {}
	var n := teams.size()
	if int(v.team) < 0 or int(v.team) >= n or (v.table as Array).is_empty():
		return {}
	if int(v.round) < 0 or int(v.round) > (v.rounds as Array).size() or (v.results as Array).size() != int(v.round):
		return {}
	for r: Dictionary in v.table:
		if int(r.get("team", -1)) < 0 or int(r.get("team", -1)) >= n:
			return {}
	return v

## Wird teams.json neu gebaut, verschieben sich Indizes: über die Team-IDs zurückrechnen.
func _remap_ids(v: Dictionary) -> Dictionary:
	var old: Array = v.get("ids", [])
	var now: Array = teams.map(func(t): return String(t.id))
	if old == now or old.is_empty():
		return v
	var to := {}
	for i in old.size():
		var j := now.find(String(old[i]))
		if j >= 0:
			to[i] = j
	var m := func(x) -> int: return int(to.get(int(x), -1))
	if int(m.call(v.team)) < 0:
		return {}
	v.team = m.call(v.team)
	for r: Dictionary in v.table:
		r.team = m.call(r.team)
	for rd: Array in v.rounds:
		for g: Array in rd:
			g[0] = m.call(g[0])
			g[1] = m.call(g[1])
	for rd: Array in v.results:
		for g: Array in rd:
			g[0] = m.call(g[0])
			g[1] = m.call(g[1])
	for e: Dictionary in v.get("scorers", {}).values():
		e.team = m.call(e.team)
	v.ids = now
	return v

func delete_season() -> void:
	season = {}
	delete_file(SAVE_FILE)

func delete_file(file: String) -> void:
	if not is_inside_tree():
		return
	for suffix: String in ["", ".bak"]:
		var p := data_dir + file + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

# ---------------------------------------------------------------- Karriere

## Solange die Karriere läuft, ist ihre Saison die Saison des Spiels. Tabelle, Spieltage und
## Drittelpausen-Tafel funktionieren dadurch unverändert.
func enter_career(c: RefCounted) -> void:
	if career == null:
		_season_stash = season
	career = c
	season = c.d.season

func leave_career() -> void:
	if career == null:
		return
	career.save()
	career = null
	season = _season_stash
	_season_stash = {}

# ---------------------------------------------------------------- Dateien

## Schreibt erst in eine Hilfsdatei und tauscht dann: Ein Absturz zerstört nie den letzten Stand.
## Außerhalb des Baums (Testskripte) wird nichts geschrieben, damit Tests keinen Spielstand ändern.
func _write_json(file: String, data: Variant) -> bool:
	if not is_inside_tree():
		return false
	var path := data_dir + file
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Speichern nicht möglich: %s" % path)
		return false
	f.store_string(JSON.stringify(data))
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return false
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(abs_path, abs_path + ".bak")
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), abs_path) == OK

func _read_json(file: String) -> Variant:
	var path := data_dir + file
	if not FileAccess.file_exists(path):
		return null
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return "kaputt"
	return parser.data

# ---------------------------------------------------------------- Einstellungen

func save_settings() -> void:
	_write_json(SETTINGS_FILE, settings)
	apply_audio()
	settings_changed.emit()

## Lieblingsteam als Index in teams, -1 wenn keines gewählt ist. Gespeichert wird der Name, weil
## sich die Reihenfolge mit neuen Daten ändern kann.
func favorite_index() -> int:
	var n := String(settings.get("favorite_team", ""))
	if n == "":
		return -1
	for i in teams.size():
		if String(teams[i].name) == n:
			return i
	return -1

func set_favorite(i: int) -> void:
	set_setting("favorite_team", String(teams[i].name))

## Gegner fürs erste Spiel: Ein anderes Team derselben Liga.
func rival_of(i: int) -> int:
	return league_teams(int(teams[i].league)).filter(func(x): return x != i)[0]

func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	save_settings()

func _load_settings() -> void:
	var v: Variant = _read_json(SETTINGS_FILE)
	if v is Dictionary:
		settings.merge(v, true)
	var d := default_settings()
	settings.difficulty = clampi(int(settings.difficulty), 0, LEVELS.size() - 1)
	settings.length_idx = clampi(int(settings.length_idx), 0, LENGTHS.size() - 1)
	settings.quality = clampi(int(settings.quality), -1, 2)  # -1 Mobilstufe, siehe platform.gd
	_free_new_bindings()
	for k: String in ["music", "sound", "sfx", "crowd", "assist_shot", "assist_pass"]:
		settings[k] = clampf(float(settings[k]), 0.0, 1.0)
	if not settings.camera in CAMERAS:
		settings.camera = d.camera
	if not settings.resolution in RESOLUTIONS:
		settings.resolution = d.resolution
	if not settings.bindings is Dictionary or not settings.bindings.has("key") or not settings.bindings.has("pad"):
		settings.bindings = d.bindings

func _bus(bus: String, value: float, base_db: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(value, 0.001)) + base_db)
		AudioServer.set_bus_mute(i, value <= 0.001)

func apply_audio() -> void:
	# Der neue Ton baut eigene Busse und liest dieselben Regler. Doppelt darf nichts wirken.
	var sfx := get_node_or_null("/root/Sfx")
	if AudioServer.get_bus_index("Gesamt") >= 0:
		if sfx != null and sfx.has_method("_uebernimm_regler"):
			sfx._uebernimm_regler()
		return
	_bus("Master", float(settings.sound), 0.0)
	_bus("Music", float(settings.music), -6.0)
	_bus("Game", float(settings.sfx), 0.0)
	_bus("Crowd", float(settings.crowd), -2.0)

## Vollbild, Fenstergröße, Kantenglättung und Renderauflösung. Licht, Publikum und
## Effekte der Stufen liegen in der Halle (arena_stage.gd).
func apply_video() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	var q := int(settings.quality)
	vp.msaa_3d = Viewport.MSAA_DISABLED if q <= 0 else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q > 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	var parts: PackedStringArray = String(settings.resolution).split("x")
	var want := Vector2i(int(parts[0]), int(parts[1]))
	if dev_mode:
		return
	var win := get_window()
	if settings.fullscreen:
		win.mode = Window.MODE_FULLSCREEN
		var screen := DisplayServer.screen_get_size(win.current_screen)
		vp.scaling_3d_scale = clampf(float(want.y) / float(maxi(screen.y, 1)), 0.5, 1.0)
	else:
		vp.scaling_3d_scale = 1.0
		win.mode = Window.MODE_WINDOWED
		win.size = want
		win.move_to_center()

# ---------------------------------------------------------------- Tastenbelegung

func key_for(action: String) -> int:
	return int(settings.bindings.key.get(action, DEFAULT_KEYS.get(action, 0)))

func pad_for(action: String) -> int:
	return int(settings.bindings.pad.get(action, DEFAULT_PADS.get(action, -1)))

## Für human_controller.gd: Taste der Aktion gedrückt?
func key_down(action: String) -> bool:
	var k := key_for(action)
	return k != 0 and Input.is_physical_key_pressed(k as Key)

## Für human_controller.gd: Gamepad-Eingabe der Aktion gedrückt?
func pad_down(pad: int, action: String) -> bool:
	var b := pad_for(action)
	if b < 0:
		return false
	if b >= PAD_AXIS:
		return Input.get_joy_axis(pad, (b - PAD_AXIS) as JoyAxis) > AXIS_THRESHOLD
	return Input.is_joy_button_pressed(pad, b as JoyButton)

## Alte Einstellungen: Hat jemand die Standardtaste einer neuen Aktion schon vergeben, bleibt sie dort,
## die neue Aktion ist dann frei und lässt sich unter „Tasten“ belegen.
func _free_new_bindings() -> void:
	var keys: Dictionary = settings.bindings.key
	var pads: Dictionary = settings.bindings.pad
	for n: String in NEW_BINDINGS:
		if not keys.has(n) and BIND_ACTIONS.any(func(a): return a.id != n and not NEW_BINDINGS.has(a.id) and key_for(a.id) == DEFAULT_KEYS[n]):
			keys[n] = 0
		if not pads.has(n) and BIND_ACTIONS.any(func(a): return a.pad and a.id != n and not NEW_BINDINGS.has(a.id) and pad_for(a.id) == DEFAULT_PADS[n]):
			pads[n] = -1

## Belegt eine Taste. Liegt sie schon auf einer anderen Aktion, tauschen beide; gibt diese Aktion zurück.
func bind_key(action: String, code: int) -> String:
	var other := ""
	var old := key_for(action)
	for a: Dictionary in BIND_ACTIONS:
		if a.id != action and key_for(a.id) == code:
			other = a.id
			settings.bindings.key[other] = old
	settings.bindings.key[action] = code
	save_settings()
	return other

func bind_pad(action: String, code: int) -> String:
	var other := ""
	var old := pad_for(action)
	for a: Dictionary in BIND_ACTIONS:
		if a.pad and a.id != action and pad_for(a.id) == code:
			other = a.id
			settings.bindings.pad[other] = old
	settings.bindings.pad[action] = code
	save_settings()
	return other

func reset_bindings() -> void:
	settings.bindings = default_settings().bindings
	save_settings()

func action_name(action: String) -> String:
	for a: Dictionary in BIND_ACTIONS:
		if a.id == action:
			return a.name
	return action

func key_label(code: int) -> String:
	match code:
		0: return "frei"
		KEY_SHIFT: return "Umschalt"
		KEY_CTRL: return "Strg"
		KEY_ALT: return "Alt"
		KEY_SPACE: return "Leertaste"
		KEY_ENTER: return "Enter"
		KEY_TAB: return "Tab"
		KEY_BACKSPACE: return "Rücktaste"
		KEY_LEFT: return "Links"
		KEY_RIGHT: return "Rechts"
		KEY_UP: return "Hoch"
		KEY_DOWN: return "Runter"
		0: return "–"
	var shown := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
	return OS.get_keycode_string(shown if shown != KEY_NONE else code as Key)

func pad_label(code: int) -> String:
	if code < 0:
		return "–"
	if code >= PAD_AXIS:
		return {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}.get(code - PAD_AXIS, "Achse")
	return {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
		JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_DPAD_UP: "Kreuz hoch", JOY_BUTTON_DPAD_DOWN: "Kreuz runter",
		JOY_BUTTON_DPAD_LEFT: "Kreuz links", JOY_BUTTON_DPAD_RIGHT: "Kreuz rechts"}.get(code, "Taste %d" % code)

## Kurzform für Einblendungen, passend zum zuletzt benutzten Gerät.
func input_label(action: String) -> String:
	return pad_label(pad_for(action)) if pad_active else key_label(key_for(action))

# ---------------------------------------------------------------- Menü-Eingabe

func _menu_actions() -> void:
	var add := func(n: String, key: Key, button: JoyButton) -> void:
		if InputMap.has_action(n):
			return
		InputMap.add_action(n, 0.5)
		var k := InputEventKey.new()
		k.physical_keycode = key
		InputMap.action_add_event(n, k)
		var j := InputEventJoypadButton.new()
		j.button_index = button
		InputMap.action_add_event(n, j)
	# Godot belegt Bestätigen und Zurück nicht fürs Gamepad, den Stick je nach Version auch nicht.
	var pad_button := func(action: String, button: JoyButton) -> void:
		var j := InputEventJoypadButton.new()
		j.button_index = button
		if not InputMap.action_has_event(action, j):
			InputMap.action_add_event(action, j)
	pad_button.call("ui_accept", JOY_BUTTON_A)
	pad_button.call("ui_cancel", JOY_BUTTON_B)
	for pair: Array in [["ui_left", JOY_AXIS_LEFT_X, -1.0], ["ui_right", JOY_AXIS_LEFT_X, 1.0], ["ui_up", JOY_AXIS_LEFT_Y, -1.0], ["ui_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var m := InputEventJoypadMotion.new()
		m.axis = pair[1]
		m.axis_value = pair[2]
		if not InputMap.action_has_event(pair[0], m):
			InputMap.action_add_event(pair[0], m)
	add.call("menu_prev", KEY_Q, JOY_BUTTON_LEFT_SHOULDER)
	add.call("menu_next", KEY_E, JOY_BUTTON_RIGHT_SHOULDER)
	add.call("menu_alt", KEY_R, JOY_BUTTON_X)
	add.call("menu_info", KEY_F, JOY_BUTTON_Y)
	add.call("menu_start", KEY_C, JOY_BUTTON_START)

## Merkt sich das zuletzt benutzte Gerät für die Tastensymbole.
func _input(e: InputEvent) -> void:
	var pad: bool = pad_active
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		pad = true
	elif e is InputEventKey or e is InputEventMouseButton:
		pad = false
	if pad != pad_active:
		pad_active = pad
		device_changed.emit(pad)

## Gamepad-Eingaben wiederholen sich nicht von selbst: beim Halten nachliefern.
func _process(dt: float) -> void:
	if not pad_active:
		return
	var held := ""
	for a: String in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		if Input.is_action_pressed(a):
			held = a
	if held != _echo_action:
		_echo_action = held
		_echo_t = 0.38
		return
	if held == "":
		return
	_echo_t -= dt
	if _echo_t <= 0.0:
		_echo_t = 0.11
		var e := InputEventAction.new()
		e.action = held
		e.pressed = true
		get_viewport().push_input(e)
