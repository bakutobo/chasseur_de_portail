class_name BallState
extends RefCounted
## Etat du ballon.

const RADIUS := 0.11
const MASS := 0.43

var pos: Vector3 = Vector3(0, RADIUS, 0)
var vel: Vector3 = Vector3.ZERO
var spin: Vector3 = Vector3.ZERO     ## rad/s
var rot: Basis = Basis.IDENTITY      ## orientation visuelle
var owner: int = -1                  ## joueur qui controle le ballon, -1 = libre
var held: bool = false               ## dans les mains (gardien, touche)
var last_touch: int = -1             ## dernier joueur qui l'a touche
var last_touch_team: int = -1
var prev_touch: int = -1             ## avant-dernier joueur (passes decisives)
var last_kick_tick: int = 0
var intended: int = -1               ## receveur prevu de la passe en cours, -1 sinon
