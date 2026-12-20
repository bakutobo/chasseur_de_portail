# Les animaux de la ville d'accueil : un cheval, une poule, un pigeon et une
# hirondelle qui vole dans le ciel.
#
# Pour refaire les fichiers :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/animaux.py
#
# Il en sort, dans assets/modeles/animaux/ :
#   cheval.glb, poule.glb, pigeon.glb, oiseau.glb
# et le fichier Blender assets/modeles/sources_blender/animaux.blend.
#
# Les animaux n'ont pas de squelette : ils sont faits de quelques morceaux
# séparés (corps, encolure, tête, queue, ailes, mains des ailes). Chaque
# morceau a son ORIGINE à l'endroit où il tourne (la nuque pour la tête,
# l'épaule pour une aile, le poignet pour la main de l'aile...).
# Dans Godot, il suffit donc de tourner le nœud pour animer : la tête baisse,
# la queue fouette, les ailes battent.
#
# La méthode :
#   1. chaque volume est « sculpté » par des anneaux ovales posés le long
#      d'une ligne (le dos, une jambe, le cou), puis lissé ;
#   2. les volumes d'un même morceau sont FONDUS en une seule peau (remaillage
#      par petits cubes, puis un léger lissage) : l'épaule se mêle au poitrail,
#      la cuisse à la croupe, sans couture ;
#   3. on allège la peau (décimation) pour tenir le budget de triangles ;
#   4. on pose les couleurs selon l'endroit (bas noirs, sabots, museau...).
#
# Les crins du cheval (crinière, toupet, queue) ne sont pas des volumes : ce
# sont des « cartes », de fins rubans plats posés en couches, avec des
# coordonnées de texture. Godot les dessine des deux côtés avec l'image à
# trous `assets/textures/ville/crins.png` : on voit des crins fins, pas des
# boudins. La robe (bai, alezan, gris pommelé, noir), les balzanes et les
# nuances sont peintes dans Godot (`robe_cheval.gdshader`).
#
# Repères dans Blender : Z = le haut, -Y = devant l'animal, +X = SA gauche.
# Une unité = un mètre. Dans Godot, l'avant de l'animal regarde vers -Z.

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import atelier
from atelier import MATERIAUX, creer_materiaux, reunir

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOSSIER_SORTIE = os.path.join(RACINE, "animaux")
FICHIER_BLEND = os.path.join(RACINE, "sources_blender", "animaux.blend")

# --- Les couleurs des animaux ----------------------------------------------
# (rouge, vert, bleu) « linéaires », rugosité, métal. Des teintes naturelles,
# un peu passées, comme le reste de la ville.
COULEURS_ANIMAUX = {
    # Le cheval bai : robe brun-rouge, crins et bas des jambes noirs.
    # Pour un alezan ou un gris, Godot peut remplacer la matière « RobeCheval »
    # (et « CrinsCheval » / « BasCheval »).
    "RobeCheval":     ((0.135, 0.052, 0.022), 0.62, 0.0),
    "CrinsCheval":    ((0.012, 0.009, 0.008), 0.72, 0.0),   # les cartes de crins
    "RacineCrins":    ((0.012, 0.009, 0.008), 0.80, 0.0),   # la crête et le tronçon de la queue
    "BasCheval":      ((0.020, 0.014, 0.011), 0.62, 0.0),
    "MuseauCheval":   ((0.070, 0.040, 0.027), 0.68, 0.0),
    "Sabot":          ((0.040, 0.034, 0.030), 0.60, 0.0),
    "Oeil":           ((0.006, 0.004, 0.003), 0.06, 0.0),
    # La poule rousse.
    "PlumePoule":     ((0.250, 0.075, 0.020), 0.90, 0.0),
    "PlumePouleClaire": ((0.460, 0.150, 0.028), 0.88, 0.0),
    "PlumePouleSombre": ((0.110, 0.034, 0.012), 0.90, 0.0),
    "QueuePoule":     ((0.020, 0.024, 0.018), 0.45, 0.15),
    "Crete":          ((0.380, 0.018, 0.016), 0.55, 0.0),
    "PattePoule":     ((0.580, 0.370, 0.060), 0.70, 0.0),
    "BecPoule":       ((0.500, 0.390, 0.210), 0.50, 0.0),
    # Le pigeon biset : gris-bleu, cou irisé, deux barres noires sur l'aile.
    "PlumePigeon":    ((0.190, 0.200, 0.235), 0.85, 0.0),
    "PlumePigeonClaire": ((0.290, 0.300, 0.330), 0.85, 0.0),
    "TetePigeon":     ((0.110, 0.118, 0.145), 0.80, 0.0),
    "GorgePigeon":    ((0.105, 0.128, 0.128), 0.45, 0.25),
    "PlumePigeonSombre": ((0.030, 0.032, 0.040), 0.80, 0.0),
    "PattePigeon":    ((0.450, 0.080, 0.070), 0.60, 0.0),
    "BecPigeon":      ((0.030, 0.028, 0.028), 0.50, 0.0),
    "CirePigeon":     ((0.600, 0.580, 0.540), 0.80, 0.0),
    "OeilPigeon":     ((0.600, 0.150, 0.020), 0.15, 0.0),
    # L'hirondelle rustique : dos bleu nuit qui luit, ventre crème, gorge rousse.
    "DosHirondelle":  ((0.010, 0.014, 0.040), 0.35, 0.30),
    "VentreHirondelle": ((0.560, 0.500, 0.420), 0.85, 0.0),
    "GorgeHirondelle": ((0.300, 0.060, 0.025), 0.80, 0.0),
}

PIECES = []   # Les volumes du morceau en cours (avant de les réunir).


# --- Les outils pour sculpter ------------------------------------------------

def _objet(bm, materiau, niveau=0):
    """Transforme la forme en objet Blender, lissé `niveau` fois."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    maillage = bpy.data.meshes.new("Piece")
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new("Piece", maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(MATERIAUX[materiau])
    for face in maillage.polygons:
        face.use_smooth = True
    if niveau > 0:
        appliquer(objet, 'SUBSURF', levels=niveau, render_levels=niveau)
    PIECES.append(objet)
    return objet


def appliquer(objet, genre, **reglages):
    """Ajoute un modificateur à l'objet et l'applique tout de suite."""
    modificateur = objet.modifiers.new("Modif", genre)
    for cle, valeur in reglages.items():
        setattr(modificateur, cle, valeur)
    with bpy.context.temp_override(object=objet, active_object=objet):
        bpy.ops.object.modifier_apply(modifier=modificateur.name)


def forme(anneaux, materiau, cotes=12, ref=(0, 0, 1), niveau=1):
    """Une forme souple, faite d'anneaux ovales posés le long d'une ligne.

    anneaux : liste de (centre, a, b_haut, b_bas, pincement). `a` est la
    demi-largeur sur le côté ; `b_haut` et `b_bas` les demi-hauteurs de part
    et d'autre, dans la direction `ref` (le « haut » de l'anneau). b_bas et
    pincement sont facultatifs. Le pincement rétrécit le haut de l'anneau
    (0 = ovale, 0,5 = une arête comme le garrot).
    """
    centres = [Vector(anneau[0]) for anneau in anneaux]
    bm = bmesh.new()
    tours = []
    for i, anneau in enumerate(anneaux):
        a, b_haut = anneau[1], anneau[2]
        b_bas = anneau[3] if len(anneau) > 3 else b_haut
        pincement = anneau[4] if len(anneau) > 4 else 0.0
        avant = centres[max(i - 1, 0)]
        apres = centres[min(i + 1, len(centres) - 1)]
        sens = (apres - avant).normalized()
        haut = Vector(ref) - Vector(ref).dot(sens) * sens
        haut.normalize()
        cote = sens.cross(haut)
        tour = []
        for k in range(cotes):
            angle = 2 * math.pi * k / cotes
            c, s = math.cos(angle), math.sin(angle)
            x = c * a * (1.0 - pincement * max(s, 0.0) ** 2)
            y = s * (b_haut if s > 0 else b_bas)
            tour.append(bm.verts.new(centres[i] + cote * x + haut * y))
        tours.append(tour)
    for bas, haut in zip(tours, tours[1:]):
        for k in range(cotes):
            j = (k + 1) % cotes
            bm.faces.new((bas[k], bas[j], haut[j], haut[k]))
    bm.faces.new(tours[0])
    bm.faces.new(list(reversed(tours[-1])))
    return _objet(bm, materiau, niveau)


def boule(centre, rayons, materiau, tourne=(0, 0, 0), segments=12, anneaux=8):
    """Une boule aplatie, tournée de `tourne` degrés."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=anneaux, radius=1.0)
    for sommet in bm.verts:
        sommet.co.x *= rayons[0]
        sommet.co.y *= rayons[1]
        sommet.co.z *= rayons[2]
    rotation = Euler([math.radians(a) for a in tourne]).to_matrix().to_4x4()
    bm.transform(Matrix.Translation(Vector(centre)) @ rotation)
    return _objet(bm, materiau, 0)


def cone(depart, arrivee, rayon_depart, rayon_arrivee, materiau, cotes=8):
    """Un petit cône entre deux points (bec, doigt)."""
    depart, arrivee = Vector(depart), Vector(arrivee)
    axe = arrivee - depart
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=cotes, radius1=rayon_depart,
                          radius2=rayon_arrivee, depth=axe.length)
    rotation = axe.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    bm.transform(Matrix.Translation((depart + arrivee) / 2) @ rotation)
    return _objet(bm, materiau, 0)


def carte(points, largeurs, travers, dehors, materiau, u0=0.0, u1=1.0):
    """Une « carte » : un ruban plat qui suit `points` (de la racine au bout),
    de largeur `largeurs` (une par point) dans la direction `travers` (une par
    point). Ses coordonnées de texture : u va de u0 à u1 en travers, v de la
    racine (haut de l'image) au bout (bas de l'image). Sa face regarde du
    côté `dehors` (vers l'extérieur de l'animal) : c'est elle que la lumière
    éclaire comme la peau en dessous."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    bords = []
    for p, largeur, t in zip(points, largeurs, travers):
        t = Vector(t).normalized() * largeur / 2
        bords.append((bm.verts.new(Vector(p) - t), bm.verts.new(Vector(p) + t)))
    n = len(points) - 1
    for i in range(n):
        (a, b), (c, d) = bords[i], bords[i + 1]
        face = bm.faces.new((a, b, d, c))
        # Dans Blender, v = 1 est le haut de l'image.
        for coin, (u, v) in zip(face.loops, ((u0, 1 - i / n), (u1, 1 - i / n),
                                             (u1, 1 - (i + 1) / n), (u0, 1 - (i + 1) / n))):
            coin[uv].uv = (u, v)
    bm.normal_update()
    if sum((f.normal.dot(Vector(dehors)) for f in bm.faces), 0.0) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    maillage = bpy.data.meshes.new("Carte")
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new("Carte", maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(MATERIAUX[materiau])
    for face in maillage.polygons:
        face.use_smooth = True
    PIECES.append(objet)
    return objet


def hasard(n, graine=0.0):
    """Un nombre entre 0 et 1 qui a l'air pris au hasard, mais toujours le
    même pour le même n (le modèle ne change pas d'un essai à l'autre)."""
    x = math.sin(n * 12.9898 + graine * 78.233) * 43758.5453
    return x - math.floor(x)


def fondre(materiau, cube, triangles_voulus, lissage=0.5, passes=4):
    """Fond tous les volumes en cours en une seule peau, sans couture.

    cube : la taille des petits cubes du remaillage (plus petit = plus fin).
    triangles_voulus : combien de triangles garder à la fin.
    """
    objet = reunir(list(PIECES), "Peau")
    PIECES.clear()
    objet.data.remesh_voxel_size = cube
    objet.data.remesh_voxel_adaptivity = 0.0
    bpy.context.view_layer.objects.active = objet
    with bpy.context.temp_override(object=objet, active_object=objet):
        bpy.ops.object.voxel_remesh()
    if passes:
        appliquer(objet, 'SMOOTH', factor=lissage, iterations=passes)
    rapport = triangles_voulus / max(triangles(objet), 1)
    if rapport < 1.0:
        appliquer(objet, 'DECIMATE', ratio=rapport)
    objet.data.materials.clear()
    objet.data.materials.append(MATERIAUX[materiau])
    for face in objet.data.polygons:
        face.use_smooth = True
        face.material_index = 0
    PIECES.append(objet)
    return objet


def peindre(objet, regle):
    """Change la couleur de certaines faces. regle(centre, normale) rend le
    nom d'une couleur, ou None pour garder la couleur de la face."""
    maillage = objet.data
    noms = [m.name for m in maillage.materials]
    for face in maillage.polygons:
        nom = regle(objet.matrix_world @ face.center, face.normal)
        if nom is None:
            continue
        if nom not in noms:
            maillage.materials.append(MATERIAUX[nom])
            noms.append(nom)
        face.material_index = noms.index(nom)


def morceau(nom, pivot, parent=None):
    """Réunit les volumes en cours en un objet nommé, origine au pivot."""
    objet = reunir(list(PIECES), nom)
    PIECES.clear()
    pivot = Vector(pivot)
    objet.data.transform(Matrix.Translation(-pivot))
    objet.location = pivot
    if parent is not None:
        objet.parent = parent
        objet.location = pivot - parent.matrix_world.translation
    bpy.context.view_layer.update()
    return objet


def triangles(objet):
    return sum(len(p.vertices) - 2 for p in objet.data.polygons)


def exporter(corps, nom):
    """Exporte l'animal (le corps et tous ses morceaux) dans son .glb."""
    bpy.ops.object.select_all(action='DESELECT')
    tous = [corps] + list(corps.children_recursive)
    for objet in tous:
        objet.select_set(True)
    chemin = os.path.join(DOSSIER_SORTIE, nom + ".glb")
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True,
                              export_animations=False, export_yup=True)
    total = sum(triangles(o) for o in tous)
    print("[animaux] %s : %d triangles (%s)" % (nom, total,
          ", ".join("%s %d" % (o.name, triangles(o)) for o in tous)))


def ranger(corps, nom):
    """Met l'animal dans sa propre collection du fichier Blender, et préfixe
    ses noms (« cheval_Tete ») pour que l'animal suivant puisse reprendre les
    noms « Corps », « Tete »..."""
    collection = bpy.data.collections.new(nom)
    bpy.context.scene.collection.children.link(collection)
    for objet in [corps] + list(corps.children_recursive):
        for ancienne in list(objet.users_collection):
            ancienne.objects.unlink(objet)
        collection.objects.link(objet)
        objet.name = nom + "_" + objet.name
        objet.data.name = objet.name


# --- Le cheval ---------------------------------------------------------------
# Un cheval bai de 1,60 m au garrot, au repos : il laisse reposer sa jambe
# arrière gauche, le sabot sur la pointe.

def jambe_avant(cote):
    x = 0.15 * cote
    # L'épaule : une grande plaque oblique, du garrot à la pointe de l'épaule.
    forme([((0.13 * cote, -0.48, 1.50), 0.07, 0.04, 0.06),
           ((0.175 * cote, -0.64, 1.33), 0.12, 0.045, 0.08),
           ((0.185 * cote, -0.79, 1.15), 0.075, 0.04, 0.08),
           ((0.185 * cote, -0.83, 1.09), 0.04, 0.03, 0.05)],
          "RobeCheval", cotes=10, ref=(cote, 0, 0), niveau=1)
    # Le bras, l'avant-bras, le genou, le canon, le boulet, le sabot.
    forme([((x * 1.08, -0.78, 1.13), 0.075, 0.085),
           ((x * 1.05, -0.725, 1.03), 0.088, 0.110),
           ((x, -0.665, 0.93), 0.098, 0.122),
           ((x, -0.660, 0.82), 0.098, 0.112),          # l'avant-bras, bien musclé
           ((x, -0.657, 0.70), 0.075, 0.085),
           ((x, -0.655, 0.60), 0.058, 0.064),
           ((x, -0.655, 0.535), 0.058, 0.062),         # le genou, carré
           ((x, -0.655, 0.47), 0.052, 0.055),
           ((x, -0.655, 0.41), 0.038, 0.048),          # le canon
           ((x, -0.655, 0.29), 0.038, 0.048),
           ((x, -0.657, 0.215), 0.050, 0.060),         # le boulet, rond
           ((x, -0.660, 0.170), 0.047, 0.055),
           ((x, -0.672, 0.125), 0.040, 0.046),         # le paturon, en biais
           ((x, -0.680, 0.100), 0.041, 0.045),
           ((x, -0.690, 0.080), 0.056, 0.060),         # la couronne
           ((x, -0.700, 0.020), 0.066, 0.074),         # le sabot, large
           ((x, -0.700, 0.0), 0.067, 0.075)],
          "RobeCheval", cotes=12, ref=(0, -1, 0), niveau=1)


def jambe_arriere(cote, au_repos=False):
    x = 0.17 * cote
    if not au_repos:
        points = [((x * 0.9, 0.52, 1.36), 0.13, 0.20),       # la hanche, dans la croupe
                  ((x * 1.15, 0.58, 1.16), 0.13, 0.27),       # la cuisse
                  ((x * 1.15, 0.60, 0.98), 0.115, 0.22),
                  ((x * 1.05, 0.63, 0.84), 0.092, 0.160),     # le grasset
                  ((x, 0.700, 0.70), 0.072, 0.112),           # la jambe (le gigot), musclée
                  ((x, 0.735, 0.62), 0.060, 0.092),
                  ((x, 0.752, 0.575), 0.056, 0.080),          # le jarret
                  ((x, 0.760, 0.52), 0.052, 0.072),
                  ((x, 0.752, 0.46), 0.045, 0.056),
                  ((x, 0.745, 0.36), 0.039, 0.050),           # le canon
                  ((x, 0.742, 0.27), 0.039, 0.049),
                  ((x, 0.740, 0.205), 0.050, 0.059),          # le boulet
                  ((x, 0.735, 0.165), 0.047, 0.054),
                  ((x, 0.722, 0.120), 0.040, 0.045),          # le paturon
                  ((x, 0.715, 0.100), 0.041, 0.045),
                  ((x, 0.706, 0.080), 0.055, 0.059),
                  ((x, 0.698, 0.020), 0.064, 0.071),          # le sabot
                  ((x, 0.698, 0.0), 0.065, 0.072)]
        pointe_du_jarret = (x, 0.802, 0.565)
    else:
        # La hanche descend un peu, le jarret plie et avance, le boulet se
        # casse vers l'avant : le sabot repose sur la pointe, talon levé.
        points = [((x * 0.9, 0.52, 1.34), 0.13, 0.20),
                  ((x * 1.15, 0.57, 1.13), 0.13, 0.27),
                  ((x * 1.15, 0.58, 0.95), 0.115, 0.22),
                  ((x * 1.05, 0.60, 0.81), 0.092, 0.160),
                  ((x, 0.665, 0.66), 0.072, 0.112),
                  ((x, 0.692, 0.595), 0.060, 0.092),
                  ((x, 0.715, 0.53), 0.056, 0.080),
                  ((x, 0.718, 0.475), 0.052, 0.072),
                  ((x, 0.700, 0.42), 0.045, 0.056),
                  ((x, 0.672, 0.32), 0.039, 0.050),
                  ((x, 0.648, 0.25), 0.039, 0.049),
                  ((x, 0.628, 0.185), 0.050, 0.059),
                  ((x, 0.622, 0.15), 0.047, 0.054),
                  ((x, 0.627, 0.105), 0.040, 0.045),
                  ((x, 0.635, 0.080), 0.055, 0.059),
                  ((x, 0.652, 0.044), 0.063, 0.070),
                  ((x, 0.657, 0.034), 0.064, 0.071)]
        pointe_du_jarret = (x, 0.765, 0.52)
    forme(points, "RobeCheval", cotes=12, ref=(0, -1, 0), niveau=1)
    boule(pointe_du_jarret, (0.024, 0.032, 0.032), "RobeCheval")


def couleurs_du_cheval(centre, normale):
    if centre.z < 0.072 and abs(centre.x) > 0.08:
        return "Sabot"
    if centre.z < 0.44 and abs(centre.x) > 0.08:
        return "BasCheval"     # les « bas » noirs du cheval bai
    return None


# Le cou : une ligne qui monte du garrot vers la nuque. Chaque anneau :
# (centre, demi-largeur, côté crinière, côté gorge).
# Les trois premiers anneaux sont AUSSI dans le corps (fondus dans les
# épaules et le poitrail) : ainsi la jointure ne fait pas de pli.
COU = [((0, -0.62, 1.25), 0.25, 0.27, 0.30),
       ((0, -0.80, 1.38), 0.19, 0.255, 0.24),
       ((0, -0.96, 1.50), 0.142, 0.205, 0.185),
       ((0, -1.08, 1.60), 0.112, 0.168, 0.145),
       ((0, -1.17, 1.68), 0.097, 0.138, 0.118),
       ((0, -1.23, 1.74), 0.090, 0.112, 0.098)]
NUQUE = Vector((0, -1.25, 1.78))
BOUT_DU_NEZ = Vector((0, -1.613, 1.23))


def le_long_du_cou(u):
    """Un point de la ligne du cou : u = 0 au premier anneau, 5 au dernier.
    Rend (centre, haut, demi-largeur, côté crinière, sens du cou)."""
    centres = [Vector(a[0]) for a in COU]
    i = min(int(u), len(COU) - 2)
    k = u - i

    def repere(j):
        sens = (centres[min(j + 1, len(COU) - 1)] - centres[max(j - 1, 0)]).normalized()
        return sens, (Vector((0, 0, 1)) - sens.z * sens).normalized()
    sens0, haut0 = repere(i)
    sens1, haut1 = repere(i + 1)
    centre = centres[i].lerp(centres[i + 1], k)
    haut = haut0.lerp(haut1, k).normalized()
    sens = sens0.lerp(sens1, k).normalized()
    a = COU[i][1] + (COU[i + 1][1] - COU[i][1]) * k
    b = COU[i][2] + (COU[i + 1][2] - COU[i][2]) * k
    return centre, haut, a, b, sens


def anneau_du_cou(u, facteur=1.0):
    """L'anneau du cou à la position u (0 à 5), grossi de `facteur`."""
    i = min(int(u), len(COU) - 2)
    k = u - i
    centre = Vector(COU[i][0]).lerp(Vector(COU[i + 1][0]), k)
    tailles = [(COU[i][j] + (COU[i + 1][j] - COU[i][j]) * k) * facteur for j in (1, 2, 3)]
    return (centre, *tailles)


def point_de_l_encolure(u, h, ecart):
    """Un point sur le côté gauche (+X) de l'encolure : u le long du cou (0 à
    5), h la hauteur sur l'ovale du cou (1 = la crête, 0 = le milieu du côté,
    négatif = plus bas), `ecart` la distance à la peau."""
    centre, haut, a, b, sens = le_long_du_cou(u)
    h = max(h, -0.55)
    return centre + haut * (b * h) + Vector((a * math.sqrt(max(1.0 - h * h, 0.0)) + ecart, 0, 0))


def criniere():
    """La crinière : une fine crête de crins sur le dessus du cou, et des
    dizaines de cartes de crins, en deux couches, qui retombent sur le côté
    gauche de l'encolure (+X). Les plus longues au milieu du cou."""
    aretes = []
    for u in (1.0, 1.8, 2.6, 3.4, 4.2, 5.0):
        centre, haut, a, b, sens = le_long_du_cou(u)
        aretes.append((centre + haut * (b * 0.93) + Vector((0.006, 0, 0)), 0.020, 0.020, 0.018))
    aretes.insert(0, (aretes[0][0] + Vector((0, 0.07, -0.04)), 0.012, 0.010, 0.010))
    aretes.append((NUQUE + Vector((-0.01, 0.02, 0.05)), 0.012, 0.010, 0.010))
    forme(aretes, "RacineCrins", cotes=8, ref=(0.3, 0, 1), niveau=1)
    n = 0
    u = 1.0
    while u < 5.0:
        centre, haut, a, b, sens = le_long_du_cou(u)
        milieu = math.sin(math.pi * min(max((u - 0.9) / 4.2, 0.0), 1.0))
        for couche in (0, 1):
            k = n * 2 + couche
            longueur = (0.10 + 0.26 * milieu) * (0.75 + 0.5 * hasard(k, 1.0)) * (0.8 if couche == 0 else 1.0)
            # De la crête vers le bas, en suivant le côté du cou ; les crins
            # s'écartent un peu de la peau en descendant, la couche du dessus
            # davantage.
            points, largeurs, travers = [], [], []
            for j in range(6):
                f = j / 5
                h = 0.99 - (longueur / b) * 0.85 * f
                ecart = 0.004 + (0.010 + 0.010 * couche) * f + 0.012 * f * f * hasard(k, 2.0)
                p = point_de_l_encolure(u + (hasard(k, 3.0) - 0.5) * 0.06, h, ecart)
                p += Vector((0, 0.03 * f * f, -0.01 * f))           # les crins tombent un peu en arrière
                if h < -0.55:
                    p += Vector((0, 0, -(-0.55 - h) * b))           # au-delà, ils pendent tout droit
                points.append(p)
                largeurs.append((0.07 + 0.03 * hasard(k, 4.0)) * (1.0 - 0.35 * f))
                travers.append(sens)
            u0 = 0.7 * hasard(k, 5.0)
            carte(points, largeurs, travers, (1, 0, 0.2), "CrinsCheval", u0, u0 + 0.3)
        n += 1
        u += 0.085


def tete_du_cheval():
    axe = BOUT_DU_NEZ - NUQUE
    sens = axe.normalized()
    haut = (Vector((0, 0, 1)) - sens.z * sens).normalized()
    penche = math.degrees(math.atan2(sens.z, -sens.y))

    def le_long(t, monte=0.0, cote=0.0):
        return NUQUE + axe * t + haut * monte + Vector((cote, 0, 0))

    # La tête, de la nuque au bout du nez : les ganaches bien marquées
    # (rondes, puis le bord de la mâchoire qui remonte), le chanfrein fin.
    forme([(le_long(-0.03, -0.01), 0.074, 0.060, 0.090),
           (le_long(0.07, -0.01), 0.104, 0.070, 0.165),
           (le_long(0.18), 0.116, 0.078, 0.200),        # les ganaches
           (le_long(0.27), 0.112, 0.080, 0.180),
           (le_long(0.35), 0.100, 0.079, 0.118),        # les yeux ; la mâchoire remonte
           (le_long(0.46), 0.082, 0.072, 0.088),
           (le_long(0.62), 0.066, 0.064, 0.070),        # le chanfrein
           (le_long(0.79), 0.063, 0.060, 0.066),
           (le_long(0.90), 0.071, 0.062, 0.078),        # les naseaux
           (le_long(0.97), 0.062, 0.050, 0.068),
           (le_long(1.0), 0.036, 0.027, 0.042)],
          "RobeCheval", cotes=16, ref=haut, niveau=1)
    for cote in (1, -1):
        # L'arcade au-dessus de l'œil.
        boule(le_long(0.30, 0.056, 0.084 * cote), (0.024, 0.040, 0.016), "RobeCheval", tourne=(penche, 0, 0))
    fondre("RobeCheval", 0.008, 1600, lissage=0.5, passes=3)
    peindre(PIECES[-1], lambda c, n: "MuseauCheval" if (c - NUQUE).dot(sens) > 0.87 * axe.length else None)
    for cote in (1, -1):
        # L'œil : grand, sombre et brillant.
        boule(le_long(0.315, 0.040, 0.089 * cote), (0.018, 0.027, 0.021), "Oeil", tourne=(penche, 0, 0),
              segments=10, anneaux=6)
        # Les naseaux : deux fentes sombres sur le devant du bout du nez.
        boule(le_long(0.955, 0.014, 0.043 * cote), (0.010, 0.024, 0.020), "Oeil",
              tourne=(penche, 0, 18 * cote), segments=8, anneaux=6)
    # Le toupet : des cartes de crins qui partent entre les oreilles et
    # tombent sur le front, un peu en éventail.
    for k, (decalage, longueur) in enumerate(((-0.030, 0.27), (-0.012, 0.33), (0.0, 0.36),
                                              (0.014, 0.31), (0.030, 0.25))):
        points, largeurs, travers = [], [], []
        for j in range(5):
            f = j / 4
            t = 0.01 + longueur * f
            # La hauteur au-dessus de l'axe de la tête : le front, puis le chanfrein.
            monte = 0.084 - 0.010 * f + 0.005 * (k % 2)
            points.append(le_long(t, monte, decalage * (0.5 + f)))
            largeurs.append(0.055 * (1.0 - 0.3 * f))
            travers.append((1, 0, 0))
        u0 = 0.7 * hasard(k, 9.0)
        carte(points, largeurs, travers, haut, "CrinsCheval", u0, u0 + 0.3)


def oreilles_du_cheval():
    for cote in (1, -1):
        base = NUQUE + Vector((0.050 * cote, 0.010, 0.030))
        forme([(base, 0.032, 0.022),
               (base + Vector((0.012 * cote, -0.018, 0.055)), 0.033, 0.025),
               (base + Vector((0.020 * cote, -0.030, 0.110)), 0.021, 0.015),
               (base + Vector((0.025 * cote, -0.036, 0.150)), 0.004, 0.003)],
              "RobeCheval", cotes=8, ref=(0, -1, 0), niveau=1)


def queue_du_cheval():
    """La queue : un tronçon court, d'où partent deux couches de cartes de
    crins posées en rond, qui tombent jusqu'aux jarrets en s'évasant un peu."""
    forme([((0, 0.84, 1.47), 0.046, 0.046),
           ((0, 0.91, 1.40), 0.054, 0.056),
           ((0, 0.945, 1.26), 0.060, 0.056),
           ((0, 0.955, 1.12), 0.050, 0.046),
           ((0, 0.955, 1.04), 0.026, 0.026)],
          "RacineCrins", cotes=10, ref=(0, 1, 0), niveau=1)

    def troncon(z):
        # Le milieu du tronçon à la hauteur z (il recule en descendant).
        k = min(max((1.47 - z) / 0.43, 0.0), 1.0)
        return Vector((0, 0.84 + 0.115 * math.sqrt(k), z))
    k = 0
    for couche, nombre, ecartement in ((0, 9, 0.55), (1, 15, 1.0)):
        for i in range(nombre):
            angle = 2 * math.pi * (i + 0.5 * couche) / nombre + 0.3 * hasard(k, 1.0)
            rayon = Vector((math.cos(angle), math.sin(angle), 0))
            travers = Vector((-math.sin(angle), math.cos(angle), 0))
            haut = 1.40 - 0.26 * hasard(k, 2.0) - 0.05 * couche
            bas = 0.50 + 0.12 * hasard(k, 3.0)
            onde = 0.012 * (hasard(k, 4.0) - 0.5)
            points, largeurs, travers_l = [], [], []
            for j in range(7):
                f = j / 6
                z = haut + (bas - haut) * f
                # Le rayon de la queue : serré au tronçon, évasé vers le bas.
                r = (0.030 + 0.050 * math.sin(math.pi * min(f * 1.3, 1.0) * 0.5) - 0.012 * f * f) * ecartement
                centre = troncon(z) if z > 1.04 else Vector((0, 0.955 + 0.03 * (1.04 - z), z))
                p = centre + rayon * (r + 0.02) + Vector((math.sin(f * 5.0 + k) * onde, 0, 0))
                points.append(p)
                largeurs.append((0.050 + 0.02 * hasard(k, 5.0)) * (1.0 - 0.3 * f))
                travers_l.append(travers)
            u0 = 0.7 * hasard(k, 6.0)
            carte(points, largeurs, travers_l, rayon, "CrinsCheval", u0, u0 + 0.3)
            k += 1


def cheval():
    # Le corps (le « tonneau ») : du poitrail à la pointe des fesses.
    # Chaque anneau : (centre, demi-largeur, dessus, dessous, pincement).
    forme([((0, -0.90, 1.17), 0.08, 0.09, 0.11),
           ((0, -0.85, 1.20), 0.17, 0.19, 0.22),             # le poitrail
           ((0, -0.74, 1.24), 0.235, 0.31, 0.33, 0.40),
           ((0, -0.56, 1.255), 0.26, 0.345, 0.38, 0.45),     # le garrot (1,60 m)
           ((0, -0.36, 1.23), 0.29, 0.31, 0.40, 0.30),       # le passage de sangle
           ((0, -0.10, 1.21), 0.32, 0.30, 0.395, 0.15),      # le ventre
           ((0, 0.16, 1.24), 0.31, 0.285, 0.345, 0.10),      # le rein, le flanc
           ((0, 0.38, 1.29), 0.295, 0.29, 0.25, 0.10),       # la croupe (1,58 m)
           ((0, 0.58, 1.28), 0.28, 0.26, 0.27, 0.10),        # les hanches
           ((0, 0.74, 1.26), 0.23, 0.22, 0.27, 0.10),
           ((0, 0.84, 1.24), 0.15, 0.17, 0.22),              # la pointe des fesses
           ((0, 0.885, 1.24), 0.05, 0.08, 0.10)],
          "RobeCheval", cotes=24, niveau=1)
    for cote in (1, -1):
        jambe_avant(cote)
    jambe_arriere(1, au_repos=True)
    jambe_arriere(-1)
    # La racine du cou fait partie du corps : elle se fond dans les épaules et
    # le poitrail, sans pli. L'encolure (qui, elle, bouge) en sort à mi-cou,
    # là où les deux surfaces se confondent.
    forme([anneau_du_cou(0.0), anneau_du_cou(0.8), anneau_du_cou(1.6, 0.97)],
          "RobeCheval", cotes=16, niveau=1)
    fondre("RobeCheval", 0.010, 5800, lissage=0.6, passes=5)
    peindre(PIECES[-1], couleurs_du_cheval)
    corps = morceau("Corps", (0, 0, 0))

    # L'encolure : le cou (un peu rentré à sa base, sous la peau du corps)
    # et sa crinière, qui tombe du côté droit.
    forme([anneau_du_cou(0.0, 0.95), anneau_du_cou(0.8, 0.95), anneau_du_cou(1.6, 0.985)] + COU[2:],
          "RobeCheval", cotes=16, niveau=1)
    fondre("RobeCheval", 0.010, 1000, lissage=0.5, passes=3)
    criniere()
    encolure = morceau("Encolure", (0, -0.64, 1.36), corps)

    tete_du_cheval()
    tete = morceau("Tete", NUQUE, encolure)
    oreilles_du_cheval()
    morceau("Oreilles", NUQUE + Vector((0, 0.01, 0.04)), tete)

    queue_du_cheval()
    morceau("Queue", (0, 0.84, 1.47), corps)
    # Un cheval un peu moins long : on resserre tout l'animal d'avant en arrière.
    resserrer(corps, 0.95)
    return corps


def resserrer(corps, facteur):
    """Raccourcit l'animal d'avant en arrière (le long de Y), morceaux compris."""
    for objet in [corps] + list(corps.children_recursive):
        objet.data.transform(Matrix.Diagonal((1.0, facteur, 1.0, 1.0)))
        if objet is not corps:
            objet.location.y *= facteur
    bpy.context.view_layer.update()


# --- La poule ----------------------------------------------------------------
# Une poule rousse, 40 cm de long. Elle picore : la tête tourne à la base du
# cou ; pour toucher le sol, Godot penche aussi un peu le corps.

COU_POULE = Vector((0, -0.095, 0.31))


def poule():
    # Le corps, comme un œuf penché, la queue relevée.
    forme([((0, -0.152, 0.282), 0.035, 0.035, 0.045),
           ((0, -0.132, 0.268), 0.082, 0.075, 0.092),    # le jabot
           ((0, -0.090, 0.255), 0.110, 0.094, 0.120),
           ((0, -0.030, 0.250), 0.120, 0.098, 0.126),
           ((0, 0.040, 0.256), 0.118, 0.094, 0.120),
           ((0, 0.105, 0.278), 0.098, 0.084, 0.098),
           ((0, 0.160, 0.312), 0.066, 0.066, 0.068),
           ((0, 0.196, 0.347), 0.028, 0.036, 0.032)],
          "PlumePoule", cotes=12, niveau=1)
    # Les ailes repliées, serrées contre les flancs, la pointe vers la queue.
    for cote in (1, -1):
        forme([((0.090 * cote, -0.075, 0.302), 0.012, 0.030, 0.025),
               ((0.108 * cote, -0.030, 0.296), 0.022, 0.050, 0.050),
               ((0.112 * cote, 0.040, 0.296), 0.022, 0.052, 0.048),
               ((0.098 * cote, 0.110, 0.308), 0.016, 0.036, 0.030),
               ((0.072 * cote, 0.165, 0.330), 0.008, 0.016, 0.012)],
              "PlumePouleSombre", cotes=6, niveau=1)
    # Les cuisses emplumées.
    for cote in (1, -1):
        boule((0.050 * cote, 0.025, 0.180), (0.040, 0.052, 0.052), "PlumePoule", segments=8, anneaux=6)
    # La queue : un éventail de plumes debout, noires aux reflets verts,
    # qui se courbent vers l'arrière.
    for dx, hauteur, recul in ((-0.032, 0.135, 0.110), (-0.012, 0.160, 0.085),
                               (0.012, 0.160, 0.085), (0.032, 0.135, 0.110)):
        base = Vector((dx * 0.4, 0.130, 0.315))
        forme([(base, 0.008, 0.030),
               (base + Vector((dx * 0.6, recul * 0.35, hauteur * 0.55)), 0.005, 0.032),
               (base + Vector((dx, recul * 0.75, hauteur * 0.92)), 0.004, 0.022),
               (base + Vector((dx * 1.1, recul * 1.15, hauteur * 1.0)), 0.003, 0.011),
               (base + Vector((dx * 1.15, recul * 1.40, hauteur * 0.93)), 0.001, 0.002)],
              "QueuePoule", cotes=6, ref=(0, 1, 0), niveau=0)
    # Les pattes jaunes et les doigts.
    for cote in (1, -1):
        x = 0.050 * cote
        cone((x, 0.016, 0.150), (x * 1.04, 0.004, 0.020), 0.011, 0.009, "PattePoule", cotes=6)
        cheville = Vector((x * 1.04, 0.004, 0.014))
        for angle in (-30, 0, 30):
            a = math.radians(angle) * cote
            bout = cheville + Vector((math.sin(a) * 0.058, -math.cos(a) * 0.058, -0.010))
            cone(cheville, bout, 0.0062, 0.0028, "PattePoule", cotes=4)
        cone(cheville, cheville + Vector((0, 0.032, -0.008)), 0.0058, 0.0028, "PattePoule", cotes=4)
    corps = morceau("Corps", (0, 0, 0))

    # Le cou, court et épais, avec sa collerette dorée qui s'étale sur les
    # épaules (elle recouvre la jointure avec le corps), puis la tête.
    forme([((0, -0.060, 0.262), 0.090, 0.075, 0.070),
           ((0, -0.095, 0.318), 0.078, 0.066, 0.062),
           ((0, -0.122, 0.370), 0.055, 0.050, 0.050),
           ((0, -0.140, 0.412), 0.040, 0.040, 0.040),
           ((0, -0.152, 0.440), 0.034, 0.034, 0.034)],
          "PlumePoule", cotes=14, ref=(0, 1, 0), niveau=1)
    boule((0, -0.162, 0.452), (0.031, 0.043, 0.034), "PlumePoule")
    fondre("PlumePoule", 0.003, 420, lissage=0.5, passes=4)
    # La collerette dorée : le haut du cou et la tête sont plus clairs ; le bas
    # du cou garde la couleur du corps, pour que la jointure ne se voie pas.
    peindre(PIECES[-1], lambda c, n: "PlumePouleClaire" if c.z > 0.345 - 0.4 * (c.y + 0.10) else None)
    cone((0, -0.197, 0.453), (0, -0.229, 0.443), 0.010, 0.0018, "BecPoule", cotes=8)
    # La crête : une lame rouge dentelée sur le dessus de la tête.
    forme([((0, -0.190, 0.474), 0.004, 0.008),
           ((0, -0.172, 0.486), 0.0045, 0.012),
           ((0, -0.152, 0.487), 0.0045, 0.012),
           ((0, -0.136, 0.479), 0.004, 0.008)],
          "Crete", cotes=8, ref=(0, 0, 1), niveau=0)
    for i, (y, h) in enumerate(((-0.184, 0.012), (-0.168, 0.018), (-0.152, 0.018),
                                (-0.138, 0.012))):
        cone((0, y, 0.484), (0, y + 0.004 * (i - 1.5), 0.484 + h), 0.0075, 0.002, "Crete", cotes=6)
    for cote in (1, -1):
        # Les barbillons sous le bec, l'œil.
        boule((0.007 * cote, -0.191, 0.425), (0.0055, 0.009, 0.014), "Crete", segments=6, anneaux=4)
        boule((0.026 * cote, -0.175, 0.461), (0.0055, 0.0065, 0.0065), "Oeil", segments=6, anneaux=4)
    morceau("Tete", COU_POULE, corps)
    return corps


# --- Les oiseaux : pigeon et hirondelle --------------------------------------
# Les ailes sont dessinées OUVERTES (comme en vol), le long de X, le dessus
# vers +Z : c'est plus simple à animer.
# L'aile du pigeon est en deux morceaux articulés : le BRAS (`AileGauche`,
# de l'épaule au poignet : les plumes du bras et les deux barres noires) et
# la MAIN (`AileGauche/MainGauche`, du poignet à la pointe : les grandes
# rémiges sombres). Au repos, l'aile est repliée par la ROTATION du bras
# (calculée par `repli_du_pigeon`). Dans Godot : garder la rotation de départ
# pour l'aile repliée ; mettre rotation = (0, 0, ±battement) pour l'aile
# ouverte qui bat (rotation autour de l'axe avant de l'oiseau) ; tourner la
# main autour de son axe Y (le haut de l'aile) la replie vers l'arrière.

# Où est le poignet, entre l'épaule (0) et la pointe (1) de l'aile.
POIGNET = 0.45


def aile(epaule, cote, envergure, corde, materiau, sombre, profil_aile, recul=0.02,
         cambrure=0.0, barres=False, debut=0.0, fin=1.0):
    """Une aile ouverte, de l'épaule jusqu'à la pointe des rémiges ; ou
    seulement le morceau de l'aile entre `debut` et `fin` (0 = l'épaule,
    1 = la pointe)."""
    epaule = Vector(epaule)
    # Le profil, coupé au morceau voulu (on ajoute les anneaux des deux bouts).
    profil = list(profil_aile)

    def largeur_a(t):
        for (t0, l0), (t1, l1) in zip(profil, profil[1:]):
            if t0 <= t <= t1:
                return l0 + (l1 - l0) * (t - t0) / max(t1 - t0, 1e-6)
        return profil[-1][1]
    garde = sorted({debut, fin} | {t for t, _ in profil if debut < t < fin})
    formes = []
    for t in garde:
        demi = corde * largeur_a(t) / 2
        # Le bord d'attaque reste presque droit ; les plumes partent en arrière.
        centre_y = demi - corde * 0.10 + recul * t * t
        formes.append((t, centre_y, demi))
    # Les anneaux sont dans le plan de l'aile : leur « haut » est l'avant (-Y),
    # leur côté est l'épaisseur. Donc : (centre, épaisseur, corde, corde).
    anneaux = [(epaule + Vector((cote * envergure * t, cy, 0.0)),
                0.007 * corde / 0.1 * (1.0 - 0.75 * t), demi, demi) for t, cy, demi in formes]
    objet = forme(anneaux, materiau, cotes=10, ref=(0, -1, 0), niveau=0)
    # La cambrure : le milieu de l'aile se bombe vers le haut, comme une voûte.
    if cambrure:
        for sommet in objet.data.vertices:
            t = min(max(abs(sommet.co.x - epaule.x) / envergure, formes[0][0]), formes[-1][0])
            cy, demi = formes[-1][1], formes[-1][2]
            for (t0, cy0, d0), (t1, cy1, d1) in zip(formes, formes[1:]):
                if t0 <= t <= t1:
                    k = (t - t0) / max(t1 - t0, 1e-6)
                    cy, demi = cy0 + (cy1 - cy0) * k, d0 + (d1 - d0) * k
                    break
            u = max(-1.0, min(1.0, (sommet.co.y - epaule.y - cy) / max(demi, 1e-6)))
            sommet.co.z += cambrure * (1.0 - u * u) * (1.0 - 0.6 * t)

    def regle(c, n):
        t = abs(c.x - epaule.x) / envergure
        if t > 0.64:
            return sombre                     # les rémiges, sombres
        return None
    peindre(objet, regle)
    if barres and debut < 0.38:
        # Les deux barres noires du pigeon biset, en travers de l'aile.
        for u in (0.52, 0.74):
            for t0, t1 in ((0.04, 0.38),):
                debut = epaule + Vector((cote * envergure * t0, corde * (u - 0.10), 0.0))
                fin = epaule + Vector((cote * envergure * t1, corde * (u - 0.10) + 0.010, 0.0))
                bm = bmesh.new()
                # Une petite bande, posée juste au-dessus de l'aile.
                hauteur = cambrure * (1.0 - (2 * u - 1) ** 2) * 0.9 + 0.0035
                d = Vector((0, 0.0055, 0))
                v = [bm.verts.new(p) for p in (debut - d, fin - d, fin + d, debut + d)]
                for p in v:
                    p.co.z += hauteur
                bm.faces.new(v)
                bande = _objet(bm, sombre, 0)
                for face in bande.data.polygons:
                    face.use_smooth = False
    return objet


def repli_du_pigeon(cote):
    """La rotation qui replie l'aile ouverte contre le flanc.
    L'envergure part vers l'arrière (et un peu vers le bas), le bord de fuite
    remonte sur le dos : le dessus de l'aile regarde vers l'extérieur."""
    envergure = Vector((0.06 * cote, 1.0, -0.22)).normalized()
    corde = Vector((-0.78 * cote, 0.12, 0.62))
    corde = (corde - corde.dot(envergure) * envergure).normalized()
    axe_x = envergure * cote          # l'aile droite s'ouvre vers -X
    axe_z = axe_x.cross(corde)
    return Matrix((axe_x, corde, axe_z)).transposed()


PROFIL_PIGEON = ((0.0, 0.70), (0.12, 1.0), (0.35, 1.0), (0.60, 0.86), (0.80, 0.62),
                 (0.93, 0.36), (1.0, 0.12))
PROFIL_HIRONDELLE = ((0.0, 0.90), (0.10, 1.0), (0.30, 0.86), (0.55, 0.60), (0.80, 0.36),
                     (0.95, 0.16), (1.0, 0.05))


def pigeon():
    forme([((0, -0.105, 0.125), 0.020, 0.022, 0.025),
           ((0, -0.085, 0.118), 0.048, 0.045, 0.055),    # le jabot
           ((0, -0.045, 0.112), 0.062, 0.046, 0.062),
           ((0, 0.005, 0.110), 0.058, 0.040, 0.052),
           ((0, 0.055, 0.116), 0.042, 0.032, 0.036),
           ((0, 0.095, 0.122), 0.026, 0.022, 0.020),
           ((0, 0.112, 0.125), 0.010, 0.010, 0.008)],
          "PlumePigeon", cotes=12, niveau=1)
    # La queue, plate, avec sa bande noire au bout.
    forme([((0, 0.080, 0.124), 0.026, 0.010),
           ((0, 0.140, 0.116), 0.034, 0.007),
           ((0, 0.185, 0.108), 0.040, 0.005),
           ((0, 0.198, 0.106), 0.036, 0.004)],
          "PlumePigeon", cotes=8, niveau=0)
    peindre(PIECES[-1], lambda c, n: "PlumePigeonSombre" if c.y > 0.172 else None)
    # Les pattes roses et courtes.
    for cote in (1, -1):
        x = 0.020 * cote
        cone((x, 0.004, 0.080), (x * 1.1, -0.002, 0.010), 0.0055, 0.0045, "PattePigeon", cotes=5)
        cheville = Vector((x * 1.1, -0.002, 0.007))
        for angle in (-25, 0, 25):
            a = math.radians(angle) * cote
            cone(cheville, cheville + Vector((math.sin(a) * 0.030, -math.cos(a) * 0.030, -0.005)),
                 0.0035, 0.0018, "PattePigeon", cotes=4)
        cone(cheville, cheville + Vector((0, 0.018, -0.005)), 0.0032, 0.0018, "PattePigeon", cotes=4)
    corps = morceau("Corps", (0, 0, 0))

    # Le cou irisé (large à la base, il couvre la jointure) et la petite tête.
    forme([((0, -0.058, 0.118), 0.050, 0.040, 0.045),
           ((0, -0.074, 0.145), 0.040, 0.034, 0.036),
           ((0, -0.086, 0.172), 0.027, 0.027),
           ((0, -0.094, 0.192), 0.021, 0.022)],
          "GorgePigeon", cotes=12, ref=(0, 1, 0), niveau=1)
    boule((0, -0.098, 0.203), (0.020, 0.026, 0.020), "TetePigeon")
    fondre("GorgePigeon", 0.0025, 270, lissage=0.5, passes=3)
    peindre(PIECES[-1], lambda c, n: "TetePigeon" if c.z > 0.180 else (
        "PlumePigeon" if c.z < 0.128 else None))
    cone((0, -0.119, 0.200), (0, -0.140, 0.195), 0.0055, 0.0012, "BecPigeon", cotes=6)
    boule((0, -0.118, 0.205), (0.006, 0.006, 0.004), "CirePigeon", segments=6, anneaux=4)
    for cote in (1, -1):
        boule((0.0165 * cote, -0.106, 0.208), (0.0042, 0.0042, 0.0042), "OeilPigeon", segments=6, anneaux=4)
    morceau("Tete", (0, -0.070, 0.148), corps)

    # Les ailes, ouvertes dans leur repère, repliées par la rotation du nœud.
    # Le bras et la main se recouvrent un peu au poignet : quand la main se
    # replie, on ne voit pas de trou.
    envergure = 0.27
    for cote, nom, main in ((1, "AileGauche", "MainGauche"), (-1, "AileDroite", "MainDroite")):
        epaule = Vector((0.055 * cote, -0.050, 0.108))
        reglages = dict(recul=0.03, cambrure=0.018)
        aile(epaule, cote, envergure, 0.12, "PlumePigeon", "PlumePigeonSombre", PROFIL_PIGEON,
             barres=True, debut=0.0, fin=POIGNET + 0.03, **reglages)
        bras = morceau(nom, epaule, corps)
        aile(epaule, cote, envergure, 0.12, "PlumePigeon", "PlumePigeonSombre", PROFIL_PIGEON,
             debut=POIGNET - 0.02, fin=1.0, **reglages)
        poignet = epaule + Vector((cote * envergure * POIGNET, 0.0, 0.0))
        morceau(main, poignet, bras)
        bras.rotation_euler = repli_du_pigeon(cote).to_euler()
    return corps


def oiseau():
    """Une hirondelle en vol, ailes ouvertes. Origine au centre du corps."""
    forme([((0, -0.058, 0.000), 0.008, 0.008, 0.008),
           ((0, -0.048, 0.001), 0.015, 0.014, 0.014),    # la tête
           ((0, -0.034, 0.000), 0.014, 0.012, 0.012),
           ((0, -0.015, 0.000), 0.019, 0.016, 0.018),
           ((0, 0.015, 0.000), 0.016, 0.014, 0.015),
           ((0, 0.042, 0.001), 0.009, 0.009, 0.008),
           ((0, 0.055, 0.002), 0.004, 0.004, 0.004)],
          "DosHirondelle", cotes=10, niveau=1)

    def ventre(c, n):
        if c.z < -0.004 and c.y < -0.038:
            return "GorgeHirondelle"
        if c.z < -0.004:
            return "VentreHirondelle"
        if c.y < -0.055:
            return "GorgeHirondelle"     # le front roux
        return None
    peindre(PIECES[-1], ventre)
    cone((0, -0.060, 0.000), (0, -0.068, -0.001), 0.003, 0.0006, "BecPigeon", cotes=5)
    # La queue fourchue : deux longs filets.
    for cote in (1, -1):
        forme([((0.004 * cote, 0.040, 0.002), 0.010, 0.0025),
               ((0.012 * cote, 0.080, 0.001), 0.008, 0.0018),
               ((0.022 * cote, 0.120, 0.000), 0.004, 0.0012),
               ((0.028 * cote, 0.140, 0.000), 0.0015, 0.0008)],
              "DosHirondelle", cotes=6, niveau=0)
    corps = morceau("Corps", (0, 0, 0))
    for cote, nom in ((1, "AileGauche"), (-1, "AileDroite")):
        epaule = Vector((0.012 * cote, -0.022, 0.006))
        aile(epaule, cote, 0.15, 0.055, "DosHirondelle", "DosHirondelle", PROFIL_HIRONDELLE,
             recul=0.07, cambrure=0.005)
        morceau(nom, epaule, corps)
    return corps


# --- C'est parti -------------------------------------------------------------

bpy.ops.wm.read_factory_settings(use_empty=True)
# Blender en français traduit aussi le nom des nœuds : atelier.py les cherche
# par leur nom anglais.
bpy.context.preferences.view.use_translate_new_dataname = False
atelier.COULEURS.update(COULEURS_ANIMAUX)
creer_materiaux()
os.makedirs(DOSSIER_SORTIE, exist_ok=True)

for nom, fabriquer in (("cheval", cheval), ("poule", poule), ("pigeon", pigeon), ("oiseau", oiseau)):
    corps = fabriquer()
    exporter(corps, nom)
    ranger(corps, nom)

os.makedirs(os.path.dirname(FICHIER_BLEND), exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0   # pas de copie « .blend1 »
bpy.ops.wm.save_as_mainfile(filepath=FICHIER_BLEND)
