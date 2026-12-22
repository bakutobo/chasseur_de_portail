# village_outils.py : la boîte à outils du village d'accueil.
#
# Ce fichier ne fabrique rien tout seul : `ville_accueil.py` et les autres
# fichiers `village_*.py` s'en servent. Il s'appuie sur les outils de Brumefer
# (`brumefer.py` : murs de moellons, planches, fenêtres, cheminées...) et y
# ajoute ce qui est propre au village : les tuiles, les tissus, les plantes.
#
# DEUX FAÇONS DE POSER UNE PIÈCE :
#   - les outils de Brumefer (`kit.boite`, `kit.cylindre`...) parlent en
#     coordonnées GODOT : x à droite, y vers le HAUT, z vers le sud ;
#   - les petits outils d'ici (`b`, `t`, `boule`, `secteur`...) parlent en
#     coordonnées BLENDER : x à droite, y vers le nord, z vers le HAUT. Ce sont
#     ceux des objets du premier village (forge, écurie, fontaine), gardés
#     parce que les scripts du jeu connaissent leurs mesures.
#
# LES COULEURS DES SOMMETS servent aux shaders de Godot :
#   - partout : rouge = à l'abri (la mousse et la pluie n'y viennent pas),
#     vert = la teinte propre à la pièce ;
#   - pour le Sol : rouge = pavé, vert = herbe, bleu = terre humide ;
#   - pour les tissus : rouge = combien ce point flotte au vent ;
#   - pour les plantes : rouge = vent, vert = rythme propre, bleu = nuance.

import contextlib
import math
import os
import random
import sys

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import brumefer as kit

# Pas de neige ici : les outils de Brumefer en posent partout.
kit.neige_sur = lambda *a, **k: None
kit.glacons = lambda *a, **k: None

# Une pièce fine n'a pas besoin d'arêtes cassées : on ne les voit pas, et elles
# coûtent quatre fois plus de triangles.
FINESSE_SANS_BISEAU = 0.075
_boite_du_kit = kit.boite


def _boite(centre, taille, matiere, *suite, biseau=0.0, **options):
    if min(taille) < FINESSE_SANS_BISEAU:
        biseau = 0.0
    _boite_du_kit(centre, taille, matiere, *suite, biseau=biseau, **options)


kit.boite = _boite

# Le dos des pièces posées contre un mur ne se voit jamais : dans un bloc
# `with sans_dos():` (repère de mur, dehors vers +z), il n'est pas fabriqué.
SANS_DOS = False
_piece_du_kit = kit.piece


@contextlib.contextmanager
def sans_dos():
    global SANS_DOS
    avant, SANS_DOS = SANS_DOS, True
    try:
        yield
    finally:
        SANS_DOS = avant


def _piece(points, faces, matiere, *suite, fermee=True, **options):
    if SANS_DOS and fermee:
        points = [Vector(p) for p in points]
        centre = sum(points, Vector()) / len(points)
        faces = [f for f in faces if not _est_un_dos([points[i] for i in f], centre)]
    _piece_du_kit(points, faces, matiere, *suite, fermee=fermee, **options)


def _est_un_dos(coins, centre):
    n = (coins[1] - coins[0]).cross(coins[2] - coins[0])
    if n.dot(sum(coins, Vector()) / len(coins) - centre) < 0.0:
        n = -n
    return n.length > 1e-9 and n.normalized().z < -0.35


kit.piece = _piece

# Les matières. La couleur n'est qu'un aperçu pour Blender : Godot les remplace
# d'après leur nom (voir `matieres_ville.gd`).
kit.MATIERES = {
    "PierreMur": (0.215, 0.2, 0.175), "PierreTaille": (0.29, 0.268, 0.23), "PierreMaison": (0.235, 0.212, 0.178), "PierreLevee": (0.2, 0.19, 0.165),
    "Marche": (0.25, 0.235, 0.205), "Dalle": (0.255, 0.248, 0.228), "Gravure": (0.08, 0.075, 0.068),
    "Enduit": (0.5, 0.43, 0.32), "EnduitOcre": (0.42, 0.29, 0.15), "EnduitRose": (0.42, 0.27, 0.2),
    "EnduitGris": (0.38, 0.35, 0.3),
    "Bois": (0.13, 0.09, 0.06), "BoisSombre": (0.06, 0.042, 0.03), "BoisClair": (0.2, 0.13, 0.07),
    "BoisGris": (0.13, 0.115, 0.1), "Bardeau": (0.13, 0.1, 0.075),
    "Tuile": (0.27, 0.1, 0.05), "Ardoise": (0.07, 0.078, 0.095),
    "VoletBleu": (0.07, 0.12, 0.16), "VoletRouge": (0.16, 0.035, 0.025), "VoletVert": (0.055, 0.09, 0.05),
    "TissuRouge": (0.195, 0.014, 0.014), "TissuOcre": (0.38, 0.24, 0.07), "TissuBleu": (0.1, 0.155, 0.22),
    "TissuCreme": (0.55, 0.5, 0.4), "Toile": (0.3, 0.25, 0.17), "Corde": (0.21, 0.16, 0.095),
    "Fer": (0.08, 0.08, 0.085), "Rouille": (0.13, 0.07, 0.045), "Laiton": (0.36, 0.25, 0.085),
    "Acier": (0.23, 0.24, 0.26), "AcierLame": (0.62, 0.63, 0.64), "Bronze": (0.2, 0.13, 0.06),
    "Cuir": (0.09, 0.055, 0.032), "CuirSombre": (0.03, 0.022, 0.018), "TerreCuite": (0.3, 0.11, 0.05),
    "Paille": (0.36, 0.26, 0.105), "Charbon": (0.018, 0.016, 0.015), "Feu": (1.0, 0.42, 0.08),
    "Terreau": (0.06, 0.045, 0.03),
    "Pomme": (0.3, 0.06, 0.035), "Legume": (0.15, 0.22, 0.06), "Courge": (0.45, 0.2, 0.04), "Pain": (0.4, 0.22, 0.09),
    "FenetreA": (0.5, 0.35, 0.2), "FenetreB": (0.05, 0.06, 0.07), "Noir": (0.004, 0.004, 0.005),
    "VerreA": (1.0, 0.6, 0.25), "VerreB": (0.6, 0.4, 0.2),
    "Pave": (0.17, 0.15, 0.125), "Sol": (0.19, 0.14, 0.085), "Eau": (0.03, 0.055, 0.06),
    "Cascade": (0.6, 0.7, 0.75), "Feuillage": (0.06, 0.12, 0.03), "Herbes": (0.08, 0.15, 0.04),
    "Paysage": (0.12, 0.17, 0.08), "ChateauLointain": (0.2, 0.2, 0.22),
}

VERS_GODOT = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))   # (x, y, z) Blender -> Godot


def g(p):
    """Un point de Blender, en coordonnées de Godot."""
    return Vector((p[0], p[2], -p[1]))


# --- Les petits outils en coordonnées de Blender -------------------------------

def placer(x=0.0, y=0.0, angle=0.0, z=0.0):
    """Les pièces suivantes sont posées dans le repère d'un bâtiment : son
    milieu en (x, y), tourné de `angle` degrés. Son devant regarde vers -Y."""
    kit.REPERE = Matrix.Translation((x, z, -y)) @ Matrix.Rotation(math.radians(angle), 4, 'Y')


def ici(x, y):
    """Un point du repère en cours, dans le plan de la ville (Blender)."""
    p = kit.REPERE @ g((x, y, 0))
    return p.x, -p.z


def b(centre, taille, matiere, tourne=(0, 0, 0), biseau=0.02, effile=(1.0, 1.0), **options):
    """Une boîte aux arêtes cassées ; `effile` : le haut plus étroit que le bas."""
    m = Matrix.Translation(centre) @ Euler([math.radians(a) for a in tourne]).to_matrix().to_4x4()
    h = [c / 2 for c in taille]
    bi = 0.0 if min(taille) < FINESSE_SANS_BISEAU else min(biseau, min(h) * 0.6)
    fil = [0, 0, 0]
    fil[max(range(3), key=lambda k: taille[k])] = 1
    fil = g(m.to_3x3() @ Vector(fil))

    def point(p):
        kx, ky = effile if p[2] > 0 else (1.0, 1.0)
        return g(m @ Vector((p[0] * kx, p[1] * ky, p[2])))
    if bi <= 0.004:
        coins = [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1), (-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)]
        kit.piece([point([s[k] * h[k] for k in range(3)]) for s in coins], kit.CUBE, matiere, fil, **options)
        return
    points, index = [], {}
    for s in ((x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)):
        for axe in range(3):
            index[s, axe] = len(points)
            points.append(point([s[k] * (h[k] if k == axe else h[k] - bi) for k in range(3)]))
    kit.piece(points, _faces_du_biseau(index), matiere, fil, **options)


def _faces_du_biseau(index):
    faces = []
    for axe in range(3):
        u, v = (axe + 1) % 3, (axe + 2) % 3
        for cote in (-1, 1):
            tour = []
            for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                s = [0, 0, 0]
                s[axe], s[u], s[v] = cote, su, sv
                tour.append(index[tuple(s), axe])
            faces.append(tour)
        for su in (-1, 1):
            for sv in (-1, 1):
                s0, s1 = [0, 0, 0], [0, 0, 0]
                s0[axe], s1[axe] = -1, 1
                s0[u] = s1[u] = su
                s0[v] = s1[v] = sv
                faces.append([index[tuple(s0), u], index[tuple(s1), u], index[tuple(s1), v], index[tuple(s0), v]])
    for s in {cle[0] for cle in index}:
        faces.append([index[s, 0], index[s, 1], index[s, 2]])
    return faces


def t(depart, arrivee, r1, r2, matiere, cotes=10, lisse=True, **options):
    kit.cylindre(g(depart), g(arrivee), max(r1, 0.0005), max(r2, 0.0005), matiere, cotes=cotes, lisse=lisse, **options)


def boule(centre, rayons, matiere, finesse=2, bosses=0.0, lisse=True, **options):
    n_lat, n_lon = 3 + finesse * 2, 5 + finesse * 3
    points = [Vector((0, 0, 1))]
    for i in range(1, n_lat):
        a = math.pi * i / n_lat
        for j in range(n_lon):
            o = math.tau * (j + 0.5 * (i % 2)) / n_lon
            points.append(Vector((math.sin(a) * math.cos(o), math.sin(a) * math.sin(o), math.cos(a))))
    points.append(Vector((0, 0, -1)))
    finis = []
    for p in points:
        k = 1.0 + random.uniform(-bosses, bosses)
        finis.append(g([centre[i] + p[i] * rayons[i] * k for i in range(3)]))
    faces = [(0, 1 + (j + 1) % n_lon, 1 + j) for j in range(n_lon)]
    for i in range(n_lat - 2):
        for j in range(n_lon):
            p, q = 1 + i * n_lon + j, 1 + i * n_lon + (j + 1) % n_lon
            faces.append((p, q, q + n_lon, p + n_lon))
    dernier = len(points) - 1
    faces += [(dernier, dernier - n_lon + j, dernier - n_lon + (j + 1) % n_lon) for j in range(n_lon)]
    kit.piece(finis, faces, matiere, lisse=lisse, **options)


def foin(centre, rayons, brins=200, plat=False):
    """Un tas de foin : une masse bosselée, et des brins qui en dépassent en
    tous sens. `plat` : une litière, les brins sont couchés sur le sol."""
    boule(centre, rayons, "Paille", finesse=3, bosses=0.13, lisse=False)
    for _ in range(brins):
        o, h = random.uniform(0, math.tau), random.uniform(-0.15, 1.0)
        r = math.sqrt(max(0.0, 1.0 - h * h)) * (random.uniform(0.3, 1.15) if plat else 1.0)
        dehors = Vector((r * math.cos(o), r * math.sin(o), max(h, -0.15) if not plat else random.uniform(0.4, 0.95)))
        p = Vector([centre[i] + dehors[i] * rayons[i] for i in range(3)])
        long = Vector([random.gauss(0, 1) for _ in range(3)]).normalized() + dehors * (0.1 if plat else 0.45)
        if plat:
            long.z *= 0.2
        long = long.normalized() * random.uniform(0.1, 0.24)
        large = long.cross(Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1)))).normalized() * 0.007
        coins = [g(p - long * 0.5 - large), g(p - long * 0.5 + large), g(p + long * 0.5 + large * 0.4), g(p + long * 0.5 - large * 0.4)]
        kit.piece(coins, [(0, 1, 2, 3), (3, 2, 1, 0)], "Paille", fermee=False, teinte=random.random())


def secteur(r1, r2, a1, a2, z0, z1, matiere, segments=4, cx=0.0, cy=0.0, **options):
    """Un morceau d'anneau (dalle courbe, margelle) entre deux rayons, deux
    angles (radians) et deux hauteurs."""
    for i in range(segments):
        p1, p2 = a1 + (a2 - a1) * i / segments, a1 + (a2 - a1) * (i + 1) / segments
        bas = [(cx + r * math.cos(a), cy + r * math.sin(a)) for r, a in ((r1, p1), (r2, p1), (r2, p2), (r1, p2))]
        faces = [(4, 5, 6, 7), (1, 2, 6, 5), (3, 0, 4, 7)]
        if i == 0:
            faces.append((0, 1, 5, 4))
        if i == segments - 1:
            faces.append((2, 3, 7, 6))
        kit.piece([g((x, y, z)) for z in (z0, z1) for x, y in bas], faces, matiere, teinte=options.get("teinte", 0.5),
                  **{k: v for k, v in options.items() if k != "teinte"})


def tour_de_potier(profil, matiere, cotes=24, cx=0.0, cy=0.0, lisse=True, **options):
    """Une forme ronde tournée : `profil` est une liste de (rayon, hauteur)."""
    points = []
    for r, z in profil:
        for i in range(cotes):
            a = math.tau * i / cotes
            points.append(g((cx + r * math.cos(a), cy + r * math.sin(a), z)))
    faces = []
    for k in range(len(profil) - 1):
        for i in range(cotes):
            j = (i + 1) % cotes
            faces.append((k * cotes + i, k * cotes + j, (k + 1) * cotes + j, (k + 1) * cotes + i))
    # Le profil tourne dans le sens qui met les faces dehors : pas besoin de deviner.
    kit.piece(points, faces, matiere, (0, 1, 0), lisse=lisse, fermee=False, **options)
    for k, sens in ((0, -1), (len(profil) - 1, 1)):
        r, z = profil[k]
        if r > 0.01:
            rond = tuple(range(cotes)) if sens > 0 else tuple(reversed(range(cotes)))
            kit.piece([g((cx + r * math.cos(math.tau * i / cotes), cy + r * math.sin(math.tau * i / cotes), z))
                       for i in range(cotes)], [rond], matiere, fermee=False, **options)


def piece_de_bois(depart, arrivee, epaisseur, matiere="BoisSombre", plan="x"):
    d, a = Vector(depart), Vector(arrivee)
    haut = (0, 0, 1) if plan == "x" else (1, 0, 0)
    kit.poutre(g(d), g(a), epaisseur if plan == "y" else epaisseur, 0.07, matiere, biseau=0.01, haut=haut)


def solide(centre, taille, tourne_z=0.0):
    """Une boîte invisible qui arrête le héros."""
    c = g(centre)
    h = (taille[0] / 2, taille[2] / 2, taille[1] / 2)
    with kit.cadre(c.x, c.y, c.z, ry=tourne_z):
        kit.solide([-v for v in h], h)


def marqueur(nom, x, y, z=0.0, angle=0.0, echelle=1.0):
    p = g((x, y, z))
    m = kit.REPERE @ Matrix.Translation(p) @ Matrix.Rotation(math.radians(angle), 4, 'Y') @ Matrix.Scale(echelle, 4)
    kit.REPERES.append((nom, m))


def toile(coins, matiere, poids, colonnes=6, lignes=10):
    """Un tissu souple entre quatre coins (haut-gauche, haut-droite,
    bas-droite, bas-gauche). `poids(u, v, p)` : combien ce point flotte au vent
    (0 tenu, 1 libre) ; v = 0 en haut."""
    hg, hd, bd, bg = (Vector(c) for c in coins)
    points, couleurs, faces = [], [], []
    for j in range(lignes + 1):
        for i in range(colonnes + 1):
            u, v = i / colonnes, j / lignes
            p = hg.lerp(hd, u).lerp(bg.lerp(bd, u), v)
            points.append(g(p))
            couleurs.append((max(0.0, min(1.0, poids(u, v, p))), 0.0, 0.0))
    for j in range(lignes):
        for i in range(colonnes):
            a = j * (colonnes + 1) + i
            faces.append((a, a + colonnes + 1, a + colonnes + 2, a + 1))
    with kit.rangement("Tissus"):
        kit.piece(points, faces, matiere, lisse=True, fermee=False, couleurs=couleurs)


def nappe(point, matiere, epaisseur, nu=12, nv=8, lisse=True):
    """Une surface courbe et épaisse (cuir) : `point(u, v)`, u et v de -1 à 1."""
    grille = [Vector(point(-1 + 2 * i / nu, -1 + 2 * j / nv)) for j in range(nv + 1) for i in range(nu + 1)]
    faces = []
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            faces.append((a, a + 1, a + nu + 2, a + nu + 1))
    normales = [Vector() for _ in grille]
    for f in faces:
        n = (grille[f[1]] - grille[f[0]]).cross(grille[f[3]] - grille[f[0]])
        for i in f:
            normales[i] += n
    dessous = [p - n.normalized() * epaisseur if n.length > 0 else p for p, n in zip(grille, normales)]
    kit.piece([g(p) for p in grille], faces, matiere, lisse=lisse, fermee=False)
    kit.piece([g(p) for p in dessous], [tuple(reversed(f)) for f in faces], matiere, lisse=lisse, fermee=False)


# Les petits objets qu'on peut pousser ou casser (pots, tonneaux, caisses,
# sacs) : écrits à part dans `objets_ville.glb`. (sorte, x, z, pièces).
OBJETS_MOBILES = []


@contextlib.contextmanager
def mobile(sorte, x, y):
    """Ce qui est fabriqué dans ce bloc devient un objet à part : le jeu lui
    donne un vrai corps, qu'on pousse ou qu'on casse. (x, y) : Blender."""
    global CARTES
    avant, cartes = kit.MORCEAUX, CARTES
    kit.MORCEAUX, CARTES = {}, {}
    try:
        yield
    finally:
        kit.MORCEAUX.pop("Collisions-colonly", None)
        pieces = [p for liste in kit.MORCEAUX.values() for p in liste]
        for liste in CARTES.values():              # Les fleurs du pot partent avec le pot.
            for points, uv, _, couleurs, matiere in liste:
                pieces.append((points, [(0, 1, 2, 3)], [uv], couleurs, matiere, True))
        kit.MORCEAUX, CARTES = avant, cartes
        OBJETS_MOBILES.append((sorte, x, -y, pieces))


# --- Les plantes : des cartes à trous ------------------------------------------
# Une « carte » est un carré plat qui porte une image de feuilles. Sa lumière
# suit une normale choisie (celle du mur, celle du sol), pas la sienne : un
# lierre de deux cents cartes est éclairé comme une seule masse.

CARTES = {}        # nom de l'objet -> liste de (quatre points, quatre uv, normale, couleur, matière)


def carte(centre, cote, haut, normale, quart, matiere, vent=0.2, nuance=0.5, objet=None, pied_fixe=False):
    """`cote`, `haut` : les demi-vecteurs de la carte (Godot). `quart` : quel
    quart de l'image (0 à 3)."""
    c, u, v = Vector(centre), Vector(cote), Vector(haut)
    x0, y0 = 0.5 * (quart % 2), 0.5 * (quart // 2)
    # Blender compte les images à partir du bas : le glTF les retourne.
    uv = [(x0 + 0.004, y0 + 0.004), (x0 + 0.496, y0 + 0.004), (x0 + 0.496, y0 + 0.496), (x0 + 0.004, y0 + 0.496)]
    points = [kit.REPERE @ p for p in (c - u - v, c + u - v, c + u + v, c - u + v)]
    n = (kit.REPERE.to_3x3() @ Vector(normale)).normalized()
    rythme = random.random()
    vents = (0.0, 0.0, vent, vent) if pied_fixe else (vent * 0.6, vent, vent, vent * 0.6)
    couleurs = [(w, rythme, nuance) for w in vents]
    milieu = kit.REPERE @ c
    if objet is None:
        objet = "%s_%d_%d" % (matiere, math.floor((milieu.x + 48) / 24), math.floor((milieu.z + 72) / 24))
    CARTES.setdefault(objet, []).append((points, uv, n, couleurs, matiere))


def lierre(x0, x1, y0, y1, z=0.06, densite=26, creux=0.35, trous=()):
    """Un lierre qui grimpe sur un mur (repère de mur : x le long, y en haut,
    dehors vers +z). Plus fourni en bas ; `trous` : les fenêtres à éviter
    (x, y, largeur, hauteur)."""
    graine = random.uniform(0, 100)
    aire = (x1 - x0) * (y1 - y0)
    for _ in range(int(aire * densite)):
        x, y = random.uniform(x0, x1), random.uniform(y0, y1)
        haut = (y - y0) / (y1 - y0)
        bord = 0.75 + 0.5 * kit.bruit(x * 0.7 + graine, y * 0.5, graine, 3)
        if haut > bord or random.random() < creux * haut:
            continue
        if any(abs(x - o[0]) < o[2] / 2 + 0.16 and o[1] - 0.2 < y < o[1] + o[3] + 0.16 for o in trous):
            continue
        r = random.uniform(0.17, 0.31) * (1.15 - 0.4 * haut)
        a, penche = random.uniform(-0.7, 0.7), random.uniform(0.15, 0.6)
        cote = Vector((math.cos(a), math.sin(a), random.uniform(-0.25, 0.25))) * r
        vers = Vector((math.sin(a), -math.cos(a) * math.cos(penche), math.sin(penche))) * r
        carte((x, y, z + random.uniform(0.0, 0.13)), cote, vers, (random.uniform(-0.25, 0.25), 0.35, 1.0),
              random.randrange(4), "Feuillage", vent=0.14, nuance=random.uniform(0.15, 0.75))


def touffe(x, y, z, taille=1.0, fleurs=False):
    """Une touffe d'herbe (ou de fleurs des champs) : trois cartes croisées."""
    depart = random.uniform(0, math.pi)
    quart = random.randrange(2) + (2 if fleurs else 0)
    for i in range(3):
        a = depart + math.pi * i / 3
        r, h = 0.3 * taille * random.uniform(0.8, 1.2), 0.21 * taille * random.uniform(0.8, 1.25)
        cote = Vector((math.cos(a), 0, math.sin(a))) * r
        haut = Vector((random.uniform(-0.06, 0.06), h, random.uniform(-0.06, 0.06)))
        carte((x, y + h * 0.92, z), cote, haut, (0, 1, 0), quart, "Herbes", vent=0.7, nuance=random.uniform(0.2, 0.9),
              pied_fixe=True)


def massif(x, y, z, l, p, h=0.4, fleurs=0.5, densite=14):
    """Des plantes serrées sur un rectangle (bac, jardinière, plate-bande)."""
    for _ in range(max(3, int(l * p * densite))):
        px, pz = x + random.uniform(-l / 2, l / 2), z + random.uniform(-p / 2, p / 2)
        for i in range(2):
            a = random.uniform(0, math.pi)
            r = random.uniform(0.7, 1.1) * h
            quart = 2 + random.randrange(2) if random.random() < fleurs else random.randrange(2)
            carte((px, y + r * 0.62, pz), Vector((math.cos(a), 0, math.sin(a))) * r * 0.75, Vector((0, r * 0.66, 0)),
                  (0, 1, 0.3), quart, "Herbes", vent=0.35, nuance=random.uniform(0.35, 1.0), pied_fixe=True)


def assembler_les_cartes():
    """Un objet par carreau de plantes, avec ses normales choisies."""
    total = 0
    for nom, liste in sorted(CARTES.items()):
        points, faces, uvs, normales, couleurs = [], [], [], [], []
        for quatre, uv, n, cols, matiere in liste:
            d = len(points)
            points += [kit._vers_blender(p) for p in quatre]
            faces.append((d, d + 1, d + 2, d + 3))
            uvs += uv
            normales += [kit._vers_blender(n)] * 4
            couleurs += [(*c, 1.0) for c in cols]
        maillage = bpy.data.meshes.new(nom)
        maillage.from_pydata(points, [], faces)
        maillage.materials.append(kit.MAT[liste[0][4]])
        maillage.uv_layers.new(name="UV").data.foreach_set("uv", [c for uv in uvs for c in uv])
        attribut = maillage.color_attributes.new("Masques", 'FLOAT_COLOR', 'POINT')
        attribut.data.foreach_set("color", [c for col in couleurs for c in col])
        maillage.color_attributes.active_color = attribut
        maillage.polygons.foreach_set("use_smooth", [True] * len(faces))
        maillage.normals_split_custom_set(normales)
        maillage.update()
        objet = bpy.data.objects.new(nom, maillage)
        bpy.context.scene.collection.objects.link(objet)
        total += len(faces) * 2
    return total


# --- Les toits ------------------------------------------------------------------

def rangs(point, x0, x1, longueur, matiere, largeur, pureau, epaisseur=0.03, fil=None):
    """Couvre un pan de toit, tuile par tuile. `point(x, s, leve)` : x le long
    du faîte, s en descendant, `leve` au-dessus du pan. Les tuiles plates ont le
    bout arrondi (« en écaille »), chaque rang couvre le précédent."""
    rang, s = 0, longueur + 0.04
    graine = random.uniform(0, 100)
    tuile = matiere == "Tuile"
    while s > pureau * 0.3:
        x = x0 - (largeur / 2 if rang % 2 else 0.0)
        while x < x1 - 0.03:
            l = largeur * random.uniform(0.94, 1.06) if tuile else largeur * random.uniform(0.75, 1.25)
            a, z = max(x, x0), min(x + l - 0.008, x1)
            x += l
            if z - a < 0.06:
                continue
            bas = s + random.uniform(-0.018, 0.022)
            haut = max(s - pureau * 1.45, 0.0)
            lb = epaisseur * 2.1 + random.uniform(0, 0.014)
            if random.random() < 0.012:         # Une tuile qui a glissé.
                bas += 0.06
                lb += 0.02
            lh = 0.012
            m = (a + z) / 2
            if tuile:
                coupe = pureau * 0.2
                p = [point(a, haut, lh), point(z, haut, lh), point(z, bas - coupe, lb), point(m, bas, lb),
                     point(a, bas - coupe, lb), point(z, bas - coupe, lb - epaisseur), point(m, bas, lb - epaisseur),
                     point(a, bas - coupe, lb - epaisseur)]
                faces = [(0, 1, 2, 3, 4), (2, 3, 6, 5), (3, 4, 7, 6)]
            else:
                p = [point(a, haut, lh), point(z, haut, lh), point(z, bas, lb), point(a, bas, lb),
                     point(z, bas, lb - epaisseur), point(a, bas, lb - epaisseur)]
                faces = [(0, 1, 2, 3), (2, 3, 5, 4)]
            # Les vieux toits ne sont pas d'une seule couleur : des plages plus
            # sombres, et des tuiles neuves çà et là.
            teinte = 0.5 + 0.32 * kit.bruit(m * 0.6 + graine, s * 0.7, graine, 2) + random.uniform(-0.2, 0.2)
            p.append(point(m, (haut + bas) / 2, -1.0))
            kit.piece(p, faces, matiere, fil or (point(m, 0, 0) - point(m, 1, 0)), petite=False,
                      teinte=max(0.0, min(1.0, teinte)))
        s -= pureau
        rang += 1


def toit(L, P, y, pente=48.0, bout=0.4, debord=0.5, fleche=0.12, matiere="Tuile", coyau=0.16):
    """Un toit à deux pentes (repère : le milieu du bâtiment, le faîte suit x,
    les gouttières sont à z = ±P/2 et à la hauteur y). `fleche` : le vieux
    faîte s'affaisse. `coyau` : le bas du toit se relève un peu, comme sur
    les vraies vieilles maisons. Renvoie la hauteur du faîte au-dessus de y."""
    a = math.radians(pente)
    H = P / 2 * math.tan(a)
    L2 = L / 2 + bout
    longueur = (P / 2 + debord) / math.cos(a)
    graine = random.uniform(0, 100)

    def pan(sens):
        def point(x, s, leve):
            creux = -fleche * (1 - (x / L2) ** 2) * (1 - 0.6 * s / longueur)
            creux += 0.035 * kit.bruit(x * 0.5 + graine, s * 0.4, sens, 2)
            k = max(0.0, (s - longueur * 0.62) / (longueur * 0.38))
            leve = leve + coyau * k * k * 1.6
            return Vector((x, y + H - s * math.sin(a) + leve * math.cos(a) + creux,
                           sens * (s * math.cos(a) + leve * math.sin(a))))
        return point

    largeur, pureau = (0.27, 0.3) if matiere == "Tuile" else ((0.34, 0.3) if matiere == "Ardoise" else (0.2, 0.36))
    for sens in (-1, 1):
        point = pan(sens)
        dessous = [point(x, s, l) for l in (-0.14, 0.0) for x, s in
                   ((-L2, 0.0), (L2, 0.0), (L2, longueur * 0.62), (-L2, longueur * 0.62))]
        kit.hexa(dessous, "BoisSombre", (1, 0, 0), petite=False, abri=1.0)
        dessous = [point(x, s, l) for l in (-0.14, 0.0) for x, s in
                   ((-L2, longueur * 0.62), (L2, longueur * 0.62), (L2, longueur), (-L2, longueur))]
        kit.hexa(dessous, "BoisSombre", (1, 0, 0), petite=False, abri=1.0)
        n = max(2, int(L / 0.62))
        for i in range(n + 1):
            x = -L / 2 + L * i / n
            kit.poutre(point(x, longueur - debord - 0.35, -0.2), point(x, longueur - 0.05, -0.2), 0.1, 0.13, petite=False,
                       biseau=0.0, abri=1.0)
        rangs(point, -L2, L2, longueur, matiere, largeur, pureau)
        for bx in (-1, 1):                  # Les planches de rive, taillées au bout.
            for s0, s1 in ((0.0, longueur * 0.62), (longueur * 0.62, longueur + 0.02)):
                coins = [point(bx * (L2 + 0.01 + e), s, l) for l in (-0.25, 0.05) for e, s in
                         ((-0.045, s0), (0.045, s0), (0.045, s1), (-0.045, s1))]
                kit.hexa(coins, "BoisSombre", point(0, 1, 0) - point(0, 0, 0), petite=False)
    # Le faîtage : des tuiles rondes à cheval, scellées.
    n = max(3, int(2 * L2 / 0.42))
    haut = pan(1)
    for i in range(n):
        g0, d0 = -L2 + 2 * L2 * i / n, -L2 + 2 * L2 * (i + 1) / n
        kit.cylindre(haut(g0, 0, 0) + Vector((0, 0.0, 0)), haut(d0 + 0.03, 0, 0) + Vector((0, 0.015, 0)), 0.15, 0.135,
                     "TerreCuite" if matiere == "Tuile" else matiere, cotes=10, petite=False)
    return H


def toit_conique(x, y, z, rayon, hauteur, matiere="Ardoise", evase=0.5, cotes=22, pointe=1.1):
    """Le toit pointu d'une tour, ardoise par ardoise, évasé à la base."""
    def profil(k):              # k : 0 en bas, 1 au sommet -> (rayon, hauteur)
        r = rayon * (1 - k) + evase * max(0.0, 1 - k / 0.22) ** 2
        return r, hauteur * k
    n = max(8, int(math.hypot(rayon, hauteur) / 0.32))
    graine = random.uniform(0, 100)
    anneau = []
    for i in range(n + 1):
        anneau.append(profil(i / n))
    # Le dessous plein, puis les rangs.
    kit.cylindre((x, y, z), (x, y + 0.04, z), rayon + evase, rayon + evase, "BoisSombre", cotes=cotes, petite=False, abri=1.0)
    for i in range(n):
        r0, h0 = anneau[i]
        r2, h2 = profil(min(1.0, (i + 1.45) / n))
        tour = max(5, int(math.tau * max(r0, 0.12) / 0.34))
        for k in range(tour):
            a0 = math.tau * (k + 0.5 * (i % 2)) / tour + 0.006
            a1 = a0 + math.tau / tour - 0.012
            leve = 0.05 + random.uniform(0, 0.015)
            dessus = random.uniform(-0.015, 0.02)

            def p(r, h, a):
                return Vector((x + r * math.cos(a), y + h, z + r * math.sin(a)))
            pts = [p(r2 + 0.01, h2, a0), p(r2 + 0.01, h2, a1), p(r0 + leve, h0 - dessus, a1), p(r0 + leve, h0 - dessus, a0),
                   p(r0 + leve - 0.03, h0 - dessus - 0.02, a1), p(r0 + leve - 0.03, h0 - dessus - 0.02, a0),
                   Vector((x, y + h0 - 0.5, z))]
            teinte = 0.5 + 0.3 * kit.bruit(a0 * 2 + graine, h0 * 0.7, graine, 2) + random.uniform(-0.22, 0.22)
            kit.piece(pts, [(0, 1, 2, 3), (2, 3, 5, 4)], matiere, pts[0] - pts[3], petite=False,
                      teinte=max(0.0, min(1.0, teinte)))
    haut = y + hauteur
    kit.cylindre((x, haut - 0.35, z), (x, haut + 0.12, z), 0.17, 0.06, "Fer", cotes=8, petite=False)
    kit.cylindre((x, haut, z), (x, haut + pointe, z), 0.03, 0.02, "Fer", cotes=6, petite=False)
    return haut + pointe


def corde(a, c, ventre=0.3, rayon=0.012, matiere="Corde", n=10):
    """Une corde tendue qui fait le ventre. Renvoie ses points."""
    a, c = Vector(a), Vector(c)
    points = []
    for i in range(n + 1):
        u = i / n
        points.append(a.lerp(c, u) - Vector((0, ventre * 4 * u * (1 - u), 0)))
    for p, q in zip(points, points[1:]):
        kit.cylindre(p, q, rayon, rayon, matiere, cotes=4, bouts=False, petite=False)
    return points
