"""Le heros, fabrique piece par piece.

Reperes a connaitre (ceux de Blender) :
- Z monte vers le haut, les pieds sont a Z = 0.
- Le heros regarde vers -Y (c'est la vue "de face" de Blender, touche 1).
- Sa main gauche est du cote +X.
- 1 unite = 1 metre. Le heros mesure 2 m avec les cheveux.

Pour changer une proportion, on change un chiffre ici et on relance generer.py.
"""

import math
import random

from mathutils import Matrix, Vector

import outils_modele as om
from outils_modele import S, loft

V = Vector

# Les bras sont ecartes du corps de cet angle (0 = bras a l'horizontale, la
# "pose en T"). 40 degres donne une "pose en A", la plus simple pour poser
# un squelette ensuite.
ANGLE_BRAS: float = 40.0

# Le poing : ou commencent les doigts (apres le poignet) et le rayon du creux ou
# se loge un manche d'arme. Le centre du creux est `P(LONGUEUR_BRAS + DEBUT_DOIGTS, 0, RAYON_POING)`.
DEBUT_DOIGTS: float = 0.098
RAYON_POING: float = 0.027

EPAULE_X: float = 0.225
EPAULE_Z: float = 1.625
LONGUEUR_BRAS: float = 0.63      # de l'epaule au poignet
ECHELLE_TETE: float = 1.10
DEVANT = V((0.0, -1.0, 0.0))


def palette() -> dict:
    """Toutes les couleurs du heros au meme endroit."""
    m = om.materiau
    return {
        "peau": m("Peau", "#eec2a2", 0.75),
        "cheveux": m("Cheveux", "#1c1d2e", 0.55),
        "meche": m("MecheClaire", "#cfd8ff", 0.5, lueur="#8fa8ff", force_lueur=0.6),
        "manteau": m("Manteau", "#23263a", 0.85),
        "tunique": m("Tunique", "#4b5170", 0.8),
        "pantalon": m("Pantalon", "#343950", 0.85),
        "bottes": m("Bottes", "#191a24", 0.6),
        "semelle": m("Semelle", "#0e0e14", 0.9),
        "cuir": m("Cuir", "#5a4034", 0.7),
        "metal": m("Metal", "#7f89a8", 0.35, metal=0.9),
        "cape": m("Cape", "#4a2f8a", 0.85),
        "lueur": m("LueurBleue", "#1a6fd6", 0.4, lueur="#38b6ff", force_lueur=5.0),
        "blanc_oeil": m("BlancOeil", "#f3f5ff", 0.5),
        "iris": m("Iris", "#2f8dff", 0.3, lueur="#49b4ff", force_lueur=1.0),
        "trait": m("Trait", "#0d0d14", 0.7),
        "bouche": m("Bouche", "#8c5a50", 0.7),
    }


def repere_bras(cote: float, angle: float = ANGLE_BRAS, epaule=None):
    """Donne de quoi placer un point le long d'un bras.

    cote : +1 pour le bras gauche, -1 pour le droit.
    Renvoie une fonction P(t, f, h) :
      t = distance depuis l'epaule, f = decalage vers l'avant,
      h = decalage vers la paume.
    """
    a = math.radians(angle)
    if epaule is None:
        epaule = V((cote * EPAULE_X, 0.0, EPAULE_Z))
    d = V((cote * math.cos(a), 0.0, -math.sin(a)))       # le long du bras
    paume = V((-cote * math.sin(a), 0.0, -math.cos(a)))  # cote paume

    def P(t: float, f: float = 0.0, h: float = 0.0) -> Vector:
        return epaule + d * t + DEVANT * f + paume * h

    return P, d, paume


def construire_heros(angle_bras: float = ANGLE_BRAS) -> list:
    """Fabrique toutes les pieces du heros et renvoie leur liste."""
    om.utiliser_collection("Heros")
    M = palette()
    pieces = []

    def A(objet):
        pieces.append(objet)
        return objet

    # ---------------------------------------------------------------- torse
    A(loft("Bassin", [
        S((0, 0.005, 0.975), 0.03, 0.03),
        S((0, 0.005, 1.00), 0.135, 0.092, 0.102),
        S((0, 0.005, 1.08), 0.163, 0.102, 0.117),
        S((0, 0.000, 1.15), 0.158, 0.097, 0.107),
        S((0, 0.000, 1.17), 0.10, 0.06, 0.07),
    ], M["pantalon"], seg=16, subdiv=1))
    A(loft("Torse", [
        S((0, 0.000, 1.12), 0.10, 0.06, 0.07),
        S((0, 0.000, 1.16), 0.155, 0.095, 0.105),
        S((0, 0.000, 1.27), 0.130, 0.082, 0.088),
        S((0, 0.000, 1.40), 0.160, 0.102, 0.098),
        S((0, 0.000, 1.52), 0.190, 0.120, 0.108),
        S((0, 0.005, 1.62), 0.195, 0.105, 0.102),
        S((0, 0.010, 1.672), 0.130, 0.076, 0.082),
        S((0, 0.012, 1.692), 0.052, 0.047, 0.048),
    ], M["tunique"], seg=16, subdiv=1))
    torse = pieces[-1]

    A(loft("Cou", [
        S((0, 0.012, 1.64), 0.050, 0.048),
        S((0, 0.008, 1.72), 0.047, 0.046),
        S((0, 0.004, 1.77), 0.046, 0.046),
    ], M["peau"], seg=12, subdiv=1))

    # ----------------------------------------------------------------- tete
    # On fabrique la tete a part, puis on l'agrandit un peu : une tete
    # legerement trop grosse, c'est ce qui donne l'air "dessin anime".
    debut_tete = len(pieces)
    tete = A(loft("Tete", [
        S((0, -0.046, 1.712), 0.010, 0.008),
        S((0, -0.034, 1.720), 0.036, 0.026, 0.040),
        S((0, -0.014, 1.746), 0.070, 0.066, 0.070),
        S((0, -0.002, 1.785), 0.092, 0.092, 0.094),
        S((0, 0.002, 1.835), 0.100, 0.099, 0.104),
        S((0, 0.004, 1.885), 0.100, 0.097, 0.110),
        S((0, 0.006, 1.928), 0.084, 0.080, 0.096),
        S((0, 0.008, 1.955), 0.050, 0.046, 0.060),
        S((0, 0.008, 1.965), 0.012, 0.012),
    ], M["peau"], seg=16, subdiv=2))

    for cote in (1, -1):
        A(om.sphere("Oreille", (cote * 0.098, 0.014, 1.812), (0.011, 0.020, 0.030),
                    M["peau"], seg=10, anneaux=6))
    A(om.sphere("Nez", (0, -0.0885, 1.789), (0.0045, 0.012, 0.014), M["peau"],
                seg=8, anneaux=6))

    _visage(A, M, tete)
    _cheveux(A, M)
    pivot = V((0.0, 0.0, 1.715))
    grossir = (Matrix.Translation(pivot) @ Matrix.Scale(ECHELLE_TETE, 4)
               @ Matrix.Translation(-pivot))
    for objet in pieces[debut_tete:]:
        objet.data.transform(grossir)

    # --------------------------------------------------------------- jambes
    for cote in (1, -1):
        x = cote * 0.095
        A(loft("Jambe", [
            S((x, 0.005, 0.10), 0.048, 0.048),
            S((x, 0.005, 0.30), 0.064, 0.056, 0.070),
            S((x, 0.000, 0.50), 0.060, 0.058, 0.058),
            S((x, -0.004, 0.56), 0.065, 0.066, 0.058),
            S((x * 1.03, 0.000, 0.80), 0.086, 0.086, 0.086),
            S((x * 1.06, 0.004, 0.98), 0.092, 0.090, 0.096),
            S((x * 1.02, 0.004, 1.07), 0.085, 0.082, 0.088),
        ], M["pantalon"], seg=14, subdiv=1))

        # Botte : la tige (autour du mollet) puis le pied.
        A(loft("BotteTige", [
            S((x, 0.008, 0.06), 0.050, 0.050, 0.052),
            S((x, 0.006, 0.16), 0.056, 0.054, 0.058),
            S((x, 0.006, 0.30), 0.067, 0.060, 0.073),
            S((x, 0.004, 0.42), 0.066, 0.064, 0.066),
            S((x, 0.004, 0.455), 0.072, 0.074, 0.070),
        ], M["bottes"], seg=14, subdiv=1))
        haut = (0.0, 0.0, 1.0)
        A(loft("BottePied", [
            S((x, 0.075, 0.050), 0.010, 0.012),
            S((x, 0.062, 0.050), 0.036, 0.046, 0.040, n=2.6),
            S((x, 0.015, 0.050), 0.047, 0.085, 0.040, n=2.6),
            S((x, -0.060, 0.050), 0.050, 0.052, 0.040, n=2.8),
            S((x, -0.130, 0.048), 0.052, 0.036, 0.038, n=2.8),
            S((x, -0.185, 0.044), 0.042, 0.022, 0.034, n=2.6),
            S((x, -0.205, 0.040), 0.012, 0.008),
        ], M["bottes"], seg=14, subdiv=1, ref=haut))
        A(loft("Semelle", [
            S((x, 0.080, 0.011), 0.012, 0.008),
            S((x, 0.066, 0.011), 0.039, 0.011, n=3.5),
            S((x, 0.015, 0.011), 0.050, 0.011, n=3.5),
            S((x, -0.060, 0.011), 0.054, 0.011, n=3.5),
            S((x, -0.130, 0.011), 0.056, 0.011, n=3.5),
            S((x, -0.188, 0.011), 0.045, 0.011, n=3.5),
            S((x, -0.210, 0.011), 0.012, 0.008),
        ], M["semelle"], seg=12, subdiv=1, ref=haut))
        for z, r in ((0.395, 0.070), (0.275, 0.072)):
            A(loft("Sangle", [
                S((x, 0.004, z - 0.014), r, r - 0.004, r + 0.004),
                S((x, 0.004, z + 0.014), r, r - 0.004, r + 0.004),
            ], M["cuir"], seg=14, subdiv=0))
            A(om.boite("Boucle", (x + cote * (r + 0.002), 0.0, z),
                       (0.010, 0.026, 0.034), M["metal"], biseau=0.003))
        # Genouillere
        A(om.sphere("Genouillere", (x, -0.040, 0.565), (0.052, 0.040, 0.066),
                    M["metal"], seg=12, anneaux=8,
                    garder=lambda p: p.y < -0.004, epaisseur=0.008))

    # Sangle de cuisse et etui, jambe droite
    A(loft("SangleCuisse", [
        S((-0.099, 0.0, 0.775), 0.086), S((-0.099, 0.0, 0.805), 0.088),
    ], M["cuir"], seg=14, subdiv=0))
    A(om.boite("Etui", (-0.190, 0.0, 0.745), (0.030, 0.062, 0.150), M["cuir"],
               biseau=0.006))
    A(om.boite("EtuiRabat", (-0.196, 0.0, 0.805), (0.026, 0.068, 0.040),
               M["bottes"], biseau=0.005))

    # ----------------------------------------------------------------- bras
    for cote in (1, -1):
        P, d, paume = repere_bras(cote, angle_bras)
        A(loft("Manche", [
            S(P(-0.055), 0.020, 0.020),
            S(P(-0.020), 0.066, 0.064),
            S(P(0.050), 0.074, 0.070),
            S(P(0.180), 0.063, 0.060),
            S(P(0.320), 0.056, 0.054),
            S(P(0.440), 0.055, 0.052),
            S(P(0.580), 0.046, 0.044),
            S(P(0.640), 0.042, 0.040),
        ], M["manteau"], seg=14, subdiv=1))
        A(loft("Brassard", [
            S(P(0.455), 0.062, 0.059), S(P(0.470), 0.064, 0.061),
            S(P(0.600), 0.054, 0.051), S(P(0.622), 0.056, 0.053),
        ], M["metal"], seg=14, subdiv=1))
        A(loft("BrassardLueur", [
            S(P(0.520), 0.0625, 0.0595), S(P(0.534), 0.0615, 0.0585),
        ], M["lueur"], seg=14, subdiv=0))
        _main(A, M, P, d, paume)

    # Epauliere a deux plaques, epaule gauche
    P, d, paume = repere_bras(1, angle_bras)
    tourne = Matrix.Rotation(math.radians(angle_bras), 4, "Y")
    A(om.sphere("EpauliereHaut", P(0.025) - paume * 0.030, (0.098, 0.092, 0.062),
                M["metal"], seg=16, anneaux=10, garder=lambda p: p.z > -0.012,
                epaisseur=0.010, rot=tourne))
    A(om.sphere("EpauliereBas", P(0.120) - paume * 0.022, (0.082, 0.082, 0.056),
                M["manteau"], seg=16, anneaux=10, garder=lambda p: p.z > -0.016,
                epaisseur=0.010, rot=tourne))
    A(om.sphere("EpauliereGemme", P(0.025) - paume * 0.092, (0.020, 0.020, 0.012),
                M["lueur"], seg=10, anneaux=6, rot=tourne))

    # -------------------------------------------------------------- manteau
    _manteau(A, M, torse)
    return pieces


# --------------------------------------------------------------------------

def _visage(A, M, tete) -> None:
    """Yeux, sourcils et bouche : des formes plates collees sur la tete."""
    zo = 1.812   # hauteur des yeux
    g = 1.32     # taille des yeux (1 = petits yeux realistes)
    for cote in (1, -1):
        ex = cote * 0.045

        def p(dx: float, dz: float) -> Vector:
            # dx > 0 : vers l'exterieur du visage
            return V((ex + cote * dx * g, -0.5, zo + dz * g))

        A(om.autocollant("OeilBlanc", [
            p(0.024, 0.004), p(0.008, 0.012), p(-0.014, 0.009),
            p(-0.021, -0.003), p(-0.010, -0.010), p(0.012, -0.009),
        ], tete, M["blanc_oeil"], 0.0020))
        A(om.autocollant("Iris", om.ellipse(ex, zo + 0.0005, 0.0088 * g, 0.0100 * g),
                         tete, M["iris"], 0.0030))
        A(om.autocollant("Pupille", om.ellipse(ex, zo + 0.0005, 0.0036 * g,
                                               0.0054 * g),
                         tete, M["trait"], 0.0040))
        A(om.autocollant("Reflet", om.ellipse(ex - 0.0045, zo + 0.0058, 0.0028,
                                              0.0028, nb=8),
                         tete, M["blanc_oeil"], 0.0050))
        A(om.ruban_colle("Cil", [
            p(0.030, 0.007), p(0.009, 0.0175), p(-0.014, 0.0140), p(-0.0235, -0.002),
        ], [
            p(0.023, 0.003), p(0.008, 0.0105), p(-0.014, 0.0078), p(-0.0205, -0.0045),
        ], tete, M["trait"], 0.0056))
        A(om.ruban_colle("Sourcil", [
            p(0.022, 0.030), p(0.002, 0.0285), p(-0.019, 0.0200),
        ], [
            p(0.022, 0.0265), p(0.002, 0.0235), p(-0.019, 0.0150),
        ], tete, M["cheveux"], 0.0026))
    A(om.ruban_colle("Bouche", [
        V((-0.016, -0.5, 1.7545)), V((0.0, -0.5, 1.7530)), V((0.016, -0.5, 1.7545)),
    ], [
        V((-0.016, -0.5, 1.7522)), V((0.0, -0.5, 1.7502)), V((0.016, -0.5, 1.7522)),
    ], tete, M["bouche"], 0.0020))


def _cheveux(A, M) -> None:
    """Une calotte qui couvre le crane, puis des meches pointues par-dessus."""
    centre = V((0.0, 0.006, 1.862))
    rayons = V((0.100, 0.106, 0.100))
    hasard = random.Random(7)   # toujours les memes "hasards" : resultat stable

    def limite(p) -> bool:
        k = (p.y + 0.11) / 0.22          # 0 devant, 1 derriere
        return p.z > 0.045 - 0.135 * k   # la ligne des cheveux descend derriere

    A(om.sphere("CheveuxCalotte", centre, (0.104, 0.110, 0.105), M["cheveux"],
                seg=18, anneaux=12, garder=limite))

    bas = V((0.0, 0.0, -1.0))

    def racine(azimut: float, elevation: float):
        """Un point sur le crane. azimut 0 = devant, 90 = cote gauche."""
        az, el = math.radians(azimut), math.radians(elevation)
        n = V((math.cos(el) * math.sin(az), -math.cos(el) * math.cos(az),
               math.sin(el)))
        point = centre + V((n.x * rayons.x, n.y * rayons.y, n.z * rayons.z)) * 1.01
        return point, n.normalized()

    def meche(nom, azimut, elevation, direction, longueur, largeur,
              chute=0.15, mat=None):
        point, n = racine(azimut, elevation)
        direction = V(direction).normalized()
        sections = []
        for t, kl, ke in ((0.0, 0.55, 0.6), (0.28, 1.0, 1.0), (0.55, 0.82, 0.8),
                          (0.8, 0.48, 0.5), (1.0, 0.05, 0.08)):
            c = point + direction * (longueur * t) + bas * (chute * longueur * t * t)
            sections.append(S(c, largeur * kl, largeur * 0.36 * ke))
        A(loft(nom, sections, mat or M["cheveux"], seg=6, subdiv=1, ref=n))

    def le_long_du_crane(azimut: float, elevation: float) -> Vector:
        """La direction qui descend le long du crane, en partant du sommet."""
        az, el = math.radians(azimut), math.radians(elevation)
        return V((math.sin(el) * math.sin(az), -math.sin(el) * math.cos(az),
                  -math.cos(el)))

    # Frange : elle retombe sur le front, balayee vers la gauche du heros.
    franges = [(-62, 0.075), (-44, 0.085), (-27, 0.092), (-10, 0.118),
               (6, 0.098), (22, 0.090), (40, 0.086), (58, 0.078)]
    for i, (az, lon) in enumerate(franges):
        point, n = racine(az, 50)
        direction = le_long_du_crane(az, 50) + n * 0.22 + V((0.30, 0.0, 0.0))
        meche("Frange", az, 50, direction, lon, 0.030, chute=0.10,
              mat=M["meche"] if i == 5 else None)

    # Cotes : devant les oreilles.
    for cote in (1, -1):
        for az, lon in ((76, 0.118), (96, 0.105)):
            point, n = racine(cote * az, 30)
            meche("MecheCote", cote * az, 30,
                  le_long_du_crane(cote * az, 30) + n * 0.18 + V((0, -0.12, 0)),
                  lon, 0.028, chute=0.08)

    # Le reste du crane : des rangees de meches qui partent du sommet et
    # descendent en se decollant un peu, comme des ecailles pointues.
    rangees = [
        # elevation, azimuts (debut, fin, pas), longueur, decollement
        (70, (75, 300, 42), 0.095, 0.42),
        (52, (70, 291, 31), 0.100, 0.34),
        (30, (112, 249, 27), 0.105, 0.36),
        (8, (118, 243, 31), 0.100, 0.36),
        (-14, (132, 229, 32), 0.080, 0.30),
    ]
    for el, (debut, fin, pas), lon, decolle in rangees:
        for az in range(debut, fin, pas):
            az2 = az + hasard.uniform(-7, 7)
            point, n = racine(az2, el)
            if el >= 60:   # tout en haut : les meches filent vers l'arriere
                direction = n * 0.5 + V((hasard.uniform(-0.25, 0.25), 0.9, 0.1))
            else:
                direction = (le_long_du_crane(az2, el) + n * decolle
                             + V((hasard.uniform(-0.2, 0.2), 0.12, 0.0)))
            meche("Meche", az2, el, direction, lon * hasard.uniform(0.85, 1.2),
                  0.034, chute=0.06)

    # Trois epis rebelles au sommet, pour la silhouette.
    for az, el, lon in ((150, 62, 0.085), (205, 70, 0.095), (250, 55, 0.075)):
        point, n = racine(az, el)
        meche("Epi", az, el, n * 0.8 + V((0.0, 0.7, 0.25)), lon, 0.026, chute=0.25)


def _main(A, M, P, d, paume) -> None:
    """Une main gantee : la paume, quatre doigts et le pouce."""
    poignet = LONGUEUR_BRAS
    A(loft("Paume", [
        S(P(poignet - 0.010), 0.022, 0.028, n=2.4),
        S(P(poignet + 0.030), 0.020, 0.042, n=2.6),
        S(P(poignet + 0.090), 0.017, 0.045, n=2.8),
        S(P(poignet + 0.108), 0.012, 0.042, n=2.6),
    ], M["bottes"], seg=12, subdiv=1))
    # Les doigts s'enroulent autour d'un manche : chacun suit un arc de cercle
    # (rayon RAYON_POING) dont le centre est le creux du poing, la ou l'arme se
    # tient. Les doigts sont assez longs pour faire un demi-tour : le bout du
    # doigt revient vers la paume, comme dans un vrai poing ferme.
    t0 = poignet + DEBUT_DOIGTS
    doigts = ((0.031, 0.075), (0.0105, 0.084), (-0.010, 0.077), (-0.030, 0.062))
    # Les articulations : le doigt est un peu plus gros aux 3 jointures.
    rayons = ((0.0, 0.0118), (0.18, 0.0112), (0.32, 0.0120), (0.52, 0.0108),
              (0.68, 0.0114), (0.86, 0.0100), (1.0, 0.0070))
    for avant, longueur in doigts:
        sections = []
        for q, r in rayons:
            angle = q * longueur / RAYON_POING
            sections.append(S(P(t0 + RAYON_POING * math.sin(angle), avant,
                                RAYON_POING * (1.0 - math.cos(angle))), r))
        A(loft("Doigt", sections, M["bottes"], seg=6, subdiv=1))

    # Le pouce passe par-dessus, du cote de l'index, et se referme sur les doigts.
    cote_pouce = 0.052
    chemin = [P(poignet + 0.030, cote_pouce - 0.006, 0.000), P(poignet + 0.060, cote_pouce, 0.004)]
    for angle in (0.55 * math.pi, 0.80 * math.pi, 1.02 * math.pi):
        chemin.append(P(t0 + RAYON_POING * math.sin(angle), cote_pouce - 0.004,
                        RAYON_POING * (1.0 - math.cos(angle))))
    rayons_pouce = (0.0150, 0.0142, 0.0132, 0.0120, 0.0080)
    A(loft("Pouce", [S(point, r) for point, r in zip(chemin, rayons_pouce)],
           M["bottes"], seg=6, subdiv=1, ref=paume))

    # Une manchette en cuir au poignet, qui cache la jonction avec l'avant-bras.
    A(loft("Manchette", [
        S(P(poignet - 0.040), 0.050, 0.047), S(P(poignet - 0.030), 0.052, 0.049),
        S(P(poignet - 0.006), 0.050, 0.047),
    ], M["cuir"], seg=14, subdiv=0))


def _manteau(A, M, torse) -> None:
    """Le long manteau ouvert, le col, la ceinture et la demi-cape."""

    def ouvert_devant(ecart: float):
        return (90 + ecart, 450 - ecart)

    # Haut du manteau : il fait le tour du torse et s'ouvre en V devant.
    A(loft("ManteauHaut", [
        S((0, 0.002, 1.140), 0.176, 0.112, 0.122, arc=ouvert_devant(9)),
        S((0, 0.000, 1.270), 0.152, 0.098, 0.104, arc=ouvert_devant(8)),
        S((0, 0.000, 1.400), 0.182, 0.118, 0.114, arc=ouvert_devant(15)),
        S((0, 0.000, 1.520), 0.212, 0.137, 0.124, arc=ouvert_devant(23)),
        S((0, 0.004, 1.620), 0.212, 0.120, 0.116, arc=ouvert_devant(29)),
        S((0, 0.008, 1.672), 0.160, 0.094, 0.100, arc=ouvert_devant(34)),
    ], M["manteau"], seg=24, subdiv=1, epaisseur=0.012))

    # Bas du manteau : deux pans, fendus devant et derriere pour que
    # chaque pan suive sa jambe quand le heros courra.
    for cote in (1, -1):
        def pan(devant: float, derriere: float):
            if cote > 0:
                return (-90 + derriere, 90 - devant)
            return (90 + devant, 270 - derriere)

        niveaux = [
            (0.600, 0.292, 0.186, 0.262, 31, 7),
            (0.800, 0.250, 0.160, 0.205, 24, 5),
            (1.000, 0.214, 0.138, 0.160, 17, 3),
            (1.100, 0.190, 0.120, 0.134, 12, 1),
            (1.175, 0.176, 0.112, 0.122, 9, 0.5),
        ]
        A(loft("ManteauPan", [
            S((0, 0.002, z), rx, ryf, ryb, arc=pan(gd, gb))
            for z, rx, ryf, ryb, gd, gb in niveaux
        ], M["manteau"], seg=14, subdiv=1, epaisseur=0.012))
        A(loft("ManteauLisere", [
            S((0, 0.002, 0.625), 0.293, 0.187, 0.260, arc=pan(30.5, 6.5)),
            S((0, 0.002, 0.650), 0.288, 0.184, 0.254, arc=pan(30, 6.5)),
        ], M["lueur"], seg=14, subdiv=1, epaisseur=0.004))

    # Col montant
    A(loft("Col", [
        S((0, 0.010, 1.630), 0.110, 0.086, 0.100, arc=ouvert_devant(42)),
        S((0, 0.012, 1.690), 0.120, 0.096, 0.112, arc=ouvert_devant(50)),
        S((0, 0.016, 1.748), 0.150, 0.118, 0.140, arc=ouvert_devant(62)),
    ], M["manteau"], seg=18, subdiv=1, epaisseur=0.010))

    # Ceinture, boucle et sacoches
    A(loft("Ceinture", [
        S((0, 0.002, 1.128), 0.186, 0.121, 0.131, n=2.2),
        S((0, 0.002, 1.134), 0.190, 0.125, 0.135, n=2.2),
        S((0, 0.002, 1.184), 0.186, 0.121, 0.131, n=2.2),
        S((0, 0.002, 1.190), 0.180, 0.116, 0.126, n=2.2),
    ], M["cuir"], seg=20, subdiv=0))
    A(om.boite("BoucleCeinture", (0, -0.126, 1.160), (0.066, 0.018, 0.056),
               M["metal"], biseau=0.005))
    A(om.boite("BoucleGemme", (0, -0.137, 1.160), (0.026, 0.010, 0.026),
               M["lueur"], biseau=0.003, rot=om.rot("Y", 45)))
    A(om.boite("Sacoche", (0.172, -0.045, 1.105), (0.050, 0.075, 0.085), M["cuir"],
               biseau=0.008, rot=om.rot("Z", -24)))
    A(om.boite("SacocheRabat", (0.180, -0.048, 1.132), (0.052, 0.080, 0.036),
               M["bottes"], biseau=0.006, rot=om.rot("Z", -24)))
    A(om.boite("SacocheDos", (-0.085, 0.137, 1.105), (0.090, 0.045, 0.075),
               M["cuir"], biseau=0.008, rot=om.rot("Z", -12)))

    # Embleme lumineux sur la poitrine : un losange
    A(om.autocollant("Embleme", [
        V((0.0, -0.5, 1.545)), V((0.022, -0.5, 1.505)),
        V((0.0, -0.5, 1.465)), V((-0.022, -0.5, 1.505)),
    ], torse, M["lueur"], 0.003))

    # Demi-cape dechiree, accrochee dans le dos cote droit
    A(loft("Cape", [
        S((-0.02, 0.010, 0.930), 0.290, 0.20, 0.262, arc=(196, 326), zig=0.075),
        S((-0.02, 0.010, 1.100), 0.272, 0.20, 0.232, arc=(198, 324)),
        S((-0.02, 0.008, 1.300), 0.250, 0.20, 0.196, arc=(200, 322)),
        S((-0.02, 0.006, 1.500), 0.238, 0.20, 0.160, arc=(202, 320)),
        S((-0.02, 0.006, 1.640), 0.216, 0.20, 0.140, arc=(204, 318)),
        S((-0.01, 0.008, 1.690), 0.160, 0.20, 0.118, arc=(206, 316)),
    ], M["cape"], seg=18, subdiv=1, epaisseur=0.008))
    A(om.cylindre("CapeAttache", (-0.170, -0.090, 1.615), 0.026, 0.014, M["metal"],
                  seg=10, rot=om.rot("X", 78)))
    A(om.sphere("CapeGemme", (-0.170, -0.100, 1.617), (0.013, 0.008, 0.013),
                M["lueur"], seg=8, anneaux=6))
