extends SceneTree
## Prüft Penaltyschießen, Training, Liga-Tabelle und Spielstand.
func _init():
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var t: Array = [GS.teams[0], GS.teams[1]]
	var so := MatchSim.new({"teams": t, "humans": [false, false], "diff": [1, 2], "period_sec": 120.0, "seed": 9, "shootout_only": true})
	var n := 0
	while so.phase != MatchSim.Phase.FULL_TIME and n < 60 * 400:
		so.tick(1.0 / 60.0); n += 1
		if so.so_pending and so.phase_t > 0.5:
			so.so_advance()
	print("Penalty: ", so.so_score, " Schützen ", so.so_taken, " Sieger ", so.winner(), " nach ", n / 60, " s")
	var tr := MatchSim.new({"teams": t, "humans": [false, false], "diff": [1, 1], "period_sec": 120.0, "seed": 3, "free_play": true})
	for i in 60 * 200:
		tr.tick(1.0 / 60.0)
	print("Training: Uhr ", tr.clock, " Fouls ", tr.fouls, " Phase ", tr.phase, " Tore ", tr.score)
	GS.new_season(2)  # Berlin Rockets, 1. FBL Herren
	print("Spieltage ", GS.season.rounds.size(), " erstes Spiel ", GS.season_next_game())
	var seen := {}
	for r: Array in GS.season.rounds:
		assert(r.size() == 6)
		for g: Array in r:
			seen[str(g)] = true
	print("Einmalige Paarungen ", seen.size(), " (erwartet 132)")
	while not GS.season_finished():
		var g: Array = GS.season_next_game()
		GS.simulate_round_after_user([g[0], g[1], 4, 2, false])
	var top: Dictionary = GS.sorted_table()[0]
	var games := 0
	for r: Dictionary in GS.season.table:
		games += int(r.p)
	print("Saison beendet: Spiele je Team ", games / 12, ", Erster ", GS.teams[int(top.team)].name, " ", top.pts, " Pkt")
	GS.delete_season()
	quit()
