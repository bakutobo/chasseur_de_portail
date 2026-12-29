class_name Pitch
extends RefCounted
## Dimensions du terrain (Loi 1 de l'IFAB), en metres.
## Repere : origine au centre, X = longueur (buts en x = +-52.5), Z = largeur, Y = haut.

const LENGTH := 105.0
const WIDTH := 68.0
const HALF_L := 52.5
const HALF_W := 34.0
const GOAL_WIDTH := 7.32
const GOAL_HALF := 3.66
const GOAL_HEIGHT := 2.44
const GOAL_DEPTH := 2.0
const POST_RADIUS := 0.06
const BOX_DEPTH := 16.5
const BOX_HALF := 20.16
const SIX_DEPTH := 5.5
const SIX_HALF := 9.16
const PENALTY_DIST := 11.0
const CIRCLE_R := 9.15
const CORNER_R := 1.0
const LINE_W := 0.12
## Bande jouable autour du terrain, avant les panneaux publicitaires.
const RUNOFF := 5.0


## Centre de la ligne de but visee par une equipe qui attaque vers dir (+1 ou -1).
static func goal_center(dir: float) -> Vector3:
	return Vector3(HALF_L * dir, 0.0, 0.0)


## Point de penalty du cote dir.
static func penalty_spot(dir: float) -> Vector3:
	return Vector3((HALF_L - PENALTY_DIST) * dir, 0.0, 0.0)


## Vrai si p est dans la surface de reparation du cote dir.
static func in_box(p: Vector3, dir: float) -> bool:
	return absf(p.z) <= BOX_HALF and p.x * dir >= HALF_L - BOX_DEPTH and p.x * dir <= HALF_L


static func in_bounds(p: Vector3) -> bool:
	return absf(p.x) <= HALF_L and absf(p.z) <= HALF_W
