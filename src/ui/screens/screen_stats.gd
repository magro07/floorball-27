class_name ScreenStats
extends Screen
## Statistik der laufenden Partie im Pausenmenü.

var sim: MatchSim

func _init(s: MatchSim) -> void:
	super()
	sim = s

func build() -> void:
	set_head("STATISTIK", "Stand jetzt")
	body.add_child(UI.grow(StatsBoard.new(sim, false), true, true))

func hints() -> Array:
	return [["back", "Zurück", go_back]]
