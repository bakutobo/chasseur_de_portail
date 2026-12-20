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
# séparés (corps, encolure, tête, queue, ailes). Chaque morceau a son ORIGINE
# à l'endroit où il tourne (la nuque pour la tête, l'épaule pour une aile...).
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
    "CrinsCheval":    ((0.012, 0.009, 0.008), 0.72, 0.0),
    "BasCheval":      ((0.020, 0.014, 0.011), 0.62, 0.0),
    "MuseauCheval":   ((0.070, 0.040, 0.027), 0.68, 0.0),
    "Sabot":          ((0.040, 0.034, 0.030), 0.60, 0.0),
    "Oeil":           ((0.006, 0.004, 0.003), 0.12, 0.0),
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
    forme([((x * 1.08, -0.78, 1.13), 0.072, 0.080),
           ((x * 1.05, -0.725, 1.03), 0.082, 0.105),
           ((x, -0.665, 0.93), 0.088, 0.110),
           ((x, -0.660, 0.82), 0.084, 0.098),          # l'avant-bras, musclé
           ((x, -0.655, 0.66), 0.058, 0.068),
           ((x, -0.655, 0.535), 0.051, 0.057),         # le genou
           ((x, -0.655, 0.47), 0.046, 0.050),
           ((x, -0.655, 0.41), 0.032, 0.043),          # le canon, fin
           ((x, -0.655, 0.28), 0.032, 0.042),
           ((x, -0.657, 0.205), 0.042, 0.052),         # le boulet
           ((x, -0.663, 0.16), 0.039, 0.046),
           ((x, -0.677, 0.105), 0.035, 0.040),         # le paturon, en biais
           ((x, -0.687, 0.08), 0.047, 0.051),          # la couronne
           ((x, -0.697, 0.02), 0.057, 0.064),          # le sabot
           ((x, -0.697, 0.0), 0.058, 0.065)],
          "RobeCheval", cotes=12, ref=(0, -1, 0), niveau=1)


def jambe_arriere(cote, au_repos=False):
    x = 0.17 * cote
    if not au_repos:
        points = [((x * 0.9, 0.52, 1.36), 0.13, 0.20),       # la hanche, dans la croupe
                  ((x * 1.15, 0.58, 1.16), 0.13, 0.27),       # la cuisse
                  ((x * 1.15, 0.60, 0.98), 0.115, 0.22),
                  ((x * 1.05, 0.63, 0.84), 0.085, 0.15),      # le grasset
                  ((x, 0.700, 0.70), 0.060, 0.092),           # la jambe (le gigot)
                  ((x, 0.752, 0.575), 0.050, 0.074),          # le jarret
                  ((x, 0.760, 0.52), 0.046, 0.066),
                  ((x, 0.752, 0.46), 0.040, 0.050),
                  ((x, 0.745, 0.36), 0.033, 0.044),           # le canon
                  ((x, 0.742, 0.27), 0.033, 0.043),
                  ((x, 0.740, 0.205), 0.042, 0.051),          # le boulet
                  ((x, 0.733, 0.16), 0.039, 0.045),
                  ((x, 0.718, 0.105), 0.035, 0.039),          # le paturon
                  ((x, 0.708, 0.08), 0.046, 0.050),
                  ((x, 0.698, 0.02), 0.056, 0.062),           # le sabot
                  ((x, 0.698, 0.0), 0.057, 0.063)]
        pointe_du_jarret = (x, 0.800, 0.565)
    else:
        # La hanche descend un peu, le jarret plie et avance, le boulet se
        # casse vers l'avant : le sabot repose sur la pointe, talon levé.
        points = [((x * 0.9, 0.52, 1.34), 0.13, 0.20),
                  ((x * 1.15, 0.57, 1.13), 0.13, 0.27),
                  ((x * 1.15, 0.58, 0.95), 0.115, 0.22),
                  ((x * 1.05, 0.60, 0.81), 0.085, 0.15),
                  ((x, 0.665, 0.66), 0.060, 0.092),
                  ((x, 0.715, 0.53), 0.050, 0.074),
                  ((x, 0.718, 0.475), 0.046, 0.066),
                  ((x, 0.700, 0.42), 0.040, 0.050),
                  ((x, 0.672, 0.32), 0.033, 0.044),
                  ((x, 0.648, 0.25), 0.033, 0.043),
                  ((x, 0.628, 0.185), 0.042, 0.051),
                  ((x, 0.622, 0.15), 0.039, 0.045),
                  ((x, 0.627, 0.105), 0.035, 0.039),
                  ((x, 0.635, 0.080), 0.046, 0.050),
                  ((x, 0.652, 0.040), 0.055, 0.061),
                  ((x, 0.657, 0.030), 0.056, 0.062)]
        pointe_du_jarret = (x, 0.763, 0.52)
    forme(points, "RobeCheval", cotes=12, ref=(0, -1, 0), niveau=1)
    boule(pointe_du_jarret, (0.022, 0.030, 0.030), "RobeCheval")


def couleurs_du_cheval(centre, normale):
    if centre.z < 0.072 and abs(centre.x) > 0.08:
        return "Sabot"
    if centre.z < 0.44 and abs(centre.x) > 0.08:
        return "BasCheval"     # les « bas » noirs du cheval bai
    return None


# Le cou : une ligne qui monte du garrot vers la nuque. Chaque anneau :
# (centre, demi-largeur, côté crinière, côté gorge).
# Le premier anneau est caché dans le poitrail : quand la tête baisse,
# rien ne dépasse au-dessus du garrot.
COU = [((0, -0.62, 1.25), 0.25, 0.27, 0.30),
       ((0, -0.80, 1.38), 0.19, 0.255, 0.24),
       ((0, -0.96, 1.50), 0.142, 0.205, 0.185),
       ((0, -1.08, 1.60), 0.112, 0.168, 0.145),
       ((0, -1.17, 1.68), 0.097, 0.138, 0.118),
       ((0, -1.23, 1.74), 0.090, 0.112, 0.098)]
NUQUE = Vector((0, -1.25, 1.78))
BOUT_DU_NEZ = Vector((0, -1.58, 1.28))


def le_dessus_du_cou():
    """Les points de la crête du cou (là où pousse la crinière)."""
    points = []
    centres = [Vector(a[0]) for a in COU]
    for i, anneau in enumerate(COU):
        sens = (centres[min(i + 1, len(COU) - 1)] - centres[max(i - 1, 0)]).normalized()
        haut = (Vector((0, 0, 1)) - sens.z * sens).normalized()
        points.append((centres[i] + haut * anneau[2] * 0.92, haut, sens))
    return points


def tete_du_cheval():
    axe = BOUT_DU_NEZ - NUQUE
    sens = axe.normalized()
    haut = (Vector((0, 0, 1)) - sens.z * sens).normalized()
    penche = math.degrees(math.atan2(sens.z, -sens.y))

    def le_long(t, monte=0.0, cote=0.0):
        return NUQUE + axe * t + haut * monte + Vector((cote, 0, 0))

    # La tête, de la nuque au bout du nez : large aux ganaches, fine au chanfrein.
    forme([(le_long(-0.03, -0.01), 0.080, 0.064, 0.095),
           (le_long(0.08, -0.01), 0.112, 0.076, 0.168),
           (le_long(0.20), 0.125, 0.084, 0.196),        # les ganaches, bien rondes
           (le_long(0.32), 0.116, 0.083, 0.145),        # les yeux
           (le_long(0.45), 0.094, 0.076, 0.103),
           (le_long(0.62), 0.076, 0.069, 0.080),        # le chanfrein
           (le_long(0.80), 0.074, 0.065, 0.076),
           (le_long(0.90), 0.080, 0.067, 0.087),        # les naseaux
           (le_long(0.97), 0.069, 0.054, 0.074),
           (le_long(1.0), 0.040, 0.029, 0.045)],
          "RobeCheval", cotes=16, ref=haut, niveau=1)
    for cote in (1, -1):
        # L'arcade au-dessus de l'œil.
        boule(le_long(0.29, 0.056, 0.090 * cote), (0.026, 0.040, 0.016), "RobeCheval", tourne=(penche, 0, 0))
    fondre("RobeCheval", 0.008, 1800, lissage=0.5, passes=3)
    peindre(PIECES[-1], lambda c, n: "MuseauCheval" if (c - NUQUE).dot(sens) > 0.87 * axe.length else None)
    for cote in (1, -1):
        boule(le_long(0.305, 0.040, 0.096 * cote), (0.016, 0.024, 0.019), "Oeil", tourne=(penche, 0, 0),
              segments=10, anneaux=6)
        # Les naseaux : deux fentes sombres sur le devant du bout du nez.
        boule(le_long(0.955, 0.014, 0.045 * cote), (0.010, 0.024, 0.020), "Oeil",
              tourne=(penche, 0, 18 * cote), segments=8, anneaux=6)
    # Le toupet : les crins qui tombent sur le front.
    forme([(le_long(-0.04, 0.066), 0.038, 0.022, 0.012),
           (le_long(0.08, 0.080), 0.050, 0.020, 0.012),
           (le_long(0.18, 0.083), 0.044, 0.013, 0.010),
           (le_long(0.25, 0.079), 0.022, 0.006, 0.006)],
          "CrinsCheval", cotes=8, ref=haut, niveau=1)


def oreilles_du_cheval():
    for cote in (1, -1):
        base = NUQUE + Vector((0.050 * cote, 0.010, 0.030))
        forme([(base, 0.032, 0.022),
               (base + Vector((0.012 * cote, -0.018, 0.055)), 0.033, 0.025),
               (base + Vector((0.020 * cote, -0.030, 0.110)), 0.021, 0.015),
               (base + Vector((0.025 * cote, -0.036, 0.150)), 0.004, 0.003)],
              "RobeCheval", cotes=8, ref=(0, -1, 0), niveau=1)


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
    # La racine du cou fait partie du corps : elle se fond dans les épaules
    # et le poitrail. L'encolure (qui, elle, bouge) la recouvre.
    # Elle reste courte : quand la tête baisse, elle ne doit pas faire de bosse.
    forme([COU[0], (COU[1][0], COU[1][1] * 0.92, COU[1][2] * 0.85, COU[1][3] * 0.92)],
          "RobeCheval", cotes=16, niveau=1)
    fondre("RobeCheval", 0.010, 6600, lissage=0.6, passes=5)
    peindre(PIECES[-1], couleurs_du_cheval)
    corps = morceau("Corps", (0, 0, 0))

    # L'encolure : le cou, fondu, et sa crinière, qui tombe du côté droit.
    forme(COU, "RobeCheval", cotes=16, niveau=1)
    fondre("RobeCheval", 0.010, 1100, lissage=0.5, passes=3)
    crete = le_dessus_du_cou()
    anneaux_criniere = [(crete[1][0] + Vector((-0.02, 0.06, -0.03)), 0.030, 0.020, 0.040)]
    for i, (point, haut, sens) in enumerate(crete[1:], start=1):
        anneaux_criniere.append((point + Vector((-0.040, 0, 0)) - haut * 0.02, 0.045, 0.032, 0.13))
    anneaux_criniere.append((NUQUE + Vector((-0.02, 0.02, 0.05)), 0.025, 0.020, 0.030))
    forme(anneaux_criniere, "CrinsCheval", cotes=10, ref=(-0.6, 0, 1), niveau=1)
    encolure = morceau("Encolure", (0, -0.64, 1.36), corps)

    tete_du_cheval()
    tete = morceau("Tete", NUQUE, encolure)
    oreilles_du_cheval()
    morceau("Oreilles", NUQUE + Vector((0, 0.01, 0.04)), tete)

    # La queue : le tronçon part haut, les crins tombent jusqu'aux jarrets.
    forme([((0, 0.84, 1.47), 0.050, 0.050),
           ((0, 0.91, 1.40), 0.058, 0.060),
           ((0, 0.945, 1.25), 0.075, 0.065),
           ((0, 0.955, 1.05), 0.085, 0.070),
           ((0, 0.950, 0.85), 0.090, 0.070),
           ((0, 0.940, 0.68), 0.075, 0.060),
           ((0, 0.935, 0.58), 0.045, 0.035),
           ((0, 0.932, 0.53), 0.012, 0.012)],
          "CrinsCheval", cotes=12, ref=(0, 1, 0), niveau=1)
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
# Le pigeon, au repos, a ses ailes repliées par la ROTATION de leur nœud
# (calculée par `repli_du_pigeon`). Dans Godot : garder la rotation de départ
# pour l'aile repliée ; mettre rotation = (0, 0, ±battement) pour l'aile
# ouverte qui bat (rotation autour de l'axe avant de l'oiseau).

def aile(epaule, cote, envergure, corde, materiau, sombre, profil_aile, recul=0.02,
         cambrure=0.0, barres=False):
    """Une aile ouverte, de l'épaule jusqu'à la pointe des rémiges."""
    epaule = Vector(epaule)
    formes = []
    for t, largeur in profil_aile:
        demi = corde * largeur / 2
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
            t = min(abs(sommet.co.x - epaule.x) / envergure, 1.0)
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
    if barres:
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
    for cote, nom in ((1, "AileGauche"), (-1, "AileDroite")):
        epaule = Vector((0.055 * cote, -0.050, 0.108))
        aile(epaule, cote, 0.27, 0.12, "PlumePigeon", "PlumePigeonSombre", PROFIL_PIGEON,
             recul=0.03, cambrure=0.018, barres=True)
        objet = morceau(nom, epaule, corps)
        objet.rotation_euler = repli_du_pigeon(cote).to_euler()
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
