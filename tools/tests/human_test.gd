extends SceneTree
## Ein Bot drückt echte Tasten: prüft Laufen, Passen, Schießen, Tackeln über HumanController.
var sim: MatchSim
var hc: HumanController
var f := 0
var kinds := {}
func key(k, down):
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down
	Input.parse_input_event(e)
func _init():
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	sim = MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [true, false], "diff": [-1, 1], "period_sec": 120.0, "seed": 5})
	hc = HumanController.new(sim, 0, true, -1)
	sim.controllers.append(hc)
	sim.event.connect(func(k, _d): kinds[k] = kinds.get(k, 0) + 1)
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
	if f > 60 * 420 or sim.phase == MatchSim.Phase.FULL_TIME:
		print("Bot-Spiel ", sim.score, " Phase ", sim.phase, " Periode ", sim.period, " Schüsse ", sim.shots, " Sel-Stats ", kinds)
		quit()
	return false
