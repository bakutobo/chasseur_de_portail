class_name Referee
extends RefCounted
## Bouchon : remplace par le proprietaire de rules/.


func setup(state: MatchState) -> void:
	state.phase = MT.Phase.PLAY


func step(_state: MatchState) -> void:
	pass
