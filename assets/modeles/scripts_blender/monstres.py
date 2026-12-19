"""Les 4 creatures de base, fabriquees piece par piece comme le heros.

    Rodeur        la creature de base : voutee, longs bras, masque d'os
    Ombre rapide  fine et noire, deux lames a la place des mains
    Colosse       3 metres de roche, des poings enormes, un coeur qui brille
    Mage du neant une robe qui flotte, un visage vide, un halo

Ce sont des creatures originales : elles ne copient aucun personnage existant.

Meme reperes que le heros (voir heros.py) : Z monte, les pieds sont a Z = 0,
la creature regarde vers -Y, sa gauche est du cote +X, 1 unite = 1 metre.

Chaque creature a trois choses, rangees dans `CREATURES` tout en bas :
- `construire` : la fonction qui fabrique ses pieces ;
- `os`         : la liste de ses os (nom, parent, debut, fin) ;
- `ordre`      : le nom des os, du parent aux enfants.

Les quatre squelettes portent les MEMES noms d'os (Bassin, Torse, BrasG...).
Seules les positions changent. Les animations peuvent donc s'ecrire de la meme
facon pour toutes (voir animations_monstres.py).

Pour changer une proportion ou une couleur : on change un chiffre ici, puis on
relance generer_monstres.py.
"""

import math

from mathutils import Vector

import outils_modele as om
from outils_modele import S, loft

V = Vector
HAUT = (0.0, 0.0, 1.0)


# --------------------------------------------------------------------------
# Petits outils communs
# --------------------------------------------------------------------------

def membre(nom: str, a, b, ra: float, rb: float, mat, gonfle: float = 1.15,
           seg: int = 10, subdiv: int = 1, aplati: float = 1.0):
    """Un morceau de bras ou de jambe entre deux points a et b.

    ra, rb : le rayon au debut et a la fin. gonfle : le muscle au milieu
    (1 = tout droit, 1.3 = bien bombe). aplati : 1 = rond, 0.6 = ecrase.
    """
    a, b = V(a), V(b)
    tranches = []
    for t, f in ((0.0, 0.8), (0.08, 1.0), (0.35, 1.0), (0.65, 1.0), (0.92, 1.0), (1.0, 0.8)):
        r = (ra + (rb - ra) * t) * (1.0 + (gonfle - 1.0) * math.sin(math.pi * t)) * f
        tranches.append(S(a.lerp(b, t), r, r * aplati))
    return loft(nom, tranches, mat, seg=seg, subdiv=subdiv)


def pic(nom: str, base, pointe, rayon: float, mat, courbe=(0.0, 0.0, 0.0),
        seg: int = 6, aplati: float = 1.0):
    """Une pointe (griffe, corne, epine, cristal). `courbe` decale le milieu
    pour la recourber."""
    base, pointe = V(base), V(pointe)
    milieu = base.lerp(pointe, 0.5) + V(courbe)
    return loft(nom, [
        S(base, rayon, rayon * aplati),
        S(milieu, rayon * 0.6, rayon * 0.6 * aplati),
        S(pointe, rayon * 0.05),
    ], mat, seg=seg, subdiv=0)


def rotule(nom: str, centre, rayon: float, mat):
    """Une boule a une articulation (coude, genou) : elle cache le pli."""
    return om.sphere(nom, centre, (rayon, rayon, rayon), mat, seg=10, anneaux=8)


def _collecteur():
    """Renvoie (liste, fonction A) : A(objet) range l'objet dans la liste."""
    pieces = []

    def A(objet):
        pieces.append(objet)
        return objet

    return pieces, A


def _os_des_membres(epaules: dict, hanches: dict | None) -> list:
    """Les os des bras (et des jambes) des deux cotes.

    epaules = {"epaule": (x, y, z), "coude": ..., "poignet": ..., "bout": ...}
    donne pour le cote GAUCHE (x > 0). Le cote droit est le miroir.
    """
    os_ = []
    for cote, lettre in ((1, "G"), (-1, "D")):
        def m(point):
            return V((cote * point[0], point[1], point[2]))
        os_ += [
            ("Bras" + lettre, "Torse", m(epaules["epaule"]), m(epaules["coude"])),
            ("AvantBras" + lettre, "Bras" + lettre, m(epaules["coude"]), m(epaules["poignet"])),
            ("Main" + lettre, "AvantBras" + lettre, m(epaules["poignet"]), m(epaules["bout"])),
        ]
        if hanches is not None:
            os_ += [
                ("Cuisse" + lettre, "Bassin", m(hanches["hanche"]), m(hanches["genou"])),
                ("Tibia" + lettre, "Cuisse" + lettre, m(hanches["genou"]), m(hanches["cheville"])),
                ("Pied" + lettre, "Tibia" + lettre, m(hanches["cheville"]), m(hanches["orteil"])),
            ]
    return os_


ORDRE_A_JAMBES = ["Racine", "Bassin", "Colonne", "Torse", "Cou", "Tete",
                  "BrasG", "AvantBrasG", "MainG", "BrasD", "AvantBrasD", "MainD",
                  "CuisseG", "TibiaG", "PiedG", "CuisseD", "TibiaD", "PiedD"]
ORDRE_FLOTTANT = ["Racine", "Bassin", "Robe1", "Robe2", "Colonne", "Torse", "Cou", "Tete",
                  "BrasG", "AvantBrasG", "MainG", "BrasD", "AvantBrasD", "MainD"]

# Quelle piece suit quel os (meme principe que REGLES dans squelette.py).
# "S" a la fin est remplace par G ou D selon le cote de la piece.
REGLES: dict = {}
for _noms, _os in (
    (("Crane", "Masque", "Oeil", "Machoire", "Dent", "Corne", "Visiere", "Capuche",
      "PointeCapuche", "Vide", "Halo", "Eclat", "Crete"), ["Tete"]),
    (("Cou",), ["Torse", "Cou", "Tete"]),
    (("Col",), ["Torse", "Cou"]),
    (("Bassin", "Pagne", "Ceinture"), ["Bassin", "Colonne"]),
    (("Torse", "Etole"), ["Bassin", "Colonne", "Torse"]),
    (("Epine", "Coeur", "Fissure", "Cristal", "Lambeau", "Rune"), ["Colonne", "Torse"]),
    (("Epaule", "Epauliere", "PicEpaule"), ["Torse", "BrasS"]),
    (("Bras",), ["BrasS", "AvantBrasS"]),
    (("AvantBras", "Manche", "Bracelet"), ["BrasS", "AvantBrasS", "MainS"]),
    (("Main", "Griffe", "Lame", "Poing", "Phalange", "Doigt", "Orbe"), ["MainS"]),
    (("Cuisse",), ["Bassin", "CuisseS", "TibiaS"]),
    (("Tibia",), ["CuisseS", "TibiaS", "PiedS"]),
    (("Pied", "Ergot"), ["PiedS"]),
    (("Robe",), ["Colonne", "Bassin", "Robe1", "Robe2"]),
):
    for _nom in _noms:
        REGLES[_nom] = _os


# --------------------------------------------------------------------------
# 1. Le Rodeur
# --------------------------------------------------------------------------

RODEUR_BRAS = {"epaule": (0.27, -0.19, 1.30), "coude": (0.38, -0.20, 0.94),
               "poignet": (0.35, -0.34, 0.60), "bout": (0.34, -0.46, 0.37)}
RODEUR_JAMBES = {"hanche": (0.11, 0.0, 0.80), "genou": (0.14, -0.13, 0.46),
                 "cheville": (0.13, 0.03, 0.11), "orteil": (0.13, -0.20, 0.035)}


def os_rodeur() -> list:
    return [
        ("Racine", None, V((0, 0, 0)), V((0, 0, 0.18))),
        ("Bassin", "Racine", V((0, 0, 0.80)), V((0, -0.01, 0.92))),
        ("Colonne", "Bassin", V((0, -0.01, 0.92)), V((0, -0.08, 1.10))),
        ("Torse", "Colonne", V((0, -0.08, 1.10)), V((0, -0.20, 1.32))),
        ("Cou", "Torse", V((0, -0.20, 1.32)), V((0, -0.29, 1.38))),
        ("Tete", "Cou", V((0, -0.29, 1.38)), V((0, -0.56, 1.36))),
    ] + _os_des_membres(RODEUR_BRAS, RODEUR_JAMBES)


def construire_rodeur() -> list:
    om.utiliser_collection("Rodeur")
    m = om.materiau
    peau = m("RodeurPeau", "#2c3150", 0.8)
    ventre = m("RodeurVentre", "#454b73", 0.8)
    os_blanc = m("RodeurOs", "#ddd5c0", 0.6)
    griffe = m("RodeurGriffe", "#13121a", 0.4)
    epine = m("RodeurEpine", "#6a2f86", 0.6, lueur="#8a3fd0", force_lueur=0.6)
    oeil = m("RodeurOeil", "#ff7a3a", 0.3, lueur="#ff5a1f", force_lueur=6.0)
    pieces, A = _collecteur()

    # Le tronc, penche vers l'avant.
    A(loft("Bassin", [
        S((0, 0.01, 0.71), 0.05, 0.04),
        S((0, 0.01, 0.75), 0.15, 0.11, 0.12),
        S((0, 0.00, 0.84), 0.17, 0.12, 0.13),
        S((0, -0.01, 0.92), 0.14, 0.10, 0.11),
        S((0, -0.02, 0.96), 0.08, 0.06),
    ], peau, seg=12))
    A(loft("Torse", [
        S((0, -0.01, 0.90), 0.10, 0.07, 0.08),
        S((0, -0.03, 0.98), 0.125, 0.085, 0.10),
        S((0, -0.08, 1.10), 0.19, 0.12, 0.14),
        S((0, -0.15, 1.22), 0.25, 0.14, 0.17),
        S((0, -0.20, 1.31), 0.24, 0.12, 0.16),
        S((0, -0.23, 1.37), 0.12, 0.08, 0.10),
        S((0, -0.24, 1.39), 0.04, 0.04),
    ], peau, seg=14))
    # Le ventre, plus clair, comme une plaque sur le devant.
    A(loft("Torse", [
        S((0, -0.115, 0.99), 0.07, 0.015),
        S((0, -0.185, 1.09), 0.12, 0.02),
        S((0, -0.275, 1.21), 0.15, 0.02),
        S((0, -0.31, 1.29), 0.10, 0.015),
    ], ventre, seg=8, subdiv=1))
    # Les epines du dos.
    for base, pointe, r in (((0, 0.10, 0.98), (0, 0.26, 1.04), 0.035),
                            ((0, 0.06, 1.10), (0, 0.27, 1.22), 0.045),
                            ((0, 0.00, 1.23), (0, 0.22, 1.42), 0.05),
                            ((0, -0.07, 1.33), (0, 0.10, 1.55), 0.045)):
        A(pic("Epine", base, pointe, r, epine, courbe=(0, 0.02, -0.02)))

    # Le cou et la tete : un crane allonge, couvert d'un masque d'os.
    A(membre("Cou", (0, -0.20, 1.32), (0, -0.31, 1.385), 0.075, 0.065, peau, 1.0, seg=8))
    A(loft("Crane", [
        S((0, -0.22, 1.40), 0.03, 0.03),
        S((0, -0.27, 1.405), 0.095, 0.09, 0.08),
        S((0, -0.37, 1.40), 0.115, 0.10, 0.085),
        S((0, -0.47, 1.375), 0.095, 0.075, 0.07),
        S((0, -0.56, 1.345), 0.06, 0.045, 0.05),
        S((0, -0.60, 1.335), 0.02, 0.02),
    ], peau, seg=12, ref=HAUT))
    A(loft("Masque", [
        S((0, -0.30, 1.41), 0.105, 0.10),
        S((0, -0.38, 1.405), 0.125, 0.112),
        S((0, -0.48, 1.38), 0.105, 0.088),
        S((0, -0.575, 1.35), 0.07, 0.058),
        S((0, -0.625, 1.335), 0.028, 0.03),
    ], os_blanc, seg=12, ref=HAUT, arc=(-12, 192), epaisseur=0.014))
    A(loft("Machoire", [
        S((0, -0.36, 1.37), 0.085, 0.06),
        S((0, -0.46, 1.345), 0.075, 0.055),
        S((0, -0.56, 1.315), 0.045, 0.04),
    ], os_blanc, seg=10, ref=HAUT, arc=(200, 340), epaisseur=0.012))
    for cote in (1, -1):
        A(om.sphere("Oeil", (cote * 0.062, -0.50, 1.425), (0.026, 0.036, 0.013), oeil,
                    seg=8, anneaux=6, rot=om.rot("Z", cote * 24)))
        A(pic("Corne", (cote * 0.075, -0.33, 1.49), (cote * 0.19, -0.10, 1.70), 0.04, os_blanc,
              courbe=(cote * 0.03, 0.0, 0.07)))
        for k in range(3):
            y = -0.46 - 0.045 * k
            A(pic("Dent", (cote * (0.07 - 0.014 * k), y, 1.335 - 0.010 * k),
                  (cote * (0.072 - 0.014 * k), y - 0.01, 1.285 - 0.010 * k), 0.012, os_blanc, seg=5))

    # Les membres, des deux cotes (le cote droit est le miroir du gauche).
    for cote in (1, -1):
        def p(point):
            return V((cote * point[0], point[1], point[2]))
        b, j = RODEUR_BRAS, RODEUR_JAMBES
        A(om.sphere("Epaule", p(b["epaule"]), (0.09, 0.09, 0.09), peau, seg=10, anneaux=8))
        A(pic("PicEpaule", p((0.29, -0.17, 1.36)), p((0.40, -0.10, 1.50)), 0.035, epine))
        A(membre("Bras", p(b["epaule"]), p(b["coude"]), 0.07, 0.052, peau, 1.2))
        A(rotule("Bras", p(b["coude"]), 0.058, peau))
        A(membre("AvantBras", p(b["coude"]), p(b["poignet"]), 0.052, 0.062, peau, 1.3))
        A(om.sphere("Main", p((0.35, -0.365, 0.555)), (0.062, 0.055, 0.075), peau, seg=10, anneaux=8))
        for k in (-1, 0, 1):
            A(pic("Griffe", p((0.35 + 0.035 * k, -0.39, 0.52)), p((0.345 + 0.06 * k, -0.47, 0.335)),
                  0.02, griffe, courbe=(0, -0.035, 0.0)))
        A(membre("Cuisse", p(j["hanche"]), p(j["genou"]), 0.095, 0.065, peau, 1.2))
        A(rotule("Tibia", p(j["genou"]), 0.07, peau))
        A(pic("Tibia", p((0.14, -0.17, 0.47)), p((0.145, -0.27, 0.56)), 0.03, epine))
        A(membre("Tibia", p(j["genou"]), p(j["cheville"]), 0.062, 0.042, peau, 1.25))
        A(loft("Pied", [
            S(p((0.13, 0.07, 0.07)), 0.035, 0.035),
            S(p((0.13, 0.02, 0.075)), 0.055, 0.07, 0.075),
            S(p((0.13, -0.10, 0.055)), 0.065, 0.05, 0.055),
            S(p((0.13, -0.19, 0.04)), 0.06, 0.035, 0.04),
            S(p((0.13, -0.22, 0.035)), 0.03, 0.02, 0.03),
        ], peau, seg=10, ref=HAUT))
        for k in (-1, 0, 1):
            A(pic("Ergot", p((0.13 + 0.035 * k, -0.20, 0.04)), p((0.13 + 0.055 * k, -0.32, 0.004)),
                  0.02, griffe, courbe=(0, 0.0, 0.025)))
    return pieces


# --------------------------------------------------------------------------
# 2. L'Ombre rapide
# --------------------------------------------------------------------------

OMBRE_BRAS = {"epaule": (0.19, -0.08, 1.40), "coude": (0.28, -0.03, 1.08),
              "poignet": (0.25, -0.16, 0.82), "bout": (0.21, -0.40, 0.26)}
OMBRE_JAMBES = {"hanche": (0.08, 0.0, 0.95), "genou": (0.095, -0.09, 0.52),
                "cheville": (0.09, 0.02, 0.09), "orteil": (0.09, -0.10, 0.005)}


def os_ombre_rapide() -> list:
    return [
        ("Racine", None, V((0, 0, 0)), V((0, 0, 0.18))),
        ("Bassin", "Racine", V((0, 0, 0.95)), V((0, -0.01, 1.04))),
        ("Colonne", "Bassin", V((0, -0.01, 1.04)), V((0, -0.05, 1.22))),
        ("Torse", "Colonne", V((0, -0.05, 1.22)), V((0, -0.09, 1.44))),
        ("Cou", "Torse", V((0, -0.09, 1.44)), V((0, -0.12, 1.55))),
        ("Tete", "Cou", V((0, -0.12, 1.55)), V((0, -0.14, 1.76))),
    ] + _os_des_membres(OMBRE_BRAS, OMBRE_JAMBES)


def construire_ombre_rapide() -> list:
    om.utiliser_collection("OmbreRapide")
    m = om.materiau
    corps = m("OmbreCorps", "#14121f", 0.75)
    plaque = m("OmbrePlaque", "#2d2850", 0.5, metal=0.3)
    lame = m("OmbreLame", "#6a4cf5", 0.3, lueur="#8a6bff", force_lueur=2.5)
    oeil = m("OmbreOeil", "#efe6ff", 0.3, lueur="#b79bff", force_lueur=7.0)
    pieces, A = _collecteur()

    # Un tronc tres fin, la taille etranglee.
    A(loft("Bassin", [
        S((0, 0.0, 0.88), 0.03, 0.03),
        S((0, 0.0, 0.91), 0.105, 0.075, 0.08),
        S((0, 0.0, 0.97), 0.115, 0.08, 0.085),
        S((0, -0.01, 1.03), 0.08, 0.06),
        S((0, -0.01, 1.06), 0.05, 0.04),
    ], corps, seg=12))
    A(loft("Torse", [
        S((0, -0.01, 1.02), 0.055, 0.045),
        S((0, -0.02, 1.08), 0.065, 0.05),
        S((0, -0.04, 1.20), 0.12, 0.075, 0.08),
        S((0, -0.07, 1.34), 0.185, 0.09, 0.095),
        S((0, -0.085, 1.41), 0.19, 0.08, 0.09),
        S((0, -0.09, 1.455), 0.07, 0.05),
        S((0, -0.09, 1.47), 0.03, 0.03),
    ], corps, seg=14))
    # Une plaque sur la poitrine, en pointe vers le bas.
    A(loft("Torse", [
        S((0, -0.075, 1.12), 0.02, 0.012),
        S((0, -0.125, 1.25), 0.085, 0.016),
        S((0, -0.165, 1.37), 0.14, 0.018),
        S((0, -0.165, 1.42), 0.09, 0.014),
    ], plaque, seg=8))

    A(membre("Cou", (0, -0.09, 1.44), (0, -0.125, 1.57), 0.042, 0.036, corps, 1.0, seg=8))
    # La tete : une goutte, avec une crete qui file vers l'arriere.
    A(loft("Crane", [
        S((0, -0.265, 1.60), 0.015, 0.015),
        S((0, -0.235, 1.61), 0.07, 0.075, 0.07),
        S((0, -0.15, 1.635), 0.098, 0.105, 0.085),
        S((0, -0.04, 1.665), 0.08, 0.085, 0.06),
        S((0, 0.10, 1.72), 0.04, 0.045, 0.03),
        S((0, 0.28, 1.81), 0.006, 0.006),
    ], corps, seg=12, ref=HAUT))
    # L'oeil : une seule fente lumineuse, et deux petites en dessous.
    A(om.sphere("Oeil", (0, -0.245, 1.63), (0.062, 0.022, 0.013), oeil, seg=10, anneaux=6))
    for cote in (1, -1):
        A(om.sphere("Oeil", (cote * 0.04, -0.245, 1.595), (0.018, 0.016, 0.007), oeil,
                    seg=8, anneaux=4, rot=om.rot("Y", cote * -25)))
    # Les lambeaux d'echarpe qui flottent dans le dos.
    for dx, long_, bas in ((0.0, 0.62, 0.50), (0.085, 0.48, 0.38), (-0.085, 0.52, 0.44)):
        A(loft("Lambeau", [
            S((dx, 0.00, 1.44), 0.045, 0.008),
            S((dx * 1.4, 0.03 + long_ * 0.35, 1.40 - bas * 0.2), 0.055, 0.007),
            S((dx * 1.9, 0.03 + long_ * 0.7, 1.40 - bas * 0.6), 0.05, 0.006),
            S((dx * 2.3, 0.03 + long_, 1.40 - bas), 0.035, 0.005, zig=0.05),
        ], plaque, seg=8, subdiv=0))

    for cote in (1, -1):
        def p(point):
            return V((cote * point[0], point[1], point[2]))
        b, j = OMBRE_BRAS, OMBRE_JAMBES
        # Une epauliere pointue.
        A(pic("Epauliere", p((0.15, -0.08, 1.41)), p((0.36, -0.04, 1.56)), 0.07, plaque,
              courbe=(cote * 0.02, 0, -0.03), seg=8, aplati=0.7))
        A(membre("Bras", p(b["epaule"]), p(b["coude"]), 0.045, 0.034, corps, 1.15, seg=8))
        A(rotule("Bras", p(b["coude"]), 0.038, corps))
        A(membre("AvantBras", p(b["coude"]), p(b["poignet"]), 0.034, 0.04, corps, 1.15, seg=8))
        # La lame : elle part du poignet et continue l'avant-bras.
        A(loft("Lame", [
            S(p((0.255, -0.13, 0.88)), 0.012, 0.03, n=1.0),
            S(p((0.25, -0.17, 0.80)), 0.016, 0.062, n=1.0),
            S(p((0.235, -0.27, 0.57)), 0.013, 0.055, n=1.0),
            S(p((0.22, -0.36, 0.36)), 0.008, 0.035, n=1.0),
            S(p((0.21, -0.41, 0.24)), 0.002, 0.004, n=1.0),
        ], lame, seg=8, subdiv=0))
        A(membre("Cuisse", p(j["hanche"]), p(j["genou"]), 0.062, 0.04, corps, 1.2, seg=8))
        A(rotule("Tibia", p(j["genou"]), 0.045, corps))
        A(membre("Tibia", p(j["genou"]), p(j["cheville"]), 0.04, 0.02, corps, 1.25, seg=8))
        # Pas de pied : la jambe finit en pointe.
        A(pic("Pied", p((0.09, 0.03, 0.10)), p((0.09, -0.11, 0.0)), 0.026, plaque,
              courbe=(0, 0.01, -0.03)))
    return pieces


# --------------------------------------------------------------------------
# 3. Le Colosse
# --------------------------------------------------------------------------

COLOSSE_BRAS = {"epaule": (0.88, -0.06, 2.28), "coude": (1.06, -0.04, 1.58),
                "poignet": (1.00, -0.22, 0.98), "bout": (1.00, -0.31, 0.55)}
COLOSSE_JAMBES = {"hanche": (0.30, 0.0, 1.10), "genou": (0.34, -0.07, 0.62),
                  "cheville": (0.34, 0.03, 0.17), "orteil": (0.34, -0.30, 0.07)}


def os_colosse() -> list:
    return [
        ("Racine", None, V((0, 0, 0)), V((0, 0, 0.3))),
        ("Bassin", "Racine", V((0, 0, 1.10)), V((0, 0, 1.30))),
        ("Colonne", "Bassin", V((0, 0, 1.30)), V((0, -0.04, 1.75))),
        ("Torse", "Colonne", V((0, -0.04, 1.75)), V((0, -0.10, 2.40))),
        ("Cou", "Torse", V((0, -0.10, 2.40)), V((0, -0.30, 2.42))),
        ("Tete", "Cou", V((0, -0.30, 2.42)), V((0, -0.58, 2.44))),
    ] + _os_des_membres(COLOSSE_BRAS, COLOSSE_JAMBES)


def construire_colosse() -> list:
    om.utiliser_collection("Colosse")
    m = om.materiau
    roche = m("ColosseRoche", "#3d3849", 0.9)
    sombre = m("ColosseSombre", "#25222e", 0.9)
    plaque = m("ColossePlaque", "#5b546b", 0.55, metal=0.3)
    lueur = m("ColosseLueur", "#ff4d78", 0.3, lueur="#ff3b6b", force_lueur=6.0)
    cristal = m("ColosseCristal", "#c2255c", 0.25, lueur="#ff5c8a", force_lueur=2.5)
    pieces, A = _collecteur()

    A(loft("Bassin", [
        S((0, 0.0, 0.96), 0.15, 0.12),
        S((0, 0.0, 1.02), 0.40, 0.27, 0.29, n=2.6),
        S((0, 0.0, 1.16), 0.44, 0.29, 0.31, n=2.6),
        S((0, 0.0, 1.30), 0.38, 0.26, 0.28, n=2.6),
        S((0, 0.0, 1.36), 0.20, 0.16),
    ], sombre, seg=14))
    # Un torse en triangle : etroit a la taille, enorme aux epaules.
    A(loft("Torse", [
        S((0, 0.00, 1.24), 0.30, 0.22, 0.24),
        S((0, -0.01, 1.42), 0.42, 0.30, 0.32, n=2.4),
        S((0, -0.04, 1.75), 0.60, 0.40, 0.42, n=2.4),
        S((0, -0.08, 2.08), 0.76, 0.44, 0.50, n=2.6),
        S((0, -0.10, 2.36), 0.74, 0.40, 0.48, n=2.6),
        S((0, -0.10, 2.54), 0.46, 0.30, 0.38, n=2.2),
        S((0, -0.10, 2.62), 0.15, 0.12, 0.14),
    ], roche, seg=16))
    # Le coeur : une boule de lumiere au milieu de la poitrine, et ses fissures.
    A(om.sphere("Coeur", (0, -0.43, 1.98), (0.15, 0.10, 0.15), lueur, seg=12, anneaux=8))
    for angle in (25, 90, 150, 215, 285, 335):
        a = math.radians(angle)
        dx, dz = math.cos(a), math.sin(a)
        A(om.sphere("Fissure", (dx * 0.25, -0.445 + 0.04 * abs(dx), 1.98 + dz * 0.25),
                    (0.13, 0.03, 0.022), lueur, seg=8, anneaux=4, rot=om.rot("Y", -angle)))
    # Des plaques d'armure sur la poitrine et le ventre.
    for z, largeur in ((1.56, 0.30), (1.38, 0.26)):
        A(om.boite("Torse", (0, -0.36 + (1.75 - z) * 0.14, z), (largeur * 2, 0.10, 0.15), plaque,
                   biseau=0.02))
    # Les cristaux du dos.
    for base, pointe, r in (((0.0, 0.38, 2.25), (0.0, 0.75, 2.95), 0.15),
                            ((0.32, 0.36, 2.20), (0.58, 0.72, 2.72), 0.12),
                            ((-0.32, 0.36, 2.20), (-0.58, 0.72, 2.72), 0.12),
                            ((0.16, 0.38, 1.90), (0.24, 0.80, 2.18), 0.10),
                            ((-0.16, 0.38, 1.90), (-0.24, 0.80, 2.18), 0.10)):
        A(pic("Cristal", base, pointe, r, cristal, seg=5))

    # Une petite tete enfoncee entre les epaules.
    A(membre("Cou", (0, -0.14, 2.40), (0, -0.34, 2.42), 0.20, 0.17, sombre, 1.0, seg=10))
    A(om.sphere("Crane", (0, -0.40, 2.43), (0.19, 0.21, 0.185), sombre, seg=12, anneaux=10))
    A(loft("Masque", [
        S((0, -0.30, 2.47), 0.20, 0.17),
        S((0, -0.44, 2.47), 0.205, 0.165),
        S((0, -0.56, 2.46), 0.16, 0.13),
        S((0, -0.63, 2.45), 0.08, 0.09),
    ], plaque, seg=10, ref=HAUT, arc=(8, 172), epaisseur=0.03, subdiv=0))
    A(om.boite("Machoire", (0, -0.52, 2.30), (0.26, 0.20, 0.10), plaque, biseau=0.02))
    A(om.sphere("Visiere", (0, -0.60, 2.415), (0.13, 0.03, 0.028), lueur, seg=10, anneaux=4))
    for cote in (1, -1):
        A(pic("Corne", (cote * 0.14, -0.38, 2.58), (cote * 0.30, -0.50, 2.86), 0.07, plaque,
              courbe=(cote * 0.06, 0.03, 0.0)))

    for cote in (1, -1):
        def p(point):
            return V((cote * point[0], point[1], point[2]))
        b, j = COLOSSE_BRAS, COLOSSE_JAMBES
        A(om.sphere("Epauliere", p((0.86, -0.06, 2.36)), (0.38, 0.36, 0.32), plaque, seg=12, anneaux=8))
        for base, pointe in (((0.80, -0.08, 2.60), (0.84, -0.12, 3.02)),
                             ((1.05, -0.06, 2.52), (1.36, -0.06, 2.84)),
                             ((0.86, 0.16, 2.56), (0.98, 0.40, 2.90))):
            A(pic("PicEpaule", p(base), p(pointe), 0.10, roche, seg=5))
        A(membre("Bras", p(b["epaule"]), p(b["coude"]), 0.24, 0.21, roche, 1.12, seg=12))
        A(rotule("Bras", p(b["coude"]), 0.23, sombre))
        A(membre("AvantBras", p(b["coude"]), p(b["poignet"]), 0.21, 0.29, roche, 1.2, seg=12))
        A(om.tore("Bracelet", p((1.01, -0.19, 1.08)), 0.29, 0.05, plaque, rot=om.rot("X", 16),
                  seg=14, seg_tube=6))
        A(om.tore("Bracelet", p((1.035, -0.10, 1.36)), 0.255, 0.028, lueur, rot=om.rot("X", 16),
                  seg=14, seg_tube=5))
        # Le poing : un bloc, avec quatre phalanges.
        A(om.sphere("Poing", p((1.00, -0.27, 0.78)), (0.31, 0.31, 0.29), sombre, seg=12, anneaux=8))
        for k in range(4):
            A(om.boite("Phalange", p((0.80 + 0.135 * k, -0.42, 0.60)), (0.115, 0.16, 0.17), plaque,
                       biseau=0.025, rot=om.rot("X", 20)))
        A(membre("Cuisse", p(j["hanche"]), p(j["genou"]), 0.26, 0.20, roche, 1.1, seg=12))
        A(rotule("Tibia", p(j["genou"]), 0.22, sombre))
        A(membre("Tibia", p(j["genou"]), p(j["cheville"]), 0.20, 0.19, roche, 1.15, seg=12))
        A(om.boite("Tibia", p((0.34, -0.20, 0.60)), (0.26, 0.10, 0.24), plaque, biseau=0.03))
        A(loft("Pied", [
            S(p((0.34, 0.16, 0.10)), 0.12, 0.08),
            S(p((0.34, 0.08, 0.11)), 0.20, 0.11, 0.11, n=3.0),
            S(p((0.34, -0.14, 0.10)), 0.23, 0.10, 0.10, n=3.0),
            S(p((0.34, -0.30, 0.08)), 0.21, 0.08, 0.08, n=3.0),
            S(p((0.34, -0.35, 0.07)), 0.10, 0.05, 0.06),
        ], sombre, seg=12, ref=HAUT))
    return pieces


# --------------------------------------------------------------------------
# 4. Le Mage du neant
# --------------------------------------------------------------------------

MAGE_BRAS = {"epaule": (0.25, 0.0, 1.58), "coude": (0.40, -0.05, 1.29),
             "poignet": (0.42, -0.27, 1.17), "bout": (0.42, -0.44, 1.15)}


def os_mage_neant() -> list:
    return [
        ("Racine", None, V((0, 0, 0)), V((0, 0, 0.18))),
        ("Bassin", "Racine", V((0, 0, 1.05)), V((0, 0, 1.20))),
        # La robe pend sous le bassin, en deux morceaux pour pouvoir onduler.
        ("Robe1", "Bassin", V((0, 0.02, 1.05)), V((0, 0.03, 0.70))),
        ("Robe2", "Robe1", V((0, 0.03, 0.70)), V((0, 0.04, 0.34))),
        ("Colonne", "Bassin", V((0, 0, 1.20)), V((0, 0, 1.42))),
        ("Torse", "Colonne", V((0, 0, 1.42)), V((0, 0, 1.64))),
        ("Cou", "Torse", V((0, 0, 1.64)), V((0, 0, 1.72))),
        ("Tete", "Cou", V((0, 0, 1.72)), V((0, 0, 2.06))),
    ] + _os_des_membres(MAGE_BRAS, None)


def construire_mage_neant() -> list:
    om.utiliser_collection("MageNeant")
    m = om.materiau
    robe = m("MageRobe", "#1d1636", 0.9)
    claire = m("MageRobeClaire", "#33285c", 0.85)
    bordure = m("MageBordure", "#7c5cff", 0.5, lueur="#7c5cff", force_lueur=1.6)
    vide = m("MageVide", "#030207", 1.0)
    oeil = m("MageOeil", "#f1e6ff", 0.3, lueur="#c7a4ff", force_lueur=7.0)
    halo = m("MageHalo", "#9d6bff", 0.3, lueur="#9d6bff", force_lueur=4.0)
    main = m("MageMain", "#0e0c16", 0.6)
    pieces, A = _collecteur()

    # La robe : elle s'evase vers le bas et finit en dents de scie. Le mage
    # flotte : le bas de la robe ne touche pas le sol.
    A(loft("Robe", [
        S((0, 0.05, 0.352), 0.10, 0.10),
        S((0, 0.05, 0.36), 0.31, 0.27, 0.36, zig=0.09),
        S((0, 0.04, 0.60), 0.29, 0.25, 0.31),
        S((0, 0.02, 0.92), 0.22, 0.17, 0.21),
        S((0, 0.00, 1.20), 0.165, 0.12, 0.14),
        S((0, 0.00, 1.44), 0.21, 0.135, 0.15),
        S((0, 0.00, 1.60), 0.25, 0.13, 0.15),
        S((0, 0.00, 1.68), 0.13, 0.09, 0.10),
        S((0, 0.00, 1.71), 0.05, 0.05),
    ], robe, seg=16))
    A(om.tore("Ceinture", (0, 0.005, 1.20), 0.155, 0.022, bordure, echelle=(1.0, 0.82, 1.0),
              seg=16, seg_tube=6))
    # L'etole : une bande plus claire qui descend sur le devant, avec trois runes.
    A(loft("Etole", [
        S((0, -0.150, 1.56), 0.075, 0.012),
        S((0, -0.142, 1.42), 0.07, 0.012),
        S((0, -0.130, 1.20), 0.06, 0.012),
        S((0, -0.20, 0.92), 0.075, 0.012),
        S((0, -0.275, 0.62), 0.09, 0.012),
        S((0, -0.29, 0.50), 0.01, 0.006),
    ], claire, seg=8, subdiv=0))
    for z, y in ((1.40, -0.158), (1.02, -0.19), (0.74, -0.258)):
        A(om.sphere("Rune", (0, y, z), (0.028, 0.008, 0.045), bordure, seg=6, anneaux=4))

    # La capuche, ouverte sur un visage vide avec deux yeux.
    A(membre("Cou", (0, 0, 1.64), (0, 0, 1.76), 0.06, 0.055, vide, 1.0, seg=8))
    A(om.sphere("Capuche", (0, 0.01, 1.87), (0.205, 0.225, 0.235), robe, seg=16, anneaux=12,
                garder=lambda c: not (c.y < -0.085 and abs(c.x) < 0.135 and -0.155 < c.z < 0.10),
                epaisseur=0.02))
    A(pic("PointeCapuche", (0, 0.10, 2.02), (0, 0.40, 2.16), 0.09, robe, courbe=(0, 0.0, 0.05), seg=8))
    A(om.sphere("Vide", (0, -0.01, 1.855), (0.165, 0.17, 0.19), vide, seg=12, anneaux=10))
    for cote in (1, -1):
        A(om.sphere("Oeil", (cote * 0.058, -0.172, 1.875), (0.034, 0.012, 0.013), oeil,
                    seg=8, anneaux=4, rot=om.rot("Y", cote * 18)))
        A(pic("Col", (cote * 0.13, 0.03, 1.64), (cote * 0.22, 0.10, 1.88), 0.06, claire,
              courbe=(cote * 0.03, 0.02, 0), aplati=0.5))
    # Le halo : un anneau debout derriere la tete, et cinq eclats autour.
    A(om.tore("Halo", (0, 0.20, 1.93), 0.30, 0.012, halo, rot=om.rot("X", 90), seg=24, seg_tube=5))
    for angle in (90, 38, 142, -14, 194):
        a = math.radians(angle)
        dx, dz = math.cos(a), math.sin(a)
        A(pic("Eclat", (dx * 0.36, 0.20, 1.93 + dz * 0.36), (dx * 0.56, 0.20, 1.93 + dz * 0.56),
              0.035, halo, seg=4, aplati=0.4))

    for cote in (1, -1):
        def p(point):
            return V((cote * point[0], point[1], point[2]))
        b = MAGE_BRAS
        A(om.sphere("Epauliere", p((0.25, 0.0, 1.61)), (0.12, 0.11, 0.075), claire, seg=10, anneaux=6))
        A(membre("Bras", p(b["epaule"]), p(b["coude"]), 0.075, 0.085, robe, 1.05))
        # La manche s'evase vers le poignet.
        A(loft("Manche", [
            S(p((0.395, -0.03, 1.30)), 0.05, 0.05),
            S(p((0.40, -0.07, 1.28)), 0.09, 0.09),
            S(p((0.41, -0.18, 1.21)), 0.11, 0.12),
            S(p((0.42, -0.29, 1.155)), 0.13, 0.15, zig=0.03),
            S(p((0.42, -0.296, 1.152)), 0.04, 0.05),
        ], robe, seg=12, ref=HAUT))
        A(om.sphere("Main", p((0.42, -0.33, 1.165)), (0.04, 0.055, 0.022), main, seg=8, anneaux=6))
        for k in range(4):
            dx = -0.036 + 0.024 * k
            A(pic("Doigt", p((0.42 + dx, -0.36, 1.165)), p((0.42 + dx * 1.7, -0.47, 1.135)),
                  0.011, main, courbe=(0, 0.0, 0.025), seg=5))
    # L'orbe qui flotte au-dessus de la main gauche.
    A(om.sphere("Orbe", (0.42, -0.40, 1.29), (0.075, 0.075, 0.075), halo, seg=10, anneaux=8))
    return pieces


# --------------------------------------------------------------------------
# La liste des creatures
# --------------------------------------------------------------------------

CREATURES: dict = {
    "rodeur": {"construire": construire_rodeur, "os": os_rodeur, "ordre": ORDRE_A_JAMBES,
               "hauteur": 1.7, "contour": 0.0045},
    "ombre_rapide": {"construire": construire_ombre_rapide, "os": os_ombre_rapide,
                     "ordre": ORDRE_A_JAMBES, "hauteur": 1.85, "contour": 0.004},
    "colosse": {"construire": construire_colosse, "os": os_colosse, "ordre": ORDRE_A_JAMBES,
                "hauteur": 3.05, "contour": 0.008},
    "mage_neant": {"construire": construire_mage_neant, "os": os_mage_neant,
                   "ordre": ORDRE_FLOTTANT, "hauteur": 2.5, "contour": 0.0045},
}
