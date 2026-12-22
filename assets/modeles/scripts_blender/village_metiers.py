# village_metiers.py : les lieux de travail et les objets du village d'accueil.
#
# L'armurier, l'écurie, la fontaine, l'étal du marché, le puits, les charrettes...
# Ce sont les objets du premier village : ils gardent leur place et leurs
# mesures, parce que des scripts du jeu comptent dessus (`fontaine_vivante.gd`
# pour l'eau, `geste_du_marteau.gd` pour l'enclume, les marqueurs pour les
# chevaux et les marchands). Tout ce fichier est en coordonnées de BLENDER
# (z vers le haut, y vers le nord), voir `village_outils.py`.

import math
import random

from mathutils import Vector

import village_maisons as m
import village_outils as o
from village_outils import b, boule, foin, kit, marqueur, nappe, piece_de_bois, placer, secteur, solide, t, toile, tour_de_potier


def fontaine(x, y):
    """La fontaine de la grand-rue : un bassin à huit pans sur une marche,
    une colonne moulurée, deux vasques l'une sur l'autre et une pomme de pin
    au sommet. L'eau déborde de la vasque du haut, coule par quatre becs dans
    le bassin. L'eau elle-même (les surfaces) est rangée à part (`EAUX`) :
    dans Godot, un shader la fait bouger, et des particules font les jets."""
    placer(x, y, 0)
    huit = [i * math.tau / 8 + math.pi / 8 for i in range(9)]
    for i in range(8):
        a1, a2 = huit[i], huit[i + 1]
        # La marche autour, puis la paroi du bassin et ses moulures.
        secteur(2.3, 2.95, a1 + 0.004, a2 - 0.004, -0.05, 0.08, "PierreTaille", segments=1)
        secteur(2.0, 2.35, a1, a2, 0.08, 0.62, "PierreTaille", segments=1)
        secteur(2.33, 2.43, a1, a2, 0.08, 0.2, "PierreTaille", segments=1)          # Le socle.
        secteur(2.33, 2.4, a1, a2, 0.46, 0.52, "PierreTaille", segments=1)          # Le cordon.
        secteur(1.96, 2.47, a1, a2, 0.62, 0.71, "PierreTaille", segments=1)         # La margelle,
        secteur(2.0, 2.43, a1, a2, 0.71, 0.75, "PierreTaille", segments=1)          # et son arrondi.
        # Un panneau creusé sur chaque face : un cadre de quatre baguettes.
        milieu = (a1 + a2) / 2
        rx, ry = math.cos(milieu), math.sin(milieu)
        r_face = 2.35 * math.cos(math.pi / 8) + 0.012
        for dz, haut in ((0.235, 0.025), (0.43, 0.025)):
            b((rx * r_face, ry * r_face, dz), (1.1, 0.025, haut), "PierreTaille",
              tourne=(0, 0, math.degrees(milieu) + 90), biseau=0.0)
        for dl in (-0.54, 0.54):
            b((rx * r_face - ry * dl, ry * r_face + rx * dl, 0.333), (0.025, 0.025, 0.2), "PierreTaille",
              tourne=(0, 0, math.degrees(milieu) + 90), biseau=0.0)
    # La colonne et la vasque du bas (tournées).
    tour_de_potier([(0.56, 0.0), (0.56, 0.22), (0.47, 0.3), (0.4, 0.34), (0.33, 0.44), (0.28, 0.6), (0.26, 1.25),
                    (0.31, 1.3), (0.31, 1.37), (0.26, 1.42), (0.24, 1.56)], "PierreTaille", cotes=28)
    tour_de_potier([(0.2, 1.52), (0.36, 1.6), (0.72, 1.75), (0.98, 1.89), (1.09, 1.96), (1.1, 2.03), (1.04, 2.06),
                    (0.99, 2.0), (0.62, 1.95), (0.3, 1.94)], "PierreTaille", cotes=32)
    # Quatre becs sous la vasque : une petite tête ronde, une gargouille.
    for k in range(4):
        a = k * math.tau / 4 + math.pi / 4
        ca, sa = math.cos(a), math.sin(a)
        boule((ca * 1.04, sa * 1.04, 1.86), (0.12, 0.12, 0.11), "PierreTaille", finesse=2)
        t((ca * 1.1, sa * 1.1, 1.85), (ca * 1.27, sa * 1.27, 1.83), 0.045, 0.035, "PierreTaille", cotes=8)
        marqueur("FontaineBec_%d" % k, ca * 1.27, sa * 1.27, 1.83, math.degrees(a))
    # La colonne du haut, la petite vasque, la pomme de pin.
    tour_de_potier([(0.16, 1.93), (0.14, 2.1), (0.11, 2.42), (0.15, 2.47), (0.15, 2.52), (0.12, 2.57)],
                   "PierreTaille", cotes=20)
    tour_de_potier([(0.1, 2.54), (0.26, 2.6), (0.45, 2.7), (0.56, 2.78), (0.57, 2.84), (0.52, 2.86), (0.48, 2.81),
                    (0.2, 2.77)], "PierreTaille", cotes=28)
    tour_de_potier([(0.07, 2.77), (0.11, 2.86), (0.13, 2.96), (0.115, 3.05), (0.075, 3.14), (0.03, 3.2), (0.0, 3.22)],
                   "PierreTaille", cotes=14)
    marqueur("FontaineSommet", 0, 0, 3.22)
    # L'eau : le bassin, la vasque du bas, la vasque du haut.
    for nom, rayon, z, cotes in (("EauBassin", 2.04, 0.52, 8), ("EauVasque", 1.0, 1.995, 32),
                                 ("EauVasqueHaute", 0.5, 2.82, 28)):
        decalage = math.pi / 8 if cotes == 8 else 0.0
        bord = [o.g((rayon * math.cos(decalage + math.tau * i / cotes), rayon * math.sin(decalage + math.tau * i / cotes), z))
                for i in range(cotes)]
        with kit.rangement(nom):
            kit.piece(bord, [tuple(range(cotes))], "Eau", fermee=False, lisse=True)
    marqueur("Fontaine", 0, 0, 0)
    solide((0, 0, 0.6), (4.6, 4.6, 1.2))
    # Deux bancs de pierre.
    for sx in (-1, 1):
        placer(x + sx * 3.6, y + 0.3, 90)
        b((0, 0, 0.42), (1.8, 0.5, 0.1), "PierreTaille", biseau=0.03)
        for dx in (-0.65, 0.65):
            b((dx, 0, 0.2), (0.25, 0.4, 0.4), "PierreTaille", biseau=0.03)
        solide((0, 0, 0.3), (1.8, 0.5, 0.6))
    # Deux bacs de pierre fleuris, devant et derrière.
    for sy in (-1, 1):
        placer(x, y + sy * 3.7, 0)
        b((0, 0, 0.28), (1.7, 0.6, 0.56), "PierreTaille", biseau=0.04)
        b((0, 0, 0.58), (1.8, 0.7, 0.06), "PierreTaille", biseau=0.02)
        b((0, 0, 0.6), (1.6, 0.5, 0.04), "Terreau", biseau=0.0)
        o.massif(0, 0.6, 0, 1.55, 0.5, h=0.42, fleurs=0.7, densite=34)
        solide((0, 0, 0.4), (1.8, 0.7, 0.8))


def tonneau(x, y, z=0.0, couche=False, angle=0.0):
    """Un tonneau de bois cerclé de fer (dans le repère en cours)."""
    if couche:
        a = math.radians(angle)
        d = Vector((math.cos(a), math.sin(a), 0))
        c = Vector((x, y, z + 0.37))
        for k, (r0, r1) in enumerate(((0.3, 0.37), (0.37, 0.3))):
            t(c + d * (-0.45 + k * 0.45), c + d * (k * 0.45), r0, r1, "BoisClair", cotes=12)
        for s in (-0.33, 0.0, 0.33):
            r = 0.385 if s == 0.0 else 0.34
            t(c + d * (s - 0.03), c + d * (s + 0.03), r, r, "Fer", cotes=12)
        return
    # Le ventre du tonneau, en douelles (planches courbes) un peu inégales.
    profil_ventre = [(0.3, 0.0), (0.335, 0.15), (0.362, 0.3), (0.372, 0.45), (0.362, 0.6), (0.335, 0.75), (0.3, 0.9)]
    profil = [(r, z + zz) for r, zz in profil_ventre]
    tour_de_potier(profil, random.choice(("BoisClair", "BoisClair", "BoisSombre")), cotes=16, cx=x, cy=y, lisse=False)
    for zz, r in ((0.1, 0.338), (0.2, 0.355), (0.7, 0.355), (0.8, 0.338)):
        tour_de_potier([(r - 0.01, z + zz - 0.025), (r + 0.006, z + zz - 0.02), (r + 0.006, z + zz + 0.02),
                        (r - 0.01, z + zz + 0.025)], "Fer", cotes=24, cx=x, cy=y)
    t((x, y, z + 0.86), (x, y, z + 0.885), 0.29, 0.29, "BoisSombre", cotes=20)


def caisse(x, y, z, taille, angle, contenu=None):
    b((x, y, z + taille / 2), (taille, taille, taille), "BoisClair", tourne=(0, 0, angle), biseau=0.02)
    for cz in (0.08, taille - 0.08):
        b((x, y, z + cz), (taille + 0.03, taille + 0.03, 0.08), "BoisSombre", tourne=(0, 0, angle), biseau=0.01)
    if contenu is not None:
        for _ in range(7):
            boule((x + random.uniform(-0.25, 0.25) * taille, y + random.uniform(-0.25, 0.25) * taille,
                   z + taille + 0.02), (0.1, 0.1, 0.09), contenu, finesse=1, bosses=0.15)


def sac(x, y, z=0.0, couche=False):
    if couche:
        boule((x, y, z + 0.2), (0.42, 0.28, 0.22), "Toile", finesse=2, bosses=0.06)
    else:
        boule((x, y, z + 0.32), (0.27, 0.24, 0.34), "Toile", finesse=2, bosses=0.06)
        t((x, y, z + 0.6), (x, y, z + 0.72), 0.09, 0.05, "Toile", cotes=8)
        t((x, y, z + 0.6), (x, y, z + 0.64), 0.1, 0.1, "Corde", cotes=8)


def roue(x, y, z, rayon=0.62):
    """Une roue de bois à rayons, cerclée de fer, dans le plan Y-Z."""
    t((x - 0.08, y, z), (x + 0.08, y, z), 0.13, 0.13, "BoisSombre", cotes=10)
    t((x - 0.1, y, z), (x + 0.1, y, z), 0.06, 0.06, "Fer", cotes=8)
    n = 14
    for i in range(n):
        a1, a2 = i * math.tau / n, (i + 1) * math.tau / n
        p1 = (x, y + math.cos(a1) * rayon, z + math.sin(a1) * rayon)
        p2 = (x, y + math.cos(a2) * rayon, z + math.sin(a2) * rayon)
        t(p1, p2, 0.055, 0.055, "BoisSombre", cotes=6)
        q1 = (x, y + math.cos(a1) * (rayon + 0.04), z + math.sin(a1) * (rayon + 0.04))
        q2 = (x, y + math.cos(a2) * (rayon + 0.04), z + math.sin(a2) * (rayon + 0.04))
        t(q1, q2, 0.025, 0.025, "Fer", cotes=5)
    for i in range(8):
        a = i * math.tau / 8 + 0.2
        t((x, y, z), (x, y + math.cos(a) * rayon, z + math.sin(a) * rayon), 0.03, 0.025, "BoisSombre", cotes=6)


def charrette(x, y, angle, charge="Paille"):
    """Une charrette à deux roues, chargée de foin ou de tonneaux."""
    placer(x, y, angle)
    b((0, 0, 0.85), (1.6, 2.6, 0.1), "BoisClair", biseau=0.02)
    for sx in (-1, 1):
        b((sx * 0.78, 0, 1.12), (0.06, 2.6, 0.45), "BoisSombre", biseau=0.01)
        for i in range(5):
            b((sx * 0.8, -1.2 + i * 0.6, 1.05), (0.07, 0.07, 0.55), "BoisSombre", biseau=0.01)
        roue(sx * 0.97, 0.0, 0.62)
        # Les brancards, posés au sol devant.
        piece_de_bois((sx * 0.5, -1.2, 0.85), (sx * 0.45, -3.0, 0.08), 0.08, "BoisSombre", plan="y")
    if charge == "Paille":
        foin((0, 0, 1.3), (0.85, 1.35, 0.6), brins=420)
    else:
        tonneau(-0.35, -0.6, 0.9)
        tonneau(0.35, -0.6, 0.9)
        tonneau(0.0, 0.5, 0.9, couche=True, angle=0)
    solide((0, -0.4, 0.8), (2.2, 3.4, 1.6))


def ratelier_armes(x, y, angle):
    """Un râtelier : deux poteaux, deux barres, des épées et des lances."""
    placer(x, y, angle)
    for cx in (-1.1, 1.1):
        b((cx, 0, 0.95), (0.13, 0.13, 1.9), "BoisSombre", biseau=0.02)
        b((cx, 0, 0.05), (0.2, 0.8, 0.1), "BoisSombre", biseau=0.02)
    for z in (0.45, 1.55):
        b((0, 0, z), (2.35, 0.1, 0.1), "BoisSombre", biseau=0.02)
    for cx in (-0.8, -0.45, -0.1, 0.25):            # Des épées, la pointe en bas.
        b((cx, -0.1, 0.95), (0.06, 0.015, 1.0), "Acier", tourne=(5, 0, 0), biseau=0.005)
        b((cx, -0.15, 1.5), (0.26, 0.04, 0.045), "Laiton", biseau=0.008)
        t((cx, -0.16, 1.52), (cx, -0.18, 1.74), 0.02, 0.02, "Cuir", cotes=8)
        boule((cx, -0.18, 1.77), (0.035, 0.035, 0.035), "Laiton", finesse=1)
    for cx in (0.6, 0.85):                          # Des lances.
        t((cx, -0.1, 0.0), (cx, -0.18, 2.6), 0.022, 0.022, "BoisClair", cotes=8)
        t((cx, -0.18, 2.6), (cx, -0.19, 2.95), 0.045, 0.0, "Acier", cotes=4, lisse=False)
    solide((0, 0, 0.9), (2.5, 0.6, 1.8))


def bouclier(x, y, z, couleur, rayon=0.42, sens=-1):
    """Un bouclier rond de bois peint, cerclé de fer, avec son umbo."""
    t((x, y, z), (x, y + sens * 0.05, z), rayon, rayon, "BoisClair", cotes=18)
    t((x, y + sens * 0.05, z), (x, y + sens * 0.06, z), rayon - 0.02, rayon - 0.02, couleur, cotes=18)
    t((x, y + sens * 0.04, z), (x, y + sens * 0.065, z), rayon + 0.015, rayon + 0.015, "Fer", cotes=18)
    boule((x, y + sens * 0.07, z), (0.1, 0.06, 0.1), "Fer", finesse=2)
    b((x, y + sens * 0.065, z), (0.05, 0.012, rayon * 1.8), "TissuOcre", biseau=0.0)


def armurier():
    """L'armurier : sa maison au fond, un étal couvert d'une toile rouge,
    des râteliers, des boucliers au mur, l'enclume et la forge."""
    X, Y, ANGLE = -24.0, -1.0, 90.0     # La maison regarde l'est (vers la place).
    placer()
    m.maison(X + 2.5, -Y, ANGLE, L=8.0, P=5.0, etages=1, toit="Ardoise", enduit="EnduitOcre", volets="VoletRouge",
             motif="serre", porte_x=-0.2, cheminee=False, avancee=0.0, lucarnes=2, fleuri=0.0)
    with kit.cadre(X + 2.5, 0, -Y, ry=ANGLE):
        m.enseigne(3.4, 4.6, "epee")
    placer(X, Y, ANGLE)
    yf = -2.5
    # L'auvent : une grande toile rouge passée, sur quatre poteaux.
    for px in (-3.8, 3.8):
        b((px, yf - 3.2, 1.3), (0.16, 0.16, 2.6), "BoisSombre", biseau=0.02)
        b((px, yf - 1.6, 2.65), (0.12, 3.4, 0.14), "BoisSombre", tourne=(-9, 0, 0), biseau=0.01)
    for i in range(9):
        x0 = -3.9 + i * 7.8 / 9
        x1 = x0 + 7.8 / 9 + 0.01
        mat = "TissuRouge" if i % 2 == 0 else "TissuOcre"
        za, zb = 2.5, 3.08          # La toile remonte vers la rue, posée sur les pannes.
        toile(((x0, yf + 0.1, za), (x1, yf + 0.1, za), (x1, yf - 3.4, zb), (x0, yf - 3.4, zb)),
              mat, lambda u, v, p: 0.1 * math.sin(math.pi * v), colonnes=2, lignes=6)
        toile(((x0 + 0.015, yf - 3.4, zb), (x1 - 0.025, yf - 3.4, zb), (x1 - 0.025, yf - 3.4, zb - 0.32),
               (x0 + 0.015, yf - 3.4, zb - 0.32)), mat, lambda u, v, p: 0.1 + 0.5 * v, colonnes=2, lignes=2)
    # Le comptoir, et ce qu'il y a dessus.
    b((-0.8, yf - 3.0, 0.92), (4.2, 0.9, 0.08), "BoisClair", biseau=0.01)
    b((-0.8, yf - 3.4, 0.46), (4.2, 0.06, 0.86), "BoisSombre", biseau=0.01)
    for px in (-2.8, 1.2):
        for py in (-2.6, -3.4):
            b((px, yf + py, 0.45), (0.1, 0.1, 0.9), "BoisSombre", biseau=0.01)
    for i in range(5):                                  # Des épées couchées.
        px = -2.4 + i * 0.6
        b((px, yf - 3.0, 0.975), (0.06, 0.85, 0.015), "AcierLame", tourne=(0, 0, 8), biseau=0.003)
        b((px - 0.05, yf - 2.6, 0.98), (0.22, 0.04, 0.03), "Laiton", tourne=(0, 0, 8), biseau=0.005)
    boule((0.6, yf - 2.9, 1.06), (0.16, 0.18, 0.13), "Acier", finesse=2)        # Un casque.
    t((0.6, yf - 2.9, 0.96), (0.6, yf - 2.9, 1.0), 0.18, 0.18, "Acier", cotes=14)
    for dx in (0.95, 1.1):                              # Des dagues.
        b((dx, yf - 3.1, 0.975), (0.04, 0.35, 0.012), "AcierLame", biseau=0.003)
    # Les râteliers, contre la façade et sur le côté.
    ratelier_armes(*o.ici(-1.6, yf - 0.5), ANGLE)
    ratelier_armes(*o.ici(-3.6, yf - 2.0), ANGLE + 90)
    placer(X, Y, ANGLE)
    # Des boucliers pendus à la façade.
    for i, couleur in enumerate(("VoletRouge", "VoletBleu", "TissuOcre", "VoletVert")):
        bouclier(-3.3 + i * 0.95 + (1.9 if i > 1 else 0.0), yf - 0.08, 2.0 + (i % 2) * 0.35, couleur)
    # La forge : un foyer de pierre, ses braises, sa hotte et sa cheminée.
    fx, fy = 2.4, yf - 1.2
    b((fx, fy, 0.45), (1.6, 1.3, 0.9), "PierreTaille", biseau=0.04)
    b((fx, fy, 0.92), (1.7, 1.4, 0.08), "PierreTaille", biseau=0.02)
    for _ in range(14):
        boule((fx + random.uniform(-0.45, 0.45), fy + random.uniform(-0.35, 0.35), 0.97),
              (0.09, 0.09, 0.06), random.choice(("Charbon", "Charbon", "Feu")), finesse=1, bosses=0.3)
    boule((fx, fy, 0.96), (0.42, 0.32, 0.07), "Feu", finesse=2)          # Le cœur de braise.
    marqueur("ForgeFeu", fx, fy, 1.0)
    marqueur("ForgeCheminee", fx, fy + 0.3, 6.3)
    b((fx, fy + 0.1, 2.6), (1.9, 1.6, 1.5), "PierreMaison", effile=(0.45, 0.45), biseau=0.03)   # La hotte.
    b((fx, fy + 0.3, 4.6), (0.75, 0.75, 3.0), "PierreMaison", biseau=0.03)
    b((fx, fy + 0.3, 6.15), (0.95, 0.95, 0.15), "PierreTaille", biseau=0.02)
    for dx in (-0.85, 0.85):
        b((fx + dx, fy - 0.45, 1.4), (0.14, 0.14, 1.1), "PierreTaille", biseau=0.02)
    # Le soufflet, en cuir, à côté.
    b((fx + 1.15, fy, 0.75), (0.5, 0.9, 0.28), "Cuir", effile=(0.6, 0.4), tourne=(90, 0, 0), biseau=0.03)
    t((fx + 1.15, fy - 0.5, 0.75), (fx + 0.8, fy - 0.2, 0.8), 0.04, 0.03, "Fer", cotes=6)
    solide((fx, fy, 1.2), (2.2, 1.6, 2.4))
    # L'enclume sur sa souche, le marteau posé dessus, le baquet d'eau.
    ex, ey = 0.9, yf - 1.9
    t((ex, ey, 0.0), (ex, ey, 0.55), 0.3, 0.27, "BoisSombre", cotes=12)
    b((ex, ey, 0.62), (0.32, 0.26, 0.14), "Fer", biseau=0.02, effile=(0.8, 0.8))
    b((ex, ey, 0.73), (0.2, 0.16, 0.1), "Fer", biseau=0.01)
    b((ex, ey, 0.84), (0.5, 0.2, 0.12), "Fer", biseau=0.015)
    t((ex + 0.25, ey, 0.85), (ex + 0.52, ey, 0.87), 0.075, 0.0, "Fer", cotes=8)
    t((ex - 0.12, ey + 0.02, 0.92), (ex + 0.1, ey + 0.05, 0.92), 0.018, 0.018, "BoisClair", cotes=6)
    b((ex - 0.12, ey + 0.02, 0.93), (0.05, 0.1, 0.05), "Fer", biseau=0.005)
    solide((ex, ey, 0.5), (0.7, 0.7, 1.0))
    marqueur("Enclume", ex + 0.1, ey, 0.92)
    marqueur("Forgeron", ex - 0.05, ey + 0.66, 0.0)                  # Il regarde la rue, l'enclume devant lui.
    marqueur("MarchandArmurier", -1.2, yf - 2.35, 0.0)               # Derrière son comptoir.
    tonneau(fx + 0.4, fy - 1.3)
    t((fx + 0.4, fy - 1.3, 0.8), (fx + 0.4, fy - 1.3, 0.84), 0.3, 0.3, "Eau", cotes=12)
    solide((fx + 0.4, fy - 1.3, 0.5), (0.8, 0.8, 1.0))
    # Une meule à aiguiser.
    gx, gy = -3.0, yf - 3.9
    for dy in (-0.25, 0.25):
        b((gx, gy + dy, 0.4), (0.08, 0.08, 0.8), "BoisSombre", biseau=0.01)
    t((gx - 0.08, gy, 0.75), (gx + 0.08, gy, 0.75), 0.32, 0.32, "PierreTaille", cotes=16)
    b((gx, gy, 0.12), (0.6, 0.6, 0.08), "BoisSombre", biseau=0.01)
    solide((gx, gy, 0.5), (0.7, 0.8, 1.0))
    # Le comptoir est solide aussi (on ne passe pas derrière).
    solide((-0.8, yf - 3.0, 0.5), (4.2, 0.9, 1.0))
    solide((-1.6, yf - 0.5, 0.9), (2.5, 0.6, 1.8))
    # Des caisses et des sacs de charbon, sur le côté.
    for i, (dx, dy) in enumerate(((3.6, -0.6), (3.9, -1.3))):
        caisse(dx, yf + dy, 0.0, 0.7, 15 * i)
    sac(3.5, yf - 2.3)
    sac(3.95, yf - 2.6, couche=True)
    solide((3.75, yf - 1.4, 0.5), (1.1, 2.6, 1.0))


def selle(x, y, z):
    """Une selle de cuir posée sur son chevalet (le long de X) : un siège
    creusé qui remonte en troussequin derrière et en pommeau devant, deux
    quartiers qui tombent sur les flancs, un tapis de laine dessous, les
    étrivières et les étriers de fer, la sangle qui pend."""
    def siege(u, v):
        hauteur = 0.035 * u * u - 0.05 * v * v
        if u < -0.6:
            hauteur += 0.16 * ((-u - 0.6) / 0.4) ** 2 * (1 - 0.5 * v * v)      # Le troussequin.
        if u > 0.65:
            hauteur += 0.09 * ((u - 0.65) / 0.35) ** 1.5 * (1 - 0.8 * v * v)  # Le pommeau.
        return (x + u * 0.34, y + v * 0.2 * (1 - 0.18 * u), z + 0.1 + hauteur)

    nappe(siege, "Cuir", 0.025, nu=16, nv=8)
    for cote in (-1, 1):
        def quartier(u, v, c=cote):
            w = (v + 1) / 2                                     # 0 en haut, 1 en bas.
            return (x + u * 0.22 * (1 - 0.25 * w) + 0.04, y + c * (0.19 + 0.06 * w), z + 0.09 - 0.36 * w)
        nappe(quartier, "CuirSombre", 0.014, nu=6, nv=6)
        # L'étrivière (la courroie) et l'étrier.
        b((x + 0.08, y + cote * 0.262, z - 0.08), (0.035, 0.008, 0.42), "Cuir", biseau=0.002)
        ey, ez = y + cote * 0.27, z - 0.34
        for k in range(10):                                    # L'étrier : un arc de fer en D.
            a1, a2 = math.pi * k / 10, math.pi * (k + 1) / 10
            t((x + 0.08 + math.cos(a1) * 0.06, ey, ez - math.sin(a1) * 0.1),
              (x + 0.08 + math.cos(a2) * 0.06, ey, ez - math.sin(a2) * 0.1), 0.008, 0.008, "Fer", cotes=6)
        b((x + 0.08, ey, ez - 0.1), (0.13, 0.05, 0.012), "Fer", biseau=0.003)
    def tapis(u, v):
        return (x + u * 0.4, y + v * 0.3, z + 0.06 - 0.22 * max(0.0, abs(v) - 0.45) ** 1.5 + 0.01 * u * u)
    nappe(tapis, random.choice(("TissuBleu", "TissuRouge")), 0.012, nu=10, nv=10)
    # La sangle, qui pend d'un côté jusqu'au sol, avec sa boucle.
    piece_de_bois((x - 0.05, y - 0.3, z - 0.05), (x - 0.1, y - 0.42, z - 0.85), 0.06, "Cuir", plan="y")
    b((x - 0.1, y - 0.43, z - 0.86), (0.08, 0.02, 0.06), "Fer", biseau=0.004)


def ecurie():
    """L'écurie : un abri de bois ouvert sous un grand toit de bardeaux, quatre stalles, un fenil, un
    abreuvoir, un enclos, des selles sur leur chevalet. Pas de chevaux."""
    X, Y, ANGLE = 24.0, 4.0, -90.0      # Elle regarde l'ouest (vers la place).
    placer(X, Y, ANGLE)
    L, P = 12.0, 5.0
    # Le mur du fond et les côtés : des planches verticales sur un muret.
    b((0, P / 2, 0.3), (L, 0.5, 0.6), "PierreTaille", biseau=0.04)
    for i in range(int(L / 0.32)):
        px = -L / 2 + 0.16 + i * 0.32
        b((px, P / 2, 1.9), (0.3, 0.1, 2.7), random.choice(("BoisGris", "BoisSombre", "BoisClair")), biseau=0.01)
    for sx in (-1, 1):
        b((sx * L / 2, 0, 0.3), (0.5, P, 0.6), "PierreTaille", biseau=0.04)
        for i in range(int(P / 0.32)):
            py = -P / 2 + 0.16 + i * 0.32
            haut = 2.6
            b((sx * L / 2, py, 0.6 + haut / 2), (0.1, 0.3, haut), random.choice(("BoisGris", "BoisSombre")), biseau=0.01)
    # Les poteaux de devant et la panne.
    for i in range(5):
        px = -L / 2 + i * L / 4
        b((px, -P / 2, 1.5), (0.22, 0.22, 3.0), "BoisSombre", biseau=0.02)
        piece_de_bois((px, -P / 2 + 0.05, 2.3), (px + (0.6 if i < 4 else -0.6), -P / 2 + 0.05, 2.95), 0.12)
    b((0, -P / 2, 3.05), (L + 0.3, 0.26, 0.26), "BoisSombre", biseau=0.02)
    # Le fenil et son toit de bardeaux : un plancher, du foin, deux pignons de planches.
    with kit.cadre():
        kit.boite((0, 3.24, 0), (L + 0.2, 0.12, P + 0.4), "Bois", petite=False, abri=1.0)
        for i in range(9):
            kit.boite((-L / 2 + i * L / 8, 3.1, 0), (0.16, 0.2, P + 0.9), "BoisSombre", biseau=0.02, petite=False, abri=0.8)
        H = o.toit(L, P + 0.4, 3.3, 46, matiere="Bardeau", debord=0.75, bout=0.5, fleche=0.2)
        for angle, dx in ((90, L / 2), (-90, -L / 2)):
            with kit.cadre(dx, 0, 0, ry=angle):
                kit.pignon(P + 0.4, 3.3, H)
        m.lucarne(0.0, 3.3, H, P + 0.4, 46, "Bardeau", "Bois", "B", l=1.5)
        kit.solide((-L / 2, 3.2, -P / 2), (L / 2, 6.0, P / 2))
    # Les stalles : des cloisons de planches, des demi-portes ouvertes.
    for i in range(1, 4):
        px = -L / 2 + i * L / 4
        b((px, 0.4, 0.8), (0.1, 3.4, 1.6), "BoisSombre", biseau=0.01)
        b((px, -1.3, 1.25), (0.14, 0.14, 2.5), "BoisSombre", biseau=0.01)
        b((px, 0.4, 1.65), (0.14, 3.5, 0.12), "BoisClair", biseau=0.01)
    for i in range(4):
        cx = -L / 2 + (i + 0.5) * L / 4
        # Le râtelier à foin, au fond.
        b((cx, P / 2 - 0.3, 1.6), (1.8, 0.5, 0.08), "BoisSombre", biseau=0.01)
        for k in range(6):
            piece_de_bois((cx - 0.8 + k * 0.32, P / 2 - 0.15, 1.6), (cx - 0.8 + k * 0.32, P / 2 - 0.5, 2.3), 0.04,
                          plan="y")
        foin((cx, P / 2 - 0.36, 1.84), (0.72, 0.16, 0.2), brins=130)
        # De la paille au sol.
        foin((cx + random.uniform(-0.3, 0.3), random.uniform(-0.3, 0.8), 0.0), (1.1, 1.4, 0.1), brins=260, plat=True)
        # La demi-porte, ouverte à 90°.
        if i in (0, 2):
            for k in range(4):
                b((cx - 1.25, -P / 2 - 0.3 - k * 0.27, 0.75), (0.06, 0.25, 1.3), "BoisClair", biseau=0.008)
            piece_de_bois((cx - 1.22, -P / 2 - 0.15, 0.2), (cx - 1.22, -P / 2 - 1.2, 1.3), 0.1, "BoisSombre", plan="y")
    for i in range(4):                                                # Un cheval par stalle, tête vers l'allée.
        marqueur("Stalle_%d" % i, -L / 2 + (i + 0.5) * L / 4, 0.45, 0.0)
    marqueur("Palefrenier", -4.5, -P / 2 - 1.2, 0.0, 180)
    marqueur("Poulailler", -3.6, -P / 2 - 2.6, 0.0)
    solide((0, P / 2, 2.0), (L, 0.6, 4.0))
    for sx in (-1, 1):
        solide((sx * L / 2, 0, 2.0), (0.6, P, 4.0))
    for i in range(1, 4):
        solide((-L / 2 + i * L / 4, 0.4, 1.0), (0.3, 3.6, 2.0))
    # L'abreuvoir.
    b((-2.5, -P / 2 - 0.9, 0.35), (2.4, 0.7, 0.7), "BoisSombre", biseau=0.02)
    b((-2.5, -P / 2 - 0.9, 0.62), (2.25, 0.55, 0.04), "Eau", biseau=0.0)
    for dx in (-1.25, 1.25):
        b((-2.5 + dx, -P / 2 - 0.9, 0.36), (0.08, 0.8, 0.72), "Fer", biseau=0.0)
    solide((-2.5, -P / 2 - 0.9, 0.4), (2.5, 0.8, 0.8))
    # L'enclos devant : des poteaux et deux lisses, avec une entrée.
    def barriere(x0, y0, x1, y1):
        longueur = math.hypot(x1 - x0, y1 - y0)
        angle = math.degrees(math.atan2(y1 - y0, x1 - x0))
        n = max(1, round(longueur / 2.0))
        for k in range(n + 1):
            px, py = x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n
            b((px, py, 0.6), (0.14, 0.14, 1.2), "BoisGris", tourne=(0, 0, random.uniform(-4, 4)), biseau=0.02)
        for z in (0.5, 1.0):
            b(((x0 + x1) / 2, (y0 + y1) / 2, z), (longueur, 0.08, 0.1), "BoisGris", tourne=(0, 0, angle), biseau=0.01)
        solide(((x0 + x1) / 2, (y0 + y1) / 2, 0.6), (longueur, 0.3, 1.2), angle)
    barriere(-L / 2, -P / 2 - 0.2, -L / 2, -P / 2 - 4.5)
    barriere(-L / 2, -P / 2 - 4.5, -1.0, -P / 2 - 4.5)
    barriere(2.4, -P / 2 - 4.5, L / 2, -P / 2 - 4.5)
    barriere(L / 2, -P / 2 - 4.5, L / 2, -P / 2 - 0.2)
    # Les selles sur leur chevalet, et des brides au mur.
    for k, sx in enumerate((2.4, 3.9)):
        cy = -P / 2 - 2.0
        for dx in (-0.45, 0.45):
            for dy in (-0.25, 0.25):
                piece_de_bois((sx + dx, cy + dy, 0.0), (sx + dx * 0.8, cy, 0.95), 0.07, "BoisGris")
        b((sx, cy, 0.97), (1.1, 0.1, 0.1), "BoisGris", biseau=0.01)
        selle(sx, cy, 1.02)
        solide((sx, cy, 0.6), (1.2, 0.9, 1.2))
    for k in range(3):
        bx = 1.0 + k * 0.6
        b((bx, P / 2 - 0.12, 2.4), (0.06, 0.08, 0.06), "Fer", biseau=0.0)
        t((bx, P / 2 - 0.15, 2.38), (bx, P / 2 - 0.15, 1.6), 0.015, 0.015, "Cuir", cotes=4)
    # Des bottes de foin entassées au bout, des sacs d'avoine, un seau, une fourche.
    for k, (dx, dy, dz) in enumerate(((7.0, 1.4, 0), (7.0, 0.3, 0), (7.0, -0.8, 0), (7.0, 0.85, 0.5),
                                      (7.0, -0.25, 0.5), (7.2, 0.3, 1.0))):
        b((dx, dy, dz + 0.25), (0.9, 1.05, 0.5), "Paille", tourne=(0, 0, random.uniform(-6, 6)), biseau=0.06)
        for zz in (0.1, 0.4):
            b((dx, dy, dz + zz), (0.92, 0.02, 0.03), "Corde", biseau=0.0)
    solide((7.0, 0.3, 0.75), (1.2, 3.4, 1.5))
    for dx in (-5.2, -4.7):
        sac(dx, -P / 2 - 0.8)
    t((-4.2, -P / 2 - 1.5, 0.0), (-4.2, -P / 2 - 1.5, 0.35), 0.15, 0.19, "BoisClair", cotes=10)
    t((-4.2, -P / 2 - 1.5, 0.1), (-4.2, -P / 2 - 1.5, 0.13), 0.17, 0.17, "Fer", cotes=10)
    piece_de_bois((5.5, -P / 2 + 0.2, 0.0), (5.6, -P / 2 + 0.15, 1.7), 0.035, "BoisClair")
    for k in range(3):
        t((5.48 + k * 0.05, -P / 2 + 0.15, 1.7), (5.48 + k * 0.06, -P / 2 + 0.1, 2.0), 0.01, 0.005, "Fer", cotes=4)
    charrette(*o.ici(-8.6, -2.5), ANGLE + 160, "Paille")


def marche(x, y):
    """Un étal de marché : une table sous une toile ocre, des cagettes de
    légumes et de pommes, des paniers et des sacs."""
    placer(x, y, -90)
    for px in (-1.6, 1.6):
        for py in (-0.5, 0.9):
            b((px, py, 1.25), (0.1, 0.1, 2.5 if py > 0 else 2.2), "BoisSombre", biseau=0.01)
    a = math.radians(12)
    for i in range(7):
        x0 = -1.75 + i * 3.5 / 7
        x1 = x0 + 3.5 / 7 + 0.01
        mat = "TissuOcre" if i % 2 == 0 else "TissuCreme"
        za, zb = 2.35 + math.sin(a) * 0.95, 2.35 - math.sin(a) * 0.95
        toile(((x0, 1.15, za), (x1, 1.15, za), (x1, -0.75, zb), (x0, -0.75, zb)),
              mat, lambda u, v, p: 0.1 * math.sin(math.pi * v), colonnes=2, lignes=5)
        toile(((x0 + 0.01, -0.75, zb), (x1 - 0.015, -0.75, zb), (x1 - 0.015, -0.75, zb - 0.22),
               (x0 + 0.01, -0.75, zb - 0.22)), mat, lambda u, v, p: 0.1 + 0.5 * v, colonnes=2, lignes=2)
    b((0, -0.2, 0.85), (3.3, 1.0, 0.07), "BoisClair", biseau=0.01)
    for px in (-1.5, 1.5):
        for py in (-0.6, 0.2):
            b((px, py, 0.42), (0.08, 0.08, 0.84), "BoisSombre", biseau=0.01)
    for i, contenu in enumerate(("Pomme", "Legume", "Courge", "Pomme")):
        caisse(-1.2 + i * 0.8, -0.2, 0.89, 0.5, random.uniform(-5, 5), contenu)
    caisse(1.9, -0.9, 0.0, 0.55, 10, "Legume")
    marqueur("MarchandMarche", 0.0, 0.6, 0.0)
    caisse(1.9, -0.9, 0.55, 0.45, -8, "Pomme")
    sac(-2.1, -0.7)
    sac(-2.4, -0.3, couche=True)
    solide((0, 0, 0.9), (4.0, 2.0, 1.8))


def corde_a_linge(x0, x1, y, hauteur=2.35):
    """Une corde tendue entre deux poteaux, avec du linge qui sèche :
    draps, chemises, torchons. La corde fait un peu le ventre, et le linge
    flotte au vent (plus il descend, plus il bouge)."""
    placer()
    for px in (x0, x1):
        t((px, y, -0.05), (px, y, hauteur + 0.15), 0.06, 0.05, "BoisGris", cotes=8)
        b((px, y, hauteur + 0.05), (0.08, 0.4, 0.06), "BoisGris", biseau=0.01)
        solide((px, y, 1.2), (0.25, 0.25, 2.4))
    longueur = x1 - x0
    ventre = 0.18

    def z_corde(x):
        u = (x - x0) / longueur
        return hauteur - ventre * 4 * u * (1 - u)

    n = 12
    for k in range(n):
        xa, xb = x0 + longueur * k / n, x0 + longueur * (k + 1) / n
        t((xa, y, z_corde(xa)), (xb, y, z_corde(xb)), 0.008, 0.008, "Corde", cotes=4, lisse=False)
    x = x0 + 0.35
    while x < x1 - 0.6:
        sorte = random.choice(("drap", "chemise", "chemise", "torchon"))
        largeur = {"drap": random.uniform(1.0, 1.3), "chemise": 0.55, "torchon": 0.38}[sorte]
        hauteur_linge = {"drap": random.uniform(0.9, 1.15), "chemise": 0.7, "torchon": 0.45}[sorte]
        if x + largeur > x1 - 0.3:
            break
        couleur = random.choice(("TissuCreme", "TissuCreme", "Toile", "TissuBleu", "TissuOcre"))
        za, zb = z_corde(x), z_corde(x + largeur)

        def pend(u, v, p, h=hauteur_linge):
            return v ** 1.1
        toile(((x, y, za), (x + largeur, y, zb), (x + largeur, y, zb - hauteur_linge), (x, y, za - hauteur_linge)),
              couleur, pend, colonnes=max(3, int(largeur / 0.12)), lignes=7)
        if sorte == "chemise":                       # Les manches, qui pendent de chaque côté.
            for cote, xm in ((-1, x), (1, x + largeur)):
                zm = z_corde(xm) - 0.05
                toile(((xm, y, zm), (xm + cote * 0.22, y, zm - 0.04), (xm + cote * 0.17, y, zm - 0.42),
                       (xm, y, zm - 0.38)), couleur, lambda u, v, p: 0.3 + 0.7 * v, colonnes=2, lignes=4)
        for xp in (x + 0.04, x + largeur - 0.04):   # Les pinces à linge.
            b((xp, y, z_corde(xp) - 0.02), (0.015, 0.03, 0.08), "BoisClair", biseau=0.004)
        x += largeur + random.uniform(0.15, 0.4)


def puits(x, y):
    """Un puits rond en pierre, sa potence de bois, son petit toit de
    bardeaux, son treuil et son seau pendu à la corde."""
    placer(x, y, 25)
    tour_de_potier([(0.95, 0.0), (0.95, 0.78), (0.98, 0.8), (0.98, 0.9), (0.72, 0.9), (0.72, 0.1)],
                   "PierreTaille", cotes=28, lisse=False)
    for k in range(14):                              # Les pierres de la margelle, une à une.
        a = math.tau * k / 14
        b((math.cos(a) * 0.85, math.sin(a) * 0.85, 0.93), (0.25, 0.36, 0.1), "PierreTaille",
          tourne=(0, 0, math.degrees(a)), biseau=0.025)
    t((0, 0, 0.05), (0, 0, 0.12), 0.72, 0.72, "Eau", cotes=20)
    for sx in (-1, 1):
        b((sx * 0.85, 0, 1.45), (0.14, 0.14, 1.9), "BoisSombre", biseau=0.02)
        piece_de_bois((sx * 0.85, 0, 2.0), (sx * 0.55, 0, 2.35), 0.1)
    b((0, 0, 2.42), (2.0, 0.14, 0.14), "BoisSombre", biseau=0.02)
    for sy in (-1, 1):                               # Le petit toit à deux pentes.
        for k in range(5):
            b((0, sy * (0.12 + k * 0.17), 2.62 - k * 0.12), (2.3, 0.22, 0.04), random.choice(("Bardeau", "BoisGris")),
              tourne=(-sy * 35, 0, 0), biseau=0.008)
    t((-0.85, 0, 1.75), (0.85, 0, 1.75), 0.07, 0.07, "BoisClair", cotes=10)      # Le treuil.
    t((0.9, 0, 1.75), (1.05, 0, 1.75), 0.025, 0.025, "Fer", cotes=6)
    t((1.05, 0, 1.75), (1.05, 0, 1.5), 0.02, 0.02, "Fer", cotes=6)
    t((0.1, 0, 1.72), (0.1, 0, 1.12), 0.008, 0.008, "Corde", cotes=4)
    tour_de_potier([(0.13, 0.85), (0.15, 1.1), (0.155, 1.12), (0.14, 1.12)], "BoisClair", cotes=12)
    t((0.1 - 0.15, 0, 1.12), (0.1 + 0.15, 0, 1.12), 0.012, 0.012, "Fer", cotes=4)
    solide((0, 0, 0.6), (2.0, 2.0, 1.2))


def pot_de_fleurs(x, y, taille=1.0):
    t((x, y, 0.0), (x, y, 0.34 * taille), 0.15 * taille, 0.21 * taille, "TerreCuite", cotes=10)
    t((x, y, 0.32 * taille), (x, y, 0.36 * taille), 0.22 * taille, 0.22 * taille, "TerreCuite", cotes=10)
    o.massif(x, 0.3 * taille, -y, 0.3 * taille, 0.3 * taille, h=0.36 * taille, fleurs=0.75, densite=140)
