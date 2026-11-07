class_name LineCoach
extends RefCounted
## Reihen und fliegende Wechsel. Drei Reihen aus fünf Feldspielern, gewechselt wird an der eigenen Bank.
## Abgehender verlässt erst das Feld, dann kommt der Neue (Regel 305). Bank liegt für beide Teams an z+.

const SLOTS := [SimPlayer.Role.LD, SimPlayer.Role.RD, SimPlayer.Role.C, SimPlayer.Role.LW, SimPlayer.Role.RW]
const SHIFT := [58.0, 50.0, 44.0, 40.0]  ## Schichtlänge in Sekunden je Stufe
const TIRED := [0.25, 0.34, 0.42, 0.48]  ## Bei dieser mittleren Ausdauer wird gewechselt
const REST := 0.022  ## Erholung je Sekunde auf der Bank
const MIN_SHIFT := 24.0
const EARLY := [0.0008, 0.0002, 0.00005, 0.0]  ## Wechselfehler je Tick in Nähe der Bank

var sim: MatchSim
var lines: Array = [[], []]
var cur := [0, 0]
var shift_t := [0.0, 0.0]
var changing := [false, false]
var auto := [true, true]
var auto_special := true  ## Trainer stellt Überzahl- und Unterzahlreihen selbst
var special: Array = [{}, {}]  ## Spezialreihen je Team, siehe build_special
var shown := ["even", "even"]  ## Lage, für die die Reihe zuletzt gestellt wurde
var unit_i := [0, 0]

func _init(s: MatchSim) -> void:
	sim = s

func _rating(p: SimPlayer) -> float:
	return p.speed_stat + p.shot_stat + p.pass_stat + p.tackle_stat + p.dribble_stat

## Reihe 1 ist die Startaufstellung, Reihe 2 und 3 kommen von der Bank.
## Reicht die Bank nicht, laufen Spieler aus Reihe 1 doppelt.
func build() -> void:
	for t in 2:
		var first: Array = []
		for r: int in SLOTS:
			first.append(sim.roster[t][r])
		var bench: Array = []
		for p: SimPlayer in sim.squad[t]:
			if p.benched:
				bench.append(p)
		bench = bench.filter(func(p: SimPlayer) -> bool: return not p.is_keeper() and not p.sent_off)
		if not sim.teams[t].get("lined", false):  # Eine gespeicherte Aufstellung gilt, wie sie gesetzt wurde.
			bench.sort_custom(func(a, b): return _rating(a) > _rating(b))
		_keep_career_line(t, bench)
		var pool := bench.duplicate()
		var made: Array = [first]
		for l in 2:
			var line: Array = []
			for i in 5:
				line.append(pool.pop_front() if not pool.is_empty() else first[(i + 2 * l) % 5])
			made.append(line)
		lines[t] = made
		build_special(t)

## Die Karrierefigur bleibt in ihrer gewählten Reihe, auch wenn die Bank stärkere Spieler hat.
func _keep_career_line(t: int, bench: Array) -> void:
	var cp: Variant = sim.cfg.get("career_player", null)
	if not cp is Dictionary or cp.get("real", true) or int(cp.get("team", -1)) != t or int(cp.get("line", 1)) <= 1:
		return
	for p: SimPlayer in bench:
		if p.name_ == str(cp.get("name", "")):
			bench.erase(p)
			var at: int = (int(cp.line) - 2) * 5 + int(cp.get("role", 1)) - 1
			bench.insert(mini(at, bench.size()), p)
			return

## Überzahl: Beste Angreifer. Unterzahl: Beste in Zweikampf und Tempo, mit Disziplin. 4 gegen 4: Beste Läufer.
func build_special(t: int) -> void:
	var pool: Array = []
	for p: SimPlayer in sim.squad[t]:
		if not p.is_keeper() and not p.sent_off:
			pool.append(p)
	var offence := pool.duplicate()
	offence.sort_custom(func(a, b): return a.shot_stat + a.pass_stat + a.dribble_stat > b.shot_stat + b.pass_stat + b.dribble_stat)
	var defence := pool.duplicate()
	defence.sort_custom(func(a, b): return a.tackle_stat * 1.3 + a.speed_stat * 0.7 + a.discipline_stat * 0.3 > b.tackle_stat * 1.3 + b.speed_stat * 0.7 + b.discipline_stat * 0.3)
	var mobile := pool.duplicate()
	mobile.sort_custom(func(a, b): return a.speed_stat + a.dribble_stat > b.speed_stat + b.dribble_stat)
	special[t] = {"pp": [offence.slice(0, 5), offence.slice(5, 10)], "pk": [defence.slice(0, 4), defence.slice(4, 8)],
		"pk2": [defence.slice(0, 3), defence.slice(3, 6)], "even4": [mobile.slice(0, 4), mobile.slice(4, 8)]}

## Spezialreihen setzen, etwa aus dem Aufstellungsmenü. unit: pp, pk, pk2 oder even4;
## reihen: Liste von Reihen aus Spielerdaten mit num und name. Unbekannte werden übergangen.
func set_special(t: int, unit: String, reihen: Array) -> void:
	var known := {}
	for p: SimPlayer in sim.squad[t]:
		known[PenaltyBox.key_of(p.number, p.name_)] = p
	var out: Array = []
	for r: Array in reihen:
		var line: Array = []
		for d: Dictionary in r:
			var p: Variant = known.get(PenaltyBox.key_of(int(d.get("num", 0)), str(d.get("name", ""))), null)
			if p != null and not (p as SimPlayer).is_keeper():
				line.append(p)
		out.append(line)
	if not out.is_empty():
		special[t][unit] = out

## Welche Spezialreihe zur Lage gehört.
func _unit_of(st: String) -> String:
	match st:
		"pp", "pp2", "pp43":
			return "pp"
		"pk", "pk34":
			return "pk"
		"pk2":
			return "pk2"
		"even4", "even3":
			return "even4"
	return ""

func _special(t: int) -> void:
	var st: String = sim.box.state(t)
	if st == shown[t]:
		return
	var ph := sim.phase
	if ph != MatchSim.Phase.SET_PIECE and ph != MatchSim.Phase.SETUP and ph != MatchSim.Phase.PLAY:
		return
	if changing[t]:
		return
	shown[t] = st
	if not auto_special:
		return
	var unit := _unit_of(st)
	if unit == "":
		request_change(t, cur[t])
		return
	unit_i[t] = 0
	request_unit(t, unit, 0)

## Spezialreihe aufs Feld, wer schon steht, bleibt.
func request_unit(t: int, unit: String, i: int) -> void:
	var rows: Array = special[t].get(unit, [])
	if i >= rows.size():
		return
	shift_t[t] = 0.0
	var want: Array = []
	for p: SimPlayer in rows[i]:
		if not p.boxed and not p.sent_off and not p.is_keeper():
			want.append(p)
	var bring: Array = want.filter(func(p: SimPlayer) -> bool: return p.benched and not p.active)
	for r: int in SLOTS:
		var p: SimPlayer = sim.roster[t][r]
		if not p.active or p.gone or p.boxed or p.replacement != null or want.has(p):
			continue
		if bring.is_empty():
			break
		p.replacement = bring.pop_front()
	sim.event.emit("line_change", {"team": t, "line": -1, "unit": unit})

func tick(dt: float) -> void:
	for t in 2:
		var active := false
		for p: SimPlayer in sim.squad[t]:
			if p.benched and not p.active:
				p.stamina = minf(1.0, p.stamina + REST * dt)
			if p.replacement != null:
				active = true
		changing[t] = active
		shift_t[t] += dt
		_run_leaving(t, dt)
		_special(t)
		if auto[t] and not active:
			_consider(t)
		consider_keeper(t)

## Für die Anzeige: Reihe auf dem Feld, Ausdauer je Reihe und Stand der Schicht.
func line_status(t: int) -> Dictionary:
	var out: Array = []
	for l: Array in lines[t]:
		var s := 0.0
		for p: SimPlayer in l:
			s += p.stamina
		out.append(s / maxf(l.size(), 1.0))
	return {"line": cur[t], "stamina": out, "shift": shift_t[t], "changing": changing[t]}

func _team_stamina(t: int) -> float:
	var s := 0.0
	var n := 0
	for p: SimPlayer in sim.ice[t]:
		s += p.stamina
		n += 1
	return s / maxf(n, 1.0)

## Längste Schicht der laufenden Reihe. Karriere: Steht die eigene Figur auf dem Feld, zählt ihr
## cfg.career_player.ice_share, ein Drittel ist der Normalfall.
func shift_limit(t: int) -> float:
	var base: float = SHIFT[sim.ai[t].idx]
	var cp: Variant = sim.cfg.get("career_player", null)
	if not cp is Dictionary or cp.get("real", true) or int(cp.get("team", -1)) != t or float(cp.get("ice_share", 0.0)) <= 0.0:
		return base
	for p: Variant in lines[t][cur[t]]:
		if p != null and (p as SimPlayer).name_ == str(cp.get("name", "")):
			return base * clampf(float(cp.ice_share) * 3.0, 0.5, 1.3)
	return base

func _consider(t: int) -> void:
	var ai: TeamAI = sim.ai[t]
	if shift_t[t] < minf(MIN_SHIFT, shift_limit(t)):
		return
	var i: int = ai.idx
	var limit: float = shift_limit(t)
	var tired: bool = _team_stamina(t) < TIRED[i] or shift_t[t] > limit
	if not tired:
		return
	var unit := _unit_of(shown[t])
	if unit != "" and auto_special:
		# Zweite Spezialreihe löst die erste ab, sobald die Lage es zulässt.
		if sim.phase == MatchSim.Phase.PLAY or sim.phase == MatchSim.Phase.SET_PIECE:
			unit_i[t] = (int(unit_i[t]) + 1) % 2
			request_unit(t, unit, unit_i[t])
		return
	if sim.phase == MatchSim.Phase.SETUP and sim.phase_t < 0.3:
		request_change(t)  # Unterbrechung: Sicherste Gelegenheit
		return
	if sim.phase != MatchSim.Phase.PLAY:
		return
	var d: int = sim.attack_side(t)
	var o := sim.ball.owner
	var bu: float = sim.ball.pos.x * d
	var safe: bool = (o != null and o.team == t and bu < 8.0) or (o == null and bu > -2.0) or (bu > 7.0)
	if i == 0:
		safe = true  # Amateure wechseln auch mitten im Gegenangriff
	if safe:
		request_change(t)

## Reihenwechsel anfordern, line -1 = nächste Reihe.
func request_change(t: int, line := -1) -> void:
	if line < 0:
		line = (cur[t] + 1) % 3
	cur[t] = line
	shift_t[t] = 0.0
	var plan: Array = lines[t][line]
	var used := {}
	for i in 5:
		var p: SimPlayer = sim.roster[t][SLOTS[i]]
		if not p.active or p.replacement != null:
			continue
		var q: SimPlayer = plan[i]
		if q == p or q.active or q.boxed or q.sent_off or q.is_keeper() or used.has(q):
			q = _freshest(t, used)
		if q == null or q == p:
			continue
		used[q] = true
		p.replacement = q
	sim.event.emit("line_change", {"team": t, "line": line})

func _freshest(t: int, used: Dictionary) -> SimPlayer:
	var best: SimPlayer = null
	var best_s := -1.0
	for p: SimPlayer in sim.squad[t]:
		if p.benched and not p.active and not p.is_keeper() and not p.boxed and not p.sent_off and not used.has(p) and p.stamina > best_s:
			best_s = p.stamina
			best = p
	return best

## Wer abgelöst wird, läuft zur Bank, sobald er den Ball nicht hat.
func _run_leaving(t: int, _dt: float) -> void:
	var side: int = -sim.attack_side(t)
	var o := sim.ball.owner
	var candidates: Array = sim.roster[t].duplicate()
	for p: SimPlayer in candidates:
		if p == null or p.replacement == null or not p.active:
			continue
		if p.is_keeper() and not p.pulled:
			continue
		if not p.leaving:
			if p == o or sim.ball.pass_to == p or p == sim.ai[t].chaser or p == _set_taker():
				continue
			p.leaving = true
		var gate := Rink.bench_gate(side, p.pos.x)
		var to := Rink.route(p.pos, gate) - p.pos
		p.cmd_move = to.normalized() if to.length() > 0.05 else Vector2.ZERO
		p.cmd_sprint = true
		p.cmd_face = Vector2.ZERO
		p.setup_target = gate
		# Zu früh aufs Feld: Der Einwechselnde wird bestraft (Regel 605.15).
		if p.pos.distance_to(gate) < 3.0 and sim.rng.randf() < EARLY[sim.ai[t].idx]:
			var early: SimPlayer = p.replacement
			p.replacement = null
			p.leaving = false
			sim.referee.foul("wechselfehler", early, null, gate)
			continue
		if Rink.in_sub_zone(p.pos, side) and p.pos.distance_to(gate) < 1.4:
			_swap(p, p.replacement, gate, t)

## Wer den Standard ausführt, bleibt auf dem Feld, bis er gespielt ist.
func _set_taker() -> SimPlayer:
	return sim.set_taker if sim.phase == MatchSim.Phase.SET_PIECE else null

func _swap(p: SimPlayer, q: SimPlayer, gate: Vector2, t: int) -> void:
	var role: int = p.role
	p.replacement = null
	p.leaving = false
	p.active = false
	p.benched = true
	p.action = ""
	p.vel = Vector2.ZERO
	p.human_control = false
	p.pos = seat(t, p.number)
	if p.is_keeper():
		_bring_extra(t, q, gate)
		return
	if q.is_keeper():
		_bring_keeper(t, q, role, gate)
		return
	place(t, q, role)
	q.benched = false
	q.active = true
	q.pos = gate
	q.vel = Vector2(0, -3.0)
	q.facing = -PI / 2.0
	q.action = ""
	q.spot = gate + Vector2(0, -3.0)
	q.setup_target = sim.setup_target_for(t, q)
	sim.event.emit("sub", {"team": t, "off": p, "on": q})

## Sitzplatz auf der Bank hinter der Bande, für die Darstellung.
func seat(t: int, n: int) -> Vector2:
	var side: int = -sim.attack_side(t)
	return Vector2(side * (Rink.SUB_X0 + 0.5 + (n % 10) * 1.0), Rink.HZ + 0.9)

# ---------------------------------------------------------------- Torwart ziehen

func keeper_out(t: int) -> bool:
	return sim.keeper(t).pulled

func pull_keeper(t: int) -> void:
	var k := sim.keeper(t)
	if k.pulled or not k.active or sim.ball.owner == k:
		return
	var x := _freshest(t, {})
	if x == null:
		return
	k.pulled = true
	k.replacement = x
	sim.event.emit("keeper_pulled", {"team": t, "player": k})

func _bring_extra(t: int, x: SimPlayer, gate: Vector2) -> void:
	var k := sim.keeper(t)
	k.pos = Vector2(-sim.attack_side(t) * 8.0, Rink.HZ + 0.9)
	x.role = SimPlayer.Role.X
	x.benched = false
	x.active = true
	x.pos = gate
	x.vel = Vector2(0, -3.0)
	x.spot = gate + Vector2(0, -3.0)
	if sim.roster[t].size() < 7:
		sim.roster[t].append(x)
	else:
		sim.roster[t][SimPlayer.Role.X] = x
	sim.event.emit("sub", {"team": t, "off": k, "on": x})

func return_keeper(t: int) -> void:
	var k := sim.keeper(t)
	if not k.pulled:
		return
	if sim.roster[t].size() < 7 or sim.roster[t][SimPlayer.Role.X] == null:
		k.pulled = false
		k.replacement = null
		if not k.active:
			k.active = true
			k.benched = false
			k.pos = Vector2(-sim.attack_side(t) * Rink.GOAL_X * 0.9, 0)
		return
	var x: SimPlayer = sim.roster[t][SimPlayer.Role.X]
	x.replacement = k

func _bring_keeper(t: int, k: SimPlayer, _role: int, gate: Vector2) -> void:
	sim.roster[t].resize(6)
	k.pulled = false
	k.benched = false
	k.active = true
	k.pos = gate
	k.vel = Vector2.ZERO
	k.replacement = null
	k.action = ""
	sim.event.emit("keeper_back", {"team": t, "player": k})

## KI zieht den Torwart in der Schlussphase, wenn sie knapp hinten liegt.
func consider_keeper(t: int) -> void:
	var ai: TeamAI = sim.ai[t]
	if not auto[t] or ai.idx == 0 or sim.overtime or sim.free_play:
		return
	var margin: int = sim.score[t] - sim.score[1 - t]
	var k := sim.keeper(t)
	if k.pulled:
		if margin >= 0 or sim.phase == MatchSim.Phase.FULL_TIME:
			return_keeper(t)
		return
	if sim.period < MatchSim.PERIODS or margin >= 0 or margin < -2:
		return
	if sim.game_clock() < MatchSim.PERIOD_GAME_SEC * lerpf(0.93, 0.88, ai.skill()):
		return
	var o := sim.ball.owner
	if o != null and o.team == t and o.pos.x * sim.attack_side(t) > 2.0 and sim.phase == MatchSim.Phase.PLAY:
		pull_keeper(t)

## Lange Unterbrechung: Offene Wechsel sofort abschließen.
func finish_changes() -> void:
	for t in 2:
		var side: int = -sim.attack_side(t)
		for p: SimPlayer in sim.roster[t].duplicate():
			if p != null and p.leaving and p.replacement != null and not p.is_keeper():
				_swap(p, p.replacement, Rink.bench_gate(side, p.pos.x), t)

## Aufstellung aus dem Pausenmenü: players[0..5] nach Role, bench[0..4] Reihe 2, danach Reihe 3.
## Nur bekannte Spieler des Kaders zählen. Im laufenden Spiel gilt sie ab dem nächsten Wechsel.
func apply_lineup(t: int, players: Array, bench: Array) -> void:
	var known := {}
	for p: SimPlayer in sim.squad[t]:
		known["%d/%s" % [p.number, p.name_]] = p
	var pick := func(d: Variant) -> SimPlayer:
		if d is Dictionary:
			return known.get("%d/%s" % [int(d.get("num", 0)), str(d.get("name", ""))], null)
		return null
	var field: Array = []
	for r: int in SLOTS:
		field.append(pick.call(players[r]) if r < players.size() else null)
	for d: Variant in bench:
		field.append(pick.call(d))
	for i in field.size():
		if field[i] == null or (field[i] as SimPlayer).is_keeper():
			field[i] = null
	var made: Array = []
	for l in 3:
		var old: Array = lines[t][l]
		var line: Array = []
		for i in 5:
			var n: int = l * 5 + i
			var q: Variant = field[n] if n < field.size() else null
			line.append(q if q != null else old[i])
		made.append(line)
	lines[t] = made
	if sim.phase != MatchSim.Phase.PLAY and sim.phase != MatchSim.Phase.SET_PIECE:
		_seat_first_line(t)

## Unterbrechung: Reihe 1 steht sofort auf dem Feld.
func _seat_first_line(t: int) -> void:
	cur[t] = 0
	shift_t[t] = 0.0
	var plan: Array = lines[t][0]
	var spots := {}
	for r: int in SLOTS:
		var p: SimPlayer = sim.roster[t][r]
		spots[r] = p.pos
		if not p.boxed and not p.sent_off:
			p.active = false
			p.benched = true
			p.replacement = null
			p.leaving = false
			p.pos = seat(t, p.number)
	for i in 5:
		var q: SimPlayer = plan[i]
		var r: int = SLOTS[i]
		if q.boxed or q.sent_off or q.active:
			q = _freshest(t, {})
		if q == null:
			continue
		place(t, q, r)
		q.benched = false
		q.active = true
		q.pos = spots[r]
		q.setup_target = sim.setup_target_for(t, q)

## Spieler auf Platz r setzen. Steht er noch auf einem alten Platz, tauschen beide, damit keiner doppelt steht.
func place(t: int, q: SimPlayer, r: int) -> void:
	var o: int = sim.roster[t].find(q)
	if o >= 0 and o != r:
		sim.roster[t][o] = sim.roster[t][r]
	sim.roster[t][r] = q
	q.role = r as SimPlayer.Role

## Freier Platz in der Reihe, -1 wenn alle besetzt sind.
func free_slot(t: int) -> int:
	for r: int in SLOTS:
		var p: SimPlayer = sim.roster[t][r]
		if not p.active or p.boxed or p.gone:
			return r
	# Torwart gezogen und der sechste Feldspieler muss raus: Sein Platz wird ebenfalls nachbesetzt.
	if sim.keeper(t).pulled and sim.roster[t].size() > SimPlayer.Role.X:
		var x: SimPlayer = sim.roster[t][SimPlayer.Role.X]
		if x == null or not x.active or x.boxed or x.gone:
			return SimPlayer.Role.X
	return -1

## Regeln 603.4 und 608.2: Der Bestrafte steht nicht auf dem Feld, der Platz wird von der Bank besetzt.
func fill_slot(t: int) -> bool:
	var r := free_slot(t)
	var q := _freshest(t, {})
	if r < 0 or q == null:
		return false
	var gate := Rink.bench_gate(-sim.attack_side(t), 8.0)
	place(t, q, r)
	q.benched = false
	q.active = true
	q.pos = gate
	q.vel = Vector2.ZERO
	q.spot = gate + Vector2(0, -3.0)
	q.setup_target = sim.setup_target_for(t, q)
	sim.event.emit("sub", {"team": t, "off": null, "on": q})
	return true

## Strafschuss: Der Torwart muss stehen, ein Feldspieler darf ihn nicht ersetzen (Regel 508.3).
func force_keeper(t: int) -> void:
	var k := sim.keeper(t)
	if not k.pulled:
		return
	if sim.roster[t].size() >= 7:
		var x: SimPlayer = sim.roster[t][SimPlayer.Role.X]
		if x != null:
			x.active = false
			x.benched = true
			x.leaving = false
			x.replacement = null
			x.pos = seat(t, x.number)
		sim.roster[t].resize(6)
	k.pulled = false
	k.leaving = false
	k.replacement = null
	k.benched = false
	k.active = true
	k.action = ""

## Unterbrechung: Abgelöste gehen auf direktem Weg, wer keinen Ersatz hat, bleibt.
func on_period_end() -> void:
	for t in 2:
		for p: SimPlayer in sim.squad[t]:
			if p.replacement != null and not p.is_keeper():
				p.replacement = null
				p.leaving = false
		return_keeper(t)
		shift_t[t] = 0.0
