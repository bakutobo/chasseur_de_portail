class_name HumanControl
extends RefCounted
## Bouchon : remplace par le proprietaire de controls/.


func setup(_state: MatchState) -> void:
	pass


func apply(_state: MatchState, _pads: Array[HumanPad]) -> void:
	pass


func active_player(_human: int) -> int:
	return -1


func charge(_human: int) -> float:
	return 0.0
