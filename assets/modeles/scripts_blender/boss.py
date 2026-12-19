"""Le premier boss : le Chevalier du Neant (donjon 1, Ville en ruine).

Un chevalier de 2,7 m en armure sombre. Dans sa poitrine, un coeur de neant
brille a travers une fente. Il tient une grande epee dans la main droite.

C'est une creature originale : elle ne copie aucun personnage existant.

Il est fabrique exactement comme les creatures (lire le debut de monstres.py) :
memes reperes, memes outils, memes noms d'os. Trois choses en plus :
- une cape, avec deux os (Cape1, Cape2) qui la laissent trainer derriere lui ;
- son epee fait partie du modele : elle suit l'os de la main droite (MainD) ;
- pour poser ses pieds au sol, on ne regarde que ses jambes (sinon la pointe
  de l'epee, quand elle descend, souleverait tout le corps).

L'epee au repos pointe droit devant (-Y). Dans les animations, on dit
seulement vers ou regarde sa pointe (voir animations_boss.py).

Pour le refaire :

    blender -b --python assets/modeles/scripts_blender/generer_monstres.py -- chevalier_neant
"""

import math

from mathutils import Vector

import monstres
import outils_modele as om
from monstres import HAUT, _collecteur, _os_des_membres, membre, pic, rotule
from outils_modele import S, loft

V = Vector

CHEVALIER_BRAS = {"epaule": (0.52, -0.02, 2.12), "coude": (0.66, 0.00, 1.66),
                  "poignet": (0.66, -0.14, 1.24), "bout": (0.66, -0.22, 1.04)}
CHEVALIER_JAMBES = {"hanche": (0.21, 0.0, 1.26), "genou": (0.23, -0.06, 0.70),
                    "cheville": (0.23, 0.02, 0.15), "orteil": (0.23, -0.30, 0.06)}

# La main droite tient l'epee ici. La lame part vers l'avant (-Y).
PRISE = V((-0.66, -0.18, 1.14))
LONGUEUR_LAME: float = 2.25

# Une lame a deux tranchants, vue en coupe : un losange.
COUPE_LAME = [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)]

ORDRE = ["Racine", "Bassin", "Colonne", "Torse", "Cou", "Tete", "Cape1", "Cape2",
         "BrasG", "AvantBrasG", "MainG", "BrasD", "AvantBrasD", "MainD",
         "CuisseG", "TibiaG", "PiedG", "CuisseD", "TibiaD", "PiedD"]

# Les os qui servent a poser le chevalier sur le sol : ses jambes seulement.
OS_DU_SOL = ["CuisseG", "TibiaG", "PiedG", "CuisseD", "TibiaD", "PiedD"]

# Les regles des creatures, plus la cape et l'epee.
REGLES: dict = dict(monstres.REGLES)
REGLES["Cape"] = ["Torse", "Cape1", "Cape2"]
for _nom in ("EpeeLame", "EpeeRune", "EpeeGarde", "EpeeGemme", "EpeePoignee", "EpeePommeau"):
    REGLES[_nom] = ["MainS"]


def os_chevalier_neant() -> list:
    return [
        ("Racine", None, V((0, 0, 0)), V((0, 0, 0.3))),
        ("Bassin", "Racine", V((0, 0, 1.26)), V((0, 0, 1.42))),
        ("Colonne", "Bassin", V((0, 0, 1.42)), V((0, -0.02, 1.78))),
        ("Torse", "Colonne", V((0, -0.02, 1.78)), V((0, -0.03, 2.18))),
        ("Cou", "Torse", V((0, -0.03, 2.18)), V((0, -0.04, 2.32))),
        ("Tete", "Cou", V((0, -0.04, 2.32)), V((0, -0.04, 2.66))),
        ("Cape1", "Torse", V((0, 0.24, 2.14)), V((0, 0.34, 1.35))),
        ("Cape2", "Cape1", V((0, 0.34, 1.35)), V((0, 0.42, 0.45))),
    ] + _os_des_membres(CHEVALIER_BRAS, CHEVALIER_JAMBES)


def _epee(A, acier, lueur, sombre, plaque) -> None:
    """La grande epee, couchee vers l'avant a partir de la main droite."""
    x, y0, z = PRISE
    garde_y = y0 - 0.26          # la garde est juste devant la main
    lame, rune = [], []
    for k in (0.0, 0.04, 0.2, 0.4, 0.6, 0.78, 0.88, 0.95, 1.0):
        y = garde_y - 0.04 - LONGUEUR_LAME * k
        if k < 0.04:
            demi = 0.085
        elif k <= 0.78:
            demi = 0.115 + 0.02 * math.sin(math.pi * k)      # un peu plus large au milieu
        else:
            demi = max(0.004, 0.125 * (1.0 - ((k - 0.78) / 0.22) ** 1.4))
        epaisseur = 0.028 - 0.012 * k if k < 1.0 else 0.003
        lame.append(S((x, y, z), epaisseur, demi))
        if 0.04 <= k <= 0.88:
            rune.append(S((x, y, z), epaisseur * 1.12, demi * 0.16))
    A(loft("EpeeLame", lame, acier, subdiv=0, ref=HAUT, profil=COUPE_LAME, lisse=False))
    A(loft("EpeeRune", rune, lueur, subdiv=0, ref=HAUT, profil=COUPE_LAME, lisse=False))
    # La garde : une barre en travers, deux pointes, une gemme au milieu.
    A(om.boite("EpeeGarde", (x, garde_y, z), (0.075, 0.075, 0.56), plaque, biseau=0.015))
    for sens in (1, -1):
        A(pic("EpeeGarde", (x, garde_y, z + sens * 0.26), (x, garde_y - 0.16, z + sens * 0.40),
              0.045, plaque, seg=5))
    A(om.sphere("EpeeGemme", (x, garde_y, z), (0.062, 0.06, 0.062), lueur, seg=10, anneaux=8))
    A(membre("EpeePoignee", (x, garde_y + 0.03, z), (x, y0 + 0.40, z), 0.036, 0.032, sombre,
             1.0, seg=8))
    A(om.sphere("EpeePommeau", (x, y0 + 0.43, z), (0.062, 0.062, 0.062), plaque, seg=10, anneaux=8))


def construire_chevalier_neant() -> list:
    om.utiliser_collection("ChevalierNeant")
    m = om.materiau
    armure = m("ChevalierArmure", "#2d2944", 0.6, metal=0.4)
    plaque = m("ChevalierPlaque", "#565079", 0.45, metal=0.5)
    sombre = m("ChevalierSombre", "#14121d", 0.9)
    lueur = m("ChevalierLueur", "#a970ff", 0.3, lueur="#9d5cff", force_lueur=6.0)
    cape = m("ChevalierCape", "#451046", 0.9)
    acier = m("ChevalierAcier", "#b9b4dc", 0.3, metal=0.8)
    pieces, A = _collecteur()

    # --- Le tronc : une cuirasse large aux epaules, etroite a la taille. ---
    A(loft("Bassin", [
        S((0, 0.0, 1.10), 0.10, 0.09),
        S((0, 0.0, 1.16), 0.27, 0.19, 0.20, n=2.5),
        S((0, 0.0, 1.30), 0.29, 0.20, 0.21, n=2.5),
        S((0, 0.0, 1.42), 0.26, 0.18, 0.19, n=2.5),
        S((0, 0.0, 1.47), 0.14, 0.11),
    ], sombre, seg=14))
    A(om.tore("Ceinture", (0, 0.0, 1.40), 0.255, 0.04, plaque, echelle=(1.0, 0.74, 1.0),
              seg=16, seg_tube=6))
    A(om.sphere("Ceinture", (0, -0.20, 1.40), (0.07, 0.03, 0.07), lueur, seg=8, anneaux=6))
    # Les tassettes : des plaques qui pendent de la ceinture, devant et sur les cotes.
    for x_plaque, y_plaque, tourne in ((0.0, -0.20, 0), (0.24, -0.09, 38), (-0.24, -0.09, -38)):
        A(om.boite("Pagne", (x_plaque, y_plaque, 1.20), (0.20, 0.035, 0.34), plaque, biseau=0.012,
                   rot=om.rot("Z", tourne)))
    A(loft("Torse", [
        S((0, 0.00, 1.38), 0.23, 0.17, 0.18),
        S((0, -0.01, 1.54), 0.29, 0.21, 0.22, n=2.4),
        S((0, -0.02, 1.78), 0.40, 0.27, 0.28, n=2.4),
        S((0, -0.03, 2.02), 0.49, 0.30, 0.31, n=2.5),
        S((0, -0.03, 2.18), 0.45, 0.26, 0.29, n=2.5),
        S((0, -0.03, 2.27), 0.25, 0.18, 0.21, n=2.2),
        S((0, -0.03, 2.31), 0.09, 0.08),
    ], armure, seg=16))
    # Le coeur de neant : une lumiere dans une fente de la cuirasse.
    A(om.sphere("Coeur", (0, -0.30, 1.98), (0.085, 0.05, 0.15), lueur, seg=10, anneaux=8))
    for cote in (1, -1):
        A(om.boite("Torse", (cote * 0.15, -0.315, 1.98), (0.14, 0.05, 0.36), plaque, biseau=0.015,
                   rot=om.rot("Y", cote * -14)))
        A(om.sphere("Fissure", (cote * 0.24, -0.285, 1.72), (0.10, 0.02, 0.016), lueur,
                    seg=8, anneaux=4, rot=om.rot("Y", cote * 28)))
    for z, largeur in ((1.60, 0.21), (1.47, 0.18)):
        A(om.boite("Torse", (0, -0.225 + (1.78 - z) * 0.12, z), (largeur * 2, 0.06, 0.11), plaque,
                   biseau=0.015))

    # --- La cape : elle part des epaules et tombe en lambeaux. ---
    A(loft("Cape", [
        S((0, 0.06, 0.40), 0.52, 0.2, 0.46, arc=(192, 348), zig=0.16),
        S((0, 0.06, 0.80), 0.50, 0.2, 0.42, arc=(194, 346)),
        S((0, 0.05, 1.30), 0.47, 0.2, 0.38, arc=(196, 344)),
        S((0, 0.03, 1.80), 0.48, 0.2, 0.36, arc=(198, 342)),
        S((0, 0.01, 2.10), 0.47, 0.2, 0.34, arc=(200, 340)),
        S((0, 0.00, 2.24), 0.36, 0.2, 0.30, arc=(204, 336)),
    ], cape, seg=20, subdiv=1, epaisseur=0.014))

    # --- Le casque : une visiere en T qui brille, deux cornes, une crete. ---
    A(membre("Cou", (0, -0.03, 2.22), (0, -0.04, 2.36), 0.11, 0.10, sombre, 1.0, seg=10))
    A(om.tore("Col", (0, -0.03, 2.27), 0.17, 0.045, plaque, echelle=(1.0, 0.9, 1.0),
              seg=14, seg_tube=6))
    A(om.sphere("Crane", (0, -0.03, 2.49), (0.175, 0.20, 0.21), armure, seg=14, anneaux=12))
    A(loft("Masque", [
        S((0, -0.10, 2.36), 0.15, 0.11),
        S((0, -0.16, 2.44), 0.165, 0.10),
        S((0, -0.17, 2.54), 0.16, 0.085),
        S((0, -0.12, 2.64), 0.11, 0.07),
    ], plaque, seg=10, arc=(10, 170), epaisseur=0.03, subdiv=0))
    A(om.sphere("Visiere", (0, -0.262, 2.515), (0.105, 0.02, 0.02), lueur, seg=10, anneaux=4))
    A(om.sphere("Visiere", (0, -0.262, 2.44), (0.02, 0.02, 0.075), lueur, seg=6, anneaux=6))
    A(pic("Crete", (0, -0.08, 2.64), (0, 0.16, 2.90), 0.085, plaque, courbe=(0, -0.05, 0.05),
          seg=6))
    for cote in (1, -1):
        A(pic("Corne", (cote * 0.15, -0.02, 2.58), (cote * 0.26, -0.20, 3.00), 0.055, sombre,
              courbe=(cote * 0.12, 0.10, 0.0)))

    # --- Les membres, des deux cotes. ---
    for cote in (1, -1):
        def p(point):
            return V((cote * point[0], point[1], point[2]))
        b, j = CHEVALIER_BRAS, CHEVALIER_JAMBES
        A(om.sphere("Epauliere", p((0.54, -0.02, 2.20)), (0.27, 0.25, 0.20), plaque, seg=12, anneaux=8))
        A(om.sphere("Epauliere", p((0.62, -0.02, 2.06)), (0.22, 0.22, 0.16), armure, seg=12, anneaux=8))
        A(pic("PicEpaule", p((0.60, -0.02, 2.32)), p((0.86, 0.02, 2.62)), 0.075, sombre,
              courbe=(0.0, 0.0, 0.06), seg=6))
        A(membre("Bras", p(b["epaule"]), p(b["coude"]), 0.125, 0.105, armure, 1.12, seg=12))
        A(rotule("Bras", p(b["coude"]), 0.115, plaque))
        A(membre("AvantBras", p(b["coude"]), p(b["poignet"]), 0.105, 0.125, armure, 1.15, seg=12))
        A(om.tore("Bracelet", p((0.66, -0.07, 1.44)), 0.128, 0.018, lueur, rot=om.rot("X", 18),
                  seg=14, seg_tube=5))
        A(om.tore("Bracelet", p((0.66, -0.12, 1.29)), 0.14, 0.03, plaque, rot=om.rot("X", 18),
                  seg=14, seg_tube=6))
        A(om.sphere("Poing", p((0.66, -0.18, 1.14)), (0.115, 0.12, 0.125), sombre, seg=12, anneaux=8))
        A(om.boite("Phalange", p((0.66, -0.25, 1.14)), (0.20, 0.08, 0.17), plaque, biseau=0.02))

        A(membre("Cuisse", p(j["hanche"]), p(j["genou"]), 0.165, 0.125, armure, 1.12, seg=12))
        A(rotule("Tibia", p(j["genou"]), 0.135, plaque))
        A(pic("Tibia", p((0.23, -0.16, 0.72)), p((0.23, -0.27, 0.90)), 0.06, plaque, seg=5))
        A(membre("Tibia", p(j["genou"]), p(j["cheville"]), 0.125, 0.10, armure, 1.15, seg=12))
        A(om.boite("Tibia", p((0.23, -0.13, 0.44)), (0.17, 0.06, 0.34), plaque, biseau=0.02))
        A(loft("Pied", [
            S(p((0.23, 0.14, 0.09)), 0.07, 0.06),
            S(p((0.23, 0.07, 0.10)), 0.125, 0.09, 0.09, n=3.0),
            S(p((0.23, -0.12, 0.09)), 0.14, 0.085, 0.085, n=3.0),
            S(p((0.23, -0.28, 0.07)), 0.12, 0.06, 0.06, n=3.0),
            S(p((0.23, -0.36, 0.05)), 0.04, 0.03, 0.035),
        ], sombre, seg=12, ref=HAUT))

    _epee(A, acier, lueur, sombre, plaque)
    return pieces


CREATURES: dict = {
    "chevalier_neant": {
        "construire": construire_chevalier_neant, "os": os_chevalier_neant, "ordre": ORDRE,
        "hauteur": 3.0, "contour": 0.007, "regles": REGLES, "os_du_sol": OS_DU_SOL,
        # Les animations dont on photographie les poses.
        "images": ["marche-loop", "preparation", "attaque", "combo_3", "saut", "rugissement",
                   "genoux-loop", "mort"],
    },
}
