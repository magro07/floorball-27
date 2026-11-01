class_name CareerSelftest
extends Node
## Automatiklauf der Karriere (--careertest, nur mit --profil): Saisons per next_step() durchspielen,
## vor jedem Schritt speichern und neu laden, Invarianten und die Grenzen bei echten Personen prüfen.


const WINDOW := 40

var failed := 0
var checks := 0
var real_names: Array = []
var events := {}
var kinds := {}
var seen_q: Array = []

func _ready() -> void:
	if Game.data_dir == "user://":
		push_error("Karrieretest braucht --profil=<pfad>")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	_run()
	print("Karrieretest: %d Prüfungen, %d Fehler" % [checks, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _ok(c: bool, what: String) -> void:
	checks += 1
	if not c:
		failed += 1
		printerr("FEHLER: ", what)

func _run() -> void:
	Career.load_world()
	_counts()
	var before := JSON.stringify(Game.teams)
	for t: Dictionary in Game.teams:
		if t.get("fictional", false):
			continue
		for key in ["players", "bench", "spare_keepers"]:
			for p: Dictionary in t.get(key, []):
				real_names.append(String(p.name))
	_invented_names()
	var men := _first_of(2449)
	var women := _first_of(9002)
	# Reproduzierbar: Mit und ohne Neuladen muss dasselbe herauskommen.
	var a := _career(_setup(men, false, "figur", 77), 3, true)
	var b := _career(_setup(men, false, "figur", 77), 3, false)
	_diff(JSON.parse_string(_norm(a)), JSON.parse_string(_norm(b)), "d")
	_career(_setup(women, true, "figur", 78), 3, true)
	_career(_setup(_first_of(2450), false, "team", 79), 3, true)
	# Lange Laufbahnen bis zum Karriereende, Auf- und Abstieg und Wechsel kommen dabei vor.
	for i in 6:
		_career(_setup(women if i % 3 == 2 else men, i % 3 == 2, "figur", 100 + i), 40, false)
	for e: String in ["aufstieg", "abstieg", "meister", "wechsel", "ausland", "national", "ende", "leihe", "winterwechsel", "verhandelt", "ki_transfer", "scout"]:
		_ok(events.has(e), "Ereignis nie aufgetreten: " + e)
	for k: String in ["interview", "offer", "summary", "training", "match", "new_season"]:
		_ok(kinds.has(k), "Schritt nie aufgetreten: " + k)
	_ok(JSON.stringify(Game.teams) == before, "Originaldaten verändert")
	_wiring(men)
	print("Ereignisse: ", events)
	print("Schritte: ", kinds)
	Game.leave_career()
	Career.delete_saved()

## cfg.career_player in der echten Steuerung: Sperre, Moves, Einsatzzeit, Tasten in der Pause.
func _wiring(team: int) -> void:
	Game.leave_career()
	var c := Career.create(_setup(team, false, "figur", 300))
	Game.enter_career(c)
	c.begin()
	Game.enter_career(c)
	while String(c.next_step().kind) != "match":
		var s := c.next_step()
		if s.kind == "interview":
			c.answer(0)
		else:
			c.train(Career.world.training[0].id)
	var cfg := c.match_cfg()
	var side: int = cfg.career_player.side
	var sim := MatchSim.new(cfg)
	var hc := HumanController.new(sim, side, true, -1)
	_ok(hc.career != null and hc.career.name_ == c.d.player.name, "control figur sperrt auf die Figur")
	_ok(hc._move_open("drag") and not hc._move_open("bauer"), "Moves folgen cfg.career_player.moves")
	hc.update(0.016)
	hc._updated = 0
	var e := InputEventKey.new()
	e.physical_keycode = Game.key_for("bank")
	e.pressed = true
	hc._on_window_input(e)
	_ok(not hc._peek("bank"), "Taste im Menü löst nichts im Spiel aus")
	hc._updated = Time.get_ticks_msec()
	hc._on_window_input(e)
	_ok(hc._peek("bank"), "Taste im Spiel kommt an")
	var line: int = -1
	for l in sim.coach.lines[side].size():
		for p: Variant in sim.coach.lines[side][l]:
			if p != null and p.name_ == c.d.player.name:
				line = l
	_ok(line >= 0, "Figur steht in einer Reihe")
	sim.coach.cur[side] = line
	var base: float = LineCoach.SHIFT[sim.ai[side].idx]
	cfg.career_player.ice_share = 0.2
	_ok(sim.coach.shift_limit(side) < base, "Wenig Einsatzzeit kürzt die Schicht")
	cfg.career_player.ice_share = 0.42
	_ok(sim.coach.shift_limit(side) > base, "Viel Einsatzzeit verlängert die Schicht")
	c.d.mode = "team"
	var cfg2 := c.match_cfg()
	var sim2 := MatchSim.new(cfg2)
	var hc2 := HumanController.new(sim2, side, true, -1)
	_ok(hc2.career == null, "control team sperrt nicht")
	var real := {"side": side, "team": side, "name": "x", "num": 1, "control": "figur", "real": true, "moves": [], "ice_share": 0.0}
	cfg2.career_player = real
	var hc3 := HumanController.new(sim2, side, true, -1)
	_ok(hc3.open_moves == null, "Echte Spieler haben keine Move-Grenze")
	_ok(sim2.coach.shift_limit(side) == LineCoach.SHIFT[sim2.ai[side].idx], "Echte Spieler ohne Eiszeit-Abzug")
	# Belegung: neue Aktionen, keine Dopplung, alte Einstellungen behalten ihre Taste.
	var seen := {}
	for a: Dictionary in Game.BIND_ACTIONS:
		_ok(not seen.has(Game.key_for(a.id)), "Taste doppelt belegt: " + String(a.id))
		seen[Game.key_for(a.id)] = true
	var saved: Dictionary = Game.settings.bindings
	Game.settings.bindings = {"key": {"sprint": KEY_E}, "pad": {"pass": JOY_BUTTON_DPAD_UP}}
	Game._free_new_bindings()
	_ok(Game.key_for("bank") == 0 and Game.key_for("bauer") == KEY_B, "Alte Belegung gewinnt gegen neue Standardtaste")
	_ok(Game.pad_for("pull_keeper") == -1 and Game.pad_for("bank") == JOY_BUTTON_DPAD_LEFT, "Alte Pad-Belegung gewinnt")
	Game.settings.bindings = saved
	Game.leave_career()

func _counts() -> void:
	var n: Dictionary = CareerTalk.counts()
	print("Interview: ", n)
	_ok(int(n.questions) >= 120, "zu wenige Fragen")
	_ok(int(n.answers) >= 300, "zu wenige Antworten")

## Niemand aus der erfundenen Welt darf wie ein echter Spieler heißen.
func _invented_names() -> void:
	var w: Dictionary = Career.world
	var people: Array = []
	people.append_array(w.trainers)
	people.append_array(w.agents)
	people.append_array(w.officials)
	people.append_array((w.reporters as Array).map(func(r): return r.name))
	for p: Variant in people:
		_ok(not real_names.has(String(p)), "Erfundene Person heißt wie ein echter Spieler")

func _first_of(lid: int) -> int:
	return Game.league_teams(lid)[0]

func _setup(team: int, woman: bool, mode: String, seed_: int) -> Dictionary:
	return {"first": "Testa" if woman else "Testo", "last": "Prüfmann", "num": 88, "pos": ["C", "LD", "RW"][seed_ % 3], "hand": "L", "woman": woman, "look": {}, "team": team, "mode": mode, "seed": seed_, "year": 2026}

func _diff(a: Variant, b: Variant, at: String) -> void:
	if a is Dictionary and b is Dictionary:
		for k: String in a.keys():
			_ok(b.has(k), "Fehlt nach Laden: %s.%s" % [at, k])
			if b.has(k):
				_diff(a[k], b[k], at + "." + k)
	elif a is Array and b is Array and a.size() == b.size():
		for i in a.size():
			_diff(a[i], b[i], "%s[%d]" % [at, i])
	elif a is float and b is float:  # JSON rundet in der letzten Stelle
		_ok(absf(a - b) < 0.000001, "Laden verändert %s" % at)
	else:
		_ok(str(a) == str(b), "Laden verändert %s" % at)

func _norm(c: Career) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(c.d)))

func _career(setup: Dictionary, seasons: int, reload: bool) -> Career:
	Game.leave_career()
	Career.delete_saved()
	Game.lineups.clear()
	var c := Career.create(setup)
	Game.enter_career(c)
	c.begin()
	Game.enter_career(c)
	seen_q.clear()
	var steps := 0
	while steps < 8000:
		steps += 1
		var s := c.next_step()
		var kind := String(s.kind)
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		_check(c)
		if kind == "ended":
			events["ende"] = true
			break
		if kind == "new_season" and int(c.d.season_no) >= seasons:
			break
		_act(c, s, steps)
		if reload:
			Game.leave_career()
			var n := Career.load_saved()
			_ok(n != null, "Laden fehlgeschlagen in Phase " + kind)
			if n == null:
				return c
			c = n
			Game.enter_career(c)
	_ok(steps < 8000, "Karriere hängt fest")
	var line := (c.d.history as Array).map(func(h): return "%d %s Pl.%d %dT" % [int(h.age), String(h.league).left(11), int(h.rank), int(h.g)])
	print("Laufbahn OVR %d, %d Saisons: " % [c.ovr(), line.size()], ", ".join(PackedStringArray(line.slice(-14))))
	return c

func _act(c: Career, s: Dictionary, step: int) -> void:
	match String(s.kind):
		"interview":
			_interview(c, s)
			c.answer(int(c.d.tick) % (s.answers as Array).size())
		"offer":
			_ok(int(s.salary) > 0 and int(s.years) >= 1, "Angebot unvollständig")
			if int(c.d.tick) % 2 == 0:
				var greedy := {"salary": int(s.salary) * 2, "years": 2, "role": 3, "line": 1}
				var r: Dictionary = c.negotiate(greedy)
				_ok(not String(r.text).contains("{") and int(c.next_step().salary) <= int(s.cap.salary), "Verhandlung sprengt den Rahmen")
				events["verhandelt"] = true
			var yes := int(c.d.tick) % 4 != 0
			var card := c.next_step()
			var winter: bool = c.d.window == "winter"
			if yes and bool(card.loan):
				events["leihe"] = true
			if yes and not bool(card.own):
				events["wechsel"] = true
				events["winterwechsel" if winter else "sommerwechsel"] = true
				if int(Career.TIER[c._league_of(int(card.club))]) == 0:
					events["ausland"] = true
			c.answer_offer(yes)
			if yes and winter and not bool(card.own):
				_ok(int(c.d.team) == int(card.club) and c.league_id() == c._league_of(int(card.club)), "Winterwechsel nicht wirksam")
		"summary":
			for e: String in s.row.events:
				events[e] = true
			c.dismiss()
		"retire_ask":
			c.answer_retire(int(c.d.player.age) >= 37)
		"training":
			var foci: Array = (Career.world.training as Array).map(func(t): return t.id)
			c.train(foci[int(c.d.tick) % foci.size()])
		"match":
			if c.injured() or step % 4 != 0:
				c.sim_match()
			else:
				_play(c)
		"new_season":
			c.next_season()

## Tut so, als käme das Ergebnis aus einem echten Spiel.
func _play(c: Career) -> void:
	var cfg := c.match_cfg()
	var side := 0 if int(cfg.team_idx[0]) == int(c.d.team) else 1
	_ok(cfg.career_player.real == false and cfg.career_player.name == c.d.player.name, "career_player falsch")
	_ok(int(cfg.career_player.side) == side, "Seite falsch")
	var t: Dictionary = cfg.teams[side]
	var nums := {}
	var found := 0
	for p: Dictionary in (t.players as Array) + (t.bench as Array):
		_ok(not nums.has(int(p.num)), "Doppelte Rückennummer")
		nums[int(p.num)] = true
		if p.get("career", false):
			found += 1
	_ok(found == 1, "Figur nicht genau einmal im Kader")
	var goals: Array = [{"team": side, "name": c.d.player.name, "assist": "", "own": false}]
	c.finish_match({"cfg": cfg, "score": [3, 2], "winner": 0, "extra": false}, goals)

func _interview(c: Career, s: Dictionary) -> void:
	var q := String(s.text)
	_ok(not q.contains("{"), "Platzhalter in Frage: " + q)
	_clean(q)
	_ok(not seen_q.slice(-WINDOW).has(q), "Frage wiederholt: " + q)
	seen_q.append(q)
	_ok((s.answers as Array).size() >= 3, "Zu wenig Antworten")
	for a: Dictionary in s.answers:
		_ok(not String(a.text).contains("{"), "Platzhalter in Antwort: " + String(a.text))
		_clean(String(a.text))
		_ok(a.has("tone") and a.has("fx"), "Antwort ohne Ton")

func _clean(text: String) -> void:
	for n: String in real_names:
		if text.contains(n):
			_ok(false, "Echter Name im Text: " + text)
			return

## Jeder Spieler in genau einem Kader, Mindestgröße, gleiche Geschlechter, Marktwerte positiv.
func _squads(c: Career) -> void:
	var seen := {}
	for i: int in c._universe():
		var o: Dictionary = Game.teams[i]
		var t := c.squad(o)
		_ok((t.players as Array).size() == 6, "Startsechs unvollständig")
		_ok((t.bench as Array).size() + 5 >= mini(Career.MIN_FIELD, (o.bench as Array).size() + 5), "Kader zu klein")
		_ok((t.bench as Array).size() + 5 <= Career.MAX_FIELD + (o.bench as Array).size(), "Kader zu groß")
		var nums := {}
		for p: Dictionary in (t.players as Array) + (t.bench as Array):
			var key := "%s|%d|%s" % [p.name, int(p.get("spd", 0) * 1000), bool(o.get("fictional", false))]
			_ok(not seen.has(key), "Spieler doppelt: " + String(p.name))
			seen[key] = true
			_ok(not nums.has(int(p.num)), "Rückennummer doppelt")
			nums[int(p.num)] = true
			_ok(c.player_value(p, Career.best_role(p)) >= 500, "Marktwert fehlt")
	_ok(c.my_value() >= 500, "Eigener Marktwert fehlt")
	_ok(not c.transfer_list().is_empty(), "Transferliste leer")

func _check(c: Career) -> void:
	var d: Dictionary = c.d
	var p: Dictionary = d.player
	for a: String in Career.ATTRS:
		_ok(float(p.attrs[a]) >= 0.3 and float(p.attrs[a]) <= 0.99, "Wert außerhalb: " + a)
	for k: String in d.rel.keys():
		_ok(float(d.rel[k]) >= 0.0 and float(d.rel[k]) <= 100.0, "Beziehung außerhalb: " + k)
	var count := {}
	for lid: String in (d.leagues as Dictionary).keys():
		for i: Variant in d.leagues[lid]:
			_ok(not count.has(int(i)), "Verein in zwei Ligen")
			count[int(i)] = true
	if d.phase != "sommer":
		_ok(c._league_of(int(d.team)) == c.league_id(), "Verein nicht in der Saisonliga")
	for m: Dictionary in (d.mail as Array).slice(0, 3):
		_ok(not (String(m.text) + String(m.subject) + String(m.from)).contains("{"), "Platzhalter in Post: " + String(m.subject))
		_clean(String(m.text))
	for n: Dictionary in (d.news as Array).slice(0, 3):
		_ok(not String(n.text).contains("{"), "Platzhalter in Schlagzeile: " + String(n.text))
		if n.kind == "transfer":  # Einzige Ausnahme: nackter Wechsel ohne Grund, klar als Spielwelt.
			_ok(String(n.text).begins_with("Spielwelt-Transfer: ") and String(n.text).contains(" wechselt von "), "Transfer-Schlagzeile: " + String(n.text))
			events["ki_transfer"] = true
		else:
			_clean(String(n.text))
	if not (d.scouts as Dictionary).is_empty():
		events["scout"] = true
	if int(d.tick) % 40 == 0:
		_squads(c)
	if not (d.history as Array).is_empty() and int(d.national.caps) > 0:
		events["national"] = true
