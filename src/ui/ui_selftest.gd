class_name UiSelftest
extends Node
## Entwicklerhilfe: Standbilder einzelner Bildschirme (--uishot=name,name --shotdir=pfad) und
## ein Rundgang mit echten Eingaben (--uitest). Läuft nur mit eigenem Profil (--profil=pfad),
## damit kein echter Spielstand berührt wird.

var host: Node
var dir := ""
var names: PackedStringArray = []
var failed := 0

func _ready() -> void:
	host = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotdir="):
			dir = a.substr(10).trim_suffix("/") + "/"
		elif a.begins_with("--uishot="):
			names = a.substr(9).split(",")
	if Game.data_dir == "user://":
		push_error("Selbsttest braucht --profil=<pfad>")
		get_tree().quit(1)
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
