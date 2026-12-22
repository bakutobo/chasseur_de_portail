# chateau.py : le château abandonné, le donjon qu'on nettoie salle par salle.
#
# Ambiance : crépuscule froid, pierre grise, ombres bleutées, feux orange.
# La seule couleur vive est celle de la magie (les cristaux du Néant, violet).
#
# Le décor est fait avec un KIT de pièces (voir « Le kit » plus bas) : murs
# avec ouvertures en arc, piliers, colonnes, escaliers droits et en
# colimaçon, paliers, balcons et balustrades, portes à double battant,
# herses, sols de dalles, créneaux. Le plan du château pose ces pièces.
#
# Les matières n'ont qu'une couleur ici : dans Godot, `chateau.gd` les
# remplace, par leur nom, par les vraies textures de assets/textures/chateau/.
#
# Pour refaire le fichier :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/chateau.py
#
# Il en sort assets/modeles/decor/chateau/chateau.glb, qui contient :
#   - Decor_<Lieu>      ce qu'on voit, un objet par lieu (Godot cache tout seul
#                       ce qui est hors de l'écran) ;
#   - Collisions-colonly  les murs, sols et rampes solides (invisibles) ;
#   - PorteTroneG/D     les deux battants de la salle du trône, à part pour
#                       pouvoir les claquer (origine sur les gonds) ;
#   - des repères vides : Torche_*, Brasero_*, Lustre_*, Bougies_*, Rayon_*,
#     Cristal_*, Trone, Faille, BossSol : Godot y pose les feux, les
#     lumières et la cinématique.
#
# Le plan (en mètres ; dans Blender X vers la droite, Y vers l'avant, Z en
# haut ; dans Godot, l'avant est -Z) :
#   y -70 → -14   l'approche, au pied du château ;
#   y -14 → -4    le gouffre et le pont-levis ;
#   y  -4 →  0    la porte fortifiée ;
#   y   0 → 30    la cour intérieure envahie             (salle 1, z = 0)
#   y  32 → 66    le grand hall et l'escalier monumental (salle 2, z = 0 → 6)
#   y  68 → 94    la galerie à l'étage                    (salle 3, z = 6)
#   y  94 → 105   la tour et son escalier en colimaçon    (z = 6 → -3)
#   y 105 → 128   la crypte                               (salle 4, z = -3)
#   y 128 → 142   l'escalier qui remonte, l'antichambre, la grande porte
#   y 142 → 186   la salle du trône                       (le boss, z = 0)
# Si on déplace un lieu ici, on change aussi le tableau SALLES de chateau.gd.

import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

ICI = os.path.dirname(os.path.abspath(__file__))
DOSSIER_SORTIE = os.path.join(os.path.dirname(ICI), "decor", "chateau")

# --- Les matières -----------------------------------------------------------
# (rouge, vert, bleu) linéaires, rugosité, métal, lueur. Godot remplace les
# principales par des textures (voir MATIERES dans chateau.gd).
MATIERES = {
    "PierreMur":    ((0.20, 0.205, 0.22), 0.92, 0.0, 0.0),
    "PierreSombre": ((0.10, 0.10, 0.11), 0.94, 0.0, 0.0),
    "Dalles":       ((0.17, 0.165, 0.16), 0.88, 0.0, 0.0),
    "PierreBrute":  ((0.15, 0.15, 0.155), 0.95, 0.0, 0.0),
    "TerreHerbe":   ((0.09, 0.08, 0.05), 1.0, 0.0, 0.0),
    "Bois":         ((0.10, 0.065, 0.04), 0.85, 0.0, 0.0),
    "BoisSombre":   ((0.045, 0.03, 0.02), 0.9, 0.0, 0.0),
    "Fer":          ((0.06, 0.06, 0.065), 0.55, 1.0, 0.0),
    "Or":           ((0.30, 0.21, 0.08), 0.45, 1.0, 0.0),
    "Tissu":        ((0.30, 0.27, 0.22), 0.97, 0.0, 0.0),
    "TissuRouge":   ((0.16, 0.02, 0.025), 0.97, 0.0, 0.0),
    "TissuNoir":    ((0.02, 0.02, 0.025), 0.97, 0.0, 0.0),
    "Tapis":        ((0.12, 0.018, 0.02), 0.98, 0.0, 0.0),
    "Lierre":       ((0.025, 0.045, 0.02), 0.9, 0.0, 0.0),
    "Buisson":      ((0.04, 0.05, 0.025), 0.95, 0.0, 0.0),
    "Os":           ((0.45, 0.40, 0.31), 0.7, 0.0, 0.0),
    "Cire":         ((0.55, 0.50, 0.38), 0.6, 0.0, 0.0),
    "Toile":        ((0.6, 0.6, 0.62), 1.0, 0.0, 0.0),
    "Corde":        ((0.2, 0.15, 0.09), 0.95, 0.0, 0.0),
    "Cristal":      ((0.45, 0.2, 1.0), 0.2, 0.0, 4.0),
    "Vitrail":      ((0.16, 0.2, 0.32), 0.3, 0.0, 1.2),
    "Braise":       ((1.0, 0.35, 0.08), 0.8, 0.0, 3.0),
    "Charbon":      ((0.015, 0.013, 0.012), 0.95, 0.0, 0.0),
}

LIEUX = ["Approche", "Porte", "Cour", "Hall", "Galerie", "Tour", "Crypte", "Passage", "Trone", "Lointain"]
PIECES = {lieu: [] for lieu in LIEUX}
COLLISIONS = []
REPERES = []
LIEU = "Approche"   # Le lieu en cours : les pièces suivantes y sont rangées.
MAT = {}


def creer_les_matieres():
    for nom, (couleur, rugosite, metal, lueur) in MATIERES.items():
        matiere = bpy.data.materials.new(nom)
        matiere.use_nodes = True
        shader = matiere.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*couleur, 1.0)
        shader.inputs["Roughness"].default_value = rugosite
        shader.inputs["Metallic"].default_value = metal
        if lueur > 0.0:
            shader.inputs["Emission Color"].default_value = (*couleur, 1.0)
            shader.inputs["Emission Strength"].default_value = lueur
        MAT[nom] = matiere


def lieu(nom):
    global LIEU
    LIEU = nom


# --- Fabriquer un objet à partir d'une forme -------------------------------

def _objet(bm, matiere, lisse=False, liste=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    maillage = bpy.data.meshes.new("Piece")
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new("Piece", maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(MAT[matiere])
    for face in maillage.polygons:
        face.use_smooth = lisse
    (PIECES[LIEU] if liste is None else liste).append(objet)
    return objet


def _cube(bm, centre, taille, rotation=None):
    geom = bmesh.ops.create_cube(bm, size=1.0)
    sommets = geom["verts"]
    m = Matrix.Translation(Vector(centre))
    if rotation is not None:
        m = m @ rotation
    m = m @ Matrix.Diagonal((*taille, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=sommets)
    return sommets


def boite(centre, taille, matiere, rz=0.0, rx=0.0, ry=0.0, biseau=0.03, solide=False):
    """Une boîte aux arêtes adoucies. `solide` : on ne peut pas la traverser."""
    bm = bmesh.new()
    rotation = (Matrix.Rotation(math.radians(rz), 4, 'Z') @ Matrix.Rotation(math.radians(ry), 4, 'Y')
                @ Matrix.Rotation(math.radians(rx), 4, 'X'))
    _cube(bm, centre, taille, rotation)
    if biseau > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=biseau, segments=1, affect='EDGES', profile=0.5)
    objet = _objet(bm, matiere)
    if solide:
        collision(centre, taille, rz, rx, ry)
    return objet


def collision(centre, taille, rz=0.0, rx=0.0, ry=0.0):
    bm = bmesh.new()
    rotation = (Matrix.Rotation(math.radians(rz), 4, 'Z') @ Matrix.Rotation(math.radians(ry), 4, 'Y')
                @ Matrix.Rotation(math.radians(rx), 4, 'X'))
    _cube(bm, centre, taille, rotation)
    _objet(bm, "PierreMur", liste=COLLISIONS)


def cylindre(depart, arrivee, r1, r2, matiere, cotes=16, lisse=True, solide=False):
    depart, arrivee = Vector(depart), Vector(arrivee)
    axe = arrivee - depart
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=cotes, radius1=r1, radius2=r2, depth=axe.length)
    m = Matrix.Translation((depart + arrivee) / 2) @ axe.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    objet = _objet(bm, matiere, lisse)
    if solide:
        r = max(r1, r2)
        collision(((depart + arrivee) / 2), (r * 1.6, r * 1.6, axe.length))
    return objet


def caillou(centre, rayons, matiere="PierreBrute", bosses=0.25, finesse=1, solide=False):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=finesse, radius=1.0)
    for v in bm.verts:
        k = 1.0 + random.uniform(-bosses, bosses)
        v.co = Vector((v.co.x * rayons[0] * k, v.co.y * rayons[1] * k, v.co.z * rayons[2] * k))
    rotation = Matrix.Rotation(random.uniform(0, math.tau), 4, 'Z')
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(centre)) @ rotation, verts=bm.verts[:])
    objet = _objet(bm, matiere, lisse=False)
    if solide:
        collision(centre, (rayons[0] * 1.5, rayons[1] * 1.5, rayons[2] * 2.0))
    return objet


def prisme(profil, v0, v1, repere, matiere, liste=None, lisse=False):
    """Une forme plate (liste de points (u, z), dans l'ordre) épaissie de v0 à v1.
    `repere` : la matrice qui envoie (u, v, z) dans le monde."""
    bm = bmesh.new()
    avant = [bm.verts.new(repere @ Vector((u, v0, z))) for u, z in profil]
    arriere = [bm.verts.new(repere @ Vector((u, v1, z))) for u, z in profil]
    bm.faces.new(avant)
    bm.faces.new(list(reversed(arriere)))
    n = len(profil)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((avant[i], avant[j], arriere[j], arriere[i]))
    return _objet(bm, matiere, lisse, liste)


def repere_mur(p0, p1):
    """La matrice d'un mur qui va de p0 à p1 (au sol) : u le long du mur,
    v à travers, z en haut."""
    p0, p1 = Vector((*p0, 0.0)), Vector((*p1, 0.0))
    u = (p1 - p0).normalized()
    v = Vector((-u.y, u.x, 0.0))
    m = Matrix.Identity(4)
    m.col[0][:3] = u
    m.col[1][:3] = v
    m.col[2][:3] = (0.0, 0.0, 1.0)
    m.col[3][:3] = p0
    return m


# --- Le kit -----------------------------------------------------------------

def mur(p0, p1, z0, z1, epaisseur, ouvertures=(), matiere="PierreMur", plinthe=True, creneaux=False):
    """Un mur droit de p0 à p1, de la hauteur z0 à z1. Chaque ouverture :
    (milieu le long du mur, largeur, hauteur, en_arc). Une ouverture en arc a
    un demi-cercle en haut. Le mur est solide, sauf dans ses ouvertures."""
    repere = repere_mur(p0, p1)
    longueur = (Vector(p1) - Vector(p0)).length
    e = epaisseur / 2.0
    debut = 0.0
    morceaux = []
    for ouverture in sorted(ouvertures):
        milieu, largeur, hauteur, en_arc = ouverture[:4]
        appui = ouverture[4] if len(ouverture) > 4 else 0.0   # une fenêtre : du mur dessous
        morceaux.append((debut, milieu - largeur / 2.0))
        r = largeur / 2.0
        haut_trou = z0 + appui + hauteur
        if appui > 0.0:
            _boite_locale(repere, milieu, largeur, z0, z0 + appui, e, matiere)
            _collision_locale(repere, milieu, largeur, z0, z0 + appui, e)
            # L'appui de la fenêtre, en pierre sombre, qui dépasse un peu.
            _boite_locale(repere, milieu, largeur + 0.3, z0 + appui - 0.15, z0 + appui, e + 0.15, "PierreSombre")
        # Au-dessus de l'ouverture : un linteau, ou un arc.
        if en_arc:
            naissance = haut_trou - r
            _remplir_arc(repere, milieu, r, naissance, z1, e, matiere)
            _voussoirs(repere, milieu, r, naissance, e, matiere)
            _collision_locale(repere, milieu, largeur, naissance + r * 0.7, z1, e)
        else:
            _boite_locale(repere, milieu, largeur, haut_trou, z1, e, matiere)
            _collision_locale(repere, milieu, largeur, haut_trou, z1, e)
        debut = milieu + largeur / 2.0
    morceaux.append((debut, longueur))
    for a, b in morceaux:
        if b - a > 0.01:
            _boite_locale(repere, (a + b) / 2.0, b - a, z0, z1, e, matiere)
            _collision_locale(repere, (a + b) / 2.0, b - a, z0, z1, e)
            if plinthe and b - a > 0.6:
                for cote in (-1, 1):
                    _boite_locale(repere, (a + b) / 2.0, b - a, z0, z0 + 0.45, 0.12, "PierreSombre",
                                  v_centre=cote * (e + 0.06))
    if creneaux:
        pas = 1.6
        n = int(longueur / pas)
        for i in range(n):
            if i % 2 == 0:
                _boite_locale(repere, (i + 0.5) * longueur / n, longueur / n * 0.95, z1, z1 + 1.1, e,
                              matiere)


def _boite_locale(repere, u, largeur, z0, z1, e, matiere, v_centre=0.0):
    centre = repere @ Vector((u, v_centre, (z0 + z1) / 2.0))
    rz = math.degrees(math.atan2(repere.col[0][1], repere.col[0][0]))
    boite(centre, (largeur, 2.0 * e, z1 - z0), matiere, rz=rz, biseau=0.02)


def _collision_locale(repere, u, largeur, z0, z1, e):
    centre = repere @ Vector((u, 0.0, (z0 + z1) / 2.0))
    rz = math.degrees(math.atan2(repere.col[0][1], repere.col[0][0]))
    collision(centre, (largeur, 2.0 * e, z1 - z0), rz)


def _remplir_arc(repere, milieu, r, naissance, z_haut, e, matiere, pas=10):
    """Le mur au-dessus d'une ouverture en arc (deux moitiés)."""
    for cote in (-1, 1):
        points = []
        for i in range(pas + 1):
            a = math.pi / 2.0 * i / pas            # 0 = le haut de l'arc
            points.append((milieu + cote * r * math.sin(a), naissance + r * math.cos(a)))
        coin_bas = (milieu + cote * r, z_haut)
        coin_haut = (milieu, z_haut)
        profil = [coin_haut] + points + [coin_bas] if cote > 0 else [coin_bas] + list(reversed(points)) + [coin_haut]
        prisme(profil, -e, e, repere, matiere)


def _voussoirs(repere, milieu, r, naissance, e, matiere, n=9):
    """Les pierres taillées qui dessinent l'arc, un peu en relief."""
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        u = milieu + math.cos(a) * (r + 0.25)
        z = naissance + math.sin(a) * (r + 0.25)
        centre = repere @ Vector((u, 0.0, z))
        rz = math.degrees(math.atan2(repere.col[0][1], repere.col[0][0]))
        # La pierre suit l'arc : on la tourne autour de l'axe du mur.
        bm = bmesh.new()
        rot = (Matrix.Rotation(math.radians(rz), 4, 'Z')
               @ Matrix.Rotation(-(a - math.pi / 2.0), 4, 'Y'))
        _cube(bm, centre, (math.pi * r / n * 0.92, 2 * e + 0.14, 0.5), rot)
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.03, segments=1, affect='EDGES', profile=0.5)
        _objet(bm, "PierreSombre" if i % 2 else matiere)


def sol(x0, x1, y0, y1, z, matiere="Dalles", epaisseur=0.6, solide=True):
    boite(((x0 + x1) / 2, (y0 + y1) / 2, z - epaisseur / 2), (x1 - x0, y1 - y0, epaisseur), matiere,
          biseau=0.0, solide=solide)


def plafond(x0, x1, y0, y1, z, matiere="PierreMur", epaisseur=0.8):
    boite(((x0 + x1) / 2, (y0 + y1) / 2, z + epaisseur / 2), (x1 - x0, y1 - y0, epaisseur), matiere,
          biseau=0.0)


def colonne(x, y, z0, hauteur, rayon=0.6, matiere="PierreMur"):
    """Une colonne ronde avec sa base et son chapiteau."""
    boite((x, y, z0 + 0.25), (rayon * 2.6, rayon * 2.6, 0.5), "PierreSombre", biseau=0.05)
    boite((x, y, z0 + 0.62), (rayon * 2.3, rayon * 2.3, 0.25), matiere, biseau=0.05)
    cylindre((x, y, z0 + 0.7), (x, y, z0 + hauteur - 0.8), rayon, rayon * 0.92, matiere, cotes=18)
    cylindre((x, y, z0 + hauteur - 0.8), (x, y, z0 + hauteur - 0.4), rayon * 0.95, rayon * 1.35,
             "PierreSombre", cotes=18)
    boite((x, y, z0 + hauteur - 0.2), (rayon * 2.9, rayon * 2.9, 0.4), matiere, biseau=0.05)
    collision((x, y, z0 + hauteur / 2), (rayon * 1.9, rayon * 1.9, hauteur))


def pilier(x, y, z0, hauteur, largeur=1.0, matiere="PierreMur", solide=True):
    boite((x, y, z0 + hauteur / 2), (largeur, largeur, hauteur), matiere, biseau=0.05, solide=solide)
    boite((x, y, z0 + 0.2), (largeur + 0.3, largeur + 0.3, 0.4), "PierreSombre", biseau=0.05)
    boite((x, y, z0 + hauteur - 0.2), (largeur + 0.3, largeur + 0.3, 0.4), "PierreSombre", biseau=0.05)


def rampe_solide(x0, x1, y0, y1, z0, z1, dessous=None):
    """Une rampe invisible de (y0, z0) à (y1, z1) : c'est elle qu'on monte, les
    marches qu'on voit sont posées dessus."""
    if dessous is None:
        dessous = min(z0, z1) - 0.6
    bm = bmesh.new()
    p = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z1), (x0, y1, z1),
         (x0, y0, dessous), (x1, y0, dessous), (x1, y1, dessous), (x0, y1, dessous)]
    v = [bm.verts.new(c) for c in p]
    for f in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
        bm.faces.new([v[i] for i in f])
    _objet(bm, "PierreMur", liste=COLLISIONS)


def escalier_droit(x0, x1, y0, y1, z0, z1, matiere="Dalles", joues=True, marches=0):
    """Des marches le long de Y, de (y0, z0) à (y1, z1). Rampe solide dessous,
    joues de pierre sur les côtés. `marches` : leur nombre (0 : une tous les 20 cm)."""
    n = marches or max(1, int(abs(z1 - z0) / 0.2))
    profondeur = (y1 - y0) / n
    montee = (z1 - z0) / n
    for i in range(n):
        y = y0 + profondeur * (i + 0.5)
        haut = z0 + montee * (i + 1)
        bas = min(z0, z1) - 0.2
        boite(((x0 + x1) / 2, y, (haut + bas) / 2), (x1 - x0, abs(profondeur) + 0.02, haut - bas),
              matiere if i % 2 == 0 else "PierreMur", biseau=0.025)
    rampe_solide(x0, x1, y0, y1, z0, z1)
    if joues:
        for x in (x0 - 0.35, x1 + 0.35):
            prisme([(y0, min(z0, z1) - 0.2), (y1, min(z0, z1) - 0.2), (y1, z1 + 1.0), (y0, z0 + 1.0)],
                   -0.35, 0.35, Matrix(((0, 1, 0, x), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1))),
                   "PierreSombre")
            collision((x, (y0 + y1) / 2, max(z0, z1) / 2 + 1.0), (0.7, abs(y1 - y0), max(z0, z1) + 3.0))


def balustrade(p0, p1, z, matiere="PierreMur", solide=True):
    """Une main courante sur de petits balustres."""
    p0, p1 = Vector((*p0, z)), Vector((*p1, z))
    d = p1 - p0
    rz = math.degrees(math.atan2(d.y, d.x))
    boite((p0 + p1) / 2 + Vector((0, 0, 1.0)), (d.length, 0.35, 0.18), matiere, rz=rz, biseau=0.03)
    boite((p0 + p1) / 2 + Vector((0, 0, 0.08)), (d.length, 0.4, 0.16), matiere, rz=rz, biseau=0.03)
    n = max(2, int(d.length / 0.45))
    for i in range(n + 1):
        c = p0 + d * (i / n)
        if random.random() < 0.08:
            continue   # Un balustre est tombé.
        cylindre(c + Vector((0, 0, 0.16)), c + Vector((0, 0, 0.92)), 0.09, 0.07, matiere, cotes=8)
    if solide:
        collision((p0 + p1) / 2 + Vector((0, 0, 0.8)), (d.length, 0.4, 1.6), rz)


def toit_conique(x, y, z, rayon, hauteur, casse=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=16, radius1=rayon, radius2=0.05, depth=hauteur)
    for v in bm.verts:
        if casse > 0 and v.co.z > 0 and random.random() < casse:
            v.co.z -= random.uniform(0.5, hauteur * 0.5)
    bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, z + hauteur / 2)), verts=bm.verts[:])
    _objet(bm, "PierreSombre")


def tour_ronde(x, y, rayon, z0, hauteur, toit=True, casse=0.3):
    cylindre((x, y, z0), (x, y, z0 + hauteur), rayon, rayon * 0.94, "PierreMur", cotes=20, lisse=False)
    collision((x, y, z0 + hauteur / 2), (rayon * 1.7, rayon * 1.7, hauteur))
    cylindre((x, y, z0 + hauteur), (x, y, z0 + hauteur + 0.5), rayon * 1.08, rayon * 1.08, "PierreSombre",
             cotes=20, lisse=False)
    for i in range(10):
        a = math.tau * i / 10
        boite((x + math.cos(a) * rayon, y + math.sin(a) * rayon, z0 + hauteur + 1.0),
              (1.0, 0.7, 1.0), "PierreMur", rz=math.degrees(a) + 90)
    for i in range(3):
        a = random.uniform(0, math.tau)
        z = z0 + hauteur * (0.35 + 0.2 * i)
        boite((x + math.cos(a) * rayon * 0.97, y + math.sin(a) * rayon * 0.97, z), (0.2, 0.3, 1.2),
              "Charbon", rz=math.degrees(a))   # meurtrières
    if toit:
        toit_conique(x, y, z0 + hauteur + 0.5, rayon * 1.15, rayon * 1.8, casse)


def creneaux_sur(x0, y0, x1, y1, z, epaisseur=0.8):
    d = Vector((x1 - x0, y1 - y0))
    n = int(d.length / 1.6)
    rz = math.degrees(math.atan2(d.y, d.x))
    for i in range(0, n, 2):
        t = (i + 0.5) / n
        boite((x0 + d.x * t, y0 + d.y * t, z + 0.55), (d.length / n * 0.95, epaisseur, 1.1), "PierreMur", rz=rz)


def repere(nom, position, direction=None):
    """Un point vide que Godot retrouve par son nom (une torche, un feu...).
    `direction` : vers où il regarde (pour un rayon de lumière)."""
    vide = bpy.data.objects.new(nom, None)
    bpy.context.scene.collection.objects.link(vide)
    vide.location = position
    if direction is not None:
        vide.rotation_mode = 'QUATERNION'
        # Dans Godot, un projecteur éclaire vers son -Z, qui est le +Y de Blender.
        vide.rotation_quaternion = Vector(direction).normalized().to_track_quat('Y', 'Z')
    REPERES.append(vide)
    return vide


COMPTEURS = {}


def numero(nom):
    COMPTEURS[nom] = COMPTEURS.get(nom, 0) + 1
    return "%s_%02d" % (nom, COMPTEURS[nom])


# --- Les objets du décor ----------------------------------------------------

def torche_murale(x, y, z, vers):
    """Une torche sur son support de fer, plantée dans un mur. `vers` : la
    direction (dx, dy) qui sort du mur."""
    d = Vector((vers[0], vers[1], 0.0)).normalized()
    base = Vector((x, y, z))
    boite(base, (0.25, 0.25, 0.35), "Fer", rz=math.degrees(math.atan2(d.y, d.x)), biseau=0.02)
    bout = base + d * 0.45 + Vector((0, 0, 0.35))
    cylindre(base + d * 0.1, bout, 0.04, 0.05, "Fer", cotes=6)
    cylindre(bout - Vector((0, 0, 0.2)), bout + Vector((0, 0, 0.25)), 0.045, 0.07, "Bois", cotes=8)
    cylindre(bout + Vector((0, 0, 0.2)), bout + Vector((0, 0, 0.34)), 0.08, 0.09, "Charbon", cotes=8)
    repere(numero("Torche"), bout + Vector((0, 0, 0.42)))


def brasero(x, y, z=0.0, haut=1.1):
    """Une vasque de fer sur trois pieds."""
    for i in range(3):
        a = math.tau * i / 3
        cylindre((x + math.cos(a) * 0.55, y + math.sin(a) * 0.55, z),
                 (x + math.cos(a) * 0.25, y + math.sin(a) * 0.25, z + haut - 0.2), 0.05, 0.05, "Fer", cotes=6)
    cylindre((x, y, z + haut - 0.25), (x, y, z + haut + 0.1), 0.25, 0.62, "Fer", cotes=16)
    cylindre((x, y, z + haut + 0.02), (x, y, z + haut + 0.12), 0.55, 0.5, "Charbon", cotes=16)
    collision((x, y, z + haut / 2), (1.0, 1.0, haut))
    repere(numero("Brasero"), (x, y, z + haut + 0.25))


def anneau(rayon, epaisseur, hauteur, matrice, matiere, segments=28):
    """Un anneau plat (le cercle de fer d'un lustre), posé par `matrice`."""
    bm = bmesh.new()
    exterieur, interieur = [], []
    for k in range(segments):
        a = math.tau * k / segments
        for r, liste in ((rayon, exterieur), (rayon - epaisseur, interieur)):
            liste.append((bm.verts.new((math.cos(a) * r, math.sin(a) * r, -hauteur / 2)),
                          bm.verts.new((math.cos(a) * r, math.sin(a) * r, hauteur / 2))))
    for k in range(segments):
        n = (k + 1) % segments
        e0, e1, i0, i1 = exterieur[k], exterieur[n], interieur[k], interieur[n]
        bm.faces.new((e0[0], e1[0], e1[1], e0[1]))
        bm.faces.new((i1[0], i0[0], i0[1], i1[1]))
        bm.faces.new((e0[1], e1[1], i1[1], i0[1]))
        bm.faces.new((i0[0], i1[0], e1[0], e0[0]))
    bmesh.ops.transform(bm, matrix=matrice, verts=bm.verts[:])
    return _objet(bm, matiere)


RAYON_LUSTRE = 1.8   # le même que la flamme LUSTRE de flamme.gd


def lustre(x, y, z, rayon=RAYON_LUSTRE, chute=0.0):
    """Un lustre de fer à bougies, pendu par des chaînes (ou tombé au sol)."""
    if chute == 0.0:
        cylindre((x, y, z + 0.1), (x, y, z + 6.0), 0.04, 0.04, "Fer", cotes=6)
        for i in range(3):
            a = math.tau * i / 3
            cylindre((x + math.cos(a) * rayon, y + math.sin(a) * rayon, z), (x, y, z + 1.4), 0.025, 0.025,
                     "Fer", cotes=5)
    rot = Matrix.Rotation(math.radians(chute), 4, 'X')
    base = Matrix.Translation((x, y, z)) @ rot
    anneau(rayon, 0.1, 0.12, base, "Fer")
    anneau(rayon * 0.55, 0.06, 0.08, base @ Matrix.Translation((0, 0, -0.35)), "Fer")
    for i in range(4):
        a = math.tau * i / 4 + 0.4
        cylindre(base @ Vector((math.cos(a) * rayon * 0.52, math.sin(a) * rayon * 0.52, -0.35)),
                 base @ Vector((math.cos(a) * rayon * 0.97, math.sin(a) * rayon * 0.97, 0.0)), 0.025, 0.025,
                 "Fer", cotes=5)
    n = 12
    for i in range(n):
        a = math.tau * i / n
        p = base @ Vector((math.cos(a) * rayon, math.sin(a) * rayon, 0.06))
        cylindre(p, p + Vector((0, 0, 0.22 + random.uniform(-0.08, 0.05))), 0.04, 0.035, "Cire", cotes=6)
    if chute == 0.0:
        repere(numero("Lustre"), (x, y, z + 0.3))


def bougies(x, y, z, n=5, etendue=0.35):
    for _ in range(n):
        dx, dy = random.uniform(-etendue, etendue), random.uniform(-etendue, etendue)
        h = random.uniform(0.08, 0.35)
        cylindre((x + dx, y + dy, z), (x + dx, y + dy, z + h), 0.035, 0.03, "Cire", cotes=6)
    repere(numero("Bougies"), (x, y, z + 0.3))


def banniere(x, y, z_haut, longueur, largeur, vers, matiere="TissuRouge", dechiree=0.35):
    """Une bannière pendue à une tringle, plaquée contre un mur (`vers` : le
    côté qui sort du mur). Son bas est déchiré."""
    d = Vector((vers[0], vers[1], 0.0)).normalized()
    cote = Vector((-d.y, d.x, 0.0))
    base = Vector((x, y, z_haut)) + d * 0.12
    cylindre(base - cote * (largeur / 2 + 0.15), base + cote * (largeur / 2 + 0.15), 0.035, 0.035, "Fer", cotes=6)
    bm = bmesh.new()
    nx, nz = 6, 10
    grille = []
    for j in range(nz + 1):
        ligne = []
        for i in range(nx + 1):
            u = i / nx - 0.5
            t = j / nz
            dechirure = 0.0
            if t > 0.65:
                dechirure = random.uniform(0, dechiree) * (t - 0.65) / 0.35 * longueur
            p = base + cote * (u * largeur) - Vector((0, 0, t * longueur - dechirure * 0.0))
            p += d * (0.05 * math.sin(t * 5.0 + u * 2.0))   # le tissu ondule
            if t >= 1.0 and i not in (0, nx):
                p.z += random.uniform(0, dechiree) * longueur * 0.6
            ligne.append(bm.verts.new(p))
        grille.append(ligne)
    for j in range(nz):
        for i in range(nx):
            if j > nz * 0.75 and random.random() < dechiree * 0.35:
                continue   # un trou
            bm.faces.new((grille[j][i], grille[j][i + 1], grille[j + 1][i + 1], grille[j + 1][i]))
    _objet(bm, matiere, lisse=True)


def toile(x, y, z, taille, rz=0.0, rx=0.0):
    """Une toile d'araignée dans un coin : des fils qui partent du coin, et
    des fils en travers, un peu détendus."""
    bm = bmesh.new()
    fils = 7
    largeur = 0.006 * max(1.0, taille)

    def fil(a, b):
        d = (b - a)
        cote = Vector((-d.z, 0.0, d.x)).normalized() * largeur if d.length > 0 else Vector((0, 0, largeur))
        v = [bm.verts.new(a - cote), bm.verts.new(b - cote), bm.verts.new(b + cote), bm.verts.new(a + cote)]
        bm.faces.new(v)
    rayons = []
    for i in range(fils):
        a = math.pi / 2 * i / (fils - 1)
        bout = Vector((math.cos(a) * taille, 0.0, -math.sin(a) * taille)) * random.uniform(0.85, 1.0)
        fil(Vector((0, 0, 0)), bout)
        rayons.append(bout)
    for k in range(1, 6):
        t = k / 6.0
        for i in range(fils - 1):
            a = rayons[i] * t
            b = rayons[i + 1] * t
            milieu = (a + b) / 2 * (1.0 - 0.08)   # le fil pend un peu vers le coin
            fil(a, milieu)
            fil(milieu, b)
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, 'Z') @ Matrix.Rotation(math.radians(rx), 4, 'X')
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    _objet(bm, "Toile")


def gravats(x, y, rayon=1.5, n=14, z=0.0):
    for _ in range(n):
        a = random.uniform(0, math.tau)
        r = random.uniform(0, rayon)
        taille = random.uniform(0.15, 0.55) * (1.2 - r / rayon * 0.6)
        if random.random() < 0.5:
            caillou((x + math.cos(a) * r, y + math.sin(a) * r, z + taille * 0.4),
                    (taille, taille * 0.9, taille * 0.6), "PierreMur")
        else:
            boite((x + math.cos(a) * r, y + math.sin(a) * r, z + taille * 0.3),
                  (taille * 1.6, taille, taille * 0.7), "PierreMur", rz=random.uniform(0, 180),
                  rx=random.uniform(-25, 25), biseau=0.04)


def armure(x, y, z, angle, sur_socle=True, vide=False):
    """Une armure vide sur son socle, une épée plantée devant elle.
    `vide` : le socle seul. Un garde maudit l'attend dans le jeu (voir
    apparitions.gd) : c'est lui qui se tient dessus."""
    if sur_socle:
        boite((x, y, z + 0.25), (0.9, 0.9, 0.5), "PierreSombre", biseau=0.05, solide=True)
        z += 0.5
    if vide:
        return
    rot = Matrix.Rotation(math.radians(angle), 4, 'Z')

    def p(dx, dy, dz):
        return Vector((x, y, z)) + rot @ Vector((dx, dy, dz))
    for cote in (-1, 1):
        cylindre(p(cote * 0.13, 0, 0.0), p(cote * 0.13, 0, 0.5), 0.09, 0.08, "Fer", cotes=8)
        cylindre(p(cote * 0.13, 0, 0.5), p(cote * 0.12, 0, 0.95), 0.1, 0.09, "Fer", cotes=8)
        cylindre(p(cote * 0.3, 0, 1.42), p(cote * 0.33, -0.05, 1.0), 0.075, 0.07, "Fer", cotes=8)
        caillou(p(cote * 0.3, 0, 1.45), (0.15, 0.14, 0.11), "Fer", bosses=0.02, finesse=2)
    cylindre(p(0, 0, 0.95), p(0, 0, 1.5), 0.2, 0.26, "Fer", cotes=12)
    caillou(p(0, 0, 1.72), (0.14, 0.16, 0.18), "Fer", bosses=0.0, finesse=2)
    boite(p(0, -0.15, 1.72), (0.2, 0.04, 0.03), "Charbon", rz=angle, biseau=0.0)
    cylindre(p(0, -0.45, 0.0), p(0, -0.45, 1.15), 0.035, 0.02, "Fer", cotes=6)
    boite(p(0, -0.45, 1.0), (0.32, 0.05, 0.05), "Fer", rz=angle, biseau=0.01)


def tonneau(x, y, z=0.0, couche=False):
    if couche:
        cylindre((x - 0.45, y, z + 0.35), (x + 0.45, y, z + 0.35), 0.33, 0.33, "Bois", cotes=12)
    else:
        cylindre((x, y, z), (x, y, z + 0.9), 0.33, 0.36, "Bois", cotes=12)
        for h in (0.15, 0.75):
            cylindre((x, y, z + h), (x, y, z + h + 0.05), 0.37, 0.37, "Fer", cotes=12)


def table_cassee(x, y, longueur, angle):
    rot = Matrix.Rotation(math.radians(angle), 4, 'Z')
    centre = Vector((x, y, 0.82))
    boite(centre, (longueur, 1.2, 0.12), "Bois", rz=angle, ry=4.0, biseau=0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            if sx > 0 and sy > 0:
                continue   # un pied cassé : la table penche.
            pied = Vector((x, y, 0)) + rot @ Vector((sx * (longueur / 2 - 0.3), sy * 0.45, 0.0))
            boite(pied + Vector((0, 0, 0.4)), (0.14, 0.14, 0.8), "Bois", biseau=0.01)
    collision((x, y, 0.5), (longueur, 1.2, 1.0), angle)


def chaise(x, y, angle, renversee=False):
    rx = 90 if renversee else 0
    z = 0.25 if renversee else 0.0
    boite((x, y, z + 0.45), (0.5, 0.5, 0.06), "Bois", rz=angle, rx=rx)
    boite((x, y, z + 0.8), (0.5, 0.06, 0.7), "Bois", rz=angle, rx=rx)


def sarcophage(x, y, z, angle, ouvert=False, nom=None):
    """Un tombeau. `nom` : son couvercle est un objet à part, qu'une créature
    pourra pousser dans le jeu (son origine est au milieu du couvercle)."""
    global LIEU
    rot = Matrix.Rotation(math.radians(angle), 4, 'Z')
    boite((x, y, z + 0.45), (2.3, 1.0, 0.9), "PierreMur", rz=angle, biseau=0.06, solide=True)
    if ouvert:
        p = Vector((x, y, z)) + rot @ Vector((0.4, 0.7, 0.25))
        boite(p, (2.4, 1.1, 0.25), "PierreSombre", rz=angle + 12, rx=8, biseau=0.06)
        return
    garde = LIEU
    if nom is not None:
        PIECES["Couvercle"] = []
        LIEU = "Couvercle"
    boite((x, y, z + 1.0), (2.4, 1.1, 0.22), "PierreSombre", rz=angle, biseau=0.06)
    # Le gisant : un chevalier de pierre couché sur le couvercle.
    p = Vector((x, y, z + 1.2))
    caillou(p + rot @ Vector((-0.8, 0, 0.1)), (0.16, 0.15, 0.13), "PierreMur", bosses=0.0, finesse=2)
    boite(p + rot @ Vector((0.1, 0, 0.08)), (1.4, 0.45, 0.16), "PierreMur", rz=angle, biseau=0.05)
    if nom is not None:
        couvercle = reunir(PIECES.pop("Couvercle"), nom)
        centre = Vector((x, y, z + 1.0))
        couvercle.data.transform(Matrix.Translation(-centre))
        couvercle.location = centre
        REPERES.append(couvercle)
        LIEU = garde


def os_et_cranes(x, y, z, n=6):
    for _ in range(n):
        dx, dy = random.uniform(-0.6, 0.6), random.uniform(-0.6, 0.6)
        if random.random() < 0.35:
            caillou((x + dx, y + dy, z + 0.1), (0.11, 0.13, 0.1), "Os", bosses=0.05, finesse=2)
        else:
            a = random.uniform(0, math.tau)
            l = random.uniform(0.2, 0.45)
            cylindre((x + dx, y + dy, z + 0.03), (x + dx + math.cos(a) * l, y + dy + math.sin(a) * l, z + 0.03),
                     0.025, 0.02, "Os", cotes=5)


def cristaux(x, y, z, direction, taille=1.0, n=6):
    """Une grappe de cristaux du Néant qui perce un mur ou le sol."""
    d = Vector(direction).normalized()
    for i in range(n):
        ecart = Vector((random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5))) * taille * 0.6
        axe = (d + Vector((random.uniform(-0.6, 0.6), random.uniform(-0.6, 0.6), random.uniform(-0.6, 0.6)))).normalized()
        longueur = taille * random.uniform(0.6, 1.6) * (1.3 if i == 0 else 1.0)
        base = Vector((x, y, z)) + ecart * 0.5
        bout = base + axe * longueur
        cylindre(base - axe * 0.2, base + axe * longueur * 0.8, taille * random.uniform(0.1, 0.2),
                 taille * 0.12, "Cristal", cotes=6, lisse=False)
        cylindre(base + axe * longueur * 0.8, bout, taille * 0.12, 0.01, "Cristal", cotes=6, lisse=False)
    repere(numero("Cristal"), Vector((x, y, z)) + d * taille * 0.6)


def lierre(x, y, z, largeur, hauteur, vers):
    """Du lierre qui grimpe sur un mur : des tiges qui montent en zigzag,
    couvertes de petites feuilles plaquées contre la pierre."""
    d = Vector((vers[0], vers[1], 0.0)).normalized()
    cote = Vector((-d.y, d.x, 0.0))
    bm = bmesh.new()
    for _ in range(max(2, int(largeur * 1.5))):
        p = Vector((x, y, z)) + cote * random.uniform(-0.5, 0.5) * largeur
        haut = hauteur * random.uniform(0.5, 1.0)
        while p.z < z + haut:
            suivant = p + Vector((0, 0, random.uniform(0.15, 0.35))) + cote * random.uniform(-0.18, 0.18)
            for _ in range(random.randint(2, 4)):
                c = p.lerp(suivant, random.random()) + cote * random.uniform(-0.25, 0.25) \
                    + Vector((0, 0, random.uniform(-0.1, 0.1))) + d * random.uniform(0.04, 0.1)
                r = random.uniform(0.07, 0.14)
                a = random.uniform(0, math.tau)
                coins = []
                for k in range(4):
                    b = a + k * math.pi / 2
                    u = math.cos(b) * r * (1.0 if k % 2 == 0 else 0.7)
                    w = math.sin(b) * r * (1.0 if k % 2 == 0 else 0.7)
                    coins.append(bm.verts.new(c + cote * u + Vector((0, 0, w)) + d * random.uniform(-0.02, 0.03)))
                bm.faces.new(coins)
            p = suivant
    _objet(bm, "Lierre")


def buisson(x, y, taille=1.0):
    for _ in range(4):
        caillou((x + random.uniform(-0.5, 0.5) * taille, y + random.uniform(-0.5, 0.5) * taille,
                 taille * 0.35), (taille * 0.6, taille * 0.6, taille * 0.45), "Buisson", bosses=0.35)


def arbre_mort(x, y, taille=1.0):
    def branche(depart, direction, longueur, rayon, profondeur):
        bout = depart + direction * longueur
        cylindre(depart, bout, rayon, rayon * 0.65, "BoisSombre", cotes=7)
        if profondeur > 0:
            for _ in range(2 if profondeur > 1 else 3):
                nouvelle = (direction + Vector((random.uniform(-0.9, 0.9), random.uniform(-0.9, 0.9),
                                                random.uniform(0.0, 0.6)))).normalized()
                branche(bout, nouvelle, longueur * 0.65, rayon * 0.6, profondeur - 1)
    branche(Vector((x, y, -0.2)), Vector((0.1, 0.05, 1)).normalized(), 3.2 * taille, 0.32 * taille, 3)
    collision((x, y, 1.5), (0.7, 0.7, 3.0))


def herse(x, y, z, largeur, hauteur):
    """Une grille de fer (levée ou baissée : elle ne bloque rien ici)."""
    n = int(largeur / 0.35)
    for i in range(n + 1):
        u = x - largeur / 2 + largeur * i / n
        boite((u, y, z + hauteur / 2), (0.09, 0.09, hauteur), "Fer", biseau=0.0)
        boite((u, y, z - 0.18), (0.06, 0.06, 0.36), "Fer", biseau=0.0, rx=0)
    for j in range(int(hauteur / 0.5) + 1):
        boite((x, y, z + j * 0.5), (largeur, 0.1, 0.08), "Fer", biseau=0.0)


def battant(nom, gond, largeur, hauteur, sens, ouverture_deg):
    """Un battant de porte en bois clouté, à part (son origine est sur le gond).
    `sens` : +1, le battant va vers +X quand il est fermé ; -1, vers -X."""
    global LIEU
    garde = LIEU
    liste = []
    bm = bmesh.new()
    _cube(bm, (sens * largeur / 2, 0, hauteur / 2), (largeur, 0.25, hauteur))
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.02, segments=1, affect='EDGES', profile=0.5)
    _objet(bm, "Bois", liste=liste)
    for h in (0.6, hauteur * 0.5, hauteur - 0.8):
        bm = bmesh.new()
        _cube(bm, (sens * largeur / 2, 0, h), (largeur * 0.96, 0.32, 0.18))
        _objet(bm, "Fer", liste=liste)
    for i in range(6):
        for j in range(int(hauteur / 0.8)):
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.045)
            bmesh.ops.transform(bm, matrix=Matrix.Translation((sens * (0.25 + i * (largeur - 0.5) / 5), 0, 0.4 + j * 0.8)),
                                verts=bm.verts[:])
            bmesh.ops.transform(bm, matrix=Matrix.Diagonal((1, 3.6, 1, 1)), verts=bm.verts[:])
            _objet(bm, "Fer", liste=liste)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.3, radius2=0.3, depth=0.05)
    trou = bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.24, radius2=0.24, depth=0.1)
    bmesh.ops.delete(bm, geom=trou["verts"], context='VERTS')
    bmesh.ops.transform(bm, matrix=Matrix.Translation((sens * (largeur - 0.5), -0.2, hauteur * 0.45))
                        @ Matrix.Rotation(math.pi / 2, 4, 'X'), verts=bm.verts[:])
    _objet(bm, "Fer", liste=liste)
    objet = reunir(liste, nom)
    objet.location = gond
    objet.rotation_euler = (0, 0, math.radians(ouverture_deg))
    REPERES.append(objet)
    LIEU = garde
    return objet


def fenetre_haute(x, y, z, largeur, hauteur, vers, rayon_de_lune=True):
    """Le fond d'une fenêtre : barreaux de fer. L'ouverture est faite par le mur."""
    d = Vector((vers[0], vers[1], 0.0)).normalized()
    cote = Vector((-d.y, d.x, 0.0))
    for i in range(3):
        u = (i - 1) * largeur / 3.2
        p = Vector((x, y, z)) + cote * u
        cylindre(p, p + Vector((0, 0, hauteur)), 0.035, 0.035, "Fer", cotes=6)
    if rayon_de_lune:
        repere(numero("Rayon"), Vector((x, y, z + hauteur * 0.6)) + d * 0.5,
               direction=d + Vector((0, 0, -0.9)))


# --- Le plan du château -----------------------------------------------------

def l_approche():
    lieu("Approche")
    # Le terrain, la route pavée, quelques rochers.
    sol(-70, 70, -90, -14, 0.0, "TerreHerbe", epaisseur=2.0)
    sol(-3.2, 3.2, -90, -14, 0.06, "Dalles", epaisseur=0.4, solide=False)
    for i in range(26):
        cote = random.choice((-1, 1))
        caillou((cote * random.uniform(6, 40), random.uniform(-80, -18), 0.2),
                (random.uniform(0.6, 2.8), random.uniform(0.6, 2.5), random.uniform(0.5, 1.8)), solide=True)
    for i in range(10):
        buisson(random.choice((-1, 1)) * random.uniform(5, 25), random.uniform(-70, -20), random.uniform(0.8, 1.6))
    arbre_mort(-9.0, -30.0, 1.4)
    arbre_mort(13.0, -46.0, 1.1)
    arbre_mort(-18.0, -58.0, 1.3)
    # Deux bornes et des lanternes éteintes le long du chemin.
    for y in (-60, -40, -22):
        for cote in (-1, 1):
            pilier(cote * 4.2, y, 0, 1.4, 0.5, "PierreSombre")
    brasero(-4.5, -17.5)
    brasero(4.5, -17.5)
    # Les murs invisibles autour de l'approche.
    for x in (-34, 34):
        collision((x, -52, 5), (1, 76, 10))
    collision((0, -88, 5), (70, 1, 10))
    # Le gouffre : deux parois de roche, un fond noyé de brume.
    sol(-70, 70, -14.5, -3.5, -14.0, "PierreBrute", epaisseur=2.0, solide=False)
    for y, cote in ((-14.0, 1), (-4.0, -1)):
        for i in range(14):
            caillou((random.uniform(-60, 60), y + cote * random.uniform(0.3, 1.5), random.uniform(-12, -1.5)),
                    (random.uniform(2, 5), random.uniform(1.2, 2.2), random.uniform(1.5, 3.5)))
        boite((0, y + cote * 0.5, -7), (140, 1.4, 14), "PierreBrute", biseau=0.0)
    # Le pont-levis baissé : des planches, des ferrures, deux chaînes.
    boite((0, -9.0, -0.2), (6.2, 10.4, 0.4), "Bois", biseau=0.03)
    collision((0, -9.0, -0.3), (6.2, 10.4, 0.6))
    for i in range(10):
        boite((0, -13.6 + i * 1.04, 0.02), (6.0, 0.06, 0.04), "BoisSombre", biseau=0.0)
    for cote in (-1, 1):
        boite((cote * 2.6, -9.0, 0.04), (0.18, 10.0, 0.08), "Fer", biseau=0.0)
        collision((cote * 3.3, -9.0, 1.0), (0.4, 10.4, 3.0))   # on ne tombe pas du pont
        for k in range(16):
            t = (k + 0.5) / 16
            p = Vector((cote * 2.9, -14.0, 0.3)).lerp(Vector((cote * 3.1, -4.2, 9.0)), t)
            p.z -= math.sin(t * math.pi) * 0.9
            t2 = (k + 1.4) / 16
            q = Vector((cote * 2.9, -14.0, 0.3)).lerp(Vector((cote * 3.1, -4.2, 9.0)), t2)
            q.z -= math.sin(t2 * math.pi) * 0.9
            cylindre(p, q, 0.045, 0.045, "Fer", cotes=6)


def la_porte():
    lieu("Porte")
    # Le rempart de façade, de y -4 à 0, avec la porte au milieu.
    mur((-34, -2), (34, -2), 0, 14, 4.0, [(34, 6.0, 7.5, True)], creneaux=True)
    for cote in (-1, 1):
        for x in (14.0, 22.0, 28.0):
            boite((cote * x, -4.05, 8.0), (0.3, 0.12, 1.6), "Charbon", biseau=0.0)   # meurtrières
    # Les deux tours de la porte.
    for cote in (-1, 1):
        x = cote * 7.0
        boite((x, -2.5, 10.0), (6.0, 8.0, 20.0), "PierreMur", biseau=0.05, solide=True)
        creneaux_sur(x - 3, -6.5, x + 3, -6.5, 20)
        creneaux_sur(x - 3, 1.5, x + 3, 1.5, 20)
        for z in (6.0, 11.0, 15.0):
            boite((x, -6.52, z), (0.3, 0.1, 1.4), "Charbon", biseau=0.0)
        lierre(x - cote * 1.5, -6.6, 0.0, 3.0, 7.0, (0, -1))
        torche_murale(cote * 3.6, -4.15, 3.6, (0, -1))
    # Le passage sous la porte : un plafond, la herse levée.
    plafond(-3, 3, -4, 0, 7.5, "PierreSombre")
    sol(-3.2, 3.2, -4.2, 0.2, 0.0, "Dalles")
    herse(0, -3.2, 6.0, 6.0, 1.6)
    # Les tours d'angle, rondes, aux toits effondrés.
    for cote in (-1, 1):
        tour_ronde(cote * 34, -2, 5.0, 0, 17, casse=0.4)
    # Les remparts qui ferment les côtés et le fond de la cour.
    lieu("Cour")
    for cote in (-1, 1):
        mur((cote * 17, 0), (cote * 17, 31), 0, 12, 2.0, creneaux=True)
        # Le chemin de ronde, en haut (on ne peut pas y monter).
        boite((cote * 15.4, 15.5, 11.0), (1.4, 31, 0.4), "PierreSombre", biseau=0.0)


def la_cour():
    lieu("Cour")
    sol(-16, 16, 0, 31, 0.0, "TerreHerbe")
    # Un chemin de dalles à moitié recouvert, de la porte au donjon.
    for i in range(22):
        if random.random() < 0.25:
            continue
        y = 1.0 + i * 1.35
        boite((random.uniform(-1.5, 1.5), y, 0.02), (random.uniform(1.0, 1.6), 1.2, 0.1), "Dalles",
              rz=random.uniform(-8, 8), biseau=0.03)
    # Les restes d'une galerie à arcades le long du mur gauche.
    for i, y in enumerate((5, 11, 17, 23)):
        hauteur = 5.0 if i % 2 == 0 else random.uniform(1.5, 3.0)
        pilier(-13.0, y, 0, hauteur, 0.9)
        if hauteur < 4:
            gravats(-12.0, y + 1.5, 1.4, 10)
    boite((-13.0, 8.0, 5.2), (1.0, 6.8, 0.6), "PierreMur", biseau=0.03)
    # Le puits cassé.
    for i in range(10):
        if i in (3, 4):
            continue
        a = math.tau * i / 10
        boite((-7 + math.cos(a) * 1.1, 13 + math.sin(a) * 1.1, 0.4), (0.75, 0.4, 0.8), "PierreMur",
              rz=math.degrees(a) + 90, biseau=0.05)
    collision((-7, 13, 0.5), (2.4, 2.4, 1.0))
    cylindre((-7.9, 13, 0.8), (-7.9, 13, 2.6), 0.1, 0.1, "BoisSombre", cotes=6)
    boite((-7.4, 13, 2.5), (1.2, 0.12, 0.12), "BoisSombre", rz=10, biseau=0.0)
    gravats(-5.6, 12.4, 0.8, 6)
    # L'arbre mort, la charrette renversée, les tonneaux.
    arbre_mort(9.0, 20.0, 1.6)
    buisson(10.5, 21.0, 1.3)
    buisson(7.5, 19.0, 1.0)
    boite((8.5, 6.0, 0.9), (3.0, 1.6, 0.12), "Bois", rx=75, rz=20, biseau=0.02, solide=True)
    cylindre((7.2, 5.0, 0.62), (7.2, 5.2, 0.62), 0.62, 0.62, "BoisSombre", cotes=12)
    tonneau(11.5, 4.0)
    tonneau(12.2, 4.6, couche=True)
    tonneau(12.5, 3.4)
    # Des buissons, du lierre, des gravats tombés des remparts.
    for _ in range(12):
        buisson(random.uniform(-14, 14), random.uniform(2, 28), random.uniform(0.5, 1.2))
    for y in (3, 12, 22):
        lierre(-15.9, y, 0, 4.0, 8.0, (1, 0))
        lierre(15.9, y + 4, 0, 3.0, 6.0, (-1, 0))
    gravats(13.0, 26.0, 2.0, 18)
    # Les socles des gardes, le long des remparts.
    for x, y in ((-14.6, 7.0), (-14.6, 19.0), (14.6, 11.0), (14.6, 23.0)):
        armure(x, y, 0.0, 90 if x < 0 else -90, vide=True)
    gravats(-10.0, 27.0, 1.5, 12)
    # Des feux de garde : deux braseros devant le donjon, des torches aux murs.
    brasero(-5.0, 27.5)
    brasero(5.0, 27.5)
    for y in (5.0, 13.0, 21.0):
        torche_murale(-15.9, y, 3.2, (1, 0))
        torche_murale(15.9, y, 3.2, (-1, 0))
    brasero(-4.0, 9.0)
    brasero(4.5, 17.0)
    for cote in (-1, 1):
        torche_murale(cote * 4.3, 29.9, 4.0, (0, -1))
    # La façade du donjon (de y 30 à 32), très haute, avec la porte du hall.
    mur((-15, 31), (15, 31), 0, 24, 2.0, [(15, 6.0, 7.5, True)], creneaux=True)
    for cote in (-1, 1):
        boite((cote * 12.5, 30.5, 12), (3.0, 3.0, 26), "PierreMur", biseau=0.05)
        creneaux_sur(cote * 14, 29.0, cote * 11, 29.0, 25)
        for z in (9, 14, 19):
            boite((cote * 7.0, 29.95, z), (1.0, 0.2, 2.2), "Charbon", biseau=0.0)
    # Les battants de la porte du hall, grands ouverts vers l'intérieur.
    for sens in (-1, 1):
        battant("BattantHall" + ("G" if sens < 0 else "D"), (sens * 3.0, 31.9, 0.0), 2.9, 7.0, -sens, -sens * 100.0)


def le_hall():
    lieu("Hall")
    sol(-13, 13, 30.5, 62, 0.0, "Dalles")
    # Les murs du donjon, épais, avec de hautes fenêtres.
    fenetres = [(y - 32, 2.0, 5.5, True) for y in (40, 48, 56)]
    for cote in (-1, 1):
        mur((cote * 14, 31), (cote * 14, 68), 0, 22, 2.0,
            [((y - 31), 2.2, 5.0, True, 13.0) for y in (40, 48, 56)])
        for y in (40, 48, 56):
            fenetre_haute(cote * 12.9, y, 13.2, 2.0, 4.6, (-cote, 0))
    # Le toit : des poutres, des planches, et des trous par où passe la lune.
    for y in range(34, 67, 4):
        boite((0, y, 20.5), (28, 0.5, 0.7), "BoisSombre", biseau=0.03)
        cylindre((-13, y, 18.5), (-6, y, 20.2), 0.18, 0.18, "BoisSombre", cotes=6)
        cylindre((13, y, 18.5), (6, y, 20.2), 0.18, 0.18, "BoisSombre", cotes=6)
    for y0, y1 in ((32, 40), (46, 52), (58, 68)):
        boite((0, (y0 + y1) / 2, 21.3), (28, y1 - y0, 0.3), "Bois", biseau=0.0)
    repere(numero("Rayon"), (2.0, 43.0, 21.0), direction=(0.15, 0.2, -1))
    repere(numero("Rayon"), (-3.0, 55.0, 21.0), direction=(-0.1, 0.3, -1))
    gravats(2.5, 43.5, 2.2, 22)
    gravats(-3.5, 55.5, 1.8, 16)
    boite((2.0, 42.0, 0.4), (6.0, 0.5, 0.6), "BoisSombre", rz=25, rx=6)   # une poutre tombée
    # Les colonnes et les balcons de chaque côté.
    for cote in (-1, 1):
        for y in (36, 42, 48, 54, 60):
            colonne(cote * 8.6, y, 0, 6.0, 0.55)
            colonne(cote * 8.6, y, 6.4, 8.0, 0.45)
        sol(cote * 8.2 if cote > 0 else -14, 14 if cote > 0 else cote * 8.2, 34, 62, 6.4, "Dalles", 0.6)
        balustrade((cote * 8.3, 34), (cote * 8.3, 61.6), 6.4)
        for y in (37, 47, 57):
            armure(cote * 11.8, y + 2.0, 0.0, 90 * cote, vide=(y != 47))
            banniere(cote * 13.0, y, 13.0, 4.5, 1.6, (-cote, 0), "TissuRouge" if y != 47 else "TissuNoir")
        for y in (39, 51):
            torche_murale(cote * 13.0, y, 3.2, (-cote, 0))
            torche_murale(cote * 13.0, y + 6, 9.6, (-cote, 0))
    # La grande cheminée, sur le mur de gauche.
    boite((-12.7, 50.0, 2.0), (0.6, 5.0, 4.0), "Charbon", biseau=0.0)
    boite((-12.1, 50.0, 4.4), (1.6, 6.0, 0.8), "PierreSombre", biseau=0.05)
    for y in (47.4, 52.6):
        pilier(-12.3, y, 0, 4.0, 0.8, "PierreSombre")
    caillou((-12.2, 50.0, 0.2), (1.0, 0.8, 0.25), "Charbon", bosses=0.3)
    repere(numero("Brasero"), (-12.0, 50.0, 0.6))
    # La longue table du banquet, renversée, les chaises éparpillées.
    table_cassee(-3.0, 38.0, 7.0, 8)
    for i in range(7):
        chaise(random.uniform(-7, 2), random.uniform(34, 42), random.uniform(0, 360), random.random() < 0.6)
    lustre(4.5, 38.5, 0.15, 1.6, chute=12)          # un lustre tombé
    gravats(4.5, 38.5, 1.0, 8)
    lustre(0.0, 46.0, 11.0)
    lustre(0.0, 56.0, 11.0)
    sol(-2.0, 2.0, 32.5, 49.5, 0.06, "Tapis", epaisseur=0.06, solide=False)
    # L'escalier monumental : du sol (y 50) au palier (y 62, z 6).
    escalier_droit(-5.0, 5.0, 50.0, 62.0, 0.0, 6.4)
    sol(-14, 14, 62, 68, 6.4, "Dalles", 1.0)
    boite((0, 64.5, 3.0), (10.0, 5.0, 6.0), "PierreMur", biseau=0.0, solide=True)
    balustrade((-13.8, 62.1), (-5.6, 62.1), 6.4)
    balustrade((5.6, 62.1), (13.8, 62.1), 6.4)
    for cote in (-1, 1):
        cylindre((cote * 5.6, 50.4, 0.0), (cote * 5.6, 50.4, 2.2), 0.4, 0.35, "PierreSombre", cotes=10)
        brasero(cote * 6.8, 49.0)
    # Le fond du hall, au-dessus du palier : la porte de la galerie.
    mur((-14, 67), (14, 67), 6.4, 22, 2.0, [(14, 6.0, 6.0, True)])
    for cote in (-1, 1):
        toile(cote * 13.6, 66.0, 21.0, 2.0, rz=-cote * 45)
        toile(cote * 13.6, 32.2, 6.0, 1.2, rz=cote * 45)
        torche_murale(cote * 3.8, 65.9, 9.0, (0, -1))


def la_galerie():
    lieu("Galerie")
    sol(-7, 7, 66.5, 95.8, 6.4, "Dalles", 1.0)
    plafond(-8.5, 8.5, 66, 95, 16.0, "PierreMur")
    for y in range(70, 95, 6):
        boite((0, y, 15.7), (14, 0.6, 0.7), "PierreSombre", biseau=0.04)   # les arcs du plafond
    ouvertures = [(y - 68, 2.2, 6.5, True) for y in (72, 78, 84, 90)]
    for cote in (-1, 1):
        mur((cote * 8, 68), (cote * 8, 94), 6.4, 16, 2.0,
            [((y - 68), 2.2, 4.6, True, 2.8) for y in (72, 78, 84, 90)])
        for y in (72, 78, 84, 90):
            if cote < 0:
                fenetre_haute(-7.0, y, 9.4, 2.0, 4.4, (1, 0))
            else:
                fenetre_haute(7.0, y, 9.4, 2.0, 4.4, (-1, 0), rayon_de_lune=False)
        for y in (75, 81, 87):
            if y != 81:
                armure(cote * 5.8, y, 6.4, 90 * cote)
            banniere(cote * 6.85, y, 14.6, 3.6, 1.3, (-cote, 0), "TissuRouge" if (y + cote) % 2 else "TissuNoir")
        # Une fissure de cristal dans le mur : les créatures en sortent.
        cristaux(cote * 7.35, 81.0, 7.2, (-cote, 0, 0.15), 1.1)
        # Des tableaux aux toiles crevées.
        for y in (70.0, 93.0):
            boite((cote * 6.9, y, 10.5), (0.15, 2.2, 2.8), "Or", biseau=0.03)
            boite((cote * 6.8, y, 10.5), (0.05, 1.8, 2.4), "BoisSombre", biseau=0.0)
        torche_murale(cote * 6.9, 78.0 + 3.0, 9.0, (-cote, 0))
        torche_murale(cote * 6.9, 90.0 - 3.0, 9.0, (-cote, 0))
    lustre(0, 76, 13.2)
    lustre(0, 87, 13.2)
    sol(-1.6, 1.6, 68.5, 93.0, 6.46, "Tapis", epaisseur=0.06, solide=False)
    # Une statue tombée, un banc, des toiles.
    caillou((3.0, 83.0, 6.9), (1.6, 0.6, 0.5), "PierreMur", bosses=0.15, solide=True)
    caillou((3.9, 84.0, 6.7), (0.4, 0.4, 0.35), "PierreMur", bosses=0.1, finesse=2)
    boite((-3.5, 70.5, 6.85), (2.4, 0.6, 0.9), "Bois", biseau=0.03, solide=True)
    for y in (68.5, 93.5):
        for cote in (-1, 1):
            toile(cote * 6.9, y, 15.5, 1.6, rz=cote * 45 + (180 if y > 90 else 0))
    gravats(-4.0, 91.0, 1.2, 8, z=6.4)
    # Le fond : la porte de la tour (z 6,4).
    mur((-8, 94.5), (8, 94.5), 6.4, 16, 1.6, [(8, 3.6, 4.6, True)])


def la_tour():
    """La tour et son escalier en colimaçon : on descend de z 6,4 à z -3."""
    lieu("Tour")
    cx, cy = 0.0, 100.0
    r_int, r_ext = 1.0, 4.6
    z_haut, z_bas = 6.4, -3.0
    debut, fin = math.radians(-65), math.radians(425)
    # Le palier du haut (au sud) et celui du bas (au nord).
    _secteur_solide(cx, cy, r_int, r_ext + 0.4, math.radians(-118), debut, z_haut, "Dalles")
    _secteur_solide(cx, cy, r_int, r_ext + 0.4, 0.0, math.tau, z_bas, "Dalles", epaisseur=0.8)
    # La rampe invisible, puis les marches qu'on voit, posées dessus.
    _helice_solide(cx, cy, r_int, r_ext, debut, fin, z_haut, z_bas)
    n = int((fin - debut) / math.radians(9.0))
    for i in range(n):
        a0 = debut + (fin - debut) * i / n
        a1 = debut + (fin - debut) * (i + 1) / n
        z = z_haut + (z_bas - z_haut) * (i + 0.5) / n
        _secteur(cx, cy, r_int, r_ext + 0.3, a0, a1, z - 0.35, z + 0.18,
                 "Dalles" if i % 2 == 0 else "PierreMur")
    # Le pilier du milieu et le mur rond de la tour.
    cylindre((cx, cy, z_bas - 0.5), (cx, cy, 13.0), r_int + 0.05, r_int + 0.05, "PierreMur", cotes=16, solide=True)
    segments = 28
    for i in range(segments):
        a = math.tau * (i + 0.5) / segments
        x, y = cx + math.cos(a) * (r_ext + 0.9), cy + math.sin(a) * (r_ext + 0.9)
        rz = math.degrees(a) + 90
        largeur = math.tau * (r_ext + 0.9) / segments + 0.05
        trous = []
        if abs(math.degrees(a) - 270) < 10:         # la porte du haut, au sud
            trous.append((z_haut, z_haut + 4.2))
        if abs(math.degrees(a) - 90) < 10:          # la porte du bas, au nord
            trous.append((z_bas, z_bas + 4.0))
        z = z_bas - 0.6
        for z0, z1 in trous + [(13.0, 13.0)]:
            if z0 - z > 0.05:
                boite((x, y, (z + z0) / 2), (largeur, 1.2, z0 - z), "PierreMur", rz=rz, biseau=0.0)
                collision((x, y, (z + z0) / 2), (largeur, 1.2, z0 - z), rz)
            z = z1
    plafond(cx - 6, cx + 6, cy - 6, cy + 6, 13.0, "PierreSombre")
    for k, a in enumerate((0, 90, 180, 270)):
        t = k / 4.0
        z = z_haut + (z_bas - z_haut) * (0.1 + 0.25 * k) + 2.2
        ar = math.radians(a)
        torche_murale(cx + math.cos(ar) * (r_ext + 0.25), cy + math.sin(ar) * (r_ext + 0.25), z,
                      (-math.cos(ar), -math.sin(ar)))
    toile(cx + 3.0, cy + 3.0, 12.6, 1.5, rz=135)


def _secteur(cx, cy, r1, r2, a1, a2, z0, z1, matiere, liste=None, segments=3):
    bm = bmesh.new()
    angles = [a1 + (a2 - a1) * i / segments for i in range(segments + 1)]

    def anneau(r, z):
        return [bm.verts.new((cx + r * math.cos(a), cy + r * math.sin(a), z)) for a in angles]
    ib, ob, it, ot = anneau(r1, z0), anneau(r2, z0), anneau(r1, z1), anneau(r2, z1)
    for i in range(segments):
        bm.faces.new((it[i], ot[i], ot[i + 1], it[i + 1]))
        bm.faces.new((ib[i + 1], ob[i + 1], ob[i], ib[i]))
        bm.faces.new((ob[i], ob[i + 1], ot[i + 1], ot[i]))
        bm.faces.new((ib[i + 1], ib[i], it[i], it[i + 1]))
    bm.faces.new((ib[0], ob[0], ot[0], it[0]))
    bm.faces.new((ib[-1], it[-1], ot[-1], ob[-1]))
    return _objet(bm, matiere, liste=liste)


def _secteur_solide(cx, cy, r1, r2, a1, a2, z, matiere, epaisseur=0.5):
    _secteur(cx, cy, r1, r2, a1, a2, z - epaisseur, z, matiere, segments=6)
    _secteur(cx, cy, r1 - 0.05, r2 + 0.5, a1, a2, z - epaisseur, z, matiere, liste=COLLISIONS, segments=6)


def _helice_solide(cx, cy, r1, r2, a1, a2, z1, z2, pas=64):
    """La rampe en hélice, invisible, épaisse de 0,5 m."""
    bm = bmesh.new()
    lignes = []
    for i in range(pas + 1):
        a = a1 + (a2 - a1) * i / pas
        z = z1 + (z2 - z1) * i / pas
        c, s = math.cos(a), math.sin(a)
        lignes.append([bm.verts.new((cx + r * c, cy + r * s, z + dz)) for r, dz in
                       ((r1 - 0.05, 0.0), (r2 + 0.5, 0.0), (r2 + 0.5, -0.5), (r1 - 0.05, -0.5))])
    for i in range(pas):
        a, b = lignes[i], lignes[i + 1]
        for k in range(4):
            bm.faces.new((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]))
    bm.faces.new(lignes[0])
    bm.faces.new(list(reversed(lignes[-1])))
    _objet(bm, "PierreMur", liste=COLLISIONS)


def la_crypte():
    lieu("Crypte")
    z = -3.0
    sol(-10, 10, 104.6, 128.8, z, "Dalles", 1.0)
    plafond(-10, 10, 104, 128.5, 2.6, "PierreSombre")
    for y in range(106, 128, 4):
        boite((0, y, 2.2), (18, 0.8, 0.9), "PierreMur", biseau=0.05)   # les arcs doubleaux
    for cote in (-1, 1):
        mur((cote * 10, 105), (cote * 10, 128), z, 2.6, 1.6)
        for y in (108, 114, 120, 126):
            colonne(cote * 4.5, y, z, 5.6, 0.45)
            # Des niches dans le mur, pleines de crânes.
            boite((cote * 9.15, y + 2, z + 1.6), (0.3, 1.6, 1.2), "Charbon", biseau=0.0)
            os_et_cranes(cote * 8.9, y + 2, z + 1.05, 4)
        for y in (110, 117, 124):
            sarcophage(cote * 7.4, y, z, 90, ouvert=(y == 117),
                       nom=None if y == 117 else "Couvercle_%s%d" % ("G" if cote < 0 else "D", y))
            bougies(cote * 7.4 + cote * 0.2, y - 1.6, z, 5)
    mur((-10, 105), (10, 105), z, 2.6, 1.6, [(10, 3.6, 4.0, True)])
    # Le fond : le couloir qui remonte vers la salle du trône.
    mur((-10, 128.6), (10, 128.6), z, 2.6, 1.2, [(10, 6.0, 5.0, False)])
    os_et_cranes(-2.0, 112.0, z, 8)
    os_et_cranes(3.0, 121.0, z, 6)
    for y in (106.0, 127.5):
        for cote in (-1, 1):
            toile(cote * 9.0, y, 2.0, 1.3, rz=cote * 45 + (180 if y > 120 else 0))
            torche_murale(cote * 9.1, y + (2 if y < 120 else -2), z + 2.4, (-cote, 0))
    # Le Néant perce déjà les murs, de plus en plus près de la fin.
    cristaux(-9.0, 118.0, z + 1.0, (1, 0.2, 0.3), 1.0)
    cristaux(8.5, 125.0, z + 0.5, (-1, -0.2, 0.4), 1.3)
    cristaux(2.5, 126.0, z, (0, 0, 1), 0.9)
    # Des chaînes pendues au plafond.
    for x, y in ((-2.0, 109.0), (2.5, 115.0), (-1.0, 122.0)):
        for k in range(10):
            cylindre((x, y, 2.5 - k * 0.22), (x, y, 2.5 - k * 0.22 - 0.18), 0.03, 0.03, "Fer", cotes=5)


def le_passage():
    lieu("Passage")
    # Un escalier qui remonte de la crypte (z -3) au niveau du trône (z 0).
    escalier_droit(-3.0, 3.0, 128.6, 136.0, -3.0, 0.0, joues=False)
    for cote in (-1, 1):
        mur((cote * 3.6, 128), (cote * 3.6, 136), -3.0, 5.0, 1.2)
    plafond(-4.5, 4.5, 128, 136, 5.0, "PierreSombre")
    torche_murale(-3.0, 133.0, 2.0, (1, 0))
    # L'antichambre et la grande porte.
    sol(-6, 6, 136, 141, 0.0, "Dalles")
    for cote in (-1, 1):
        mur((cote * 6.6, 135.5), (cote * 6.6, 141), 0, 9.0, 1.2)
        armure(cote * 5.0, 138.5, 0, 90 * cote)
    mur((-6.6, 135.8), (-3.6, 135.8), 0, 9.0, 1.0)
    mur((3.6, 135.8), (6.6, 135.8), 0, 9.0, 1.0)
    plafond(-7, 7, 135.5, 141, 9.0, "PierreSombre")
    brasero(-4.8, 136.8)
    brasero(4.8, 136.8)
    cristaux(-6.0, 140.0, 4.0, (1, -0.2, -0.2), 0.8)
    # Le mur de la salle du trône, avec la grande porte (4 × 8,5 m).
    mur((-16, 142), (16, 142), 0, 20, 2.0, [(16, 7.4, 8.6, True)])
    for sens, nom in ((-1, "PorteTroneG"), (1, "PorteTroneD")):
        # Fermés, les battants vont des gonds (x ± 3,7) vers le milieu.
        battant(nom, (sens * 3.7, 143.05, 0.0), 3.7, 8.4, -sens, -sens * 90.0)


def la_salle_du_trone():
    lieu("Trone")
    sol(-16, 16, 141, 187, 0.0, "Dalles")
    for cote in (-1, 1):
        mur((cote * 17, 141), (cote * 17, 188), 0, 22, 2.2,
            [((y - 141), 2.4, 6.6, True, 10.2) for y in (152, 159, 166, 173, 180)])
    mur((-17, 187.2), (17, 187.2), 0, 22, 2.2)
    # Le plafond : de grandes poutres et un toit sombre.
    plafond(-18, 18, 141, 189, 22.0, "PierreSombre")
    for y in range(144, 188, 5):
        boite((0, y, 21.4), (32, 0.7, 1.1), "BoisSombre", biseau=0.03)
    # Les deux rangées de colonnes et leurs arcs.
    for cote in (-1, 1):
        for y in (149, 156, 163, 170, 177):
            colonne(cote * 9.5, y, 0, 15.0, 0.85)
            torche_murale(cote * 9.5 - cote * 0.95, y, 3.4, (-cote, 0))
        boite((cote * 9.5, 163, 15.5), (1.4, 32, 1.2), "PierreMur", biseau=0.05)
        # Les hautes fenêtres, et les rayons de lune qui tombent par elles.
        for y in (152, 159, 166, 173, 180):
            boite((cote * 17.3, y, 13.0), (0.06, 2.4, 6.4), "Vitrail", biseau=0.0)
            fenetre_haute(cote * 15.8, y, 10.5, 2.2, 6.0, (-cote, 0), rayon_de_lune=(cote < 0 and y % 2 == 0))
            banniere(cote * 15.85, y + 3.5, 18.0, 7.5, 1.8, (-cote, 0),
                     "TissuNoir" if y % 2 else "TissuRouge", dechiree=0.5)
    # La rosace derrière le trône.
    for i in range(16):
        a = math.tau * i / 16
        boite((math.cos(a) * 4.5, 186.0, 14.0 + math.sin(a) * 4.5), (1.9, 0.5, 0.6), "PierreMur",
              ry=-math.degrees(a) + 90, biseau=0.04)
        cylindre((0, 186.0, 14.0), (math.cos(a) * 4.3, 186.0, 14.0 + math.sin(a) * 4.3), 0.07, 0.07,
                 "PierreSombre", cotes=6)
    cylindre((0, 186.15, 14.0), (0, 186.0, 14.0), 4.3, 4.3, "Vitrail", cotes=32)
    repere(numero("Rayon"), (0, 185.0, 15.0), direction=(0, -1, -0.45))
    # L'estrade, ses marches et le trône.
    boite((0, 181.5, 0.6), (16, 11, 1.2), "PierreMur", biseau=0.04, solide=True)
    # Sept marches de 17 cm (comme dans les autres escaliers). Elles s'arrêtent
    # avant y = 173,5 : c'est là que le boss se tient à la fin de sa descente.
    escalier_droit(-5.0, 5.0, 174.2, 176.0, 0.0, 1.2, joues=False, marches=7)
    sol(-5.0, 5.0, 176.0, 187, 1.21, "Tapis", epaisseur=0.05, solide=False)
    trone(0, 183.5, 1.2)
    repere("Trone", (0, 183.5, 1.2))
    repere("Faille", (0, 181.0, 8.5))
    repere("BossSol", (0, 170.0, 0.0))
    # Le tapis, déchiré, de la porte à l'estrade.
    for i in range(9):
        y = 144.0 + i * 3.4
        boite((random.uniform(-0.1, 0.1), y, 0.03), (3.4, 3.0 + random.uniform(-0.5, 0.3), 0.04), "Tapis",
              rz=random.uniform(-2, 2), biseau=0.0)
    # Les six braseros le long de l'allée et les lustres.
    for cote in (-1, 1):
        for y in (151.0, 160.0, 169.0):
            brasero(cote * 5.6, y, haut=1.3)
    for y in (152.0, 163.0, 174.0):
        lustre(0, y, 14.0)
    # Le Néant : des cristaux énormes percent les murs et le sol près du trône.
    cristaux(-15.5, 182.0, 3.0, (1, -0.3, 0.2), 2.4, 8)
    cristaux(15.0, 178.0, 1.0, (-1, 0, 0.5), 2.0, 7)
    cristaux(-7.5, 184.0, 1.2, (0.2, -0.3, 1), 1.6)
    cristaux(8.0, 185.0, 1.2, (-0.3, -0.4, 1), 1.4)
    cristaux(-15.0, 158.0, 9.0, (1, 0, -0.3), 1.4)
    cristaux(14.5, 150.0, 0.0, (-0.6, 0.2, 1), 1.1)
    # Une colonne brisée, des gravats, des armures alignées contre les murs.
    gravats(12.0, 168.0, 2.0, 14)
    for cote in (-1, 1):
        for y in (147.0, 161.0, 175.0):
            armure(cote * 15.2, y + 3.5, 0, 90 * cote)
    for cote in (-1, 1):
        toile(cote * 16.2, 142.6, 8.0, 2.4, rz=cote * 45)
        toile(cote * 16.2, 186.4, 12.0, 2.4, rz=cote * 45 + 180)


def trone(x, y, z):
    """Un trône de pierre noire, au dossier très haut et hérissé de pointes."""
    boite((x, y, z + 0.5), (2.4, 1.6, 1.0), "PierreSombre", biseau=0.06, solide=True)
    boite((x, y + 0.65, z + 3.0), (2.4, 0.4, 5.0), "PierreSombre", biseau=0.06, solide=True)
    for cote in (-1, 1):
        boite((x + cote * 1.25, y, z + 1.4), (0.35, 1.6, 0.8), "PierreSombre", biseau=0.05)
        cylindre((x + cote * 1.0, y + 0.65, z + 5.4), (x + cote * 1.0, y + 0.7, z + 6.8), 0.18, 0.02,
                 "PierreSombre", cotes=6, lisse=False)
    cylindre((x, y + 0.65, z + 5.4), (x, y + 0.7, z + 7.6), 0.25, 0.02, "PierreSombre", cotes=6, lisse=False)
    boite((x, y + 0.42, z + 3.2), (1.6, 0.06, 3.6), "TissuRouge", biseau=0.0)
    boite((x, y - 0.1, z + 1.06), (2.0, 1.4, 0.12), "TissuRouge", biseau=0.02)


def le_lointain():
    """Des montagnes noires autour du château, pour l'horizon."""
    lieu("Lointain")
    for i in range(22):
        a = math.tau * i / 22 + random.uniform(-0.1, 0.1)
        d = random.uniform(160, 230)
        h = random.uniform(30, 75)
        caillou((math.cos(a) * d, 50 + math.sin(a) * d, h * 0.3), (random.uniform(30, 55), random.uniform(30, 55), h),
                "PierreSombre", bosses=0.3)


def reunir(pieces, nom):
    with bpy.context.temp_override(active_object=pieces[0], selected_editable_objects=pieces,
                                   selected_objects=pieces):
        bpy.ops.object.join()
    pieces[0].name = nom
    pieces[0].data.name = nom
    return pieces[0]


def finir():
    objets = []
    triangles = 0
    for nom, pieces in PIECES.items():
        if not pieces:
            continue
        objet = reunir(pieces, "Decor_" + nom)
        # Fusionne les sommets en double (moins de poids, ombres plus propres).
        bm = bmesh.new()
        bm.from_mesh(objet.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.001)
        bm.to_mesh(objet.data)
        bm.free()
        t = sum(len(p.vertices) - 2 for p in objet.data.polygons)
        print("[chateau] %-16s %7d triangles" % (objet.name, t))
        triangles += t
        objets.append(objet)
    objets.append(reunir(COLLISIONS, "Collisions-colonly"))
    print("[chateau] total : %d triangles, %d repères" % (triangles, len(REPERES)))
    bpy.ops.object.select_all(action='DESELECT')
    for objet in objets + REPERES:
        objet.select_set(True)
    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(DOSSIER_SORTIE, "chateau.glb"), export_format='GLB',
                              use_selection=True, export_animations=False, export_yup=True,
                              export_extras=False)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.view.use_translate_new_dataname = False
random.seed(7)     # Toujours le même hasard : le château ne change pas d'un essai à l'autre.
creer_les_matieres()
l_approche()
la_porte()
la_cour()
le_hall()
la_galerie()
la_tour()
la_crypte()
le_passage()
la_salle_du_trone()
le_lointain()
finir()
