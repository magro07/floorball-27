class_name UiSelftest
extends Node
## Entwicklerhilfe: Standbilder einzelner Bildschirme (--uishot=name,name --shotdir=pfad) und
## ein Rundgang mit echten Eingaben (--uitest). Läuft nur mit eigenem Profil (--profil=pfad),
## damit kein echter Spielstand berührt wird.

var host: Node
var dir := "user://"
var names: PackedStringArray = []
var failed := 0
var hud_run := false
var ui_run := false
var passed := 0
const LINE_SEAT := 15  ## Erster Tribünenplatz

func _ready() -> void:
	host = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotdir="):
			dir = a.substr(10).trim_suffix("/") + "/"
		elif a.begins_with("--uishot="):
			names = a.substr(9).split(",")
		elif a == "--uitest":
			ui_run = true
		elif a.begins_with("--hudshot="):
			dir = a.substr(10).trim_suffix("/") + "/"
			hud_run = true
	if Game.data_dir == "user://":
		push_error("Selbsttest braucht --profil=<pfad>")
		get_tree().quit(1)
		return
	if hud_run:
		await _hud()
		get_tree().quit(1 if failed > 0 else 0)
		return
	host._load_stage(true)
	host.open(ScreenHome.new)
	await _wait(1.2)
	if ui_run:
		await _tour()
		print("UI-Test: %d bestanden, %d Fehler" % [passed, failed])
		get_tree().quit(1 if failed > 0 else 0)
		return
	if not names.is_empty():
		for n in names:
			await _shot(n)
	get_tree().quit(1 if failed > 0 else 0)

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [dir, n])
	print("Standbild: ", n)

func _season(real := true) -> void:
	if Game.season.is_empty():
		Game.new_season(2, real)

func _career_shot(n: String) -> void:
	host.stack.clear()
	host.stack.append(ScreenHome.new)
	match n:
		"editor":
			host.open(func() -> Screen: return ScreenEditor.new(true))
		"editor2":
			_career_ready()
			host.open(func() -> Screen: return ScreenEditor.new(false))
			await _wait(0.4)
			host.screen.tabs.step(1)
		"careernew":
			Career.load_world()
			var f := {"name": "Jonas Falk", "first": "Jonas", "last": "Falk", "num": 17, "pos": "C", "hand": "L", "woman": false, "look": {}}
			host.open(func() -> Screen: return ScreenCareerNew.new(f))
		"career0", "career1", "career2", "career3", "career4", "career5", "career6":
			_career_ready()
			var tab := int(n.substr(6))
			host.open(func() -> Screen: return ScreenCareer.new(tab))
		"interview":
			await _career_card("interview")
			host.open(ScreenInterview.new)
		"careeroffer", "careersummary", "careerretire":
			await _career_card(n.substr(6))
			host.open(ScreenCareerCard.new)
		"training":
			_career_ready()
			host.open(ScreenTraining.new)
		"lineup2":
			_career_ready()
			host.open(func() -> Screen: return ScreenLineup.new(int(Game.career.d.team)))
			await _wait(0.3)
			host.screen.tabs.step(1)
	await _wait(1.0)
	await _save(n)
	if Game.career != null and n in ["interview", "careeroffer", "careersummary", "careerretire"]:
		Game.career.d.todo.pop_front()

## Laufende Karriere in eigenem Profil, mit festen Werten für gleiche Standbilder.
func _career_ready(rounds := 6) -> Career:
	if Game.career != null:
		return Game.career
	Career.load_world()
	var look := {"skin": PlayerKit.SKINS[3], "hair": PlayerKit.HAIRS[1], "style": "quiff", "beard": 0.35, "shoe": "#17a35c", "stick": "#ff2a8a", "shaft": "#14151a", "sock": "#e8e9ee",
		"height": 1.04, "build": 0.3, "jubel": "celebrate2", "morph": {"jaw": 0.6, "chin": 0.5}}
	var c := Career.create({"first": "Jonas", "last": "Falk", "num": 17, "pos": "C", "hand": "L", "woman": false, "look": look, "team": Game.league_teams(2449)[0], "mode": "figur", "seed": 5})
	Game.enter_career(c)
	c.begin()
	Game.enter_career(c)
	var plays := 0
	while plays < rounds:
		var s := c.next_step()
		match String(s.kind):
			"interview":
				c.answer(0)
			"training":
				c.train(Career.world.training[0].id)
			"match":
				c.sim_match()
				plays += 1
			_:
				return c
	return c

func _career_card(kind: String) -> void:
	var c := _career_ready()
	if kind == "offer":
		c.d.todo.push_front(c._offer(Game.league_teams(2447)[1]))
	elif kind == "summary":
		c.d.todo.push_front({"kind": "summary", "row": {"year": 2026, "team": c.team().name, "league": Game.league_name(c.league_id()), "rank": 2, "gp": 18, "g": 14, "a": 9, "rate": 7.2, "awards": ["Nachwuchs des Jahres"], "events": ["aufstieg"]}})
	elif kind == "retire":
		c.d.todo.push_front({"kind": "retire_ask"})
	elif kind == "interview":
		if String(c.next_step().kind) != "interview":
			var f := c._facts(c._any_rival(), [])
			f.ergebnis = "sieg"
			f.diff = 2
			f.stand = "5:3"
			f.tore = 1
			var q := CareerTalk.pick("nach_spiel", f, c.d, c.rng)
			c.d.todo.push_front(q)

func _shot(n: String) -> void:
	host.stack.clear()
	host.stack.append(ScreenHome.new)
	if n.begins_with("career") or n == "interview" or n == "editor" or n == "editor2" or n == "training" or n == "lineup2":
		await _career_shot(n)
		return
	match n:
		"home":
			host.home()
		"teams":
			host.open(func() -> Screen: return ScreenTeams.new("match"))
		"teams2":
			host.select.home = 2
			host.select.away = 5
			host.open(func() -> Screen: return ScreenTeams.new("match", 1))
		"matchup":
			host.select.home = 2
			host.select.away = 5
			host.open(ScreenMatchup.new)
		"lineup":
			host.open(func() -> Screen: return ScreenLineup.new(2))
		"seasonstart":
			host.open(func() -> Screen: return ScreenSeasonStart.new(2))
		"season0", "season1", "season2", "season3", "season4":
			_season()
			if (Game.season.results as Array).size() < 4:
				for i in 4:
					var g := Game.season_next_game()
					Game.simulate_round_after_user([g[0], g[1], 5, 3, i == 2])
			var tab := int(n.substr(6))
			host.open(func() -> Screen: return ScreenSeason.new(tab))
		"seasonend":
			_season()
			while not Game.season_finished():
				var g := Game.season_next_game()
				Game.simulate_round_after_user([g[0], g[1], 4, 2, false])
			host.open(func() -> Screen: return ScreenSeason.new(0))
		"settings0", "settings1", "settings2", "settings3", "settings4":
			var tab := int(n.substr(8))
			host.open(func() -> Screen: return ScreenSettings.new(false, tab))
		"controls":
			host.open(ScreenControls.new)
		_:
			push_error("Unbekannt: " + n)
			failed += 1
			return
	await _wait(0.9)
	await _save(n)

## Wartet auf laufendes Spiel: kein Tor, keine Wiederholung.
func _playing(m: Match) -> void:
	for i in 400:
		if m.sim.phase == MatchSim.Phase.PLAY and not MatchHud.replay_running(m):
			return
		await get_tree().process_frame

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

## HUD im echten Spiel: Name, Schussleiste, Überzahl, Tor, Pause, Pausenbild, Endbild.
func _hud() -> void:
	host.select.home = 2
	host.select.away = 5
	host.start_match(Game.make_match_cfg(2, 5, [true, false], {"period_sec": 180.0, "seed": 11}))
	await _wait(9.0)
	var m: Match = host.match_node
	var sim: MatchSim = m.sim
	var hud: MatchHud = m.hud
	var hc: HumanController = m.humans[0]
	await _wait(3.0)
	await _playing(m)
	await _save("hud_play")
	await _playing(m)
	sim.take_ball(hc.sel)
	_key(KEY_K, true)
	await _wait(0.35)
	await _save("hud_power")
	_key(KEY_K, false)
	await _wait(1.0)
	var foul: SimPlayer = sim.roster[1][4]
	foul.penalty_left = 96.0
	foul.active = false
	sim.event.emit("foul", {"player": foul, "victim": sim.roster[0][3], "two_min": true})
	await _wait(0.8)
	await _save("hud_penalty")
	await _wait(3.0)
	var sc: SimPlayer = sim.roster[0][3]
	var ass: SimPlayer = sim.roster[0][4]
	sim.score[0] += 1
	sc.goals += 1
	ass.assists += 1
	sim.goal_log.append({"team": 0, "name": sc.name_, "num": sc.number, "clock": sim.clock, "period": sim.period, "assist": ass.name_, "own": false})
	sim.event.emit("goal", {"team": 0, "scorer": sc, "assist": ass, "own": false})
	await _wait(0.9)
	await _save("hud_goal")
	await _wait(1.0)
	hud.open_pause()
	await _wait(0.8)
	await _save("hud_pause")
	hud.pause.open(func() -> Screen: return ScreenLineup.new(2, 0))
	await _wait(0.7)
	await _save("hud_pause_lineup")
	hud.pause.back()
	await _wait(0.2)
	hud.close_pause()
	await _wait(0.5)
	hud.show_stats("ENDE 1. DRITTEL", "")
	await _wait(0.8)
	await _save("hud_break")
	hud.stats_continue()
	await _wait(0.6)
	sim.set_phase(MatchSim.Phase.FULL_TIME)
	hud.show_stats("SIEG: BERLIN ROCKETS", "")
	await _wait(0.8)
	await _save("hud_end")

# ---------------------------------------------------------------- Rundgang mit echten Eingaben

func _ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("OK     ", what)
	else:
		failed += 1
		print("FEHLER ", what)

func _tap(code: Key) -> void:
	_key(code, true)
	await _wait(0.1)
	_key(code, false)
	await _wait(0.16)

func _pad(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(0.1)
	var r := InputEventJoypadButton.new()
	r.button_index = button
	r.pressed = false
	Input.parse_input_event(r)
	await _wait(0.16)

func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()

func _title() -> String:
	var f := _focus()
	return String(f.get("title")) if f != null and f.get("title") != null else ""

func _tour() -> void:
	await _tour_menus()
	await _tour_season_data()
	await _tour_keys()
	await _tour_mouse()
	await _tour_settings_effect()
	await _tour_match()
	await _tour_break()
	await _tour_two_players()
	await _tour_season_match()
	await _no_stray_match()
	await _tour_tutorial()
	await _no_stray_match()
	await _tour_career()
	await _tour_real_player()
	await _tour_lineup_extra()
	await _tour_offer()

## Verhandlung mit echten Eingaben und Transferbereich.
func _tour_offer() -> void:
	Career.delete_saved()
	var c := _career_ready()
	host.replace_all(func() -> Screen: return ScreenCareer.new(4))
	await _wait(0.5)
	_ok(_title().begins_with("WECHSELWUNSCH"), "Transfers: Fokus auf Wechselwunsch")
	await _tap(KEY_ENTER)
	await _wait(0.3)
	_ok(c.d.wish, "Wechselwunsch gesetzt")
	await _tap(KEY_RIGHT)
	_ok(_focus() is RowTile, "Transferliste mit Pfeilen erreichbar")
	var club: int = Game.league_teams(2447)[1]
	c.d.todo.push_front(c._offer(club))
	var pay: int = c.d.todo[0].salary
	host.open(ScreenCareerCard.new)
	await _wait(0.5)
	_ok(_title() == "UNTERSCHREIBEN", "Fokus auf Unterschreiben")
	await _tap(KEY_UP)
	_ok(_title() == "FORDERUNG STELLEN", "Hoch führt zur Forderung")
	await _tap(KEY_UP)
	await _tap(KEY_UP)
	await _tap(KEY_UP)
	await _tap(KEY_UP)
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	await _wait(0.5)
	_ok(int(c.d.todo[0].talks) == 1 and String(c.d.todo[0].note) != "", "Verein antwortet auf die Forderung")
	_ok(int(c.d.todo[0].salary) >= pay, "Gehalt verhandelt")
	await _tap(KEY_ENTER)
	await _wait(0.5)
	_ok(c.d.next_team == club and host.screen is ScreenCareer, "Unterschrift wirkt zum Sommer")
	Game.leave_career()
	Career.delete_saved()
	host.replace_all(ScreenHome.new)
	await _wait(0.3)

## Karriere mit echten Eingaben: Figur, Verein, Zentrale, Spiel, Speichern, Rückkehr.
func _tour_career() -> void:
	Career.delete_saved()
	ScreenEditor.draft = {}
	host.replace_all(ScreenHome.new)
	await _wait(0.4)
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	_ok(_title() == "KARRIERE", "Kachel Karriere im Hauptmenü")
	await _tap(KEY_ENTER)
	await _wait(0.5)
	_ok(host.screen is ScreenEditor, "Neue Karriere öffnet den Editor")
	var ed: ScreenEditor = host.screen
	await _tap(KEY_E)
	await _wait(0.3)
	_ok(ed.tabs.index == 1, "E wechselt zu Gesicht")
	var skin: String = ed.f.look.skin
	await _tap(KEY_RIGHT)
	_ok(ed.f.look.skin != skin, "Hautton ändert sich mit der Pfeiltaste")
	var yaw := ed.preview.yaw
	await _tap(KEY_R)
	_ok(ed.preview.yaw != yaw, "R dreht die Vorschau")
	_ok(ed.preview.figure != null, "Vorschau zeigt das Modell")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _wait(0.3)
	_ok(ed.tabs.index == 3, "Gamepad erreicht Ausrüstung")
	var stick: String = ed.f.look.stick
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_ok(ed.f.look.stick != stick, "Schaufelfarbe ändert sich")
	await _tap(KEY_C)
	await _wait(0.5)
	_ok(host.screen is ScreenCareerNew, "Weiter führt zur Vereinswahl")
	await _tap(KEY_ESCAPE)
	await _wait(0.4)
	_ok(host.screen is ScreenEditor and host.screen.f.look.stick != stick, "Zurück behält die Figur")
	await _tap(KEY_C)
	await _wait(0.5)
	await _tap(KEY_ENTER)
	await _wait(0.6)
	_ok(host.screen is ScreenCareer and Game.career != null, "Verein gewählt, Zentrale offen")
	_ok(FileAccess.file_exists(Game.data_dir + Career.SAVE_FILE), "Karriere gespeichert")
	for i in 7:
		await _tap(KEY_E)
		await _wait(0.25)
		_ok(host.screen.tabs.index == (i + 1) % 7 or i == 6, "Bereich %d erreichbar" % (i + 1))
	await _wait(0.2)
	await _until_screen_matchup()
	_ok(host.screen is ScreenMatchup and host.select.mode == "career", "Vorbereitung des Karrierespiels")
	await _tap(KEY_ENTER)
	await _until_live()
	var m: Match = host.match_node
	_ok(m != null and m.sim.cfg.get("career", false), "Karrierespiel läuft")
	var who: Dictionary = m.sim.cfg.career_player
	_ok(who.name == Game.career.d.player.name and not who.real, "cfg.career_player zeigt die eigene Figur")
	var hc: HumanController = m.humans[0]
	_ok(hc.career != null and hc.career.name_ == who.name, "Steuerung liegt auf der eigenen Figur")
	_ok(not hc._move_open("zorro") and hc._move_open("drag"), "Nicht freigeschaltete Moves gesperrt")
	var sim: MatchSim = m.sim
	var side: int = who.side
	sim.period = MatchSim.PERIODS
	sim.score[side] = 3
	sim.score[1 - side] = 1
	sim.goal_log.append({"team": side, "name": who.name, "num": who.num, "clock": 300.0, "period": 3, "assist": "", "own": false})
	await _end_game(m)
	_ok(m.hud.board != null, "Endbild im Karrierespiel")
	await _pad(JOY_BUTTON_A)
	await _until(func(): return host.match_node == null)
	await _wait(0.4)
	_ok(host.screen is ScreenCareer, "Nach dem Spiel zurück in der Zentrale")
	_ok(int(Game.career.d.ss.gp) == 1 and int(Game.career.d.ss.g) == 1, "Spiel und Tor der Figur gebucht")
	var year: int = Game.career.d.year
	var goals: int = Game.career.d.stats.g
	await _tap(KEY_ESCAPE)
	await _wait(0.5)
	_ok(host.screen is ScreenHome and Game.career == null, "Esc speichert und führt ins Hauptmenü")
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _wait(0.5)
	_ok(host.screen is ScreenCareer and int(Game.career.d.stats.g) == goals and int(Game.career.d.year) == year, "Karriere geladen")
	Game.leave_career()
	Career.delete_saved()
	host.replace_all(ScreenHome.new)
	await _wait(0.4)

## Wartet auf eine Bedingung. Regie und Einlauf sind unterschiedlich lang, unter Last noch länger.
func _until(cond: Callable, limit := 45.0) -> void:
	var left := limit
	while left > 0.0 and not cond.call():
		await _wait(0.2)
		left -= 0.2

## Letztes Drittel kurz vor Schluss, bis das Endbild steht. Pfiffe halten die Uhr an, darum im Takt nachsetzen.
func _end_game(m: Match) -> void:
	var t0 := Time.get_ticks_msec()
	var left := 60.0
	while left > 0.0 and is_instance_valid(m) and m.hud.board == null:
		if m.sim.phase != MatchSim.Phase.FULL_TIME:
			m.sim.clock = minf(m.sim.clock, 0.2)
		await _wait(0.2)
		left -= 0.2
	print("Endbild nach ", (Time.get_ticks_msec() - t0) / 1000.0, " s")

## Ein Fehlschlag darf keine Partie stehen lassen, sonst scheitert alles Folgende mit.
func _no_stray_match() -> void:
	if host.match_node != null:
		_ok(false, "Partie blieb offen")
		host._on_match_quit()
		await _wait(0.6)
	Game.delete_season()
	host.replace_all(ScreenHome.new)
	await _wait(0.3)

## Zentrale weiterklicken, bis die Spielvorbereitung offen ist.
func _until_screen_matchup() -> void:
	for i in 12:
		if host.screen is ScreenMatchup:
			return
		if host.screen is ScreenInterview:
			await _tap(KEY_ENTER)
			await _wait(0.3)
		await _tap(KEY_ENTER)
		await _wait(0.45)

## Echter Spieler als gesteuerte Figur: Sperre ja, Karrierefolgen nein.
func _tour_real_player() -> void:
	host.select.mode = "quick"
	host.select.home = 2
	host.select.away = 3
	host.select.humans = [true, false]
	host.open(ScreenMatchup.new)
	await _wait(0.4)
	var t := Game.team_for_match(2)
	host.select.control = t.bench[0].name
	host.select.hall = "alt"
	host.kickoff()
	await _wait(1.0)
	var cfg: Dictionary = host.match_node.sim.cfg
	_ok(cfg.get("hall", "") == "alt" and Game.is_final_game() == false, "Hallenwahl steht in cfg.hall")
	host.select.hall = ""
	_ok(cfg.has("career_player") and cfg.career_player.real and cfg.career_player.name == t.bench[0].name, "Echter Spieler steht in cfg.career_player")
	_ok(not cfg.get("career", false), "Keine Karrierefolgen für echte Spieler")
	host.select.control = ""
	host._on_match_quit()
	await _wait(0.6)
	host.replace_all(ScreenHome.new)
	await _wait(0.3)

## Tribüne und Spezialreihen kommen in der Teamkopie an und bleiben gespeichert.
func _tour_lineup_extra() -> void:
	Game.reset_lineup(2)
	host.open(func() -> Screen: return ScreenLineup.new(2))
	await _wait(0.5)
	var lu: ScreenLineup = host.screen
	var gone: String = lu.field[14].name if not lu.field[14].is_empty() else lu.field[9].name
	var from := 14 if not lu.field[14].is_empty() else 9
	lu.field[LINE_SEAT] = lu.field[from]
	lu.field[from] = {}
	lu.commit()
	var team := Game.team_for_match(2)
	_ok((team.tribune as Array).any(func(p): return p.name == gone), "Spieler auf der Tribüne")
	_ok(not (team.bench as Array).any(func(p): return p.name == gone), "Tribüne spielt nicht")
	_ok((team.pp as Array).size() == 5 and (team.pk as Array).size() == 4, "Überzahl und Unterzahl gespeichert")
	lu.on_alt()
	await _wait(0.2)
	_ok(not lu.field.slice(0, 5).any(func(p): return p.is_empty()), "Automatisch aufstellen füllt die erste Reihe")
	Game.reset_lineup(2)
	host.replace_all(ScreenHome.new)
	await _wait(0.3)

func _tour_menus() -> void:
	_ok(host.screen is ScreenHome, "Start im Hauptmenü")
	_ok(_title() == "SCHNELLSPIEL", "Erster Fokus auf Schnellspiel")
	await _tap(KEY_ENTER)
	_ok(host.screen is ScreenTeams, "Enter öffnet die Teamwahl")
	var first: Control = _focus()
	await _tap(KEY_RIGHT)
	_ok(_focus() != first and _focus() is TeamCard, "Pfeil bewegt den Fokus über die Karten")
	await _tap(KEY_E)
	await _wait(0.3)
	_ok(host.screen.tabs.index == 1 and host.screen.cards.size() == 8, "E wechselt in die Damen-Liga mit 8 Karten")
	_ok(_focus() is TeamCard, "Fokus bleibt nach dem Ligawechsel auf einer Karte")
	await _tap(KEY_Q)
	await _tap(KEY_ENTER)
	_ok(host.screen is ScreenTeams and host.screen.step == 1, "Heimteam gewählt, Schritt 2")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_ok(Game.pad_active, "Gamepad wird als Gerät erkannt")
	await _pad(JOY_BUTTON_A)
	await _wait(0.2)
	_ok(host.screen is ScreenMatchup, "Gamepad A wählt das Gastteam")
	_ok(_title() == "ANPFIFF", "Fokus auf Anpfiff")
	_ok(int(host.select.home) != int(host.select.away), "Heim und Gast sind verschieden")
	await _pad(JOY_BUTTON_DPAD_UP)
	_ok(_title().begins_with("AUFSTELLUNG"), "Hoch führt zur Aufstellung")
	await _pad(JOY_BUTTON_A)
	await _wait(0.2)
	_ok(host.screen is ScreenLineup, "Aufstellung offen")
	var lu: ScreenLineup = host.screen
	var idx := lu.team_idx
	var a: String = lu.field[2].name
	var b: String = lu.field[3].name
	await _pad(JOY_BUTTON_A)
	_ok(lu.held != null, "Spieler aufgenommen")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	await _wait(0.2)
	_ok(lu.field[2].name == b and lu.field[3].name == a, "Tausch auf der Reihe ausgeführt")
	await _pad(JOY_BUTTON_B)
	await _wait(0.2)
	_ok(host.screen is ScreenMatchup, "B geht zurück zur Spielvorbereitung")
	var team: Dictionary = Game.team_for_match(idx)
	_ok(team.players[3].name == b and team.players[4].name == a, "Aufstellung kommt in der Partie an")
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_DPAD_UP)
	var row := _focus() as OptionRow
	_ok(row != null and row.title == "Schwierigkeit", "Hoch erreicht die Schwierigkeit")
	var d := int(Game.settings.difficulty)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_ok(int(Game.settings.difficulty) == (d + 1) % 4, "Rechts ändert den Wert")
	await _pad(JOY_BUTTON_DPAD_LEFT)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	await _wait(0.2)
	_ok(host.screen is ScreenHome, "Esc führt zurück ins Hauptmenü")

## Alle Ligen, beide Startarten: Jedes Team kommt auf genau seine Spiele.
func _tour_season_data() -> void:
	for league: int in Game.league_ids():
		var ids := Game.league_teams(league)
		for real: bool in [false, true]:
			Game.new_season(ids[1], real)
			var want: int = 2 * (ids.size() - 1)
			while not Game.season_finished():
				var g := Game.season_next_game()
				Game.simulate_round_after_user([g[0], g[1], 4, 2, false])
			var good := true
			for r: Dictionary in Game.season.table:
				good = good and int(r.p) == want
				good = good and int(r.pts) == 3 * int(r.w) + 2 * int(r.otw) + int(r.otl)
			_ok(good, "%s %s: alle Teams %d Spiele, Punkte stimmen" % [Game.league_name(league, true), "echt" if real else "neu", want])
			_ok(not Game.top_scorers(5).is_empty(), "Scorerliste gefüllt")
	Game.delete_season()
	Game.new_season(2, true)
	var p: String = Game.data_dir + Game.SAVE_FILE
	Game.simulate_round_after_user(_fake_result())
	var round_saved := int(Game.season.round)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("{kaputt")
	f.close()
	Game.season = {}
	Game._load_season()
	_ok(not Game.season.is_empty() and Game.season_note != "", "Kaputter Stand fällt auf die Sicherung zurück")
	_ok(int(Game.season.round) <= round_saved, "Sicherung ist ein gültiger Stand")
	Game.season_note = ""
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	_ok(v is Dictionary and int(v.version) == Game.SEASON_VERSION, "Wiederhergestellter Stand liegt wieder auf der Platte")
	Game.delete_season()

func _fake_result() -> Array:
	var g := Game.season_next_game()
	return [g[0], g[1], 4, 2, false]

func _tour_keys() -> void:
	host.stack.clear()
	host.stack.append(ScreenHome.new)
	host.open(func() -> Screen: return ScreenSettings.new(false, 4))
	await _wait(0.5)
	var row := _focus() as BindRow
	_ok(row != null, "Tastenreiter fokussiert die erste Zeile")
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	row = _focus() as BindRow
	_ok(row != null and row.action.id == "pass", "Zeile Pass erreicht")
	await _tap(KEY_ENTER)
	await _wait(0.2)
	_ok(host.screen.capture != null, "Aufnahme läuft")
	await _tap(KEY_M)
	await _wait(0.2)
	_ok(Game.key_for("pass") == KEY_M, "Pass liegt auf M")
	await _tap(KEY_ENTER)
	await _wait(0.2)
	await _tap(KEY_K)
	await _wait(0.2)
	_ok(Game.key_for("pass") == KEY_K and Game.key_for("shot") == KEY_M, "Konflikt: Pass und Schuss getauscht")
	await _tap(KEY_ENTER)
	await _wait(0.2)
	await _tap(KEY_ENTER)
	_ok(host.screen.capture != null, "Enter wird als Belegung abgelehnt, Aufnahme läuft weiter")
	await _tap(KEY_ESCAPE)
	await _wait(0.2)
	_ok(host.screen.capture == null, "Esc bricht die Aufnahme ab")
	Game.reset_bindings()
	_ok(Game.key_for("pass") == KEY_J, "Zurücksetzen stellt J wieder her")
	await _tap(KEY_ESCAPE)
	await _wait(0.2)
	host.open(func() -> Screen: return ScreenSettings.new(false, 5))
	await _wait(0.5)
	var mv := _focus() as BindRow
	_ok(mv != null and mv.action.id == "shot_fake", "Moves-Reiter mit eigener Belegung")
	await _tap(KEY_ENTER)
	await _wait(0.2)
	await _tap(KEY_B)
	await _wait(0.2)
	_ok(Game.key_for("shot_fake") == KEY_B, "Move frei belegt")
	Game.reset_bindings()
	await _tap(KEY_ESCAPE)
	await _wait(0.2)

func _click(c: Control, at := Vector2(-1, -1)) -> void:
	var p: Vector2 = c.get_global_rect().get_center() if at.x < 0.0 else c.get_global_rect().position + at
	# Ereignisse kommen in Fensterkoordinaten, die Menüs rechnen in 1920 x 1080.
	var scr: Vector2 = get_viewport().get_screen_transform() * get_viewport().get_canvas_transform() * p
	var m := InputEventMouseMotion.new()
	m.position = scr
	m.global_position = scr
	Input.parse_input_event(m)
	await _wait(0.12)
	for down: bool in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		b.position = scr
		b.global_position = scr
		Input.parse_input_event(b)
		await _wait(0.1)
	await _wait(0.1)

func _tour_mouse() -> void:
	host.home()
	await _wait(0.5)
	var scr: ScreenHome = host.screen
	await _click(scr.first)
	await _wait(0.3)
	_ok(host.screen is ScreenTeams, "Maus: Kachel öffnet die Teamwahl")
	var t: ScreenTeams = host.screen
	await _click(t.tabs._tabs[2])
	await _wait(0.3)
	_ok(t.tabs.index == 2 and t.cards.size() == 10, "Maus: Reiter wählt die 2. FBL Nord/West")
	await _click(t.cards[3])
	await _wait(0.3)
	_ok(host.screen is ScreenTeams and host.screen.step == 1, "Maus: Karte wählt das Team")
	host.select.away = host.select.home
	host.select.away = Game.league_teams(2447)[0]
	host.open(ScreenMatchup.new)
	await _wait(0.5)
	var row: OptionRow = null
	for c in host.screen.body.find_children("*", "OptionRow", true, false):
		if c.title == "Schwierigkeit":
			row = c
	var d := int(Game.settings.difficulty)
	await _click(row, Vector2(row.size.x - 20.0, row.size.y * 0.5))
	_ok(int(Game.settings.difficulty) == (d + 1) % 4, "Maus: rechter Pfeil erhöht den Wert")
	await _click(row, Vector2(row.size.x - 340.0, row.size.y * 0.5))
	_ok(int(Game.settings.difficulty) == d, "Maus: linker Pfeil senkt den Wert")
	var bk: Control = host.screen.hints_bar.get_child(-1)
	_ok(bk.get_global_rect().end.y <= 1080.0, "Fußzeile bleibt im Bild")
	await _click(bk)
	await _wait(0.3)
	_ok(host.screen is ScreenTeams, "Maus: Zurück in der Fußzeile")
	host.home()
	await _wait(0.3)

## Einstellungen, die dieser Bereich selbst umsetzt, und die Werte für die anderen Bereiche.
func _tour_settings_effect() -> void:
	Game.set_setting("music", 0.25)
	var mi := AudioServer.get_bus_index("Music")
	_ok(absf(AudioServer.get_bus_volume_db(mi) - (linear_to_db(0.25) - 6.0)) < 0.1, "Musik wirkt auf den Bus")
	Game.set_setting("sfx", 0.0)
	_ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Sfx")), "Effekte auf 0 schalten stumm")
	Game.set_setting("sfx", 1.0)
	Game.set_setting("crowd", 0.5)
	_ok(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Crowd")) - linear_to_db(0.5)) < 0.1, "Publikum wirkt auf den Bus")
	Game.set_setting("music", 0.7)
	Game.set_setting("crowd", 0.8)
	Game.set_setting("length_idx", 2)
	_ok(is_equal_approx(float(Game.make_match_cfg(0, 1, [true, false]).period_sec), 300.0), "Drittellänge landet in der Partie")
	Game.set_setting("difficulty", 3)
	_ok(int(Game.make_match_cfg(0, 1, [true, false]).diff[1]) == 3, "Schwierigkeit landet in der Partie")
	Game.set_setting("difficulty", 1)
	Game.set_setting("length_idx", 1)
	Game.dev_mode = false
	var win := get_window()
	Game.settings.fullscreen = false
	Game.settings.resolution = "1600x900"
	Game.apply_video()
	await _wait(0.5)
	_ok(win.mode == Window.MODE_WINDOWED and win.size == Vector2i(1600, 900), "Fenster und Auflösung wirken (%s)" % win.size)
	Game.settings.resolution = "1280x720"
	Game.apply_video()
	await _wait(0.5)
	Game.settings.fullscreen = true
	Game.apply_video()
	await _wait(0.5)
	_ok(win.mode == Window.MODE_FULLSCREEN, "Vollbild wirkt")
	var vp := get_viewport()
	Game.settings.quality = 0
	Game.apply_video()
	_ok(vp.msaa_3d == Viewport.MSAA_DISABLED, "Grafikstufe 0 schaltet MSAA ab")
	Game.settings.quality = 2
	Game.apply_video()
	Game.dev_mode = true
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(Game.data_dir + Game.SETTINGS_FILE))
	_ok(saved is Dictionary and saved.has("bindings") and saved.has("assist_shot"), "Einstellungen liegen in der Datei")

## Drittelpause: Aufstellung ändern und weiterspielen.
## Einlauf und Vorstellung der Regie abwarten, dann das erste Bully.
func _until_live() -> void:
	await _wait(1.0)
	var left := 40.0
	while left > 0.0:
		var m: Match = host.match_node
		if m != null and m.director.scene == "live":
			break
		await _wait(0.25)
		left -= 0.25
	await _wait(3.0)

func _tour_break() -> void:
	host.select.home = 2
	host.select.away = 5
	host.select.humans = [true, false]
	host.kickoff()
	await _until_live()
	var m: Match = host.match_node
	m.sim.clock = 0.2
	await _wait(3.0)
	_ok(m.hud.board != null and m.paused, "Drittelpause zeigt das Pausenbild")
	_ok(m.hud.bug.clock_text() == "20:00", "Uhr steht in der Pause auf 20:00")
	await _save("break")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _wait(0.3)
	await _save("break_stats")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _wait(0.2)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	await _wait(0.4)
	var lu := get_viewport().gui_get_focus_owner()
	_ok(lu is PlayerCard, "Aufstellung in der Drittelpause offen")
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	await _wait(0.3)
	_ok(int(Game.match_cfg.get("lineup_rev", 0)) > 0, "Tausch steht in Game.match_cfg")
	var coach: LineCoach = host.match_node.sim.coach
	var field: Array = []
	for line: Array in coach.lines[0]:
		for p: Variant in line:
			if p != null:
				field.append((p as SimPlayer).name_)
	var want: Array = (Game.match_cfg.teams[0].players as Array).slice(1, 6).map(func(p): return String(p.name))
	var first_line := field.slice(0, 5)
	first_line.sort()
	want.sort()
	_ok(first_line == want, "Simulation übernimmt die Aufstellung aus der Pause")
	await _pad(JOY_BUTTON_B)
	await _wait(0.4)
	_ok(_title() == "WEITER", "Zurück auf dem Pausenbild")
	await _pad(JOY_BUTTON_A)
	await _wait(1.0)
	_ok(m.hud.board == null and not m.paused and not m.sim.hold, "Spiel läuft nach der Pause weiter")
	_ok(m.sim.period == 2 or m.sim.phase == MatchSim.Phase.PERIOD_BREAK, "Zweites Drittel kommt")
	m.hud.give_up()
	await _wait(0.8)

func _tour_two_players() -> void:
	host.select.home = 2
	host.select.away = 5
	host.select.humans = [true, true]
	host.kickoff()
	await _until_live()
	var m: Match = host.match_node
	_ok(m.humans.size() == 2, "2 Spieler: zwei Eingaben")
	await _playing(m)
	await _save("two_players")
	m.hud.give_up()
	await _wait(0.8)
	host.select.humans = [true, false]
	host.select.mode = "shootout"
	host.kickoff()
	await _until_live()
	m = host.match_node
	_ok(m.sim.so_only, "Penaltyschießen läuft")
	await _wait(10.0)
	await _save("shootout")
	m.hud.give_up()
	await _wait(0.8)
	host.select.mode = "quick"

func _tour_match() -> void:
	host.select.home = 2
	host.select.away = 5
	host.select.mode = "quick"
	host.select.humans = [true, false]
	host.kickoff()
	await _until_live()
	var m: Match = host.match_node
	_ok(m != null and m.hud != null, "Partie läuft")
	await _tap(KEY_ESCAPE)
	await _wait(0.5)
	_ok(m.paused and m.hud.pause != null, "Esc öffnet die Pause")
	_ok(_title() == "WEITERSPIELEN", "Fokus auf Weiterspielen")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	await _wait(0.3)
	_ok(m.hud.pause.screen is ScreenStats, "Statistik per Gamepad offen")
	await _pad(JOY_BUTTON_B)
	await _wait(0.3)
	_ok(m.hud.pause.screen is ScreenPause, "B zurück zur Pause")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _wait(0.1)
	_ok(_title() == "AUFGEBEN", "Aufgeben erreicht")
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_A)
	await _wait(0.3)
	_ok(m.hud.pause.screen is ScreenSettings, "Einstellungen in der Pause")
	await _pad(JOY_BUTTON_B)
	await _wait(0.3)
	await _pad(JOY_BUTTON_START)
	await _wait(0.3)
	_ok(not m.paused and m.hud.pause == null, "Start setzt das Spiel fort")
	await _pad(JOY_BUTTON_START)
	await _wait(0.4)
	_ok(m.paused, "Start pausiert")
	for i in 5:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	await _wait(0.3)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	await _wait(0.6)
	_ok(host.match_node == null and host.screen is ScreenHome, "Aufgeben führt ins Hauptmenü")
	await _wait(0.5)

func _tour_season_match() -> void:
	Game.new_season(2)
	host.play_season_game(Game.season_next_game())
	await _until_live()
	var m: Match = host.match_node
	var sim: MatchSim = m.sim
	_ok(sim.cfg.get("season", false), "Saisonspiel gestartet")
	var md: Dictionary = Game.matchday_for(sim.cfg)
	_ok((md.games as Array).size() == 6, "Spieltag mit allen sechs Paarungen")
	var cpu: Dictionary = {}
	for g: Dictionary in md.games:
		if not g.user:
			cpu = g
	sim.period = MatchSim.PERIODS
	sim.score[0] = 3
	sim.goal_log.append({"team": 0, "name": sim.roster[0][3].name_, "num": 1, "clock": 300.0, "period": 3, "assist": sim.roster[0][4].name_, "own": false})
	sim.goal_log.append({"team": 0, "name": sim.roster[0][4].name_, "num": 1, "clock": 200.0, "period": 3, "assist": "", "own": false})
	sim.score[1] = 1
	await _end_game(m)
	_ok(m.hud.board != null, "Endbild steht")
	await _pad(JOY_BUTTON_A)
	await _until(func(): return host.match_node == null)
	await _wait(0.4)
	_ok(host.match_node == null and host.screen is ScreenSeason, "Weiter führt zur Saison")
	_ok(int(Game.season.round) == 1, "Spieltag gewertet")
	var same := false
	for res: Array in Game.season.results[0]:
		if int(res[0]) == int(cpu.home) and int(res[1]) == int(cpu.away):
			same = int(res[2]) == int(cpu.sim.gh) and int(res[3]) == int(cpu.sim.ga)
	_ok(same, "Spielplan in der Pause und Ergebnis stimmen überein")
	_ok(host.screen.tabs.index == 3, "Ergebnisse des Spieltags werden gezeigt")
	var key := "%d:%s" % [int(sim.cfg.team_idx[0]), sim.roster[0][3].name_]
	_ok(Game.season.scorers.has(key), "Torschütze steht in der Scorerliste")
	await _tap(KEY_ESCAPE)
	Game.delete_season()
	await _wait(0.4)

func _tour_tutorial() -> void:
	host.select.home = 2
	host.select.away = 5
	Game.settings.favorite_team = ""
	host.start_tutorial()
	await _wait(0.2)
	_ok(host.screen is ScreenTeams and host.screen.purpose == "favorite", "Einführung fragt nach dem Lieblingsteam")
	host.screen.cards[1].pressed.emit()
	await _until_live()
	var m: Match = host.match_node
	var c: TutorialCoach = m.hud.coach
	_ok(c != null and c.step == 0, "Einführung startet bei Schritt 1")
	await _wait(0.5)
	await _save("tutorial")
	_key(KEY_D, true)
	for i in 120:
		if c.step >= 1:
			break
		await _wait(0.05)
	_ok(c.step == 1, "Laufen erkannt")
	_key(KEY_SHIFT, true)
	var way := KEY_D
	for i in 160:
		if c.step >= 2:
			break
		# Die Halle ist nach gut 2 s Sprint zu Ende: wenden wie ein Mensch, sonst steht er an der Bande.
		var x: float = m.humans[0].sel.pos.x
		var turn := KEY_A if x > 12.0 else (KEY_D if x < -12.0 else way)
		if turn != way:
			_key(way, false)
			_key(turn, true)
			way = turn
		await _wait(0.05)
	_ok(c.step == 2, "Sprint erkannt")
	_key(KEY_SHIFT, false)
	_key(way, false)
	# Der Testspieler kann den Ball an die KI verlieren, dann versucht er es wie ein Mensch erneut.
	for versuch in 4:
		m.sim.take_ball(m.humans[0].sel)
		await _wait(0.3)
		await _tap(KEY_J)
		for i in 30:
			if c.step >= 3:
				break
			await _wait(0.05)
		if c.step >= 3:
			break
	_ok(c.step == 3, "Pass erkannt")
	await _tap(KEY_ESCAPE)
	await _wait(0.4)
	m.hud.give_up()
	await _wait(0.8)
	_ok(bool(Game.settings.tutorial_done), "Einführung gilt als gesehen")
