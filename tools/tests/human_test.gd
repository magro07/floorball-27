extends SceneTree
## Ein Bot drückt echte Tasten: prüft Laufen, Passen, Schießen, Tackeln und die Moves über HumanController.
## Danach gestellte Lagen: Eingabepuffer, freie Belegung, Abwurf, Reihenwechsel, Mensch im Tor.
var sim: MatchSim
var hc: HumanController
var f := 0
var kinds := {}
var stage := 0
var bad := 0
var GS

func key(k, down):
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down
	Input.parse_input_event(e)

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FALSCH  ") + what)
	if not ok:
		bad += 1

func _new(seed_ := 5) -> void:
	sim = MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [true, false], "diff": [-1, 1], "period_sec": 120.0, "seed": seed_})
	hc = HumanController.new(sim, 0, true, -1)
	sim.controllers.append(hc)
	kinds = {}
	sim.event.connect(func(k, d):
		kinds[k] = kinds.get(k, 0) + 1
		if k == "move":
			kinds["move_" + d.kind] = kinds.get("move_" + d.kind, 0) + 1)

func _init():
	GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	_new()

## Ball beim Menschen, Ruhe im Feld.
func _give() -> void:
	var i := 0
	while sim.phase != MatchSim.Phase.PLAY and i < 720:
		sim.tick(1.0 / 60.0)
		i += 1
	sim.take_ball(hc.sel)
	sim.ball.place(hc.sel.blade_point())
	sim.ball.owner = hc.sel
	for t in 2:
		for q: SimPlayer in sim.ice[t]:
			if q != hc.sel:
				q.active = false

func _ticks(n: int) -> void:
	for i in n:
		sim.tick(1.0 / 60.0)

func _tap(k, hold := 1) -> void:
	key(k, true)
	Input.flush_buffered_events()
	_ticks(hold)
	key(k, false)
	Input.flush_buffered_events()
	_ticks(1)

## Taste mitten im Pass gedrückt: Der Puffer hebt sie auf.
func _scenarios() -> void:
	_new(11)
	_give()
	sim.ball.owner = hc.sel
	_tap(KEY_M)
	check(kinds.get("move_drag", 0) == 1, "Taste M: drag")
	_ticks(120)
	sim.take_ball(hc.sel)
	sim.ball.owner = hc.sel
	hc.sel.move_cd = 0.0
	if hc.sel.action == "stumble":  # Ein misslungener Move davor endet im Stolpern
		hc.sel.cancel_action()
	_tap(KEY_N)
	check(kinds.get("move_spin", 0) == 1, "Taste N: spin")
	_ticks(120)
	sim.take_ball(hc.sel)
	sim.ball.owner = hc.sel
	hc.sel.move_cd = 0.0
	if hc.sel.action == "stumble":  # Ein misslungener Move davor endet im Stolpern
		hc.sel.cancel_action()
	_tap(KEY_P)
	check(kinds.get("move_tunnel", 0) == 1, "Taste P: tunnel")
	_ticks(120)
	sim.take_ball(hc.sel)
	sim.ball.owner = hc.sel
	hc.sel.move_cd = 0.0
	hc.sel.dribble_stat = 0.9
	key(KEY_O, true)
	Input.flush_buffered_events()
	_ticks(30)
	check(hc.sel.action == "zorro_carry", "Taste I gehalten: Zorro trägt (%s)" % hc.sel.action)
	key(KEY_O, false)
	Input.flush_buffered_events()
	_ticks(30)
	check(hc.sel.action != "zorro_carry" and sim.ball.owner == hc.sel, "Loslassen legt den Ball ab")
	# Der Anheben darf misslingen, gefragt ist hier nur der Abschluss aus dem Tragen.
	for i in 6:
		if sim.ball.owner != hc.sel:
			sim.take_ball(hc.sel)
			sim.ball.owner = hc.sel
		if hc.sel.action == "stumble":
			hc.sel.cancel_action()
		hc.sel.move_cd = 0.0
		key(KEY_O, true)
		Input.flush_buffered_events()
		_ticks(30)
		if hc.sel.action == "zorro_carry":
			break
		key(KEY_O, false)
		Input.flush_buffered_events()
		_ticks(40)
	_tap(KEY_K)
	_ticks(30)
	check(kinds.get("shot", 0) >= 1, "Schusstaste im Zorro schließt ab")
	key(KEY_O, false)
	Input.flush_buffered_events()
	_ticks(120)
	# Eingabepuffer: Druck während einer Aktion wird nachgeholt.
	_new(18)
	_give()
	sim.ball.owner = hc.sel
	hc.sel.start_action("receive", 0.12)
	var p0: int = kinds.get("shot", 0)
	key(KEY_K, true)
	Input.flush_buffered_events()
	_ticks(4)
	key(KEY_K, false)
	Input.flush_buffered_events()
	_ticks(50)
	check(kinds.get("shot", 0) == p0 + 1, "Schuss während laufender Aktion wird nicht verschluckt")
	# Freie Belegung.
	_new(12)
	var game: Node = root.get_node("Game")
	game.settings.bindings.key["spin"] = KEY_F  # Nur im Speicher, nicht gesichert
	_give()
	sim.ball.owner = hc.sel
	_tap(KEY_F)
	check(kinds.get("move_spin", 0) == 1, "Belegung frei: spin liegt auf F")
	game.settings.bindings.key.erase("spin")
	# Reihenwechsel und Torwart ziehen.
	_new(13)
	var i := 0
	while sim.phase != MatchSim.Phase.PLAY and i < 720:
		sim.tick(1.0 / 60.0)
		i += 1
	_tap(KEY_R)
	check(kinds.get("line_change", 0) == 1, "Taste R: Reihenwechsel")
	_tap(KEY_T)
	check(kinds.get("keeper_pulled", 0) == 1, "Taste T: Torwart ziehen")
	# Abwurf durch den Menschen.
	_new(14)
	i = 0
	while sim.phase != MatchSim.Phase.PLAY and i < 720:
		sim.tick(1.0 / 60.0)
		i += 1
	var k: SimPlayer = sim.keeper(0)
	sim.keepers.catch_ball(k)
	_ticks(2)
	check(hc.sel == k, "Ball beim Torwart: Mensch steuert ihn")
	_ticks(10)
	check(sim.ball.owner == k, "KI wirft nicht ungefragt ab")
	_tap(KEY_J)
	_ticks(40)
	check(sim.ball.owner != k, "Abwurf auf Tastendruck")
	check(hc.sel != k, "Danach zurück auf einen Feldspieler (%s)" % str(hc.sel != null))
	# Torwart hält zu lange.
	_new(15)
	i = 0
	while sim.phase != MatchSim.Phase.PLAY and i < 720:
		sim.tick(1.0 / 60.0)
		i += 1
	k = sim.keeper(0)
	sim.keepers.catch_ball(k)
	_ticks(200)
	check(sim.fouls[0] == 1, "Mehr als 3 Sekunden: Freischlag (507.16)")
	# Mensch als Schütze und Torwart beim Strafschuss.
	_new(16)
	_give()
	for t in 2:
		for q: SimPlayer in sim.roster[t]:
			q.active = true
	sim._refresh_ice()
	sim.start_penalty_shot(0, sim.roster[0][SimPlayer.Role.C])
	i = 0
	while sim.phase == MatchSim.Phase.PENALTY_SETUP and i < 300:
		sim.tick(1.0 / 60.0)
		i += 1
	_ticks(2)
	check(hc.sel == sim.ps_taker, "Strafschuss: Mensch führt den Schützen")
	_new(17)
	_give()
	for t in 2:
		for q: SimPlayer in sim.roster[t]:
			q.active = true
	sim._refresh_ice()
	sim.start_penalty_shot(1, sim.roster[1][SimPlayer.Role.C])
	i = 0
	while sim.phase == MatchSim.Phase.PENALTY_SETUP and i < 300:
		sim.tick(1.0 / 60.0)
		i += 1
	_ticks(2)
	check(hc.sel == sim.keeper(0), "Strafschuss gegen sich: Mensch im Tor")
	# Eigene Tasten für Schussfinte und Rückhand.
	_new(18)
	_give()
	_tap(KEY_I)
	check(kinds.get("move_shot_fake", 0) == 1, "Taste I: shot_fake")
	_ticks(70)
	var sk := {}
	sim.event.connect(func(ev, d):
		if ev == "shot":
			sk[d.get("kind", "")] = 1)
	sim.ball.owner = hc.sel
	_tap(KEY_H)
	_ticks(40)
	check(sk.has("backhand"), "Taste H: Rückhand")
	_career()
	print("FEHLER ", bad)

## Karriere: Eine einzige Figur, die übrigen spielt die KI.
func _career() -> void:
	var num: int = GS.teams[0].players[4].num
	sim = MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [true, false], "diff": [-1, 1], "period_sec": 120.0, "seed": 21, "career_player": {"num": num, "name": GS.teams[0].players[4].name}})
	hc = HumanController.new(sim, 0, true, -1)
	sim.controllers.append(hc)
	check(hc.career != null and hc.sel == hc.career, "Karriere: Mensch steuert die eigene Figur")
	check(sim.ai[0].is_cpu(), "Karriere: Mitspieler spielen selbst")
	var other := 0
	var ai_shots := 0
	var ai_pass := 0
	sim.event.connect(func(ev, d):
		if ev == "shot" and d.get("team", 0) == 0:
			ai_shots += 1)
	for n in 60 * 90:
		sim.tick(1.0 / 60.0)
		for p: SimPlayer in sim.squad[0]:
			if p.human_control and p != hc.career:
				other += 1
		if hc.sel != hc.career:
			other += 1
		if sim.ball.owner != null and sim.ball.owner.team == 0 and sim.ball.owner != hc.career and sim.pass_all[0] > 0:
			ai_pass = sim.pass_all[0]
	check(other == 0, "Karriere: Kein Wechsel auf andere Figuren")
	check(ai_pass > 3, "Karriere: KI-Mitspieler passen (%d)" % ai_pass)
	# Ball vom Mitspieler fordern.
	sim = MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [true, false], "diff": [-1, 1], "period_sec": 120.0, "seed": 22, "career_player": num})
	hc = HumanController.new(sim, 0, true, -1)
	sim.controllers.append(hc)
	var i := 0
	while sim.phase != MatchSim.Phase.PLAY and i < 720:
		sim.tick(1.0 / 60.0)
		i += 1
	var mate: SimPlayer = sim.roster[0][SimPlayer.Role.C]
	if mate == hc.career:
		mate = sim.roster[0][SimPlayer.Role.LD]
	sim.take_ball(mate)
	sim.ball.place(mate.blade_point())
	sim.ball.owner = mate
	_tap(KEY_J)
	var called := false
	for n in 40:
		sim.tick(1.0 / 60.0)
		called = called or sim.ball.pass_to == hc.career or sim.ball.owner == hc.career
	check(called, "Karriere: Passtaste fordert den Ball")

func _process(_d):
	Input.flush_buffered_events()
	for i in 6:
		f += 1
		sim.tick(1.0 / 60.0)
	var has: bool = sim.ball.owner == hc.sel
	var t := f % 120
	key(KEY_D, true); key(KEY_SHIFT, t < 80)
	key(KEY_W, sin(f * 0.01) > 0.4); key(KEY_S, sin(f * 0.01) < -0.4)
	var gd: float = hc.sel.pos.distance_to(sim.goal_center(0)) if hc.sel else 99.0
	key(KEY_K, (has and gd < 10.0 and t < 25) or (not has and t % 40 < 3))
	key(KEY_J, has and gd >= 10.0 and t > 60 and t < 75)
	key(KEY_M, has and t == 30)
	key(KEY_N, has and t == 50)
	if f > 60 * 420 or sim.phase == MatchSim.Phase.FULL_TIME:
		print("Bot-Spiel ", sim.score, " Phase ", sim.phase, " Periode ", sim.period, " Schüsse ", sim.shots, " Fouls ", sim.fouls, " Sel-Stats ", kinds)
		for k in [KEY_D, KEY_SHIFT, KEY_W, KEY_S, KEY_K, KEY_J, KEY_M, KEY_N]:
			key(k, false)
		Input.flush_buffered_events()
		_scenarios()
		quit()
	return false
