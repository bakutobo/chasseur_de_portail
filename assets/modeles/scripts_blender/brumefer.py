# brumefer.py : Brumefer, la ville des mineurs, au fond d'une gorge enneigée.
#
# Ambiance : fin de journée froide en montagne. Pierre sombre, ardoise, bois
# vieilli, fer, neige sale. Seules les flammes et les fenêtres sont chaudes.
#
# Pour refaire le fichier (depuis le dossier du jeu) :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --factory-startup --python assets/modeles/scripts_blender/brumefer.py
#
# Il en sort assets/modeles/decor/brumefer/brumefer.glb, qui contient :
#   - Batiments_i_j       les grosses pièces, par carreau de 24 m (Godot ne
#                         dessine que les carreaux que la caméra voit) ;
#   - Details_i_j         les petites pièces (sans ombre, cachées de loin) ;
#   - Sol, Sol_Escaliers  les sols et les marches (la caméra les ignore) ;
#   - Falaise_*           les parois de la gorge ;
#   - Lointain_*          les montagnes et les sapins ;
#   - Collisions-colonly  les murs, sols et rampes solides (invisibles). Ce
#                         sont les volumes de la maquette grise ;
#   - des repères vides : Cheminee_A_*, Cheminee_B_*, LanterneA_*, LanterneB_*,
#     LueurA_*, LueurB_*, ForgeFeu, ForgeCheminee_*, Enclume, Brasero_*.
#     « A » : allumé dans les deux états de la ville ; « B » : seulement quand
#     la forge est rallumée (voir `Brumefer.etat` dans brumefer.gd).
#
# ATTENTION, LES COORDONNÉES : tout ce script parle en coordonnées GODOT, comme
# la maquette : x vers la droite, y vers le HAUT, et on monte vers la mine
# vers -z. La conversion vers Blender se fait à la toute fin (`_vers_blender`).
#
# LES COULEURS DES SOMMETS servent aux shaders de Godot :
#   - partout : rouge = à l'abri (0 : la neige s'y pose, 1 : jamais),
#     vert = la teinte propre à la pièce (deux planches ne se ressemblent pas) ;
#   - pour le Sol : rouge = dallage, vert = neige, bleu = suie de la forge.

import math
import os
import random
from contextlib import contextmanager

import bpy
from mathutils import Euler, Matrix, Vector, noise

ICI = os.path.dirname(os.path.abspath(__file__))
DOSSIER_SORTIE = os.path.join(os.path.dirname(ICI), "decor", "brumefer")

# --- Le plan : les mesures de la maquette ------------------------------------
HAUT_FORGE = 5.0
HAUT_MINE = 10.0
DEMI_ESCALIER = 5.0
BORD = 24.0
FOND = -4.0
CARREAU = 24.0
PETITE_PIECE = 0.95

# Les matières : une couleur d'aperçu seulement. Godot les remplace par leur
# nom (voir `brumefer_matieres.gd`).
MATIERES = {
    "PierreMur": (0.16, 0.17, 0.19), "PierreTaille": (0.2, 0.21, 0.23), "PierreMaison": (0.15, 0.15, 0.16),
    "Roche": (0.09, 0.095, 0.105), "Marche": (0.2, 0.2, 0.21), "Ardoise": (0.08, 0.09, 0.11),
    "Bois": (0.13, 0.11, 0.095), "BoisSombre": (0.06, 0.05, 0.042), "Fer": (0.05, 0.05, 0.055),
    "Rouille": (0.13, 0.07, 0.045), "Neige": (0.6, 0.64, 0.7), "Glace": (0.5, 0.6, 0.7),
    "Sol": (0.3, 0.3, 0.32), "Minerai": (0.1, 0.1, 0.12), "Charbon": (0.015, 0.015, 0.017),
    "Tissu": (0.12, 0.14, 0.13), "Corde": (0.2, 0.16, 0.11), "Sapin": (0.02, 0.035, 0.03),
    "FenetreA": (0.9, 0.5, 0.2), "FenetreB": (0.5, 0.3, 0.15), "Noir": (0.004, 0.004, 0.005),
    "VerreA": (1.0, 0.6, 0.25), "VerreB": (0.6, 0.4, 0.2), "Braise": (1.0, 0.35, 0.08),
    "Montagne": (0.3, 0.33, 0.4), "Cristal": (0.4, 0.2, 0.9), "Fiole": (0.35, 0.05, 0.05),
}
# Ces matières ont un fil (bois, ardoise) : elles se posent avec des UV.

MORCEAUX = {}      # nom de l'objet -> liste de pièces
COLLISIONS = []    # pièces invisibles
REPERES = []       # (nom, matrice Godot)
COMPTEURS = {}
EMPRISES = []      # rectangles au sol des bâtiments : (x0, z0, x1, z1)
REPERE = Matrix.Identity(4)
GENRE = None       # force le nom de l'objet où vont les pièces
ABRI = 0.0         # 1 : sous un toit, la neige ne s'y pose pas


@contextmanager
def cadre(x=0.0, y=0.0, z=0.0, ry=0.0, rx=0.0, rz=0.0):
    """Construire dans un repère à soi : origine (x, y, z), tourné de ry degrés."""
    global REPERE
    ancien = REPERE
    REPERE = ancien @ Matrix.Translation((x, y, z)) @ Euler(
        (math.radians(rx), math.radians(ry), math.radians(rz)), 'YXZ').to_matrix().to_4x4()
    try:
        yield
    finally:
        REPERE = ancien


@contextmanager
def rangement(genre=None, abri=None):
    """Forcer l'objet de destination ou l'abri pour toutes les pièces du bloc."""
    global GENRE, ABRI
    avant = GENRE, ABRI
    if genre is not None:
        GENRE = genre
    if abri is not None:
        ABRI = abri
    try:
        yield
    finally:
        GENRE, ABRI = avant


def lisse01(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def bruit(x, y=0.0, z=0.0, octaves=3):
    """Un bruit doux, environ entre -1 et 1."""
    return noise.fractal(Vector((x, y, z)), 1.0, 2.0, octaves)


# --- Fabriquer une pièce ------------------------------------------------------

def _uv(p, normale, fil, decalage):
    travers = normale.cross(fil)
    if travers.length < 0.2:
        fil = Vector((1, 0, 0)) if abs(normale.x) < 0.8 else Vector((0, 0, 1))
        travers = normale.cross(fil)
    travers.normalize()
    le_long = travers.cross(normale).normalized()
    return (p.dot(travers) + decalage[0], p.dot(le_long) + decalage[1])


def piece(points, faces, matiere, fil=None, lisse=False, fermee=True, abri=None, teinte=None, petite=None,
          couleurs=None):
    """Enregistre une pièce. `points` : dans le repère en cours. `fermee` : on
    retourne toutes ses faces vers l'extérieur (loin de son centre)."""
    monde = [REPERE @ Vector(p) for p in points]
    centre = sum(monde, Vector()) / len(monde)
    fil = (REPERE.to_3x3() @ Vector(fil)).normalized() if fil is not None else Vector((0, 1, 0))
    decalage = (random.uniform(0, 7), random.uniform(0, 7))
    abri = ABRI if abri is None else abri
    teinte = random.random() if teinte is None else teinte
    bonnes, uvs = [], []
    for face in faces:
        a, b, c = monde[face[0]], monde[face[1]], monde[face[2]]
        n = (b - a).cross(c - a)
        if n.length < 1e-10 and len(face) > 3:
            n = (c - a).cross(monde[face[3]] - a)
        if n.length < 1e-10:
            continue
        n.normalize()
        if fermee and n.dot(sum((monde[i] for i in face), Vector()) / len(face) - centre) < 0.0:
            face, n = tuple(reversed(face)), -n
        bonnes.append(tuple(face))
        uvs.append([_uv(monde[i], n, fil, decalage) for i in face])
    if couleurs is None:
        couleurs = [(abri, teinte, 0.0)] * len(monde)
    nom = GENRE
    if nom is None:
        tailles = [max(p[k] for p in monde) - min(p[k] for p in monde) for k in range(3)]
        est_petite = max(tailles) < PETITE_PIECE if petite is None else petite
        nom = "%s_%d_%d" % ("Details" if est_petite else "Batiments",
                            math.floor((centre.x + BORD) / CARREAU), math.floor(-(centre.z - 64) / CARREAU))
    MORCEAUX.setdefault(nom, []).append((monde, bonnes, uvs, couleurs, matiere, lisse))


CUBE = ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7))


def hexa(points, matiere, fil=None, **options):
    """Un bloc à huit coins : les quatre du bas (en tournant), puis ceux du haut."""
    piece(points, CUBE, matiere, fil, **options)


def boite(centre, taille, matiere, ry=0.0, rx=0.0, rz=0.0, biseau=0.0, jeu=0.0, fil=None, **options):
    """Une boîte. `biseau` : arêtes cassées. `jeu` : coins déplacés au hasard
    (pierre mal équarrie, planche tordue)."""
    h = [t / 2.0 for t in taille]
    m = Matrix.Translation(centre) @ Euler((math.radians(rx), math.radians(ry), math.radians(rz)),
                                           'YXZ').to_matrix().to_4x4()
    if fil is None:
        fil = [0, 0, 0]
        fil[max(range(3), key=lambda k: taille[k])] = 1
    fil = m.to_3x3() @ Vector(fil)
    bouge = {}
    for s in ((a, b, c) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)):
        bouge[s] = Vector([random.uniform(-jeu, jeu) for _ in range(3)]) if jeu else Vector()
    if biseau <= 0.0:
        coins = [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1), (-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)]
        piece([m @ (Vector([s[k] * h[k] for k in range(3)]) + bouge[s]) for s in coins], CUBE, matiere, fil, **options)
        return
    b = min(biseau, min(h) * 0.6)
    points, index = [], {}
    for s in bouge:
        for axe in range(3):
            p = Vector([s[k] * (h[k] if k == axe else h[k] - b) for k in range(3)]) + bouge[s]
            index[s, axe] = len(points)
            points.append(m @ p)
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
    for s in bouge:
        faces.append([index[s, 0], index[s, 1], index[s, 2]])
    piece(points, faces, matiere, fil, **options)


def poutre(a, b, largeur, epaisseur, matiere="BoisSombre", biseau=0.015, haut=(0, 1, 0), **options):
    """Une pièce de bois équarrie qui va de a à b."""
    a, b = Vector(a), Vector(b)
    axe = (b - a).normalized()
    haut = Vector(haut)
    if abs(axe.dot(haut)) > 0.95:
        haut = Vector((0, 0, 1)) if abs(axe.z) < 0.9 else Vector((1, 0, 0))
    cote = haut.cross(axe).normalized()
    dessus = axe.cross(cote)
    m = Matrix((cote, dessus, axe)).transposed().to_euler('YXZ')
    boite((a + b) / 2, (largeur, epaisseur, (b - a).length), matiere, rx=math.degrees(m.x), ry=math.degrees(m.y),
          rz=math.degrees(m.z), biseau=biseau, fil=(0, 0, 1), **options)


def cylindre(a, b, r1, r2, matiere, cotes=10, lisse=True, tordu=0.0, bouts=True, **options):
    a, b = Vector(a), Vector(b)
    axe = (b - a).normalized()
    u = axe.cross(Vector((0, 1, 0)) if abs(axe.y) < 0.9 else Vector((1, 0, 0))).normalized()
    v = axe.cross(u)
    points = []
    for centre, r in ((a, r1), (b, r2)):
        for i in range(cotes):
            angle = math.tau * i / cotes
            rr = r * (1.0 + random.uniform(-tordu, tordu))
            points.append(centre + (u * math.cos(angle) + v * math.sin(angle)) * rr)
    faces = [(i, (i + 1) % cotes, cotes + (i + 1) % cotes, cotes + i) for i in range(cotes)]
    piece(points, faces, matiere, axe, lisse=lisse, **options)
    if bouts:
        for depart, centre, r in ((0, a, r1), (cotes, b, r2)):
            if r > 0.02:
                sens = 1 if depart else -1
                rond = [points[depart + i] for i in range(cotes)] + [centre - axe * sens * 0.01]
                piece(rond, [tuple(range(cotes))], matiere, None, **options)


def caillou(centre, rayons, matiere="Roche", bosses=0.25, finesse=1, lisse=False, enfonce=0.0, **options):
    """Un rocher : une boule cabossée par un bruit, un peu aplatie dessous."""
    cx, cy, cz = centre
    n_lat, n_lon = 3 + finesse * 2, 5 + finesse * 3
    graine = random.uniform(0, 100)
    points = [Vector((0, 1, 0))]
    for i in range(1, n_lat):
        a = math.pi * i / n_lat
        for j in range(n_lon):
            o = math.tau * (j + 0.5 * (i % 2)) / n_lon
            points.append(Vector((math.sin(a) * math.cos(o), math.cos(a), math.sin(a) * math.sin(o))))
    points.append(Vector((0, -1, 0)))
    tourne = Matrix.Rotation(random.uniform(0, math.tau), 3, 'Y')
    finis = []
    for p in points:
        k = 1.0 + bosses * 2.0 * bruit(p.x * 1.3 + graine, p.y * 1.3, p.z * 1.3, 2)
        q = tourne @ Vector((p.x * rayons[0] * k, p.y * rayons[1] * k, p.z * rayons[2] * k))
        finis.append(Vector((cx, cy - enfonce, cz)) + q)
    faces = [(0, 1 + (j + 1) % n_lon, 1 + j) for j in range(n_lon)]
    for i in range(n_lat - 2):
        for j in range(n_lon):
            p, q = 1 + i * n_lon + j, 1 + i * n_lon + (j + 1) % n_lon
            faces.append((p, q, q + n_lon, p + n_lon))
    dernier = len(points) - 1
    faces += [(dernier, dernier - n_lon + j, dernier - n_lon + (j + 1) % n_lon) for j in range(n_lon)]
    piece(finis, faces, matiere, lisse=lisse, **options)


def grille(place, nu, nv, matiere, vers=(0, 1, 0), lisse=True, couleur=None, garder=None, **options):
    """Une surface souple : `place(u, v)` donne le point, u et v de 0 à 1.
    `vers` : de quel côté elle se montre (dans le repère en cours)."""
    points = [Vector(place(i / nu, j / nv)) for j in range(nv + 1) for i in range(nu + 1)]
    faces = []
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            f = (a, a + 1, a + nu + 2, a + nu + 1)
            if garder is None or garder(points[f[0]], points[f[2]]):
                faces.append(f)
    if not faces:
        return
    somme = Vector()
    for f in faces[:: max(1, len(faces) // 40)]:
        somme += (points[f[1]] - points[f[0]]).cross(points[f[2]] - points[f[0]])
    if somme.dot(Vector(vers)) < 0.0:
        faces = [tuple(reversed(f)) for f in faces]
    couleurs = [couleur(p) for p in points] if couleur else None
    piece(points, faces, matiere, lisse=lisse, fermee=False, couleurs=couleurs, **options)


def solide(mini, maxi, ry=0.0):
    """Une boîte invisible qui arrête le héros, donnée par ses deux coins."""
    global GENRE
    ancien, GENRE = GENRE, "Collisions-colonly"
    c = [(a + b) / 2 for a, b in zip(mini, maxi)]
    boite(c, [b - a for a, b in zip(mini, maxi)], "Noir", ry=ry)
    GENRE = ancien


def solide_hexa(points):
    global GENRE
    ancien, GENRE = GENRE, "Collisions-colonly"
    hexa(points, "Noir")
    GENRE = ancien


def marqueur(nom, x, y, z, ry=0.0):
    """Un point vide pour Godot. Un nom qui finit par « _ » est numéroté."""
    if nom.endswith("_"):
        COMPTEURS[nom] = COMPTEURS.get(nom, 0) + 1
        nom = "%s%02d" % (nom, COMPTEURS[nom])
    m = REPERE @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(ry), 4, 'Y')
    REPERES.append((nom, m))


# --- La neige, la glace -------------------------------------------------------

def neige_sur(x0, x1, z0, z1, y, epaisseur=0.12, pas=0.3, creux=0.0):
    """Un bourrelet de neige posé sur un dessus plat. `creux` : la part où elle
    a fondu (0 : partout)."""
    graine = random.uniform(0, 100)
    nu, nv = max(3, int((x1 - x0) / pas)), max(3, int((z1 - z0) / pas))

    def place(u, v):
        x, z = x0 + (x1 - x0) * u, z0 + (z1 - z0) * v
        au_bord = u <= 0.001 or u >= 0.999 or v <= 0.001 or v >= 0.999
        n = bruit(x * 0.9 + graine, 0, z * 0.9 + graine, 2)
        h = epaisseur * (0.8 + 0.6 * n) - creux * epaisseur * (1.0 + 1.5 * bruit(x * 0.6, graine, z * 0.6, 2))
        deborde = 0.03 * n
        return (x + deborde, y - 0.02 if au_bord else y + h, z + deborde)
    grille(place, nu, nv, "Neige", petite=False if max(x1 - x0, z1 - z0) > 1.5 else True)


def glacons(a, b, densite=2.2, long=0.45):
    """Une rangée de glaçons sous un bord de toit, de a à b, par groupes."""
    a, b = Vector(a), Vector(b)
    graine = random.uniform(0, 100)
    for i in range(int((b - a).length * densite)):
        t = random.random()
        p = a.lerp(b, t)
        k = bruit(t * (b - a).length * 0.7 + graine, 0, 0, 1) * 0.7 + 0.35
        if k <= 0.05:
            continue
        l = long * k * random.uniform(0.5, 1.4)
        cylindre(p, p - Vector((0, l, 0)), 0.025 + l * 0.03, 0.002, "Glace", cotes=5, bouts=False, petite=True)


# --- Les murs, les fenêtres, les portes ---------------------------------------
# Un mur se construit dans son repère : x le long du mur (0 au milieu), y en
# haut, et il regarde vers +z. Son nu extérieur est à z = 0.

def fenetre(x, y, l, h, sorte, volets=False, pierre=True):
    """`sorte` : A (toujours allumée), B (allumée si la forge l'est), N (noire)."""
    boite((x, y + h / 2, -0.24), (l, h, 0.04), {"A": "FenetreA", "B": "FenetreB", "N": "Noir"}[sorte],
          abri=1.0, petite=False)
    ep = 0.07
    for s in (-1, 1):
        boite((x + s * (l / 2 - ep / 2), y + h / 2, -0.17), (ep, h, 0.1), "BoisSombre", abri=1.0, petite=False)
    for k in (0, 1):
        boite((x, y + ep / 2 + k * (h - ep), -0.17), (l, ep, 0.1), "BoisSombre", abri=1.0, petite=False)
    n = max(2, round(l / 0.42))
    for i in range(1, n):
        boite((x - l / 2 + l * i / n, y + h / 2, -0.18), (0.035, h, 0.05), "BoisSombre", abri=1.0)
    for i in range(1, max(2, round(h / 0.42))):
        boite((x, y + h * i / max(2, round(h / 0.42)), -0.18), (l, 0.035, 0.05), "BoisSombre", abri=1.0)
    # L'appui et le linteau.
    dessous = "PierreTaille" if pierre else "BoisSombre"
    boite((x, y - 0.07, 0.03), (l + 0.34, 0.16, 0.36), dessous, biseau=0.02, jeu=0.01, petite=False)
    boite((x, y + h + 0.12, 0.0), (l + 0.5, 0.26, 0.2), "BoisSombre", biseau=0.02, jeu=0.012, petite=False)
    if random.random() < 0.75:
        neige_sur(x - l / 2 - 0.1, x + l / 2 + 0.1, -0.05, 0.2, y + 0.0, 0.07, 0.15)
    if volets:
        for s in (-1, 1):
            ouvert = random.uniform(4, 16)
            lv = l / 2
            with cadre(x + s * (l / 2 + 0.03), y, 0.05, ry=-s * ouvert):
                for i in range(3):
                    boite((s * lv * (i + 0.5) / 3, h / 2, 0), (lv / 3 - 0.01, h + random.uniform(-0.02, 0.03), 0.035),
                          "Bois", fil=(0, 1, 0))
                for k in (0.18, 0.82):
                    boite((s * lv / 2, h * k, 0.03), (lv * 0.94, 0.09, 0.03), "BoisSombre")


def porte(x, l, h, marche=True, double=False):
    """Une porte de planches cloutées, dans un cadre de grosses pièces de bois."""
    n = max(4, round(l / 0.2))
    for i in range(n):
        boite((x - l / 2 + l * (i + 0.5) / n, h / 2, -0.2 + random.uniform(-0.006, 0.006)), (l / n - 0.008, h, 0.07),
              "Bois", fil=(0, 1, 0), abri=0.9, petite=False)
    for k in (0.17, 0.52, 0.86):
        boite((x, h * k, -0.155), (l * 0.94, 0.08, 0.02), "Fer", abri=1.0, petite=False)
        for i in range(5):
            boite((x - l * 0.42 + l * 0.84 * i / 4, h * k, -0.14), (0.035, 0.035, 0.03), "Fer", abri=1.0)
    if double:
        boite((x, h / 2, -0.15), (0.06, h, 0.05), "BoisSombre", abri=1.0, petite=False)
    for s in (-1, 1):
        boite((x + s * (l / 2 + 0.1), h / 2, -0.06), (0.22, h, 0.3), "BoisSombre", biseau=0.02, jeu=0.01, petite=False)
    boite((x, h + 0.14, -0.04), (l + 0.7, 0.3, 0.36), "BoisSombre", biseau=0.025, jeu=0.015, petite=False)
    cylindre((x + l * 0.36, h * 0.47, -0.13), (x + l * 0.36, h * 0.47, -0.08), 0.07, 0.07, "Fer", cotes=8, abri=1.0)
    if marche:
        boite((x, 0.07, 0.3), (l + 0.5, 0.18, 0.7), "PierreTaille", biseau=0.03, jeu=0.02, petite=False, abri=0.5)


def pan_de_pierre(L, y0, y1, ouvertures=(), matiere="PierreMaison", e=0.4, saillies=True):
    """Un mur de moellons percé. Chaque ouverture : (x, y, largeur, hauteur)."""
    bords = sorted({-L / 2, L / 2} | {o[0] - o[2] / 2 for o in ouvertures} | {o[0] + o[2] / 2 for o in ouvertures})
    for a, b in zip(bords, bords[1:]):
        if b - a < 0.005:
            continue
        m = (a + b) / 2
        trous = sorted((o[1], o[1] + o[3]) for o in ouvertures if abs(m - o[0]) < o[2] / 2)
        bas = y0
        for t0, t1 in trous + [(y1, y1)]:
            if t0 - bas > 0.01:
                boite((m, (bas + t0) / 2, -e / 2), (b - a, t0 - bas, e), matiere, petite=False, teinte=0.5)
            bas = t1
    if saillies:
        # Quelques pierres qui dépassent : le mur n'est pas une feuille de papier.
        for _ in range(int(L * (y1 - y0) * 0.45)):
            x, y = random.uniform(-L / 2 + 0.4, L / 2 - 0.4), random.uniform(y0 + 0.2, y1 - 0.3)
            if any(abs(x - o[0]) < o[2] / 2 + 0.45 and o[1] - 0.35 < y < o[1] + o[3] + 0.4 for o in ouvertures):
                continue
            boite((x, y, 0.0), (random.uniform(0.3, 0.62), random.uniform(0.16, 0.3), random.uniform(0.06, 0.13)),
                  matiere, biseau=0.03, jeu=0.02, petite=True, teinte=random.uniform(0.35, 0.6))


def chainage(x, y0, y1, sens):
    """Les grosses pierres taillées d'un angle de mur."""
    y, k = y0, random.randint(0, 1)
    while y < y1 - 0.12:
        h = min(random.uniform(0.32, 0.46), y1 - y)
        long = 0.72 if k % 2 else 0.44
        autre = 0.44 if k % 2 else 0.72
        boite((x - sens * (long / 2 - 0.05), y + h / 2, 0.05 - autre / 2), (long, h - 0.015, autre), "PierreTaille",
              biseau=0.03, jeu=0.012, petite=False)
        y += h
        k += 1


def pan_de_bois(L, y0, y1, ouvertures=(), e=0.3, cadre_de_bois=True, matiere="Bois"):
    """Un mur de planches debout sur une ossature, percé comme le précédent."""
    x = -L / 2
    while x < L / 2 - 0.01:
        l = min(random.uniform(0.2, 0.32), L / 2 - x)
        m = x + l / 2
        trous = sorted((o[1], o[1] + o[3]) for o in ouvertures if abs(m - o[0]) < o[2] / 2 + l * 0.4)
        bas = y0 - random.uniform(0.0, 0.07)
        avance = random.uniform(-0.02, 0.012)
        for t0, t1 in trous + [(y1, y1)]:
            if t0 - bas > 0.02:
                boite((m, (bas + t0) / 2, -0.05 + avance), (l - 0.012, t0 - bas, 0.1), matiere, fil=(0, 1, 0),
                      rz=random.uniform(-0.25, 0.25), petite=False)
            bas = t1
        x += l
    # Le fond, derrière les planches (on ne voit jamais à travers).
    boite((0, (y0 + y1) / 2, -0.33), (L, y1 - y0, 0.1), "Noir", petite=False, abri=1.0)
    if not cadre_de_bois:
        return
    for y in (y0 + 0.02, y1 - 0.1):
        boite((0, y, 0.0), (L + 0.1, 0.22, 0.2), "BoisSombre", biseau=0.02, jeu=0.012, petite=False)
    n = max(2, round(L / 2.6))
    for i in range(n + 1):
        px = -L / 2 + 0.1 + (L - 0.2) * i / n
        if any(abs(px - o[0]) < o[2] / 2 + 0.12 for o in ouvertures):
            continue
        boite((px, (y0 + y1) / 2, 0.01), (0.2, y1 - y0, 0.16), "BoisSombre", biseau=0.02, jeu=0.01, petite=False)
    for i in range(n):
        a = -L / 2 + 0.2 + (L - 0.2) * i / n
        b = a + (L - 0.2) / n - 0.2
        if any(o[0] + o[2] / 2 > a and o[0] - o[2] / 2 < b for o in ouvertures):
            continue
        s = random.choice((0, 1))
        poutre((a if s else b, y0 + 0.15, 0.0), (b if s else a, y1 - 0.2, 0.0), 0.15, 0.1, "BoisSombre", petite=False)


def pignon(L, y0, hauteur, fenetre_haute=None):
    """Le triangle de planches sous un toit (repère de mur)."""
    x = -L / 2
    while x < L / 2 - 0.01:
        l = min(random.uniform(0.2, 0.32), L / 2 - x)
        ha = hauteur * (1 - abs(x) / (L / 2))
        hb = hauteur * (1 - abs(x + l) / (L / 2))
        if x < 0 < x + l:
            ha = hb = min(ha, hb)
        d = random.uniform(-0.02, 0.012)
        g, dr = x + 0.006, x + l - 0.006
        hexa([(g, y0, -0.1 + d), (dr, y0, -0.1 + d), (dr, y0, d), (g, y0, d),
              (g, y0 + max(ha, 0.01), -0.1 + d), (dr, y0 + max(hb, 0.01), -0.1 + d), (dr, y0 + max(hb, 0.01), d),
              (g, y0 + max(ha, 0.01), d)], "Bois", (0, 1, 0), petite=False)
        x += l
    boite((0, y0 + 0.02, 0.02), (L + 0.1, 0.22, 0.2), "BoisSombre", biseau=0.02, petite=False)
    poutre((0, y0, 0.03), (0, y0 + hauteur - 0.1, 0.03), 0.2, 0.12, petite=False)
    y = y0 + hauteur * 0.52
    boite((0, y, 0.03), (L * 0.46, 0.17, 0.14), "BoisSombre", biseau=0.015, petite=False)
    if fenetre_haute:
        with cadre(0, 0, 0.27):
            fenetre(0, y0 + 0.55, 0.8, min(1.0, hauteur * 0.3), fenetre_haute, pierre=False)


# --- Les toits ----------------------------------------------------------------

def toit(L, P, y, pente=42.0, bout=0.45, debord=0.6, fleche=0.12, neige=0.6, sans_neige=(), glace=True):
    """Un toit d'ardoises à deux pentes. Repère : le milieu du bâtiment ; le
    faîte suit x, les gouttières sont à z = ±P/2, à la hauteur y.
    `fleche` : le vieux faîte s'affaisse au milieu. `neige` : la part couverte.
    `sans_neige` : [(x, z, rayon)] où elle a fondu (cheminées).
    Renvoie la hauteur du faîte au-dessus de y."""
    a = math.radians(pente)
    H = P / 2 * math.tan(a)
    L2 = L / 2 + bout
    long_pente = (P / 2 + debord) / math.cos(a)

    def point(x, s, leve, sens):
        """x le long du faîte, s en descendant depuis le faîte, `leve` : au-dessus."""
        creux = -fleche * (1 - (x / L2) ** 2) * (1 - 0.6 * s / long_pente)
        return Vector((x, y + H - s * math.sin(a) + leve * math.cos(a) + creux,
                       sens * (s * math.cos(a) + leve * math.sin(a))))

    for sens in (-1, 1):
        # La volige dessous, et les chevrons qui dépassent.
        dessous = [point(x, s, l, sens) for l in (-0.16, 0.0) for x, s in
                   ((-L2, 0.0), (L2, 0.0), (L2, long_pente), (-L2, long_pente))]
        hexa(dessous, "BoisSombre", (1, 0, 0), petite=False, abri=1.0)
        for i in range(int(L / 0.75) + 1):
            x = -L / 2 + L * i / int(L / 0.75)
            poutre(point(x, long_pente - debord - 0.4, -0.22, sens), point(x, long_pente - 0.06, -0.22, sens),
                   0.12, 0.14, petite=False, biseau=0.0, abri=1.0)
        # Les ardoises, une par une, rang par rang.
        rang, s = 0, long_pente + 0.05
        while s > 0.1:
            x = -L2 - (0.25 if rang % 2 else 0.0)
            while x < L2:
                l = random.uniform(0.4, 0.58)
                g, d = max(x, -L2 - 0.02), min(x + l - 0.012, L2 + 0.02)
                x += l
                if d - g < 0.08 or random.random() < 0.012:
                    continue
                bas = s + random.uniform(-0.03, 0.035)
                haut = max(s - 0.62, 0.0)
                lb, lh = 0.085 + random.uniform(0, 0.02), 0.02
                p = [point(g, bas, lb, sens), point(d, bas, lb, sens), point(d, haut, lh, sens),
                     point(g, haut, lh, sens), point(g, bas, lb - 0.045, sens), point(d, bas, lb - 0.045, sens)]
                milieu = point((g + d) / 2, (bas + haut) / 2, -1.0, sens)
                # Quatre faces suffisent : le dessous ne se voit pas.
                piece(p + [milieu], [(0, 1, 2, 3), (0, 1, 5, 4), (1, 2, 5), (0, 3, 4)], "Ardoise",
                      point(0, 1, 0, sens) - point(0, 0, 0, sens), petite=False)
            s -= 0.42
            rang += 1
        # La neige : une nappe bosselée, qui passe sous les ardoises là où elle a fondu.
        if neige > 0.0:
            graine = random.uniform(0, 100)
            nu, nv = max(8, int(2 * L2 / 0.42)), max(6, int(long_pente / 0.4))

            def nappe(u, v, sens=sens, graine=graine):
                x, s = -L2 + 2 * L2 * u, long_pente * v + 0.04
                n = bruit(x * 0.32 + graine, s * 0.5, graine, 3)
                h = 0.17 * lisse01(-0.45, 0.25, n + (neige - 0.57) * 1.7) + 0.03 * bruit(x * 1.7, s * 1.7, graine, 2)
                h += 0.05 * v
                for fx, fz, fr in sans_neige:
                    q = point(x, s, 0, sens)
                    d = math.hypot(q.x - fx, q.z - fz) / fr
                    h -= 0.35 * (1 - lisse01(0.5, 1.3, d))
                if u <= 0.0 or u >= 1.0:
                    h = -0.04
                couvert = lisse01(0.02, 0.09, h)
                leve = 0.02 + (0.1 + h) * couvert - 0.05 * (1 - couvert)
                if v >= 1.0:
                    leve, s = 0.03, s + 0.02 * couvert
                return point(x, s, leve, sens)
            grille(nappe, nu, nv, "Neige", vers=(0, 1, sens * 0.5), petite=False)
            if glace:
                glacons(point(-L2 + 0.2, long_pente, 0.03, sens), point(L2 - 0.2, long_pente, 0.03, sens))
        # Les planches de rive.
        for bx in (-1, 1):
            coins = [point(bx * (L2 + 0.02 + e), s, l, sens) for l in (-0.26, 0.06) for e, s in
                     ((-0.05, 0.0), (0.05, 0.0), (0.05, long_pente + 0.04), (-0.05, long_pente + 0.04))]
            hexa(coins, "BoisSombre", point(0, 1, 0, sens) - point(0, 0, 0, sens), petite=False)
    # Le faîtage : des pierres plates à cheval.
    n = max(3, int(2 * L2 / 0.6))
    for i in range(n):
        p = point(-L2 + 2 * L2 * (i + 0.5) / n, 0.0, 0.0, 1)
        boite((p.x, p.y + 0.09, 0), (2 * L2 / n - 0.01, 0.1, 0.42), "PierreTaille", biseau=0.03, jeu=0.015,
              petite=False)
    return H


def cheminee(x, z, y0, y1, l=0.95, sorte="A", matiere="PierreMaison"):
    """Une souche de pierre avec son couronnement et ses mitrons."""
    boite((x, (y0 + y1) / 2, z), (l, y1 - y0, l), matiere, biseau=0.03, petite=False)
    for _ in range(int((y1 - y0) * 3)):
        boite((x + random.uniform(-0.3, 0.3) * l, random.uniform(y0, y1 - 0.2), z + random.choice((-1, 1)) * l / 2),
              (random.uniform(0.25, 0.45), 0.2, 0.09), matiere, biseau=0.025, jeu=0.015, petite=False)
    boite((x, y1 + 0.06, z), (l + 0.24, 0.17, l + 0.24), "PierreTaille", biseau=0.03, jeu=0.015, petite=False)
    for s in (-1, 1):
        cylindre((x + s * l * 0.22, y1 + 0.12, z), (x + s * l * 0.22, y1 + 0.5, z), 0.14, 0.11, "Rouille", cotes=8,
                 petite=False, abri=1.0)
    if sorte:
        marqueur("Cheminee_%s_" % sorte, x, y1 + 0.5, z)


# --- Une maison ---------------------------------------------------------------

def maison(x, y, z, rue, L, P, etages, faite="long", pente=42.0, avancee=0.28, neige=0.6, rez="pierre", H0=2.8,
           HE=2.6, porte_x=None, fenetres=("A", "B"), foyer="A", cotes=(True, True), volets=True, fleche=0.12,
           profondeur_solide=None, haut_solide=None, cheminee_z=None):
    """Une maison de mineurs. (x, y, z) : le milieu du pied de sa façade.
    `rue` : l'angle vers où elle regarde (90 : vers +x, -90 : vers -x).
    L : le long de la rue, P : sa profondeur. `etages` : 0 ou 1 étage de bois
    sur un rez-de-chaussée de pierre. `faite` : "long" (le toit descend vers la
    rue) ou "pignon" (le pignon regarde la rue). `fenetres` : les sortes tirées
    au hasard (A allumée, B allumée plus tard, N noire)."""
    with cadre(x, y, z, ry=rue):
        if porte_x is None:
            porte_x = random.choice((-1, 1)) * (L / 2 - 1.35)
        sac = []

        def sorte():
            # Autant de chaque : un sac qu'on vide avant de le remplir.
            if not sac:
                sac.extend(fenetres)
                random.shuffle(sac)
            return sac.pop()

        def rangee(largeur, y0, h, eviter=(), serre=2.3):
            n = max(1, int((largeur - 1.0) / serre))
            trous = []
            for i in range(n):
                fx = -largeur / 2 + largeur * (i + 0.5) / n + random.uniform(-0.12, 0.12)
                if all(abs(fx - ex) > el for ex, el in eviter):
                    trous.append((fx, y0, random.choice((0.8, 0.95, 1.1)), h))
            return trous

        haut = H0 + etages * HE
        # Le rez-de-chaussée.
        trous = rangee(L, 1.05, 1.05, eviter=[(porte_x, 1.35)])
        for cote, (angle, largeur, dx, dz) in enumerate(((0, L, 0, 0), (90, P, L / 2, -P / 2), (180, L, 0, -P),
                                                        (-90, P, -L / 2, -P / 2))):
            with cadre(dx, 0, dz, ry=angle):
                if cote == 0:
                    ici = trous
                    pan_de_pierre(largeur, -0.3, H0, trous + [(porte_x, -0.3, 1.15, 2.45)])
                    porte(porte_x, 1.15, 2.15)
                else:
                    ici = rangee(largeur, 1.1, 0.95, serre=3.6) if (cote in (1, 3) and cotes[cote // 2]) else []
                    pan_de_pierre(largeur, -0.3, H0, ici, saillies=cote != 2)
                for fx, fy, fl, fh in ici:
                    s = sorte()
                    fenetre(fx, fy, fl, fh, s, volets and cote == 0)
                    if s in "AB" and cote == 0 and random.random() < 0.5:
                        marqueur("Lueur%s_" % s, fx, fy + 0.5, 0.7)
                for sens in (-1, 1):
                    chainage(sens * largeur / 2, 0.0, H0, sens) if cote in (0, 2) else None
                # Un soubassement plus large, mangé par la neige.
                boite((0, 0.12, 0.05), (largeur + 0.1, 0.5, 0.16), "PierreTaille", biseau=0.04, petite=False)
        # L'étage de bois, qui avance un peu sur la rue.
        av = avancee if etages else 0.0
        for e in range(etages):
            y0 = H0 + e * HE
            for cote, (angle, largeur, dx, dz) in enumerate(((0, L, 0, av), (90, P + av, L / 2, (av - P) / 2),
                                                            (180, L, 0, -P), (-90, P + av, -L / 2, (av - P) / 2))):
                with cadre(dx, 0, dz, ry=angle):
                    ici = rangee(largeur, y0 + 0.75, 1.1, serre=2.0 if cote == 0 else 3.4) \
                        if cote == 0 or (cote in (1, 3) and cotes[cote // 2]) else []
                    pan_de_bois(largeur, y0, y0 + HE, ici)
                    for fx, fy, fl, fh in ici:
                        s = sorte()
                        with cadre(0, 0, 0.08):
                            fenetre(fx, fy, fl, fh, s, volets and cote == 0, pierre=False)
                        if s in "AB" and cote == 0 and random.random() < 0.35:
                            marqueur("Lueur%s_" % s, fx, fy + 0.4, 0.8)
            if av > 0:
                for i in range(int(L / 0.7) + 1):
                    boite((-L / 2 + 0.15 + (L - 0.3) * i / int(L / 0.7), y0 - 0.12, av / 2 - 0.15),
                          (0.16, 0.2, av + 0.4), "BoisSombre", biseau=0.015, petite=False, abri=1.0)
        # Le toit et ses pignons.
        Pt = P + av
        cz = -P / 2 + av / 2
        foyer_x = -math.copysign(L / 2 - 1.1, porte_x)
        foyer_z = (cz - Pt * 0.12) if cheminee_z is None else cheminee_z
        if faite == "long":
            with cadre(0, 0, cz):
                H = toit(L, Pt, haut, pente, neige=neige, fleche=fleche,
                         sans_neige=[(foyer_x, foyer_z - cz, 1.3)] if foyer else ())
            for angle, dx in ((90, L / 2), (-90, -L / 2)):
                with cadre(dx, 0, cz, ry=angle):
                    pignon(Pt, haut, H, sorte() if H > 2.4 else None)
        else:
            with cadre(0, 0, cz, ry=90):
                H = toit(Pt, L, haut, pente, neige=neige, fleche=fleche,
                         sans_neige=[(-(foyer_z - cz), foyer_x, 1.3)] if foyer else ())
            for angle, dz in ((0, av), (180, -P)):
                with cadre(0, 0, dz, ry=angle):
                    pignon(L, haut, H, sorte() if angle == 0 else None)
        if foyer:
            cheminee(foyer_x, foyer_z, H0 * 0.8, haut + H + 0.7, sorte=foyer)
        solide((-L / 2, -1.0, -(profondeur_solide or P)), (L / 2, haut_solide or haut + 0.5, 0.0))
        coins = [REPERE @ Vector(c) for c in ((-L / 2, 0, 0), (L / 2, 0, -P))]
        EMPRISES.append((min(c.x for c in coins), min(c.z for c in coins), max(c.x for c in coins),
                         max(c.z for c in coins)))
    return haut + H


def porche(x, y, z, rue, L, avance=1.7, haut=2.5):
    """Un auvent d'ardoises sur poteaux, contre une façade."""
    with cadre(x, y, z, ry=rue):
        for sx in (-1, 1):
            boite((sx * (L / 2 - 0.12), haut / 2 - 0.1, avance - 0.15), (0.2, haut - 0.2, 0.2), "BoisSombre", biseau=0.02,
                  petite=False)
            boite((sx * (L / 2 - 0.12), 0.1, avance - 0.15), (0.4, 0.3, 0.4), "PierreTaille", biseau=0.03, petite=False)
            poutre((sx * (L / 2 - 0.12), haut - 0.75, avance - 0.15), (sx * (L / 2 - 0.65), haut - 0.2, avance - 0.15),
                   0.12, 0.12)
            solide((sx * (L / 2 - 0.12) - 0.15, 0, avance - 0.3), (sx * (L / 2 - 0.12) + 0.15, haut, avance))
        boite((0, haut - 0.15, avance - 0.15), (L + 0.2, 0.2, 0.2), "BoisSombre", biseau=0.02, petite=False)
        appentis(L, avance + 0.3, haut, 0.75)


def appentis(L, avance, bas, montee, neige=True):
    """Un petit toit à une pente : contre le mur (z = 0) en haut, vers +z en bas."""
    pas = 0.4
    for i in range(int(avance / pas) + 1):
        z = min(avance, i * pas + 0.3)
        y = bas + montee * (1 - z / avance)
        x = -L / 2 - 0.15 - (0.2 if i % 2 else 0)
        while x < L / 2 + 0.15:
            l = random.uniform(0.4, 0.58)
            g, d = max(x, -L / 2 - 0.15), min(x + l - 0.012, L / 2 + 0.15)
            x += l
            if d - g > 0.08:
                boite(((g + d) / 2, y + 0.06, z - 0.22), (d - g, 0.045, 0.6), "Ardoise",
                      rx=math.degrees(math.atan2(montee, avance)) + 3, fil=(0, 0, 1), petite=False)
    hexa([(-L / 2 - 0.12, bas - 0.05, avance), (L / 2 + 0.12, bas - 0.05, avance), (L / 2 + 0.12, bas + montee - 0.05, 0),
          (-L / 2 - 0.12, bas + montee - 0.05, 0), (-L / 2 - 0.12, bas + 0.03, avance), (L / 2 + 0.12, bas + 0.03, avance),
          (L / 2 + 0.12, bas + montee + 0.03, 0), (-L / 2 - 0.12, bas + montee + 0.03, 0)], "BoisSombre", (1, 0, 0),
         petite=False, abri=1.0)
    if neige:
        graine = random.uniform(0, 100)

        def nappe(u, v):
            px, pz = -L / 2 - 0.12 + (L + 0.24) * u, avance * v
            h = 0.12 + 0.06 * bruit(px * 0.8 + graine, 0, pz, 2) + 0.05 * v
            if u <= 0 or u >= 1 or v >= 1:
                h = 0.02
            return (px, bas + montee * (1 - v) + 0.07 + h, pz)
        grille(nappe, max(5, int(L / 0.35)), 6, "Neige", petite=False)
        glacons((-L / 2, bas + 0.03, avance), (L / 2, bas + 0.03, avance), long=0.3)


# --- Les objets ---------------------------------------------------------------

def lanterne(x, y, z, sorte="A", taille=1.0):
    """La cage de fer et le verre ; `y` : le milieu du verre."""
    t = taille
    boite((x, y, z), (0.17 * t, 0.26 * t, 0.17 * t), "Verre" + sorte, abri=1.0, petite=False)
    for sx in (-1, 1):
        for sz in (-1, 1):
            boite((x + sx * 0.1 * t, y, z + sz * 0.1 * t), (0.03 * t, 0.34 * t, 0.03 * t), "Fer", abri=1.0, petite=False)
    boite((x, y - 0.18 * t, z), (0.28 * t, 0.04 * t, 0.28 * t), "Fer", petite=False, abri=1.0)
    cylindre((x, y + 0.16 * t, z), (x, y + 0.34 * t, z), 0.2 * t, 0.04 * t, "Fer", cotes=4, lisse=False, petite=False)
    cylindre((x, y + 0.34 * t, z), (x, y + 0.42 * t, z), 0.03 * t, 0.03 * t, "Fer", cotes=5, petite=False)
    marqueur("Lanterne%s_" % sorte, x, y, z)


def reverbere(x, y, z, vers, sorte="A", haut=3.3):
    """Un poteau de bois à potence, sa lanterne pendue du côté `vers` (degrés)."""
    with cadre(x, y, z, ry=vers + random.uniform(-6, 6), rz=random.uniform(-1.5, 1.5)):
        boite((0, haut / 2, 0), (0.2, haut, 0.2), "BoisSombre", biseau=0.025, jeu=0.01, petite=False)
        boite((0, 0.2, 0), (0.42, 0.44, 0.42), "PierreTaille", biseau=0.04, jeu=0.03, petite=False)
        boite((0, haut - 0.22, 0.38), (0.12, 0.13, 1.0), "BoisSombre", biseau=0.015, petite=False)
        poutre((0, haut - 0.85, 0.06), (0, haut - 0.28, 0.6), 0.09, 0.09, petite=False)
        cylindre((0, haut - 0.28, 0.75), (0, haut - 0.45, 0.75), 0.012, 0.012, "Fer", cotes=4, petite=False)
        lanterne(0, haut - 0.85, 0.75, sorte)
        neige_sur(-0.09, 0.09, -0.09, 0.86, haut - 0.15 if False else haut, 0.0001, 0.2) if False else None
        cylindre((0, haut, 0), (0, haut + 0.1, 0), 0.13, 0.03, "Neige", cotes=8)
        solide((-0.18, 0, -0.18), (0.18, haut, 0.18))


def applique(x, y, sorte="A"):
    """Une lanterne sur sa potence de fer (repère de mur)."""
    boite((x, y + 0.42, 0.03), (0.1, 0.36, 0.05), "Fer", petite=False, abri=1.0)
    boite((x, y + 0.5, 0.26), (0.035, 0.035, 0.5), "Fer", petite=False, abri=1.0)
    poutre((x, y + 0.28, 0.05), (x, y + 0.49, 0.32), 0.025, 0.025, "Fer", petite=False, abri=1.0)
    lanterne(x, y, 0.45, sorte)


def tonneau(x, y, z, couche=False, ry=None, neige=True):
    ry = random.uniform(0, 360) if ry is None else ry
    with cadre(x, y + (0.36 if couche else 0.0), z, ry=ry, rx=90 if couche else 0):
        profil = ((0.0, 0.29), (0.25, 0.35), (0.65, 0.35), (0.9, 0.29))
        for (ya, ra), (yb, rb) in zip(profil, profil[1:]):
            cylindre((0, ya, 0), (0, yb, 0), ra, rb, "Bois", cotes=14, bouts=False, petite=False, teinte=0.4)
        for ya, r in ((0.08, 0.32), (0.3, 0.36), (0.6, 0.36), (0.8, 0.32)):
            cylindre((0, ya - 0.025, 0), (0, ya + 0.025, 0), r, r, "Rouille", cotes=14, bouts=False)
        cylindre((0, 0.02, 0), (0, 0.86, 0), 0.27, 0.27, "Bois", cotes=14, petite=False)
    if neige and not couche:
        neige_sur(x - 0.24, x + 0.24, z - 0.24, z + 0.24, y + 0.88, 0.1, 0.12)
    solide((x - 0.3, y, z - 0.3), (x + 0.3, y + 0.9, z + 0.3))


def caisse(x, y, z, l=0.9, h=0.7, p=0.7, ry=0.0, pleine=None, neige=True):
    """Une caisse de planches. `pleine` : "Minerai" ou "Charbon", à ras bord."""
    with cadre(x, y, z, ry=ry):
        for s in (-1, 1):
            for k in range(3):
                boite((0, h * (k + 0.5) / 3, s * p / 2), (l, h / 3 - 0.015, 0.04), "Bois", petite=False)
                boite((s * l / 2, h * (k + 0.5) / 3, 0), (0.04, h / 3 - 0.015, p), "Bois", petite=False)
            for t in (-1, 1):
                boite((s * (l / 2 - 0.03), h / 2, t * (p / 2 + 0.03)), (0.09, h + 0.03, 0.05), "BoisSombre", biseau=0.01)
        if pleine:
            boite((0, h * 0.78, 0), (l - 0.05, 0.05, p - 0.05), pleine, petite=False)
            tas(0, h * 0.8, 0, l * 0.42, 0.2, pleine, n=14, au_sol=False)
        else:
            boite((0, h - 0.03, 0), (l - 0.02, 0.05, p - 0.02), "Bois", petite=False)
            if neige:
                neige_sur(-l / 2, l / 2, -p / 2, p / 2, h, 0.1, 0.18)
        solide((-l / 2, 0, -p / 2), (l / 2, h, p / 2))


def tas(x, y, z, rayon, hauteur, matiere="Minerai", n=40, au_sol=True):
    """Un tas de blocs : une bosse, et des morceaux posés dessus."""
    if au_sol:
        graine = random.uniform(0, 100)

        def bosse(u, v):
            a, r = u * math.tau, v
            cx, cz = math.cos(a) * r, math.sin(a) * r
            k = 1 + 0.3 * bruit(math.cos(a) * 1.2 + graine, math.sin(a) * 1.2, 0, 2)
            # Un sommet arrondi et décalé, et des blocs qui affleurent partout.
            h = (1 - r ** 1.5) * (0.85 + 0.35 * bruit(cx * 1.3 + graine, 1, cz * 1.3, 2))
            h += 0.22 * bruit(cx * 5 + graine, 2, cz * 5, 3) * (1 - r)
            return (x + (cx + 0.12 * (1 - r)) * rayon * k, y - 0.03 + hauteur * max(h, 0.0), z + cz * rayon * k)
        grille(bosse, 30, 11, matiere, petite=False, lisse=False)
        n = int(n * 1.8)
        solide((x - rayon * 0.6, y, z - rayon * 0.6), (x + rayon * 0.6, y + hauteur * 0.7, z + rayon * 0.6))
    for _ in range(n):
        a, r = random.uniform(0, math.tau), math.sqrt(random.random())
        t = random.uniform(0.06, 0.19) * (1.0 if au_sol else 0.8) * (1 + rayon * 0.25)
        caillou((x + math.cos(a) * r * rayon * 0.95, y + hauteur * (1 - r) * 0.95 + t * 0.2, z + math.sin(a) * r * rayon * 0.95),
                (t, t * 0.8, t), matiere, bosses=0.3, finesse=0, petite=True)


def bois_de_chauffe(x, y, z, ry, L=2.2, h=1.1):
    """Des bûches empilées contre un mur (elles montrent leur bout)."""
    with cadre(x, y, z, ry=ry):
        r = 0.095
        for k in range(int(h / (r * 1.75))):
            for i in range(int(L / (r * 2))):
                rr = r * random.uniform(0.75, 1.05)
                px = -L / 2 + r + i * r * 2 + (r if k % 2 else 0)
                if px > L / 2 - r:
                    continue
                avant = random.uniform(-0.04, 0.06)
                cylindre((px, 0.08 + r + k * r * 1.75, 0.0), (px, 0.08 + r + k * r * 1.75, 0.5 + avant), rr, rr, "Bois",
                         cotes=7, tordu=0.12, petite=False, abri=0.6)
        for s in (-1, 1):
            boite((s * (L / 2 + 0.05), h / 2 + 0.1, 0.3), (0.1, h + 0.25, 0.1), "BoisSombre", petite=False)
        neige_sur(-L / 2, L / 2, 0.0, 0.5, h + 0.04, 0.13, 0.2)
        solide((-L / 2 - 0.1, 0, 0), (L / 2 + 0.1, h, 0.55))


def pioche(x, y, z, ry=0.0, incline=14.0):
    """Une pioche appuyée à un mur (elle penche vers -z)."""
    with cadre(x, y, z, ry=ry, rx=-incline, rz=random.uniform(-8, 8)):
        cylindre((0, 0, 0), (0, 0.95, 0), 0.022, 0.026, "Bois", cotes=6, petite=True, abri=0.8)
        poutre((-0.3, 0.84, 0), (0, 0.93, 0), 0.03, 0.04, "Fer", petite=True, abri=0.8)
        poutre((0, 0.93, 0), (0.3, 0.84, 0), 0.03, 0.04, "Fer", petite=True, abri=0.8)


def pelle(x, y, z, ry=0.0, incline=12.0):
    with cadre(x, y, z, ry=ry, rx=-incline, rz=random.uniform(-8, 8)):
        cylindre((0, 0.3, 0), (0, 1.35, 0), 0.02, 0.022, "Bois", cotes=6, petite=True, abri=0.8)
        boite((0, 0.16, 0), (0.24, 0.34, 0.025), "Fer", biseau=0.01, petite=True, abri=0.8)


def roue_de_fer(x, y, z, r, epaisseur=0.08, axe='x', rayons=4):
    """Une roue de wagonnet ou de charrette, sur un essieu le long de `axe`."""
    d = Vector((1, 0, 0)) if axe == 'x' else Vector((0, 0, 1))
    c = Vector((x, y, z))
    cylindre(c - d * epaisseur / 2, c + d * epaisseur / 2, r, r, "Rouille", cotes=14, petite=False, lisse=False)
    cylindre(c - d * (epaisseur / 2 + 0.03), c + d * (epaisseur / 2 + 0.03), r * 0.35, r * 0.35, "Fer", cotes=8,
             petite=False)


def wagonnet(x, y, z, ry=0.0, plein="Minerai", renverse=False):
    """Un wagonnet de mine : une caisse évasée en planches, cerclée de fer.
    Ses roues sont écartées comme les rails (0,65 m du milieu)."""
    with cadre(x, y + (0.75 if renverse else 0), z, ry=ry, rz=100 if renverse else 0):
        bas, haut, h0, h1 = 0.52, 0.78, 0.42, 1.38
        for s in (-1, 1):
            for k in range(4):
                ya, yb = h0 + (h1 - h0) * k / 4, h0 + (h1 - h0) * (k + 1) / 4 - 0.015
                xa, xb = bas + (haut - bas) * k / 4, bas + (haut - bas) * (k + 1) / 4
                hexa([(s * xa, ya, -1.1), (s * xa, ya, 1.1), (s * (xa - 0.06), ya, 1.1), (s * (xa - 0.06), ya, -1.1),
                      (s * xb, yb, -1.15), (s * xb, yb, 1.15), (s * (xb - 0.06), yb, 1.15), (s * (xb - 0.06), yb, -1.15)],
                     "Bois", (0, 0, 1), petite=False)
                boite((0, (ya + yb) / 2, s * (1.08 + 0.012 * k)), (xa + xb, yb - ya, 0.06), "Bois", petite=False)
            for zz in (-0.85, 0.0, 0.85):
                poutre((s * (bas + 0.02), h0 - 0.02, zz), (s * (haut + 0.03), h1 + 0.02, zz), 0.09, 0.03, "Rouille",
                       petite=False, biseau=0.0)
            boite((s * (haut - 0.02), h1 + 0.02, 0), (0.1, 0.06, 2.36), "Rouille", biseau=0.01, petite=False)
            boite((0, h1 + 0.02, s * 1.14), (haut * 2, 0.06, 0.08), "Rouille", biseau=0.01, petite=False)
            boite((s * 0.4, h0 - 0.08, 0), (0.14, 0.16, 2.5), "BoisSombre", biseau=0.02, petite=False)
            for zz in (-0.62, 0.62):
                roue_de_fer(s * 0.66, 0.24, zz, 0.23)
        for zz in (-0.62, 0.62):
            cylindre((-0.66, 0.24, zz), (0.66, 0.24, zz), 0.04, 0.04, "Fer", cotes=6, petite=False)
        boite((0, h0, 0), (bas * 2, 0.06, 2.2), "Bois", petite=False)
        if plein and not renverse:
            boite((0, h1 - 0.22, 0), (haut * 2 - 0.2, 0.1, 2.2), plein, petite=False)
            for dz in (-0.6, 0.0, 0.6):
                tas(0, h1 - 0.2, dz, 0.55, 0.32, plein, n=16, au_sol=False)
        if renverse:
            solide((0.3, -0.9, -1.2), (1.4, 0.9, 1.2))
        else:
            solide((-0.8, 0, -1.2), (0.8, 1.4, 1.2))


def rails(z0, z1, x, y, traverses=True):
    """Deux rails le long de z, sur leurs traverses."""
    for s in (-1, 1):
        boite((x + s * 0.65, y + 0.075, (z0 + z1) / 2), (0.07, 0.09, abs(z1 - z0)), "Rouille", petite=False, abri=0.95)
    if traverses:
        for i in range(int(abs(z1 - z0) / 0.75)):
            boite((x + random.uniform(-0.05, 0.05), y + 0.015, min(z0, z1) + 0.4 + i * 0.75), (1.75, 0.07, 0.22), "BoisSombre",
                  ry=random.uniform(-3, 3), biseau=0.015, petite=False, abri=0.5)


def rocher(x, y, z, r, sol=True):
    caillou((x, y + r * 0.25, z), (r * random.uniform(0.8, 1.2), r * random.uniform(0.6, 0.9), r * random.uniform(0.8, 1.2)),
            "Roche", bosses=0.28, finesse=2, lisse=False, petite=False)
    if sol:
        solide((x - r * 0.65, y - 0.2, z - r * 0.65), (x + r * 0.65, y + r * 0.8, z + r * 0.65))


def brasero(x, y, z):
    with rangement(abri=1.0):
        _brasero(x, y, z)


def _brasero(x, y, z):
    for i in range(3):
        a = math.tau * i / 3
        poutre((x + math.cos(a) * 0.45, y, z + math.sin(a) * 0.45), (x + math.cos(a) * 0.25, y + 0.75, z + math.sin(a) * 0.25),
               0.05, 0.05, "Fer", petite=False)
    cylindre((x, y + 0.6, z), (x, y + 0.98, z), 0.24, 0.48, "Rouille", cotes=12, petite=False, bouts=False)
    cylindre((x, y + 0.85, z), (x, y + 0.92, z), 0.42, 0.4, "Charbon", cotes=12, petite=False)
    solide((x - 0.42, y, z - 0.42), (x + 0.42, y + 1.0, z + 0.42))
    marqueur("Brasero_", x, y + 1.05, z)


def muret(a, b, haut=0.95, ep=0.45, collision=True):
    """Un muret de pierres sèches, au sommet irrégulier, avec sa neige."""
    (xa, ya, za), (xb, yb, zb) = a, b
    L = math.hypot(xb - xa, zb - za)
    with cadre(xa, ya, za, ry=math.degrees(math.atan2(-(zb - za), xb - xa))):
        n = max(1, round(L / 0.75))
        for i in range(n):
            h = haut + random.uniform(-0.07, 0.05)
            boite((L * (i + 0.5) / n, h / 2 - 0.1, 0), (L / n + 0.01, h + 0.2, ep), "PierreMaison", petite=False, teinte=0.5)
            boite((L * (i + 0.5) / n, h + 0.06, 0), (L / n - 0.02, 0.15, ep + 0.12), "PierreTaille", biseau=0.035, jeu=0.03,
                  petite=False)
        neige_sur(0, L, -ep / 2 - 0.02, ep / 2 + 0.02, haut + 0.11, 0.1, 0.16, creux=0.25)
        if collision:
            solide((0, -0.2, -ep / 2), (L, max(haut, 1.0) + 0.2, ep / 2))


# --- Les terrasses, le sol ----------------------------------------------------

def niveau(z):
    return 0.0 if z > 9.8 else (HAUT_FORGE if z > -37.8 else HAUT_MINE)


# Les chemins : on y marche, la neige y est tassée et sale. (points, demi-largeur, dallé)
CHEMINS = [
    ([(0, 62), (0, 20)], 4.2, 1.0), ([(0, 11), (0, -24)], 4.2, 1.0), ([(0, -37), (0, -76)], 3.6, 0.9),
    ([(-1, -9.5), (-10, -9.5)], 5.0, 1.0), ([(0, -17), (32, -17)], 2.6, 0.7), ([(1, 34), (9, 34)], 2.2, 0.6),
    ([(1, -10), (8, -10)], 1.6, 0.5), ([(-1, 33), (-10, 33)], 1.2, 0.3), ([(-1, 45), (-9, 45)], 1.0, 0.0),
    ([(1, 47), (10, 47)], 1.0, 0.0), ([(1, 1), (12, 1)], 1.2, 0.2), ([(1, -29), (11, -29.5)], 1.2, 0.2),
    ([(-2, -51), (-11, -51)], 2.6, 0.3), ([(2, -50), (12, -50)], 2.0, 0.2), ([(-20, 8.6), (20, 8.6)], 0.6, 0.0),
]


def distance_au_segment(x, z, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz)))
    return math.hypot(x - a[0] - t * dx, z - a[1] - t * dz)


def masques(x, z):
    """(dallage, neige, suie) en ce point du sol."""
    ondule = 0.7 * bruit(x * 0.35, 3.0, z * 0.35, 3)
    dalle, passage = 0.0, 0.0
    for points, demi, force in CHEMINS:
        d = distance_au_segment(x, z, points[0], points[1]) + ondule
        dalle = max(dalle, force * (1 - lisse01(demi - 0.5, demi + 0.5, d)))
        passage = max(passage, 1 - lisse01(demi * 0.45, demi + 1.0, d))
    neige = 1.0 - 0.78 * passage + 0.22 * bruit(x * 0.2, 9.0, z * 0.2, 3)
    # La chaleur et les cendres de la forge.
    d = math.hypot(max(0.0, x + 9.0), max(0.0, abs(z + 9.0) - 10.0))
    suie = 1 - lisse01(0.0, 7.0, d + ondule)
    if x < -8.4 and -19 < z < 1:
        return (1.0, 0.0, 1.0)
    neige -= 0.55 * suie
    if z < -64.5:       # Dans le tunnel.
        neige *= 1 - lisse01(-64.5, -68, z) if False else max(0.0, 1 - (-64.5 - z) / 3.0)
    return (dalle, max(0.0, min(1.0, neige)), suie)


def congere(x, z):
    """La neige poussée contre les murs : elle remonte au pied des maisons."""
    h = 0.0
    for x0, z0, x1, z1 in EMPRISES:
        d = math.hypot(max(x0 - x, 0, x - x1), max(z0 - z, 0, z - z1))
        if d < 2.5:
            h = max(h, math.exp(-d / 0.55) * (0.34 + 0.4 * bruit(x * 0.45, 5, z * 0.45, 2)))
    d = BORD - abs(x)
    if d < 4:
        h = max(h, math.exp(-max(d, 0) / 1.1) * (0.8 + 0.6 * bruit(x * 0.3, 7, z * 0.3, 2)))
    return max(0.0, h)


def le_sol():
    pas = 0.5

    def plaque(x0, x1, z0, z1, y, garder=None):
        nu, nv = round((x1 - x0) / pas), round((z1 - z0) / pas)

        def place(u, v):
            x, z = x0 + (x1 - x0) * u, z0 + (z1 - z0) * v
            _, neige, _ = masques(x, z)
            h = 0.012 + 0.03 * neige * (0.5 + bruit(x * 0.8, 0, z * 0.8, 2)) + congere(x, z) * neige ** 2
            return (x, y + h, z)

        def dehors(p, q):
            cx, cz = (p.x + q.x) / 2, (p.z + q.z) / 2
            if any(a + 0.6 < cx < c - 0.6 and b + 0.6 < cz < d - 0.6 for a, b, c, d in EMPRISES):
                return False
            return garder is None or garder(cx, cz)
        grille(place, nu, nv, "Sol", couleur=lambda p: masques(p.x, p.z), garder=dehors)
    with rangement("Sol"):
        plaque(-25, 25, 9.9, 61, 0.0)
        plaque(-25, 25, -38, 9.6, HAUT_FORGE, lambda x, z: not (abs(x) < 4.9 and z > 9.9))
        plaque(-25, 25, -64.5, -38.1, HAUT_MINE)
        plaque(-7, 7, -76.5, -64.5, HAUT_MINE)
        plaque(25, 57, -21.5, -12.5, HAUT_FORGE)
    solide((-BORD - 1, FOND, 10), (BORD + 1, 0, 62))
    solide((-BORD - 1, FOND, -38), (BORD + 1, HAUT_FORGE, 10))
    solide((-BORD - 1, FOND, -84), (BORD + 1, HAUT_MINE, -38))
    solide((BORD, FOND, -21.5), (57, HAUT_FORGE, -12.5))


def mur_de_terrasse(z, y0, y1):
    """Le grand mur qui retient la terrasse du dessus, de part et d'autre de
    l'escalier : contreforts, bandeau, garde-corps."""
    for s in (-1, 1):
        L = BORD - DEMI_ESCALIER + 0.8
        x = s * (DEMI_ESCALIER - 0.0 + L / 2)
        with cadre(x, y0, z, ry=0):
            h = y1 - y0
            pan_de_pierre(L, -0.3, h, matiere="PierreMur", e=1.0)
            boite((0, h - 0.04, 0.08), (L, 0.32, 0.5), "PierreTaille", biseau=0.04, petite=False)
            boite((0, 0.25, 0.1), (L, 0.9, 0.3), "PierreMur", biseau=0.06, petite=False)
            n = 4
            for i in range(n):
                px = -L / 2 + L * (i + 0.5) / n + random.uniform(-0.5, 0.5)
                hexa([(px - 0.7, -0.3, 1.0), (px + 0.7, -0.3, 1.0), (px + 0.7, -0.3, -0.2), (px - 0.7, -0.3, -0.2),
                      (px - 0.55, h - 0.5, 0.18), (px + 0.55, h - 0.5, 0.18), (px + 0.55, h - 0.5, -0.2), (px - 0.55, h - 0.5, -0.2)],
                     "PierreMur", petite=False, teinte=0.5)
                boite((px, h - 0.44, 0.1), (1.3, 0.16, 0.55), "PierreTaille", biseau=0.03, jeu=0.02, petite=False)
                neige_sur(px - 0.6, px + 0.6, -0.1, 0.34, h - 0.36, 0.1, 0.16)
                solide((px - 0.7, 0, 0), (px + 0.7, h - 0.5, 0.7))
            # De la glace a coulé par une barbacane.
            gx = -L / 2 + L * random.uniform(0.3, 0.7)
            boite((gx, h * 0.62, 0.05), (0.4, 0.25, 0.25), "Noir", petite=False, abri=1)
            for _ in range(9):
                px = gx + random.uniform(-0.22, 0.22)
                cylindre((px, h * 0.55, 0.16), (px, h * 0.55 - random.uniform(0.5, 1.7), 0.12), 0.07, 0.01, "Glace", cotes=6,
                         bouts=False, petite=False)
        # Le garde-corps, en haut.
        a, b = s * (DEMI_ESCALIER + 0.5), s * (BORD + 0.4)
        muret((min(a, b), y1, z - 0.25), (max(a, b), y1, z - 0.25), 1.05, 0.5)


def le_seuil_et_le_dessous(z0, z1, y0, y1):
    """Ce qui bouche les jours d'un escalier : sous les joints des marches, une
    masse de pierre ; en haut, de grandes dalles entre la dernière marche et le
    sol de la terrasse, qui s'arrête un peu avant le mur."""
    etat = random.getstate()    # Un hasard à part : le reste de la ville ne bouge pas.
    d, sens = DEMI_ESCALIER, 1 if z1 > z0 else -1
    hexa([(-d, y0 - 1.2, z0), (d, y0 - 1.2, z0), (d, y1 - 1.2, z1), (-d, y1 - 1.2, z1),
          (-d, y0 - 0.32, z0), (d, y0 - 0.32, z0), (d, y1 - 0.32, z1), (-d, y1 - 0.32, z1)], "Marche", abri=1.0, teinte=0.2)
    boite((0, y1 - 0.72, z1 + 0.33 * sens), (2 * d, 0.8, 0.8), "Marche", abri=1.0, teinte=0.2)
    x = -d
    while x < d - 0.01:
        l = random.uniform(1.2, 2.1)
        if d - (x + l) < 0.7:
            l = d - x
        boite((x + l / 2, y1 - 0.27 + random.uniform(-0.006, 0.006), z1 + 0.33 * sens), (l - 0.012, 0.6, 0.76), "Marche",
              biseau=0.028, jeu=0.006, abri=0.75 * (1 - lisse01(2.0, 4.6, abs(x + l / 2))), fil=(1, 0, 0))
        x += l
    random.setstate(etat)


def escalier(z0, z1, y0, y1):
    """La grande volée de la rue : des blocs taillés, usés au milieu, enneigés
    sur les côtés. Dessous, une rampe invisible : c'est elle qu'on monte."""
    n = round((y1 - y0) / 0.2)
    with rangement("Sol_Escaliers"):
        for i in range(n):
            z, y = z0 + (z1 - z0) * (i + 0.5) / n, y0 + (y1 - y0) * (i + 0.5) / n
            x = -DEMI_ESCALIER
            while x < DEMI_ESCALIER - 0.01:
                l = random.uniform(1.0, 1.9)
                if DEMI_ESCALIER - (x + l) < 0.6:
                    l = DEMI_ESCALIER - x
                m = x + l / 2
                boite((m, y - 0.35 + random.uniform(-0.008, 0.008), z + random.uniform(-0.012, 0.012)),
                      (l - 0.012, 0.7, abs(z1 - z0) / n + 0.05), "Marche", biseau=0.028, jeu=0.006,
                      abri=0.75 * (1 - lisse01(2.0, 4.6, abs(m))), fil=(1, 0, 0))
                x += l
        # La neige entassée le long des deux joues.
        for s in (-1, 1):
            graine = random.uniform(0, 100)

            def talus(u, v, s=s, graine=graine):
                # Contre la joue, un tas lisse ; plus loin, la neige épouse les
                # marches. Une surface toute droite les coupait en pointes.
                rang = min(n - 1, int(v * n + 1e-6))
                dans = min(1.0, max(0.0, v * n - rang))
                marche = y0 + (y1 - y0) * (rang + 0.5) / n
                z = z0 + (z1 - z0) * v
                large = 1.35 + 0.8 * bruit(z * 0.25, graine, 0, 2)
                h = (0.42 + 0.25 * bruit(z * 0.9, graine, 4, 2)) * (1 - u) ** 2.4 + 0.14 * (1 - u) ** 2
                h *= lisse01(0.0, 0.05, v) * lisse01(1.0, 0.95, v)
                epais = 0.07 + 0.05 * bruit(z * 0.8, graine, u * 2.0, 2) - 0.3 * lisse01(0.5, 1.0, u)
                # Elle monte juste avant l'arête suivante, mais seulement là où
                # elle est assez épaisse pour la recouvrir : pas de coin qui dépasse.
                if rang < n - 1:
                    marche += (y1 - y0) / n * lisse01(0.7, 0.96, dans) * lisse01(-0.03, 0.02, epais)
                colle = lisse01(0.0, 0.28, u)
                y = (y0 + (y1 - y0) * v + 0.05) * (1 - colle) + marche * colle + epais
                return (s * (DEMI_ESCALIER + 0.05 - u * large), y + h, z)
            grille(talus, 20, n * 8, "Neige")
        le_seuil_et_le_dessous(z0, z1, y0, y1)
    solide_hexa([(-DEMI_ESCALIER, y0 - 0.5, z0), (DEMI_ESCALIER, y0 - 0.5, z0), (DEMI_ESCALIER, y0 - 0.5, z1),
                 (-DEMI_ESCALIER, y0 - 0.5, z1), (-DEMI_ESCALIER, y0, z0), (DEMI_ESCALIER, y0, z0),
                 (DEMI_ESCALIER, y1, z1), (-DEMI_ESCALIER, y1, z1)])
    # Les joues : un mur en pente, ses dalles de couvrement, un pilier à chaque bout.
    for s in (-1, 1):
        x0, x1 = s * DEMI_ESCALIER, s * (DEMI_ESCALIER + 0.55)
        hexa([(x0, y0 - 0.3, z0), (x1, y0 - 0.3, z0), (x1, y0 - 0.3, z1), (x0, y0 - 0.3, z1),
              (x0, y0 + 0.95, z0), (x1, y0 + 0.95, z0), (x1, y1 + 0.95, z1), (x0, y1 + 0.95, z1)], "PierreMur",
             petite=False, teinte=0.5)
        solide_hexa([(x0, y0 - 0.3, z0), (x1, y0 - 0.3, z0), (x1, y0 - 0.3, z1), (x0, y0 - 0.3, z1),
                     (x0, y0 + 1.25, z0), (x1, y0 + 1.25, z0), (x1, y1 + 1.25, z1), (x0, y1 + 1.25, z1)])
        m = 12
        angle = math.degrees(math.atan2(y1 - y0, abs(z1 - z0)))
        for i in range(m):
            t = (i + 0.5) / m
            boite(((x0 + x1) / 2, y0 + (y1 - y0) * t + 1.02, z0 + (z1 - z0) * t),
                  (0.75, 0.17, math.hypot(y1 - y0, z1 - z0) / m - 0.02), "PierreTaille", rx=angle, biseau=0.035, jeu=0.02,
                  petite=False)

        def cape(u, v, x0=x0, x1=x1):
            t = v
            bord = u <= 0 or u >= 1
            z = z0 + (z1 - z0) * t
            h = -0.02 if bord else 0.09 + 0.06 * bruit(z * 0.9, x0, 0, 2) - 0.12 * max(0, bruit(z * 0.5, x0, 8, 2))
            return (x0 - s * 0.08 + (x1 - x0 + s * 0.16) * u, y0 + (y1 - y0) * t + 1.12 + h, z)
        grille(cape, 5, 44, "Neige", petite=False)
        for z, y, sorte in ((z0 + 0.35, y0, "A"), (z1 - 0.35, y1, "B")):
            xp = (x0 + x1) / 2
            boite((xp, y + 0.8, z), (0.95, 1.9, 0.95), "PierreTaille", biseau=0.05, petite=False)
            boite((xp, y + 1.83, z), (1.2, 0.2, 1.2), "PierreTaille", biseau=0.05, jeu=0.02, petite=False)
            neige_sur(xp - 0.55, xp + 0.55, z - 0.55, z + 0.55, y + 1.93, 0.13, 0.18, creux=0.15)
            lanterne(xp, y + 2.32, z, sorte, 1.5)
            solide((xp - 0.5, y - 0.2, z - 0.5), (xp + 0.5, y + 2.2, z + 0.5))


# --- Les parois de la gorge et les montagnes ----------------------------------

def hauteur_du_monde(x, z):
    """L'altitude du terrain autour de la ville, en tout point."""
    ouest = 14 + 6 * (1 - lisse01(4, 16, z)) + 10 * (1 - lisse01(-44, -32, z))
    est = 12 + 6 * (1 - lisse01(4, 16, z)) + 10 * (1 - lisse01(-44, -32, z))
    base = ouest + (est - ouest) * lisse01(-20, 20, x)
    base += (32 - base) * (1 - lisse01(-66, -58, z))
    h = base + 3.2 * bruit(x / 16, 1, z / 16, 4) + 1.2 * bruit(x / 5, 2, z / 5, 2)
    # Vers le sud, derrière la porte, la vallée descend.
    vallee = lisse01(66, 150, z) * (1 - lisse01(40, 170, abs(x)))
    h += (-26 - h) * vallee
    # Puis les montagnes.
    d = math.hypot(max(abs(x) - 34, 0), max(-z - 92, 0), max(z - 80, 0) * 0.6)
    if d > 0:
        crete = noise.ridged_multi_fractal(Vector((x / 120 + 3.1, 0.3, z / 120 + 1.7)), 0.95, 2.1, 6, 1.0, 2.0)
        h += lisse01(6, 250, d) * (18 + 52 * crete) * (1 - 0.85 * vallee)
    return h


def falaise(nom, chemin, pas=0.8, plateau=True, bas=None, matiere="Roche"):
    """Une paroi qui suit `chemin` (points (x, z)) : la roche est à gauche quand
    on avance. Elle part du sol, penche en arrière par bancs, et finit en haut
    sur un plateau enneigé (la hauteur du monde)."""
    stations = []
    for (xa, za), (xb, zb) in zip(chemin, chemin[1:]):
        L = math.hypot(xb - xa, zb - za)
        n = max(1, round(L / pas))
        direction = ((xb - xa) / L, (zb - za) / L)
        for i in range(n):
            stations.append((xa + (xb - xa) * i / n, za + (zb - za) * i / n, direction))
    stations.append((*chemin[-1], direction))
    # La direction tourne en douceur dans les angles.
    normales = []
    for i in range(len(stations)):
        dx = dz = 0.0
        for j in range(max(0, i - 3), min(len(stations), i + 4)):
            dx, dz = dx + stations[j][2][0], dz + stations[j][2][1]
        l = math.hypot(dx, dz) or 1.0
        normales.append((dz / l, -dx / l))
    rangs = 30
    dehors = (1.0, 2.6, 5.0, 8.5, 13.0, 19.0, 27.0, 38.0) if plateau else (1.5, 4.0)

    def place(u, v):
        i = min(len(stations) - 1, round(u * (len(stations) - 1)))
        x, z, _ = stations[i]
        nx, nz = normales[i]
        y0 = (niveau(z) if bas is None else bas) - 0.8
        ref = niveau(z)
        j = round(v * (rangs + len(dehors)))
        t = min(1.0, j / rangs)
        # Le haut de la paroi, là où elle rejoint le plateau.
        haut = hauteur_du_monde(x + nx * 5, z + nz * 5)
        y = y0 + (haut - y0) * t
        m = y - ref
        # Des bancs de roche : la paroi avance et recule par étages.
        banc = noise.ridged_multi_fractal(Vector((x * 0.07, y * 0.16 + 0.3 * bruit(x * 0.1, 0, z * 0.1, 2), z * 0.07)),
                                          0.9, 2.2, 5, 1.0, 2.0)
        etage = (y * 0.42 + 0.9 * bruit(x * 0.09, 4, z * 0.09, 2)) % 1.0
        recul = 0.16 * m + 0.9 * lisse01(0.0, 0.7, etage) * (1 - lisse01(0.72, 1.0, etage)) - 1.5 * (banc - 0.9) + 1.3 * bruit(x * 0.16, y * 0.13, z * 0.16, 4)
        libre = lisse01(1.5, 6.0, m)                     # au pied : contre le mur invisible
        recul = max(-0.25, min(0.7, recul * 0.4)) * (1 - libre) + max(-0.35, recul) * libre
        if j > rangs:
            d = dehors[j - rangs - 1]
            px, pz = x + nx * (recul + d), z + nz * (recul + d)
            return (px, haut + (hauteur_du_monde(px, pz) - haut) * lisse01(0, 5, d) + 0.25, pz)
        return (x + nx * recul, y, z + nz * recul)
    i = len(stations) // 2
    vers = (-normales[i][0], 0.6, -normales[i][1])
    with rangement(nom):
        grille(place, len(stations) - 1, rangs + len(dehors), matiere, vers=vers, teinte=0.5)


def les_falaises():
    falaise("Falaise_Ouest", [(-64, 66), (-BORD, 66), (-BORD, -64), (-8.2, -64)])
    falaise("Falaise_Est", [(8.2, -64), (BORD, -64), (BORD, -21), (62, -21)])
    falaise("Falaise_Sud", [(62, -13), (BORD, -13), (BORD, 66), (64, 66)])
    falaise("Falaise_Mine", [(-9.6, -64.3), (9.6, -64.3)], bas=23.0)
    # Des éboulis au pied, contre la paroi (jamais sur un passage).
    for _ in range(46):
        s = random.choice((-1, 1))
        z = random.uniform(-62, 57)
        if s > 0 and -23 < z < -11:
            continue
        x = s * (BORD - random.uniform(-0.3, 0.9))
        if any(a - 0.8 < x < c + 0.8 and b - 0.8 < z < d + 0.8 for a, b, c, d in EMPRISES):
            continue
        rocher(x, niveau(z), z, random.uniform(0.35, 1.3), sol=random.random() < 0.7)
    # Les murs invisibles, ceux de la maquette.
    solide((-36, FOND, 10), (-BORD, 14, 62))
    solide((-38, FOND, -38), (-BORD, 20, 10))
    solide((-40, FOND, -84), (-BORD, 30, -38))
    solide((BORD, FOND, 10), (36, 12, 62))
    solide((BORD, FOND, -38), (57, 18, -21))
    solide((BORD, FOND, -13), (57, 18, 10))
    solide((BORD, FOND, -84), (40, 28, -38))
    solide((-BORD, HAUT_MINE, -76), (-6, 32, -64))
    solide((6, HAUT_MINE, -76), (BORD, 32, -64))
    solide((-6, HAUT_MINE + 12, -76), (6, 32, -64))
    solide((-BORD, HAUT_MINE, -84), (BORD, 32, -76))


def les_montagnes():
    def anneau(nom, r0, r1, colonnes, rangs, hauteur):
        def place(u, v):
            a = u * math.tau
            r = r0 + (r1 - r0) * v ** 1.4
            x, z = math.cos(a) * r, -10 + math.sin(a) * r * 1.15
            return (x, hauteur(x, z, v), z)
        with rangement(nom):
            grille(place, colonnes, rangs, "Montagne")

    def proche(x, z, v):
        d = max(abs(x) - 52, -z - 96, z - 74, 0.0)
        return hauteur_du_monde(x, z) - 3.0 * (1 - lisse01(0, 14, d))

    def loin(graine, taille, haut, base):
        def h(x, z, v):
            c = noise.ridged_multi_fractal(Vector((x / taille + graine, graine, z / taille)), 1.05, 2.1, 5, 1.0, 1.6)
            gros = 0.5 + 0.6 * bruit(x / taille / 2.5, graine, z / taille / 2.5, 2)
            # Au sud, la vallée s'ouvre : les sommets y sont plus bas.
            ouvert = lisse01(0.5, 0.95, z / math.hypot(x, z))
            return base + lisse01(0, 0.45, v) * haut * (0.2 + 0.45 * c) * (0.4 + max(0, gros)) * (1 - 0.45 * ouvert)
        return h
    anneau("Lointain_1", 62, 330, 420, 46, proche)
    anneau("Lointain_2", 340, 760, 460, 34, loin(5.3, 300, 250, -40))
    anneau("Lointain_3", 820, 1700, 420, 30, loin(9.1, 620, 430, -90))


def sapin(x, y, z, h):
    """Un sapin de montagne : un tronc, et des branches qui retombent, rangées
    en étages serrés. Chaque branche est un éventail replié en toit."""
    cylindre((x, y - 0.6, z), (x, y + h * 0.9, z), h * 0.022, 0.02, "BoisSombre", cotes=5, bouts=False)
    etages = 13
    points, faces, couleurs = [], [], []
    for k in range(etages):
        t = k / (etages - 1)
        r = h * (0.235 * (1 - t) ** 0.9 + 0.012)
        yk = y + h * (0.12 + 0.84 * t)
        n = 9 if t < 0.6 else 6
        for i in range(n):
            a = math.tau * (i + random.uniform(-0.3, 0.3)) / n + k * 0.9
            rr = r * random.uniform(0.72, 1.18)
            chute = rr * random.uniform(0.35, 0.6)
            large = math.pi / n * random.uniform(1.0, 1.5)
            d = len(points)
            teinte = random.uniform(0.2, 0.9)
            points.append(Vector((x, yk + h * 0.05, z)))                                                     # au tronc
            points.append(Vector((x + math.cos(a) * rr * 0.62, yk - chute * 0.32, z + math.sin(a) * rr * 0.62)))   # l'arête
            points.append(Vector((x + math.cos(a) * rr, yk - chute, z + math.sin(a) * rr)))                    # la pointe
            for s in (-1, 1):
                b = a + s * large
                points.append(Vector((x + math.cos(b) * rr * 0.6, yk - chute * 0.85, z + math.sin(b) * rr * 0.6)))
            couleurs += [(0.9, teinte * 0.4, 0)] + [(0.0, teinte, 0), (0.0, teinte, 0)] + [(0.45, teinte * 0.7, 0)] * 2
            faces += [(d, d + 1, d + 3), (d + 1, d + 2, d + 3), (d, d + 4, d + 1), (d + 1, d + 4, d + 2)]
    piece(points, faces, "Sapin", (0, 1, 0), fermee=False, lisse=True, couleurs=couleurs)


def les_sapins():
    n = 0
    while n < 190:
        x, z = random.uniform(-78, 78), random.uniform(-100, 72)
        if abs(x) < 29.5 and z > -70 or (x > 20 and -26 < z < -8 and x < 62):
            continue
        if abs(x) < 9 and z > -84:         # Rien devant le chevalement.
            continue
        if bruit(x / 14, 6, z / 14, 2) < -0.12:
            continue
        with rangement("Lointain_Sapins_%s" % ("O" if x < 0 else "E")):
            sapin(x, hauteur_du_monde(x, z), z, random.uniform(4.5, 11.5))
        n += 1


# --- La porte de la ville (derrière l'arrivée) --------------------------------

def la_porte():
    with cadre(0, 0, 60, ry=180):
        for s in (-1, 1):
            with cadre(s * 14, 0, 0):
                pan_de_pierre(21, -0.3, 7.2, matiere="PierreMur", e=1.4)
                boite((0, 7.1, 0.05), (21, 0.3, 0.4), "PierreTaille", biseau=0.04, petite=False)
                for i in range(9):
                    boite((-9.5 + i * 2.35, 7.75, -0.3), (1.35, 1.15, 0.7), "PierreMur", biseau=0.05, jeu=0.03, petite=False)
                    neige_sur(-10.15 + i * 2.35, -8.85 + i * 2.35, -0.62, 0.02, 8.31, 0.14, 0.2)
        # Les jambages et le linteau, sans un jour autour des battants.
        for s in (-1, 1):
            boite((s * 3.35, 3.1, -0.35), (0.8, 6.8, 1.3), "PierreMur", petite=False, teinte=0.5)
            for k in range(8):
                boite((s * 3.2, 0.42 + k * 0.78, 0.2), (0.55 if k % 2 else 0.8, 0.75, 0.4), "PierreTaille", biseau=0.04,
                      jeu=0.012, petite=False)
        boite((0, 6.6, -0.35), (7.4, 1.4, 1.3), "PierreMur", petite=False, teinte=0.5)
        boite((0, 3.2, -0.25), (6.4, 6.6, 0.3), "Noir", petite=False, abri=1.0)
        with rangement(abri=0.6):
            n = 26
            for i in range(n):
                boite((-3 + 6 * (i + 0.5) / n, 3, 0.05), (6 / n - 0.012, 6, 0.14), "Bois", fil=(0, 1, 0), petite=False)
            for y in (0.8, 2.6, 4.6):
                for s in (-1, 1):
                    boite((s * 1.5, y, 0.16), (2.8, 0.2, 0.05), "Fer", biseau=0.01, petite=False)
                    for i in range(8):
                        boite((s * (0.3 + i * 0.36), y, 0.2), (0.08, 0.08, 0.06), "Fer", petite=False)
            boite((0, 1.7, 0.3), (5.2, 0.34, 0.26), "BoisSombre", biseau=0.03, petite=False)
        # Le chemin de ronde de bois, au-dessus.
        boite((0, 6.4, 0.3), (7.4, 0.5, 1.2), "BoisSombre", biseau=0.04, petite=False)
        with cadre(0, 0, 0.75):
            pan_de_bois(7.4, 6.6, 8.6, [(-2, 7.4, 0.6, 0.7), (0, 7.4, 0.6, 0.7), (2, 7.4, 0.6, 0.7)])
        with cadre(0, 0, -0.1):
            toit(7.2, 2.2, 8.6, 38, bout=0.1, debord=0.4, neige=0.75)
        for s in (-1, 1):
            with cadre(s * 5.0, 0, 0.6):
                for angle, dx, dz in ((0, 0, 1.55), (90, 1.55, 0), (-90, -1.55, 0), (180, 0, -1.55)):
                    with cadre(dx, 0, dz, ry=angle):
                        trou = [(0, 7.2, 0.5, 1.2)] if angle == 0 else []
                        pan_de_pierre(3.1, -0.3, 10.4, trou, matiere="PierreMur")
                        if trou:
                            fenetre(0, 7.2, 0.5, 1.2, "A" if s > 0 else "B")
                        for c in (-1, 1):
                            chainage(c * 1.55, 0, 10.4, c) if angle in (0, 180) else None
                        boite((0, 10.3, 0.1), (3.5, 0.35, 0.4), "PierreTaille", biseau=0.05, petite=False)
                toit(3.4, 3.4, 10.4, 56, bout=0.3, debord=0.35, fleche=0.03, neige=0.65)
                for angle, dx in ((90, 1.7), (-90, -1.7)):
                    with cadre(dx, 0, 0, ry=angle):
                        pignon(3.4, 10.4, 1.7 * math.tan(math.radians(56)))
                with cadre(0, 0, 1.55):
                    applique(0, 3.1, "A" if s < 0 else "B")
    solide((-36, FOND, 60), (36, 14, 63))
    solide((-3, 0, 59.6), (3, 6, 60))
    for x in (-6.55, 3.45):
        solide((x, 0, 57.85), (x + 3.1, 12, 60))
        EMPRISES.append((x, 57.85, x + 3.1, 60))
    EMPRISES.append((-25, 60, 25, 64))


# --- Les maisons, terrasse par terrasse ----------------------------------------

def terrasse_basse():
    # À l'ouest : une maison haute au pignon sur la rue, sa voisine basse, puis
    # la grande maison commune des mineurs.
    maison(-9.6, 0, 51.1, 90, 5.8, 13.5, 1, "pignon", pente=50, fenetres=("A", "B"), porte_x=-1.5, neige=0.55,
           profondeur_solide=14.4, haut_solide=6)
    maison(-9.0, 0, 45.0, 90, 6.2, 8.6, 0, "long", pente=40, H0=3.0, fenetres=("B", "A", "B"), foyer="B", porte_x=0.0,
           neige=0.75, profondeur_solide=15, haut_solide=6)
    porche(-9.0, 0, 45.0, 90, 2.6)
    maison(-10.0, 0, 33.0, 90, 10.0, 13.5, 0, "pignon", pente=44, H0=3.3, fenetres=("A", "A", "B"), porte_x=0.0,
           neige=0.62, fleche=0.25, profondeur_solide=14, haut_solide=5)
    porche(-10.0, 0, 33.0, 90, 3.6, 2.0, 2.7)
    # L'enseigne : une pioche et une chope de fer.
    with cadre(-10.0, 0, 33.0, ry=90):
        boite((3.0, 3.95, 0.75), (0.1, 0.1, 1.5), "BoisSombre", petite=False)
        boite((3.0, 3.3, 0.95), (0.07, 0.85, 1.0), "Bois", biseau=0.02, fil=(0, 0, 1), petite=False, jeu=0.01)
        for zz in (0.6, 1.3):
            cylindre((3.0, 3.72, zz), (3.0, 3.92, zz), 0.012, 0.012, "Fer", cotes=4)
        for s in (-1, 1):
            poutre((3.0 + s * 0.05, 3.05, 0.7), (3.0 + s * 0.05, 3.5, 1.2), 0.03, 0.06, "Rouille")
            poutre((3.0 + s * 0.055, 3.6, 0.95), (3.0 + s * 0.055, 3.35, 1.35), 0.03, 0.06, "Rouille")
        applique(-3.4, 2.1, "A")
    # À l'est.
    maison(10.0, 0, 52.2, -90, 5.6, 9.0, 1, "pignon", pente=52, fenetres=("B", "A"), foyer="B", porte_x=1.4, neige=0.5,
           profondeur_solide=14, haut_solide=5)
    maison(10.6, 0, 46.7, -90, 5.2, 11.0, 0, "long", pente=36, H0=2.7, fenetres=("A", "B"), porte_x=-1.2, neige=0.8,
           profondeur_solide=13.4, haut_solide=5)
    # Le marchand de potions : une maison large, son étal sous un auvent.
    maison(12.0, 0, 34.0, -90, 12.0, 9.5, 1, "long", pente=43, fenetres=("A", "B"), porte_x=4.4, neige=0.6, H0=3.0,
           profondeur_solide=12, haut_solide=6)
    etal_des_potions()
    # Entre les maisons, des appentis et des murets : pas de trou vers la paroi.
    muret((-24, 0, 40.0), (-11.0, 0, 40.0), 1.7)
    muret((-24, 0, 25.6), (-12, 0, 25.6), 1.2)
    muret((12.6, 0, 42.0), (24, 0, 42.0), 1.5)
    muret((13, 0, 25.6), (24, 0, 25.6), 1.2)
    # La vie d'une ville de mineurs.
    bois_de_chauffe(-9.1, 0, 37.0, 90, 1.7, 1.3)
    bois_de_chauffe(11.9, 0, 28.9, -90, 1.4, 1.0)
    bois_de_chauffe(-8.9, 0, 47.4, 90, 1.1, 1.0)
    tonneau(-9.1, 0, 29.0)
    tonneau(-9.0, 0, 29.75)
    caisse(-8.6, 0, 40.6, 1.0, 0.7, 0.8, 20)
    caisse(-9.5, 0, 41.2, 0.8, 0.6, 0.7, -12, "Charbon")
    tonneau(9.6, 0, 43.2)
    caisse(8.9, 0, 42.6, 0.9, 0.65, 0.7, 40)
    traineau(7.4, 0, 48.6, 12)
    for z, dx in ((27.0, 0), (27.35, 0.05), (27.8, -0.02)):
        pioche(-9.55 + dx, 0, z + 1.2, 90 + 180)
    pelle(9.75, 0, 50.1, 90)
    pioche(9.75, 0, 49.7, 90)
    for x, z, vers, sorte in ((-6.0, 55.0, 90, "A"), (6.2, 43.4, -90, "B"), (-6.4, 39.4, 90, "B"), (6.6, 29.2, -90, "A"),
                              (-6.8, 25.0, 90, "A")):
        reverbere(x, 0, z, vers, sorte)
    brasero(-4.6, 0, 27.4)
    tas(18.0, 0, 18.5, 2.4, 1.3, "Minerai", 60)
    tas(-19.0, 0, 19.0, 2.0, 1.1, "Charbon", 50)
    wagonnet(-13.5, 0, 17.0, 74, None)
    caisse(14.0, 0, 15.5, 1.1, 0.8, 0.9, 12, "Minerai")
    caisse(13.0, 0, 16.6, 0.9, 0.7, 0.8, -20)
    charrette(10.2, 0, 21.8, 64)
    for x, z in ((-22, 22), (21, 23), (22.5, 13.5), (-22.3, 13)):
        rocher(x, 0, z, random.uniform(0.7, 1.4))


def etal_des_potions():
    """Un comptoir garni de fioles, sous un auvent de toile tendu sur poteaux."""
    with cadre(8.7, 0, 34, ry=-90):
        boite((0, 0.95, 0.0), (4.0, 0.09, 0.95), "Bois", biseau=0.02, petite=False, abri=1, fil=(1, 0, 0))
        for i in range(13):
            boite((-1.92 + i * 0.32, 0.46, 0.42), (0.3, 0.92, 0.05), "Bois", petite=False, abri=0.8, fil=(0, 1, 0))
        for s in (-1, 1):
            boite((s * 1.95, 0.46, 0), (0.09, 0.92, 0.85), "Bois", petite=False, abri=0.8)
        for i in range(15):
            x, z = -1.7 + i * 0.24 + random.uniform(-0.05, 0.05), random.uniform(-0.25, 0.28)
            r = random.uniform(0.045, 0.075)
            cylindre((x, 1.0, z), (x, 1.0 + r * 2.2, z), r, r * 0.8, random.choice(("Fiole", "Fiole", "Glace")), cotes=8, abri=1)
            cylindre((x, 1.0 + r * 2.2, z), (x, 1.0 + r * 3.4, z), r * 0.35, r * 0.4, "Corde", cotes=6, abri=1)
        for x in (-1.2, 0.9):
            caisse(x, 0, 1.0, 0.7, 0.42, 0.5, random.uniform(-10, 10))
        solide((-2.0, 0, -0.5), (2.0, 1.1, 0.5))
        for sx in (-1, 1):
            for z, h in ((0.75, 2.45), (-3.0, 3.25)):
                if z < 0:
                    continue
                boite((sx * 2.3, h / 2, z), (0.14, h, 0.14), "BoisSombre", biseau=0.015, petite=False)
                solide((sx * 2.3 - 0.1, 0, z - 0.1), (sx * 2.3 + 0.1, h, z + 0.1))
            boite((sx * 2.3, 2.85, -1.2), (0.12, 0.12, 4.1), "BoisSombre", rx=11, petite=False, abri=1)
        boite((0, 2.42, 0.78), (4.8, 0.12, 0.12), "BoisSombre", petite=False, abri=1)

        def toile(u, v, dy=0.0):
            x, z = -2.5 + 5.0 * u, 1.15 - 4.4 * v
            creux = 0.16 * math.sin(u * math.pi * 3) ** 2 * math.sin(v * math.pi)
            y = 2.42 + 0.86 * v - creux + dy
            if v <= 0.0:
                y -= 0.22 + 0.05 * math.sin(u * 40)
            return (x, y, z + (0.12 if v <= 0 else 0))
        grille(toile, 24, 10, "Tissu", petite=False)
        grille(lambda u, v: toile(u, v, -0.02), 24, 10, "Tissu", vers=(0, -1, 0), petite=False, abri=1)

        def neige_toile(u, v):
            p = toile(0.03 + 0.94 * u, 0.04 + 0.9 * v)
            h = 0.03 + 0.09 * (0.6 + bruit(p[0], 2, p[2], 2)) if 0 < u < 1 and 0 < v < 1 else -0.03
            return (p[0], p[1] + h, p[2])
        grille(neige_toile, 24, 10, "Neige", petite=False)
        lanterne(1.6, 2.0, 0.6, "A", 1.1)
        cylindre((1.6, 2.35, 0.6), (1.6, 2.6, 0.6), 0.012, 0.012, "Fer", cotes=4)


def traineau(x, y, z, ry):
    with cadre(x, y, z, ry=ry):
        for s in (-1, 1):
            boite((s * 0.38, 0.09, 0), (0.07, 0.14, 1.9), "BoisSombre", biseau=0.015, petite=False)
            poutre((s * 0.38, 0.1, 0.92), (s * 0.38, 0.45, 1.25), 0.07, 0.12, petite=False)
            for zz in (-0.6, 0.0, 0.6):
                boite((s * 0.38, 0.23, zz), (0.06, 0.2, 0.08), "BoisSombre", petite=False)
        for i in range(8):
            boite((0, 0.35, -0.8 + i * 0.23), (0.95, 0.04, 0.2), "Bois", petite=False)
        for i, (dx, dz) in enumerate(((-0.2, -0.4), (0.18, -0.3), (0.0, 0.3))):
            caillou((dx, 0.55, dz), (0.26, 0.2, 0.32), "Corde", bosses=0.12, finesse=1, lisse=True, petite=False)
        solide((-0.5, 0, -1.0), (0.5, 0.6, 1.2))


def charrette(x, y, z, ry):
    with cadre(x, y, z, ry=ry):
        for i in range(6):
            boite((-0.62 + i * 0.25, 0.86, 0), (0.24, 0.05, 2.3), "Bois", petite=False)
        for s in (-1, 1):
            boite((s * 0.74, 1.08, 0), (0.05, 0.4, 2.3), "Bois", petite=False)
            boite((s * 0.5, 0.74, 0.5), (0.1, 0.12, 3.9), "BoisSombre", biseau=0.015, petite=False)
            c = Vector((s * 0.95, 0.62, -0.25))
            n = 16
            for i in range(n):
                a, b = math.tau * i / n, math.tau * (i + 1) / n
                poutre(c + Vector((0, math.cos(a), math.sin(a))) * 0.6, c + Vector((0, math.cos(b), math.sin(b))) * 0.6,
                       0.09, 0.09, "BoisSombre", haut=(1, 0, 0), petite=False, biseau=0.0)
            for i in range(4):
                a = math.pi * i / 4
                d = Vector((0, math.cos(a), math.sin(a))) * 0.57
                poutre(c - d, c + d, 0.05, 0.06, "Bois", petite=False, haut=(1, 0, 0), biseau=0.0)
            cylindre(c - Vector((0.1, 0, 0)), c + Vector((0.1, 0, 0)), 0.1, 0.1, "Fer", cotes=8, petite=False)
        cylindre((-0.95, 0.62, -0.25), (0.95, 0.62, -0.25), 0.05, 0.05, "BoisSombre", cotes=6, petite=False)
        boite((0, 0.35, 1.6), (0.1, 0.72, 0.1), "BoisSombre", petite=False)
        tas(0, 0.9, -0.3, 0.72, 0.5, "Charbon", 34, au_sol=False)
        boite((0, 0.98, 0), (1.4, 0.2, 2.2), "Charbon", petite=False)
        solide((-0.9, 0, -1.3), (0.9, 1.3, 1.5))


def terrasse_de_la_forge():
    y = HAUT_FORGE
    maison(12.0, y, 2.7, -90, 6.6, 10.0, 1, "long", pente=44, fenetres=("A", "B"), porte_x=-1.9, neige=0.6,
           profondeur_solide=12, haut_solide=6)
    maison(12.6, y, -3.4, -90, 5.0, 11.0, 0, "pignon", pente=46, H0=3.0, fenetres=("B",), foyer="B", porte_x=-1.2,
           neige=0.7, profondeur_solide=11.4, haut_solide=6)
    # Le dortoir des mineurs : long, bas, plein de petites fenêtres.
    maison(11.0, y, -29.5, -90, 11.0, 9.0, 1, "long", pente=38, H0=2.7, HE=2.3, fenetres=("B", "A", "B"), porte_x=0.0,
           neige=0.7, fleche=0.22, profondeur_solide=13, haut_solide=5)
    porche(11.0, y, -29.5, -90, 2.8, 1.6, 2.4)
    le_puits(8.5, y, -10.0)
    muret((15, y, -8.2), (24, y, -8.2), 1.2)
    muret((14.5, y, -22.6), (24, y, -22.6), 1.2)
    bois_de_chauffe(10.9, y, -33.6, -90, 1.6, 1.3)
    bois_de_chauffe(12.5, y, -5.3, -90, 0.9, 1.0)
    tonneau(10.4, y, -25.0)
    tonneau(11.2, y, 6.9)
    caisse(10.7, y, 7.6, 1.0, 0.7, 0.8, 15)
    caisse(-10.5, y, 5.0, 1.0, 0.75, 0.8, 8, "Charbon")
    caisse(-9.4, y, 4.6, 0.8, 0.6, 0.7, -25, "Minerai")
    tas(-16, y, 5.4, 2.1, 1.35, "Charbon", 60)
    tas(-20.6, y, 6.0, 1.7, 1.1, "Minerai", 46)
    tas(-17.5, y, -26.5, 2.8, 1.7, "Minerai", 80)
    tas(-13.0, y, -30.0, 1.7, 1.0, "Minerai", 44)
    wagonnet(-10.3, y, -27.4, 18, "Minerai")
    wagonnet(-13.4, y, -34.0, 70, None, renverse=True)
    charrette(-9.5, y, -23.2, -72)
    for x, z in ((-22.4, -23), (-21.5, -34.5), (-22.7, 8), (22.4, -11)):
        rocher(x, y, z, random.uniform(0.8, 1.5))
    for x, z, vers, sorte in ((5.9, 6.4, -90, "A"), (-6.0, 7.2, 90, "B"), (6.2, -13.4, -90, "A"), (6.4, -22.0, -90, "B"),
                              (-6.2, -22.6, 90, "A"), (17.5, -20.0, 0, "B")):
        reverbere(x, y, z, vers, sorte)
    # La route du fort, barrée.
    with cadre(33.3, y, -17, ry=-90):
        for i in range(17):
            px = -4.0 + 8.0 * i / 16
            h = random.uniform(4.0, 4.9)
            cylindre((px, -0.2, random.uniform(-0.05, 0.05)), (px + random.uniform(-0.08, 0.08), h, 0), 0.24, 0.21, "Bois", cotes=9,
                     tordu=0.08, petite=False, bouts=False)
            cylindre((px, h, 0), (px, h + 0.45, 0), 0.21, 0.02, "Bois", cotes=9, petite=False, bouts=False)
        for yy in (1.3, 3.3):
            boite((0, yy, 0.32), (8.4, 0.34, 0.24), "BoisSombre", biseau=0.03, jeu=0.02, petite=False)
        poutre((-3.8, 0.4, 0.5), (3.8, 4.0, 0.5), 0.3, 0.18, petite=False)
        poutre((3.8, 0.4, 0.56), (-3.8, 4.0, 0.56), 0.3, 0.18, petite=False)
        boite((0, 2.35, 0.72), (2.2, 0.9, 0.08), "Bois", rz=-3, biseau=0.02, petite=False)
        for s in (-1, 1):
            boite((s * 0.7, 2.35, 0.78), (0.09, 0.8, 0.04), "Rouille", rz=-3, petite=False)
        # Des pieux couchés, pointés vers la rue.
        for px in (-3.1, -1.2, 1.1, 3.0):
            poutre((px, 0.0, 0.7), (px + random.uniform(-0.2, 0.2), 1.35, 2.0), 0.16, 0.16, "Bois", petite=False)
        solide((-4, 0, -0.5), (4, 5, 0.5))
        for px in (-3.1, 3.0):
            solide((px - 0.3, 0, 0.5), (px + 0.3, 1.2, 1.7))
    for _ in range(26):
        rocher(random.uniform(35, 50), y, random.uniform(-20.5, -13.5), random.uniform(0.4, 1.7), sol=False)
    tonneau(29.8, y, -20.2)
    caisse(30.6, y, -14.0, 1.0, 0.7, 0.8, 30)


def le_puits(x, y, z):
    n = 14
    for k in range(3):
        for i in range(n):
            a = math.tau * (i + 0.5 * (k % 2)) / n
            boite((x + math.cos(a) * 1.12, y + 0.13 + k * 0.28, z + math.sin(a) * 1.12), (0.36, 0.27, 0.5), "PierreTaille",
                  ry=-math.degrees(a), biseau=0.035, jeu=0.015, petite=False)
    for i in range(n):
        a = math.tau * i / n
        boite((x + math.cos(a) * 1.12, y + 0.91, z + math.sin(a) * 1.12), (0.5, 0.12, 0.56), "PierreTaille",
              ry=-math.degrees(a), biseau=0.03, jeu=0.02, petite=False)
    cylindre((x, y + 0.3, z), (x, y + 0.34, z), 0.95, 0.95, "Noir", cotes=14, petite=False, abri=1)
    solide((x - 1.15, y, z - 1.15), (x + 1.15, y + 1.0, z + 1.15))
    EMPRISES.append((x - 1.1, z - 1.1, x + 1.1, z + 1.1))
    with cadre(x, y, z, ry=90):
        for s in (-1, 1):
            boite((s * 1.2, 1.5, 0), (0.18, 3.0, 0.18), "BoisSombre", biseau=0.02, petite=False)
            poutre((s * 1.2, 2.2, 0), (s * 0.7, 2.85, 0), 0.1, 0.1)
        cylindre((-1.3, 1.95, 0), (1.45, 1.95, 0), 0.11, 0.11, "Bois", cotes=9, petite=False)
        cylindre((-0.35, 1.95, 0), (0.35, 1.95, 0), 0.16, 0.16, "Corde", cotes=9, petite=False)
        cylindre((0, 1.9, 0.14), (0, 1.12, 0.14), 0.014, 0.014, "Corde", cotes=4, petite=False)
        cylindre((0, 0.95, 0.14), (0, 1.2, 0.14), 0.12, 0.16, "Bois", cotes=9, petite=False)
        toit(2.5, 2.1, 2.9, 40, bout=0.2, debord=0.3, fleche=0.02, neige=0.8)


# --- La grande forge ----------------------------------------------------------

def la_forge():
    y = HAUT_FORGE
    x0, x1, z0, z1, h = -24.0, -8.0, -20.0, 2.0, 8.0
    EMPRISES.append((x0, z1 - 1, x1, z1))
    EMPRISES.append((x0, z0, x1, z0 + 1))
    # Les murs du fond et des côtés (dehors et dedans).
    for z, angle in ((z1, 0), (z0, 180)):
        with cadre((x0 + x1) / 2, y, z, ry=angle):
            pan_de_pierre(16, -0.3, h, [(-3.6, 3.4, 1.3, 2.6), (1.0, 3.4, 1.3, 2.6)], matiere="PierreMur", e=1.0)
            for fx in (-3.6, 1.0):
                fenetre(fx, 3.4, 1.3, 2.6, "B")
            chainage(8 if angle == 0 else -8, 0, h, 1 if angle == 0 else -1)
            for px in (-6.4, -1.3, 4.2):
                hexa([(px - 0.6, -0.3, 0.9), (px + 0.6, -0.3, 0.9), (px + 0.6, -0.3, -0.1), (px - 0.6, -0.3, -0.1),
                      (px - 0.5, h - 1.6, 0.1), (px + 0.5, h - 1.6, 0.1), (px + 0.5, h - 1.6, -0.1), (px - 0.5, h - 1.6, -0.1)],
                     "PierreMur", petite=False, teinte=0.5)
                solide((px - 0.6, 0, 0), (px + 0.6, 4, 0.7))
        with rangement(abri=1.0):
            with cadre((x0 + x1) / 2, y, z + (-1 if angle == 0 else 1), ry=angle + 180):
                pan_de_pierre(16, -0.1, h, matiere="PierreMur", e=0.2)
    with rangement(abri=1.0):
        with cadre(-22, y, (z0 + z1) / 2, ry=90):
            pan_de_pierre(20, -0.1, h, matiere="PierreMur", e=1.0)
    solide((-24, y, -20), (-22, y + 8, 2))
    solide((-22, y, 1), (-8, y + 8, 2))
    solide((-22, y, -20), (-8, y + 8, -19))
    # La façade : trois grandes arches entre deux piliers.
    with cadre(x1, y, (z0 + z1) / 2, ry=90):
        # Dans ce repère, x = -(z + 9) : les piliers sont à z = -13,3 et -5,7.
        piliers = [(-11.0, 1.0), (-3.3, 1.0), (4.3, 1.0), (10.9, 1.0)]
        for px, l in piliers:
            boite((px, 2.35, -0.5), (l, 5.3, 1.0), "PierreMur", petite=False, teinte=0.5)
            boite((px, 0.3, -0.5), (l + 0.35, 0.9, 1.35), "PierreTaille", biseau=0.05, jeu=0.015, petite=False)
            boite((px, 4.75, -0.5), (l + 0.35, 0.35, 1.35), "PierreTaille", biseau=0.05, jeu=0.015, petite=False)
            for k in range(10):
                boite((px + random.choice((-1, 1)) * (l / 2 - 0.18), 0.95 + k * 0.38, 0.0), (random.uniform(0.35, 0.6), 0.36, 0.12),
                      "PierreTaille", biseau=0.03, petite=False)
        for (pa, la), (pb, lb) in zip(piliers, piliers[1:]):
            a, b = pa + la / 2, pb - lb / 2
            milieu, demi = (a + b) / 2, (b - a) / 2
            fleche_arc, naissance = 1.9, 4.9
            n = 15
            for i in range(n):
                ua, ub = -1 + 2 * i / n, -1 + 2 * (i + 1) / n
                ya = naissance + fleche_arc * math.sqrt(max(0, 1 - ua * ua))
                yb = naissance + fleche_arc * math.sqrt(max(0, 1 - ub * ub))
                xa, xb = milieu + ua * demi, milieu + ub * demi
                hexa([(xa, ya, -1), (xb, yb, -1), (xb, yb, 0), (xa, ya, 0), (xa, h, -1), (xb, h, -1), (xb, h, 0), (xa, h, 0)],
                     "PierreMur", petite=False, teinte=0.5)
            m = 15
            for i in range(m):
                t = math.pi * (i + 0.5) / m
                ux, uy = math.cos(t) * demi, math.sin(t) * fleche_arc
                angle = math.degrees(math.atan2(math.cos(t) * fleche_arc, -math.sin(t) * demi))
                norme = Vector((math.cos(t) * fleche_arc, math.sin(t) * demi)).normalized()
                # La longueur du voussoir suit l'ellipse.
                l = math.hypot(math.sin(t) * demi, math.cos(t) * fleche_arc) * math.pi / m
                boite((milieu + ux + norme.x * 0.2, naissance + uy + norme.y * 0.2, -0.48), (l * 0.97, 0.55, 1.2), "PierreTaille",
                      rz=angle, biseau=0.035, jeu=0.012, petite=False)
        boite((0, h - 0.05, 0.02), (22.2, 0.35, 0.4), "PierreTaille", biseau=0.04, petite=False)
        for px in (-3.3, 4.3):
            with cadre(0, 0, 0.18):
                applique(px, 3.0, "A" if px < 0 else "B")
        # L'enseigne : une enclume de fer sur un grand panneau.
        with cadre(0.5, 0, 0.12):
            boite((0, 7.45, 0.06), (3.4, 0.85, 0.12), "Bois", biseau=0.03, petite=False, fil=(1, 0, 0))
            boite((0, 7.42, 0.16), (0.9, 0.16, 0.08), "Rouille", petite=False)
            boite((0, 7.28, 0.16), (0.4, 0.2, 0.08), "Rouille", petite=False)
            boite((0.55, 7.46, 0.16), (0.4, 0.08, 0.06), "Rouille", petite=False)
            for s in (-1, 1):
                poutre((s * 1.0 - 0.25, 7.2, 0.15), (s * 1.0 + 0.25, 7.65, 0.15), 0.05, 0.06, "Rouille", petite=False)
                boite((s * 1.0 + 0.2, 7.62, 0.16), (0.28, 0.16, 0.08), "Rouille", rz=45, petite=False)
    for z in (-13.3, -5.7):
        solide((-9, y, z - 0.5), (-8, y + 8, z + 0.5))
    # La charpente : quatre fermes.
    with rangement(abri=1.0):
        for z in (-17.5, -12.8, -6.2, -0.8):
            boite((-15.5, y + h - 0.15, z), (14.4, 0.42, 0.36), "BoisSombre", biseau=0.03, petite=False)
            for s in (-1, 1):
                poutre((-15.5 + s * 7.2, y + h, z), (-15.5, y + h + 5.3, z), 0.32, 0.34, petite=False)
                poutre((-15.5 + s * 3.6, y + h + 0.1, z), (-15.5, y + h + 2.6, z), 0.24, 0.24, petite=False)
            boite((-15.5, y + h + 2.5, z), (0.34, 5.0, 0.34), "BoisSombre", biseau=0.03, petite=False)
    with cadre(-15.75, y, -9.0, ry=90):
        H = toit(22.2, 16.6, h, 33, bout=0.4, debord=0.55, fleche=0.18, neige=0.45, sans_neige=[(0.5, -4.3, 5.0), (-7.5, -4.6, 2.4)])
        # Le lanterneau : la fumée et la lueur sortent par là.
        for s in (-1, 1):
            for i in range(9):
                boite((-4.0 + i, h + H + 0.3, s * 0.75), (0.16, 1.3, 0.16), "BoisSombre", petite=False, abri=1)
            boite((0, h + H + 0.95, s * 0.75), (8.6, 0.18, 0.2), "BoisSombre", petite=False, abri=1)
            boite((0, h + H + 0.35, s * 0.55), (8.2, 0.9, 0.05), "FenetreB", petite=False, abri=1)
        toit(8.6, 1.9, h + H + 1.0, 33, bout=0.2, debord=0.4, fleche=0.03, neige=0.4, glace=False)
    for z, angle in ((z1, 0), (z0, 180)):
        with cadre(-15.75, y, z, ry=angle):
            pignon(16.6, h, 8.3 * math.tan(math.radians(33)), "B")
    # Le four, sa hotte et la grande cheminée.
    with rangement(abri=1.0):
        boite((-20.0, y + 0.55, -9.5), (4.0, 1.3, 6.0), "PierreMur", petite=False, teinte=0.5)
        for s in (-1, 1):
            boite((-20.0, y + 2.6, -9.5 + s * 2.45), (4.0, 3.8, 1.1), "PierreMur", petite=False, teinte=0.5)
            for k in range(8):
                boite((-18.0, y + 0.3 + k * 0.5, -9.5 + s * 2.05), (0.3, 0.47, 0.55 if k % 2 else 0.8), "PierreTaille", biseau=0.03,
                      petite=False)
        boite((-21.6, y + 2.6, -9.5), (0.8, 3.8, 4.0), "Charbon", petite=False)
        for i in range(9):
            t = math.pi * (i + 0.5) / 9
            boite((-18.0, y + 2.75 + math.sin(t) * 1.15, -9.5 + math.cos(t) * 1.9), (0.42, 0.5, 0.62), "PierreTaille",
                  rx=-math.degrees(math.atan2(math.sin(t), math.cos(t))) + 90, biseau=0.03, petite=False)
        for i in range(12):
            u = -1 + 2 * (i + 0.5) / 12
            bas = y + 2.75 + 1.15 * math.sqrt(1 - u * u)
            boite((-18.6, (bas + y + 4.6) / 2, -9.5 + u * 1.9), (1.2, y + 4.6 - bas, 0.34), "PierreMur", petite=False, teinte=0.5)
        hexa([(-22, y + 4.5, -12.5), (-17.7, y + 4.5, -12.5), (-17.7, y + 4.5, -6.5), (-22, y + 4.5, -6.5),
              (-22, y + 8.2, -11.5), (-18, y + 8.2, -11.5), (-18, y + 8.2, -7.5), (-22, y + 8.2, -7.5)], "PierreMur", petite=False,
             teinte=0.5)
        boite((-17.75, y + 4.5, -9.5), (0.5, 0.35, 6.3), "PierreTaille", biseau=0.04, petite=False)
        # Le lit de braise.
        boite((-19.6, y + 1.23, -9.5), (2.9, 0.12, 3.7), "Braise", petite=False)
        for _ in range(60):
            t = random.uniform(0.08, 0.2)
            caillou((random.uniform(-20.9, -18.3), y + 1.3, random.uniform(-11.2, -7.8)), (t, t * 0.8, t),
                    random.choice(("Braise", "Charbon", "Charbon")), finesse=0, petite=True)
        marqueur("ForgeFeu", -19.4, y + 1.5, -9.5)
        # Le soufflet, à gauche du four.
        with cadre(-19.6, y, -15.2, ry=0):
            boite((0, 0.45, 0), (0.5, 0.9, 2.2), "BoisSombre", biseau=0.03, petite=False)
            for k, incline in ((0, 0), (1, 14)):
                boite((0, 1.05 + k * 0.42, -0.1), (1.35, 0.09, 2.3), "Bois", rx=incline, biseau=0.02, petite=False)
            for i in range(5):
                boite((0, 1.12 + i * 0.075, -0.15 - i * 0.02), (1.2 - 0.06 * (i % 2), 0.06, 2.0), "Corde", rx=incline * i / 5,
                      petite=False)
            cylindre((0, 1.1, 1.1), (0.0, 1.35, 2.3), 0.16, 0.08, "Rouille", cotes=8, petite=False)
            solide((-0.7, 0, -1.3), (0.7, 1.7, 1.3))
    solide((-22, y, -12.5), (-18, y + 4.5, -6.5))
    with cadre(-20, y, -9.5):
        for k in range(6):
            r = 2.0 - k * 0.09
            boite((0, 8.2 + k * 1.95, 0), (2 * r, 2.0, 2 * r), "PierreMur", petite=False, teinte=0.5)
            if k in (2, 4):
                boite((0, 8.2 + k * 1.95 + 0.95, 0), (2 * r + 0.12, 0.2, 2 * r + 0.12), "Rouille", petite=False)
        boite((0, 19.2, 0), (3.7, 0.5, 3.7), "PierreTaille", biseau=0.08, petite=False)
        boite((0, 19.7, 0), (3.2, 0.7, 3.2), "PierreMur", biseau=0.06, petite=False)
        boite((0, 20.06, 0), (2.0, 0.05, 2.0), "Noir", petite=False, abri=1)
        marqueur("ForgeCheminee_", 0, 20.1, 0)
    with cadre(-20.2, y, -1.5):
        boite((0, 11.4, 0), (1.7, 7.0, 1.7), "PierreMur", petite=False, teinte=0.5)
        boite((0, 14.95, 0), (2.1, 0.35, 2.1), "PierreTaille", biseau=0.05, petite=False)
        cylindre((0, 15.1, 0), (0, 16.2, 0), 0.5, 0.45, "Rouille", cotes=10, petite=False)
        marqueur("ForgeCheminee_", 0, 16.3, 0)
    interieur_de_la_forge(y)


def enclume(x, y, z, ry=0.0):
    with cadre(x, y, z, ry=ry):
        cylindre((0, 0, 0), (0, 0.5, 0), 0.34, 0.31, "BoisSombre", cotes=12, petite=False)
        boite((0, 0.58, 0), (0.42, 0.16, 0.3), "Fer", biseau=0.03, petite=False)
        boite((0, 0.7, 0), (0.24, 0.14, 0.18), "Fer", biseau=0.02, petite=False)
        boite((0, 0.83, 0), (0.62, 0.15, 0.24), "Fer", biseau=0.025, petite=False)
        cylindre((-0.3, 0.84, 0), (-0.62, 0.88, 0), 0.09, 0.015, "Fer", cotes=8, petite=False)
        marqueur("Enclume", 0, 0.905, 0)
        solide((-0.4, 0, -0.35), (0.4, 0.9, 0.35))


def interieur_de_la_forge(y):
    with rangement(abri=1.0):
        # Une seule lanterne : assez pour voir le forgeron quand le feu est mort.
        cylindre((-12.6, y + 7.7, -12.8), (-12.6, y + 3.4, -12.8), 0.012, 0.012, "Fer", cotes=4, petite=False)
        lanterne(-12.6, y + 2.95, -12.8, "A", 1.3)
        enclume(-14.0, y, -9.4, 90)
        # Le bac de trempe.
        boite((-14.6, y + 0.35, -12.4), (0.9, 0.7, 2.0), "Bois", biseau=0.03, petite=False)
        boite((-14.6, y + 0.66, -12.4), (0.72, 0.05, 1.8), "Noir", petite=False)
        for dz in (-0.7, 0.7):
            boite((-14.6, y + 0.35, -12.4 + dz), (0.96, 0.1, 0.08), "Rouille", petite=False)
        solide((-15.05, y, -13.4), (-14.15, y + 0.7, -11.4))
        # Deux râteliers : lames, haches, lances contre le mur sud ; outils au nord.
        for z, angle, n in ((0.95, 180, 9), (-18.95, 0, 9)):
            with cadre(-14.0, y, z, ry=angle):
                for yy in (0.6, 1.75):
                    boite((0, yy, 0.12), (4.2, 0.12, 0.14), "BoisSombre", petite=False)
                for i in range(n):
                    px = -1.9 + i * 0.47
                    if i % 3 == 0:
                        cylindre((px, 0.1, 0.22), (px, 2.5, 0.14), 0.02, 0.02, "Bois", cotes=6, petite=False)
                        boite((px, 2.62, 0.13), (0.07, 0.34, 0.02), "Fer", biseau=0.008, petite=False)
                    elif i % 3 == 1:
                        boite((px, 1.25, 0.2), (0.07, 1.0, 0.02), "Fer", petite=False)
                        boite((px, 0.72, 0.2), (0.26, 0.04, 0.04), "Rouille", petite=False)
                        cylindre((px, 0.5, 0.2), (px, 0.72, 0.2), 0.02, 0.02, "BoisSombre", cotes=6)
                    else:
                        cylindre((px, 0.4, 0.22), (px, 1.6, 0.16), 0.022, 0.022, "Bois", cotes=6, petite=False)
                        boite((px + 0.08, 1.5, 0.17), (0.26, 0.24, 0.03), "Fer", biseau=0.01, petite=False)
                solide((-2.2, 0, 0), (2.2, 2, 0.3))
        # L'établi, des lingots, des pinces ; la meule.
        with cadre(-11.8, y, -16.2, ry=90):
            boite((0, 0.86, 0), (2.4, 0.1, 0.85), "Bois", biseau=0.02, petite=False)
            for s in (-1, 1):
                for t in (-1, 1):
                    boite((s * 1.05, 0.42, t * 0.32), (0.12, 0.84, 0.12), "BoisSombre", petite=False)
            for i in range(7):
                boite((-0.8 + (i % 4) * 0.17, 0.95 + (i // 4) * 0.08, -0.1), (0.13, 0.08, 0.4), "Fer", biseau=0.015)
            poutre((0.2, 0.93, 0.2), (0.8, 0.93, -0.05), 0.03, 0.03, "Fer")
            poutre((0.25, 0.93, 0.1), (0.85, 0.93, 0.05), 0.03, 0.03, "Fer")
            solide((-1.2, 0, -0.45), (1.2, 0.95, 0.45))
        with cadre(-11.5, y, -2.4, ry=20):
            cylindre((-0.09, 0.75, 0), (0.09, 0.75, 0), 0.45, 0.45, "PierreTaille", cotes=18, petite=False, lisse=False)
            for s in (-1, 1):
                for t in (-1, 1):
                    poutre((s * 0.22, 0, t * 0.4), (s * 0.18, 0.78, 0), 0.08, 0.08, petite=False)
            cylindre((-0.4, 0.75, 0), (0.45, 0.75, 0), 0.03, 0.03, "Fer", cotes=6, petite=False)
            solide((-0.4, 0, -0.5), (0.4, 1.2, 0.5))
        tas(-20.2, y, -4.0, 1.5, 1.1, "Charbon", 55)
        tonneau(-17.0, y, 0.2, neige=False)
        tonneau(-17.8, y, 0.1, neige=False)
        caisse(-10.4, y, -18.0, 1.0, 0.7, 0.8, 10, "Minerai")
        # Des chaînes et leur crochet, pendus à la charpente.
        for px, pz, l in ((-13.0, -12.8, 3.4), (-16.0, -6.2, 2.6), (-12.0, -6.2, 4.2)):
            for i in range(int(l / 0.14)):
                boite((px, y + 7.6 - i * 0.14, pz), (0.09, 0.15, 0.025), "Rouille", ry=90 * (i % 2), petite=False)


# --- L'entrée de la mine -------------------------------------------------------

def la_mine():
    y = HAUT_MINE
    # L'entrepôt : une grange haute, ses grandes portes, son palan.
    entrepot(-11.0, y, -51.0)
    maison_des_treuils(12.0, y, -50.5)
    # Deux massifs de pierre tiennent la charpente.
    for s in (-1, 1):
        with cadre(s * 8.35, y, -63.3):
            for k, (l, h0, h1) in enumerate(((2.9, -0.3, 1.2), (2.3, 1.2, 9.6))):
                boite((0, (h0 + h1) / 2, 0), (l, h1 - h0, l), "PierreMur", biseau=0.06, petite=False, teinte=0.5)
            for k in range(20):
                boite((-s * 1.0 * (1 if k % 2 else -1), 1.5 + (k // 2) * 0.8, 1.05), (0.75 if (k // 2) % 2 else 0.5, 0.74, 0.35),
                      "PierreTaille", biseau=0.04, jeu=0.015, petite=False)
            boite((0, 9.8, 0), (2.9, 0.5, 2.9), "PierreTaille", biseau=0.07, petite=False)
            neige_sur(-1.35, 1.35, -1.35, 1.35, 10.05, 0.28, 0.25)
            solide((-1.45, 0, -1.45), (1.45, 10, 1.45))
            # Une grande lanterne de fer sur chaque massif.
            boite((0, 7.9, 1.6), (0.12, 0.12, 1.4), "Fer", petite=False)
            cylindre((0, 7.85, 2.1), (0, 7.45, 2.1), 0.025, 0.025, "Fer", cotes=5, petite=False)
            lanterne(0, 6.8, 2.1, "A", 2.6)
        EMPRISES.append((s * 8.35 - 1.3, -64.6, s * 8.35 + 1.3, -62.0))
        # Les montants, doubles, cerclés de fer.
        for dx, dz, ep in ((6.6, -63.6, 1.2), (6.35, -66.6, 0.8), (6.35, -73.0, 0.8)):
            boite((s * dx, y + 6.4, dz), (ep, 12.8, ep), "BoisSombre", biseau=0.07, jeu=0.03, petite=False,
                  abri=0.0 if ep > 1 else 1.0)
            for yy in (1.0, 5.0, 9.5):
                boite((s * dx, y + yy, dz), (ep + 0.07, 0.24, ep + 0.07), "Rouille", biseau=0.015, petite=False)
        poutre((s * 6.2, y + 8.6, -63.5), (s * 2.6, y + 12.6, -63.5), 0.7, 0.7, petite=False, biseau=0.05)
        solide((s * 6.6 - 0.6, y, -64.2), (s * 6.6 + 0.6, y + 12.8, -63.0))
        # Les grandes portes de bois, entrouvertes sur le portail.
        with rangement(abri=0.9):
            with cadre(s * 4.0, y, -70):
                for i in range(12):
                    boite((-1.95 + 3.9 * (i + 0.5) / 12, 5.9, random.uniform(-0.02, 0.02)), (0.31, 11.8, 0.3), "Bois", fil=(0, 1, 0),
                          petite=False)
                for yy in (0.9, 4.2, 7.5, 10.8):
                    boite((0, yy, 0.2), (3.9, 0.36, 0.1), "Rouille", biseau=0.015, petite=False)
                    for i in range(7):
                        boite((-1.7 + i * 0.57, yy, 0.27), (0.13, 0.13, 0.08), "Fer", petite=False)
                poutre((-1.8, 1.2, 0.24), (1.8, 7.2, 0.24), 0.32, 0.16, petite=False)
                solide((-2.0, 0, -0.5), (2.0, 12, 0.5))
    # La grande poutre, ses coins, sa bannière de fer.
    boite((0, y + 13.5, -63.6), (16.4, 1.4, 1.3), "BoisSombre", biseau=0.09, jeu=0.04, petite=False)
    boite((0, y + 12.4, -66.6), (13.4, 0.8, 0.8), "BoisSombre", biseau=0.05, petite=False, abri=1)
    boite((0, y + 12.4, -73.0), (13.4, 0.8, 0.8), "BoisSombre", biseau=0.05, petite=False, abri=1)
    for x in (-7.2, -3.6, 0, 3.6, 7.2):
        boite((x, y + 13.5, -63.6), (0.35, 1.5, 1.4), "Rouille", biseau=0.02, petite=False)
        boite((x * 1.03, y + 14.5, -64.4), (0.55, 0.55, 3.0), "BoisSombre", biseau=0.05, petite=False)
    neige_sur(-8.1, 8.1, -64.2, -63.0, y + 14.2, 0.35, 0.3)
    glacons((-8, y + 12.85, -63.0), (8, y + 12.85, -63.0), 3.0, 0.9)
    # L'enseigne : deux pioches croisées, forgées.
    with cadre(0, y + 11.7, -62.85):
        for s in (-1, 1):
            poutre((-s * 1.1, -1.2, 0), (s * 0.95, 1.0, 0.0), 0.14, 0.1, "Rouille", petite=False)
            with cadre(s * 0.95, 1.0, 0, rz=-s * 43):
                for t in (-1, 1):
                    poutre((0, 0.12, 0), (t * 0.75, -0.22, 0), 0.1, 0.13, "Fer", petite=False, haut=(0, 0, 1))
        cylindre((0, 0, 0.02), (0, 0, 0.1), 0.24, 0.24, "Fer", cotes=12, petite=False)
        for s in (-1, 1):
            cylindre((s * 0.9, 1.1, 0), (s * 0.9, 2.0, 0), 0.03, 0.03, "Fer", cotes=5, petite=False)
    # Le tunnel : roche, planches du plafond, et tout au fond, une lueur du Néant.
    with rangement(abri=1.0):
        for s in (-1, 1):
            grille(lambda u, v, s=s: (s * (6.6 - 0.7 * abs(bruit(u * 6, v * 6, s, 3))), y - 0.3 + 13 * v, -63.8 - 13 * u),
                   16, 14, "Roche", vers=(-s, 0, 0), petite=False)
        grille(lambda u, v: (-6.8 + 13.6 * u, y + 12.9 - 0.9 * abs(bruit(u * 6, v * 6, 4, 3)), -63.8 - 13 * v), 16, 14, "Roche",
               vers=(0, -1, 0), petite=False)
        boite((0, y + 6.4, -76.3), (13.6, 13.6, 0.4), "Noir", petite=False)
        for x, z, n in ((-3.6, -74.5, 7), (3.9, -73.8, 6), (-5.6, -72.4, 4)):
            for _ in range(n):
                a, l = random.uniform(0, math.tau), random.uniform(0.3, 1.1)
                p = Vector((x + random.uniform(-0.4, 0.4), y - 0.05, z + random.uniform(-0.4, 0.4)))
                cylindre(p, p + Vector((math.cos(a) * 0.3, 1, math.sin(a) * 0.3)) * l, 0.05 + l * 0.08, 0.01, "Cristal", cotes=5,
                         lisse=False, petite=False)
        marqueur("LueurDuNeant", 0, y + 2.2, -73.5)
    # Les rails : la voie de la mine, et la voie de garage.
    rails(-76, -42, 0, y)
    rails(-60, -47.5, 6.3, y)
    for x, z in ((0, -41.7), (6.3, -47.2)):
        for s in (-1, 1):
            boite((x + s * 0.65, y + 0.35, z), (0.24, 0.8, 0.24), "BoisSombre", biseau=0.02, petite=False)
        boite((x, y + 0.62, z - 0.1), (1.8, 0.26, 0.2), "BoisSombre", biseau=0.02, petite=False)
        if x > 1:
            solide((x - 0.9, y, z - 0.25), (x + 0.9, y + 0.8, z + 0.2))
    wagonnet(6.3, y, -54.8)
    wagonnet(6.3, y, -51.3)
    wagonnet(8.9, y, -59.4, 65, None, renverse=True)
    tas(9.3, y, -43.2, 2.0, 1.2, "Minerai", 60)
    tas(-8.8, y, -60.0, 1.9, 1.3, "Minerai", 56)
    tas(-19.0, y, -61.2, 2.2, 1.5, "Roche", 40)
    caisse(-8.4, y, -57.3, 1.0, 0.75, 0.8, 12, "Minerai")
    caisse(-9.6, y, -42.3, 1.1, 0.8, 0.9, -8, "Minerai")
    caisse(-8.4, y, -41.9, 0.9, 0.7, 0.8, 25)
    tonneau(10.9, y, -44.3)
    for z in (-43.4, -43.0, -42.6):
        pioche(-11.1, y, z - 1.6, 270)
    # La potence de levage, au bord de la terrasse.
    with cadre(-7.6, y, -40.6, ry=20):
        boite((0, 2.4, 0), (0.4, 5.2, 0.4), "BoisSombre", biseau=0.04, petite=False)
        boite((0, 4.8, 1.3), (0.3, 0.34, 3.8), "BoisSombre", biseau=0.03, petite=False)
        poutre((0, 2.8, 0.15), (0, 4.65, 2.1), 0.22, 0.22, petite=False)
        for s in (-1, 1):
            poutre((s * 1.0, 0, -0.3), (0, 1.6, 0), 0.16, 0.16, petite=False)
        cylindre((-0.06, 4.55, 2.9), (0.06, 4.55, 2.9), 0.22, 0.22, "Rouille", cotes=12, petite=False)
        cylindre((0, 4.4, 3.08), (0, 1.75, 3.08), 0.02, 0.02, "Corde", cotes=5, petite=False)
        cylindre((0, 1.0, 3.08), (0, 1.6, 3.08), 0.3, 0.42, "Bois", cotes=12, petite=False)
        cylindre((-0.5, 1.3, 0), (0.5, 1.3, 0), 0.16, 0.16, "Corde", cotes=10, petite=False)
        solide((-0.6, 0, -0.5), (0.6, 3, 0.5))
    for x, z, vers, sorte in ((-5.4, -41.4, 90, "A"), (5.2, -45.4, -90, "B"), (-5.2, -58.0, 90, "B")):
        reverbere(x, y, z, vers, sorte)
    brasero(4.6, y, -60.4)
    brasero(-4.6, y, -60.4)
    le_chevalement()


def entrepot(x, y, z):
    """La grange à minerai : pierre en bas, planches en haut, quai de charge."""
    L, P, H = 14.0, 11.5, 7.0
    with cadre(x, y, z, ry=90):
        for angle, largeur, dx, dz in ((0, L, 0, 0), (90, P, L / 2, -P / 2), (180, L, 0, -P), (-90, P, -L / 2, -P / 2)):
            with cadre(dx, 0, dz, ry=angle):
                trou = [(0, -0.3, 4.2, 5.0)] if angle == 0 else []
                pan_de_pierre(largeur, -0.3, 2.4, [(0, -0.3, 4.2, 2.7)] if trou else [], matiere="PierreMur")
                hauts = [(-4.7, 4.6, 1.1, 1.1), (4.7, 4.6, 1.1, 1.1)] if angle == 0 else \
                    ([(0, 4.4, 1.1, 1.1)] if angle in (90, -90) else [])
                pan_de_bois(largeur, 2.4, H, ([(0, 2.4, 4.2, 2.3)] if trou else []) + hauts)
                for i, (fx, fy, fl, fh) in enumerate(hauts):
                    with cadre(0, 0, 0.08):
                        fenetre(fx, fy, fl, fh, "B" if i else "A", pierre=False)
                if angle in (0, 180):
                    for s in (-1, 1):
                        chainage(s * largeur / 2, 0, 2.4, s)
        porte(0, 4.0, 4.5, marche=False, double=True)
        for s in (-1, 1):
            poutre((s * 0.15, 0.4, -0.12), (s * 1.85, 4.1, -0.12), 0.2, 0.08, petite=False)
        applique(2.9, 3.0, "A")
        # Le palan sous le pignon.
        with cadre(0, 0, -P / 2, ry=0):
            HT = toit(L, P, H, 38, neige=0.65, fleche=0.25)
        for angle, dx in ((90, L / 2), (-90, -L / 2)):
            with cadre(dx, 0, -P / 2, ry=angle):
                pignon(P, H, HT, "B")
        # Une lucarne de levage au milieu, avec sa poutre et sa corde.
        with cadre(0, 0, -0.2):
            pan_de_bois(2.2, H - 0.2, H + 2.3, [(0, H + 0.4, 1.1, 1.4)])
            boite((0, H + 1.1, -0.2), (1.1, 1.4, 0.05), "Noir", petite=False, abri=1)
            for s in (-1, 1):
                boite((s * 1.05, H + 1.05, -1.2), (0.12, 2.5, 2.2), "Bois", petite=False, fil=(0, 1, 0))
            with cadre(0, 0, -1.4, ry=90):
                toit(3.0, 2.3, H + 2.3, 42, bout=0.35, debord=0.3, fleche=0.0, neige=0.8, glace=False)
            boite((0, H + 2.15, 0.9), (0.2, 0.24, 2.2), "BoisSombre", biseau=0.02, petite=False)
            cylindre((0, H + 2.05, 1.8), (0, 2.2, 1.8), 0.02, 0.02, "Corde", cotes=5, petite=False)
            boite((0, 2.05, 1.8), (0.1, 0.3, 0.06), "Rouille", petite=False)
        solide((-L / 2, -0.5, -13), (L / 2, H, 0))
    EMPRISES.append((x - P, z - L / 2, x, z + L / 2))


def maison_des_treuils(x, y, z):
    """Le grand tambour du treuil, dans une bâtisse ouverte ; ses câbles montent
    jusqu'à la roue du chevalement."""
    L, P, H = 11.0, 10.0, 6.0
    with cadre(x, y, z, ry=-90):
        for angle, largeur, dx, dz in ((0, L, 0, 0), (90, P, L / 2, -P / 2), (180, L, 0, -P), (-90, P, -L / 2, -P / 2)):
            with cadre(dx, 0, dz, ry=angle):
                trous = [(1.0, 0.9, 4.6, 3.2), (-3.9, -0.3, 1.2, 2.5)] if angle == 0 else []
                pan_de_pierre(largeur, -0.3, H, trous, matiere="PierreMur")
                if angle in (0, 180):
                    for s in (-1, 1):
                        chainage(s * largeur / 2, 0, H, s)
        porte(-3.9, 1.2, 2.2)
        boite((1.0, 4.28, -0.05), (5.6, 0.45, 0.6), "BoisSombre", biseau=0.04, petite=False)
        boite((1.0, 0.86, 0.02), (5.1, 0.2, 0.6), "PierreTaille", biseau=0.04, petite=False)
        with rangement(abri=1.0):
            boite((1.0, 2.5, -4.2), (7.0, 5.4, 0.2), "PierreMur", petite=False, teinte=0.3)
            for s in (-1, 1):
                boite((1.0 + s * 3.0, 2.5, -2.2), (0.2, 5.4, 4.2), "PierreMur", petite=False, teinte=0.3)
            boite((1.0, 0.7, -2.2), (6.2, 0.3, 4.2), "Bois", petite=False)
            boite((1.0, 5.2, -2.2), (6.2, 0.2, 4.2), "BoisSombre", petite=False)
            # Le tambour, ses joues et sa grande roue dentée.
            cylindre((-0.8, 2.5, -1.8), (2.8, 2.5, -1.8), 0.72, 0.72, "Corde", cotes=20, petite=False)
            for i in range(30):
                px = -0.72 + i * 0.12
                cylindre((px - 0.055, 2.5, -1.8), (px + 0.055, 2.5, -1.8), 0.77 + 0.02 * (i % 2), 0.74, "Corde", cotes=18,
                         petite=False)
            for px in (-0.85, 2.85):
                cylindre((px - 0.08, 2.5, -1.8), (px + 0.08, 2.5, -1.8), 1.15, 1.15, "Rouille", cotes=24, petite=False, lisse=False)
                boite((px * 1.0 + (0.4 if px > 0 else -0.4), 1.6, -1.8), (0.3, 2.0, 0.6), "BoisSombre", biseau=0.03, petite=False)
            for i in range(22):
                a = math.tau * i / 22
                boite((-0.85, 2.5 + math.cos(a) * 1.2, -1.8 + math.sin(a) * 1.2), (0.16, 0.16, 0.13), "Rouille",
                      rx=math.degrees(a), petite=False)
            cylindre((-1.5, 2.5, -1.8), (3.5, 2.5, -1.8), 0.1, 0.1, "Fer", cotes=8, petite=False)
            lanterne(1.0, 4.0, -1.0, "B", 1.3)
        applique(-2.6, 2.5, "B")
        with cadre(0, 0, -P / 2):
            HT = toit(L, P, H, 40, neige=0.6, sans_neige=[(-3.8, -2.0, 1.4)])
        for angle, dx in ((90, L / 2), (-90, -L / 2)):
            with cadre(dx, 0, -P / 2, ry=angle):
                pignon(P, H, HT, "B")
        cheminee(-3.8, -7.0, H, H + HT + 0.8, sorte="B", matiere="PierreMur")
        solide((-L / 2, -0.5, -12), (L / 2, H, 0))
        tambour = [REPERE @ Vector((px, 3.1, -1.6)) for px in (0.4, 1.6)]
        sortie = [REPERE @ Vector((px, 9.2, -3.0)) for px in (0.4, 1.6)]
    EMPRISES.append((x, z - L / 2, x + P, z + L / 2))
    for i, s in enumerate((-1, 1)):
        cylindre(sortie[i], (s * 0.22, 52.3, -66.4 + 0.1), 0.05, 0.05, "Fer", cotes=5, petite=False, abri=1)


def le_chevalement():
    """La tour de bois et de fer, au bord de la falaise, qui porte la roue du
    puits : on la voit depuis l'arrivée."""
    z0, z1 = -74.5, -66.5
    with rangement("Batiments_Chevalement"):
        pieds = {}
        for sx in (-1, 1):
            for z in (z0, z1):
                bas = Vector((sx * 4.0, 30.0, z + (1.2 if z == z1 else -1.2)))
                haut = Vector((sx * 2.4, 46.4, z + (-0.6 if z == z1 else 0.6)))
                pieds[sx, z] = (bas, haut)
                poutre(bas, haut, 0.75, 0.75, petite=False, biseau=0.05)
                boite((bas.x, 31.0, bas.z), (1.9, 3.0, 1.9), "PierreMur", biseau=0.06, petite=False)
        for t0, t1 in ((0.12, 0.42), (0.42, 0.7), (0.7, 0.97)):
            for a, b in (((-1, z0), (1, z0)), ((-1, z1), (1, z1)), ((-1, z0), (-1, z1)), ((1, z0), (1, z1))):
                pa, pb = pieds[a], pieds[b]
                poutre(pa[0].lerp(pa[1], t0), pb[0].lerp(pb[1], t1), 0.3, 0.26, petite=False, biseau=0.02)
                poutre(pb[0].lerp(pb[1], t0), pa[0].lerp(pa[1], t1), 0.3, 0.26, petite=False, biseau=0.02)
                poutre(pa[0].lerp(pa[1], t1), pb[0].lerp(pb[1], t1), 0.34, 0.34, petite=False, biseau=0.02)
        # La plate-forme et sa rambarde.
        for i in range(24):
            boite((-3.9 + i * 0.34, 46.6, -70.3), (0.32, 0.16, 10.0), "Bois", petite=False)
        for z in (-75.1, -65.5):
            boite((0, 46.35, z), (8.4, 0.4, 0.4), "BoisSombre", petite=False)
            boite((0, 47.7, z), (8.2, 0.12, 0.12), "BoisSombre", petite=False)
            for i in range(6):
                boite((-4 + i * 1.6, 47.1, z), (0.12, 1.2, 0.12), "BoisSombre", petite=False)
        neige_sur(-4.0, 4.0, -75.2, -68.6, 46.7, 0.3, 0.5, creux=0.3)
        # La roue : une jante, des rayons, un gros moyeu ; ses deux supports.
        c, r = Vector((0, 49.5, -66.4)), 3.0
        n = 32
        for i in range(n):
            a, b = math.tau * i / n, math.tau * (i + 1) / n
            for dx, l, e in ((0, 0.34, 0.26), (-0.22, 0.09, 0.42), (0.22, 0.09, 0.42)):
                poutre(c + Vector((dx, math.cos(a) * r, math.sin(a) * r)), c + Vector((dx, math.cos(b) * r, math.sin(b) * r)), l, e,
                       "Rouille", haut=(0, math.cos(a), math.sin(a)), petite=False, biseau=0.0)
        for i in range(8):
            a = math.tau * i / 8 + 0.2
            poutre(c, c + Vector((0, math.cos(a), math.sin(a))) * r, 0.16, 0.2, "Rouille", haut=(1, 0, 0), petite=False, biseau=0.0)
        cylindre(c - Vector((1.3, 0, 0)), c + Vector((1.3, 0, 0)), 0.34, 0.34, "Fer", cotes=12, petite=False)
        for s in (-1, 1):
            for dz in (-2.6, 1.0):
                poutre((s * 1.15, 46.6, c.z + dz), (s * 1.15, 49.6, c.z), 0.36, 0.36, petite=False, biseau=0.03)
        # Un petit toit au-dessus.
        for s in (-1, 1):
            for z in (-70.5, -73.5):
                boite((s * 2.6, 48.6, z), (0.3, 4.0, 0.3), "BoisSombre", petite=False)
        with cadre(0, 0, -72.0):
            toit(5.4, 4.4, 50.4, 40, neige=0.7, glace=False)


# --- Assembler et exporter -----------------------------------------------------

def _vers_blender(p):
    return (p.x, -p.z, p.y)


def assembler(nom, pieces):
    points, faces, uvs, couleurs, matieres, lisses = [], [], [], [], [], []
    noms = []
    for monde, f, uv, col, matiere, lisse in pieces:
        d = len(points)
        points.extend(_vers_blender(p) for p in monde)
        couleurs.extend((c[0], c[1], c[2], 1.0) for c in col)
        if matiere not in noms:
            noms.append(matiere)
        k = noms.index(matiere)
        for face, coins in zip(f, uv):
            faces.append(tuple(i + d for i in face))
            uvs.extend(coins)
            matieres.append(k)
            lisses.append(lisse)
    maillage = bpy.data.meshes.new(nom)
    maillage.from_pydata(points, [], faces)
    for n in noms:
        maillage.materials.append(MAT[n])
    maillage.polygons.foreach_set("material_index", matieres)
    maillage.polygons.foreach_set("use_smooth", lisses)
    if nom != "Collisions-colonly":
        couche = maillage.uv_layers.new(name="UV")
        couche.data.foreach_set("uv", [c for uv in uvs for c in uv])
        attribut = maillage.color_attributes.new("Masques", 'FLOAT_COLOR', 'POINT')
        attribut.data.foreach_set("color", [c for col in couleurs for c in col])
        maillage.color_attributes.active_color = attribut
    maillage.update()
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(objet)
    return objet, sum(len(f) - 2 for f in faces)


def finir():
    total = 0
    for nom in sorted(MORCEAUX):
        _, t = assembler(nom, MORCEAUX[nom])
        if nom != "Collisions-colonly":
            total += t
        print("[brumefer] %-26s %7d triangles, %5d pièces" % (nom, t, len(MORCEAUX[nom])))
    vers_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    for nom, m in REPERES:
        vide = bpy.data.objects.new(nom, None)
        bpy.context.scene.collection.objects.link(vide)
        vide.matrix_world = vers_blender @ m @ vers_blender.inverted()
    print("[brumefer] TOTAL %d triangles, %d objets, %d repères" % (total, len(MORCEAUX), len(REPERES)))
    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(DOSSIER_SORTIE, "brumefer.glb"), export_format='GLB',
                              export_animations=False, export_yup=True, export_vertex_color='ACTIVE',
                              export_all_vertex_colors=False)


MAT = {}


def preparer(graine):
    """Une scène vide, un hasard toujours pareil, et les matières de MATIERES."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.view.use_translate_new_dataname = False
    random.seed(graine)     # Toujours le même hasard : la ville ne change pas d'un essai à l'autre.
    for nom, couleur in MATIERES.items():
        MAT[nom] = bpy.data.materials.new(nom)
        MAT[nom].diffuse_color = (*couleur, 1.0)
        MAT[nom].use_nodes = True
        MAT[nom].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*couleur, 1.0)


# `ville_accueil.py` se sert aussi des outils de ce fichier (`import brumefer`) :
# Brumefer elle-même n'est construite que si on lance ce script directement.
if __name__ == "__main__":
    preparer(1789)
    la_porte()
    terrasse_basse()
    mur_de_terrasse(10.0, 0.0, HAUT_FORGE)
    escalier(22.0, 10.0, 0.0, HAUT_FORGE)
    la_forge()
    terrasse_de_la_forge()
    mur_de_terrasse(-38.0, HAUT_FORGE, HAUT_MINE)
    escalier(-26.0, -38.0, HAUT_FORGE, HAUT_MINE)
    la_mine()
    le_sol()               # Après les bâtiments : la neige s'entasse contre eux.
    les_falaises()
    les_montagnes()
    les_sapins()
    finir()
