class_name PlayerCommand
extends RefCounted
## Ce qu'un joueur veut faire pendant ce pas de simulation. Rempli par la manette ou par l'IA.

var move: Vector2 = Vector2.ZERO     ## direction voulue dans le plan (x, z), longueur 0..1
var sprint: bool = false
var jockey: bool = false             ## defendre face au porteur
var shield: bool = false             ## proteger le ballon
var slow: bool = false               ## conduite de balle serree
var face: Vector2 = Vector2.ZERO     ## orientation imposee ; zero = automatique
var action: MT.Act = MT.Act.NONE     ## vaut une action pendant UN seul pas
var aim: Vector2 = Vector2.ZERO      ## direction visee (x, z)
var power: float = 0.5               ## 0..1
var target_id: int = -1              ## receveur choisi par l'IA ; -1 = choix assiste selon aim
var target_pos: Vector3 = Vector3.INF ## point vise precis (IA, gardien) ; INF = non fourni
var skill: MT.Skill = MT.Skill.STEP_OVER
var curve: float = 0.0               ## effet voulu -1..1 (coups francs, tirs enroules)


func clear() -> void:
	move = Vector2.ZERO
	sprint = false
	jockey = false
	shield = false
	slow = false
	face = Vector2.ZERO
	action = MT.Act.NONE
	aim = Vector2.ZERO
	power = 0.5
	target_id = -1
	target_pos = Vector3.INF
	curve = 0.0
