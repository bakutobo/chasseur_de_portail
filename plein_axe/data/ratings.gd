extends RefCounted
## Note générale par poste.

const P := MT.Pos

const GK_W := {"gk_reflexes": 24, "gk_diving": 21, "gk_positioning": 20, "gk_handling": 19, "gk_kicking": 7, "reactions": 7, "composure": 2}
const FB_W := {"pace": 12, "accel": 7, "stamina": 10, "tackling": 12, "sliding": 9, "marking": 10, "interceptions": 11,
	"crossing": 10, "short_pass": 7, "control": 5, "dribbling": 4, "reactions": 7, "positioning": 3}
const CB_W := {"marking": 17, "tackling": 17, "interceptions": 13, "sliding": 9, "heading": 11, "strength": 11, "jump": 4,
	"reactions": 7, "short_pass": 4, "composure": 4, "aggression": 4, "pace": 5}
const WB_W := {"pace": 12, "accel": 8, "stamina": 13, "crossing": 13, "dribbling": 9, "control": 7, "short_pass": 9,
	"tackling": 9, "interceptions": 9, "marking": 6, "reactions": 6}
const CDM_W := {"interceptions": 15, "tackling": 13, "marking": 10, "short_pass": 13, "long_pass": 9, "reactions": 9,
	"strength": 6, "stamina": 8, "control": 7, "vision": 5, "composure": 5}
const CM_W := {"short_pass": 17, "long_pass": 11, "vision": 12, "control": 12, "stamina": 10, "dribbling": 9, "reactions": 9,
	"composure": 6, "interceptions": 6, "long_shots": 5, "tackling": 5}
const CAM_W := {"vision": 17, "short_pass": 16, "control": 15, "dribbling": 14, "reactions": 9, "long_shots": 8,
	"finishing": 7, "composure": 6, "agility": 4, "accel": 4}
const SM_W := {"crossing": 13, "dribbling": 14, "pace": 11, "accel": 9, "stamina": 9, "short_pass": 12, "control": 12,
	"vision": 8, "reactions": 7, "finishing": 5}
const WING_W := {"pace": 14, "accel": 12, "dribbling": 18, "control": 13, "crossing": 10, "finishing": 11, "agility": 8,
	"short_pass": 7, "curve": 3, "reactions": 4}
const CF_W := {"finishing": 15, "control": 14, "dribbling": 14, "short_pass": 11, "vision": 10, "reactions": 10,
	"positioning": 11, "shot_power": 7, "accel": 4, "composure": 4}
const ST_W := {"finishing": 22, "positioning": 15, "reactions": 9, "shot_power": 10, "heading": 9, "control": 9,
	"composure": 7, "pace": 7, "accel": 5, "dribbling": 4, "strength": 3}

const WEIGHTS := {P.GK: GK_W, P.RB: FB_W, P.CB: CB_W, P.LB: FB_W, P.RWB: WB_W, P.LWB: WB_W, P.CDM: CDM_W,
	P.CM: CM_W, P.CAM: CAM_W, P.RM: SM_W, P.LM: SM_W, P.RW: WING_W, P.LW: WING_W, P.CF: CF_W, P.ST: ST_W}

## Postes voisins : malus réduit pour un joueur qui s'y adapte sans les avoir travaillés.
const NEAR := {P.RB: [P.RWB, P.LB, P.CB, P.RM], P.LB: [P.LWB, P.RB, P.CB, P.LM], P.CB: [P.CDM, P.RB, P.LB],
	P.RWB: [P.RB, P.RM, P.LWB], P.LWB: [P.LB, P.LM, P.RWB], P.CDM: [P.CM, P.CB], P.CM: [P.CDM, P.CAM, P.RM, P.LM],
	P.CAM: [P.CM, P.CF, P.RW, P.LW], P.RM: [P.RW, P.LM, P.RWB, P.CM], P.LM: [P.LW, P.RM, P.LWB, P.CM],
	P.RW: [P.RM, P.LW, P.CF, P.ST, P.RWB], P.LW: [P.LM, P.RW, P.CF, P.ST, P.LWB], P.CF: [P.ST, P.CAM, P.RW, P.LW],
	P.ST: [P.CF, P.RW, P.LW]}


static func penalty(p: PlayerData, pos: int) -> int:
	if pos == p.pos:
		return 0
	if pos == P.GK or p.pos == P.GK:
		return 40
	if p.alt_pos.has(pos):
		return 2
	if (NEAR.get(p.pos, []) as Array).has(pos):
		return 6
	return 13


static func raw(attrs: Dictionary, pos: int) -> float:
	var w: Dictionary = WEIGHTS[pos]
	var total := 0.0
	var sum := 0.0
	for k in w:
		var v: int = w[k]
		sum += v * int(attrs.get(k, 50))
		total += v
	return sum / total


static func overall(p: PlayerData, pos := -1) -> int:
	var at: int = p.pos if pos < 0 else pos
	return clampi(roundi(raw(p.attrs, at)) - penalty(p, at), 1, 99)
