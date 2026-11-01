extends Node
## Teams, Einstellungen, Saisonstand. Autoload "Game".

const SAVE_PATH := "user://saison.json"
const SETTINGS_PATH := "user://einstellungen.json"
const LEVELS := ["Amateur", "Profi", "Weltklasse", "Legende"]
const LENGTHS := [120.0, 180.0, 300.0, 480.0, 1200.0]

const TEAMS_PATH := "res://assets/data/teams.json"

var teams: Array = []
var leagues: Dictionary = {}
var data_stand := ""
var settings := {"difficulty": 1, "length_idx": 1, "music": 0.7, "sound": 1.0}
var season: Dictionary = {}
var match_cfg: Dictionary = {}

func _ready() -> void:
	_build_teams()
	_load_settings()
	_load_season()
	_apply_audio()

## Echte Teams aus tools/data/build_teams.py (Stand siehe data_stand).
func _build_teams() -> void:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEAMS_PATH))
	teams = v.teams
	leagues = v.leagues
	data_stand = v.stand

func league_teams(league_id: int) -> Array:
	var out: Array = []
	for i in teams.size():
		if int(teams[i].league) == league_id:
			out.append(i)
	return out

func team_rating(t: Dictionary) -> int:
	return roundi(t.rating * 100.0)

func make_match_cfg(home_idx: int, away_idx: int, humans: Array, extra := {}) -> Dictionary:
	var diff_level: int = settings.difficulty
	var c := {
		"teams": [teams[home_idx], teams[away_idx]],
		"team_idx": [home_idx, away_idx],
		"humans": humans,  # [true,false]
		"diff": [-1 if humans[0] else diff_level, -1 if humans[1] else diff_level],
		"period_sec": LENGTHS[settings.length_idx],
	}
	c.merge(extra, true)
	return c

# ---------------------------------------------------------------- Liga

func new_season(team_idx: int) -> void:
	var ids := league_teams(int(teams[team_idx].league))
	var n := ids.size()
	var rounds: Array = []
	# Rundenturnier mit Hin- und Rückspiel, Rutschsystem.
	var rot: Array = ids.duplicate()
	for r in n - 1:
		var games: Array = []
		for i in n / 2:
			var a: int = rot[i]
			var b: int = rot[n - 1 - i]
			games.append([a, b] if r % 2 == 0 else [b, a])
		rounds.append(games)
		rot.insert(1, rot.pop_back())
	var back: Array = []
	for g: Array in rounds:
		back.append(g.map(func(x): return [x[1], x[0]]))
	rounds.append_array(back)
	var table: Array = []
	for i: int in ids:
		table.append({"team": i, "p": 0, "w": 0, "otw": 0, "otl": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0})
	season = {"version": 2, "team": team_idx, "rounds": rounds, "round": 0, "table": table, "results": [], "top": {}}
	save_season()

func season_next_game() -> Array:
	if season.is_empty() or season.round >= season.rounds.size():
		return []
	for g: Array in season.rounds[int(season.round)]:
		if int(g[0]) == int(season.team) or int(g[1]) == int(season.team):
			return [int(g[0]), int(g[1])]
	return []

func season_finished() -> bool:
	return not season.is_empty() and season.round >= season.rounds.size()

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

func simulate_round_after_user(user_result: Array) -> void:
	# user_result: [home, away, gh, ga, extra]
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var round_res: Array = []
	for g: Array in season.rounds[int(season.round)]:
		var h := int(g[0])
		var w := int(g[1])
		if h == int(user_result[0]) and w == int(user_result[1]):
			record_result(h, w, user_result[2], user_result[3], user_result[4])
			round_res.append(user_result)
			continue
		var rh: float = teams[h].rating + 0.03
		var rw: float = teams[w].rating
		var gh := _poisson(rng, 4.2 * rh / rw)
		var ga := _poisson(rng, 4.2 * rw / rh)
		var extra := false
		if gh == ga:
			extra = true
			if rng.randf() < 0.5:
				gh += 1
			else:
				ga += 1
		record_result(h, w, gh, ga, extra)
		round_res.append([h, w, gh, ga, extra])
	season.results.append(round_res)
	season.round += 1
	save_season()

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

func sorted_table() -> Array:
	var t: Array = season.table.duplicate()
	t.sort_custom(func(a, b):
		if a.pts != b.pts:
			return a.pts > b.pts
		var da: int = a.gf - a.ga
		var db: int = b.gf - b.ga
		if da != db:
			return da > db
		return a.gf > b.gf)
	return t

func save_season() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(season))

func _load_season() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if v is Dictionary and int(v.get("version", 1)) == 2:
		season = v

func delete_season() -> void:
	season = {}
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))
	_apply_audio()

func _load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if v is Dictionary:
			settings.merge(v, true)
			settings.difficulty = int(settings.difficulty)
			settings.length_idx = int(settings.length_idx)

func _apply_audio() -> void:
	var mi := AudioServer.get_bus_index("Music")
	if mi >= 0:
		AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(float(settings.music), 0.001)) - 6.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(settings.sound), 0.001)))
