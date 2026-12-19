"""Les animations des 4 creatures, ecrites par le code comme celles du heros.

Le langage est le meme que dans animations.py (lire son debut) : une animation
est une suite de poses a des instants precis, et une pose dit vers ou regardent
quelques os (`E` pour le tronc et la tete, une direction pour un bras ou une jambe).

Chaque creature a les 8 memes animations :

    repos-loop     elle attend, elle respire
    marche-loop    elle avance (une course pour l'Ombre rapide, un vol pour le Mage)
    preparation    elle arme son coup : c'est l'avertissement, le moment de
                   contrer ou d'esquiver. La derniere pose est tenue.
    attaque        le coup part. Il touche a l'instant MOMENT_TOUCHE.
    touche         elle encaisse un coup
    etourdi-loop   elle est sonnee, elle tangue
    mort           elle tombe
    apparition     elle sort du portail, roulee en boule, puis se deplie

Dans Godot, c'est `scenes/ennemis/creature.gd` qui choisit laquelle jouer.
La duree de `preparation` est celle de l'avertissement de la creature (cahier
des charges) ; si on change ce chiffre dans Godot, l'animation est acceleree ou
ralentie toute seule pour tomber juste.
"""

import math

import animations as an
from animations import D, E, G, LETTRE, Vd, cle, jambe, pose

# Le coup touche a cet instant de l'animation `attaque` (en secondes).
# Le meme chiffre est dans creature.gd (`MOMENT_TOUCHE`).
MOMENT_TOUCHE: float = 0.07


# --------------------------------------------------------------------------
# Le vocabulaire en plus pour les creatures
# --------------------------------------------------------------------------

def bras(cote: int, haut_bras: tuple, avant_bras: tuple, main=None) -> dict:
    """Un bras entier. Chaque tuple est (dehors, avant, haut). Si on ne dit
    rien pour la main (ou la lame), elle continue l'avant-bras."""
    lettre = LETTRE[cote]
    return {"Bras" + lettre: Vd(cote, *haut_bras),
            "AvantBras" + lettre: Vd(cote, *avant_bras),
            "Main" + lettre: Vd(cote, *(main if main is not None else avant_bras))}


def deux_bras(haut_bras: tuple, avant_bras: tuple, main=None) -> dict:
    """Les deux bras dans la meme position (en miroir)."""
    return {**bras(G, haut_bras, avant_bras, main), **bras(D, haut_bras, avant_bras, main)}


def avec(base: dict, *morceaux: dict, **os_: tuple) -> dict:
    """Part d'une pose et en change quelques os."""
    return pose(base, *morceaux, **os_)


BRAS_MOUS = deux_bras((0.25, 0.1, -1.0), (0.12, 0.25, -1.0))
BRAS_EN_CROIX = deux_bras((1.0, -0.1, 0.0), (1.0, -0.2, 0.1))


def _bras_cycle(cote: int, angle: float, r: dict) -> dict:
    a = math.radians(angle)
    f = math.radians(angle + r["coude"])
    g = math.radians(angle + r["coude"] + r.get("poignet", 15))
    return bras(cote, (r["ouvert"], math.sin(a), -math.cos(a)),
                (r["ouvert"] * 0.5, math.sin(f), -math.cos(f)),
                (r["ouvert"] * 0.3, math.sin(g), -math.cos(g)))


def cycle(nom: str, duree: float, **r) -> tuple:
    """Une marche ou une course en boucle, fabriquee par des formules.

    Les reglages des jambes sont ceux de animations.py (balance_h, hanche0,
    genou0, genou1, talon). En plus : ecart = les jambes ecartees, bras0 =
    l'angle moyen des bras (negatif = vers l'arriere), balance_b = leur
    balancement, coude et poignet = les plis, ouvert = les bras ecartes du
    corps, penche = le tronc vers l'avant, torsion = les epaules qui tournent,
    roulis = le bassin qui tangue.
    """
    n = 8
    cles = []
    for i in range(n + 1):
        phi = 2 * math.pi * (i % n) / n
        s = math.sin(phi)
        jg = an._jambe_cycle(phi, r)
        jd = an._jambe_cycle(phi + math.pi, r)
        p = pose(
            jambe(G, jg[0], jg[1], r["ecart"], jg[2]), jambe(D, jd[0], jd[1], r["ecart"], jd[2]),
            _bras_cycle(G, r["bras0"] - r["balance_b"] * s, r),
            _bras_cycle(D, r["bras0"] + r["balance_b"] * s, r),
            Bassin=E(0, r["roulis"] * s, -r["torsion"] * 0.5 * s),
            Colonne=E(r["penche"] * 0.6, 0, r["torsion"] * 0.4 * s),
            Torse=E(r["penche"] * 0.4, 0, r["torsion"] * 0.8 * s),
            Tete=E(-r["penche"] * 0.8, 0, -r["torsion"] * 0.8 * s),
        )
        cles.append(cle(duree * i / n, p))
    return nom, duree, cles


# --------------------------------------------------------------------------
# Les animations communes : chaque creature les joue a partir de SA position
# d'attente, donc elles ne se ressemblent pas d'une creature a l'autre.
# --------------------------------------------------------------------------

def _repos(attente, duree: float) -> tuple:
    return ("repos-loop", duree, [cle(0.0, attente(0.0)), cle(duree / 2, attente(1.0)),
                                  cle(duree, attente(0.0))])


def _touche(attente) -> tuple:
    base = attente(0.0)
    return ("touche", 0.3, [
        cle(0.0, base),
        cle(0.06, avec(base, deux_bras((0.8, -0.2, -0.4), (0.7, 0.2, -0.2)),
                       Colonne=E(-22), Torse=E(-12, 0, 8), Tete=E(-16, 0, -8)), deplace=(0.0, -0.10)),
        cle(0.3, base),
    ])


def _etourdi(attente) -> tuple:
    base = avec(attente(0.0), BRAS_MOUS)
    cles = []
    for i, cote in enumerate((0, 1, 0, -1, 0)):
        cles.append(cle(0.3 * i, avec(base, Colonne=E(12, 7 * cote, 0), Torse=E(6, 5 * cote, 0),
                                      Tete=E(22, 12 * cote, 8 * cote))))
    return ("etourdi-loop", 1.2, cles)


def _mort(attente, jambes_molles: dict, vers_l_avant: bool = False, duree: float = 0.9) -> tuple:
    base = attente(0.0)
    sens = 1.0 if vers_l_avant else -1.0
    couche = avec(base, jambes_molles, BRAS_EN_CROIX, Racine=E(sens * 88, 0, 7),
                  Colonne=E(-4), Torse=E(0), Tete=E(-8 * sens))
    return ("mort", duree, [
        cle(0.0, base),
        cle(0.10, avec(base, deux_bras((0.9, -0.3, -0.2), (0.8, -0.1, 0.0)),
                       Colonne=E(-24), Torse=E(-14), Tete=E(-22)), deplace=(0.0, -0.15)),
        cle(duree * 0.48, avec(base, jambes_molles, BRAS_EN_CROIX, Racine=E(sens * 36),
                               Colonne=E(sens * 12), Torse=E(sens * 6), Tete=E(sens * 14))),
        cle(duree * 0.8, couche),
        cle(duree, couche),
    ])


def _apparition(attente, boule: dict, flotte: bool = False) -> tuple:
    base = attente(0.0)
    return ("apparition", 0.7, [
        cle(0.0, boule, sol=not flotte, haut=-0.35 if flotte else 0.0),
        cle(0.2, boule, sol=not flotte, haut=-0.25 if flotte else 0.0),
        cle(0.45, avec(base, deux_bras((1.0, -0.2, 0.2), (0.9, 0.1, 0.5)),
                       Colonne=E(-10), Torse=E(-8), Tete=E(-6)), sol=not flotte,
            haut=0.08 if flotte else 0.0),
        cle(0.7, base, sol=not flotte),
    ])


# --------------------------------------------------------------------------
# 1. Le Rodeur : accroupi, il bondit sur sa cible, griffes en avant.
# --------------------------------------------------------------------------

def rodeur() -> list:
    def attente(souffle: float = 0.0, bas: float = 0.0) -> dict:
        return pose(
            jambe(G, 34 + bas, 66 + bas * 1.6, 0.14), jambe(D, 22 + bas, 58 + bas * 1.6, 0.14),
            deux_bras((0.45, 0.15, -1.0), (0.15, 0.6, -0.8), (0.0, 0.5, -0.9)),
            Colonne=E(8 + 3 * souffle), Torse=E(4 + 2 * souffle), Tete=E(-14 - 4 * souffle))

    arme = avec(attente(0.0, 16), deux_bras((0.9, -0.5, 0.2), (0.6, 0.2, 0.9), (0.2, 0.7, 0.7)),
                Colonne=E(18), Torse=E(10), Tete=E(-26))
    arme_fort = avec(arme, deux_bras((0.9, -0.6, 0.3), (0.6, 0.1, 1.0), (0.2, 0.7, 0.7)),
                     Colonne=E(22), Tete=E(-30))
    clips = [
        _repos(attente, 2.0),
        cycle("marche-loop", 0.7, balance_h=28, hanche0=24, genou0=42, genou1=42, talon=24,
              ecart=0.14, bras0=12, balance_b=26, coude=38, poignet=18, ouvert=0.4,
              penche=8, torsion=14, roulis=4),
        ("preparation", 0.6, [cle(0.0, attente()), cle(0.36, arme), cle(0.6, arme_fort)]),
        ("attaque", 0.5, [
            cle(0.0, arme_fort),
            # Le bond : les jambes poussent, les deux bras s'abattent.
            cle(MOMENT_TOUCHE, pose(jambe(G, -24, 14, 0.12), jambe(D, 46, 60, 0.12),
                                    deux_bras((0.25, 1.0, 0.0), (-0.15, 1.0, -0.45), (-0.3, 0.7, -0.8)),
                                    Colonne=E(26), Torse=E(14), Tete=E(-30)),
                sol=False, haut=0.05, deplace=(0.0, 0.25)),
            cle(0.22, avec(attente(0.0, 12), deux_bras((0.2, 0.8, -0.6), (-0.5, 0.6, -0.7), (-0.7, 0.3, -0.7)),
                           Colonne=E(30), Torse=E(16), Tete=E(-28)), deplace=(0.0, 0.25)),
            cle(0.5, attente()),
        ]),
        _touche(attente), _etourdi(attente),
        _mort(attente, pose(jambe(G, 10, 40, 0.18), jambe(D, 4, 60, 0.18))),
        _apparition(attente, pose(jambe(G, 72, 122, 0.12), jambe(D, 66, 118, 0.12),
                                  deux_bras((0.3, 0.6, -0.7), (-0.4, 0.6, 0.3)),
                                  Colonne=E(36), Torse=E(22), Tete=E(18))),
    ]
    return clips


# --------------------------------------------------------------------------
# 2. L'Ombre rapide : elle court penchee, les lames en arriere, et tranche.
# --------------------------------------------------------------------------

def ombre_rapide() -> list:
    def attente(souffle: float = 0.0) -> dict:
        return pose(
            jambe(G, 30, 50, 0.10), jambe(D, 10, 40, 0.10),
            deux_bras((0.5, -0.4, -0.8), (0.6, -0.2, -0.7), (0.5, 0.2, -0.8)),
            Colonne=E(14 + 2 * souffle), Torse=E(8 + 2 * souffle), Tete=E(-18 - 3 * souffle))

    arme = avec(attente(),
                bras(D, (0.6, -0.3, 0.8), (0.2, -0.2, 1.0), (0.0, -0.5, 0.9)),
                bras(G, (0.3, 0.6, -0.5), (-0.5, 0.6, 0.0), (-0.9, 0.3, 0.1)),
                jambe(G, 40, 64, 0.12), jambe(D, 6, 50, 0.12),
                Colonne=E(12, 0, -12), Torse=E(6, 0, -30), Tete=E(-14, 0, 34))
    tranche = pose(jambe(G, -20, 12, 0.10), jambe(D, 50, 56, 0.10),
                   bras(D, (0.0, 1.0, -0.2), (-0.5, 0.9, -0.4), (-0.7, 0.5, -0.6)),
                   bras(G, (0.7, 0.6, 0.0), (0.9, 0.3, 0.0), (1.0, 0.0, 0.0)),
                   Colonne=E(20, 0, 14), Torse=E(12, 0, 34), Tete=E(-22, 0, -30))
    return [
        _repos(attente, 1.6),
        cycle("marche-loop", 0.36, balance_h=46, hanche0=16, genou0=30, genou1=74, talon=40,
              ecart=0.06, bras0=-58, balance_b=8, coude=12, poignet=-8, ouvert=0.45,
              penche=34, torsion=12, roulis=3),
        ("preparation", 0.35, [cle(0.0, attente()), cle(0.22, arme), cle(0.35, arme)]),
        ("attaque", 0.42, [
            cle(0.0, arme),
            cle(MOMENT_TOUCHE, tranche, deplace=(0.0, 0.25)),
            cle(0.2, avec(tranche, bras(D, (-0.3, 0.7, -0.6), (-0.8, 0.3, -0.6), (-0.9, -0.1, -0.5)),
                          Torse=E(12, 0, 46)), deplace=(0.0, 0.25)),
            cle(0.42, attente()),
        ]),
        _touche(attente), _etourdi(attente),
        _mort(attente, pose(jambe(G, 12, 46, 0.14), jambe(D, 2, 66, 0.14)), duree=0.8),
        _apparition(attente, pose(jambe(G, 74, 126, 0.08), jambe(D, 68, 122, 0.08),
                                  deux_bras((0.3, 0.5, -0.8), (-0.4, 0.5, -0.5), (-0.6, 0.2, -0.7)),
                                  Colonne=E(40), Torse=E(24), Tete=E(20))),
    ]


# --------------------------------------------------------------------------
# 3. Le Colosse : lent, il leve ses deux poings et frappe le sol.
# --------------------------------------------------------------------------

def colosse() -> list:
    def attente(souffle: float = 0.0, bas: float = 0.0) -> dict:
        return pose(
            jambe(G, 12 + bas, 24 + bas * 1.7, 0.10), jambe(D, 6 + bas, 20 + bas * 1.7, 0.10),
            deux_bras((0.35, 0.05, -1.0), (0.1, 0.35, -1.0), (0.0, 0.3, -1.0)),
            Colonne=E(6 + 2 * souffle), Torse=E(2 + 1.5 * souffle), Tete=E(-4 - 2 * souffle))

    poings_leves = avec(attente(0.0, 8), deux_bras((0.5, 0.2, 1.0), (0.0, -0.2, 1.0), (-0.1, -0.3, 1.0)),
                        Colonne=E(-12), Torse=E(-10), Tete=E(10))
    poings_hauts = avec(poings_leves, deux_bras((0.45, 0.1, 1.0), (0.0, -0.35, 1.0), (-0.1, -0.5, 0.9)),
                        Colonne=E(-18), Torse=E(-14), Tete=E(14))
    ecrase = pose(jambe(G, 50, 82, 0.16), jambe(D, 44, 78, 0.16),
                  deux_bras((0.2, 1.0, -0.5), (-0.1, 0.6, -1.0), (0.0, 0.2, -1.0)),
                  Colonne=E(40), Torse=E(24), Tete=E(-30))
    return [
        _repos(attente, 2.8),
        cycle("marche-loop", 1.3, balance_h=18, hanche0=6, genou0=14, genou1=30, talon=12,
              ecart=0.10, bras0=6, balance_b=14, coude=22, poignet=6, ouvert=0.3,
              penche=6, torsion=10, roulis=5),
        ("preparation", 1.0, [cle(0.0, attente()), cle(0.55, poings_leves), cle(1.0, poings_hauts)]),
        ("attaque", 0.9, [
            cle(0.0, poings_hauts),
            cle(MOMENT_TOUCHE, ecrase),
            cle(0.4, avec(ecrase, Colonne=E(36), Tete=E(-24))),
            cle(0.9, attente()),
        ]),
        _touche(attente), _etourdi(attente),
        _mort(attente, pose(jambe(G, 30, 80, 0.14), jambe(D, 20, 70, 0.14)), vers_l_avant=True, duree=1.2),
        _apparition(attente, pose(jambe(G, 66, 112, 0.14), jambe(D, 60, 108, 0.14),
                                  deux_bras((0.3, 0.5, -0.8), (-0.3, 0.6, -0.4)),
                                  Colonne=E(34), Torse=E(22), Tete=E(16))),
    ]


# --------------------------------------------------------------------------
# 4. Le Mage du neant : il flotte, leve les bras, puis lance sa boule.
#    Il n'a pas de jambes : on bouge sa robe (Robe1, Robe2) a la place.
# --------------------------------------------------------------------------

def mage_neant() -> list:
    def attente(souffle: float = 0.0) -> dict:
        return pose(
            deux_bras((0.5, -0.15, -1.0), (0.1, 0.9, -0.4), (0.0, 1.0, -0.1)),
            Robe1=E(-3 + 3 * souffle), Robe2=E(-4 + 5 * souffle),
            Colonne=E(2 + 2 * souffle), Torse=E(2), Tete=E(4 - 2 * souffle))

    def flotter(nom: str, duree: float, p0: dict, p1: dict, monte: float) -> tuple:
        return (nom, duree, [cle(0.0, p0, sol=False), cle(duree / 2, p1, sol=False, haut=monte),
                             cle(duree, p0, sol=False)])

    vol = avec(attente(), deux_bras((0.6, -0.5, -0.7), (0.3, 0.3, -0.9), (0.1, 0.6, -0.8)),
               Bassin=E(8), Robe1=E(14), Robe2=E(12), Colonne=E(6), Tete=E(-12))
    bras_leves = avec(attente(), deux_bras((0.9, 0.0, 0.5), (0.5, 0.3, 0.9), (0.2, 0.5, 0.9)),
                      Robe1=E(-8), Robe2=E(-10), Colonne=E(-8), Torse=E(-4), Tete=E(8))
    lance = avec(attente(), deux_bras((0.25, 1.0, 0.0), (0.0, 1.0, 0.05), (0.0, 1.0, 0.2)),
                 Robe1=E(16), Robe2=E(14), Colonne=E(14), Torse=E(8), Tete=E(-10))
    base = attente()
    couche = avec(base, BRAS_EN_CROIX, Racine=E(-88, 0, 7), Robe1=E(6), Robe2=E(8), Tete=E(8))
    return [
        flotter("repos-loop", 2.4, attente(0.0), attente(1.0), 0.07),
        flotter("marche-loop", 1.2, vol, avec(vol, Robe1=E(20), Robe2=E(18)), 0.05),
        ("preparation", 0.7, [cle(0.0, base, sol=False), cle(0.42, bras_leves, sol=False, haut=0.14),
                              cle(0.7, bras_leves, sol=False, haut=0.18)]),
        ("attaque", 0.55, [
            cle(0.0, bras_leves, sol=False, haut=0.18),
            cle(MOMENT_TOUCHE, lance, sol=False, haut=0.04, deplace=(0.0, -0.10)),
            cle(0.25, lance, sol=False, haut=0.02, deplace=(0.0, -0.14)),
            cle(0.55, base, sol=False),
        ]),
        ("touche", 0.3, [
            cle(0.0, base, sol=False),
            cle(0.06, avec(base, deux_bras((0.8, -0.2, -0.4), (0.7, 0.2, -0.2)), Robe1=E(-18), Robe2=E(-14),
                           Colonne=E(-20), Torse=E(-12, 0, 8), Tete=E(-14, 0, -8)), sol=False, deplace=(0.0, -0.12)),
            cle(0.3, base, sol=False),
        ]),
        ("etourdi-loop", 1.2, [
            cle(0.3 * i, avec(base, BRAS_MOUS, Colonne=E(12, 7 * c, 0), Tete=E(22, 12 * c, 8 * c),
                              Robe1=E(0, -6 * c, 0), Robe2=E(0, -8 * c, 0)), sol=False, haut=-0.12)
            for i, c in enumerate((0, 1, 0, -1, 0))
        ]),
        ("mort", 0.9, [
            cle(0.0, base, sol=False),
            cle(0.10, avec(base, deux_bras((0.9, -0.3, -0.2), (0.8, -0.1, 0.0)), Colonne=E(-24), Tete=E(-22)),
                sol=False, haut=0.06, deplace=(0.0, -0.15)),
            cle(0.45, avec(base, BRAS_EN_CROIX, Racine=E(-40), Robe1=E(10), Robe2=E(12)),
                sol=False, haut=-0.2),
            cle(0.72, couche),
            cle(0.9, couche),
        ]),
        _apparition(attente, avec(base, deux_bras((0.3, 0.6, -0.7), (-0.5, 0.6, 0.2)),
                                  Robe1=E(-20), Robe2=E(-24), Colonne=E(34), Torse=E(20), Tete=E(20)),
                    flotte=True),
    ]


ANIMATIONS: dict = {"rodeur": rodeur, "ombre_rapide": ombre_rapide, "colosse": colosse,
                    "mage_neant": mage_neant}
