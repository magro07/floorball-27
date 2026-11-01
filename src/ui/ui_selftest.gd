class_name UiSelftest
extends Node
## Entwicklerhilfe: Standbilder einzelner Bildschirme (--uishot=name,name --shotdir=pfad) und
## ein Rundgang mit echten Eingaben (--uitest). Läuft nur mit eigenem Profil (--profil=pfad),
## damit kein echter Spielstand berührt wird.

var host: Node
var dir := ""
var names: PackedStringArray = []
var failed := 0
var hud_run := false

func _ready() -> void:
	host = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotdir="):
			dir = a.substr(10).trim_suffix("/") + "/"
		elif a.begins_with("--uishot="):
			names = a.substr(9).split(",")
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

func _shot(n: String) -> void:
	host.stack.clear()
	host.stack.append(ScreenHome.new)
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
	host.start_match(Game.make_match_cfg(2, 5, [true, false], {"period_sec": 180.0}))
	await _wait(9.0)
	var m: Match = host.match_node
	var sim: MatchSim = m.sim
	var hud: MatchHud = m.hud
	var hc: HumanController = m.humans[0]
	await _wait(4.0)
	await _save("hud_play")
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
