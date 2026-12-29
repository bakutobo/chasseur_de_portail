class_name HumanPad
extends RefCounted
## Etat brut d'une manette (ou du clavier) pour un pas de simulation.

var device: int = 0
var move: Vector2 = Vector2.ZERO      ## repere terrain (x, z)
var right: Vector2 = Vector2.ZERO     ## repere terrain (x, z)
var held: Dictionary = {}
var pressed: Dictionary = {}
var released: Dictionary = {}


func is_held(k: String) -> bool:
	return held.get(k, false)


func just(k: String) -> bool:
	return pressed.get(k, false)


func up(k: String) -> bool:
	return released.get(k, false)
