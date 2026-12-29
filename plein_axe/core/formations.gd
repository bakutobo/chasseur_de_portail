class_name Formations
extends RefCounted
## Dispositifs. Chaque place : [poste, profondeur 0..1 (0 = son but, 1 = but adverse), largeur -1..1].
## Largeur : -1 = cote gauche de l'equipe quand elle attaque, +1 = cote droit. La place 0 est le gardien.

const P := MT.Pos
const LIST := {
	"4-3-3": [[P.GK, 0.03, 0.0], [P.RB, 0.27, 0.72], [P.CB, 0.2, 0.26], [P.CB, 0.2, -0.26], [P.LB, 0.27, -0.72],
		[P.CDM, 0.38, 0.0], [P.CM, 0.5, 0.36], [P.CM, 0.5, -0.36], [P.RW, 0.7, 0.72], [P.LW, 0.7, -0.72], [P.ST, 0.78, 0.0]],
	"4-4-2": [[P.GK, 0.03, 0.0], [P.RB, 0.26, 0.72], [P.CB, 0.2, 0.26], [P.CB, 0.2, -0.26], [P.LB, 0.26, -0.72],
		[P.RM, 0.52, 0.74], [P.CM, 0.44, 0.24], [P.CM, 0.44, -0.24], [P.LM, 0.52, -0.74], [P.ST, 0.74, 0.2], [P.ST, 0.74, -0.2]],
	"4-2-3-1": [[P.GK, 0.03, 0.0], [P.RB, 0.27, 0.72], [P.CB, 0.2, 0.26], [P.CB, 0.2, -0.26], [P.LB, 0.27, -0.72],
		[P.CDM, 0.39, 0.24], [P.CDM, 0.39, -0.24], [P.RM, 0.6, 0.7], [P.CAM, 0.6, 0.0], [P.LM, 0.6, -0.7], [P.ST, 0.78, 0.0]],
	"4-1-2-1-2": [[P.GK, 0.03, 0.0], [P.RB, 0.28, 0.76], [P.CB, 0.2, 0.26], [P.CB, 0.2, -0.26], [P.LB, 0.28, -0.76],
		[P.CDM, 0.36, 0.0], [P.CM, 0.48, 0.42], [P.CM, 0.48, -0.42], [P.CAM, 0.62, 0.0], [P.ST, 0.76, 0.22], [P.ST, 0.76, -0.22]],
	"3-5-2": [[P.GK, 0.03, 0.0], [P.CB, 0.21, 0.42], [P.CB, 0.18, 0.0], [P.CB, 0.21, -0.42], [P.RWB, 0.46, 0.84],
		[P.CDM, 0.38, 0.0], [P.CM, 0.5, 0.34], [P.CM, 0.5, -0.34], [P.LWB, 0.46, -0.84], [P.ST, 0.75, 0.2], [P.ST, 0.75, -0.2]],
	"3-4-3": [[P.GK, 0.03, 0.0], [P.CB, 0.21, 0.42], [P.CB, 0.18, 0.0], [P.CB, 0.21, -0.42], [P.RM, 0.48, 0.8],
		[P.CM, 0.42, 0.22], [P.CM, 0.42, -0.22], [P.LM, 0.48, -0.8], [P.RW, 0.7, 0.6], [P.LW, 0.7, -0.6], [P.ST, 0.78, 0.0]],
	"5-3-2": [[P.GK, 0.03, 0.0], [P.RWB, 0.3, 0.82], [P.CB, 0.2, 0.42], [P.CB, 0.17, 0.0], [P.CB, 0.2, -0.42], [P.LWB, 0.3, -0.82],
		[P.CM, 0.44, 0.38], [P.CDM, 0.38, 0.0], [P.CM, 0.44, -0.38], [P.ST, 0.7, 0.2], [P.ST, 0.7, -0.2]],
	"4-5-1": [[P.GK, 0.03, 0.0], [P.RB, 0.25, 0.72], [P.CB, 0.19, 0.26], [P.CB, 0.19, -0.26], [P.LB, 0.25, -0.72],
		[P.RM, 0.52, 0.76], [P.CM, 0.46, 0.34], [P.CDM, 0.38, 0.0], [P.CM, 0.46, -0.34], [P.LM, 0.52, -0.76], [P.ST, 0.74, 0.0]],
}


static func roles(formation: String) -> Array[int]:
	var out: Array[int] = []
	for s in LIST.get(formation, LIST["4-3-3"]):
		out.append(s[0])
	return out


## Position de base sur le terrain pour une place, selon le sens d'attaque.
static func base_pos(formation: String, slot: int, attack_dir: float) -> Vector3:
	var s: Array = LIST.get(formation, LIST["4-3-3"])[slot]
	var x: float = (float(s[1]) * 2.0 - 1.0) * Pitch.HALF_L * attack_dir
	var z: float = float(s[2]) * Pitch.HALF_W * attack_dir
	return Vector3(x, 0.0, z)
