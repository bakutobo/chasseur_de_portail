"""Les animations du Chevalier du Neant, ecrites par le code.

Meme langage que animations.py et animations_monstres.py (lire leur debut).
Deux petits mots en plus, parce qu'il tient une epee :

    epee(haut_bras, avant_bras, pointe)   le bras droit, et vers ou regarde la
                                          POINTE de l'epee
    gauche(haut_bras, avant_bras)         le bras gauche

Chaque direction s'ecrit (dehors, avant, haut), vue par le chevalier.
Exemple : pointe = (0, 1, 0) -> l'epee pointe droit devant lui.

Ses 15 animations :

    repos-loop, marche-loop   il attend, il avance
    apparition                il sort du portail, a genoux, et se redresse
    rugissement               il hurle (entree en scene, passage en phase 2)
    preparation               il arme son epee sur le cote : l'avertissement
    attaque                   le balayage : un grand coup en arc
    combo_1, combo_2, combo_3 trois coups d'epee a la suite
    charge_prep, charge-loop  il se ramasse, puis fonce l'epee en avant
    saut_prep, saut           il s'accroupit, bondit et s'ecrase
    genoux-loop               a genoux : il vient d'etre contre, ou il est essouffle
    mort                      il tombe a genoux et ne bouge plus

LES HORAIRES. L'instant ou chaque coup touche est ecrit ici ET dans
`scenes/ennemis/chevalier_neant/chevalier_neant.gd`. Si on en change un, il
faut changer l'autre, puis relancer generer_monstres.py.
"""

import animations as an
import animations_monstres as am
from animations import D, E, G, cle, jambe, pose

# L'instant du coup dans chaque animation (en secondes).
TOUCHE_BALAYAGE: float = 0.12
TOUCHE_COMBO_1: float = 0.10
TOUCHE_COMBO_2: float = 0.22
TOUCHE_COMBO_3: float = 0.42
# Le saut : il quitte le sol au debut de l'animation et retombe a cet instant.
DUREE_VOL: float = 0.8


def epee(haut_bras: tuple, avant_bras: tuple, pointe: tuple) -> dict:
    """Le bras droit et son epee. `pointe` : vers ou regarde la pointe."""
    return an.bras(D, haut_bras, avant_bras, main=pointe)


def gauche(haut_bras: tuple, avant_bras: tuple) -> dict:
    return am.bras(G, haut_bras, avant_bras)


def chevalier_neant() -> list:
    def attente(souffle: float = 0.0) -> dict:
        """Debout, l'epee basse devant lui, la pointe pres du sol."""
        return pose(
            jambe(G, 14, 22, 0.10), jambe(D, -4, 16, 0.10),
            epee((0.25, 0.1, -1.0), (0.1, 0.55, -0.8), (0.15, 0.85, -0.38 + 0.03 * souffle)),
            gauche((0.3, 0.05, -1.0), (0.1, 0.3, -1.0)),
            Colonne=E(4 + 2 * souffle), Torse=E(2 + souffle), Tete=E(-4 - 2 * souffle), traine=4)

    base = attente()

    # --- La marche : les jambes et le bras gauche balancent, l'epee reste basse.
    def marche() -> tuple:
        import math
        duree, n = 1.0, 8
        r = {"balance_h": 24, "hanche0": 6, "genou0": 14, "genou1": 40, "talon": 22}
        cles = []
        for i in range(n + 1):
            phi = 2 * math.pi * (i % n) / n
            s = math.sin(phi)
            jg = an._jambe_cycle(phi, r)
            jd = an._jambe_cycle(phi + math.pi, r)
            a = math.radians(-18 * s)
            f = math.radians(-18 * s + 26)
            cles.append(cle(duree * i / n, pose(
                jambe(G, jg[0], jg[1], 0.10, jg[2]), jambe(D, jd[0], jd[1], 0.10, jd[2]),
                gauche((0.3, math.sin(a), -math.cos(a)), (0.15, math.sin(f), -math.cos(f))),
                epee((0.3, 0.05 + 0.06 * s, -1.0), (0.15, 0.5, -0.8), (0.2, 0.85, -0.34 + 0.03 * s)),
                Bassin=E(0, 3 * s, -5 * s), Colonne=E(5, 0, 4 * s), Torse=E(3, 0, 8 * s),
                Tete=E(-6, 0, -8 * s), traine=14)))
        return "marche-loop", duree, cles

    # --- A genoux : un genou a terre, l'epee couchee devant lui.
    def a_genoux(souffle: float = 0.0, tete: float = 26.0) -> dict:
        return pose(
            jambe(G, 84, 92, 0.12), jambe(D, 4, 94, 0.10, talon=58),
            epee((0.3, 0.5, -0.8), (0.0, 0.9, -0.4), (0.15, 1.0, -0.30)),
            gauche((0.25, 0.5, -0.8), (-0.2, 0.7, -0.6)),
            Colonne=E(18 + 3 * souffle), Torse=E(12 + 2 * souffle), Tete=E(tete + 4 * souffle),
            traine=-6)

    # --- Le balayage : l'epee part de l'arriere droit et balaie jusqu'a gauche.
    arme_cote = pose(
        jambe(G, 30, 44, 0.16), jambe(D, -14, 26, 0.16),
        epee((0.9, -0.3, 0.0), (0.6, -0.6, 0.2), (0.5, -1.0, 0.15)),
        gauche((0.3, 0.8, -0.3), (-0.2, 0.9, 0.0)),
        Bassin=E(0, 0, -10), Colonne=E(6, 0, -20), Torse=E(4, 0, -34), Tete=E(-4, 0, 40), traine=8)
    arme_cote_fort = am.avec(arme_cote, epee((0.9, -0.5, 0.1), (0.5, -0.8, 0.3), (0.3, -1.0, 0.25)),
                             Torse=E(4, 0, -42), Tete=E(-4, 0, 46))
    balaie_droite = pose(
        jambe(G, 34, 48, 0.16), jambe(D, -16, 24, 0.16),
        epee((1.0, 0.2, -0.1), (0.9, 0.3, 0.0), (1.0, 0.1, 0.04)),
        gauche((0.4, 0.5, -0.6), (0.2, 0.7, -0.4)),
        Colonne=E(8, 0, -8), Torse=E(6, 0, -14), Tete=E(-6, 0, 16), traine=8)
    balaie_devant = pose(
        jambe(G, 40, 52, 0.16), jambe(D, -20, 22, 0.16),
        epee((0.4, 0.9, -0.1), (0.1, 1.0, 0.0), (0.0, 1.0, 0.0)),
        gauche((0.5, 0.2, -0.8), (0.4, 0.3, -0.7)),
        Colonne=E(12, 0, 8), Torse=E(8, 0, 16), Tete=E(-8, 0, -16), traine=8)
    balaie_gauche = pose(
        jambe(G, 42, 54, 0.16), jambe(D, -22, 22, 0.16),
        epee((-0.2, 0.9, -0.1), (-0.7, 0.6, 0.0), (-1.0, 0.2, -0.04)),
        gauche((0.6, -0.2, -0.7), (0.6, -0.3, -0.5)),
        Bassin=E(0, 0, 10), Colonne=E(10, 0, 20), Torse=E(8, 0, 40), Tete=E(-6, 0, -42), traine=8)

    # --- Le combo : en travers vers le bas, retour de l'autre cote, puis de haut en bas.
    coupe_bas_gauche = pose(
        jambe(G, 44, 58, 0.16), jambe(D, -22, 24, 0.16),
        epee((-0.1, 0.8, -0.5), (-0.6, 0.6, -0.5), (-0.9, 0.5, -0.32)),
        gauche((0.6, -0.2, -0.7), (0.6, -0.3, -0.5)),
        Colonne=E(18, 0, 18), Torse=E(12, 0, 34), Tete=E(-14, 0, -36), traine=8)
    elan_gauche = am.avec(coupe_bas_gauche,
                          epee((-0.3, 0.6, 0.3), (-0.8, 0.2, 0.5), (-0.8, -0.5, 0.5)),
                          Colonne=E(8, 0, 24), Torse=E(6, 0, 44), Tete=E(-6, 0, -46))
    revers_droite = pose(
        jambe(G, 30, 46, 0.16), jambe(D, -8, 30, 0.16),
        epee((0.9, 0.3, 0.1), (1.0, 0.0, 0.1), (1.0, -0.2, 0.1)),
        gauche((0.3, 0.7, -0.5), (-0.2, 0.8, -0.3)),
        Colonne=E(8, 0, -14), Torse=E(6, 0, -30), Tete=E(-6, 0, 32), traine=8)
    epee_levee = pose(
        jambe(G, 22, 36, 0.16), jambe(D, -6, 22, 0.16),
        epee((0.3, 0.2, 1.0), (0.0, -0.3, 1.0), (0.0, -0.55, 1.0)),
        am.bras(G, (0.3, 0.3, 1.0), (-0.5, 0.0, 1.0)),
        Colonne=E(-14), Torse=E(-10), Tete=E(14), traine=-8)
    ecrase = pose(
        jambe(G, 52, 74, 0.16), jambe(D, -24, 34, 0.14, talon=20),
        epee((0.2, 1.0, -0.3), (0.0, 0.9, -0.6), (0.0, 1.0, -0.40)),
        gauche((0.2, 1.0, -0.3), (-0.3, 0.8, -0.6)),
        Colonne=E(34), Torse=E(20), Tete=E(-28), traine=24)

    # --- La charge : ramasse sur lui-meme, puis lance en avant, l'epee comme une lance.
    ramasse = pose(
        jambe(G, 52, 84, 0.14), jambe(D, -22, 44, 0.14, talon=30),
        epee((0.3, -0.5, -0.7), (0.2, 0.5, -0.5), (0.0, 1.0, 0.04)),
        gauche((0.2, 0.8, -0.4), (-0.3, 0.9, 0.0)),
        Colonne=E(28), Torse=E(14), Tete=E(-32), traine=-4)

    def fonce(pas: float) -> dict:
        return pose(
            jambe(G, 58 - 80 * pas, 50, 0.12, talon=30 * pas),
            jambe(D, -30 + 80 * pas, 40, 0.12, talon=30 * (1 - pas)),
            epee((0.2, 0.9, -0.2), (0.0, 1.0, 0.0), (0.0, 1.0, 0.0)),
            gauche((0.5, -0.6, -0.5), (0.5, -0.7, -0.2)),
            Colonne=E(38), Torse=E(16), Tete=E(-44), traine=50)

    # --- Le saut : accroupi, puis en l'air l'epee au-dessus de la tete, puis l'ecrasement.
    accroupi = pose(
        jambe(G, 70, 118, 0.18), jambe(D, 62, 112, 0.18),
        epee((0.5, -0.4, -0.7), (0.4, 0.2, -0.6), (0.6, -0.6, 0.3)),
        gauche((0.4, 0.4, -0.8), (0.0, 0.7, -0.5)),
        Colonne=E(30), Torse=E(16), Tete=E(-30), traine=-10)
    en_l_air = pose(
        jambe(G, 60, 96, 0.16), jambe(D, 10, 70, 0.14),
        epee((0.3, 0.2, 1.0), (0.0, -0.3, 1.0), (0.0, -0.6, 1.0)),
        am.bras(G, (0.3, 0.3, 1.0), (-0.5, 0.0, 1.0)),
        Colonne=E(-16), Torse=E(-10), Tete=E(20), traine=40)
    retombe = pose(
        jambe(G, 76, 110, 0.20), jambe(D, 40, 104, 0.18, talon=30),
        epee((0.2, 1.0, -0.4), (0.0, 0.8, -0.7), (0.0, 1.0, -0.34)),
        gauche((0.3, 0.8, -0.6), (-0.2, 0.6, -0.8)),
        Colonne=E(36), Torse=E(22), Tete=E(-20), traine=-20)

    # --- Le rugissement : il se cambre, les bras ecartes.
    inspire = am.avec(base, jambe(G, 30, 50, 0.18), jambe(D, 16, 40, 0.18),
                      Colonne=E(22), Torse=E(14), Tete=E(16))

    def hurle(secousse: float) -> dict:
        return pose(
            jambe(G, 22, 36, 0.24), jambe(D, 10, 28, 0.24),
            epee((1.0, -0.1, -0.2), (0.9, 0.1, 0.0), (0.9, 0.2, 0.5 + 0.1 * secousse)),
            gauche((1.0, 0.0, -0.3 + 0.1 * secousse), (0.9, 0.3, 0.2)),
            Colonne=E(-16 - 3 * secousse), Torse=E(-12), Tete=E(-22 - 6 * secousse), traine=-16)

    recule = am.avec(base, epee((0.8, -0.3, -0.4), (0.7, 0.0, -0.3), (0.8, 0.3, 0.2)),
                     gauche((0.9, -0.3, -0.2), (0.8, -0.1, 0.0)),
                     Colonne=E(-22), Torse=E(-14), Tete=E(-20))
    effondre = am.avec(a_genoux(0.0, 44), epee((0.3, 0.3, -0.9), (0.1, 0.6, -0.8), (0.3, 1.0, -0.22)),
                       gauche((0.3, 0.1, -1.0), (0.1, 0.2, -1.0)), Colonne=E(30), Torse=E(20))

    return [
        ("repos-loop", 3.0, [cle(0.0, attente(0.0)), cle(1.5, attente(1.0)), cle(3.0, attente(0.0))]),
        marche(),
        ("apparition", 1.2, [
            cle(0.0, a_genoux(0.0, 40)), cle(0.45, a_genoux(1.0, 30)),
            cle(0.85, am.avec(base, Colonne=E(-6), Torse=E(-4), Tete=E(-8))), cle(1.2, base)]),
        ("rugissement", 1.6, [
            cle(0.0, base), cle(0.3, inspire), cle(0.5, hurle(0.0)), cle(0.7, hurle(1.0)),
            cle(0.9, hurle(0.0)), cle(1.1, hurle(1.0)), cle(1.3, hurle(0.0)), cle(1.6, base)]),

        ("preparation", 0.9, [cle(0.0, base), cle(0.5, arme_cote), cle(0.9, arme_cote_fort)]),
        ("attaque", 0.8, [
            cle(0.0, arme_cote_fort), cle(0.05, balaie_droite),
            cle(0.09, balaie_devant), cle(0.14, balaie_gauche),
            cle(0.45, am.avec(balaie_gauche, Torse=E(8, 0, 46))), cle(0.8, base)]),

        ("combo_1", 0.45, [
            cle(0.0, arme_cote_fort), cle(0.06, balaie_devant, deplace=(0.0, 0.2)),
            cle(TOUCHE_COMBO_1 + 0.02, coupe_bas_gauche, deplace=(0.0, 0.3)),
            cle(0.45, coupe_bas_gauche, deplace=(0.0, 0.3))]),
        ("combo_2", 0.5, [
            cle(0.0, coupe_bas_gauche), cle(0.12, elan_gauche),
            cle(0.2, balaie_devant, deplace=(0.0, 0.2)),
            cle(TOUCHE_COMBO_2 + 0.04, revers_droite, deplace=(0.0, 0.3)),
            cle(0.5, revers_droite, deplace=(0.0, 0.3))]),
        ("combo_3", 1.15, [
            cle(0.0, revers_droite), cle(0.3, epee_levee), cle(0.36, epee_levee),
            cle(TOUCHE_COMBO_3 + 0.02, ecrase, deplace=(0.0, 0.4)),
            cle(0.8, ecrase, deplace=(0.0, 0.4)), cle(1.15, base)]),

        ("charge_prep", 0.75, [cle(0.0, base), cle(0.4, ramasse), cle(0.75, ramasse, deplace=(0.0, -0.15))]),
        ("charge-loop", 0.3, [cle(0.0, fonce(0.0)), cle(0.15, fonce(1.0)), cle(0.3, fonce(0.0))]),

        ("saut_prep", 0.5, [cle(0.0, base), cle(0.3, accroupi), cle(0.5, accroupi)]),
        ("saut", 1.7, [
            cle(0.0, accroupi), cle(0.14, en_l_air), cle(DUREE_VOL - 0.14, en_l_air),
            cle(DUREE_VOL, retombe), cle(1.4, retombe), cle(1.7, base)]),

        ("genoux-loop", 1.6, [cle(0.0, a_genoux(0.0)), cle(0.8, a_genoux(1.0)), cle(1.6, a_genoux(0.0))]),
        ("mort", 2.0, [
            cle(0.0, base), cle(0.15, recule, deplace=(0.0, -0.2)),
            cle(0.6, am.avec(inspire, Tete=E(30)), deplace=(0.0, -0.1)),
            cle(1.0, a_genoux(0.0, 20)), cle(1.5, effondre), cle(2.0, effondre)]),
    ]


ANIMATIONS: dict = {"chevalier_neant": chevalier_neant}
