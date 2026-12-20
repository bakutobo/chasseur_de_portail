# Les arbres de la ville d'accueil (et de la forêt qu'on voit par-dessus les
# remparts) : de vrais arbres feuillus, plus des boules de feuillage.
#
# Pour refaire les fichiers :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/arbres.py
#
# Il en sort, dans assets/modeles/decor/arbres/ :
#   arbre_ville_0.glb, arbre_ville_1.glb, arbre_ville_2.glb   trois arbres de la ville
#   arbre_lointain.glb                                        un arbre plus simple, pour la forêt
#
# Chaque arbre est UN objet à deux matières :
#   - « Ecorce » : le tronc, les branches maîtresses et les branches
#     secondaires, des tubes avec des coordonnées de texture (u fait le tour,
#     v monte le long du bois, un mètre par image) pour l'image d'écorce ;
#   - « Feuilles » : des dizaines de « cartes » (des carrés plats) groupées en
#     plusieurs masses de feuillage au bout des branches. Chaque carte montre
#     un rameau de l'image `assets/textures/ville/feuilles.png` (un des quatre
#     quarts de l'image) ; Godot les dessine des deux côtés et laisse voir à
#     travers les trous (voir `feuillage.gdshader`).
#
# Deux astuces de jeu vidéo :
#   - les normales des cartes ne sont pas celles des carrés : elles partent
#     du cœur de la couronne vers l'extérieur. La lumière éclaire alors la
#     couronne comme une grosse boule (le haut et le côté du soleil clairs,
#     le dessous et l'intérieur sombres), au lieu de faire briller chaque
#     carte selon son angle ;
#   - la couleur des sommets porte des réglages pour le vent : rouge = combien
#     ce point bouge (0 au tronc, 1 au bout des rameaux), vert = un décalage
#     propre à chaque carte (elles ne battent pas toutes ensemble), bleu = une
#     nuance pour chaque masse de feuillage (plus claire ou plus sombre).
#
# Repères dans Blender : Z = le haut, origine au pied du tronc. Un arbre de
# « taille 1 » fait environ 7 m de haut et 6 m de large.

import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOSSIER_SORTIE = os.path.join(RACINE, "decor", "arbres")

# Les couleurs ne servent que dans Blender : Godot pose ses propres matières.
COULEUR_ECORCE = (0.09, 0.07, 0.055, 1.0)
COULEUR_FEUILLES = (0.06, 0.12, 0.03, 1.0)

# Les quatre rameaux de feuilles.png : un par quart d'image. Le rameau part
# du milieu du bas de son quart.
QUARTS = 4


class Arbre:
    """Ce qu'on fabrique : le bois et les feuilles, dans deux bmesh."""

    def __init__(self):
        self.bois = bmesh.new()
        self.uv_bois = self.bois.loops.layers.uv.new("UVMap")
        self.feuilles = bmesh.new()
        self.uv_feuilles = self.feuilles.loops.layers.uv.new("UVMap")
        # Pour chaque coin de carte : (normale voulue, couleur du vent).
        self.reglages = []
        self.couronne = Vector((0, 0, 4.0))     # le cœur de la couronne
        self.taille_couronne = Vector((3.0, 3.0, 2.2))


# --- Le bois -------------------------------------------------------------------

def repere_initial(direction):
    direction = direction.normalized()
    autre = Vector((1, 0, 0)) if abs(direction.x) < 0.9 else Vector((0, 1, 0))
    cote = direction.cross(autre).normalized()
    return cote, direction.cross(cote).normalized()


def tube(arbre, points, rayons, cotes, tours=1.0, bosses=None):
    """Un tube de bois le long de `points`, de rayon `rayons` (un par point).
    Les anneaux sont tournés d'un point à l'autre sans vriller (on fait
    « glisser » le repère le long de la ligne). `bosses(angle, k)` peut
    renvoyer un facteur de rayon (les contreforts au pied du tronc)."""
    bm = arbre.bois
    anneaux = []
    longueur = 0.0
    cote, dessus = repere_initial(points[1] - points[0])
    for k, (p, r) in enumerate(zip(points, rayons)):
        if k > 0:
            longueur += (p - points[k - 1]).length
        avant = points[max(k - 1, 0)]
        apres = points[min(k + 1, len(points) - 1)]
        sens = (apres - avant).normalized()
        # Le repère glisse : on retire de « cote » sa part le long du sens.
        cote = (cote - sens * cote.dot(sens)).normalized()
        dessus = sens.cross(cote).normalized()
        anneau = []
        for i in range(cotes + 1):          # +1 : la couture de la texture
            a = 2 * math.pi * i / cotes
            f = bosses(a, k) if bosses else 1.0
            v = bm.verts.new(p + (cote * math.cos(a) + dessus * math.sin(a)) * r * f)
            anneau.append((v, tours * i / cotes, longueur))
        anneaux.append(anneau)
    for bas, haut in zip(anneaux, anneaux[1:]):
        for i in range(cotes):
            coins = (bas[i], bas[i + 1], haut[i + 1], haut[i])
            face = bm.faces.new([c[0] for c in coins])
            face.smooth = True
            for boucle, (_, u, v) in zip(face.loops, coins):
                boucle[arbre.uv_bois].uv = (u, v)


def ligne(depart, direction, longueur, morceaux, courbure, hasard, monte=0.0):
    """Une ligne qui part de `depart` vers `direction`, se courbe un peu au
    hasard, et se redresse vers le ciel de `monte` à chaque morceau."""
    points = [Vector(depart)]
    sens = Vector(direction).normalized()
    pas = longueur / morceaux
    for _ in range(morceaux):
        tourne = Vector((hasard.uniform(-1, 1), hasard.uniform(-1, 1), hasard.uniform(-1, 1))) * courbure
        sens = (sens + tourne + Vector((0, 0, monte))).normalized()
        points.append(points[-1] + sens * pas)
    return points


def effilement(r0, r1, n):
    return [r0 + (r1 - r0) * (k / (n - 1)) ** 0.8 for k in range(n)]


# --- Les feuilles --------------------------------------------------------------

def carte(arbre, base, sens, taille, quart, poids, phase, nuance, hasard):
    """Une carte de feuillage : un carré de `taille` mètres dont le bas (là où
    part le rameau dans l'image) est à `base`, et qui s'étend vers `sens`."""
    sens = sens.normalized()
    cote, _ = repere_initial(sens)
    # On tourne la carte d'un angle au hasard autour de son axe.
    cote = Matrix.Rotation(hasard.uniform(0, math.pi), 3, sens) @ cote
    l = taille / 2
    coins = [base - cote * l, base + cote * l, base + cote * l + sens * taille, base - cote * l + sens * taille]
    u0 = (quart % 2) * 0.5
    ligne_image = quart // 2
    # Dans Blender, v = 1 est le haut de l'image : le bas du quart est plus bas.
    v_bas = 1.0 - (ligne_image * 0.5 + 0.5)
    v_haut = 1.0 - ligne_image * 0.5
    uvs = [(u0, v_bas), (u0 + 0.5, v_bas), (u0 + 0.5, v_haut), (u0, v_haut)]
    bm = arbre.feuilles
    sommets = [bm.verts.new(c) for c in coins]
    face = bm.faces.new(sommets)
    face.smooth = True
    for boucle, uv, c in zip(face.loops, uvs, coins):
        boucle[arbre.uv_feuilles].uv = uv
        # La normale part du cœur de la couronne (vue comme un ovale).
        d = c - arbre.couronne
        d = Vector((d.x / arbre.taille_couronne.x, d.y / arbre.taille_couronne.y,
                    d.z / arbre.taille_couronne.z))
        bout = 1.0 if (c - base).length > taille * 0.6 else 0.6
        arbre.reglages.append((d.normalized() if d.length > 1e-4 else Vector((0, 0, 1)),
                               (poids * bout, phase, nuance, 1.0)))


def masse(arbre, centre, rayon, nombre, taille, hasard):
    """Une masse de feuillage : des cartes en boule autour de `centre`,
    tournées plutôt vers l'extérieur de la couronne et vers le ciel."""
    nuance = hasard.uniform(0.0, 1.0)
    dehors = (centre - arbre.couronne)
    dehors = dehors.normalized() if dehors.length > 1e-3 else Vector((0, 0, 1))
    for _ in range(nombre):
        d = Vector((hasard.gauss(0, 1), hasard.gauss(0, 1), hasard.gauss(0, 1))).normalized()
        base = centre + d * rayon * hasard.uniform(0.15, 0.75)
        sens = (d + dehors * 0.7 + Vector((0, 0, 0.45))).normalized()
        poids = min(1.0, 0.45 + (centre - arbre.couronne).length / 4.0)
        carte(arbre, base, sens, taille * hasard.uniform(0.8, 1.15), hasard.randrange(QUARTS),
              poids, hasard.uniform(0.0, 1.0), nuance, hasard)


# --- L'arbre -------------------------------------------------------------------

def fabriquer_arbre(graine, lointain=False):
    """Un arbre feuillu (un tilleul, un chêne de place) : un tronc qui
    s'évase au pied, quatre ou cinq branches maîtresses, des branches
    secondaires, et une masse de feuillage au bout de chacune."""
    hasard = random.Random(graine)
    arbre = Arbre()
    hauteur_tronc = hasard.uniform(2.1, 2.6)
    penche = Vector((hasard.uniform(-0.08, 0.08), hasard.uniform(-0.08, 0.08), 1.0))
    tronc = ligne((0, 0, -0.3), penche, hauteur_tronc + 0.3, 6, 0.04, hasard)
    rayon_tronc = hasard.uniform(0.24, 0.3)
    lobes = hasard.randrange(4, 7)
    decalage = hasard.uniform(0, 6.3)

    def contreforts(a, k):
        # Le pied du tronc s'évase en quatre à six racines.
        bas = math.exp(-max(tronc[k].z, 0.0) / 0.35)
        return 1.0 + bas * (0.35 + 0.3 * max(0.0, math.cos(lobes * a + decalage)) ** 2)
    cotes_tronc = 8 if lointain else 14
    tube(arbre, tronc, effilement(rayon_tronc * 1.05, rayon_tronc * 0.78, len(tronc)), cotes_tronc,
         tours=2.0, bosses=contreforts)
    sommet = tronc[-1]
    arbre.couronne = sommet + Vector((0, 0, 1.6))

    nombre_maitresses = hasard.randrange(4, 6)
    bouts = []
    for i in range(nombre_maitresses):
        angle = 2 * math.pi * (i + hasard.uniform(-0.25, 0.25)) / nombre_maitresses
        dehors = Vector((math.cos(angle), math.sin(angle), 0))
        leve = hasard.uniform(0.7, 1.3)
        depart = tronc[-2].lerp(sommet, hasard.uniform(0.2, 1.0))
        longueur = hasard.uniform(2.0, 2.8)
        branche = ligne(depart, dehors + Vector((0, 0, leve)), longueur, 5, 0.12, hasard, monte=0.06)
        r0 = rayon_tronc * hasard.uniform(0.45, 0.6)
        tube(arbre, branche, effilement(r0, r0 * 0.3, len(branche)), 6 if lointain else 9)
        bouts.append((branche[-1], 1.05))
        if lointain:
            bouts.append((branche[3], 0.9))
            continue
        # Les branches secondaires partent le long de la branche maîtresse.
        for j in range(hasard.randrange(2, 4)):
            k = hasard.randrange(2, len(branche) - 1)
            sens = (branche[k] - branche[k - 1]).normalized()
            ecart = Vector((hasard.uniform(-1, 1), hasard.uniform(-1, 1), hasard.uniform(-0.2, 0.8)))
            petite = ligne(branche[k], sens + ecart * 0.9, hasard.uniform(0.9, 1.4), 3, 0.15, hasard,
                           monte=0.05)
            rs = r0 * 0.3
            tube(arbre, petite, effilement(rs, rs * 0.35, len(petite)), 5)
            bouts.append((petite[-1], hasard.uniform(0.75, 0.95)))
    # Le haut de la couronne : un « chapeau » au-dessus du tronc.
    bouts.append((sommet + Vector((hasard.uniform(-0.3, 0.3), hasard.uniform(-0.3, 0.3), 2.6)), 1.2))
    centre = sum((b for b, _ in bouts), Vector()) / len(bouts)
    arbre.couronne = Vector((0, 0, centre.z))
    etendue = max(max(abs(b.x), abs(b.y)) for b, _ in bouts) + 0.9
    arbre.taille_couronne = Vector((etendue, etendue, max(b.z for b, _ in bouts) - centre.z + 1.0))

    for bout, grosseur in bouts:
        if lointain:
            masse(arbre, bout, 1.15 * grosseur, 9, 1.7, hasard)
        else:
            masse(arbre, bout, 1.05 * grosseur, 34, 1.05, hasard)
    return arbre


def en_objet(arbre, nom):
    """Fait de l'arbre un objet Blender : le bois et les feuilles réunis, deux
    matières, les normales des feuilles et la couleur des sommets."""
    maillage = bpy.data.meshes.new(nom)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    couleur = bm.loops.layers.float_color.new("Vent")
    normales = []
    for source, uv_source, matiere in ((arbre.bois, arbre.uv_bois, 0), (arbre.feuilles, arbre.uv_feuilles, 1)):
        source.verts.index_update()
        copie = {}
        for v in source.verts:
            copie[v.index] = bm.verts.new(v.co)
        n_reglage = 0
        for face in source.faces:
            nouvelle = bm.faces.new([copie[v.index] for v in face.verts])
            nouvelle.material_index = matiere
            nouvelle.smooth = True
            for boucle, ancienne in zip(nouvelle.loops, face.loops):
                boucle[uv].uv = ancienne[uv_source].uv
                if matiere == 0:
                    # Le bois ne bouge pas avec le vent.
                    boucle[couleur] = (0.0, 0.0, 0.5, 1.0)
                else:
                    normale, reglage = arbre.reglages[n_reglage]
                    n_reglage += 1
                    boucle[couleur] = reglage
    bm.to_mesh(maillage)
    bm.free()
    # Les normales : celles du bois sont calculées, celles des feuilles sont
    # imposées (du cœur de la couronne vers l'extérieur).
    maillage.update()
    voulues = []
    n_reglage = 0
    for poly in maillage.polygons:
        for indice in poly.loop_indices:
            if poly.material_index == 1:
                voulues.append(arbre.reglages[n_reglage][0])
                n_reglage += 1
            else:
                voulues.append(maillage.loops[indice].normal.copy())
    maillage.normals_split_custom_set(voulues)
    maillage.color_attributes.active_color_name = "Vent"
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(objet)
    for nom_matiere, teinte in (("Ecorce", COULEUR_ECORCE), ("Feuilles", COULEUR_FEUILLES)):
        matiere = bpy.data.materials.get(nom_matiere) or bpy.data.materials.new(nom_matiere)
        matiere.diffuse_color = teinte
        maillage.materials.append(matiere)
    return objet


def exporter(objet, nom):
    bpy.ops.object.select_all(action='DESELECT')
    objet.select_set(True)
    chemin = os.path.join(DOSSIER_SORTIE, nom + ".glb")
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True,
                              export_animations=False, export_yup=True, export_vertex_color='ACTIVE')
    bois = sum(1 for p in objet.data.polygons if p.material_index == 0) * 2
    feuilles = sum(1 for p in objet.data.polygons if p.material_index == 1) * 2
    print("[arbres] %s : %d triangles de bois, %d de feuilles" % (nom, bois, feuilles))


bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(DOSSIER_SORTIE, exist_ok=True)
for numero in range(3):
    exporter(en_objet(fabriquer_arbre(100 + numero), "Arbre"), "arbre_ville_%d" % numero)
    bpy.data.objects.remove(bpy.data.objects["Arbre"])
exporter(en_objet(fabriquer_arbre(200, lointain=True), "Arbre"), "arbre_lointain")
