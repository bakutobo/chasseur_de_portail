# ville_accueil.py : le village d'accueil, celui où l'on arrive au lancement.
#
# Ambiance : fin d'après-midi dorée. Un bourg fortifié, vieux et vécu mais
# entretenu et habité : maisons à colombages qui penchent sur la rue, toits de
# tuiles posés un par un, lierre, fleurs, linge qui sèche, et une ville haute
# avec son beffroi. C'est le contraire du château en ruine.
#
# Pour refaire les fichiers (depuis le dossier du jeu) :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --factory-startup --python assets/modeles/scripts_blender/ville_accueil.py
# puis, dans Godot, regénérer les murs découpés (`scenes/outils/controle_decor`).
#
# Ce fichier-ci est le PLAN : qui est où. Les pièces viennent de :
#   - brumefer.py            les outils de base (murs, planches, fenêtres) ;
#   - village_outils.py      les tuiles, les tissus, les plantes ;
#   - village_maisons.py     les maisons à colombages, enseignes, auvents ;
#   - village_monuments.py   remparts, porte, arche, terrasse, beffroi, moulin ;
#   - village_metiers.py     l'armurier, l'écurie, la fontaine, le marché.
#
# Il en sort, dans assets/modeles/decor/ville_accueil/ :
#   ville_accueil.glb :
#     - Batiments_i_j, Details_i_j   les pièces, par carreau de 24 m ;
#     - Sol                          la terre (couleurs : pavé, herbe, humide) ;
#     - Paves_i_j                    les pavés, un par un ;
#     - Feuillage_i_j, Herbes_i_j    lierre, touffes, fleurs ;
#     - Lointain_*                   les collines, les montagnes, le château ;
#     - Tissus                       ce qui flotte au vent ;
#     - EauBassin, EauVasque, EauVasqueHaute (la fontaine), EauCanal,
#       EauGoulotte et RoueDuMoulin  (le moulin, voir `moulin_vivant.gd`) ;
#     - des repères vides (Cheminee_xx, Arbre_xx, Stalle_x, Cloche...) ;
#     - Collisions-colonly           les murs invisibles.
#   objets_ville.glb : les petits objets qu'on pousse ou qu'on casse.
#
# LE PLAN (coordonnées GODOT : x à droite, y en haut, le nord vers -z) :
#   - les remparts vont de x = -31 à 31 et de z = -50 à 31, la porte est au sud ;
#   - la place des portails est en (0, 0), son arche vide au milieu ;
#   - l'armurier est à l'ouest (-24, 1), l'écurie à l'est (24, -4), la fontaine
#     au sud-ouest (-8, 16), le marché au sud-est (5,6, 15) ;
#   - au nord (z < -25), la ville haute : trois mètres plus haut, le beffroi.
# Si on déplace un lieu ici, on déplace aussi ce qui le suit dans
# `scenes/zones/ville_accueil/ville_accueil.tscn`.

import math
import os
import random
import sys

import bpy                 # Avant bmesh, sinon Python ne le trouve pas hors de Blender.
import bmesh
from mathutils import Matrix, Vector, noise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import village_maisons as m
import village_metiers as metiers
import village_monuments as mo
import village_outils as o
from village_outils import kit

DOSSIER_SORTIE = os.path.join(os.path.dirname(kit.ICI), "decor", "ville_accueil")

BORD, NORD, TERRASSE, Z_TERRASSE = mo.BORD, mo.NORD, mo.TERRASSE, mo.Z_TERRASSE
SORTES_CASSABLES = ("pot", "tonneau", "caisse")     # Le sac, lui, se pousse seulement.


# --- Le plan --------------------------------------------------------------------------

def les_maisons():
    """(x, z) : le milieu du pied de la façade ; 0 regarde le sud, 90 l'est."""
    # La grand-rue : l'auberge à l'ouest, la boulangerie à l'est.
    m.maison(-6.4, 23.7, 90, L=6.6, P=5.8, etages=2, toit="Tuile", enduit="Enduit", volets="VoletRouge", motif="croix", porte_x=1.9,
             cintre=True, avancee=0.0, lucarnes=2, fleuri=0.7, lierre_sur=(3,))
    with kit.cadre(-6.4, 0, 23.7, ry=90):
        with kit.cadre(-0.4, 0, 0.12):
            m.balcon(5.6, 2.72, avance=1.15)
        m.enseigne(-3.1, 4.8, "chope")
        kit.applique(0.6, 2.0, "A")
    m.maison(6.2, 23.4, -90, L=7.0, P=5.8, etages=1, toit="Ardoise", enduit="EnduitOcre", volets="VoletBleu", motif="epi", porte_x=-2.2,
             boutique="TissuOcre", faite="pignon", pente=54, fleuri=0.8)
    with kit.cadre(6.2, 0, 23.4, ry=-90):
        m.enseigne(-3.1, 4.6, "pain")
    # Le sud, contre le rempart (elles regardent la place).
    m.maison(-17.6, 24.0, 180, L=7.0, P=4.8, etages=1, toit="Tuile", enduit="EnduitRose", volets="VoletVert", motif="epi", fleuri=0.7)
    m.maison(-24.9, 23.6, 180, L=5.8, P=4.2, etages=0, toit="Bardeau", enduit="Enduit", volets="VoletBleu", H0=2.9, lucarnes=1,
             planches=True, lierre_sur=(0,))
    m.maison(16.9, 24.2, 180, L=7.2, P=4.8, etages=1, toit="Tuile", enduit="Enduit", volets="VoletVert", motif="serre", faite="pignon",
             pente=52, fleuri=0.6)
    m.maison(24.6, 23.8, 180, L=6.0, P=4.2, etages=1, toit="Tuile", enduit="EnduitOcre", volets="VoletRouge", motif="croix")
    # L'ouest.
    m.maison(-23.0, 14.6, 90, L=8.0, P=5.2, etages=2, toit="Tuile", enduit="Enduit", volets="VoletBleu", motif="croix", lucarnes=2,
             lierre_sur=(1,))
    m.maison(-23.0, -12.4, 90, L=7.4, P=5.2, etages=1, toit="Ardoise", enduit="EnduitGris", volets="VoletVert", motif="croix", lucarnes=1)
    m.maison(-23.4, -20.4, 90, L=6.2, P=4.8, etages=2, toit="Tuile", enduit="EnduitRose", volets="VoletRouge", motif="serre",
             faite="pignon", pente=52)
    # Deux maisons de biais, qui ferment la place.
    m.maison(-15.2, 10.4, 124, L=6.6, P=4.8, etages=1, toit="Tuile", enduit="EnduitOcre", volets="VoletBleu", motif="croix", faite="pignon",
             pente=54, cintre=True, fleuri=0.9, lierre_sur=(3,))
    m.maison(-13.6, -14.2, 40, L=7.4, P=5.2, etages=2, toit="Tuile", enduit="Enduit", volets="VoletVert", motif="epi", faite="pignon",
             pente=54, avancee=0.45, fleuri=0.8, lierre_sur=(1,))
    # L'est.
    m.maison(23.4, 14.6, -90, L=8.2, P=5.4, etages=1, toit="Tuile", enduit="EnduitRose", volets="VoletBleu", motif="croix", lucarnes=2,
             cintre=True, fleuri=0.9)
    # La ville haute, autour du beffroi.
    y = TERRASSE
    m.maison(-12.4, -39.6, 0, y=y, L=8.0, P=6.2, etages=2, toit="Ardoise", enduit="Enduit", volets="VoletRouge", motif="croix", lucarnes=2,
             cintre=True, porte_x=2.4)
    m.tourelle(-8.1, -40.6, y=y, r=1.3, h=9.2, toit_h=4.2)
    m.maison(12.4, -39.6, 0, y=y, L=7.8, P=6.2, etages=2, toit="Tuile", enduit="EnduitOcre", volets="VoletVert", motif="serre", lucarnes=2,
             avancee=0.45)
    m.maison(-21.6, -39.8, 0, y=y, L=7.6, P=5.6, etages=1, toit="Tuile", enduit="EnduitRose", volets="VoletBleu", motif="epi",
             faite="pignon", pente=54)
    m.maison(21.4, -39.8, 0, y=y, L=7.6, P=5.6, etages=1, toit="Ardoise", enduit="Enduit", volets="VoletRouge", motif="croix",
             faite="pignon", pente=54, lierre_sur=(0,))
    m.maison(-20.4, -31.4, 90, y=y, L=7.0, P=5.6, etages=2, toit="Tuile", enduit="Enduit", volets="VoletVert", motif="croix", lucarnes=1)
    m.maison(20.8, -31.6, -90, y=y, L=7.0, P=5.6, etages=1, toit="Tuile", enduit="EnduitGris", volets="VoletBleu", motif="epi", lucarnes=2)


def la_vie():
    """Ce qui rend le village habité."""
    y = TERRASSE
    # Les lanternes : la grand-rue, le tour de la place, l'escalier, la ville haute.
    for x, z, vers in ((-4.2, 28.3, 90), (4.2, 28.3, -90), (-4.3, 19.0, 90), (4.3, 19.2, -90), (-10.0, 8.6, 130), (8.6, 9.7, -130),
                       (-9.6, -8.9, 45), (9.8, -9.0, -45), (-6.0, -16.7, 60), (6.0, -16.7, -60), (15.0, 4.4, 180), (-16.4, -6.2, 0)):
        mo.lampadaire(x, z, vers)
    for x, z, vers in ((-5.6, -27.2, 0), (5.6, -27.2, 0), (-5.2, -36.6, 0), (5.2, -36.6, 0)):
        mo.lampadaire(x, z, vers, y=y)
    metiers.charrette(-6.6, -29.2, 82, "Tonneaux")
    # Les petits objets qu'on pousse ou qu'on casse (x, y : Blender, y vers le nord).
    o.placer()
    for x, yy in ((5.6, -28.2), (6.3, -28.9), (7.0, -28.2), (-13.4, 7.6), (-12.7, 8.3), (13.0, -8.4), (-4.9, -19.9), (24.0, 13.2)):
        with o.mobile("tonneau", x, yy):
            metiers.tonneau(x, yy)
            o.solide((x, yy, 0.45), (0.75, 0.75, 0.9))
    for x, yy, taille, angle in ((8.0, -28.6, 0.8, 10), (-12.2, 7.4, 0.75, -12), (10.6, -18.9, 0.7, 20)):
        with o.mobile("caisse", x, yy):
            metiers.caisse(x, yy, 0.0, taille, angle)
            o.solide((x, yy, taille / 2), (taille, taille, taille), angle)
    with o.mobile("caisse", 8.0, -28.6):
        metiers.caisse(8.0, -28.6, 0.8, 0.6, 30)
    with o.mobile("sac", -14.2, 8.4):
        metiers.sac(-14.2, 8.4)
    with o.mobile("sac", 11.5, -19.3):
        metiers.sac(11.5, -19.3, couche=True)
    for x, yy in ((-5.2, -22.6), (5.0, -20.4), (-9.2, 11.6), (9.8, 12.5), (-12.0, -11.0), (9.5, -11.9), (-18.6, -23.2), (17.6, -23.0),
                  (-22.2, 9.8), (-22.4, 16.6)):
        with o.mobile("pot", x, yy):
            metiers.pot_de_fleurs(x, yy, random.uniform(1.0, 1.4))
    # Le linge, le puits, le four, les bancs, le bois.
    metiers.corde_a_linge(-22.4, -16.4, -20.6)
    metiers.corde_a_linge(14.6, 21.6, -20.8)
    metiers.puits(12.5, 14.5)
    o.placer()
    mo.four(-17.0, -21.8, 0)
    mo.tas_de_bois(-13.6, -23.8, 0, L=2.4)
    mo.tas_de_bois(28.2, 9.6, -90, L=2.2)
    mo.banc(-9.0, -10.4, 40)
    mo.banc(11.4, -11.2, -45)
    mo.banc(20.4, 11.4, -90)
    # La ville haute : un grand chêne et son banc, la vieille halle.
    arbre(8.2, -31.0, 1.45, y=y)
    mo.banc_rond(8.2, y, -31.0, 1.75)
    mo.halle(-10.2, -31.0, 0, L=8.4, P=5.0, y=y)
    with kit.cadre(0, y, 0):
        for x, yy in ((-13.2, 32.0), (-12.5, 32.3), (-12.9, 31.3)):
            metiers.tonneau(x, yy)
        kit.solide((-13.7, 0, -32.8), (-12.1, 0.9, -30.8))
        metiers.caisse(-7.4, 32.2, 0.0, 0.8, 8, "Pomme")
        metiers.caisse(-8.4, 32.3, 0.0, 0.7, -14, "Legume")
        metiers.caisse(-8.3, 32.3, 0.7, 0.5, 20, "Courge")
        kit.solide((-8.9, 0, -32.8), (-6.9, 1.1, -31.7))
        metiers.sac(-11.6, 32.4)
        metiers.sac(-11.0, 32.2, couche=True)
    for x, z, t in ((-4.6, -37.0, 1.1), (4.6, -37.0, 1.1), (16.2, -29.0, 0.9), (-15.6, -28.0, 0.9)):
        mo.vase(x, y, z, t)
        kit.solide((x - 0.4, y, z - 0.4), (x + 0.4, y + 0.9, z + 0.4))
    # Des fanions en travers des rues.
    mo.fanions((-6.0, 6.4, 25.6), (5.9, 5.6, 25.6), 0.9)
    mo.fanions((-6.0, 6.6, 21.6), (5.9, 5.6, 21.0), 0.9)
    mo.fanions((-13.4, 5.6, -28.6), (-3.4, 9.6, -37.6), 1.0)
    mo.fanions((16.4, 6.4, -36.5), (3.4, 9.8, -37.6), 1.0)
    # Les arbres du village.
    for x, z, t in ((-10.4, -11.8, 0.95), (11.9, 9.8, 0.95), (14.6, -17.4, 1.05), (-19.0, 18.6, 0.85), (27.0, 6.6, 0.8), (-7.6, -21.8, 0.75),
                    (10.8, -21.8, 0.9)):
        arbre(x, z, t)


ARBRES = {"Arbre": 0, "ArbreLointain": 0}


def arbre(x, z, taille=1.0, y=0.0, sorte="Arbre"):
    """Un repère : l'arbre lui-même (voir `arbres.py`) est posé par Godot, à
    l'échelle de sa taille. Ici, seulement le mur invisible de son tronc."""
    p = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians((x * 37.0 - z * 91.0) % 360.0), 4, 'Y')
    kit.REPERES.append(("%s_%02d" % (sorte, ARBRES[sorte]), p @ Matrix.Scale(taille, 4)))
    ARBRES[sorte] += 1
    if sorte == "Arbre":
        kit.solide((x - 0.35 * taille, y, z - 0.35 * taille), (x + 0.35 * taille, y + 3.0, z + 0.35 * taille))


# --- Le sol ---------------------------------------------------------------------------

# Les rues pavées : (points, demi-largeur). La place a ses pavés en cercles.
RUES = [
    ([(0, 40), (0, 11)], 3.7), ([(-11, 1.0), (-19.5, 1.0)], 3.6), ([(11, -2.5), (18.5, -2.5)], 3.4), ([(0, -11), (0, -19.6)], 4.7),
    ([(3.0, 15.0), (9.0, 15.0)], 3.4), ([(-6, -18.0), (-19, -17.4)], 1.7), ([(6, -18.0), (16, -18.8)], 1.6),
    ([(-14, 18.0), (-3, 17.0)], 4.2), ([(9, 19.5), (20, 19.6)], 1.6), ([(9.0, 16.0), (13.0, 16.4)], 1.3),
]
RUES_HAUTES = [([(0, -25.3), (0, -37.2)], 4.8), ([(-19, -35.6), (19, -35.6)], 2.0), ([(-17, -29.4), (17, -29.4)], 1.5)]
RAYON_PAVE = 13.0
AUTELS = (15.5, 14.0)           # Le milieu du cercle des autels (sa place dans la scène de Godot).
RAYON_AUTELS = 4.0


def le_long(x, z, points):
    """(distance à la rue, abscisse le long, abscisse en travers)."""
    a, c = Vector(points[0]), Vector(points[1])
    d = c - a
    L = d.length
    d /= L
    p = Vector((x, z)) - a
    s = p.dot(d)
    w = p.x * -d.y + p.y * d.x
    return math.hypot(max(-s, s - L, 0.0), w), s, w


def pavage(x, z):
    """Combien ce point est pavé, de 0 à 1."""
    ondule = 0.55 * kit.bruit(x * 0.4, 3.0, z * 0.4, 2)
    fort = 0.0
    if z < Z_TERRASSE:
        for points, demi in RUES_HAUTES:
            fort = max(fort, 1 - kit.lisse01(demi - 0.4, demi + 0.5, le_long(x, z, points)[0] + ondule))
        return fort
    fort = 1 - kit.lisse01(RAYON_PAVE - 0.4, RAYON_PAVE + 0.5, math.hypot(x, z) + ondule)
    for points, demi in RUES:
        fort = max(fort, 1 - kit.lisse01(demi - 0.4, demi + 0.5, le_long(x, z, points)[0] + ondule))
    if math.hypot(x - AUTELS[0], z - AUTELS[1]) < RAYON_AUTELS + 0.3:
        fort = 1.0
    return fort


def distance_aux_murs(x, z):
    """La distance au bâtiment le plus proche (négative : dedans)."""
    loin = min(BORD - 1.2 - abs(x), BORD - 1.2 - z, z - NORD - 1.2)
    if abs(x) > mo.DEMI_ESCALIER:
        loin = min(loin, abs(z - Z_TERRASSE - 0.3))
    for coins in kit.EMPRISES:
        dedans, d = -1e9, 1e9
        for i in range(4):
            (ax, az), (bx, bz) = coins[i], coins[(i + 1) % 4]
            L = math.hypot(bx - ax, bz - az)
            ux, uz = (bx - ax) / L, (bz - az) / L
            s = max(0.0, min(L, (x - ax) * ux + (z - az) * uz))
            d = min(d, math.hypot(x - ax - ux * s, z - az - uz * s))
            dedans = max(dedans, (x - ax) * -uz + (z - az) * ux)
        # Le même signe des quatre côtés : on est dedans.
        loin = min(loin, d if dedans > 0 else -d)
    return loin


def masques(x, z):
    """(pavé, herbe, humide) en ce point du sol."""
    pave = pavage(x, z)
    d = distance_aux_murs(x, z)
    n = kit.bruit(x * 0.28, 9.0, z * 0.28, 3)
    herbe = max(0.0, min(1.0, 0.42 + 1.1 * n + 0.5 * math.exp(-max(d, 0) / 0.7))) * (1 - pave) ** 0.7
    if math.hypot(x - 20.4, z + 4) < 6.5:           # Devant l'écurie, la terre est nue.
        herbe *= 0.25
    x0, x1, z0, z1 = mo.CANAL
    eau = math.hypot(max(x0 - x, 0, x - x1), max(z0 - z, 0, z - z1))
    humide = max(math.exp(-eau / 0.8), 0.9 * math.exp(-max(0.0, math.hypot(x + 8, z - 16) - 2.9) / 0.5),
                 0.7 * math.exp(-max(0.0, math.hypot(x - 12.5, z + 14.5) - 1.0) / 0.6))
    if math.hypot(x, z) < 7.4:
        herbe = 0.0
    return pave, herbe, min(1.0, humide)


def relief(x, z):
    """Les petites bosses de la terre (le sol solide, lui, est plat)."""
    pave = pavage(x, z)
    return -0.012 + (0.03 * kit.bruit(x * 0.6, 0, z * 0.6, 3)) * (1 - pave) - 0.03 * pave


def le_sol():
    pas = 0.5
    x0, x1, z0, z1 = mo.CANAL

    def garder(p, q):
        cx, cz = (p.x + q.x) / 2, (p.z + q.z) / 2
        return not (x0 < cx < x1 and z0 < cz < z1) and distance_aux_murs(cx, cz) > -0.9

    def plaque(ax, bx, az, bz, y):
        def place(u, v):
            x, z = ax + (bx - ax) * u, az + (bz - az) * v
            return (x, y + relief(x, z), z)
        kit.grille(place, round((bx - ax) / pas), round((bz - az) / pas), "Sol", couleur=lambda p: masques(p.x, p.z), garder=garder)
    with kit.rangement("Sol"):
        plaque(-30.5, 30.5, -25, 31, 0.0)
        plaque(-3, 3, 31, 34, 0.0)
        plaque(-30.5, 30.5, -49.5, -25, TERRASSE)
    kit.solide((-70, -4, -70), (70, 0, 70))
    les_paves()


def pave(centre, le_long_, travers, haut):
    """Un pavé usé : un dessus bombé, des bords arrondis. Neuf points."""
    x, y, z = centre
    u, v = Vector(le_long_), Vector(travers)
    points = []
    for k, dy in ((1.0, -0.075), (0.86, haut)):
        for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            j = random.uniform(0.94, 1.05)
            q = u * su * k * j + v * sv * k * random.uniform(0.94, 1.05)
            points.append((x + q.x, y + dy, z + q.y))
    points.append((x, y + haut + 0.006, z))
    faces = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 8), (5, 6, 8), (6, 7, 8), (7, 4, 8)]
    with kit.rangement("Paves_%d_%d" % (math.floor((x + 48) / 24), math.floor((z + 72) / 24))):
        kit.piece(points, faces, "Pave", (0, 0, 1), lisse=True)


def les_paves():
    """Tous les pavés : en cercles autour de la place, en rangs dans les rues."""
    def poser(x, z, u, v, y):
        if pavage(x, z) < 0.45 + random.uniform(-0.18, 0.18):
            return
        x0, x1, z0, z1 = mo.CANAL
        if distance_aux_murs(x, z) < 0.12 or (x0 - 0.3 < x < x1 + 0.3 and z0 < z < z1 + 0.3):
            return
        if z > Z_TERRASSE and z < Z_TERRASSE + 5.7 and abs(x) < mo.DEMI_ESCALIER + 0.7:
            return
        if math.hypot(x - AUTELS[0], z - AUTELS[1]) < RAYON_AUTELS + 0.25:
            return
        pave((x, y, z), u, v, 0.022 + random.uniform(-0.011, 0.011))
    r = 7.62
    while r < RAYON_PAVE + 0.8:
        large = random.uniform(0.17, 0.2)
        n = round(math.tau * r / 0.42)
        depart = random.random()
        for i in range(n):
            a = math.tau * (i + depart) / n
            demi = math.pi * r / n - 0.012
            poser(r * math.cos(a), r * math.sin(a), (-math.sin(a) * demi, math.cos(a) * demi), (math.cos(a) * large, math.sin(a) * large), 0.0)
        r += 2 * large + 0.025
    for y, rues in ((0.0, RUES), (TERRASSE, RUES_HAUTES)):
        for numero, (points, demi) in enumerate(rues):
            a, c = Vector(points[0]), Vector(points[1])
            L = (c - a).length
            d = (c - a) / L
            n = Vector((-d.y, d.x))
            s = -0.6
            while s < L + 0.6:
                p = random.uniform(0.16, 0.2)
                w = -demi - 0.6 + random.uniform(0, 0.3)
                while w < demi + 0.6:
                    l = random.uniform(0.17, 0.28)
                    q = a + d * (s + p) + n * (w + l)
                    w += 2 * l + 0.022
                    if y == 0.0 and q.length < RAYON_PAVE + 0.62:
                        continue
                    if any(le_long(q.x, q.y, autres)[0] < large + 0.15 for autres, large in rues[:numero]):
                        continue
                    poser(q.x, q.y, tuple(n * l), tuple(d * p), y)
                s += 2 * p + 0.024


def les_herbes():
    """Des touffes au pied des murs, dans les coins où l'on ne marche pas, et
    des fleurs des champs."""
    x0, x1, z0, z1 = mo.CANAL
    for _ in range(16000):
        x, z = random.uniform(-30, 30), random.uniform(-49, 30)
        if x0 - 0.4 < x < x1 + 0.4 and z0 < z < z1 + 0.4 or math.hypot(x, z) < 9.6:
            continue
        if Z_TERRASSE - 0.3 < z < Z_TERRASSE + 5.8 and abs(x) < 5.6:
            continue
        d = distance_aux_murs(x, z)
        if d < 0.1:
            continue
        p, herbe, _ = masques(x, z)
        if random.random() > herbe ** 2 * (0.55 + 0.6 * math.exp(-d / 0.8)) or p > 0.4:
            continue
        haut = TERRASSE if z < Z_TERRASSE else 0.0
        o.touffe(x, haut - 0.03, z, random.uniform(0.6, 1.25) * (1.15 if d < 0.8 else 0.85), fleurs=random.random() < 0.16)
    # Des massifs fleuris contre quelques murs.
    for x, z, l, p, y in ((-14.0, -26.0, 5.0, 0.6, TERRASSE), (13.5, -26.0, 5.0, 0.6, TERRASSE), (-8.6, -24.2, 3.4, 0.6, 0), (9.2, -24.2, 4.4, 0.6, 0),
                          (28.9, 12.0, 0.7, 5.0, 0), (-28.9, 6.0, 0.7, 4.0, 0), (22.8, 19.6, 1.2, 1.0, 0)):
        o.massif(x, y, z, l, p, h=0.55, fleurs=0.6, densite=9)


# --- Le paysage -----------------------------------------------------------------------

def hauteur_du_monde(x, z):
    """L'altitude du pays autour du village : une butte, des prés, une rivière
    au sud, des collines boisées, puis les montagnes au nord."""
    d = math.hypot(max(abs(x) - 33, 0), max(z - 34, -z - 53, 0))
    h = -0.35 + 2.6 * kit.lisse01(-26, -52, z) * (1 - kit.lisse01(2, 40, d))
    colline = 9 * kit.bruit(x / 95, 2.0, z / 95, 3) + 2.2 * kit.bruit(x / 28, 5.0, z / 28, 2) - 2.5
    h += colline * kit.lisse01(6, 70, d)
    h -= 8.0 * kit.lisse01(20, 130, z) * (1 - kit.lisse01(30, 130, abs(x)))
    r = math.hypot(x, z)
    crete = noise.ridged_multi_fractal(Vector((x / 210 + 3.7, 0.4, z / 210 + 8.1)), 1.0, 2.1, 6, 1.0, 2.0)
    nord = 0.4 + 0.6 * kit.lisse01(0.35, -0.6, z / max(r, 1.0))
    h += kit.lisse01(110, 460, r) * (14 + 62 * crete) * nord
    # Le piton du château en ruine, au nord-ouest.
    e = math.hypot(x - CHATEAU[0], z - CHATEAU[1])
    h += (CHATEAU[2] - h) * (1 - kit.lisse01(12, 85, e)) ** 1.3
    return h


CHATEAU = (-120.0, -290.0, 92.0)


def le_paysage():
    def anneau(nom, r0, r1, colonnes, rangs, hauteur):
        def place(u, v):
            a = u * math.tau
            r = r0 + (r1 - r0) * v ** 1.5
            # Un carré près du village, un rond au loin.
            c, s = math.cos(a), math.sin(a)
            carre = 1.0 / max(abs(c), abs(s))
            k = 1 + (carre - 1) * (1 - kit.lisse01(0.0, 0.25, v)) if r0 < 40 else 1.0
            x, z = c * r * k, s * r * k * (1.0 if s > 0 else 1 + 0.55 * (1 - kit.lisse01(0, 0.4, v)) * (r0 < 40))
            return (x, hauteur(x, z, v), z)

        def couleur(p):
            route = 1 - kit.lisse01(2.0, 3.4, abs(p.x - 6 * math.sin(max(p.z - 34, 0) / 26))) if 30 < p.z < 190 else 0.0
            foret = kit.lisse01(-0.05, 0.2, kit.bruit(p.x / 60, 11.0, p.z / 60, 3)) * kit.lisse01(45, 100, math.hypot(p.x, p.z))
            champ = 0.5 + 0.5 * kit.bruit(p.x / 34, 21.0, p.z / 34, 2)
            return (route, foret, max(0.0, min(1.0, champ)))
        with kit.rangement(nom):
            kit.grille(place, colonnes, rangs, "Paysage", couleur=couleur)

    def loin(graine, taille, haut, base):
        def h(x, z, v):
            c = noise.ridged_multi_fractal(Vector((x / taille + graine, graine, z / taille)), 1.05, 2.1, 5, 1.0, 1.6)
            gros = 0.5 + 0.6 * kit.bruit(x / taille / 2.5, graine, z / taille / 2.5, 2)
            ouvert = kit.lisse01(0.4, 0.95, z / math.hypot(x, z))
            return base + kit.lisse01(0, 0.45, v) * haut * (0.2 + 0.45 * c) * (0.4 + max(0, gros)) * (1 - 0.6 * ouvert)
        return h
    anneau("Lointain_1", 30.5, 520, 260, 62, lambda x, z, v: hauteur_du_monde(x, z))
    anneau("Lointain_2", 530, 1200, 300, 24, loin(5.3, 380, 300, -30))
    anneau("Lointain_3", 1250, 2300, 260, 18, loin(9.1, 760, 560, -60))
    le_chateau_au_loin()
    # La forêt : des repères, Godot y plante les arbres (tous d'un seul coup).
    n = 0
    while n < 190:
        a, d = random.uniform(0, math.tau), random.uniform(44, 150)
        x, z = math.cos(a) * d, -8 + math.sin(a) * d
        if (abs(x) < 9 and z > 0) or (abs(x) < 38 and -58 < z < 38) or kit.bruit(x / 26, 6, z / 26, 2) < -0.08:
            continue
        arbre(x, z, random.uniform(1.0, 1.8), y=hauteur_du_monde(x, z) - 0.2, sorte="ArbreLointain")
        n += 1


def le_chateau_au_loin():
    """La silhouette du château en ruine, perchée au nord-ouest : on voit d'ici
    où mènera le premier portail."""
    cx, cz, h = CHATEAU
    with kit.rangement("Lointain_Chateau"):
        with kit.cadre(cx, h - 4, cz, ry=-22):
            def tour(x, z, r, haut, toit=0.0, cassee=False):
                kit.cylindre((x, -8, z), (x, haut, z), r * 1.08, r, "ChateauLointain", cotes=12)
                if toit:
                    kit.cylindre((x, haut, z), (x, haut + toit, z), r * 1.25, 0.05, "ChateauLointain", cotes=12)
                elif cassee:
                    for k in range(5):
                        a = math.tau * k / 5
                        kit.boite((x + math.cos(a) * r * 0.75, haut + 1.0, z + math.sin(a) * r * 0.75), (r * 0.6, random.uniform(2, 7), r * 0.6),
                                  "ChateauLointain", ry=random.uniform(0, 90), petite=False)
            kit.boite((0, 9, 0), (30, 34, 20), "ChateauLointain", petite=False)
            kit.boite((6, 26, -2), (16, 26, 13), "ChateauLointain", petite=False)
            for x in range(-14, 15, 4):
                kit.boite((x, 27, 9.6), (2.2, 2.6, 1.0), "ChateauLointain", petite=False)
            tour(-16, 10, 5.0, 34, 17)
            tour(16, 10, 4.6, 28, 0, True)
            tour(-14, -10, 4.0, 42, 15)
            tour(8, -4, 4.4, 58, 20)
            tour(15, -11, 3.2, 38, 13)
            tour(-30, 16, 4.0, 16, 0, True)
            tour(32, 15, 4.0, 18, 11)
            for a, c, y in (((-30, 16), (-16, 12), 11), ((16, 12), (32, 15), 12)):
                kit.poutre((a[0], y / 2, a[1]), (c[0], y / 2, c[1]), 3.0, y + 14, "ChateauLointain", biseau=0.0, petite=False)


# --- Assembler et exporter ------------------------------------------------------------

def finir():
    total = 0
    for nom in sorted(kit.MORCEAUX):
        _, t = kit.assembler(nom, kit.MORCEAUX[nom])
        if nom != "Collisions-colonly":
            total += t
        print("[village] %-24s %7d triangles, %5d pièces" % (nom, t, len(kit.MORCEAUX[nom])))
    plantes = o.assembler_les_cartes()
    vers_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    for nom, matrice in kit.REPERES:
        vide = bpy.data.objects.new(nom, None)
        bpy.context.scene.collection.objects.link(vide)
        vide.matrix_world = vers_blender @ matrice @ vers_blender.inverted()
    print("[village] TOTAL %d triangles (dont %d de plantes), %d repères" % (total + plantes, plantes, len(kit.REPERES)))
    exporter("ville_accueil.glb")


def exporter(fichier):
    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(DOSSIER_SORTIE, fichier), export_format='GLB', export_animations=False,
                              export_yup=True, export_vertex_color='ACTIVE', export_all_vertex_colors=False)


def exporter_les_objets_mobiles():
    """Chaque petit objet, seul, son origine au sol sous lui. Ceux qui se
    cassent emportent leurs morceaux."""
    for objet in list(bpy.data.objects):
        bpy.data.objects.remove(objet)
    nombres = {}
    for sorte, x, z, pieces in o.OBJETS_MOBILES:
        nombres[sorte] = nombres.get(sorte, 0) + 1
        objet, _ = kit.assembler("Objet_%s_%d" % (sorte, nombres[sorte]), pieces)
        objet.data.transform(Matrix.Translation((-x, z, 0.0)))
        objet.matrix_world = Matrix.Translation((x, -z, 0.0))
        if sorte in SORTES_CASSABLES:
            decouper(objet)
    print("[village] objets mobiles : %s" % nombres)
    exporter("objets_ville.glb")


def decouper(objet):
    """Les morceaux d'un objet cassé : quatre quarts fermés, une coupe debout
    et une coupe à mi-hauteur."""
    hauteur = max(v.co.z for v in objet.data.vertices)
    angle = random.uniform(0, math.pi)
    plans = [((0, 0, 0), (math.cos(angle), math.sin(angle), 0)), ((0, 0, hauteur * random.uniform(0.4, 0.6)), (0, 0.15, 1))]
    for numero, cotes in enumerate(((1, 1), (1, -1), (-1, 1), (-1, -1))):
        bm = bmesh.new()
        bm.from_mesh(objet.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0005)
        for (point, normale), cote in zip(plans, cotes):
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=point,
                                   plane_no=Vector(normale).normalized() * cote, clear_inner=True)
            bords = [e for e in bm.edges if e.is_boundary]
            if bords:
                bmesh.ops.holes_fill(bm, edges=bords, sides=0)
        if bm.faces:
            maillage = bpy.data.meshes.new("%s_morceau_%d" % (objet.name, numero + 1))
            bm.to_mesh(maillage)
            for materiau in objet.data.materials:
                maillage.materials.append(materiau)
            if "Masques" in maillage.color_attributes:
                maillage.color_attributes.active_color = maillage.color_attributes["Masques"]
            morceau = bpy.data.objects.new(maillage.name, maillage)
            bpy.context.scene.collection.objects.link(morceau)
            morceau.parent = objet
        bm.free()


if __name__ == "__main__":
    kit.preparer(1207)
    mo.remparts()
    mo.terrasse()
    mo.beffroi(0.0, -41.0)
    mo.place_des_portails()
    mo.cercle_des_autels(*AUTELS)
    o.placer()
    mo.moulin()
    les_maisons()
    metiers.fontaine(-8.0, -16.0)
    metiers.armurier()
    metiers.ecurie()
    metiers.marche(5.6, -15.0)
    o.placer()
    la_vie()
    o.placer()
    le_sol()
    les_herbes()
    le_paysage()
    finir()
    exporter_les_objets_mobiles()
