# vertombre.py : Vertombre, la ville de la forêt.
#
# Ambiance : des bûcherons et des charpentiers vivent au pied d'un chêne géant
# et dans ses branches. Au début, c'est l'automne et les ronces étouffent la
# moitié de la ville ; après la Roncière, tout reverdit.
#
# Pour refaire le fichier (depuis le dossier du jeu) :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --factory-startup --python assets/modeles/scripts_blender/vertombre.py
#
# Ce fichier-ci est le PLAN : qui est où. Les pièces viennent de :
#   - brumefer.py, village_*.py   les murs, les maisons, les petits objets ;
#   - vertombre_outils.py         le bois vivant, les feuilles, les ronces, la
#                                 charpente des hauteurs.
#
# Il en sort assets/modeles/decor/vertombre/vertombre.glb, qui contient :
#   - Batiments_i_j, Details_i_j   les pièces, par carreau de 24 m ;
#   - Bois_i_j, GrandChene         les troncs et les racines où l'on se cogne ;
#   - Sol, Sol_Marches             la terre et les marches ;
#   - Herbes_i_j, Feuillage_i_j    fougères, herbes, lierre ;
#   - Lointain_*                   les couronnes, la forêt autour, le relief ;
#   - Eau                          le torrent au fond du ravin ;
#   - Etouffee_*, Delivree_*       ce qui n'existe qu'avec un seul des deux
#                                  visages de la ville (voir `vertombre.gd`) ;
#   - des repères vides : LanterneA_xx, Cheminee_xx, Enclume, FeuDuFoyer...
#   - Collisions-colonly           les murs invisibles.
#
# LES MESURES sont celles de la maquette grise validée le 24 décembre 2026
# (`vertombre.gd`, avant le vrai décor). Si on déplace un lieu ici, on déplace
# aussi ce qui le suit dans `scenes/zones/vertombre/vertombre.tscn`, et on
# relance `scenes/outils/controle_vertombre`.

import math
import os
import random
import sys

import bpy                 # Avant le reste, sinon Python ne le trouve pas hors de Blender.
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import village_maisons as m
import village_metiers as metiers
import village_monuments as mo
import village_outils as o
import vertombre_outils as f
from village_outils import kit

SORTIE = os.path.join(os.path.dirname(kit.ICI), "decor", "vertombre", "vertombre.glb")

# --- Le plan ------------------------------------------------------------------
OUEST, EST, SUD, NORD = -44.0, 50.0, 60.0, -92.0
FOND = -10.0
SOL_CLAIRIERE = 2.0
RAVIN_SUD, RAVIN_NORD = -26.0, -36.0
CHENE, CHENE_TRONC, CHENE_BORD = Vector((4, 9, -8)), 9.0, 13.5
ARBRE_OUEST, ARBRE_EST, ARBRE_NORD = Vector((-30, 9.5, 0)), Vector((36, 10, -16)), Vector((28, 8, -52))
ARBRE_TRONC, ARBRE_BORD = 4.3, 8.5
ARCHE_X, ARCHE_DEMI, ARCHE_HAUT = 4.0, 3.5, 7.6
RONCIERE, RONCIERE_TRONC = Vector((-24, SOL_CLAIRIERE, -80)), 11.0

# Les chemins de terre battue : (points (x, z), demi-largeur).
CHEMINS = (
    (((0, 62), (0, 46), (-0.5, 32), (1.5, 14), (4, 2), (4, -26)), 2.5),
    (((0, 40), (9, 34.5), (17, 31), (20, 29)), 1.9),
    (((18, 31), (25, 24), (27, 12)), 1.5),
    (((-1, 34), (-12, 33), (-24, 31), (-30, 27)), 1.6),
    (((-24, 31), (-29, 40)), 1.1),
    (((4, -36), (1.5, -44), (1, -50), (-6, -57), (-20, -60), (-24, -66)), 2.2),
    (((9, -52), (1, -53)), 1.7),
    (((1, -53), (8, -60), (22, -66), (29, -73)), 1.3),
)
# Là où rien ne pousse : (x, z, rayon). Les bâtiments s'ajoutent tout seuls.
ENCOMBRE = [(CHENE.x, CHENE.z, 10.4), (ARBRE_OUEST.x, ARBRE_OUEST.z, 5.0), (ARBRE_EST.x, ARBRE_EST.z, 5.0), (ARBRE_NORD.x, ARBRE_NORD.z, 5.0),
            (RONCIERE.x, RONCIERE.z, 13.0), (-2, -51, 2.6), (20, 16, 3.2), (20, 22, 3.2), (20, 8, 3.2), (32.5, 11, 4.0)]


# Ce qui est à l'abri d'un toit : la terre y est nue. (x0, z0, x1, z1)
COUVERTS = ((26.8, 0.8, 45, 21.2),)


def distance_au_chemin(x, z):
    """De combien on est hors des chemins (négatif : dessus)."""
    p = Vector((x, z))
    mieux = 99.0
    for points, demi in CHEMINS:
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            t = max(0.0, min(1.0, (p - a).dot(b - a) / (b - a).length_squared))
            mieux = min(mieux, (p - a.lerp(b, t)).length - demi)
    return mieux


def distance_aux_murs(x, z):
    """De combien on est hors des troncs et des maisons (négatif : dedans)."""
    mieux = min(math.hypot(x - cx, z - cz) - r for cx, cz, r in ENCOMBRE)
    p = Vector((x, z))
    for coins in kit.EMPRISES:
        dehors = -99.0
        for i in range(4):
            a, b = Vector(coins[i]), Vector(coins[(i + 1) % 4])
            milieu = sum((Vector(c) for c in coins), Vector((0, 0))) / 4
            n = Vector((b.y - a.y, a.x - b.x)).normalized()
            if n.dot(milieu - a) > 0:
                n = -n
            dehors = max(dehors, n.dot(p - a))
        mieux = min(mieux, dehors)
    return mieux


# --- La terre ------------------------------------------------------------------

def relief(x, z):
    """L'altitude de la forêt autour de la ville : un talus, puis des bosses."""
    h = SOL_CLAIRIERE * kit.lisse01(RAVIN_SUD, RAVIN_NORD, z) if z > RAVIN_NORD else SOL_CLAIRIERE
    dx, dz = max(OUEST - x, x - EST, 0.0), max(z - SUD - 4.0, NORD - z, 0.0)
    d = math.hypot(dx, dz)
    h += 6.2 * kit.lisse01(0.0, 7.5, d) + 1.5 * kit.lisse01(1.0, 9.0, d) * kit.bruit(x / 7, 3.0, z / 7, 3)
    h += 6.0 * kit.lisse01(12.0, 60.0, d) * kit.bruit(x / 48, 9.0, z / 48, 2)
    # Le ravin continue un peu dans la forêt, puis se referme.
    creux = kit.lisse01(7.5, 4.6, abs(z + 31) + 0.8 * kit.bruit(x / 6, 1.0, z / 6, 2) * kit.lisse01(0, 4, dx))
    creux *= 1.0 - kit.lisse01(18.0, 55.0, dx)
    return h + (FOND - 0.6 - h) * creux


def masques(p):
    """Rouge : terre battue. Vert : tapis de feuilles. Bleu : mousse, humidité."""
    d = distance_au_chemin(p.x, p.z) + 0.8 * kit.bruit(p.x / 2.3, 0.0, p.z / 2.3, 3)
    for x0, z0, x1, z1 in COUVERTS:
        d = min(d, max(x0 - p.x, p.x - x1, z0 - p.z, p.z - z1) + 0.8 * kit.bruit(p.x / 1.9, 3.0, p.z / 1.9, 2))
    battu = 1.0 - kit.lisse01(-0.7, 0.9, d)
    mur = distance_aux_murs(p.x, p.z)
    feuilles = 0.42 + 0.45 * (1.0 - battu) + 0.35 * kit.bruit(p.x / 5, 4.0, p.z / 5, 3) + 0.3 * math.exp(-max(mur, 0.0) / 0.9)
    eau = math.exp(-max(abs(p.z + 31) - 5.0, 0.0) / 2.5)
    mousse = 0.25 + 0.45 * kit.bruit(p.x / 8, 7.0, p.z / 8, 3) + 0.5 * eau + 0.4 * math.exp(-max(mur, 0.0) / 1.5) - 0.7 * battu
    return tuple(max(0.0, min(1.0, v)) for v in (battu, feuilles, mousse))


def le_sol():
    def plaque(x0, x1, z0, z1, y):
        def place(u, v):
            x, z = x0 + (x1 - x0) * u, z0 + (z1 - z0) * v
            bord = kit.lisse01(0.0, 3.0, min(x - x0, x1 - x, z - z0, z1 - z)) * kit.lisse01(0.0, 1.5, distance_aux_murs(x, z) + 1.0)
            return (x, y + 0.045 * bord * kit.bruit(x / 3.1, 0.0, z / 3.1, 3), z)
        with kit.rangement("Sol"):
            kit.grille(place, round((x1 - x0) / 0.85), round((z1 - z0) / 0.85), "SolForet", couleur=masques)
        kit.solide((x0, FOND - 2, z0), (x1, y, z1))
    plaque(OUEST, EST, RAVIN_SUD, SUD + 4, 0.0)
    plaque(OUEST, EST, NORD, RAVIN_NORD, SOL_CLAIRIERE)

    # La forêt autour, plus fine près de la ville.
    def couleur(p):
        return (0.0, max(0.0, min(1.0, 0.75 + 0.5 * kit.bruit(p.x / 9, 4.0, p.z / 9, 2))),
                max(0.0, min(1.0, 0.45 + 0.7 * kit.bruit(p.x / 8, 7.0, p.z / 8, 3))))

    def cote(x0, x1, z0, z1, nu, nv, selon_x, sens):
        def place(u, v):
            if selon_x:
                x = x0 + (x1 - x0) * (u ** 1.7 if sens > 0 else 1 - (1 - u) ** 1.7)
                z = z0 + (z1 - z0) * v
            else:
                x = x0 + (x1 - x0) * u
                z = z0 + (z1 - z0) * (v ** 1.7 if sens > 0 else 1 - (1 - v) ** 1.7)
            return (x, relief(x, z), z)
        with kit.rangement("Lointain_Relief"):
            kit.grille(place, nu, nv, "SolForet", couleur=couleur)
    cote(-150, OUEST, -190, 130, 46, 210, True, -1)
    cote(EST, 156, -190, 130, 46, 210, True, 1)
    cote(OUEST - 1, EST + 1, -190, NORD, 62, 40, False, -1)
    cote(OUEST - 1, EST + 1, SUD + 4, 130, 62, 30, False, 1)
    # Les murs du bout du monde.
    kit.solide((OUEST - 6, FOND, NORD - 6), (OUEST, 16, SUD + 6))
    kit.solide((EST, FOND, NORD - 6), (EST + 6, 16, SUD + 6))
    kit.solide((OUEST, FOND, NORD - 6), (EST, 16, NORD))
    kit.solide((OUEST, FOND - 2, RAVIN_NORD), (EST, FOND, RAVIN_SUD))


def le_ravin():
    def paroi(z, y, sens):
        def place(u, v):
            x = OUEST - 1 + (EST - OUEST + 2) * u
            yy = y + 0.02 + (FOND - 0.5 - y) * v
            strates = 0.35 * abs(math.sin(yy * 1.7 + 0.8 * kit.bruit(x / 9, 0.0, 0.0, 2)))
            n = 0.75 + 0.9 * kit.bruit(x / 3.4, yy / 2.2, z, 4) + 0.7 * kit.bruit(x / 11, yy / 9, z + 5, 2) + strates
            avance = max(0.04, n) * kit.lisse01(0.0, 0.14, v) + 1.1 * kit.lisse01(0.7, 1.0, v)
            return (x, yy, z + sens * avance)
        with kit.rangement("Falaise"):
            kit.grille(place, 190, 26, "Rocher", vers=(0, 0, sens), couleur=lambda p: (0.0, 0.5 + 0.4 * kit.bruit(p.x / 4, p.y, 0, 2), 0.7))
    paroi(RAVIN_SUD, 0.0, -1)
    paroi(RAVIN_NORD, SOL_CLAIRIERE, 1)
    with kit.rangement("Eau"):
        kit.grille(lambda u, v: (OUEST - 40 + (EST - OUEST + 80) * u, FOND + 1.0, RAVIN_NORD - 4 + 18 * v), 60, 8, "Eau")
    for _ in range(95):
        x = random.uniform(OUEST - 6, EST + 6)
        z = random.choice((RAVIN_SUD - random.uniform(0.8, 2.6), RAVIN_NORD + random.uniform(0.8, 2.6))) if random.random() < 0.8 \
            else random.uniform(-34, -28)
        r = random.uniform(0.35, 1.25)
        kit.caillou((x, FOND + 0.75, z), (r * 1.2, r * 0.8, r), "Rocher", bosses=0.2, finesse=2, lisse=True, petite=False)
    # De petites racines pendent du bord.
    for _ in range(46):
        x = random.uniform(OUEST + 2, EST - 2)
        z, y, s = random.choice(((RAVIN_SUD, 0.0, -1), (RAVIN_NORD, SOL_CLAIRIERE, 1)))
        l = random.uniform(1.2, 4.0)
        f.tube([(x, y - 0.25, z - s * 0.5), (x + random.uniform(-0.3, 0.3), y - 0.3, z + s * 0.7), (x + random.uniform(-0.8, 0.8), y - l * 0.6, z + s * 1.2),
                (x + random.uniform(-1.2, 1.2), y - l, z + s * 1.0)], [0.13, 0.11, 0.07, 0.02], objet="Lointain_Racines", cotes=6, pas=0.4,
               solide=False)


# --- Les arbres ----------------------------------------------------------------

def branche_feuillue(depart, sens, longueur, rayon, objet, coeur, monte=0.35, ramifie=3, feuilles=60, taille=4.0, masse=6.0):
    """Une branche maîtresse, ses rameaux, et une masse de feuilles au bout de
    chacun."""
    depart, sens = Vector(depart), Vector(sens).normalized()
    cote = sens.cross(Vector((0, 1, 0))).normalized()
    p = [depart - sens * rayon * 1.5]
    for k in range(1, 5):
        t = k / 4
        p.append(depart + sens * longueur * t + Vector((0, longueur * monte * t * t, 0)) + cote * random.uniform(-0.09, 0.09) * longueur
                 + Vector((0, random.uniform(-0.03, 0.05) * longueur, 0)))
    f.tube(p, [rayon * 1.25, rayon * 0.8, rayon * 0.6, rayon * 0.4, rayon * 0.16], objet=objet, cotes=12, pas=0.9, solide=False)
    f.couronne(p[-1] + Vector((0, masse * 0.2, 0)), (masse, masse * 0.7, masse), feuilles, taille, "Lointain_Couronnes_" + objet[-1:], coeur)
    for i in range(ramifie):
        k = 2 + i % 3
        base = p[k].lerp(p[k - 1], random.uniform(0.0, 0.6))
        s = 1 if i % 2 else -1
        vers = (sens * random.uniform(0.4, 0.9) + cote * s * random.uniform(0.6, 1.0) + Vector((0, random.uniform(0.05, 0.6), 0))).normalized()
        l = longueur * random.uniform(0.35, 0.55)
        fin = base + vers * l + Vector((0, l * 0.2, 0))
        f.tube([base, base.lerp(fin, 0.5) + Vector((0, l * 0.05, 0)), fin], [rayon * 0.42, rayon * 0.26, rayon * 0.08], objet=objet, cotes=8, pas=0.9,
               solide=False)
        f.couronne(fin + Vector((0, masse * 0.15, 0)), (masse * 0.8, masse * 0.55, masse * 0.8), round(feuilles * 0.7), taille,
                   "Lointain_Couronnes_" + objet[-1:], coeur)


def champignons(centre, rayon, y0, y1, nombre):
    """Des champignons en étagère sur un tronc."""
    for _ in range(nombre):
        a, y = random.uniform(0, math.tau), random.uniform(y0, y1)
        for k in range(random.randint(2, 5)):
            b = a + random.uniform(-0.05, 0.05)
            r = random.uniform(0.12, 0.34)
            p = Vector((centre.x + math.cos(b) * rayon, y + k * random.uniform(0.2, 0.32), centre.z + math.sin(b) * rayon))
            if rayon > ARBRE_TRONC * 1.5 and abs(p.x - ARCHE_X) < 6.0 and p.y < CHENE.y:
                continue            # Devant l'arche, il n'y a pas de tronc où pousser.
            kit.caillou(p, (r, r * 0.28, r), "Champignon", bosses=0.05, finesse=2, lisse=True, petite=True)


def le_grand_chene():
    pied = Vector((CHENE.x, 0, CHENE.z))
    # Le tronc : un seul grand tube, percé par l'arche. À son pied il s'évase en contreforts.
    def pied_large(p, dehors, a, s, r):
        contreforts = 0.55 + 0.45 * math.cos(a * 7 + 0.6)
        return r + (1.0 * contreforts + 0.25) * math.exp(-max(p.y, 0.0) / 2.0)

    def hors_de_l_arche(p):
        dx, y = abs(p.x - ARCHE_X), p.y
        return not (dx < ARCHE_DEMI + 0.25 and y < arche(dx) + 0.3)

    def arche(dx):
        r = ARCHE_DEMI
        return ARCHE_HAUT - r + math.sqrt(max(0.0, r * r - min(dx, r) ** 2))
    f.tube([pied + Vector((0, -1.5, 0)), pied + Vector((0, 8.6, 0)), pied + Vector((0, 18, 0)), pied + Vector((-1, 34, 1)), pied + Vector((1, 50, -1))],
           [CHENE_TRONC + 0.6, CHENE_TRONC + 0.35, CHENE_TRONC - 0.6, 7.2, 4.4], objet="GrandChene", cotes=190, pas=0.5, sillons=0.075, noeuds=0.06,
           solide=False, forme=pied_large, garder=hors_de_l_arche, mousse=0.8)
    f.tube([pied + Vector((0, 8.2, 0)), pied + Vector((0, 18, 0)), pied + Vector((-1, 34, 1)), pied + Vector((1, 50, -1))], [9.4, 8.4, 7.2, 4.4],
           objet="Collisions-colonly", cotes=14, pas=6.0, sillons=0, noeuds=0, solide=False)
    # Ce qui arrête le héros : une pile de chaque côté, et le dessus de l'arche.
    for sens in (-1, 1):
        contour = [(ARCHE_X + sens * ARCHE_DEMI, pied.z + CHENE_TRONC * 0.9)]
        for i in range(9):
            a = 1.15 - 2.3 * i / 8
            contour.append((pied.x + sens * math.cos(a) * (CHENE_TRONC + 0.9), pied.z + math.sin(a) * (CHENE_TRONC + 0.9)))
        contour.append((ARCHE_X + sens * ARCHE_DEMI, pied.z - CHENE_TRONC * 0.9))
        f.solide_prisme(contour, FOND, ARCHE_HAUT + 1.0)
        for bout in (-1, 1):        # Deux racines font l'arche, devant et derrière.
            z = pied.z + bout * (CHENE_TRONC * 0.9 + 0.5)
            f.tube([(ARCHE_X - sens * 1.2, ARCHE_HAUT + 1.5, z), (ARCHE_X + sens * 1.0, ARCHE_HAUT + 1.35, z), (ARCHE_X + sens * 3.1, ARCHE_HAUT + 0.1, z),
                    (ARCHE_X + sens * 4.7, 4.0, z + bout * 0.6), (ARCHE_X + sens * 6.4, -0.6, z + bout * 2.2)], [1.0, 1.35, 1.35, 1.3, 1.9], objet="GrandChene",
                   cotes=26, pas=0.45, mousse=0.8)
    kit.solide((ARCHE_X - ARCHE_DEMI, ARCHE_HAUT, pied.z - 8.4), (ARCHE_X + ARCHE_DEMI, ARCHE_HAUT + 1.0, pied.z + 8.4))

    # L'intérieur de l'arche : le bois à vif, creusé et poli par les passages.
    def tunnel(u, v):
        t = u * 2 - 1
        long = math.pi * ARCHE_DEMI + 2 * (ARCHE_HAUT - ARCHE_DEMI)
        s = t * long / 2
        demi_arc = math.pi * ARCHE_DEMI / 2
        if abs(s) < demi_arc:
            a = s / ARCHE_DEMI
            x, y, nx, ny = ARCHE_DEMI * math.sin(a), ARCHE_HAUT - ARCHE_DEMI + ARCHE_DEMI * math.cos(a), math.sin(a), math.cos(a)
        else:
            x, y, nx, ny = math.copysign(ARCHE_DEMI, s), ARCHE_HAUT - ARCHE_DEMI - (abs(s) - demi_arc), math.copysign(1, s), 0
        # Ses deux bords suivent la peau du tronc : pas de jour entre les deux.
        large = CHENE_TRONC + 0.6 - 0.05 * y + 1.05 * math.exp(-max(y, 0.0) / 2.0)
        z = pied.z + (math.sqrt(large ** 2 - x * x) + 0.1) * (1 - 2 * v)
        veine = abs(math.sin(s * 2.3 + 1.2 * kit.bruit(z / 3.0, s / 3.0, 0, 2)))
        e = 0.04 + 0.22 * veine + 0.3 * max(0.0, kit.bruit(s / 2.0, z / 3.5, 4.0, 3))
        return (ARCHE_X + x + nx * e, y + ny * e - (0.15 if y < 0.2 else 0), z)
    tour_du_tunnel = math.pi * ARCHE_DEMI + 2 * (ARCHE_HAUT - ARCHE_DEMI)       # Le fil du bois monte le long des parois.
    with kit.rangement("GrandChene", abri=0.8):
        points = [Vector(tunnel(i / 60, j / 34)) for j in range(35) for i in range(61)]
        faces = [(j * 61 + i, (j + 1) * 61 + i, (j + 1) * 61 + i + 1, j * 61 + i + 1) for j in range(34) for i in range(60)]
        c = points[17 * 61 + 30] - points[17 * 61]
        n = (points[faces[30][1]] - points[faces[30][0]]).cross(points[faces[30][2]] - points[faces[30][0]])
        if n.y > 0:                 # On le voit de l'intérieur : la voûte regarde vers le bas.
            faces = [tuple(reversed(x)) for x in faces]
        kit.MORCEAUX.setdefault("GrandChene", []).append((points, faces, [[(points[i].z, (i % 61) / 60 * tour_du_tunnel) for i in fa]
                                                                          for fa in faces], [(0.8, 0.35, 0.1)] * len(points), "Ecorce", True))
    for z in (-3.5, -12.5):
        for s in (-1, 1):
            x = ARCHE_X + s * 3.15
            kit.boite((x, 3.6, z), (0.5, 0.05, 0.05), "Fer", petite=False, abri=1.0)
            kit.lanterne(x - s * 0.25, 3.3, z, "A")

    # Les grosses racines qui dessinent la rue.
    racines = (
        ([(-3, 6.5, -3), (-9, 5.0, 6), (-12, 2.8, 16), (-11, 0.9, 25), (-12, -1.2, 31)], [3.0, 2.6, 2.2, 1.6, 0.7]),
        ([(10, 6.0, -1), (13, 4.0, 6), (14, 1.8, 14), (13.4, -0.9, 23)], [2.4, 1.9, 1.5, 0.7]),
        ([(11, 5.0, -12), (18, 6.2, -16), (24, 4.0, -19), (27, -0.6, -21)], [2.0, 1.2, 1.1, 1.1]),
        ([(-4, 6.0, -11), (-10, 3.6, -15), (-15, 0.5, -20), (-17, -5, -26.5), (-17, -10, -29)], [2.6, 2.0, 1.6, 1.3, 0.8]),
        ([(9, -2.0, -19), (13, -2.0, -24), (16, -4, -27.5), (15, -10, -30)], [2.0, 1.6, 1.3, 0.8]),
    )
    for points, rayons in racines:
        f.tube(points, rayons, objet="GrandChene", cotes=44, pas=0.4, mousse=0.9, sillons=0.17, noeuds=0.2)
    # De petites racines courent sur les grosses, et se perdent dans la terre.
    for points, _ in racines[:2]:
        for _ in range(4):
            k = random.randint(1, 2)
            p = Vector(points[k]) + f.au_hasard(1.0)
            q = p + f.au_hasard(5.0)
            f.tube([p, p.lerp(q, 0.5) + Vector((0, -p.y * 0.45, 0)), Vector((q.x, -0.3, q.z))], [0.5, 0.36, 0.14], objet="GrandChene", cotes=9, pas=0.5,
                   mousse=0.9, solide=False)
    champignons(pied, CHENE_TRONC + 0.2, 1.0, 7.0, 12)
    champignons(pied, CHENE_TRONC - 0.1, 11.0, 17.0, 10)

    coeur = pied + Vector((0, 44, 0))
    for i in range(9):
        a = math.tau * i / 9 + 0.3
        vers = Vector((math.cos(a), 0, math.sin(a)))
        bas = pied + Vector((0, 25.0 + 4.0 * (i % 3), 0)) + vers * 5.6
        branche_feuillue(bas, vers + Vector((0, 0.15, 0)), random.uniform(21, 27), 2.1, "Lointain_BranchesDuChene%d" % (i % 2), coeur, monte=0.4,
                         ramifie=5, feuilles=62, taille=4.4, masse=7.0)
    for i in range(6):
        a = math.tau * i / 6
        vers = Vector((math.cos(a), 0.9, math.sin(a)))
        branche_feuillue(pied + Vector((0.5, 47, -0.5)), vers, random.uniform(11, 16), 1.7, "Lointain_BranchesDuChene0", coeur, ramifie=3, feuilles=56,
                         taille=4.6, masse=7.5)


def arbre_habite(milieu, sol, numero):
    pied = Vector((milieu.x, sol, milieu.z))

    def pied_large(p, dehors, a, s, r):
        return r + 0.8 * (0.5 + 0.5 * math.cos(a * 5)) * math.exp(-max(p.y - sol, 0.0) / 1.3)
    f.tube([pied - Vector((0, 1, 0)), pied + Vector((0, 4, 0)), pied + Vector((0, 14, 0)), pied + Vector((1.5, 44, 1))],
           [ARBRE_TRONC * 1.25, ARBRE_TRONC, ARBRE_TRONC * 0.88, ARBRE_TRONC * 0.5], cotes=64, pas=0.5, sillons=0.08, noeuds=0.06, forme=pied_large,
           mousse=0.7, cotes_solides=12)
    for i in range(5):
        a = math.tau * i / 5 + 0.5
        vers = Vector((math.cos(a), 0, -math.sin(a)))
        f.tube([pied + vers * 3.0 + Vector((0, 2, 0)), pied + vers * 6.4 + Vector((0, 0.5, 0)), pied + vers * 8.6 - Vector((0, 0.8, 0))], [1.3, 0.9, 0.4],
               cotes=18, pas=0.45, mousse=0.9)
        # Les bras de bois qui portent la plateforme.
        haut = Vector((milieu.x, milieu.y - 0.5, milieu.z)) + vers * (ARBRE_BORD - 1.0)
        f.rondin(pied.lerp(milieu, 0.45) + vers * 3.6, haut, 0.26, cotes=10)
    champignons(pied, ARBRE_TRONC, sol + 1.0, sol + 6.0, 5)
    coeur = pied + Vector((1, 42, 1))
    for i in range(7):
        a = math.tau * i / 7 + numero
        vers = Vector((math.cos(a), 0.25, math.sin(a)))
        branche_feuillue(pied + Vector((0.8, 26.0 + 2.6 * i, 0.5)) + vers * 2.0, vers, random.uniform(11, 15), 1.05,
                         "Lointain_Branches%d" % numero, coeur, ramifie=3, feuilles=44, taille=3.8, masse=5.2)
    f.couronne(pied + Vector((1.5, 48, 1)), (9, 6, 9), 90, 4.2, "Lointain_Couronnes_%d" % numero, coeur)


def le_pont_de_racines():
    demi = ARCHE_DEMI - 0.5
    a, b = Vector((ARCHE_X, 0, RAVIN_SUD)), Vector((ARCHE_X, SOL_CLAIRIERE, RAVIN_NORD))
    f.solide_pente(a, b, demi * 2 + 2.0)

    def dessus(u, v):
        x = ARCHE_X + (u * 2 - 1) * 4.2
        z = RAVIN_SUD + 1.0 + (RAVIN_NORD - RAVIN_SUD - 2.0) * v
        y = max(0.0, min(SOL_CLAIRIERE, (RAVIN_SUD - z) / 10.0 * SOL_CLAIRIERE))
        fil = abs(math.sin(x * 2.2 + 0.7 * kit.bruit(z / 3, x / 2, 0, 2)))
        return (x, y + 0.02 - 0.07 * fil ** 2 + 0.03 * kit.bruit(x, z / 2, 0, 2) - 0.1 * (abs(u * 2 - 1) > 0.99) * 6, z)
    with kit.rangement("Sol_PontDeRacines"):
        kit.grille(dessus, 70, 36, "SolForet", couleur=lambda p: (0.55 * (1 - kit.lisse01(1.5, 3.2, abs(p.x - ARCHE_X))), 0.45, 0.85))
    for i in range(7):                # Les racines qui portent le pont, par-dessous.
        x = ARCHE_X - 3.3 + 1.1 * i
        f.tube([(x + random.uniform(-1, 1), -1.6, -23), (x, -0.75, -27.5), (x + random.uniform(-0.5, 0.5), 0.15, -31), (x, 1.05, -35), (x + random.uniform(-1, 1), 0.6, -39)],
               [0.9, 0.72, 0.66, 0.72, 0.9], cotes=14, pas=0.5, mousse=0.9, solide=False)
    for sens in (-1, 1):
        x = ARCHE_X + sens * (demi + 0.9)
        f.tube([(x + sens * 2.0, -1.5, -18), (x + sens * 0.4, 0.5, -25), (x, 1.7, -31), (x + sens * 0.4, 2.4, -37), (x + sens * 3.0, 1.0, -43)],
               [1.8, 1.1, 0.9, 1.0, 0.5], cotes=24, pas=0.45, mousse=1.0)
        f.tube([(x - sens, -2.6, -24), (x - sens * 1.5, -1.0, -31), (x - sens, -0.6, -38)], [1.6, 0.9, 1.3], cotes=16, mousse=0.9)
        bout = OUEST if sens < 0 else EST
        for z, y in ((RAVIN_SUD + 0.4, 0.0), (RAVIN_NORD - 0.4, SOL_CLAIRIERE)):
            f.rambarde([(x + sens * 0.9, y, z), (bout, y, z)], solide=False, pas=2.2)
            f.solide_garde_corps((x, y, z), (bout, y, z))


# --- Les hauteurs -----------------------------------------------------------------

def bord_de_plateforme(centre, y, dehors, ouvertures, lanternes=0.12):
    """Le garde-corps rond d'une plateforme, ouvert sur ses accès : (x, z, largeur)."""
    r = dehors - 0.2
    n = 128
    coins = []
    for i in range(33):
        a = math.tau * i / 32
        coins.append(Vector((centre[0] + math.cos(a) * r, y, centre[1] + math.sin(a) * r)))
    points = [coins[i // 4].lerp(coins[i // 4 + 1], (i % 4) / 4) for i in range(n)]

    def ouvert(i):
        c = (points[i] + points[(i + 1) % n]) / 2
        return any(math.hypot(ox - c.x, oz - c.z) < large / 2 + 0.2 for ox, oz, large in ouvertures)
    trous = [i for i in range(n) if ouvert(i)]
    if not trous:
        trous = [0]
    ligne = []
    for k in range(1, n + 1):
        i = (trous[0] + k) % n
        if ouvert(i):
            if len(ligne) > 1:
                f.rambarde(ligne, lanternes=lanternes)
            ligne = []
        else:
            ligne = (ligne or [points[i]]) + [points[(i + 1) % n]]


def les_hauteurs():
    haut = CHENE.y
    # L'escalier monte à droite de la rue, en deux volées, jusqu'à un palier.
    f.escalier((20, 0, 28), (20, 4.5, 17.2), 4.0, 0.0)
    f.plancher(18, 22, 13.2, 17.2, 4.5)
    kit.solide((18, 0, 13.2), (22, 4.4, 17.2))
    for x in (18.2, 21.8):
        for z in (13.5, 16.9):
            f.rondin((x, -0.2, z), (x, 4.2, z), 0.17)
        for h in range(16):
            f.rondin((x, 0.13 + h * 0.25, 13.2), (x, 0.13 + h * 0.25, 17.2), 0.13, random.choice(("Bois", "BoisGris")), cotes=8)
    f.escalier((20, 4.5, 13.2), (20, 9, 2.4), 4.0, 0.0)
    for x in (17.85, 22.15):
        f.rambarde([(x, 0, 28), (x, 4.5, 17.2), (x, 4.5, 13.2), (x, 9, 2.4)], lanternes=0.12)
    f.plancher(12, 26, -4, 2.4, haut)
    for x, z in ((25, 1.4), (25, -3), (16, 1.4), (22, -3)):
        f.rondin((x, -0.3, z), (x, haut - 0.5, z), 0.34, cotes=12)
        kit.solide((x - 0.35, 0, z - 0.35), (x + 0.35, haut - 0.5, z + 0.35))
        for dx in (-1, 1):
            f.rondin((x, haut - 2.6, z), (x + dx * 1.7, haut - 0.6, z), 0.13)
    f.rambarde([(22.2, haut, 2.25), (25.85, haut, 2.25), (25.85, haut, -3.85), (17.3, haut, -3.85)], lanternes=0.2)
    f.rambarde([(12.8, haut, 2.25), (17.8, haut, 2.25)])

    # La plateforme du Grand Chêne, ouverte sur le palier, les deux ponts et l'auberge.
    ouest, est = Vector((-9.3, haut, -5.5)), Vector((17.2, haut, -10.0))
    f.plancher_rond((CHENE.x, CHENE.z), CHENE_TRONC - 0.8, CHENE_BORD, haut, 0.35, tronc=CHENE_TRONC + 0.1)
    for i in range(18):               # Les bras qui la portent.
        a = math.tau * (i + 0.5) / 18
        d = Vector((math.cos(a), 0, math.sin(a)))
        if abs(d.x) < 0.42:
            continue
        c = Vector((CHENE.x, 0, CHENE.z))
        f.rondin(c + d * 9.2 + Vector((0, 5.4, 0)), c + d * 12.6 + Vector((0, haut - 0.5, 0)), 0.22)
    ouvertures = [(16.6, -3.2, 3.0), (15.6, -1.2, 3.2), (14, 0.9, 3.2), (12.6, 2.2, 2.2), (est.x, est.z, 3.0), (-3.4, -19.2, 7.0)]
    with f.visage("Etouffee"):
        bord_de_plateforme((CHENE.x, CHENE.z), haut, CHENE_BORD, ouvertures)
    with f.visage("Delivree"):
        bord_de_plateforme((CHENE.x, CHENE.z), haut, CHENE_BORD, ouvertures + [(ouest.x, ouest.z, 3.0)])

    # L'auberge, sur une terrasse au-dessus du ravin : on y voit la Roncière.
    f.plancher(-13, -1, -30, -17, haut)
    m.maison(-6.4, -23.25, 90, y=haut, L=9.5, P=6.0, etages=1, toit="Bardeau", enduit="EnduitOcre", volets="VoletRouge", motif="croix", pente=48,
             lucarnes=2, avancee=0.0, H0=2.6, HE=2.3, porte_x=2.6, cheminee=True, fleuri=0.7)
    with kit.cadre(-6.4, haut, -23.25, ry=90):
        m.enseigne(-1.6, 3.4, "chope")
        kit.applique(1.2, 2.0, "A")
    f.rambarde([(-12.85, haut, -17.15), (-12.85, haut, -29.85), (-1.15, haut, -29.85), (-1.15, haut, -20.6)], lanternes=0.2)
    f.rambarde([(-12.85, haut, -17.15), (-6.2, haut, -17.15)])
    for a, b in (((-12.4, FOND, -29.4), (-11, haut - 0.4, -29)), ((-3, FOND, -29.4), (-2, haut - 0.4, -29)), ((-7, FOND, -29.4), (-6.6, haut - 0.4, -29)),
                 ((-12, 0, -21), (-12, haut - 0.4, -18))):
        f.rondin(a, b, 0.42, cotes=12)
        kit.solide((a[0] - 0.4, a[1], a[2] - 0.4), (b[0] + 0.4, b[1], b[2] + 0.4))
    f.rondin((-12.2, 0.5, -29.3), (-3, haut - 1, -29.1), 0.16)
    f.rondin((-2.2, 0.5, -29.3), (-11, haut - 1, -29.1), 0.16)
    with kit.cadre(-3.2, haut, -22.6):    # Une table. Son mur invisible est haut : on ne saute pas la rambarde depuis elle.
        kit.boite((0, 0.78, 0), (0.9, 0.07, 1.7), "BoisClair", biseau=0.015, petite=False)
        for s in (-1, 1):
            kit.boite((0, 0.38, s * 0.6), (0.7, 0.76, 0.08), "BoisSombre", petite=False)
            kit.boite((s * 0.75, 0.44, 0), (0.28, 0.06, 1.6), "Bois", biseau=0.01, petite=False)
            kit.boite((s * 0.75, 0.21, 0), (0.22, 0.42, 1.2), "BoisSombre", petite=False)
        for dx, dz in ((0.2, 0.4), (-0.2, -0.3), (0.1, -0.5)):
            kit.cylindre((dx, 0.82, dz), (dx, 0.97, dz), 0.05, 0.055, "BoisClair", cotes=9)
        kit.solide((-0.9, 0, -0.85), (0.9, 2.4, 0.85))

    # Les arbres habités de l'est et du nord, et leurs ponts.
    f.plancher_rond((ARBRE_EST.x, ARBRE_EST.z), ARBRE_TRONC - 0.6, ARBRE_BORD, ARBRE_EST.y, 1.1, tronc=ARBRE_TRONC * 0.95)
    bord_de_plateforme((ARBRE_EST.x, ARBRE_EST.z), ARBRE_EST.y, ARBRE_BORD, [(27.9, -13.8, 3.0), (35.4, -24.4, 3.0), (43.6, -13, 4.0)])
    f.passerelle(est, (28.0, ARBRE_EST.y, -13.8), 3.0, 0.5)
    f.passerelle((35.4, ARBRE_EST.y, -24.2), (29.2, ARBRE_NORD.y, -43.7), 3.0, 1.2)
    f.plancher(43, 50, -17, -8, ARBRE_EST.y)
    for z in (-16.5, -8.5):
        f.rondin((49.4, 0, z), (49.4, ARBRE_EST.y - 0.5, z), 0.3)
        f.rondin((44.0, 4.0, z), (49.2, ARBRE_EST.y - 0.6, z), 0.18)
    m.maison(45.4, -12.5, -90, y=ARBRE_EST.y, L=8.0, P=4.6, etages=0, toit="Bardeau", enduit="Enduit", volets="VoletVert", planches=True, H0=2.7, pente=50,
             lucarnes=0, porte_x=-1.8, fleuri=0.4)
    f.rambarde([(43.15, ARBRE_EST.y, -11.2), (43.15, ARBRE_EST.y, -8.15), (45.4, ARBRE_EST.y, -8.15)])
    f.rambarde([(43.6, ARBRE_EST.y, -16.85), (45.4, ARBRE_EST.y, -16.85)])
    f.plancher_rond((ARBRE_NORD.x, ARBRE_NORD.z), ARBRE_TRONC - 0.6, ARBRE_BORD, ARBRE_NORD.y, 0.2, tronc=ARBRE_TRONC * 0.97)
    bord_de_plateforme((ARBRE_NORD.x, ARBRE_NORD.z), ARBRE_NORD.y, ARBRE_BORD, [(29.2, -43.6, 3.0), (19.6, -52, 4.0)])
    # On redescend dans la clairière.
    f.escalier((9.0, SOL_CLAIRIERE, -52), (19.4, ARBRE_NORD.y, -52), 4.0, SOL_CLAIRIERE)
    f.plancher(19.4, 21.4, -54, -50, ARBRE_NORD.y)
    for z in (-54.15, -49.85):
        f.rambarde([(9.0, SOL_CLAIRIERE, z), (19.4, ARBRE_NORD.y, z)], lanternes=0.12)
    # L'arbre de l'ouest : son pont est tombé, et revient quand la ville est délivrée.
    haut = ARBRE_OUEST.y
    f.plancher_rond((ARBRE_OUEST.x, ARBRE_OUEST.z), ARBRE_TRONC - 0.6, ARBRE_BORD, haut, 0.9, tronc=ARBRE_TRONC * 0.96)
    f.escalier((-30, 0, 24.5), (-30, haut, 8.7), 4.0, 0.0)
    f.plancher(-32, -28, 6.8, 8.7, haut)
    for x in (-32.15, -27.85):
        f.rambarde([(x, 0, 24.5), (x, haut, 8.7)], lanternes=0.1)
    with f.visage("Etouffee"):
        bord_de_plateforme((ARBRE_OUEST.x, ARBRE_OUEST.z), haut, ARBRE_BORD, [(-30, 8.7, 4.0)], lanternes=0.0)
        # Ce qui reste du pont pend dans le vide.
        for s in (-1, 1):
            o.corde((-21.9, haut + 0.9, -1.5 + s * 1.3), (-21.4, haut - 6.5, -1.2 + s * 1.0), -0.1, 0.05, n=8)
        for i in range(12):
            kit.boite((-21.55 + 0.02 * i, haut - 0.6 - 0.45 * i, -1.4), (0.07, 0.24, 2.6), "Bois", rx=random.uniform(-7, 7), rz=random.uniform(-9, 9),
                      petite=False)
    with f.visage("Delivree"):
        bord_de_plateforme((ARBRE_OUEST.x, ARBRE_OUEST.z), haut, ARBRE_BORD, [(-30, 8.7, 4.0), (-21.9, -1.5, 3.0)])
        f.passerelle(ouest, (-21.8, haut, -1.5), 3.0, 0.6)


# --- La rue -----------------------------------------------------------------------

def la_porte():
    """La porte de la ville : une palissade de troncs taillés en pointe, deux
    tours de guet, et de grands battants fermés derrière le héros."""
    x = OUEST - 1
    while x < EST + 1:
        r = random.uniform(0.32, 0.42)
        if not (-3.4 < x + r < 3.4):
            h = random.uniform(6.4, 7.4)
            z = SUD + 0.7 + random.uniform(-0.08, 0.08)
            p = Vector((x + r, h, z))
            f.rondin((x + r, -0.5, z), p, r, random.choice(("BoisGris", "BoisSombre", "BoisGris")), cotes=9, bouts=False)
            kit.cylindre(p, p + Vector((0, 0.9, 0)), r * 0.95, 0.03, "BoisClair", cotes=9, lisse=False, bouts=False, petite=False)
        x += r * 1.93
    for h in (2.0, 5.2):
        for a, b in ((OUEST, -7), (7, EST)):
            f.rondin((a, h, SUD + 0.25), (b, h, SUD + 0.25), 0.16)
    kit.solide((OUEST, 0, SUD), (EST, 14, SUD + 3))
    # Les battants.
    for s in (-1, 1):
        for i in range(10):
            kit.boite((s * (0.17 + 0.32 * i), 3.0 + 0.03 * i, SUD - 0.1), (0.31, 6.0 + 0.06 * i, 0.16), "Bois", fil=(0, 1, 0), biseau=0.015, petite=False)
        for h in (0.9, 3.1, 5.2):
            kit.boite((s * 1.65, h, SUD - 0.24), (3.0, 0.3, 0.12), "BoisSombre", biseau=0.02, petite=False)
            kit.boite((s * 1.75, h, SUD - 0.31), (2.7, 0.1, 0.03), "Fer", petite=False)
        kit.poutre((s * 0.3, 1.1, SUD - 0.22), (s * 3.0, 2.95, SUD - 0.22), 0.22, 0.1, petite=False, haut=(0, 0, 1))
    kit.boite((0, 3.2, SUD - 0.42), (3.4, 0.28, 0.22), "BoisSombre", biseau=0.03, petite=False)
    f.rondin((-4.2, 6.7, SUD - 0.2), (4.2, 6.7, SUD - 0.2), 0.36, cotes=12)
    kit.solide((-3.4, 0, SUD - 0.4), (3.4, 7, SUD))
    for x0 in (-7.0, 3.6):
        c = x0 + 1.7
        for h in range(29):                    # Des rondins croisés, comme une cabane.
            y = 0.17 + h * 0.29
            for k in (0, 1):
                if h % 2:
                    f.rondin((x0 - 0.25, y, SUD - 2.45 + 2.3 * k), (x0 + 3.65, y, SUD - 2.45 + 2.3 * k), 0.165, random.choice(("Bois", "BoisGris")))
                else:
                    f.rondin((x0 + 0.15 + 3.1 * k, y, SUD - 2.85), (x0 + 0.15 + 3.1 * k, y, SUD + 0.25), 0.165, random.choice(("Bois", "BoisGris")))
        f.plancher(x0 - 0.5, x0 + 3.9, SUD - 3.1, SUD + 0.5, 8.7)
        for px in (x0 - 0.2, x0 + 3.6):
            for pz in (SUD - 2.8, SUD + 0.2):
                f.rondin((px, 8.6, pz), (px, 11.6, pz), 0.13)
        f.rambarde([(x0 - 0.3, 8.7, SUD - 2.95), (x0 + 3.7, 8.7, SUD - 2.95)], solide=False)
        with kit.cadre(c, 0, SUD - 1.3):
            o.toit(4.6, 3.6, 11.5, 45, matiere="Bardeau", debord=0.4, bout=0.35)
        for angle, dx in ((90, 2.3), (-90, -2.3)):
            with kit.cadre(c + dx, 0, SUD - 1.3, ry=angle):
                kit.pignon(3.6, 11.5, 1.8)
        kit.lanterne(c, 7.0, SUD - 3.1, "A")
        kit.solide((x0, 0, SUD - 2.75), (x0 + 3.4, 12, SUD))
    mo.lampadaire(-3.7, SUD - 6.0, 90)
    mo.lampadaire(3.7, SUD - 6.0, -90)


def pile_de_troncs(x, z, longueur, r=0.5, y=0.0, rangs=(3, 2, 1)):
    """Des troncs coupés, couchés le long de z ; on voit leurs coupes."""
    for k, n in enumerate(rangs):
        for i in range(n):
            rr = r * random.uniform(0.88, 1.05)
            px = x + (i - (n - 1) / 2) * r * 2.02
            py = y + r + k * r * 1.74
            dz = random.uniform(-0.25, 0.25)
            a, b = Vector((px, py, z - longueur / 2 + dz)), Vector((px, py, z + longueur / 2 + dz))
            f.tube([a, a.lerp(b, 0.5), b], [rr, rr * 0.96, rr * 0.92], cotes=14, pas=0.8, sillons=0.07, noeuds=0.03, solide=False, taille=1.6, mousse=0.35)
            for bout, s in ((a, -1), (b, 1)):
                for t, mat in ((0.94, "BoisClair"), (0.55, "BoisClair"), (0.16, "Bois")):
                    kit.cylindre(bout, bout + Vector((0, 0, s * (0.012 + 0.006 * (1 - t)))), rr * t, rr * t * 0.98, mat, cotes=14, petite=False)
    demi = (rangs[0] / 2) * r * 2.02
    kit.solide((x - demi, y, z - longueur / 2), (x + demi, y + r * 2 * (1 + 0.8 * (len(rangs) - 1)), z + longueur / 2))
    ENCOMBRE.append((x, z, max(demi, longueur / 2)))


def souche(x, z, r, h, y=0.0, hache=False):
    f.tube([(x, y - 0.4, z), (x, y + 0.1, z), (x + 0.03, y + h, z)], [r * 1.5, r * 1.12, r], cotes=20, pas=0.2, sillons=0.12, noeuds=0.1, solide=False, taille=1.6,
           mousse=0.7, bout=True)
    kit.solide((x - r * 0.8, y, z - r * 0.8), (x + r * 0.8, y + h, z + r * 0.8))
    if hache:
        kit.poutre((x + 0.05, y + h + 0.06, z), (x + 0.55, y + h + 0.62, z + 0.12), 0.045, 0.035, "BoisClair", petite=False)
        kit.boite((x + 0.02, y + h + 0.04, z), (0.2, 0.13, 0.03), "Acier", rz=38, petite=False)


def etal_de_rue(x, z, rue, couleur, contenu):
    """Un étal de bois sous un auvent de toile."""
    with kit.cadre(x, 0, z, ry=rue):
        kit.boite((0, 0.98, 0), (3.4, 0.07, 1.1), "BoisClair", biseau=0.015, petite=False)
        for i in range(12):
            kit.boite((-1.6 + 0.29 * i, 0.48, 0.5), (0.27, 0.92, 0.05), "Bois", fil=(0, 1, 0), petite=False)
        for sx in (-1, 1):
            for pz, h in ((0.55, 2.35), (-0.6, 2.75)):
                f.rondin((sx * 1.7, -0.1, pz), (sx * 1.7, h, pz), 0.065)
        n = 9
        for i in range(n):
            a, b = -1.95 + 3.9 * i / n, -1.95 + 3.9 * (i + 1) / n
            coins = [(a, 0.75, 2.8), (b, 0.75, 2.8), (b, -1.0, 2.25), (a, -1.0, 2.25)]
            o.toile(coins, couleur if i % 2 else "TissuCreme", lambda u, v, p: 0.02 + 0.12 * v, colonnes=2, lignes=6)
        for i in range(4):
            px = -1.25 + 0.83 * i
            for k in range(9):
                kit.caillou((px + random.uniform(-0.26, 0.26), 1.07 + 0.05 * (k % 3), random.uniform(-0.3, 0.3)), (0.075, 0.07, 0.075), contenu[i % len(contenu)],
                            bosses=0.08, finesse=1, lisse=True)
        kit.solide((-1.75, 0, -0.55), (1.75, 1.1, 0.55))


def guirlande_de_lanternes(a, b, ventre, n):
    """Une corde tendue au-dessus de la rue, et ses lanternes."""
    points = o.corde(a, b, ventre, 0.02, n=20)
    for i in range(1, n + 1):
        t = i / (n + 1) * 20
        p = points[int(t)].lerp(points[min(int(t) + 1, 20)], t - int(t))
        kit.lanterne(p.x, p.y - 0.42, p.z, "A", taille=0.85)


def la_rue():
    la_porte()
    # Une vieille racine passe au-dessus de la rue : elle encadre le Grand Chêne.
    f.tube([(-15, -1, 40), (-10, 6.0, 39), (-1, 8.6, 38), (8, 7.2, 38.5), (13, 2.0, 40), (14, -1.5, 41)], [2.0, 1.5, 1.2, 1.2, 1.4, 1.7], cotes=34, pas=0.35,
           mousse=1.0, sillons=0.17, noeuds=0.2)
    for a, b in (((-9, 5.5, 39), (-6.5, -0.4, 36.5)), ((9, 6.4, 38.6), (10.4, -0.4, 36.6))):
        f.tube([a, Vector(a).lerp(Vector(b), 0.55) + f.au_hasard(0.5), b], [0.4, 0.3, 0.2], cotes=9, pas=0.5, mousse=0.8, solide=False)
    # Les maisons de l'est.
    m.maison(8.0, 50.5, -90, L=10.6, P=11.0, etages=1, toit="Bardeau", enduit="Enduit", volets="VoletVert", motif="croix", pente=44, lucarnes=2, fleuri=0.5,
             avancee=0.3, lierre_sur=(3,))
    m.maison(27.0, 46.0, -90, L=11.0, P=10.6, etages=1, toit="Bardeau", enduit="EnduitGris", volets="VoletBleu", motif="epi", pente=46, lucarnes=2, fleuri=0.4)
    m.maison(28.0, 30.0, -90, L=9.4, P=10.6, etages=1, toit="Bardeau", enduit="EnduitOcre", volets="VoletRouge", motif="serre", pente=42, lucarnes=1,
             faite="pignon", planches=True, fleuri=0.4)
    kit.solide((19, 0, 45.2), (21, 6, 55.8))
    mo.tas_de_bois(20.4, 41.6, 180, L=4.0, h=1.5)
    mo.tas_de_bois(25.7, 30.0, -90, L=3.2, h=1.4)
    # Des piles de bois et deux étals resserrent la rue, sans cacher l'escalier.
    pile_de_troncs(10.5, 33.0, 5.0, rangs=(2, 1))
    pile_de_troncs(12.4, 26.7, 3.4, r=0.42, rangs=(2, 1))
    pile_de_troncs(-5.0, 27.0, 4.0, rangs=(2, 1))
    etal_de_rue(-6.0, 48.7, 90, "TissuOcre", ("Pomme", "Courge", "Legume", "Champignon"))
    etal_de_rue(-6.0, 36.2, 90, "TissuRouge", ("Champignon", "Pain", "Pomme"))
    for x, z, y, s in ((5.4, 41.8, 0, -90), (-5.3, 43.0, 0, 90), (6.6, 22.5, 0, -110), (-6.2, 18.0, 0, 90), (16.8, 30.2, 0, 180), (25.2, 38.6, 0, 180),
                       (24.6, 20.4, 0, 90), (-20.0, 34.2, 0, 180), (-34.0, 30.4, 0, 90), (7.8, -38.6, SOL_CLAIRIERE, 180), (-8.6, -57.2, SOL_CLAIRIERE, 60),
                       (6.6, -55.6, SOL_CLAIRIERE, 0), (-16.4, -62.6, SOL_CLAIRIERE, 40), (17.0, -61.5, SOL_CLAIRIERE, 0)):
        mo.lampadaire(x, z, s, y=y)
    for x, z, r, h, hache in ((-3.9, 12.0, 0.62, 0.62, True), (-7.6, 22.4, 0.8, 0.45, False), (24.2, 35.6, 0.6, 0.6, True), (14.6, 36.6, 0.95, 0.5, False),
                              (-36.0, 30.0, 0.7, 0.6, True)):
        souche(x, z, r, h, hache=hache)
        ENCOMBRE.append((x, z, r * 1.6))
    o.placer()
    for x, z in ((6.9, 57.4), (6.6, 44.0), (25.6, 40.0), (26.2, 24.6)):
        metiers.tonneau(x, -z)
        o.solide((x, -z, 0.45), (0.75, 0.75, 0.9))
        ENCOMBRE.append((x, z, 0.5))
    for x, z, t, a in ((5.9, 56.6, 0.8, 12), (25.9, 41.2, 0.7, -9), (6.3, 57.9, 0.6, 30)):
        metiers.caisse(x, -z, 0.0, t, a)
        o.solide((x, -z, t / 2), (t, t, t), a)
    metiers.charrette(23.4, -36.6, 100, "Tonneaux")
    o.placer()
    ENCOMBRE.append((23.4, 36.6, 2.2))
    # Les cordes de lanternes, de la vieille racine au Grand Chêne.
    guirlande_de_lanternes((-4, 9.2, 37.6), (-2.4, 10.6, 4.0), 2.6, 7)
    guirlande_de_lanternes((5.5, 8.7, 37.8), (10.2, 10.2, 4.2), 2.4, 7)
    with f.visage("Delivree"):
        mo.fanions((-9.6, 6.6, 38.6), (7.8, 7.4, 45.6), 1.2)
        mo.fanions((-2.6, 10.2, 5.0), (17.7, 6.0, 21.0), 1.6)
        mo.fanions((-3.4, 8.9, 59.2), (3.6, 8.9, 59.2), 0.7)


def la_scierie():
    """Une halle ouverte : la grande scie, les troncs qui attendent, et l'enclume
    du forgeron, qui s'est installé là."""
    poteaux = [(x, z) for x in (28, 44) for z in (2, 11, 20)]
    for x, z in poteaux:
        kit.boite((x, 0.25, z), (1.1, 0.5, 1.1), "PierreTaille", biseau=0.06, jeu=0.03, petite=False)
        f.rondin((x, 0.3, z), (x, 6.0, z), 0.34, cotes=12)
        kit.solide((x - 0.45, 0, z - 0.45), (x + 0.45, 6, z + 0.45))
        for dz in (-1, 1):
            if 2 <= z + dz * 9 <= 20:
                kit.poutre((x, 4.4, z), (x, 5.9, z + dz * 1.6), 0.18, 0.18, petite=False)
        kit.poutre((x, 4.4, z), (x + (1.6 if x == 28 else -1.6), 5.9, z), 0.18, 0.18, petite=False)
    for x in (28, 44):
        kit.poutre((x, 6.05, 1.0), (x, 6.05, 21.0), 0.34, 0.36, petite=False)
    pente = 30
    haut = 8.0 * math.tan(math.radians(pente))
    for z in (2, 6.5, 11, 15.5, 20):          # Les fermes de la charpente.
        kit.poutre((27.2, 6.1, z), (44.8, 6.1, z), 0.26, 0.3, petite=False)
        kit.poutre((36, 6.1, z), (36, 6.0 + haut - 0.2, z), 0.24, 0.24, petite=False, haut=(0, 0, 1))
        for s in (-1, 1):
            kit.poutre((36 + s * 8.0, 6.2, z), (36, 6.0 + haut - 0.1, z), 0.24, 0.28, petite=False, haut=(0, 0, 1))
            kit.poutre((36, 6.8, z), (36 + s * 4.0, 6.0 + haut * 0.5, z), 0.16, 0.18, petite=False, haut=(0, 0, 1))
    with kit.cadre(36, 0, 11, ry=90):
        o.toit(18.6, 16.0, 6.2, pente, matiere="Bardeau", debord=0.9, bout=0.9, fleche=0.28)
    kit.solide((27, 6.0, 1.0), (45, 10.6, 21.0))
    with kit.cadre(44.6, 0, 11, ry=-90):
        kit.pan_de_bois(18.0, 0.0, 6.0)
    kit.solide((44, 0, 2), (45, 6, 20))
    kit.EMPRISES.append([(28, 2), (45, 2), (45, 20), (28, 20)])
    # La grande scie : un cadre qui monte et descend, et un tronc à moitié ouvert.
    for s in (-1, 1):
        f.rondin((37.5 + s * 1.3, 0, 13.0), (37.5 + s * 1.3, 4.6, 13.0), 0.18, cotes=10)
    f.rondin((35.9, 4.5, 13.0), (39.1, 4.5, 13.0), 0.16)
    kit.boite((37.5, 1.95, 13.0), (0.03, 3.0, 0.24), "Acier", petite=False, abri=1.0)
    for i in range(20):
        y = 0.55 + i * 0.145
        kit.piece([(37.5, y, 13.12), (37.5, y + 0.12, 13.12), (37.5, y + 0.03, 13.22), (37.52, y + 0.06, 13.12)], [(0, 1, 2), (0, 3, 2), (1, 3, 2)], "Acier",
                  petite=False, abri=1.0)
    for x in (36.7, 38.3):
        kit.poutre((x, 0.5, 5.0), (x, 0.5, 19.0), 0.2, 0.24, petite=False)
        for z in (5.4, 9, 13, 17, 18.7):
            kit.boite((x, 0.2, z), (0.3, 0.4, 0.3), "BoisSombre", petite=False)
    f.tube([(37.5, 1.2, 6.2), (37.5, 1.2, 10), (37.5, 1.2, 14.6)], [0.66, 0.62, 0.6], cotes=22, pas=0.6, sillons=0.07, noeuds=0.03, solide=False, taille=1.6, mousse=0.1,
           bout=True)
    for i in range(5):
        kit.boite((37.0 + 0.25 * i, 0.9 + 0.09 * (i % 3), 17.2), (0.2, 0.05, 3.6), "BoisClair", petite=False)
    kit.solide((36.4, 0, 5.0), (38.6, 2.0, 19.0))
    pile_de_troncs(42.0, 9.5, 9.0, r=0.55)
    for i in range(6):                        # Des planches qui sèchent.
        for k in range(5):
            kit.boite((41.0 + 0.36 * k, 0.12 + i * 0.13, 17.3), (0.33, 0.055, 4.2), "BoisClair", petite=False)
        for z in (15.8, 18.6):
            kit.boite((41.7, 0.06 + i * 0.13, z), (1.9, 0.05, 0.07), "BoisSombre", petite=False)
    kit.solide((40.7, 0, 15.2), (42.8, 0.95, 19.4))
    kit.tas(35.0, 0, 6.0, 1.1, 0.5, "Paille", n=0)           # La sciure.
    # Le coin du forgeron.
    kit.enclume(31.4, 0, 10.0, 90)
    with kit.cadre(32.6, 0, 13.4, ry=-90):
        kit.boite((0, 0.92, 0), (3.2, 0.1, 0.9), "BoisClair", biseau=0.02, petite=False)
        for sx in (-1.4, 1.4):
            for dz in (-0.35, 0.35):
                kit.boite((sx, 0.45, dz), (0.14, 0.9, 0.14), "BoisSombre", petite=False)
        for i in range(5):
            kit.poutre((-1.2 + 0.5 * i, 1.0, -0.25), (-1.2 + 0.5 * i + 0.1, 1.0, 0.3), 0.04, 0.04, random.choice(("Fer", "Bois")), petite=False)
            kit.boite((-1.15 + 0.5 * i, 1.01, 0.3), (0.16, 0.09, 0.08), "Acier", petite=False)
        kit.solide((-1.6, 0, -0.45), (1.6, 1.0, 0.45))
    kit.lanterne(31.6, 4.4, 11, "A")
    kit.cylindre((31.6, 4.75, 11), (31.6, 6.1, 11), 0.012, 0.012, "Fer", cotes=4, petite=False)
    kit.lanterne(38.5, 4.6, 6.5, "A")
    kit.cylindre((38.5, 4.95, 6.5), (38.5, 6.1, 6.5), 0.012, 0.012, "Fer", cotes=4, petite=False)
    # Le marchand de potions, en haut de l'escalier.
    with kit.cadre(23.5, CHENE.y, 0.9):
        kit.boite((0, 1.0, 0), (3.0, 0.08, 1.0), "BoisClair", biseau=0.015, petite=False)
        for i in range(10):
            kit.boite((-1.4 + 0.31 * i, 0.5, -0.42), (0.29, 0.94, 0.05), "Bois", fil=(0, 1, 0), petite=False)
        for sx in (-1, 1):
            f.rondin((sx * 1.55, 0, -0.5), (sx * 1.55, 2.6, -0.5), 0.07)
            f.rondin((sx * 1.55, 0, 1.2), (sx * 1.55, 2.9, 1.2), 0.07)
        for i in range(8):
            a, b = -1.8 + 3.6 * i / 8, -1.8 + 3.6 * (i + 1) / 8
            o.toile([(a, -1.35, 2.95), (b, -1.35, 2.95), (b, 0.95, 2.5), (a, 0.95, 2.5)], "TissuBleu" if i % 2 else "TissuCreme",
                    lambda u, v, p: 0.02 + 0.12 * v, colonnes=2, lignes=6)
        for i in range(9):
            x = -1.25 + 0.31 * i
            r = random.uniform(0.06, 0.1)
            kit.caillou((x, 1.04 + r, random.uniform(-0.25, 0.2)), (r, r * 1.1, r), random.choice(("Fiole", "Fiole", "FioleVerte")), bosses=0.0, finesse=2, lisse=True)
            kit.cylindre((x, 1.04 + r * 1.9, 0), (x, 1.04 + r * 3.0, 0), 0.022, 0.026, "BoisClair", cotes=6)
        kit.solide((-1.55, 0, -0.5), (1.55, 1.1, 0.5))


def le_vieux_quartier():
    m.maison(-15.0, 48.5, 90, L=11.6, P=11.0, etages=1, toit="Bardeau", enduit="EnduitRose", volets="VoletVert", motif="croix", pente=44, lucarnes=2,
             lierre_sur=(0, 1), fleuri=0.5)
    m.maison(-32.0, 41.0, 90, L=12.0, P=9.4, etages=1, toit="Bardeau", enduit="Enduit", volets="VoletBleu", motif="epi", pente=46, lucarnes=2, lierre_sur=(1, 0),
             fleuri=0.6)
    m.maison(-34.5, 20.0, 90, L=11.0, P=7.4, etages=0, toit="Bardeau", enduit="EnduitOcre", volets="VoletRouge", H0=2.9, planches=True, lucarnes=2, pente=50)
    m.maison(-17.0, 21.5, 90, L=9.6, P=6.8, etages=1, toit="Bardeau", enduit="Enduit", volets="VoletBleu", motif="serre", lucarnes=1, H0=2.5, HE=2.2, pente=48,
             lierre_sur=(1, 3))
    metiers.puits(-24.0, -35.5)
    o.placer()
    ENCOMBRE.append((-24.0, 35.5, 1.6))
    pile_de_troncs(-38.6, 30.6, 3.6, r=0.42, rangs=(2, 1))


# --- La clairière et la Roncière ------------------------------------------------------

def la_clairiere():
    y = SOL_CLAIRIERE
    # Un vieux foyer de pierre, au milieu, là où tous les chemins se rejoignent.
    c = Vector((ARCHE_X - 6.0, y, -51))
    for rang, (r, h) in enumerate(((2.05, 0.4), (1.95, 0.8), (1.88, 1.12))):
        n = 15
        for i in range(n):
            a0 = math.tau * (i + 0.5 * (rang % 2)) / n
            with kit.cadre(c.x, y, c.z, ry=math.degrees(a0)):
                kit.boite((0, h - 0.18, r), (math.tau * r / n - 0.03, 0.38, 0.5), "PierreTaille", biseau=0.05, jeu=0.03, petite=False)
    kit.cylindre((c.x, y, c.z), (c.x, y + 0.85, c.z), 1.7, 1.7, "Charbon", cotes=20, petite=False)
    for i in range(7):
        a = math.tau * i / 7
        f.rondin((c.x + math.cos(a) * 1.2, y + 0.9, c.z + math.sin(a) * 1.2), (c.x - math.cos(a) * 0.15, y + 1.55, c.z - math.sin(a) * 0.15), 0.1, "BoisGris")
    kit.marqueur("FeuDuFoyer", c.x, y + 1.0, c.z)
    f.solide_prisme([(c.x + math.cos(math.tau * i / 14) * 2.25, c.z + math.sin(math.tau * i / 14) * 2.25) for i in range(14)], y, y + 1.12)
    m.maison(10.0, -64.0, 0, y=y, L=11.0, P=9.6, etages=1, toit="Bardeau", enduit="EnduitGris", volets="VoletVert", motif="croix", pente=46, lucarnes=2,
             lierre_sur=(0, 3), fleuri=0.0, cheminee=False)
    m.maison(30.0, -74.0, -90, y=y, L=11.0, P=11.0, etages=1, toit="Bardeau", enduit="Enduit", volets="VoletRouge", motif="serre", pente=44, lucarnes=1,
             lierre_sur=(0,), fleuri=0.0, cheminee=False)
    # Deux pans de mur écroulés.
    for x0, z0, x1, z1, h in ((-37.5, -48, -37.5, -40, 3.4), (-37.5, -40.5, -30, -40.5, 2.0)):
        a, b = Vector((x0, y, z0)), Vector((x1, y, z1))
        L = (b - a).length
        rue = math.degrees(math.atan2((b - a).x, (b - a).z)) - 90
        with kit.cadre((x0 + x1) / 2, y, (z0 + z1) / 2, ry=rue):
            s = -L / 2
            graine = random.uniform(0, 50)
            while s < L / 2:
                l = random.uniform(0.45, 0.85)
                top = h * (0.62 + 0.55 * kit.bruit(s * 0.5 + graine, 0, 0, 2))
                yy = 0.0
                while yy < top:
                    e = random.uniform(0.28, 0.42)
                    kit.boite((s + l / 2, yy + e / 2, random.uniform(-0.04, 0.04)), (l - 0.02, e - 0.015, 0.7), "PierreMur", biseau=0.05, jeu=0.03, petite=False)
                    yy += e
                s += l
            kit.solide((-L / 2, 0, -0.45), (L / 2, h, 0.45))
        for _ in range(9):
            p = a.lerp(b, random.random()) + f.au_hasard(2.2)
            r = random.uniform(0.18, 0.4)
            kit.boite((p.x, y + r * 0.5, p.z), (r * 2, r * 1.3, r * 1.5), "PierreMur", ry=random.uniform(0, 180), rx=random.uniform(-20, 20), biseau=0.05, petite=False)
        kit.EMPRISES.append([(min(x0, x1) - 0.4, min(z0, z1) - 0.4), (max(x0, x1) + 0.4, min(z0, z1) - 0.4), (max(x0, x1) + 0.4, max(z0, z1) + 0.4),
                             (min(x0, x1) - 0.4, max(z0, z1) + 0.4)])
    for x, z, r, h in ((-12, -68, 1.3, 0.8), (-6, -72, 0.9, 0.6), (-34, -62, 1.5, 1.0), (22, -84, 1.2, 0.9), (0, -84, 1.6, 0.7)):
        souche(x, z, r, h, y=y)
        ENCOMBRE.append((x, z, r * 1.7))


def la_ronciere():
    """L'arbre mort du donjon : un tronc gris, creux, brisé, plus haut que tout."""
    pied, sol = RONCIERE, SOL_CLAIRIERE
    devant = pied.z + RONCIERE_TRONC + 1.6

    def tord(p, dehors, a, s, r):
        # Il est vrillé sur lui-même, avec de profondes gorges.
        k = p.y - sol
        gorge = max(0.0, math.cos(a * 5 + k * 0.07)) ** 3
        creve = max(0.0, k - 62.0) * 0.16 * max(0.0, kit.bruit(math.cos(a) * 2, math.sin(a) * 2, k * 0.2, 2) + 0.4)
        return max(0.1, r * (1.0 - 0.13 * gorge) - creve + 0.8 * (0.5 + 0.5 * math.cos(a * 6)) * math.exp(-max(k, 0.0) / 2.5))

    def front(dx, k):
        """Le z de l'écorce, devant, à `dx` du milieu et à la hauteur `k`."""
        r = RONCIERE_TRONC * (1.0 + 0.3 * max(0.0, 8.0 - k) / 10.0) + 0.5
        return pied.z + math.sqrt(max(1.0, r * r - dx * dx))

    def hors_de_la_bouche(p):
        dx, k = abs(p.x - pied.x), p.y - sol
        return not (p.z > pied.z and (dx / 4.7) ** 2 + (max(k, 0.0) / 8.9) ** 2 < 1.0)
    points = [pied - Vector((0, 2, 0)), pied + Vector((0, 8, 0)), pied + Vector((2, 34, -1)), pied + Vector((-1, 66, 2)), pied + Vector((3, 78, 2))]
    f.tube(points, [RONCIERE_TRONC * 1.3, RONCIERE_TRONC, 9.0, 5.5, 1.0], "EcorceMorte", objet="Ronciere", cotes=120, pas=0.65, sillons=0.09, noeuds=0.07,
           forme=tord, garder=hors_de_la_bouche, solide=False, taille=3.4, mousse=0.15)
    f.tube(points[:4], [RONCIERE_TRONC * 1.3, RONCIERE_TRONC, 9.0, 5.5], objet="Collisions-colonly", cotes=14, pas=5.0, sillons=0, noeuds=0, solide=False)
    for i in range(9):
        a = math.tau * i / 9 + 0.35
        vers = Vector((math.cos(a), 0, math.sin(a)))
        bas = pied + Vector((1, 28.0 + 7.0 * (i % 5), 0)) + vers * 5.5
        l = random.uniform(16, 28)
        p = [bas - vers * 2, bas + vers * l * 0.35 + Vector((0, 2.5, 0)), bas + vers * l * 0.62 + Vector((0, l * 0.3, 0)) + f.au_hasard(3),
             bas + vers * l + Vector((0, l * 0.34, 0)) + f.au_hasard(4)]
        f.tube(p, [2.4, 1.3, 0.75, 0.12], "EcorceMorte", objet="Lointain_BranchesMortes", cotes=12, pas=0.9, solide=False, taille=3.0, mousse=0.0)
        for _ in range(5):
            d = p[random.randint(1, 2)].lerp(p[2], random.random())
            v = (vers + f.au_hasard(0.9) + Vector((0, random.uniform(-0.1, 0.9), 0))).normalized() * random.uniform(4, 9)
            f.tube([d, d + v * 0.5 + f.au_hasard(1.0), d + v], [0.45, 0.24, 0.04], "EcorceMorte", objet="Lointain_BranchesMortes", cotes=6, pas=1.0, solide=False,
                   mousse=0.0)
    # Les racines qui encadrent la bouche, et celles qui rampent dans la clairière.
    for sens in (-1, 1):
        f.tube([(pied.x - sens * 1.0, sol + 10.0, devant - 1.7), (pied.x + sens * 1.6, sol + 9.6, devant - 1.0), (pied.x + sens * 4.2, sol + 7.2, devant - 0.4),
                (pied.x + sens * 5.8, sol + 3.0, devant + 2.0), (pied.x + sens * 9.0, sol - 0.8, devant + 7.0)], [1.2, 1.5, 1.6, 1.5, 0.8], "EcorceMorte",
               objet="Ronciere", cotes=26, pas=0.5, taille=2.6, mousse=0.2)
    for a, l in ((0.35, 13), (2.8, 14), (3.6, 16), (-0.5, 15), (-1.4, 12), (4.2, 12)):
        vers = Vector((math.cos(a), 0, math.sin(a)))
        q = pied + vers * (RONCIERE_TRONC - 1)
        f.tube([q + Vector((0, 4.5, 0)), q + vers * l * 0.4 + Vector((0, 1.8, 0)) + f.au_hasard(1.5), q + vers * l * 0.75 + Vector((0, 0.5, 0)) + f.au_hasard(2),
                q + vers * l - Vector((0, 0.9, 0))], [2.2, 1.4, 0.9, 0.4], "EcorceMorte", objet="Ronciere", cotes=20, pas=0.5, taille=2.6, mousse=0.3)

    # La bouche : une plaie dans le tronc. Le bois a gonflé tout autour, comme
    # une lèvre, et le boyau s'enfonce dans le noir.
    levre = []
    for i in range(15):
        a = -0.12 + (math.pi + 0.24) * i / 14
        dx, k = math.cos(a) * 4.9, math.sin(a) * 9.0
        levre.append((pied.x + dx, sol + k, front(dx, max(k, 0.0)) + 0.1 + 0.25 * kit.bruit(i * 0.7, 0, 3, 2)))
    f.tube(levre, [1.15 + 0.3 * kit.bruit(i * 0.9, 5, 0, 2) for i in range(15)], "EcorceMorte", objet="Ronciere", cotes=20, pas=0.4, taille=2.4, mousse=0.1,
           sillons=0.2, noeuds=0.25, solide=False)

    def boyau(debut, fin):
        def place(u, v):
            t = debut + (fin - debut) * v
            a = math.pi * (u * 1.16 - 0.08)
            r = (1.0 - 0.32 * t) * (1.0 + 0.16 * kit.bruit(u * 6, t * 5, 0, 3) - 0.07 * abs(math.sin(u * 22 + t * 3)))
            dx, k = math.cos(a) * 4.7 * r, max(-0.1, math.sin(a) * 8.8 * r)
            return (pied.x + dx + 1.4 * math.sin(t * 2.2), sol + k - 0.02, front(math.cos(a) * 4.7, max(k, 0.0)) * (1 - min(t * 3, 1)) + front(0, 0) * min(t * 3, 1) - 9.0 * t)
        return place
    with kit.rangement("Ronciere", abri=1.0):
        kit.grille(boyau(0.0, 0.5), 60, 14, "EcorceMorte", vers=(0, -1, 0), couleur=lambda p: (1.0, 0.0, 0.0))
        kit.grille(boyau(0.48, 1.0), 40, 6, "Noir", vers=(0, -1, 0))
        kit.grille(lambda u, v: (pied.x - 5.0 + 10 * u, sol + 0.07, front(0, 0) - 3.5 - 6 * v), 6, 6, "Noir")
    with kit.rangement("Lointain_Lueur"):
        kit.boite((pied.x + 1.0, sol + 4.0, front(0, 0) - 8.6), (10, 10, 0.1), "Lueur", petite=False)
    kit.marqueur("LueurDuDonjon", pied.x + 0.8, sol + 2.6, front(0, 0) - 5.5)
    kit.solide((pied.x - 3.5, sol, devant - 2.2), (pied.x + 3.5, sol + 8, devant - 0.2))


# --- La forêt autour ---------------------------------------------------------------

def la_foret():
    places = []
    n = essais = 0
    while n < 150 and essais < 6000:
        essais += 1
        x, z = random.uniform(-120, 126), random.uniform(-170, 112)
        dx, dz = max(OUEST - x, x - EST, 0.0), max(z - SUD - 4, NORD - z, 0.0)
        d = math.hypot(dx, dz)
        if d < 5.0 or (d > 45 and random.random() < 0.55) or (abs(z + 31) < 9 and dx < 50):
            continue
        rayon = random.uniform(1.2, 3.0)
        if any(math.hypot(x - px, z - pz) < 5.5 + rayon + pr for px, pz, pr in places) or math.hypot(x - RONCIERE.x, z - RONCIERE.z) < 24:
            continue
        places.append((x, z, rayon))
        n += 1
        y = relief(x, z)
        haut = random.uniform(34, 54)
        penche = f.au_hasard(3.5)
        pied = Vector((x, y, z))
        pres = d < 26
        lobes = random.randint(4, 7)

        def evase(p, dehors, a, s, r):
            return r * (1.0 + (0.35 + 0.35 * math.cos(a * lobes)) * math.exp(-max(p.y - y, 0.0) / (rayon * 0.9)))
        cadran = "Lointain_Troncs_%d_%d" % (x > 3, z > -20)
        f.tube([pied - Vector((0, 1.5, 0)), pied + Vector((0, 8, 0)) + penche * 0.1, pied + penche * 0.5 + Vector((0, haut * 0.55, 0)), pied + penche + Vector((0, haut, 0))],
               [rayon * 1.1, rayon, rayon * 0.75, rayon * 0.3], objet=cadran, cotes=26 if pres else 12, pas=0.9 if pres else 3.0, sillons=0.09, noeuds=0.07,
               forme=evase, solide=False, mousse=0.7)
        sommet = pied + penche + Vector((0, haut, 0))
        coeur = sommet - Vector((0, 4, 0))
        cadran = "Lointain_Couronnes_F%d%d" % (x > 3, z > -20)
        large = random.uniform(7.0, 11.0)
        f.couronne(sommet, (large, large * 0.6, large), 58 if pres else 34, 5.0 if pres else 7.0, cadran, coeur)
        for i in range(4 if pres else 2):
            a = random.uniform(0, math.tau)
            t = random.uniform(0.5, 0.85)
            base = pied + penche * t + Vector((0, haut * t, 0))
            fin = base + Vector((math.cos(a), 0.45, math.sin(a))) * random.uniform(5, 9)
            f.tube([base, base.lerp(fin, 0.5) + Vector((0, 0.6, 0)), fin], [rayon * 0.32, rayon * 0.2, 0.08], objet=cadran.replace("Couronnes", "Troncs")[:-3] + "%d_%d" % (x > 3, z > -20),
                   cotes=7, pas=2.0, sillons=0, noeuds=0, solide=False)
            f.couronne(fin, (large * 0.55, large * 0.38, large * 0.55), 26 if pres else 14, 4.4 if pres else 6.5, cadran, coeur)
    print("[vertombre] forêt : %d arbres" % n)
    # De jeunes arbres et des buissons sur les talus, à hauteur des yeux.
    for _ in range(150):
        cote = random.choice("OENOE")
        d = random.uniform(1.2, 13.0)
        x, z = {"O": (OUEST - d, random.uniform(NORD, SUD + 4)), "E": (EST + d, random.uniform(NORD, SUD + 4)), "N": (random.uniform(OUEST, EST), NORD - d)}[cote]
        if abs(z + 31) < 9 or any(math.hypot(x - px, z - pz) < pr * 1.6 for px, pz, pr in places) or math.hypot(x - RONCIERE.x, z - RONCIERE.z) < 17:
            continue
        y = relief(x, z)
        objet = "Lointain_Couronnes_Jeunes%d" % (x > 3)
        if random.random() < 0.45:
            h = random.uniform(4.5, 10.0)
            haut = Vector((x, y + h, z)) + f.au_hasard(1.0)
            f.tube([(x, y - 0.4, z), Vector((x, y, z)).lerp(haut, 0.5) + f.au_hasard(0.3), haut], [0.17, 0.12, 0.04], objet="Lointain_JeunesTroncs", cotes=7, pas=0.9,
                   sillons=0, noeuds=0, solide=False)
            f.couronne(haut - Vector((0, h * 0.18, 0)), (h * 0.3, h * 0.36, h * 0.3), 34, 1.9, objet)
        else:
            r = random.uniform(0.9, 1.9)
            f.couronne((x, y + r * 0.5, z), (r * 1.2, r * 0.8, r * 1.2), 20, 1.4, objet)
    # Les rochers moussus au pied des talus.
    for _ in range(190):
        cote = random.choice("OENSOE")
        d = random.uniform(-0.4, 3.5)
        x, z = {"O": (OUEST - d, random.uniform(NORD, SUD)), "E": (EST + d, random.uniform(NORD, SUD)), "N": (random.uniform(OUEST, EST), NORD - d),
                "S": (random.uniform(OUEST, EST), SUD - 0.5)}[cote]
        if abs(z + 31) < 5.6 or cote == "S" and abs(x) < 9:
            continue
        r = random.uniform(0.4, 1.0) if cote == "S" else random.uniform(0.6, 2.4)
        kit.caillou((x, relief(x, z) + r * 0.15, z), (r * 1.25, r * 0.85, r), "Rocher", bosses=0.22, finesse=3, lisse=True, petite=False)


def les_plantes():
    """Fougères et herbes, là où l'on ne marche pas."""
    n = 0
    for _ in range(9000):
        x, z = random.uniform(OUEST - 7, EST + 7), random.uniform(NORD - 6, SUD)
        if RAVIN_NORD - 0.9 < z < RAVIN_SUD + 0.9:
            continue
        dedans = OUEST < x < EST and z > NORD
        y = (SOL_CLAIRIERE if z < -31 else 0.0) if dedans else relief(x, z)
        if dedans:
            mur, chemin = distance_aux_murs(x, z), distance_au_chemin(x, z)
            if mur < 0.15 or chemin < 0.5:
                continue
            bord = min(x - OUEST, EST - x, z - NORD)
            envie = 0.10 + 0.7 * math.exp(-mur / 1.2) + 0.5 * math.exp(-bord / 3.0) + 0.45 * max(0.0, kit.bruit(x / 7, 12.0, z / 7, 2))
        else:
            envie = 0.5
        if random.random() > envie * 0.55:
            continue
        n += 1
        if random.random() < 0.55:
            f.fougere(x, y, z, random.uniform(0.6, 1.35))
        else:
            f.herbe_seche(x, y, z, random.uniform(0.7, 1.4))
        with f.visage("Delivree"):
            if random.random() < 0.6 and dedans:
                for _ in range(3):
                    p = f.au_hasard(0.9)
                    if distance_aux_murs(x + p.x, z + p.z) > 0.15:
                        o.touffe(x + p.x, y - 0.03, z + p.z, random.uniform(0.7, 1.2), fleurs=random.random() < 0.45)
    print("[vertombre] sous-bois : %d touffes" % n)


# --- Les ronces ----------------------------------------------------------------------

def les_ronces():
    y = SOL_CLAIRIERE
    d = ARCHE_DEMI
    f.mur_de_ronces((ARCHE_X - d, 0, 0.8), (ARCHE_X + d, 0, 0.8), 7.5, serre=2.0)
    f.mur_de_ronces((ARCHE_X - d, 0, -17), (ARCHE_X + d, 0, -17), 7.5, serre=1.6)
    f.mur_de_ronces((ARCHE_X - 4.5, 0.2, -26.5), (ARCHE_X + 4.5, 0.2, -26.5), 5.0, serre=1.4)
    f.mur_de_ronces((ARCHE_X - 4.5, y, -36.5), (ARCHE_X + 4.5, y, -36.5), 4.0, serre=1.4)
    # Le quartier ouest, le long de la rue puis derrière le Grand Chêne.
    f.mur_de_ronces((-9.5, 0, 30), (-8.6, 0, SUD), 6.5)
    f.mur_de_ronces((-10, 0, 0), (-9.5, 0, 30), 5.5)
    f.mur_de_ronces((-9, 0, RAVIN_SUD), (-6, 0, -12), 6.0)
    # Elles ont grimpé sur les maisons, sur l'arbre de l'ouest et sur la Roncière.
    for x, z, haut in ((-20.5, 48, 9), (-36.5, 41, 9), (-38, 20, 7), (-20.4, 21.5, 8), (10, -68.8, 8), (35.5, -74, 8)):
        base = y if z < 0 else 0.0
        for _ in range(7):
            f.ronce(Vector((x, base, z)) + f.au_hasard(8.0), Vector((x, base, z)) + f.au_hasard(8.0), random.uniform(haut, haut + 4), random.uniform(0.18, 0.34))

    def qui_grimpe(pied, loin, pres, haut, angle, rayon):
        points, rayons = [], []
        tour = random.uniform(0.5, 1.1)
        for k in range(8):
            t = k / 7
            ecart = loin + (pres - loin) * min(t * 3.0, 1.0) - max(t - 0.34, 0.0) * pres * 0.2
            a = angle + tour * max(t - 0.15, 0.0) + random.uniform(-0.06, 0.06)
            points.append(Vector((pied.x + math.cos(a) * ecart, pied.y + haut * t * t * 0.6 + haut * t * 0.4 - 0.6 + math.sin(t * math.pi) * 1.5,
                                  pied.z + math.sin(a) * ecart)))
            rayons.append(rayon * (1.0 - 0.8 * t))
        f.tige_de_ronce(points, rayons, epines=0.8, feuilles=0.35)
    for i in range(9):
        qui_grimpe(Vector((ARBRE_OUEST.x, 0, ARBRE_OUEST.z)), 6.6, ARBRE_TRONC + 0.4, random.uniform(9, 17), math.tau * i / 9, 0.34)
    for i in range(18):               # De chaque côté de la bouche du donjon, qui reste libre.
        qui_grimpe(RONCIERE, RONCIERE_TRONC * 1.6, RONCIERE_TRONC * 0.97, random.uniform(12, 38), math.pi / 2 + 0.62 + (math.tau - 1.6) * i / 18,
                   random.uniform(0.4, 0.85))
    for i in range(9):                # Et elles bordent sa bouche.
        a = 0.15 + (math.pi - 0.3) * i / 8
        for k in range(2):
            b = a + random.uniform(-0.5, 0.5)
            qx, qy = math.cos(a) * 6.0, math.sin(a) * 10.0
            rx, ry = math.cos(b) * 4.4, math.sin(b) * 8.0
            z = RONCIERE.z + 13.2 - 0.17 * qy
            f.tige_de_ronce([(RONCIERE.x + qx, y + qy, z - 1.4), (RONCIERE.x + (qx + rx) * 0.53, y + (qy + ry) * 0.53, z + random.uniform(0.6, 1.6)),
                             (RONCIERE.x + rx, y + ry, z + random.uniform(-0.6, 0.6)), (RONCIERE.x + rx * 0.72, y + ry * 0.86, z - 1.6)],
                            [0.4, 0.32, 0.2, 0.06], epines=1.0, feuilles=0.2)
    for a in (0.9, 2.1, 3.0, 5.6):    # Quelques-unes rampent encore dans la rue.
        p = Vector((2, 0, 24)) + Vector((math.cos(a), 0, math.sin(a))) * 9.5
        f.ronce(p, p + f.au_hasard(3.5), random.uniform(0.8, 1.6), 0.14)


if __name__ == "__main__":
    kit.preparer(2026)
    le_grand_chene()
    for i, (milieu, sol) in enumerate(((ARBRE_OUEST, 0.0), (ARBRE_EST, 0.0), (ARBRE_NORD, SOL_CLAIRIERE))):
        arbre_habite(milieu, sol, i + 2)
    le_pont_de_racines()
    les_hauteurs()
    la_rue()
    la_scierie()
    le_vieux_quartier()
    la_clairiere()
    la_ronciere()
    le_ravin()
    la_foret()
    with f.visage("Etouffee"):
        les_ronces()
    le_sol()               # Après les bâtiments : les feuilles s'entassent contre eux.
    les_plantes()
    f.finir(SORTIE)
