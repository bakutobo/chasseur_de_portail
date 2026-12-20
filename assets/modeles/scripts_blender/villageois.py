# villageois.py : fabrique les habitants de la ville d'accueil.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/villageois.py -- \
#       assets/animations/quaternius/ual1_standard.glb \
#       assets/modeles/villageois
#
# (Un troisième dossier, en plus, reçoit des photos d'aperçu.)
#
# Il en sort six habitants, un fichier .glb chacun : paysan, paysanne,
# marchand, forgeron, moine, palefrenier. Et la source villageois.blend.
#
# Ce que fait le script (les outils communs sont dans `atelier.py`) :
#   1. Comme pour le héros, il ouvre le pack d'animations Quaternius et garde
#      son squelette et son mannequin. Tous les gestes du pack marchent donc
#      sur les habitants sans réglage.
#   2. Il change la tête du mannequin (un œuf lisse) contre une vraie tête :
#      crâne, mâchoire, nez, yeux, oreilles, sourcils. Les cheveux, la barbe
#      et la coiffe sont des « coques » posées sur cette tête.
#   3. Il coud les habits autour du corps. Un habit est fait d'anneaux posés
#      les uns sous les autres ; chaque anneau est ajusté au corps (on lance
#      des rayons vers le corps pour savoir où est la peau) avec un peu d'aisance.
#   4. Chaque point d'un habit suit les os comme la peau juste en dessous.
#      Pour une robe ou une tunique longue, c'est différent : en bas, le tissu
#      suit les cuisses (la cuisse gauche pour le côté gauche, un mélange des
#      deux devant et derrière), en haut il suit le bassin. Ainsi les jambes
#      ne passent pas à travers la robe quand l'habitant marche.
#
# Repères dans Blender : Z = le haut, -Y = devant le personnage, +X = SA gauche.

import math
import os
import sys

import bmesh
import bpy
import numpy
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc
from mathutils.kdtree import KDTree

# Pour que Blender trouve `atelier.py`, rangé à côté de ce fichier.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import atelier
from atelier import (MATERIAUX, PIECES, accrocher, boite, colorier_le_corps, coque, creer_materiaux,
                     exporter, installer_le_studio, photographier, profil, reunir, tube)

ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
PACK = ARGUMENTS[0]
DOSSIER_SORTIE = ARGUMENTS[1]
DOSSIER_APERCUS = ARGUMENTS[2] if len(ARGUMENTS) > 2 else ""


# --- Les couleurs des habitants --------------------------------------------
# Des tissus passés par le soleil et les lavages : laine écrue, brun, olive,
# bleu délavé, rouge brique éteint, ocre. Tout est mat (rugosité haute).
# Chaque ligne : (rouge, vert, bleu) en valeurs « linéaires », rugosité, métal.
COULEURS_VILLAGEOIS = {
    # Les tissus.
    "LaineEcrue":   ((0.330, 0.280, 0.205), 0.97, 0.0),
    "LaineBrune":   ((0.120, 0.075, 0.046), 0.97, 0.0),
    "LaineGrise":   ((0.150, 0.140, 0.125), 0.97, 0.0),
    "VertOlive":    ((0.095, 0.095, 0.042), 0.96, 0.0),
    "BleuDelave":   ((0.075, 0.100, 0.135), 0.95, 0.0),
    "RougeBrique":  ((0.200, 0.068, 0.042), 0.96, 0.0),
    "Ocre":         ((0.300, 0.180, 0.070), 0.96, 0.0),
    "Lin":          ((0.520, 0.480, 0.400), 0.95, 0.0),
    "LinSale":      ((0.380, 0.340, 0.270), 0.96, 0.0),
    "Bure":         ((0.075, 0.050, 0.032), 0.98, 0.0),
    "Chausses":     ((0.060, 0.048, 0.036), 0.96, 0.0),
    "Feutre":       ((0.090, 0.060, 0.050), 0.97, 0.0),
    "PailleChapeau": ((0.420, 0.320, 0.150), 0.92, 0.0),
    # Les cuirs.
    "CuirClair":    ((0.200, 0.110, 0.055), 0.72, 0.0),
    "CuirEpais":    ((0.085, 0.048, 0.028), 0.62, 0.0),
    "CuirBottes":   ((0.050, 0.030, 0.020), 0.66, 0.0),
    "CordeClaire":  ((0.300, 0.230, 0.140), 0.95, 0.0),
    "Fer":          ((0.120, 0.115, 0.110), 0.55, 1.0),
    # Les peaux : plusieurs teints.
    "PeauClaire":   ((0.560, 0.340, 0.240), 0.55, 0.0),
    "PeauRose":     ((0.520, 0.290, 0.210), 0.55, 0.0),
    "PeauHalee":    ((0.400, 0.220, 0.130), 0.58, 0.0),
    "PeauMate":     ((0.260, 0.135, 0.075), 0.58, 0.0),
    "PeauSombre":   ((0.120, 0.060, 0.035), 0.55, 0.0),
    "Levres":       ((0.300, 0.130, 0.095), 0.50, 0.0),
    "LevresSombres": ((0.085, 0.040, 0.028), 0.50, 0.0),
    "BlancOeil":    ((0.330, 0.300, 0.270), 0.35, 0.0),
    "Iris":         ((0.020, 0.013, 0.008), 0.20, 0.0),
    # Les cheveux.
    "CheveuxNoirs":   ((0.012, 0.010, 0.009), 0.65, 0.0),
    "CheveuxBruns":   ((0.032, 0.019, 0.011), 0.65, 0.0),
    "CheveuxChatains": ((0.085, 0.048, 0.024), 0.65, 0.0),
    "CheveuxRoux":    ((0.190, 0.060, 0.022), 0.65, 0.0),
    "CheveuxGris":    ((0.200, 0.190, 0.175), 0.70, 0.0),
    "BarbeNaissante": ((0.060, 0.042, 0.032), 0.80, 0.0),
}

DOIGTS = ("hand", "f_", "thumb", "palm")


# --- Petits outils de calcul -----------------------------------------------

def lisser(t):
    """Passe en douceur de 0 à 1 quand t va de 0 à 1."""
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def cloche(d, largeur):
    """Une bosse en cloche : 1 au milieu (d = 0), presque 0 à 2 largeurs."""
    return math.exp(-(d / largeur) ** 2)


def suivre_la_table(table, x):
    """Lit une courbe donnée par des points (x, y), en ligne droite entre eux."""
    if x <= table[0][0]:
        return table[0][1]
    for (x0, y0), (x1, y1) in zip(table, table[1:]):
        if x <= x1:
            t = (x - x0) / (x1 - x0)
            return y0 + (y1 - y0) * lisser(t)
    return table[-1][1]


def nettoyer_les_poids(poids, combien=4):
    """Garde les 4 os qui comptent le plus et ramène la somme à 1 (le jeu
    n'en lit pas plus de 4 par point)."""
    meilleurs = sorted(poids.items(), key=lambda kv: -kv[1])[:combien]
    somme = sum(w for _, w in meilleurs) or 1.0
    return {nom: w / somme for nom, w in meilleurs if w / somme > 0.003}


def melanger(poids_a, poids_b, t):
    """(1 - t) de A plus t de B."""
    resultat = {}
    for nom, w in poids_a.items():
        resultat[nom] = resultat.get(nom, 0.0) + w * (1 - t)
    for nom, w in poids_b.items():
        resultat[nom] = resultat.get(nom, 0.0) + w * t
    return resultat


# --- La peau du mannequin : où elle est, et quels os la font bouger --------

class Peau:
    """Une partie du corps du mannequin (choisie par ses os), pour deux questions :
    - où est la peau ? (on lance un rayon de dehors vers dedans) ;
    - quels os font bouger la peau la plus proche d'un point ?"""

    def __init__(self, corps, garder, objets_en_plus=()):
        maillage = corps.data
        maillage.calc_loop_triangles()
        noms = {g.index: g.name for g in corps.vertex_groups}
        self.poids_des_sommets = []
        os_principal = []
        for sommet in maillage.vertices:
            poids = {noms[g.group]: g.weight for g in sommet.groups if g.weight > 0.0}
            self.poids_des_sommets.append(poids)
            os_principal.append(max(poids, key=poids.get) if poids else "")
        self.points = [corps.matrix_world @ s.co for s in maillage.vertices]
        self.triangles = []
        for triangle in maillage.loop_triangles:
            if garder(os_principal[triangle.vertices[0]]):
                self.triangles.append(tuple(triangle.vertices))
        points = list(self.points)
        triangles = list(self.triangles)
        # Des objets en plus (le cou, la nouvelle tête, les cheveux), avec leurs os.
        for objet in objets_en_plus:
            depart = len(points)
            noms_objet = {g.index: g.name for g in objet.vertex_groups}
            for s in objet.data.vertices:
                points.append(objet.matrix_world @ s.co)
                self.poids_des_sommets.append({noms_objet[g.group]: g.weight for g in s.groups}
                                              or {"DEF-head": 1.0})
            objet.data.calc_loop_triangles()
            for triangle in objet.data.loop_triangles:
                triangles.append(tuple(depart + i for i in triangle.vertices))
        self.points = points
        self.triangles = triangles
        self.arbre = BVHTree.FromPolygons(points, triangles)

    def distance(self, centre, direction, portee):
        """Lance un rayon depuis dehors (centre + direction * portee) vers le centre.
        Rend à quelle distance du centre se trouve la peau, ou None."""
        depart = centre + direction * portee
        position, _, _, d = self.arbre.ray_cast(depart, -direction, portee)
        if position is None:
            return None
        return portee - d

    def poids(self, point):
        """Les os de la peau la plus proche du point."""
        position, _, index, _ = self.arbre.find_nearest(point)
        sommets = self.triangles[index]
        parts = poly_3d_calc([self.points[i] for i in sommets], position)
        resultat = {}
        for i, part in zip(sommets, parts):
            for nom, w in self.poids_des_sommets[i].items():
                resultat[nom] = resultat.get(nom, 0.0) + w * part
        return resultat


# --- Fabriquer un objet à partir de points ---------------------------------

def creer_objet(nom, sommets, faces, materiau, poids, lisse=True, liste=None):
    """Un objet Blender fait de nos points et de nos faces. Chaque point
    reçoit ses os (`poids` : une liste de {nom de l'os: poids})."""
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in sommets]
    for face in faces:
        try:
            bm.faces.new([verts[i] for i in face])
        except ValueError:
            pass   # Une face en double (deux points confondus) : on l'oublie.
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    maillage = bpy.data.meshes.new(nom)
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(MATERIAUX[materiau])
    for face in maillage.polygons:
        face.use_smooth = lisse
    groupes = {}
    for i, p in enumerate(poids):
        for nom_os, w in nettoyer_les_poids(p).items():
            if nom_os not in groupes:
                groupes[nom_os] = objet.vertex_groups.new(name=nom_os)
            groupes[nom_os].add([i], w, 'REPLACE')
    (PIECES if liste is None else liste).append(objet)
    return objet


def tisser(anneaux, ferme=True):
    """Relie des anneaux de points (des listes de même longueur) par des faces."""
    sommets, faces = [], []
    debuts = []
    for anneau in anneaux:
        debuts.append(len(sommets))
        sommets.extend(anneau)
    n = len(anneaux[0])
    for a, b in zip(debuts, debuts[1:]):
        for i in range(n if ferme else n - 1):
            j = (i + 1) % n
            faces.append((a + i, a + j, b + j, b + i))
    return sommets, faces


def voisins(nombre, faces):
    liens = [set() for _ in range(nombre)]
    for face in faces:
        for i, a in enumerate(face):
            b = face[(i + 1) % len(face)]
            liens[a].add(b)
            liens[b].add(a)
    return liens


def adoucir_les_poids(poids, liens, tours=6):
    """Mélange les os de chaque point avec ceux de ses voisins : le tissu
    plie en douceur au lieu de casser à la jointure des pièces du mannequin."""
    for _ in range(tours):
        nouveaux = []
        for i, p in enumerate(poids):
            if not liens[i]:
                nouveaux.append(p)
                continue
            moyenne = {}
            for j in liens[i]:
                for nom, w in poids[j].items():
                    moyenne[nom] = moyenne.get(nom, 0.0) + w / len(liens[i])
            nouveaux.append(melanger(p, moyenne, 0.5))
        poids = nouveaux
    return poids


def remonter_les_creux(rayons, tours=3, ferme=True):
    """Lisse une liste de rayons sans jamais les rentrer (le tissu ne doit pas
    passer sous la peau) : on bouche seulement les creux."""
    n = len(rayons)
    for _ in range(tours):
        nouveaux = list(rayons)
        for i in range(n):
            if not ferme and (i == 0 or i == n - 1):
                continue
            moyenne = 0.25 * rayons[i - 1] + 0.5 * rayons[i] + 0.25 * rayons[(i + 1) % n]
            nouveaux[i] = max(rayons[i], moyenne)
        rayons = nouveaux
    return rayons


class Suiveur:
    """Pour une pièce posée sur un habit (ceinture, tablier, gilet...) : chaque
    point prend les os des points de l'habit les plus proches. La pièce bouge
    alors exactement comme l'habit, sans le traverser."""

    def __init__(self, objets):
        if not isinstance(objets, (list, tuple)):
            objets = [objets]
        self.points, self.poids = [], []
        for objet in objets:
            noms = {g.index: g.name for g in objet.vertex_groups}
            for s in objet.data.vertices:
                self.points.append(objet.matrix_world @ s.co)
                self.poids.append({noms[g.group]: g.weight for g in s.groups})
        self.arbre = KDTree(len(self.points))
        for i, p in enumerate(self.points):
            self.arbre.insert(p, i)
        self.arbre.balance()

    def __call__(self, point):
        resultat = {}
        total = 0.0
        for _, i, d in self.arbre.find_n(point, 4):
            part = 1.0 / (d + 0.0015) ** 2   # Le point le plus proche compte beaucoup plus.
            total += part
            for nom, w in self.poids[i].items():
                resultat[nom] = resultat.get(nom, 0.0) + w * part
        return {nom: w / total for nom, w in resultat.items()}


def pondere_comme(pieces, suiveur):
    """Recopie sur des pièces (faites avec boite, tube...) les os d'un habit."""
    for piece in pieces:
        piece.vertex_groups.clear()
        groupes = {}
        for i, s in enumerate(piece.data.vertices):
            for nom, w in nettoyer_les_poids(suiveur(piece.matrix_world @ s.co)).items():
                if nom not in groupes:
                    groupes[nom] = piece.vertex_groups.new(name=nom)
                groupes[nom].add([i], w, 'REPLACE')


def sur_un_habit(suiveur, fabriquer):
    """Fabrique des pièces avec les outils d'atelier (boite, tube...), puis
    leur donne les os de l'habit le plus proche."""
    avant = len(PIECES)
    fabriquer()
    pondere_comme(PIECES[avant:], suiveur)


# --- Le corps du mannequin -------------------------------------------------

def os_principal_des_sommets(corps):
    noms = {g.index: g.name for g in corps.vertex_groups}
    resultat = []
    for sommet in corps.data.vertices:
        if sommet.groups:
            resultat.append(noms[max(sommet.groups, key=lambda g: g.weight).group])
        else:
            resultat.append("")
    return resultat


def preparer_le_corps(corps, gonfle=None):
    """Enlève la tête lisse du mannequin (on en pose une vraie) et ses mains :
    leurs doigts ont 9 000 faces, bien trop pour un habitant qu'on voit de loin.
    On refait des mains plus simples (voir faire_les_mains), qui suivent les
    mêmes os des doigts. `gonfle` : {os: centimètres}, pour épaissir un bras."""
    os_des_sommets = os_principal_des_sommets(corps)
    bm = bmesh.new()
    bm.from_mesh(corps.data)
    bm.verts.ensure_lookup_table()
    a_enlever = [bm.verts[i] for i, nom in enumerate(os_des_sommets)
                 if nom in ("DEF-head", "DEF-neck") or any(mot in nom for mot in DOIGTS)]
    if gonfle:
        bm.normal_update()
        for i, nom in enumerate(os_des_sommets):
            if nom in gonfle:
                bm.verts[i].co += bm.verts[i].normal * gonfle[nom] / 100.0
    bmesh.ops.delete(bm, geom=a_enlever, context='VERTS')
    bm.to_mesh(corps.data)
    bm.free()
    for face in corps.data.polygons:
        face.use_smooth = True


def faire_le_cou():
    """Un cou, du haut du torse jusque dans la tête (celui du mannequin était
    une pièce d'articulation, presque entièrement collée à l'œuf de la tête)."""
    anneaux, poids = [], []
    for z, y, rx, ry in ((1.40, 0.030, 0.088, 0.080), (1.45, 0.028, 0.078, 0.068),
                         (1.49, 0.024, 0.062, 0.060), (1.53, 0.020, 0.056, 0.056),
                         (1.57, 0.016, 0.053, 0.054), (1.61, 0.013, 0.050, 0.052),
                         (1.65, 0.010, 0.040, 0.045)):
        anneau = []
        for i in range(16):
            a = 2 * math.pi * i / 16
            # Devant, la gorge descend en biais vers le creux du cou.
            gorge = 0.012 * max(math.cos(a), 0.0) * lisser((1.58 - z) / 0.12)
            anneau.append(Vector((math.sin(a) * rx, y - math.cos(a) * (ry - gorge), z)))
        anneaux.append(anneau)
    sommets, faces = tisser(anneaux)
    for p in sommets:
        bas = lisser((p.z - 1.46) / 0.06)
        haut = lisser((p.z - 1.585) / 0.05)
        poids.append({"DEF-spine.003": 1 - bas, "DEF-neck": bas * (1 - haut), "DEF-head": bas * haut})
    poids = adoucir_les_poids(poids, voisins(len(sommets), faces), 2)
    return creer_objet("Cou", sommets, faces, "PeauClaire", poids, liste=[])


def faire_les_mains(squelette, materiau, gants=False):
    """Des mains simples : une paume, quatre doigts et un pouce, chaque phalange
    accrochée à son os. Les gestes du pack plient donc encore les doigts."""
    os_ = squelette.data.bones
    def tete_de(nom):
        return Vector(os_[nom].head_local)
    def queue_de(nom):
        return Vector(os_[nom].tail_local)
    epais = 1.15 if gants else 1.0
    for cote in (".L", ".R"):
        c = 1.0 if cote == ".L" else -1.0
        poignet = tete_de("DEF-hand" + cote)
        # La paume : un pavé arrondi, plus large aux jointures.
        boite("DEF-hand" + cote, (c * 0.800, 0.068, 1.441), (0.118, 0.034 * epais, 0.088),
              materiau, biseau=0.012, effile=(1.0, 1.0), tourne=(90, 0, 0))
        boite("DEF-hand" + cote, poignet + Vector((c * 0.012, 0.003, 0.0)), (0.036, 0.060 * epais, 0.042 * epais),
              materiau, biseau=0.012)
        for doigt, rayon in (("f_index", 0.0095), ("f_middle", 0.0098), ("f_ring", 0.0092),
                             ("f_pinky", 0.0080)):
            for numero, finesse in (("01", 1.0), ("02", 0.92), ("03", 0.84)):
                nom = "DEF-%s.%s%s" % (doigt, numero, cote)
                debut, fin = tete_de(nom), queue_de(nom)
                axe = (fin - debut).normalized()
                r = rayon * finesse * epais
                debut_tube = debut - axe * (0.012 if numero == "01" else 0.004)
                bout = fin + axe * (0.006 if numero == "03" else 0.002)
                tube(nom, debut_tube, bout, r, r * (0.75 if numero == "03" else 0.93), materiau,
                     cotes=6, lisse=True)
        for numero, rayon in (("01", 0.0150), ("02", 0.0115), ("03", 0.0100)):
            nom = "DEF-thumb.%s%s" % (numero, cote)
            debut, fin = tete_de(nom), queue_de(nom)
            axe = (fin - debut).normalized()
            tube(nom, debut - axe * 0.006, fin + axe * (0.006 if numero == "03" else 0.002),
                 rayon * epais, rayon * (0.75 if numero == "03" else 0.9) * epais,
                 materiau, cotes=6, lisse=True)


def cacher_sous_les_habits(corps, cache):
    """Enlève les morceaux du mannequin entièrement couverts par les habits.
    On ne les voit pas, ils coûtent des faces, et surtout ils ne peuvent plus
    passer à travers le tissu quand le personnage bouge (une hanche, un coude).
    cache(nom de l'os, point) : ce point du corps est-il sous un habit ?"""
    os_des_sommets = os_principal_des_sommets(corps)
    bm = bmesh.new()
    bm.from_mesh(corps.data)
    bm.verts.ensure_lookup_table()
    a_enlever = []
    for face in bm.faces:
        noms = [os_des_sommets[s.index] for s in face.verts]
        nom = max(set(noms), key=noms.count)
        if all(cache(nom, s.co) for s in face.verts):
            a_enlever.append(face)
    bmesh.ops.delete(bm, geom=a_enlever, context='FACES')
    bm.to_mesh(corps.data)
    bm.free()


def cache_ordinaire(manches=None, cuisses=0.0, tibias=()):
    """Ce que cachent la plupart des tenues : le torse, les épaules, le haut
    des bras ; les avant-bras jusqu'à `manches` (en X) ; les cuisses au-dessus
    de `cuisses` (en Z) ; les tibias entre les hauteurs données."""
    def cache(nom, p):
        if any(m in nom for m in ("hips", "spine", "shoulder", "upper_arm")):
            return True
        if "forearm" in nom:
            return manches is not None and abs(p.x) < manches
        if "thigh" in nom:
            return p.z > cuisses
        if "shin" in nom:
            return any(bas < p.z < haut for bas, haut in tibias)
        return False
    return cache


def habiller_le_corps(corps, tenue):
    """Pose les couleurs sur le mannequin : la peau des mains, du cou, ce qui
    dépasse des habits (chausses, souliers).
    tenue : {« main », « avant_bras », « bras », « torse », « cuisse », « tibia »,
    « pied »} → couleur."""
    def choisir(nom, articulation):
        if any(mot in nom for mot in DOIGTS):
            return tenue["main"]
        if "forearm" in nom:
            return tenue["avant_bras"]
        if "upper_arm" in nom or "shoulder" in nom:
            return tenue["bras"]
        if "neck" in nom or "head" in nom:
            return tenue["cou"]
        if "thigh" in nom:
            return tenue["cuisse"]
        if "shin" in nom:
            return tenue["tibia"]
        if "foot" in nom or "toe" in nom:
            return tenue["pied"]
        return tenue["torse"]
    couleurs = sorted(set(v for k, v in tenue.items() if k != "cache"))
    colorier_le_corps(corps, couleurs, choisir)


# --- La tête ---------------------------------------------------------------

class Tete:
    """Une vraie tête à la place de l'œuf du mannequin.

    Elle est faite d'une boule déformée : chaque direction `u` (un point
    d'une boule de rayon 1) donne un point de la tête. Les cheveux, la barbe et
    la coiffe utilisent les mêmes directions, un peu plus loin du centre."""

    CENTRE = Vector((0.0, -0.004, 1.700))
    LATITUDES, LONGITUDES = 20, 34   # Les pôles de la boule sont aux oreilles.

    def __init__(self, largeur=0.071, profondeur=0.097, hauteur=0.117, machoire=0.30,
                 menton=0.010, pommettes=1.0, carre=2.5):
        self.largeur, self.profondeur, self.hauteur = largeur, profondeur, hauteur
        self.machoire, self.menton, self.pommettes = machoire, menton, pommettes
        self.carre = carre

    def point(self, u):
        x, y, z = u
        avant = max(-y, 0.0)           # 1 au milieu du visage, 0 sur les côtés.
        # Une boule un peu « carrée » : un crâne plein, pas un œuf.
        n = self.carre
        norme = (abs(x) ** n + abs(y) ** n + abs(z) ** n) ** (1.0 / n)
        px, py, pz = x / norme * self.largeur, y / norme * self.profondeur, z / norme * self.hauteur
        if z < 0:
            # La mâchoire s'affine vers le menton, la nuque rentre vers le cou.
            px *= 1 - self.machoire * (-z) ** 1.5
            if y > 0:
                py *= 1 - 0.42 * (-z) ** 1.2
        if y < 0:
            py *= 0.95                 # Le visage est plus plat que le crâne.
        elif z > -0.3:
            py *= 1.04                 # L'arrière du crâne est plein.
        # Le menton, l'arcade des sourcils, les orbites, les pommettes.
        py -= self.menton * cloche(x, 0.30) * cloche(z + 0.84, 0.16) * avant
        py -= 0.007 * cloche(z - 0.17, 0.10) * cloche(x, 0.60) * avant ** 2
        for c in (-1, 1):
            py += 0.010 * cloche(x - c * 0.42, 0.17) * cloche(z - 0.03, 0.12) * avant
            py -= 0.005 * self.pommettes * cloche(x - c * 0.58, 0.18) * cloche(z + 0.14, 0.15) * avant
        # Les tempes un peu creusées.
        px -= math.copysign(0.004, x) * cloche(abs(x) - 0.85, 0.15) * cloche(z - 0.30, 0.20) * avant
        return Vector((px, py, pz))

    def directions(self, latitudes, longitudes):
        """Les directions de la grille, rangée par rangée (d'une oreille à l'autre)."""
        rangees = []
        for i in range(1, latitudes):
            a = math.pi * i / latitudes
            rangee = []
            for j in range(longitudes):
                b = 2 * math.pi * j / longitudes
                rangee.append(Vector((math.cos(a), -math.sin(a) * math.cos(b),
                                      math.sin(a) * math.sin(b))))
            rangees.append(rangee)
        return rangees

    def surface(self, ecart, materiau, nom, liste=None, garder_tout=False, fine=False):
        """Fabrique la tête (ecart = None) ou une coque posée dessus.

        ecart(u) : de combien la coque s'écarte de la peau dans la direction u.
        Là où il est négatif, la coque rentre sous la peau : on ne la voit pas,
        et sa lisière dessine une ligne bien nette (front, nuque, joues...)."""
        # Les coques (cheveux, barbe) ont une grille plus fine : leur lisière
        # reste nette au lieu de faire des marches d'escalier.
        latitudes, longitudes = (30, 50) if fine else (self.LATITUDES, self.LONGITUDES)
        rangees = self.directions(latitudes, longitudes)
        sommets, ecarts = [], []
        for rangee in rangees:
            for u in rangee:
                p = self.point(u)
                e = 0.0 if ecart is None else ecart(u)
                sommets.append(self.CENTRE + p + p.normalized() * e)
                ecarts.append(e)
        n = longitudes
        faces = []
        for r in range(len(rangees) - 1):
            for j in range(n):
                k = (j + 1) % n
                faces.append((r * n + j, r * n + k, (r + 1) * n + k, (r + 1) * n + j))
        # Les deux pôles (aux oreilles).
        for pole, rangee, signe in ((Vector((1, 0, 0)), 0, 1), (Vector((-1, 0, 0)), len(rangees) - 1, -1)):
            p = self.point(pole)
            e = 0.0 if ecart is None else ecart(pole)
            sommets.append(self.CENTRE + p + p.normalized() * e)
            ecarts.append(e)
            centre = len(sommets) - 1
            for j in range(n):
                k = (j + 1) % n
                faces.append((centre, rangee * n + k, rangee * n + j))
        if ecart is not None and not garder_tout:
            # On jette les faces entièrement cachées sous la peau.
            faces = [f for f in faces if any(ecarts[i] > 0.0 for i in f)]
            utilises = sorted({i for f in faces for i in f})
            nouveau = {ancien: i for i, ancien in enumerate(utilises)}
            sommets = [sommets[i] for i in utilises]
            faces = [tuple(nouveau[i] for i in f) for f in faces]
        return creer_objet(nom, sommets, faces, materiau, [{"DEF-head": 1.0}] * len(sommets),
                           liste=liste)

    def devant(self, x, z):
        """Le point du visage à la hauteur z et à l'écart x du milieu."""
        position, _, _, _ = self.arbre.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)), 1.0)
        return position

    def cote(self, y, z, c):
        position, _, _, _ = self.arbre.ray_cast(Vector((c * 0.4, y, z)), Vector((-c, 0, 0)), 1.0)
        return position


def petite_boule(os_, centre, rayons, materiau, cotes=10, rangs=7, tourne=(0, 0, 0)):
    """Une petite boule aplatie, légère en faces (yeux, oreilles)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=cotes, v_segments=rangs, radius=1.0)
    for s in bm.verts:
        s.co = Vector((s.co.x * rayons[0], s.co.y * rayons[1], s.co.z * rayons[2]))
    rotation = Euler([math.radians(a) for a in tourne]).to_matrix().to_4x4()
    bm.transform(Matrix.Translation(Vector(centre)) @ rotation)
    return atelier._finir(bm, os_, materiau, True, PIECES)


def faire_la_tete(tete, peau, cheveux, levres="Levres", sourcils=True, sourcils_fins=False):
    """La tête, le nez, les yeux, les oreilles, la bouche, les sourcils."""
    objet = tete.surface(None, peau, "Tete")
    objet.data.calc_loop_triangles()
    tete.arbre = BVHTree.FromPolygons([s.co for s in objet.data.vertices],
                                      [tuple(t.vertices) for t in objet.data.loop_triangles])
    os_ = "DEF-head"
    # Le nez : des anneaux du haut (entre les yeux) jusqu'au bout et aux narines.
    etapes = []
    for z, sortie, demi_largeur, demi_epaisseur in (
            (1.712, 0.000, 0.0055, 0.0045), (1.698, 0.004, 0.0062, 0.0058),
            (1.682, 0.008, 0.0072, 0.0070), (1.670, 0.0115, 0.0095, 0.0085),
            (1.662, 0.0095, 0.0130, 0.0075), (1.656, 0.004, 0.0105, 0.0050)):
        y = tete.devant(0.0, z).y
        etapes.append(((0, y - sortie + demi_epaisseur * 0.8, z), demi_largeur, demi_epaisseur))
    profil(os_, etapes, peau, cotes=10)
    for c in (-1, 1):
        # L'œil : un globe clair un peu enfoncé, l'iris foncé, la paupière du haut.
        x, z = c * 0.031, 1.703
        fond = tete.devant(x, z)
        centre = Vector((x, fond.y + 0.0085, z))
        petite_boule(os_, centre, (0.0118, 0.0118, 0.0118), "BlancOeil", cotes=10, rangs=7)
        petite_boule(os_, centre + Vector((0, -0.0106, 0.0002)), (0.0062, 0.0026, 0.0062), "Iris",
                     cotes=8, rangs=5)
        paupiere = petite_boule(os_, centre + Vector((0, 0.0005, 0.0)), (0.0135, 0.0134, 0.0130), peau,
                                cotes=12, rangs=8, tourne=(-12, 0, 0))
        couper_le_bas(paupiere, centre.z + 0.0008)
        # L'oreille : une coquille aplatie, penchée vers l'arrière.
        bord = tete.cote(0.010, 1.692, c)
        petite_boule(os_, (bord.x + c * 0.004, 0.012, 1.690), (0.008, 0.019, 0.029), peau,
                     cotes=10, rangs=7, tourne=(-14, 0, c * -12))
        petite_boule(os_, (bord.x + c * 0.008, 0.016, 1.694), (0.004, 0.012, 0.020), peau,
                     cotes=8, rangs=6, tourne=(-14, 0, c * -12))
        if sourcils:
            avant = tete.devant(c * 0.032, 1.722)
            epais = 0.0042 if sourcils_fins else 0.0062
            boite(os_, (c * 0.032, avant.y + 0.0015, 1.722), (0.032, 0.007, epais), cheveux,
                  biseau=0.0018, tourne=(4, c * 7, c * -14))
    # La bouche : des lèvres à peine plus sombres que la peau.
    avant = tete.devant(0.0, 1.636)
    boite(os_, (0, avant.y + 0.0030, 1.636), (0.038, 0.0065, 0.0075), levres, biseau=0.0030,
          effile=(0.85, 1.0))
    return objet


def couper_le_bas(objet, z):
    """Enlève le bas d'une petite pièce (sous la hauteur z)."""
    bm = bmesh.new()
    bm.from_mesh(objet.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                           plane_co=(0, 0, z), plane_no=(0, 0, -1), clear_outer=True)
    bm.to_mesh(objet.data)
    bm.free()


# Les lisières des cheveux, selon où l'on regarde (avant = 1 : le visage,
# avant = 0 : au-dessus de l'oreille, avant = -1 : la nuque).
# Chaque ligne : (avant, hauteur de la lisière sur la boule de rayon 1).
LISIERE_COURTE = [(-1.0, -0.62), (-0.50, -0.50), (-0.20, 0.18), (0.08, 0.24), (0.20, 0.02),
                  (0.34, 0.10), (0.50, 0.44), (0.70, 0.52), (1.0, 0.52)]
LISIERE_COIFFE = [(-1.0, -0.86), (-0.3, -0.72), (0.15, -0.60), (0.36, -0.45), (0.46, 0.22),
                  (0.62, 0.40), (1.0, 0.42)]
LISIERE_BARBE = [(-0.30, -0.04), (0.20, -0.02), (0.50, -0.24), (0.80, -0.36), (1.0, -0.38)]


def cheveux(tete, materiau, epaisseur=0.010, lisiere=LISIERE_COURTE, bataille=0.0, nom="Cheveux"):
    """Des cheveux en coque sur le crâne. `bataille` : des mèches en désordre."""
    def ecart(u):
        x, y, z = u
        bord = suivre_la_table(lisiere, -y)
        dedans = lisser((z - bord) / 0.14)
        e = epaisseur + 0.006 * max(z, 0.0)
        e += 0.0025 * math.sin(x * 31.0 + y * 7.0) * math.sin(z * 27.0 - y * 11.0)   # Des mèches.
        if bataille:
            e += bataille * (0.5 + 0.5 * math.sin(x * 23.0 + z * 7.0) * math.sin(y * 19.0 - z * 5.0))
        return e * dedans - 0.004 * (1 - dedans)
    return tete.surface(ecart, materiau, nom, fine=True)


def barbe(tete, materiau, longueur=0.010, menton=0.016, moustache=True, nom="Barbe"):
    """Une barbe en coque : les joues, le menton, sous la mâchoire."""
    def ecart(u):
        x, y, z = u
        avant = -y
        if avant < -0.32:
            return -0.004
        bord = suivre_la_table(LISIERE_BARBE, avant)
        dedans = lisser((bord - z) / 0.14) * lisser((avant + 0.32) / 0.18)
        e = longueur * (0.55 + 0.45 * max(avant, 0.0))
        e += menton * cloche(z + 0.95, 0.28) * max(avant, 0.0) * cloche(x, 0.45)
        # La bouche reste visible.
        trou = cloche(x, 0.30) * cloche(z + 0.53, 0.07) * max(avant, 0.0)
        if not moustache:
            trou = max(trou, cloche(x, 0.35) * cloche(z + 0.45, 0.12) * max(avant, 0.0))
        dedans *= 1 - 0.95 * trou
        return e * dedans - 0.004 * (1 - dedans)
    return tete.surface(ecart, materiau, nom, fine=True)


# --- Les habits ------------------------------------------------------------

def poids_de_jupe(p, avec_tibias=False, force=0.92):
    """Les os d'un point de jupe, de robe ou de tunique, sous la taille.

    En haut, le tissu suit le bassin. Plus on descend, plus il suit les
    cuisses : la cuisse gauche pour le côté gauche, la droite pour le côté
    droit, un mélange des deux devant et derrière (le tissu tendu entre les
    genoux). Tout en bas d'une robe longue, un peu des tibias aussi.
    force : la part des cuisses tout en bas (moins pour une robe longue, qui
    doit rester ample au lieu de s'ouvrir comme un pantalon)."""
    cuisses = force * lisser((1.00 - p.z) / 0.40)
    # Pile au milieu (devant, derrière), le tissu suit un peu plus le bassin :
    # sinon il remonte en pointe entre les jambes.
    cuisses *= 1 - 0.75 * cloche(p.x, 0.05)
    gauche = lisser((p.x + 0.09) / 0.18)
    poids = {"DEF-hips": 1.0 - cuisses,
             "DEF-thigh.L": cuisses * gauche, "DEF-thigh.R": cuisses * (1 - gauche)}
    if avec_tibias:
        tibias = 0.50 * lisser((0.52 - p.z) / 0.36)
        for cote in (".L", ".R"):
            w = poids["DEF-thigh" + cote]
            poids["DEF-thigh" + cote] = w * (1 - tibias)
            poids["DEF-shin" + cote] = w * tibias
    return poids


class Habit:
    """Un habit fait d'anneaux posés autour d'un axe.

    Pour chaque anneau, on cherche la peau dans chaque direction, et on pose
    le tissu un peu plus loin (`aisance`). `forme(angle, h)` peut imposer un
    rayon plus grand (une jupe qui s'évase). L'habit garde ses anneaux : une
    ceinture ou un tablier peuvent ensuite se poser dessus."""

    def __init__(self, peau, centre, direction, hauteurs, aisance, cotes=32, forme=None,
                 portee=0.5, plis=None, angles=None, decale=None):
        self.hauteurs = hauteurs
        # decale(angle, h) : remonte (ou descend) un point de l'anneau, pour un
        # bord qui n'est pas à plat (une pèlerine plus courte sur les épaules).
        self.decale = decale or (lambda a, h: 0.0)
        self.cotes = cotes
        self.centre = centre          # centre(h) : le milieu de l'anneau à la hauteur h.
        self.direction = direction    # direction(angle, h) : vers où regarde l'angle.
        self.angles = angles or [2 * math.pi * i / cotes for i in range(cotes)]
        grille = []
        for h_anneau in hauteurs:
            rangee = []
            for a in self.angles:
                h = h_anneau + self.decale(a, h_anneau)
                d = peau.distance(centre(h), direction(a, h), portee)
                r = (d + aisance(h)) if d is not None else 0.0
                if forme is not None:
                    r = max(r, forme(a, h))
                rangee.append(r if r > 0 else 0.05)
            grille.append(remonter_les_creux(rangee))
        # On lisse aussi d'un anneau à l'autre (toujours sans rentrer).
        for _ in range(2):
            nouvelle = [list(r) for r in grille]
            for i in range(1, len(grille) - 1):
                for j in range(len(self.angles)):
                    moyenne = 0.25 * grille[i - 1][j] + 0.5 * grille[i][j] + 0.25 * grille[i + 1][j]
                    nouvelle[i][j] = max(grille[i][j], moyenne)
            grille = nouvelle
        if plis is not None:
            for i, h in enumerate(hauteurs):
                for j, a in enumerate(self.angles):
                    grille[i][j] *= 1.0 + plis(a, h)
        self.rayons = grille

    def _entre(self, h):
        """Entre quels anneaux se trouve la hauteur h, et à quelle distance du premier."""
        hs = self.hauteurs
        for k in range(len(hs) - 1):
            if min(hs[k], hs[k + 1]) <= h <= max(hs[k], hs[k + 1]):
                return k, (h - hs[k]) / (hs[k + 1] - hs[k])
        return (0, 0.0) if abs(h - hs[0]) < abs(h - hs[-1]) else (len(hs) - 2, 1.0)

    def rayon(self, a, h):
        """Le rayon de l'habit à l'angle a et à la hauteur h (entre les anneaux)."""
        i, t = self._entre(h)
        n = len(self.angles)
        position = (a % (2 * math.pi)) / (2 * math.pi / n)
        j = int(position) % n
        k = (j + 1) % n
        s = position - int(position)
        bas = self.rayons[i][j] * (1 - s) + self.rayons[i][k] * s
        haut = self.rayons[i + 1][j] * (1 - s) + self.rayons[i + 1][k] * s
        return bas * (1 - t) + haut * t

    def point(self, a, h, ecart=0.0):
        """Un point posé sur l'habit (comme sur ses faces : on suit la ligne droite
        d'un anneau à l'autre, pas la vraie forme du corps entre les deux)."""
        i, t = self._entre(h)
        h0, h1 = self.hauteurs[i], self.hauteurs[i + 1]
        centre = self.centre(h0) * (1 - t) + self.centre(h1) * t
        return centre + self.direction(a, h) * (self.rayon(a, h) + ecart)

    def anneaux(self, ecart=0.0):
        resultat = []
        for i, h_anneau in enumerate(self.hauteurs):
            anneau = []
            for j, a in enumerate(self.angles):
                h = h_anneau + self.decale(a, h_anneau)
                anneau.append(self.centre(h) + self.direction(a, h) * (self.rayons[i][j] + ecart))
            resultat.append(anneau)
        return resultat


def axe_du_torse(a, h):
    """Vers où regarde l'angle a autour du torse : 0 = devant, 90° = sa gauche."""
    return Vector((math.sin(a), -math.cos(a), 0.0))


def mesurer_les_milieux(corps, choisir, axe_haut, pas=0.01):
    """Le milieu du corps (en Y et en Z pour les bras, en X et Y pour le reste),
    tranche par tranche. Rend une fonction h → milieu."""
    os_des_sommets = os_principal_des_sommets(corps)
    points = [corps.matrix_world @ s.co for s in corps.data.vertices]
    tranches = {}
    for p, nom in zip(points, os_des_sommets):
        if not choisir(nom, p):
            continue
        h = p.x if axe_haut == 'X' else p.z
        cle = int(round(h / pas))
        tranches.setdefault(cle, []).append(p)
    milieux = {}
    for cle, liste in tranches.items():
        milieux[cle] = Vector(((min(p.x for p in liste) + max(p.x for p in liste)) / 2,
                               (min(p.y for p in liste) + max(p.y for p in liste)) / 2,
                               (min(p.z for p in liste) + max(p.z for p in liste)) / 2))
    cles = sorted(milieux)
    # Un peu de lissage : les pièces du mannequin font des marches.
    lisses = {}
    for cle in cles:
        voisins_ = [milieux[c] for c in range(cle - 3, cle + 4) if c in milieux]
        lisses[cle] = sum(voisins_, Vector()) / len(voisins_)

    def milieu(h):
        cle = int(round(h / pas))
        cle = min(max(cle, cles[0]), cles[-1])
        while cle not in lisses:
            cle += 1
        return lisses[cle].copy()
    return milieu


def ourlet(anneaux, rentre, monte, centre_de):
    """Ajoute au bord d'un habit un repli vers l'intérieur : le tissu a une épaisseur."""
    dernier = anneaux[-1]
    repli = []
    for p in dernier:
        c = centre_de(p)
        vers = (p - c)
        vers.normalize()
        repli.append(p - vers * rentre + monte)
    return anneaux + [repli]


def coudre(habit, nom, materiau, poids_fn, ecart=0.0, ourlet_bas=None, ourlet_haut=None,
           adoucir=6, liste=None, ferme=True):
    """Transforme les anneaux d'un habit en objet, avec ses os.
    poids_fn(point) : les os d'un point de l'habit."""
    anneaux = habit.anneaux(ecart)
    if ourlet_haut is not None:
        anneaux = list(reversed(ourlet(list(reversed(anneaux)), *ourlet_haut)))
    if ourlet_bas is not None:
        anneaux = ourlet(anneaux, *ourlet_bas)
    sommets, faces = tisser(anneaux, ferme=ferme)
    melange = None
    if isinstance(poids_fn, tuple):
        poids_fn, melange = poids_fn
    poids = [poids_fn(p) for p in sommets]
    if adoucir:
        poids = adoucir_les_poids(poids, voisins(len(sommets), faces), adoucir)
    if melange is not None:
        poids = [melange(p, w) for p, w in zip(sommets, poids)]
    return creer_objet(nom, sommets, faces, materiau, poids, liste=liste)


class Corps:
    """Tout ce qu'il faut savoir sur le mannequin pour l'habiller."""

    def __init__(self, corps, cou):
        self.corps = corps
        self.cou = cou
        def torse(nom):
            return nom in ("DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003",
                           "DEF-neck", "DEF-shoulder.L", "DEF-shoulder.R")
        def jambes(nom):
            return "thigh" in nom or "shin" in nom
        # Pour poser le tissu du torse et des jupes : le torse et les jambes, pas les bras.
        self.peau_du_torse = Peau(corps, lambda nom: torse(nom) or jambes(nom), [cou])
        # Pour donner les os au tissu du torse : les bras comptent, près des épaules.
        self.os_du_torse = Peau(corps, lambda nom: torse(nom) or "upper_arm" in nom, [cou])
        self.milieu_du_torse = mesurer_les_milieux(
            corps, lambda nom, p: (torse(nom) or jambes(nom)) and abs(p.x) < 0.2, 'Z')
        self.bras = {}
        self.jambes = {}
        for cote in (".L", ".R"):
            def du_bras(nom, cote=cote):
                return nom.endswith(cote) and any(m in nom for m in ("shoulder", "upper_arm", "forearm"))
            def de_la_jambe(nom, cote=cote):
                return nom.endswith(cote) and any(m in nom for m in ("thigh", "shin", "foot"))
            self.bras[cote] = (Peau(corps, lambda nom, f=du_bras: f(nom) or "hand" in nom),
                               mesurer_les_milieux(corps, lambda nom, p, cote=cote: nom.endswith(cote)
                                                   and ("upper_arm" in nom or "forearm" in nom), 'X'))
            self.jambes[cote] = (Peau(corps, de_la_jambe),
                                 mesurer_les_milieux(corps, lambda nom, p, f=de_la_jambe: f(nom), 'Z'))

    def milieu(self, h):
        m = self.milieu_du_torse(h)
        return Vector((0.0, m.y, h))

    def poids_du_haut(self, avec_tibias=False, force=0.92):
        """Les os pour un habit du torse : comme la peau en haut, comme une jupe en bas.
        Rend deux fonctions : les os de la peau (qu'on adoucit ensuite d'un point à
        l'autre), puis le mélange avec les os de la jupe (qu'on n'adoucit pas, pour
        garder bien nette la séparation entre la cuisse gauche et la droite)."""
        def melange(p, haut):
            if p.z > 1.10:
                return haut
            return melanger(poids_de_jupe(p, avec_tibias, force), haut, lisser((p.z - 0.98) / 0.12))
        return self.os_du_torse.poids, melange

    def tunique(self, hauteurs, aisance, forme=None, plis=None, cotes=32, decale=None):
        return Habit(self.peau_du_torse, self.milieu, axe_du_torse, hauteurs, aisance,
                     cotes=cotes, forme=forme, plis=plis, decale=decale)

    def manche(self, cote, debut, fin, aisance, forme=None, cotes=16, pas=0.035):
        """Une manche, du haut du bras (debut, en X) jusqu'à `fin`."""
        c = 1.0 if cote == ".L" else -1.0
        peau, milieu = self.bras[cote]
        n = max(int(round((fin - debut) / pas)), 2)
        hauteurs = [debut + (fin - debut) * i / n for i in range(n + 1)]
        def centre(h):
            m = milieu(c * h)
            return Vector((c * h, m.y, m.z))
        def direction(a, h):
            return Vector((0.0, -math.cos(a), math.sin(a)))
        def aisance_et_epaule(h):
            # Au départ de la manche (sous l'habit du torse), on la serre : quand
            # le bras retombe, elle ne ressort pas par-dessus l'épaule.
            return aisance(h) - 0.018 * (1 - lisser((h - 0.15) / 0.12))
        return Habit(peau, centre, direction, hauteurs, aisance_et_epaule, cotes=cotes, forme=forme,
                     portee=0.25)

    def jambiere(self, cote, haut, bas, aisance, forme=None, cotes=16, pas=0.04):
        """Un tube autour d'une jambe (pantalon, botte)."""
        peau, milieu = self.jambes[cote]
        n = max(int(round((haut - bas) / pas)), 2)
        hauteurs = [haut - (haut - bas) * i / n for i in range(n + 1)]
        def centre(h):
            m = milieu(h)
            return Vector((m.x, m.y, h))
        return Habit(peau, centre, axe_du_torse, hauteurs, aisance, cotes=cotes, forme=forme,
                     portee=0.25)


def centre_horizontal(corps_info):
    def centre_de(p):
        return corps_info.milieu(p.z)
    return centre_de


def centre_de_manche(habit):
    def centre_de(p):
        return habit.centre(abs(p.x))
    return centre_de


def ellipse(demi_largeur, demi_profondeur):
    """Le rayon d'une ellipse à l'angle a (0 = devant)."""
    def rayon(a):
        return 1.0 / math.sqrt((math.sin(a) / demi_largeur) ** 2 + (math.cos(a) / demi_profondeur) ** 2)
    return rayon


def jupe(taille_haut, z_taille, z_bas, largeur_bas, profondeur_bas, recule=0.0):
    """Une forme de jupe qui s'évase de la taille jusqu'en bas."""
    def forme(a, h):
        if h > z_taille:
            return 0.0
        t = (z_taille - h) / max(z_taille - z_bas, 0.01)
        t = min(max(t, 0.0), 1.0) ** 0.85
        largeur = taille_haut[0] + (largeur_bas - taille_haut[0]) * t
        profondeur = taille_haut[1] + (profondeur_bas - taille_haut[1]) * t
        return ellipse(largeur, profondeur)(a)
    return forme


def plis_de_jupe(z_debut, z_bas, force=0.05, nombre=9, phase=0.0):
    """Des plis verticaux qui se creusent vers le bas."""
    def plis(a, h):
        t = lisser((z_debut - h) / max(z_debut - z_bas, 0.01))
        return force * t * (0.6 * math.sin(nombre * a + phase) + 0.4 * math.sin(2.3 * nombre * a + 1.7))
    return plis


def hauteurs_du_torse(bas, haut=1.535):
    """Les hauteurs des anneaux d'un habit, serrées aux épaules."""
    hauteurs = [haut, 1.522, 1.508, 1.49, 1.47, 1.45, 1.425, 1.395, 1.36, 1.315, 1.265, 1.21, 1.15, 1.09, 1.04]
    hauteurs = [h for h in hauteurs if h <= haut]
    z = 0.99
    while z > bas + 0.02:
        hauteurs.append(z)
        z -= 0.055
    hauteurs.append(bas)
    return hauteurs


# --- Les pièces de tenue communes -----------------------------------------

def ceinture(info, habit, z, hauteur, materiau, suiveur, ecart=0.007, nom="Ceinture"):
    """Une bande autour de la taille, posée sur l'habit."""
    hauteurs = [z + hauteur / 2, z + hauteur / 2 - 0.004, z - hauteur / 2 + 0.004, z - hauteur / 2]
    anneaux = []
    for i, h in enumerate(hauteurs):
        e = ecart if i in (1, 2) else ecart - 0.004
        anneaux.append([habit.point(a, z, e) + Vector((0, 0, h - z)) for a in habit.angles])
    sommets, faces = tisser(anneaux)
    return creer_objet(nom, sommets, faces, materiau, [suiveur(p) for p in sommets])


def panneau(habit, h_haut, h_bas, colonnes, ecart, materiau, suiveur, nom="Tablier", bombe=0.0):
    """Un pan de tissu ou de cuir posé devant l'habit (un tablier).

    Ses points sont exactement ceux de l'habit (mêmes anneaux, mêmes angles),
    poussés un peu vers l'extérieur : ils reçoivent donc les mêmes os et le
    tablier bouge exactement comme l'habit, sans jamais passer dessous.
    colonnes : combien d'angles de l'habit de chaque côté du milieu."""
    n = len(habit.angles)
    rangs = [i for i, h in enumerate(habit.hauteurs) if h_bas - 1e-6 <= h <= h_haut + 1e-6]
    if isinstance(colonnes, tuple):
        # (première, dernière) : par exemple un gilet, ouvert devant.
        liste = list(range(colonnes[0], colonnes[1] + 1))
    else:
        liste = list(range(-colonnes, colonnes + 1))
    milieu, demi = (liste[0] + liste[-1]) / 2, max((liste[-1] - liste[0]) / 2, 1)
    anneaux = []
    for k, i in enumerate(rangs):
        h_anneau = habit.hauteurs[i]
        anneau = []
        for c in liste:
            j = c % n
            a = habit.angles[j]
            h = h_anneau + habit.decale(a, h_anneau)
            s = (c - milieu) / demi
            e = ecart + bombe * (1 - s * s) * k / max(len(rangs) - 1, 1)
            anneau.append(habit.centre(h) + habit.direction(a, h) * (habit.rayons[i][j] + e))
        anneaux.append(anneau)
    sommets, faces = tisser(anneaux, ferme=False)
    return creer_objet(nom, sommets, faces, materiau, [suiveur(p) for p in sommets])


def ruban(habit, chemin, largeur, ecart, materiau, suiveur, nom="Sangle"):
    """Une sangle posée à plat sur l'habit, le long d'un chemin de (angle, hauteur)."""
    centres = [habit.point(a, h, ecart) for a, h in chemin]
    sommets = []
    for i, (a, h) in enumerate(chemin):
        avant = centres[min(i + 1, len(centres) - 1)] - centres[max(i - 1, 0)]
        cote = avant.cross(habit.direction(a, h)).normalized() * (largeur / 2)
        sommets += [centres[i] - cote, centres[i] + cote]
    faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(chemin) - 1)]
    return creer_objet(nom, sommets, faces, materiau, [suiveur(p) for p in sommets])


def bottes(info, materiau, haut, aisance=0.010, revers=None):
    """Des bottes souples : le pied du mannequin est déjà couleur cuir, on ajoute
    la tige autour du mollet, avec un revers en haut."""
    for cote in (".L", ".R"):
        habit = info.jambiere(cote, haut, 0.075, lambda h: aisance + 0.004 * (h - 0.1) / 0.3,
                              cotes=14)
        peau = info.jambes[cote][0]
        milieu = info.jambes[cote][1]
        def centre_de(p, milieu=milieu):
            m = milieu(p.z)
            return Vector((m.x, m.y, p.z))
        coudre(habit, "Botte", materiau, peau.poids, ourlet_haut=(0.006, Vector((0, 0, -0.012)), centre_de))
        if revers:
            revers_ = info.jambiere(cote, haut + 0.012, haut - 0.05, lambda h: aisance + 0.010,
                                    cotes=14, pas=0.02)
            coudre(revers_, "Revers", revers, peau.poids,
                   ourlet_bas=(0.008, Vector((0, 0, 0.012)), centre_de))


def chaperon_sur_les_epaules(info, materiau, suiveur):
    """Le camail : un col de tissu ample autour du cou, qui couvre le haut de la
    poitrine et du dos. Sur les côtés, il s'arrête au-dessus des épaules : le
    personnage est fabriqué bras en croix, un tissu posé sur le bras serait
    traversé quand le bras retombe.
    suiveur : l'habit du dessous, dont le camail reprend les os (ils bougent ensemble)."""
    def aisance(h):
        return 0.030 + 0.012 * lisser((1.50 - h) / 0.12)
    def decale(a, h):
        cote = math.sin(a) ** 2
        return max(1.528 - h, 0.0) * cote ** 1.5
    hauteurs = [1.585, 1.565, 1.545, 1.525, 1.505, 1.48, 1.45, 1.42, 1.39, 1.36]
    habit = info.tunique(hauteurs, aisance, cotes=32, decale=decale)
    anneaux = ourlet(habit.anneaux(), 0.010, Vector((0, 0, 0.012)), centre_horizontal(info))
    anneaux = list(reversed(ourlet(list(reversed(anneaux)), 0.008, Vector((0, 0, -0.010)),
                                   centre_horizontal(info))))
    sommets, faces = tisser(anneaux)
    poids_ = adoucir_les_poids([suiveur(p) for p in sommets], voisins(len(sommets), faces), 2)
    return creer_objet("Camail", sommets, faces, materiau, poids_), habit


def capuche(info, tete, materiau, objets_tete):
    """Une capuche relevée : des anneaux autour de la tête, ouverts devant le visage."""
    peau = Peau(info.corps, lambda nom: nom in ("DEF-neck", "DEF-spine.003", "DEF-shoulder.L",
                                                "DEF-shoulder.R"), list(objets_tete) + [info.cou])
    hauteurs = [1.50, 1.53, 1.56, 1.59, 1.62, 1.65, 1.68, 1.71, 1.74, 1.77, 1.80, 1.825, 1.845]
    colonnes = 30
    anneaux = []
    for h in hauteurs:
        # L'ouverture du visage : grande à hauteur des yeux, fermée sous le menton.
        ouverture = math.radians(62) * lisser((h - 1.585) / 0.06) * lisser((1.785 - h) / 0.06)
        centre = Vector((0.0, 0.010, h))
        anneau = []
        for j in range(colonnes + 1):
            s = j / colonnes
            a = ouverture + s * (2 * math.pi - 2 * ouverture)
            d = axe_du_torse(a, h)
            r = peau.distance(centre, d, 0.45)
            arriere = max(-math.cos(a), 0.0)
            ample = 0.030 + 0.020 * arriere + 0.012 * lisser((1.58 - h) / 0.08)
            r = (r if r is not None else 0.04) + ample
            anneau.append(centre + d * r)
        anneaux.append(anneau)
    for anneau in anneaux:
        rayons = [(p - Vector((0, 0.010, p.z))).length for p in anneau]
        rayons = remonter_les_creux(rayons, ferme=False)
        for j, p in enumerate(anneau):
            d = (p - Vector((0, 0.010, p.z))).normalized()
            anneau[j] = Vector((0, 0.010, p.z)) + d * rayons[j]
    # Le sommet : la capuche se termine en pointe molle vers l'arrière.
    dernier = anneaux[-1]
    milieu = sum(dernier, Vector()) / len(dernier)
    for f, monte, recule in ((0.86, 0.010, 0.012), (0.64, 0.019, 0.030), (0.38, 0.024, 0.050),
                             (0.10, 0.026, 0.068)):
        anneaux.append([milieu + (p - milieu) * f + Vector((0, recule, monte)) for p in dernier])
    sommets, faces = tisser(anneaux, ferme=False)
    def poids(p):
        if p.z > 1.585:
            return {"DEF-head": 1.0}
        bas = info.os_du_torse.poids(p)
        return melanger(bas, {"DEF-head": 1.0}, lisser((p.z - 1.53) / 0.055))
    poids_ = adoucir_les_poids([poids(p) for p in sommets], voisins(len(sommets), faces), 3)
    objet = creer_objet("Capuche", sommets, faces, materiau, poids_)
    # On soude les points confondus (la couture sous le menton).
    bm = bmesh.new()
    bm.from_mesh(objet.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0008)
    bm.to_mesh(objet.data)
    bm.free()
    return objet


# --- Les six habitants -----------------------------------------------------
# Chacun : une fonction qui reçoit le corps (déjà préparé) et pose sa tête et
# ses habits. Elle rend les couleurs du mannequin (ce qui dépasse des habits)
# et ce que les habits cachent (« cache », voir cacher_sous_les_habits).

def manches_droites(info, materiau, fin, aisance, poignet=True):
    """Deux manches longues, avec un ourlet au poignet."""
    objets = []
    for cote in (".L", ".R"):
        c = 1 if cote == ".L" else -1
        manche = info.manche(cote, 0.15, fin, aisance)
        objets.append(coudre(manche, "Manche", materiau, info.bras[cote][0].poids,
                             ourlet_bas=(0.010, Vector((-c * 0.012, 0, 0)), centre_de_manche(manche))
                             if poignet else None))
    return objets


def manches_retroussees(info, materiau, fin, aisance, rouleau=0.022):
    """Deux manches roulées sur l'avant-bras (l'avant-bras reste nu)."""
    for cote in (".L", ".R"):
        c = 1 if cote == ".L" else -1
        manche = info.manche(cote, 0.15, fin, aisance)
        coudre(manche, "Manche", materiau, info.bras[cote][0].poids)
        bourrelet = info.manche(cote, fin - 0.028, fin + 0.018,
                                lambda h: rouleau + 0.010 * cloche(h - (fin - 0.004), 0.012), pas=0.0115)
        coudre(bourrelet, "Retrousse", materiau, info.bras[cote][0].poids,
               ourlet_bas=(0.014, Vector((-c * 0.006, 0, 0)), centre_de_manche(bourrelet)))


def ourlets(info):
    """Les replis du bas et du col d'une tunique (le tissu a une épaisseur)."""
    return {"ourlet_bas": (0.012, Vector((0, 0, 0.016)), centre_horizontal(info)),
            "ourlet_haut": (0.006, Vector((0, 0, -0.010)), centre_horizontal(info))}


def bonnet_sur(peau_tete, etages, materiau, recul=0.0):
    """Une coiffure ronde posée sur la tête : chaque étage (hauteur, ampleur)
    est ajusté aux cheveux dans 16 directions."""
    etapes = []
    for h, plus in etages:
        centre = Vector((0, recul * (h - etages[0][0]) / 0.1, h))
        rayons = []
        for i in range(16):
            a = 2 * math.pi * i / 16
            r = peau_tete.distance(centre, axe_du_torse(a, h), 0.3)
            rayons.append((r or 0.0) + plus)
        rx = max(rayons[4], rayons[12], 0.02)
        avant, arriere = max(rayons[0], 0.02), max(rayons[8], 0.02)
        # Large de partout : on prend le plus grand rayon trouvé, pour ne rien laisser dépasser.
        ry = max((avant + arriere) / 2, max(rayons) * 0.92)
        rx = max(rx, max(rayons) * 0.86)
        etapes.append(((0, centre.y + (arriere - avant) / 2, h), rx, ry))
    return etapes


def faire_paysan(info):
    """Le paysan : tunique de laine jusqu'à mi-cuisse, ceinture de corde,
    chausses, bottes souples, chaperon rabattu sur les épaules, barbe."""
    tete = Tete(largeur=0.072, machoire=0.26, menton=0.010)
    faire_la_tete(tete, "PeauHalee", "CheveuxChatains")
    cheveux(tete, "CheveuxChatains", epaisseur=0.009)
    barbe(tete, "CheveuxChatains", longueur=0.009, menton=0.016)

    hem = 0.62
    tunique = info.tunique(hauteurs_du_torse(hem),
                           lambda h: 0.009 + 0.012 * lisser((1.0 - h) / 0.3) - 0.006 * cloche(h - 1.42, 0.05),
                           forme=jupe((0.17, 0.15), 0.95, hem, 0.23, 0.19),
                           plis=plis_de_jupe(0.98, hem, 0.04, 8))
    corps_tunique = coudre(tunique, "Tunique", "LaineBrune", info.poids_du_haut(), **ourlets(info))
    manches = manches_droites(info, "LaineBrune", 0.725, lambda h: -0.008 + 0.022 * lisser((h - 0.35) / 0.35))
    suiveur = Suiveur(corps_tunique)
    ceinture(info, tunique, 1.005, 0.022, "CordeClaire", suiveur, nom="Corde")
    def noeud():
        # Le nœud de la corde et ses deux bouts qui pendent.
        p = tunique.point(math.radians(-25), 1.005, 0.016)
        petite_boule("DEF-hips", p, (0.018, 0.014, 0.016), "CordeClaire")
        tube("DEF-hips", p, p + Vector((-0.012, -0.012, -0.20)), 0.008, 0.007, "CordeClaire", cotes=6, lisse=True)
        tube("DEF-hips", p, p + Vector((0.010, -0.016, -0.16)), 0.008, 0.007, "CordeClaire", cotes=6, lisse=True)
    sur_un_habit(suiveur, noeud)
    # Le camail suit la tunique, et les manches là où il les touche (sur l'épaule).
    camail, _ = chaperon_sur_les_epaules(info, "VertOlive", Suiveur([corps_tunique] + manches))
    # La capuche rabattue : une poche de tissu froissée dans le dos.
    suiveur_camail = Suiveur(camail)
    def poche():
        coque("DEF-spine.003", (0, 0.170, 1.420), (0.100, 0.055, 0.085), "VertOlive",
              segments=14, anneaux=9)
        coque("DEF-spine.003", (0.01, 0.190, 1.355), (0.055, 0.035, 0.060), "VertOlive",
              segments=10, anneaux=7)
    sur_un_habit(suiveur_camail, poche)
    bottes(info, "CuirBottes", 0.33, revers="CuirClair")
    return {"main": "PeauHalee", "avant_bras": "LaineBrune", "bras": "LaineBrune", "cou": "PeauHalee",
            "torse": "LaineBrune", "cuisse": "Chausses", "tibia": "Chausses", "pied": "CuirBottes",
            "cache": cache_ordinaire(manches=0.70, cuisses=0.72, tibias=((0.11, 0.31),))}


def faire_paysanne(info):
    """La paysanne : robe longue, tablier clair, coiffe de lin, manches retroussées."""
    tete = Tete(largeur=0.069, profondeur=0.094, hauteur=0.111, machoire=0.30, menton=0.003,
                pommettes=1.3, carre=2.3)
    faire_la_tete(tete, "PeauClaire", "CheveuxChatains", levres="Levres", sourcils_fins=True)
    cheveux(tete, "CheveuxChatains", epaisseur=0.008,
            lisiere=[(-1.0, -0.6), (0.2, -0.2), (0.45, 0.24), (0.6, 0.30), (1.0, 0.30)])
    def ecart_coiffe(u):
        x, y, z = u
        bord = suivre_la_table(LISIERE_COIFFE, -y)
        dedans = lisser((z - bord) / 0.07)
        chignon = 0.034 * math.exp(-(1 - (0.70 * y + 0.62 * z) / 0.935) / 0.12)
        bourrelet = 0.009 * math.exp(-((z - bord - 0.10) / 0.07) ** 2)    # Le bord roulé.
        e = 0.016 + 0.005 * max(z, 0) + chignon + bourrelet
        e += 0.002 * math.sin(10 * math.atan2(x, -y) + 3 * z)            # De petits plis.
        return e * dedans - 0.004 * (1 - dedans)
    tete.surface(ecart_coiffe, "LinSale", "Coiffe", fine=True)

    hem = 0.045
    def aisance(h):
        # Les épaules et les bras plus fins que le mannequin (qui est un homme).
        return 0.008 + 0.010 * lisser((1.02 - h) / 0.25) - 0.016 * cloche(h - 1.42, 0.06)
    robe = info.tunique(hauteurs_du_torse(hem), aisance, forme=jupe((0.15, 0.13), 0.97, hem, 0.30, 0.27),
                        plis=plis_de_jupe(0.95, hem, 0.05, 9, 0.6))
    # La poitrine : on avance un peu l'avant du corsage.
    for i, h in enumerate(robe.hauteurs):
        for j, a in enumerate(robe.angles):
            if math.cos(a) > 0:
                robe.rayons[i][j] += 0.022 * cloche(h - 1.31, 0.07) * (cloche(a - 0.42, 0.36) + cloche(a + 0.42, 0.36))
    corps_robe = coudre(robe, "Robe", "RougeBrique", info.poids_du_haut(avec_tibias=True, force=0.70),
                        **ourlets(info))
    manches_retroussees(info, "RougeBrique", 0.56, lambda h: -0.006 + 0.008 * lisser((h - 0.3) / 0.2),
                        rouleau=0.012)
    suiveur = Suiveur(corps_robe)
    # Le tablier : de la taille jusqu'au bas du mollet, sur le devant.
    panneau(robe, 1.05, 0.25, 5, 0.010, "Lin", suiveur, bombe=0.008)
    ceinture(info, robe, 1.035, 0.030, "Lin", suiveur, ecart=0.014, nom="Cordon")
    def noeud():
        p = robe.point(math.pi, 1.035, 0.022)
        petite_boule("DEF-hips", p, (0.026, 0.014, 0.018), "Lin")
        tube("DEF-hips", p, p + Vector((0.015, 0.03, -0.22)), 0.012, 0.016, "Lin", cotes=6, lisse=True)
        tube("DEF-hips", p, p + Vector((-0.02, 0.03, -0.19)), 0.012, 0.016, "Lin", cotes=6, lisse=True)
    sur_un_habit(suiveur, noeud)
    return {"main": "PeauClaire", "avant_bras": "PeauClaire", "bras": "RougeBrique", "cou": "PeauClaire",
            "torse": "RougeBrique", "cuisse": "LaineBrune", "tibia": "LaineBrune", "pied": "CuirEpais",
            "cache": cache_ordinaire(manches=0.585, cuisses=0.0, tibias=((0.15, 1.0),))}


def faire_marchand(info):
    """Le marchand : cotte teinte jusqu'aux genoux, ceinture et bourse, bonnet."""
    tete = Tete(largeur=0.073, profondeur=0.098, machoire=0.24, menton=0.008)
    objet_tete = faire_la_tete(tete, "PeauMate", "CheveuxNoirs", levres="LevresSombres")
    tete_cheveux = cheveux(tete, "CheveuxNoirs", epaisseur=0.007)
    barbe(tete, "CheveuxNoirs", longueur=0.005, menton=0.010)
    # Le bonnet de feutre : un fond souple et rond, un bord roulé tout autour.
    peau_tete = Peau(info.corps, lambda nom: False, [objet_tete, tete_cheveux])
    etapes = bonnet_sur(peau_tete, ((1.752, 0.006), (1.772, 0.013), (1.797, 0.019), (1.822, 0.021),
                                    (1.840, 0.021)), "Feutre", recul=0.010)
    (x, y, h), rx, ry = etapes[-1]
    for f, monte in ((0.84, 0.011), (0.60, 0.019), (0.30, 0.024)):
        etapes.append(((0, y + 0.006, h + monte), rx * f, ry * f))
    profil("DEF-head", etapes, "Feutre", cotes=24)
    (x, y0, h0), rx0, ry0 = etapes[0]
    profil("DEF-head", [((0, y0, 1.744), rx0 + 0.006, ry0 + 0.006), ((0, y0, 1.758), rx0 + 0.014, ry0 + 0.014),
                        ((0, y0, 1.772), rx0 + 0.012, ry0 + 0.012), ((0, y0, 1.782), rx0 + 0.004, ry0 + 0.004)],
           "Feutre", cotes=24)

    hem = 0.47
    cotte = info.tunique(hauteurs_du_torse(hem),
                         lambda h: 0.009 + 0.014 * lisser((1.0 - h) / 0.3) - 0.006 * cloche(h - 1.42, 0.05),
                         forme=jupe((0.17, 0.15), 0.95, hem, 0.25, 0.21),
                         plis=plis_de_jupe(0.97, hem, 0.045, 10, 1.1))
    corps_cotte = coudre(cotte, "Cotte", "BleuDelave", info.poids_du_haut(), **ourlets(info))
    manches_droites(info, "BleuDelave", 0.735, lambda h: -0.008 + 0.032 * lisser((h - 0.45) / 0.28))
    suiveur = Suiveur(corps_cotte)
    ceinture(info, cotte, 1.02, 0.034, "CuirEpais", suiveur)
    def accessoires():
        boucle = cotte.point(0.0, 1.02, 0.014)
        boite("DEF-hips", boucle, (0.034, 0.008, 0.040), "Laiton", biseau=0.003)
        # La bourse, sur la hanche droite.
        p = cotte.point(math.radians(-62), 0.95, 0.040)
        coque("DEF-hips", p, (0.045, 0.030, 0.055), "CuirClair", segments=12, anneaux=8)
        tube("DEF-hips", p + Vector((0, 0, 0.05)), p + Vector((0, 0, 0.075)), 0.020, 0.012, "CuirClair", cotes=8)
        tube("DEF-hips", p + Vector((0, 0, 0.075)), cotte.point(math.radians(-62), 1.02, 0.012), 0.005, 0.005,
             "CuirEpais", cotes=6)
    sur_un_habit(suiveur, accessoires)
    # Les souliers : le pied du mannequin est déjà en cuir ; un petit col à la cheville.
    for cote in (".L", ".R"):
        habit = info.jambiere(cote, 0.15, 0.08, lambda h: 0.008, cotes=14, pas=0.02)
        coudre(habit, "Soulier", "CuirEpais", info.jambes[cote][0].poids)
    return {"main": "PeauMate", "avant_bras": "BleuDelave", "bras": "BleuDelave", "cou": "PeauMate",
            "torse": "BleuDelave", "cuisse": "RougeBrique", "tibia": "RougeBrique", "pied": "CuirEpais",
            "cache": cache_ordinaire(manches=0.71, cuisses=0.62)}


def faire_forgeron(info):
    """Le forgeron : chemise aux manches retroussées, grand tablier de cuir,
    gants, crâne rasé, barbe."""
    tete = Tete(largeur=0.075, profondeur=0.099, hauteur=0.117, machoire=0.18, menton=0.012,
                pommettes=0.8, carre=2.7)
    faire_la_tete(tete, "PeauSombre", "CheveuxNoirs", levres="LevresSombres")
    cheveux(tete, "BarbeNaissante", epaisseur=0.0022, nom="CraneRase")
    barbe(tete, "CheveuxNoirs", longueur=0.012, menton=0.030)

    hem = 0.93
    chemise = info.tunique(hauteurs_du_torse(hem), lambda h: 0.011, cotes=32)
    corps_chemise = coudre(chemise, "Chemise", "LinSale", info.poids_du_haut(),
                           ourlet_haut=ourlets(info)["ourlet_haut"])
    manches_retroussees(info, "LinSale", 0.47, lambda h: 0.008, rouleau=0.022)
    for cote in (".L", ".R"):
        c = 1 if cote == ".L" else -1
        # Les manchettes des gants, sur le poignet.
        gant = info.manche(cote, 0.665, 0.745, lambda h: 0.010 + 0.016 * lisser((0.72 - h) / 0.05), pas=0.02)
        coudre(gant, "Gant", "CuirClair", info.bras[cote][0].poids,
               ourlet_haut=(0.008, Vector((c * 0.008, 0, 0)), centre_de_manche(gant)))
    # Les braies (culotte de toile) qui dépassent sous la chemise.
    culotte = info.tunique(hauteurs_du_torse(0.80, haut=1.04), lambda h: 0.022,
                           forme=jupe((0.16, 0.14), 0.95, 0.80, 0.19, 0.16))
    coudre(culotte, "Braies", "LaineBrune", info.poids_du_haut())
    suiveur = Suiveur(corps_chemise)
    # Le tablier de cuir épais : du haut du torse jusqu'aux genoux. On coud
    # d'abord un habit invisible (le gabarit) : le tablier en reprend les points
    # et les os, pour suivre le corps comme une robe.
    tablier_habit = info.tunique(hauteurs_du_torse(0.50, haut=1.40), lambda h: 0.026,
                                 forme=jupe((0.17, 0.15), 0.96, 0.50, 0.22, 0.17))
    gabarit = coudre(tablier_habit, "_Gabarit", "CuirEpais", info.poids_du_haut(), liste=[])
    suiveur_tablier = Suiveur(gabarit)
    panneau(tablier_habit, 1.40, 1.04, 3, 0.004, "CuirEpais", suiveur_tablier, nom="Bavette")
    panneau(tablier_habit, 1.09, 0.50, 6, 0.006, "CuirEpais", suiveur_tablier, bombe=0.006)
    bpy.data.objects.remove(gabarit)
    # La sangle du cou : des coins de la bavette, par-dessus les épaules, derrière la nuque.
    chemin = []
    for t in range(9):
        chemin.append((math.radians(31 + 22 * t / 8), 1.395 + 0.110 * t / 8))
    for t in range(1, 12):
        chemin.append((math.radians(53 + 254 * t / 12), 1.505 + 0.012 * math.sin(math.pi * t / 12)))
    for t in range(9):
        chemin.append((math.radians(-53 + 22 * t / 8), 1.505 - 0.110 * t / 8))
    ruban(chemise, chemin, 0.024, 0.012, "CuirEpais", suiveur)
    ceinture(info, chemise, 1.045, 0.024, "CuirEpais", suiveur, ecart=0.034, nom="SangleTaille")
    bottes(info, "CuirBottes", 0.30)
    return {"main": "CuirClair", "avant_bras": "PeauSombre", "bras": "LinSale", "cou": "PeauSombre",
            "torse": "LinSale", "cuisse": "LaineBrune", "tibia": "LaineBrune", "pied": "CuirBottes",
            "cache": cache_ordinaire(cuisses=0.86, tibias=((0.11, 0.28),))}


def faire_moine(info):
    """Le moine : bure brune jusqu'aux pieds, capuche relevée, corde, sandales."""
    tete = Tete(largeur=0.072, machoire=0.28, menton=0.009)
    objet_tete = faire_la_tete(tete, "PeauRose", "CheveuxGris")
    tete_cheveux = cheveux(tete, "CheveuxGris", epaisseur=0.006)
    capuche(info, tete, "Bure", [objet_tete, tete_cheveux])

    hem = 0.06
    bure = info.tunique(hauteurs_du_torse(hem),
                        lambda h: 0.014 + 0.012 * lisser((1.0 - h) / 0.3) - 0.006 * cloche(h - 1.42, 0.05),
                        forme=jupe((0.18, 0.16), 0.97, hem, 0.29, 0.26),
                        plis=plis_de_jupe(1.05, hem, 0.05, 7, 2.0))
    corps_bure = coudre(bure, "Bure", "Bure", info.poids_du_haut(avec_tibias=True, force=0.70), **ourlets(info))
    manches = []
    for cote in (".L", ".R"):
        c = 1 if cote == ".L" else -1
        # Les manches larges, en cloche.
        manche = info.manche(cote, 0.15, 0.70, lambda h: 0.006,
                             forme=lambda a, h: 0.070 + 0.055 * lisser((h - 0.40) / 0.30))
        manches.append(coudre(manche, "Manche", "Bure", info.bras[cote][0].poids,
                              ourlet_bas=(0.012, Vector((-c * 0.015, 0, 0)), centre_de_manche(manche))))
    suiveur = Suiveur(corps_bure)
    chaperon_sur_les_epaules(info, "Bure", Suiveur([corps_bure] + manches))
    ceinture(info, bure, 1.03, 0.020, "CordeClaire", suiveur, ecart=0.010, nom="Corde")
    def bouts():
        p = bure.point(math.radians(30), 1.03, 0.018)
        bout = p + Vector((0.020, -0.030, -0.42))
        petite_boule("DEF-hips", p, (0.018, 0.014, 0.016), "CordeClaire")
        tube("DEF-hips", p, bout, 0.008, 0.008, "CordeClaire", cotes=6, lisse=True)
        tube("DEF-hips", p, p + Vector((0.040, -0.020, -0.36)), 0.008, 0.008, "CordeClaire", cotes=6, lisse=True)
        for k in (0.30, 0.60, 0.92):
            petite_boule("DEF-hips", p + (bout - p) * k, (0.012, 0.012, 0.012), "CordeClaire", cotes=6, rangs=4)
    sur_un_habit(suiveur, bouts)
    # Les sandales : une semelle et deux lanières sur chaque pied.
    for cote in (".L", ".R"):
        c = 1 if cote == ".L" else -1
        x = c * 0.098
        boite("DEF-foot" + cote, (x, 0.000, 0.006), (0.105, 0.20, 0.012), "CuirEpais", biseau=0.004)
        boite("DEF-toe" + cote, (x, -0.165, 0.006), (0.105, 0.09, 0.012), "CuirEpais", biseau=0.004)
        boite("DEF-foot" + cote, (x, -0.075, 0.048), (0.118, 0.022, 0.050), "CuirEpais", biseau=0.004,
              tourne=(-35, 0, 0))
        boite("DEF-foot" + cote, (x, 0.045, 0.065), (0.112, 0.090, 0.016), "CuirEpais", biseau=0.004)
    return {"main": "PeauRose", "avant_bras": "Bure", "bras": "Bure", "cou": "PeauRose",
            "torse": "Bure", "cuisse": "PeauRose", "tibia": "PeauRose", "pied": "PeauRose",
            "cache": cache_ordinaire(manches=0.68, cuisses=0.0, tibias=((0.15, 1.0),))}


def faire_palefrenier(info):
    """Le palefrenier : jeune, gilet de cuir sur chemise, pantalon, bottes,
    chapeau de paille, cheveux en bataille."""
    tete = Tete(largeur=0.071, profondeur=0.096, hauteur=0.115, machoire=0.30, menton=0.006)
    objet_tete = faire_la_tete(tete, "PeauClaire", "CheveuxRoux")
    tete_cheveux = cheveux(tete, "CheveuxRoux", epaisseur=0.010, bataille=0.010,
                           lisiere=[(-1.0, -0.66), (-0.45, -0.50), (-0.22, 0.10), (0.05, 0.22),
                                    (0.18, -0.06), (0.32, 0.02), (0.48, 0.32), (0.65, 0.36), (1.0, 0.36)])
    # Le chapeau de paille : une calotte basse et un large bord, posé sur les cheveux.
    peau_tete = Peau(info.corps, lambda nom: False, [objet_tete, tete_cheveux])
    etapes = bonnet_sur(peau_tete, ((1.772, 0.012), (1.797, 0.014), (1.825, 0.012), (1.848, 0.008)),
                        "PailleChapeau")
    (x, y, h), rx, ry = etapes[-1]
    etapes.append(((0, y, h + 0.010), rx * 0.80, ry * 0.80))
    etapes.append(((0, y, h + 0.014), rx * 0.30, ry * 0.30))
    profil("DEF-head", etapes, "PailleChapeau", cotes=24)
    (x, y0, h0), rx0, ry0 = etapes[0]
    profil("DEF-head", [((0, y0, 1.766), rx0 + 0.001, ry0 + 0.001),
                        ((0, y0, 1.776), rx0 + 0.003, ry0 + 0.003),
                        ((0, y0, 1.770), 0.150, 0.160), ((0, y0, 1.748), 0.190, 0.200),
                        ((0, y0, 1.754), 0.190, 0.200), ((0, y0, 1.777), 0.150, 0.160),
                        ((0, y0, 1.783), rx0 + 0.004, ry0 + 0.004)],
           "PailleChapeau", cotes=28, ferme=False)
    profil("DEF-head", [((0, y0, 1.776), rx0 + 0.005, ry0 + 0.005),
                        ((0, etapes[1][0][1], 1.797), etapes[1][1] + 0.004, etapes[1][2] + 0.004)],
           "CuirEpais", cotes=24, ferme=False)

    hem = 0.97
    chemise = info.tunique(hauteurs_du_torse(hem), lambda h: 0.010 - 0.004 * cloche(h - 1.42, 0.05), cotes=32)
    corps_chemise = coudre(chemise, "Chemise", "Lin", info.poids_du_haut(),
                           ourlet_haut=ourlets(info)["ourlet_haut"])
    manches_droites(info, "Lin", 0.70, lambda h: -0.004 + 0.018 * lisser((h - 0.35) / 0.25))
    # Le pantalon : le haut autour du bassin, puis un tube pour chaque jambe.
    haut_pantalon = info.tunique(hauteurs_du_torse(0.82, haut=1.05), lambda h: 0.018)
    pantalon = coudre(haut_pantalon, "Pantalon", "VertOlive", info.poids_du_haut())
    for cote in (".L", ".R"):
        # Un rayon minimal : la jambe du pantalon tombe droit, sans mouler le genou.
        jambe = info.jambiere(cote, 0.86, 0.36, lambda h: 0.010, cotes=16,
                              forme=lambda a, h: 0.066 + 0.010 * lisser((h - 0.55) / 0.3))
        coudre(jambe, "Jambe", "VertOlive", info.jambes[cote][0].poids, adoucir=10)
    bottes(info, "CuirBottes", 0.44, aisance=0.020, revers="CuirClair")
    # Le gilet de cuir, ouvert devant : il reprend les points de la chemise.
    suiveur = Suiveur(corps_chemise)
    panneau(chemise, 1.49, 1.04, (2, len(chemise.angles) - 2), 0.009, "CuirClair", suiveur, nom="Gilet")
    ceinture(info, haut_pantalon, 1.02, 0.030, "CuirEpais", Suiveur(pantalon), ecart=0.006)
    return {"main": "PeauClaire", "avant_bras": "Lin", "bras": "Lin", "cou": "PeauClaire",
            "torse": "Lin", "cuisse": "VertOlive", "tibia": "VertOlive", "pied": "CuirBottes",
            "cache": cache_ordinaire(manches=0.68, cuisses=0.0, tibias=((0.09, 1.0),))}


HABITANTS = [
    ("paysan", faire_paysan, None),
    ("paysanne", faire_paysanne, None),
    ("marchand", faire_marchand, None),
    ("forgeron", faire_forgeron, {"DEF-forearm.L": 0.8, "DEF-forearm.R": 0.8}),
    ("moine", faire_moine, None),
    ("palefrenier", faire_palefrenier, None),
]


# --- Ouvrir le pack, plusieurs fois ----------------------------------------

def ouvrir_un_mannequin():
    """Importe le pack et ne garde qu'un squelette « Rig » et son corps « Corps »."""
    avant_objets = set(bpy.data.objects)
    avant_gestes = set(bpy.data.actions)
    premier = len(bpy.data.actions) == 0
    bpy.ops.import_scene.gltf(filepath=PACK)
    nouveaux = set(bpy.data.objects) - avant_objets
    squelette = next(o for o in nouveaux if o.type == 'ARMATURE')
    corps = next(o for o in nouveaux if o.type == 'MESH' and o.parent == squelette)
    for objet in nouveaux - {squelette, corps}:
        bpy.data.objects.remove(objet)
    if not premier:
        # Les gestes sont déjà là depuis le premier import : on jette les doubles.
        for geste in set(bpy.data.actions) - avant_gestes:
            bpy.data.actions.remove(geste)
    if squelette.animation_data:
        squelette.animation_data.action = None
    for os_pose in squelette.pose.bones:
        os_pose.matrix_basis = Matrix.Identity(4)
    squelette.name = "Rig"
    corps.name = "Corps"
    corps.data.name = "Corps"
    return squelette, corps


def compter_les_triangles(objets):
    total = 0
    for objet in objets:
        objet.data.calc_loop_triangles()
        total += len(objet.data.loop_triangles)
    return total


def fabriquer(nom, fabriquer_l_habitant, gonfle):
    squelette, corps = ouvrir_un_mannequin()
    preparer_le_corps(corps, gonfle)
    cou = faire_le_cou()
    info = Corps(corps, cou)
    PIECES.clear()
    tenue = fabriquer_l_habitant(info)
    cou.data.materials[0] = MATERIAUX[tenue["cou"]]
    PIECES.append(cou)
    faire_les_mains(squelette, tenue["main"], gants=tenue["main"].startswith("Cuir"))
    cacher_sous_les_habits(corps, tenue["cache"])
    habiller_le_corps(corps, tenue)
    habits = reunir(list(PIECES), "Habits")
    accrocher(habits, squelette)
    PIECES.clear()
    triangles = compter_les_triangles([corps, habits])
    print("[villageois] %s : %d triangles" % (nom, triangles))
    exporter([squelette, corps, habits], os.path.join(DOSSIER_SORTIE, nom + ".glb"))
    # On renomme pour laisser la place au suivant, et on range dans une collection.
    collection = bpy.data.collections.new(nom)
    bpy.context.scene.collection.children.link(collection)
    for objet in (squelette, corps, habits):
        for c in list(objet.users_collection):
            c.objects.unlink(objet)
        collection.objects.link(objet)
        objet.name = objet.name.split(".")[0] + "_" + nom
    return squelette, triangles


# --- Les photos d'aperçu ---------------------------------------------------

VUES = [
    ("1_face", "Idle_Loop", 0, 0), ("2_trois_quarts", "Idle_Loop", 20, 35), ("3_dos", "Idle_Loop", 0, 180),
    ("4_marche_a", "Walk_Loop", 0, 90), ("5_marche_b", "Walk_Loop", 8, 90),
    ("6_marche_c", "Walk_Loop", 16, 75), ("7_marche_face", "Walk_Loop", 24, 25),
    ("8_marche_dos", "Walk_Loop", 12, 155),
    ("9_visage", "Idle_Loop", 10, 25, 1.25, 1.68, (0, 0, 1.66)),
    ("10_visage_profil", "Idle_Loop", 10, 80, 1.25, 1.68, (0, 0, 1.66)),
]
VUES_FORGERON = [
    ("11_frappe_a", "Sword_Attack", 8, -30), ("12_frappe_b", "Sword_Attack", 14, -30),
    ("13_frappe_c", "Sword_Attack", 20, 60), ("14_frappe_d", "Sword_Attack", 26, 120),
]


def assembler(fichiers, colonnes, sortie):
    """Colle plusieurs photos côte à côte dans une seule image."""
    images = [bpy.data.images.load(f) for f in fichiers]
    largeur, hauteur = images[0].size
    lignes = (len(images) + colonnes - 1) // colonnes
    grand = numpy.ones((lignes * hauteur, colonnes * largeur, 4), dtype=numpy.float32)
    for i, image in enumerate(images):
        pixels = numpy.empty(largeur * hauteur * 4, dtype=numpy.float32)
        image.pixels.foreach_get(pixels)
        ligne = lignes - 1 - i // colonnes
        colonne = i % colonnes
        grand[ligne * hauteur:(ligne + 1) * hauteur, colonne * largeur:(colonne + 1) * largeur] = \
            pixels.reshape(hauteur, largeur, 4)
    resultat = bpy.data.images.new("Planche", colonnes * largeur, lignes * hauteur)
    resultat.pixels.foreach_set(grand.ravel())
    resultat.filepath_raw = sortie
    resultat.file_format = 'PNG'
    resultat.save()
    for image in images:
        bpy.data.images.remove(image)
    bpy.data.images.remove(resultat)


def photographier_tout(squelettes):
    camera = installer_le_studio()
    scene = bpy.context.scene
    soleil = bpy.data.objects["Soleil"]
    soleil.data.color = (1.0, 0.93, 0.82)       # Un soleil de plein jour, un peu chaud.
    soleil.data.energy = 4.0
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.50, 0.56, 0.65, 1)
    bpy.data.materials["Sol"].node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    scene.render.resolution_percentage = 50
    for nom, squelette in squelettes.items():
        for autre in squelettes.values():
            for objet in [autre] + list(autre.children):
                objet.hide_render = autre is not squelette
        dossier = os.path.join(DOSSIER_APERCUS, nom)
        vues = VUES + (VUES_FORGERON if nom == "forgeron" else [])
        photographier(squelette, dossier, vues, camera=camera)
        fichiers = [os.path.join(dossier, v[0] + ".png") for v in vues]
        assembler(fichiers[:10], 5, os.path.join(DOSSIER_APERCUS, "planche_" + nom + ".png"))
        if len(fichiers) > 10:
            assembler(fichiers[10:], 4, os.path.join(DOSSIER_APERCUS, "planche_" + nom + "_frappe.png"))
    # Les six côte à côte.
    for i, squelette in enumerate(squelettes.values()):
        squelette.location.x = (i - 2.5) * 0.95
        for objet in [squelette] + list(squelette.children):
            objet.hide_render = False
    scene.render.resolution_x, scene.render.resolution_y = 2400, 1000
    scene.render.resolution_percentage = 70
    for nom, geste, image, angle in (("tous_face", "Idle_Loop", 12, 0), ("tous_trois_quarts", "Walk_Loop", 6, 30)):
        for squelette in squelettes.values():
            atelier.jouer_le_geste(squelette, geste, image)
        a = math.radians(angle)
        camera.location = Vector((math.sin(a) * 9.0, -math.cos(a) * 9.0, 1.3))
        direction = Vector((0, 0, 0.92)) - camera.location
        camera.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = os.path.join(DOSSIER_APERCUS, "planche_" + nom + ".png")
        bpy.ops.render.render(write_still=True)
    for squelette in squelettes.values():
        atelier.jouer_le_geste(squelette, None, 0)
        squelette.location.x = 0.0
    for nom_objet in ("Soleil", "Camera", "Plane"):
        if nom_objet in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[nom_objet])


def principal():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Blender en français traduit aussi le nom des nœuds (« BSDF guidée ») :
    # atelier.py les cherche par leur nom anglais.
    bpy.context.preferences.view.use_translate_new_dataname = False
    bpy.context.preferences.filepaths.save_version = 0     # Pas de copie « .blend1 ».
    atelier.COULEURS.update(COULEURS_VILLAGEOIS)
    creer_materiaux()
    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    seuls = os.environ.get("VILLAGEOIS_SEULS", "")
    squelettes = {}
    for nom, fonction, gonfle in HABITANTS:
        if seuls and nom not in seuls.split(","):
            continue
        squelettes[nom], _ = fabriquer(nom, fonction, gonfle)
    if DOSSIER_APERCUS:
        photographier_tout(squelettes)
    chemin = os.path.abspath(os.path.join(DOSSIER_SORTIE, "..", "sources_blender", "villageois.blend"))
    bpy.ops.wm.save_as_mainfile(filepath=chemin)


if __name__ == "__main__":
    principal()
