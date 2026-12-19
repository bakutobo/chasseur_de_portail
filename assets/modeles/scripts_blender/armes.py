"""Les 4 armes du heros : gantelets (les poings), dague, katana, lance.

Regles communes aux armes tenues en main (dague, katana, lance) :
- L'origine (le point 0, 0, 0) est la ou la main tient l'arme.
- La pointe est vers le haut (+Z dans Blender, donc +Y dans Godot).
- Le tranchant regarde vers -Y dans Blender (donc +Z dans Godot).
Comme ca, dans Godot, on accroche l'arme a la main sans calcul.

Les longueurs suivent les portees du cahier des charges : la dague est la plus
courte, la lance la plus longue.
"""

import math

from mathutils import Matrix, Vector

import outils_modele as om
from heros import ANGLE_BRAS, LONGUEUR_BRAS, repere_bras
from outils_modele import S, loft

V = Vector

# Formes de lame, vues en coupe. Chaque point est (epaisseur, largeur).
# Katana : un seul tranchant (en haut de la liste), un dos plat.
COUPE_KATANA = [(0.0, 1.0), (0.62, 0.50), (1.0, -0.25), (0.85, -1.0),
                (-0.85, -1.0), (-1.0, -0.25), (-0.62, 0.50)]
# Dague et lance : deux tranchants, un plat au milieu.
COUPE_DOUBLE = [(0.0, 1.0), (1.0, 0.36), (1.0, -0.36), (0.0, -1.0),
                (-1.0, -0.36), (-1.0, 0.36)]
COUPE_RUNE = [(1.0, 1.0), (1.0, -1.0), (-1.0, -1.0), (-1.0, 1.0)]


def palette() -> dict:
    m = om.materiau
    return {
        "acier": m("Acier", "#aeb8d6", 0.28, metal=1.0),
        "tranchant": m("Tranchant", "#eef2ff", 0.18, metal=1.0),
        "metal_sombre": m("MetalSombre", "#3b4059", 0.4, metal=0.9),
        "or": m("OrPale", "#c9a86a", 0.35, metal=1.0),
        "poignee": m("Poignee", "#1d1e2b", 0.75),
        "tresse": m("Tresse", "#5a3aa6", 0.8),
        "bois": m("BoisSombre", "#2c2533", 0.7),
        "tissu": m("TissuViolet", "#4a2f8a", 0.85),
        "rune_bleue": m("RuneBleue", "#1a6fd6", 0.4, lueur="#38b6ff", force_lueur=5.0),
        "rune_violette": m("RuneViolette", "#6a35d6", 0.4, lueur="#a06bff",
                           force_lueur=5.0),
    }


# ---------------------------------------------------------------- katana

def construire_katana() -> list:
    om.utiliser_collection("Katana")
    M = palette()
    p = []
    base, longueur = 0.150, 0.800

    def dos(z: float) -> float:
        """La courbure : la lame part doucement vers l'arriere."""
        k = max(0.0, (z - base) / longueur)
        return 0.050 * k * k

    lame, rune = [], []
    for k in (0.0, 0.12, 0.25, 0.38, 0.5, 0.62, 0.74, 0.84, 0.90, 0.94, 0.975, 1.0):
        z = base + longueur * k
        if k <= 0.90:
            demi = 0.0170 - 0.0035 * k
        else:   # la pointe : le tranchant remonte vers le dos
            demi = max(0.0008, 0.01385 * (1.0 - ((k - 0.90) / 0.10) ** 1.6))
        y = dos(z) + (0.0170 - demi)     # le dos reste une ligne continue
        ep = 0.0036 - 0.0012 * k if k < 1.0 else 0.0006
        lame.append(S((0, y, z), ep, demi))
        if 0.06 <= k <= 0.84:
            rune.append(S((0, y + demi * 0.50, z), ep * 1.12, demi * 0.13))
    p.append(loft("KatanaLame", lame, [M["acier"], M["tranchant"]], subdiv=0,
                  profil=COUPE_KATANA, lisse=False, mats_profil={0: 1, 6: 1}))
    p.append(loft("KatanaRune", rune, M["rune_bleue"], subdiv=0,
                  profil=COUPE_RUNE, lisse=False))

    # Habaki : la bague a la base de la lame
    p.append(om.boite("KatanaBague", (0, 0.0, base + 0.012), (0.011, 0.037, 0.030),
                      M["or"], biseau=0.002))
    # Tsuba : la garde
    p.append(om.cylindre("KatanaGarde", (0, 0, base - 0.008), 0.043, 0.009,
                         M["metal_sombre"], seg=8, echelle=(0.9, 1.15, 1.0),
                         rot=om.rot("Z", 22.5)))
    p.append(om.tore("KatanaGardeLueur", (0, 0, base - 0.008), 0.031, 0.0035,
                     M["rune_bleue"], echelle=(0.9, 1.15, 1.9)))
    # Tsuka : la poignee et sa tresse croisee
    p.append(loft("KatanaPoignee", [
        S((0, 0, -0.150), 0.0125, 0.0165, n=2.6),
        S((0, 0, -0.050), 0.0130, 0.0170, n=2.6),
        S((0, 0, 0.060), 0.0135, 0.0175, n=2.6),
        S((0, 0, base - 0.012), 0.0130, 0.0175, n=2.6),
    ], M["poignee"], seg=12, subdiv=0))
    for i in range(9):
        z = -0.128 + i * 0.031
        p.append(om.tore("KatanaTresse", (0, 0, z), 0.0158, 0.0030, M["tresse"],
                         rot=om.rot("X", 24 if i % 2 == 0 else -24),
                         echelle=(0.88, 1.13, 1.0), seg=14, seg_tube=6))
    p.append(loft("KatanaPommeau", [
        S((0, 0, -0.172), 0.006, 0.008), S((0, 0, -0.166), 0.0150, 0.0190, n=2.6),
        S((0, 0, -0.148), 0.0150, 0.0190, n=2.6), S((0, 0, -0.146), 0.012, 0.016),
    ], M["or"], seg=12, subdiv=0))
    return p


# ----------------------------------------------------------------- dague

def construire_dague() -> list:
    om.utiliser_collection("Dague")
    M = palette()
    p = []
    lame, rune = [], []
    for z, demi, ep, y in ((0.070, 0.0150, 0.0042, 0.0), (0.100, 0.0205, 0.0044, 0.0),
                           (0.160, 0.0190, 0.0040, 0.001), (0.220, 0.0160, 0.0034, 0.003),
                           (0.275, 0.0105, 0.0026, 0.006), (0.310, 0.0050, 0.0016, 0.009),
                           (0.330, 0.0008, 0.0005, 0.011)):
        lame.append(S((0, y, z), ep, demi))
        if 0.09 <= z <= 0.28:
            rune.append(S((0, y, z), ep * 1.10, demi * 0.16))
    p.append(loft("DagueLame", lame, [M["acier"], M["tranchant"]], subdiv=0,
                  profil=COUPE_DOUBLE, lisse=False,
                  mats_profil={0: 1, 2: 1, 3: 1, 5: 1}))
    p.append(loft("DagueRune", rune, M["rune_violette"], subdiv=0,
                  profil=COUPE_RUNE, lisse=False))
    # Garde en croissant, pointes vers la lame
    p.append(loft("DagueGarde", [
        S((0, -0.050, 0.088), 0.004, 0.004), S((0, -0.040, 0.074), 0.008, 0.007),
        S((0, -0.020, 0.064), 0.010, 0.009), S((0, 0.000, 0.061), 0.011, 0.010),
        S((0, 0.020, 0.064), 0.010, 0.009), S((0, 0.040, 0.074), 0.008, 0.007),
        S((0, 0.050, 0.088), 0.004, 0.004),
    ], M["metal_sombre"], seg=8, subdiv=1, ref=(0, 0, 1)))
    p.append(om.sphere("DagueGemme", (0, 0, 0.063), (0.0135, 0.008, 0.008),
                       M["rune_violette"], seg=10, anneaux=6))
    p.append(loft("DaguePoignee", [
        S((0, 0, -0.058), 0.0100, 0.0125, n=2.5), S((0, 0, -0.020), 0.0118, 0.0145, n=2.5),
        S((0, 0, 0.025), 0.0112, 0.0140, n=2.5), S((0, 0, 0.056), 0.0100, 0.0125, n=2.5),
    ], M["poignee"], seg=12, subdiv=1))
    for i in range(5):
        p.append(om.tore("DagueTresse", (0, 0, -0.044 + i * 0.022), 0.0128, 0.0024,
                         M["tresse"], echelle=(0.9, 1.1, 1.0), seg=14, seg_tube=6))
    # Pommeau en anneau (pour y passer un doigt ou une corde)
    p.append(om.tore("DaguePommeau", (0, 0, -0.080), 0.0180, 0.0052, M["or"],
                     rot=om.rot("Y", 90), seg=18, seg_tube=8))
    return p


# ----------------------------------------------------------------- lance

def construire_lance() -> list:
    om.utiliser_collection("Lance")
    M = palette()
    p = []
    p.append(loft("LanceHampe", [
        S((0, 0, -1.000), 0.0165), S((0, 0, -0.300), 0.0175),
        S((0, 0, 0.300), 0.0175), S((0, 0, 1.100), 0.0160),
    ], M["bois"], seg=10, subdiv=0))
    # Talon pointu, en bas
    p.append(loft("LanceTalon", [
        S((0, 0, -1.120), 0.002), S((0, 0, -1.040), 0.0170),
        S((0, 0, -1.010), 0.0230), S((0, 0, -0.960), 0.0200), S((0, 0, -0.950), 0.0165),
    ], M["acier"], seg=8, subdiv=0, lisse=False))
    # Zone de prise en main
    p.append(loft("LancePrise", [
        S((0, 0, -0.260), 0.0178), S((0, 0, -0.250), 0.0205),
        S((0, 0, 0.250), 0.0205), S((0, 0, 0.260), 0.0178),
    ], M["poignee"], seg=10, subdiv=0))
    for i in range(11):
        p.append(om.tore("LanceTresse", (0, 0, -0.225 + i * 0.045), 0.0208, 0.0030,
                         M["tresse"], rot=om.rot("X", 20 if i % 2 == 0 else -20),
                         seg=14, seg_tube=6))
    # Douille : la piece de metal qui tient le fer
    p.append(loft("LanceDouille", [
        S((0, 0, 1.060), 0.0165), S((0, 0, 1.070), 0.0250), S((0, 0, 1.120), 0.0265),
        S((0, 0, 1.200), 0.0200), S((0, 0, 1.235), 0.0150),
    ], M["metal_sombre"], seg=8, subdiv=0, lisse=False))
    p.append(om.tore("LanceDouilleLueur", (0, 0, 1.135), 0.0262, 0.0040,
                     M["rune_bleue"], seg=16, seg_tube=6))
    p.append(om.tore("LanceDouilleBague", (0, 0, 1.075), 0.0255, 0.0040, M["or"],
                     seg=16, seg_tube=6))
    # Le fer : une longue lame a deux tranchants
    fer, rune = [], []
    for z, demi, ep in ((1.215, 0.0150, 0.0075), (1.290, 0.0440, 0.0080),
                        (1.380, 0.0400, 0.0070), (1.480, 0.0300, 0.0056),
                        (1.570, 0.0185, 0.0040), (1.635, 0.0085, 0.0024),
                        (1.670, 0.0008, 0.0006)):
        fer.append(S((0, 0, z), ep, demi))
        if 1.27 <= z <= 1.58:
            rune.append(S((0, 0, z), ep * 1.10, demi * 0.15))
    p.append(loft("LanceFer", fer, [M["acier"], M["tranchant"]], subdiv=0,
                  profil=COUPE_DOUBLE, lisse=False,
                  mats_profil={0: 1, 2: 1, 3: 1, 5: 1}))
    p.append(loft("LanceRune", rune, M["rune_bleue"], subdiv=0, profil=COUPE_RUNE,
                  lisse=False))
    # Deux ailes de chaque cote du fer (lance en croix)
    for cote in (1, -1):
        depart = V((0, cote * 0.016, 1.205))
        sens = V((0, cote * 0.80, 0.60)).normalized()
        travers = sens.cross(V((1, 0, 0)))
        aile = [S(depart + sens * (0.150 * k) + V((0, 0, 0.045 * k * k)), ep, demi)
                for k, demi, ep in ((0.0, 0.0120, 0.0060), (0.35, 0.0150, 0.0055),
                                    (0.75, 0.0100, 0.0038), (1.0, 0.0008, 0.0006))]
        p.append(loft("LanceAile", aile, [M["acier"], M["tranchant"]], subdiv=0,
                      profil=COUPE_DOUBLE, lisse=False, ref=travers,
                      mats_profil={0: 1, 2: 1, 3: 1, 5: 1}))
    # Deux rubans accroches sous le fer
    for cote, lon in ((1, 0.30), (-1, 0.22)):
        ruban = []
        for k in (0.0, 0.25, 0.5, 0.75, 1.0):
            centre = V((cote * (0.024 + 0.050 * k), 0.012 * math.sin(k * 5.0),
                        1.060 - lon * k))
            ruban.append(S(centre, 0.0025, 0.016 * (1.0 - 0.45 * k)))
        p.append(loft("LanceRuban", ruban, M["tissu"], seg=6, subdiv=1))
    return p


# ------------------------------------------------------------- gantelets

def _un_gantelet(cote: float, M: dict) -> list:
    """Un gantelet, fabrique a plat : le poignet est au point 0, les doigts
    partent vers +X (main gauche) ou -X (main droite), la paume vers le bas."""
    p = []
    epaule = V((-cote * LONGUEUR_BRAS, 0.0, 0.0))
    P, d, paume = repere_bras(cote, 0.0, epaule)
    L = LONGUEUR_BRAS
    p.append(loft("GanteletAvantBras", [
        S(P(L - 0.215), 0.066, 0.063), S(P(L - 0.205), 0.072, 0.069),
        S(P(L - 0.190), 0.070, 0.067), S(P(L - 0.040), 0.059, 0.056),
        S(P(L - 0.022), 0.063, 0.060), S(P(L - 0.006), 0.060, 0.057),
    ], M["metal_sombre"], seg=12, subdiv=1))
    p.append(loft("GanteletBordure", [
        S(P(L - 0.218), 0.073, 0.070), S(P(L - 0.200), 0.074, 0.071),
    ], M["or"], seg=12, subdiv=0))
    # Trois lames de lumiere sur le dessus de l'avant-bras
    for avant in (-0.030, 0.0, 0.030):
        haut = math.sqrt(max(0.0, 1.0 - (avant / 0.066) ** 2))
        p.append(loft("GanteletRune", [
            S(P(L - 0.175, avant, -0.0690 * haut), 0.0045, 0.0060),
            S(P(L - 0.060, avant, -0.0595 * haut), 0.0045, 0.0050),
        ], M["rune_bleue"], seg=6, subdiv=0))
    # Plaque sur le dos de la main
    p.append(om.sphere("GanteletDosMain", P(L + 0.052) - paume * 0.004,
                       (0.052, 0.050, 0.030), M["metal_sombre"], seg=14, anneaux=8,
                       garder=lambda q: q.z > -0.004, epaisseur=0.008))
    p.append(om.sphere("GanteletGemme", P(L + 0.050) - paume * 0.032,
                       (0.016, 0.016, 0.008), M["rune_bleue"], seg=10, anneaux=6))
    # Plaque des phalanges et ses quatre pointes
    p.append(om.boite("GanteletPhalanges", P(L + 0.104) - paume * 0.012,
                      (0.034, 0.096, 0.034), M["acier"], biseau=0.007))
    for avant in (-0.033, -0.011, 0.011, 0.033):
        socle = P(L + 0.108, avant) - paume * 0.026
        sens = (d * 0.75 - paume * 0.65).normalized()
        p.append(loft("GanteletPointe", [
            S(socle, 0.0095), S(socle + sens * 0.012, 0.0085),
            S(socle + sens * 0.034, 0.0008),
        ], M["rune_bleue"], seg=6, subdiv=0, lisse=False))
    return p


def construire_gantelets() -> dict:
    """Renvoie {"GanteletGauche": pieces, "GanteletDroit": pieces}."""
    om.utiliser_collection("Gantelets")
    M = palette()
    return {"GanteletGauche": _un_gantelet(1, M), "GanteletDroit": _un_gantelet(-1, M)}


def place_gantelet(cote: float, angle_bras: float = ANGLE_BRAS) -> Matrix:
    """Ou poser un gantelet pour qu'il tombe pile sur le poignet du heros."""
    P, d, paume = repere_bras(cote, angle_bras)
    return (Matrix.Translation(P(LONGUEUR_BRAS))
            @ Matrix.Rotation(math.radians(cote * angle_bras), 4, "Y"))
