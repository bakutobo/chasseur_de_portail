# chevalier.py : fabrique le héros, un chevalier en armure, et son épée.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/chevalier.py -- \
#       assets/animations/quaternius/ual1_standard.glb \
#       assets/modeles/chevalier
#
# (Un troisième dossier, en plus, reçoit des photos d'aperçu.)
#
# Ce que fait le script :
#   1. Il ouvre le pack d'animations Quaternius. Ce pack contient un squelette
#      humain et un corps de mannequin aux bonnes proportions.
#   2. Il garde ce corps comme « corps sous l'armure » : la cotte de mailles,
#      les gants et le cuir ne sont que des couleurs posées sur le mannequin.
#   3. Il construit l'armure pièce par pièce (heaume, plastron, épaulières,
#      gantelets, jambières, bouclier...) avec des formes simples.
#      Chaque pièce est accrochée à UN os : elle le suit sans se déformer,
#      comme une vraie plaque d'armure.
#   4. Il exporte le chevalier (chevalier.glb) et l'épée (epee.glb).
#
# Comme le chevalier garde le squelette du pack, tous les gestes du pack
# marchent sur lui sans réglage.
#
# Repères dans Blender : Z = le haut, -Y = devant le personnage,
# +X = SA gauche. Les mesures sont en mètres. Le personnage fait 1,83 m.

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
PACK = ARGUMENTS[0]
DOSSIER_SORTIE = ARGUMENTS[1]
DOSSIER_APERCUS = ARGUMENTS[2] if len(ARGUMENTS) > 2 else ""

# --- Les couleurs de la direction artistique -------------------------------
# Une palette sourde : acier sombre, mailles, cuir, tissu rouge foncé, un peu
# de laiton. Pas de bleu : il est réservé aux portails et aux pouvoirs.
# Chaque ligne : (rouge, vert, bleu), rugosité (1 = mat), métal (1 = métal).
COULEURS = {
    "Maille":     ((0.085, 0.088, 0.095), 0.62, 0.7),
    "Gambison":   ((0.060, 0.050, 0.042), 0.95, 0.0),
    "Gants":      ((0.040, 0.030, 0.022), 0.80, 0.0),
    "Acier":      ((0.230, 0.240, 0.260), 0.46, 1.0),
    "AcierSombre": ((0.085, 0.090, 0.100), 0.50, 1.0),
    "AcierLame":  ((0.620, 0.630, 0.640), 0.22, 1.0),
    "Laiton":     ((0.360, 0.250, 0.085), 0.45, 1.0),
    "Cuir":       ((0.090, 0.055, 0.032), 0.75, 0.0),
    "CuirSombre": ((0.030, 0.022, 0.018), 0.80, 0.0),
    "Tissu":      ((0.230, 0.028, 0.030), 0.95, 0.0),
    "TissuSombre": ((0.110, 0.016, 0.018), 0.95, 0.0),
    "Noir":       ((0.004, 0.004, 0.005), 0.90, 0.0),
}
MATERIAUX = {}
PIECES = []        # Les pièces d'équipement, avant de les réunir.


def creer_materiaux():
    for nom, (couleur, rugosite, metal) in COULEURS.items():
        materiau = bpy.data.materials.new(nom)
        materiau.use_nodes = True
        shader = materiau.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*couleur, 1.0)
        shader.inputs["Roughness"].default_value = rugosite
        shader.inputs["Metallic"].default_value = metal
        MATERIAUX[nom] = materiau


# --- Les outils pour fabriquer une pièce -----------------------------------

def _finir(bm, os_, materiau, lisse, liste):
    """Transforme la forme en objet Blender accroché à l'os `os_`."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    maillage = bpy.data.meshes.new("Piece")
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new("Piece", maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(MATERIAUX[materiau])
    for face in maillage.polygons:
        face.use_smooth = lisse
    groupe = objet.vertex_groups.new(name=os_)
    groupe.add(range(len(maillage.vertices)), 1.0, 'REPLACE')
    liste.append(objet)
    return objet


def boite(os_, centre, taille, materiau, tourne=(0, 0, 0), biseau=0.006,
          effile=(1.0, 1.0), repere=None, liste=None):
    """Une boîte aux arêtes adoucies.

    centre : où elle est. taille : largeur (X), profondeur (Y), hauteur (Z).
    tourne : rotation en degrés autour de X, Y, Z.
    effile : le haut est plus étroit que le bas (1.0 = pareil).
    """
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for sommet in bm.verts:
        sommet.co.x *= taille[0]
        sommet.co.y *= taille[1]
        sommet.co.z *= taille[2]
        if sommet.co.z > 0:
            sommet.co.x *= effile[0]
            sommet.co.y *= effile[1]
    if biseau > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=biseau, segments=1,
                        affect='EDGES', profile=0.5)
    rotation = Euler([math.radians(a) for a in tourne]).to_matrix().to_4x4()
    matrice = Matrix.Translation(Vector(centre)) @ rotation
    if repere is not None:
        matrice = repere @ matrice
    bm.transform(matrice)
    return _finir(bm, os_, materiau, False, PIECES if liste is None else liste)


def tube(os_, depart, arrivee, rayon_depart, rayon_arrivee, materiau,
         cotes=10, lisse=False, repere=None, liste=None):
    """Un tube (ou un cône) entre deux points."""
    depart, arrivee = Vector(depart), Vector(arrivee)
    axe = arrivee - depart
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=cotes,
                          radius1=rayon_depart, radius2=rayon_arrivee,
                          depth=axe.length)
    rotation = axe.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    matrice = Matrix.Translation((depart + arrivee) / 2) @ rotation
    if repere is not None:
        matrice = repere @ matrice
    bm.transform(matrice)
    return _finir(bm, os_, materiau, lisse, PIECES if liste is None else liste)


def coque(os_, centre, rayons, materiau, coupe_sous=None, coupe_devant=None,
          segments=20, anneaux=12, lisse=True):
    """Une boule aplatie. On peut en couper le bas (casque, épaulière)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=anneaux,
                              radius=1.0)
    for sommet in bm.verts:
        sommet.co.x *= rayons[0]
        sommet.co.y *= rayons[1]
        sommet.co.z *= rayons[2]
    if coupe_sous is not None:
        # On enlève tout ce qui est plus bas que `coupe_sous`.
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                               plane_co=(0, 0, coupe_sous), plane_no=(0, 0, -1),
                               clear_outer=True)
    if coupe_devant is not None:
        position, normale = coupe_devant
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                               plane_co=position, plane_no=normale,
                               clear_outer=True)
    bmesh.ops.holes_fill(bm, edges=bm.edges[:])
    bm.transform(Matrix.Translation(Vector(centre)))
    return _finir(bm, os_, materiau, lisse, PIECES)


def profil(os_, etapes, materiau, axe='Z', cotes=16, lisse=True, ferme=True):
    """Une forme ronde qui change de taille en chemin (plastron, jambière...).

    etapes : une liste de (centre, rayon_a, rayon_b). Chaque étape est un
    anneau ovale ; la forme relie les anneaux entre eux.
    axe 'Z' : la forme est debout (anneaux à plat, rayon_a en X, rayon_b en Y).
    axe 'X' : la forme est couchée le long d'un bras (rayon_a en Y, rayon_b en Z).
    """
    bm = bmesh.new()
    anneaux = []
    for centre, rayon_a, rayon_b in etapes:
        anneau = []
        for i in range(cotes):
            angle = 2 * math.pi * i / cotes
            a, b = math.cos(angle) * rayon_a, math.sin(angle) * rayon_b
            decalage = Vector((a, b, 0)) if axe == 'Z' else Vector((0, a, b))
            anneau.append(bm.verts.new(Vector(centre) + decalage))
        anneaux.append(anneau)
    for bas, haut in zip(anneaux, anneaux[1:]):
        for i in range(cotes):
            j = (i + 1) % cotes
            bm.faces.new((bas[i], bas[j], haut[j], haut[i]))
    if ferme:
        bm.faces.new(anneaux[0])
        bm.faces.new(anneaux[-1])
    return _finir(bm, os_, materiau, lisse, PIECES)


def gauche_et_droite(fabriquer):
    """Appelle `fabriquer` deux fois : côté gauche (+1) puis côté droit (-1)."""
    fabriquer(1.0, ".L")
    fabriquer(-1.0, ".R")


# --- Le corps : le mannequin en tenue --------------------------------------

def habiller_le_corps(corps):
    """Pose les couleurs sur le mannequin : c'est ce qu'on voit sous l'armure."""
    corps.name = "Corps"
    maillage = corps.data
    maillage.materials.clear()
    ordre = ["Maille", "Gambison", "Gants"]
    for nom in ordre:
        maillage.materials.append(MATERIAUX[nom])
    noms_des_groupes = {groupe.index: groupe.name for groupe in corps.vertex_groups}

    def os_principal(sommet):
        if not sommet.groups:
            return ""
        plus_fort = max(sommet.groups, key=lambda g: g.weight)
        return noms_des_groupes[plus_fort.group]

    os_des_sommets = [os_principal(s) for s in maillage.vertices]
    for face in maillage.polygons:
        etait_une_articulation = face.material_index == 1
        noms = [os_des_sommets[i] for i in face.vertices]
        nom = max(set(noms), key=noms.count)
        if "hand" in nom or "f_" in nom or "thumb" in nom or "palm" in nom:
            face.material_index = ordre.index("Gants")
        elif etait_une_articulation:
            face.material_index = ordre.index("Gambison")
        else:
            face.material_index = ordre.index("Maille")


# --- L'armure --------------------------------------------------------------

def faire_le_heaume():
    tete = "DEF-head"
    # La cloche du heaume, du bas (protège-nuque) jusqu'au sommet.
    profil(tete, [
        ((0, 0.012, 1.555), 0.112, 0.132),
        ((0, 0.010, 1.620), 0.116, 0.138),
        ((0, 0.008, 1.700), 0.120, 0.144),
        ((0, 0.008, 1.770), 0.116, 0.138),
        ((0, 0.008, 1.830), 0.094, 0.112),
        ((0, 0.008, 1.868), 0.050, 0.062),
        ((0, 0.008, 1.880), 0.012, 0.016),
    ], "Acier", cotes=20)
    # La visière : une plaque en pointe vers l'avant, avec sa fente pour voir.
    boite(tete, (0, -0.128, 1.650), (0.176, 0.060, 0.150), "AcierSombre",
          biseau=0.022, effile=(0.86, 0.8))
    boite(tete, (0, -0.150, 1.640), (0.030, 0.050, 0.150), "AcierSombre", biseau=0.012)
    boite(tete, (-0.046, -0.1585, 1.690), (0.060, 0.006, 0.013), "Noir", biseau=0.0)
    boite(tete, (0.046, -0.1585, 1.690), (0.060, 0.006, 0.013), "Noir", biseau=0.0)
    for x in (-0.050, -0.030, 0.030, 0.050):
        boite(tete, (x, -0.157, 1.615), (0.007, 0.006, 0.040), "Noir", biseau=0.0)
    # Le cimier : une crête de crin rouge sombre, du sommet vers la nuque.
    boite(tete, (0, 0.000, 1.905), (0.022, 0.110, 0.070), "Tissu", biseau=0.010,
          tourne=(-8, 0, 0), effile=(1.0, 0.7))
    boite(tete, (0, 0.085, 1.885), (0.022, 0.100, 0.085), "Tissu", biseau=0.010,
          tourne=(-28, 0, 0), effile=(1.0, 0.7))
    boite(tete, (0, 0.150, 1.825), (0.020, 0.075, 0.110), "TissuSombre", biseau=0.010,
          tourne=(-50, 0, 0), effile=(1.0, 0.6))
    # L'arête sur le dessus, et un bandeau de laiton autour du front.
    boite(tete, (0, 0.005, 1.850), (0.018, 0.250, 0.060), "AcierSombre", biseau=0.008)
    profil(tete, [((0, 0.008, 1.742), 0.1215, 0.1455), ((0, 0.008, 1.760), 0.1195, 0.1425)],
           "Laiton", cotes=20)

    def cote(c, suffixe):
        # Le rivet qui tient la visière.
        tube(tete, (c * 0.112, -0.030, 1.690), (c * 0.130, -0.030, 1.690), 0.020, 0.016,
             "Laiton", cotes=10)
    gauche_et_droite(cote)

    # Le gorgerin (protège-cou) et un col de tissu.
    profil("DEF-neck", [((0, 0.020, 1.470), 0.135, 0.130), ((0, 0.018, 1.530), 0.112, 0.118),
                        ((0, 0.014, 1.565), 0.104, 0.118)], "AcierSombre", cotes=16)
    profil("DEF-spine.003", [((0, 0.020, 1.455), 0.175, 0.150), ((0, 0.020, 1.492), 0.130, 0.128)],
           "Tissu", cotes=16)


def faire_le_plastron():
    haut = "DEF-spine.003"
    milieu = "DEF-spine.002"
    bas = "DEF-spine.001"
    # Le plastron : large aux épaules, serré à la taille.
    profil(haut, [
        ((0, 0.005, 1.215), 0.150, 0.132),
        ((0, 0.000, 1.290), 0.180, 0.158),
        ((0, 0.005, 1.390), 0.200, 0.168),
        ((0, 0.012, 1.465), 0.185, 0.150),
        ((0, 0.018, 1.500), 0.140, 0.120),
    ], "Acier", cotes=20)
    # L'arête au milieu du plastron et un liseré de laiton en bas.
    boite(haut, (0, -0.158, 1.350), (0.022, 0.030, 0.250), "Acier", biseau=0.010,
          effile=(1.0, 0.4))
    profil(haut, [((0, 0.005, 1.205), 0.153, 0.135), ((0, 0.005, 1.228), 0.156, 0.138)],
           "Laiton", cotes=20)
    # Les lames de taille : deux anneaux d'acier qui se chevauchent.
    profil(milieu, [((0, 0.000, 1.130), 0.158, 0.136), ((0, 0.003, 1.215), 0.146, 0.128)],
           "AcierSombre", cotes=20)
    profil(bas, [((0, 0.000, 1.060), 0.170, 0.146), ((0, 0.000, 1.140), 0.154, 0.132)],
           "AcierSombre", cotes=20)
    # Le bouclier porté dans le dos, la pointe vers le bas.
    boite(haut, (0, 0.205, 1.300), (0.400, 0.030, 0.520), "AcierSombre",
          biseau=0.014, effile=(0.42, 1.0), tourne=(0, 180, 0))
    boite(haut, (0, 0.222, 1.300), (0.340, 0.012, 0.450), "Tissu",
          biseau=0.006, effile=(0.36, 1.0), tourne=(0, 180, 0))
    # Le blason : une bande de laiton et un losange d'acier au centre.
    boite(haut, (0, 0.230, 1.300), (0.036, 0.010, 0.400), "Laiton", biseau=0.004)
    boite(haut, (0, 0.236, 1.370), (0.085, 0.010, 0.085), "Acier", biseau=0.004,
          tourne=(0, 45, 0))
    boite(haut, (0, 0.175, 1.380), (0.050, 0.040, 0.300), "CuirSombre", biseau=0.006)


def faire_la_ceinture():
    bassin = "DEF-hips"
    # Une courte jupe de mailles sous la ceinture, et une écharpe de tissu.
    profil(bassin, [((0, 0.008, 0.905), 0.196, 0.168), ((0, 0.006, 1.040), 0.172, 0.148)],
           "Maille", cotes=20)
    profil(bassin, [((0, 0.006, 1.052), 0.180, 0.156), ((0, 0.006, 1.092), 0.170, 0.146)],
           "Tissu", cotes=20)
    boite(bassin, (-0.060, -0.150, 0.985), (0.060, 0.016, 0.150), "Tissu", biseau=0.006,
          tourne=(0, -6, 0))
    boite(bassin, (-0.105, -0.146, 1.000), (0.050, 0.014, 0.120), "TissuSombre", biseau=0.006,
          tourne=(0, -14, 0))
    # La ceinture de cuir et sa boucle.
    profil(bassin, [((0, 0.006, 1.008), 0.182, 0.156), ((0, 0.006, 1.058), 0.176, 0.152)],
           "Cuir", cotes=20)
    boite(bassin, (0, -0.152, 1.033), (0.062, 0.018, 0.060), "Laiton", biseau=0.008)
    boite(bassin, (-0.120, -0.118, 1.000), (0.070, 0.045, 0.085), "Cuir", biseau=0.010)
    # Le fourreau de l'épée, sur la hanche gauche, pointé vers l'arrière.
    haut_fourreau = Vector((0.215, -0.070, 1.010))
    bas_fourreau = Vector((0.250, 0.520, 0.520))
    milieu = (haut_fourreau + bas_fourreau) / 2
    axe = (bas_fourreau - haut_fourreau)
    repere = Matrix.Translation(milieu) @ axe.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    boite(bassin, (0, 0, 0), (0.064, 0.026, axe.length), "CuirSombre", biseau=0.008, repere=repere)
    boite(bassin, (0, 0, -axe.length / 2 + 0.035), (0.070, 0.032, 0.07), "Laiton",
          biseau=0.006, repere=repere)
    boite(bassin, (0, 0, axe.length / 2 - 0.040), (0.070, 0.032, 0.08), "Laiton",
          biseau=0.006, repere=repere)
    boite(bassin, (0.195, -0.020, 1.010), (0.030, 0.070, 0.090), "Cuir", biseau=0.006)


def faire_les_bras():
    def cote(c, suffixe):
        bras = "DEF-upper_arm" + suffixe
        avant_bras = "DEF-forearm" + suffixe
        main = "DEF-hand" + suffixe
        y, z = 0.070, 1.440
        # L'épaulière : une grande coque et une lame en dessous, bord en laiton.
        coque(bras, (c * 0.225, y, 1.452), (0.128, 0.118, 0.105), "Acier", coupe_sous=-0.012)
        coque(bras, (c * 0.290, y, 1.440), (0.105, 0.100, 0.088), "AcierSombre", coupe_sous=-0.020)
        boite(bras, (c * 0.225, y, 1.556), (0.050, 0.170, 0.016), "Laiton", biseau=0.006)
        # Le brassard, la cubitière (coude) et le canon d'avant-bras.
        profil(bras, [((c * 0.300, y, z), 0.074, 0.074), ((c * 0.445, y, z), 0.066, 0.066)],
               "AcierSombre", axe='X', cotes=14)
        coque(avant_bras, (c * 0.470, y + 0.012, z - 0.004), (0.066, 0.080, 0.074), "Acier")
        boite(avant_bras, (c * 0.470, y + 0.085, z - 0.004), (0.050, 0.040, 0.085), "Acier",
              biseau=0.014, effile=(0.5, 1.0))
        profil(avant_bras, [((c * 0.505, y, z - 0.003), 0.068, 0.066),
                            ((c * 0.600, y, z - 0.003), 0.062, 0.058),
                            ((c * 0.690, y, z - 0.004), 0.052, 0.046)],
               "Acier", axe='X', cotes=14)
        boite(avant_bras, (c * 0.600, y, z + 0.056), (0.170, 0.018, 0.012), "Laiton", biseau=0.004)
        # Le gantelet : une manchette évasée et des plaques sur la main.
        profil(avant_bras, [((c * 0.665, y, z - 0.004), 0.070, 0.064),
                            ((c * 0.735, y, z - 0.004), 0.058, 0.046)],
               "AcierSombre", axe='X', cotes=14)
        boite(main, (c * 0.790, y, z + 0.026), (0.090, 0.094, 0.018), "Acier", biseau=0.006)
    gauche_et_droite(cote)


def faire_les_jambes():
    def cote(c, suffixe):
        cuisse = "DEF-thigh" + suffixe
        tibia = "DEF-shin" + suffixe
        pied = "DEF-foot" + suffixe
        orteils = "DEF-toe" + suffixe
        x = c * 0.090
        # Les tassettes : deux plaques qui pendent sur le haut de la cuisse.
        boite(cuisse, (c * 0.098, -0.092, 0.885), (0.150, 0.030, 0.200), "Acier",
              biseau=0.012, effile=(0.9, 1.0), tourne=(6, 0, 0))
        boite(cuisse, (c * 0.098, -0.104, 0.795), (0.152, 0.012, 0.022), "Laiton", biseau=0.004)
        boite(cuisse, (c * 0.186, 0.005, 0.885), (0.030, 0.160, 0.200), "AcierSombre",
              biseau=0.012, effile=(1.0, 0.9))
        # Le cuissot (devant et côtés de la cuisse).
        profil(cuisse, [((x, 0.000, 0.585), 0.080, 0.088), ((x, 0.000, 0.700), 0.090, 0.098),
                        ((x, 0.002, 0.830), 0.096, 0.104)], "AcierSombre", cotes=14)
        boite(cuisse, (x, -0.094, 0.720), (0.020, 0.022, 0.240), "Acier", biseau=0.008)
        # La genouillère : une coque et son aileron sur le côté.
        coque(tibia, (x, -0.022, 0.530), (0.078, 0.092, 0.084), "Acier")
        boite(tibia, (c * 0.172, 0.000, 0.530), (0.030, 0.090, 0.095), "Acier",
              biseau=0.014, effile=(1.0, 0.5))
        boite(tibia, (x, -0.112, 0.530), (0.036, 0.016, 0.060), "Laiton", biseau=0.006)
        # La grève (protège-tibia), qui s'évase sur la cheville.
        profil(tibia, [((x, 0.040, 0.105), 0.062, 0.070), ((x, 0.036, 0.170), 0.056, 0.064),
                       ((x, 0.022, 0.330), 0.070, 0.080), ((x, 0.008, 0.460), 0.068, 0.074)],
               "Acier", cotes=14)
        boite(tibia, (x, -0.052, 0.310), (0.018, 0.024, 0.270), "AcierSombre", biseau=0.008)
        # Le soleret (chaussure d'armure) : talon, dessus du pied, pointe.
        boite(pied, (c * 0.098, 0.010, 0.020), (0.116, 0.210, 0.040), "CuirSombre", biseau=0.010)
        boite(pied, (c * 0.098, -0.022, 0.078), (0.116, 0.170, 0.072), "AcierSombre",
              biseau=0.022, tourne=(-20, 0, 0))
        boite(pied, (c * 0.098, 0.070, 0.070), (0.110, 0.070, 0.100), "AcierSombre", biseau=0.020)
        boite(orteils, (c * 0.098, -0.160, 0.020), (0.116, 0.110, 0.040), "CuirSombre", biseau=0.010)
        boite(orteils, (c * 0.098, -0.158, 0.054), (0.112, 0.110, 0.050), "Acier",
              biseau=0.020, tourne=(0, 0, 0))
        boite(orteils, (c * 0.098, -0.218, 0.040), (0.070, 0.050, 0.044), "Acier", biseau=0.016)
    gauche_et_droite(cote)


# --- L'épée ----------------------------------------------------------------

def faire_l_epee(liste, os_="Epee", repere=None):
    """Une épée droite de chevalier. La lame monte le long de Z, la main est en Z = 0."""
    options = {"repere": repere, "liste": liste}
    # Pommeau et poignée.
    boite(os_, (0, 0, -0.150), (0.040, 0.048, 0.044), "Laiton", biseau=0.010, **options)
    tube(os_, (0, 0, -0.130), (0, 0, 0.075), 0.017, 0.019, "Cuir", cotes=8, **options)
    for z in (-0.095, -0.050, -0.005, 0.040):
        tube(os_, (0, 0, z), (0, 0, z + 0.012), 0.021, 0.021, "CuirSombre", cotes=8, **options)
    # La garde.
    boite(os_, (0, 0, 0.088), (0.030, 0.210, 0.024), "Laiton", biseau=0.008, **options)
    boite(os_, (0, 0, 0.108), (0.024, 0.066, 0.022), "AcierSombre", biseau=0.006, **options)
    # La lame : un long plat, une gouttière au milieu, une pointe.
    boite(os_, (0, 0, 0.480), (0.010, 0.056, 0.730), "AcierLame", biseau=0.004, **options)
    boite(os_, (0, 0, 0.440), (0.013, 0.014, 0.520), "Acier", biseau=0.003, **options)
    bm = bmesh.new()
    sommets = [bm.verts.new(p) for p in (
        (-0.005, -0.028, 0.845), (0.005, -0.028, 0.845),
        (0.005, 0.028, 0.845), (-0.005, 0.028, 0.845), (0, 0, 0.950))]
    bm.faces.new(sommets[0:4])
    for i in range(4):
        bm.faces.new((sommets[i], sommets[(i + 1) % 4], sommets[4]))
    if repere is not None:
        bm.transform(repere)
    _finir(bm, os_, "AcierLame", False, liste)


# --- Réunir, exporter, photographier ---------------------------------------

def reunir(pieces, nom):
    """Fait un seul objet avec toutes les pièces."""
    with bpy.context.temp_override(active_object=pieces[0], selected_editable_objects=pieces,
                                   selected_objects=pieces):
        bpy.ops.object.join()
    pieces[0].name = nom
    pieces[0].data.name = nom
    return pieces[0]


def exporter(objets, chemin):
    bpy.ops.object.select_all(action='DESELECT')
    for objet in objets:
        objet.select_set(True)
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True,
                              export_animations=False, export_yup=True)


def photographier(squelette, dossier):
    """Des aperçus du chevalier, au repos et en mouvement, sous plusieurs angles."""
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE_NEXT'
    scene.render.resolution_x = 800
    scene.render.resolution_y = 1000
    scene.view_settings.view_transform = 'Standard'
    monde = bpy.data.worlds.new("Monde")
    monde.use_nodes = True
    monde.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.45, 0.50, 1)
    monde.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    scene.world = monde
    soleil = bpy.data.objects.new("Soleil", bpy.data.lights.new("Soleil", 'SUN'))
    soleil.data.energy = 3.5
    soleil.rotation_euler = Euler((math.radians(55), 0, math.radians(-35)))
    scene.collection.objects.link(soleil)
    bpy.ops.mesh.primitive_plane_add(size=30)
    sol = bpy.context.active_object
    materiau_sol = bpy.data.materials.new("Sol")
    materiau_sol.use_nodes = True
    materiau_sol.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.20, 0.20, 0.21, 1)
    sol.data.materials.append(materiau_sol)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.data.lens = 60
    scene.collection.objects.link(camera)
    scene.camera = camera

    def viser(angle, distance=5.2, hauteur=1.15, cible=(0, 0, 0.95)):
        a = math.radians(angle)
        camera.location = Vector((math.sin(a) * distance, -math.cos(a) * distance, hauteur))
        direction = Vector(cible) - camera.location
        camera.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()

    def poser(nom_du_geste, image):
        if nom_du_geste is None:
            squelette.animation_data_clear()
            for os_pose in squelette.pose.bones:
                os_pose.matrix_basis = Matrix.Identity(4)
            return
        geste = bpy.data.actions[nom_du_geste]
        if squelette.animation_data is None:
            squelette.animation_data_create()
        squelette.animation_data.action = geste
        if hasattr(squelette.animation_data, "action_slot") and geste.slots:
            squelette.animation_data.action_slot = geste.slots[0]
        scene.frame_set(image)

    vues = [
        ("01_pose_face", None, 0, 0), ("02_pose_trois_quarts", None, 0, 35),
        ("03_pose_dos", None, 0, 180), ("04_pose_cote", None, 0, 90),
        ("05_garde_face", "Sword_Idle", 30, 0), ("06_garde_dos", "Sword_Idle", 30, 150),
        ("07_garde_epee", "Sword_Idle", 10, -30), ("08_garde_epee_cote", "Sword_Idle", 10, 60),
        ("09_course_cote", "Jog_Fwd_Loop", 6, 90), ("10_course_trois_quarts", "Jog_Fwd_Loop", 14, 35),
        ("11_course_dos", "Jog_Fwd_Loop", 6, 160), ("12_coup_epee", "Sword_Attack", 14, -35),
        ("13_roulade", "Roll", 16, 60), ("14_marche", "Walk_Loop", 10, 40),
    ]
    for nom, geste, image, angle in vues:
        poser(geste, image)
        viser(angle)
        scene.render.filepath = os.path.join(dossier, nom + ".png")
        bpy.ops.render.render(write_still=True)
    # Un gros plan sur le buste.
    poser("Idle_Loop", 10)
    viser(-25, distance=2.4, hauteur=1.55, cible=(0, 0, 1.45))
    scene.render.filepath = os.path.join(dossier, "15_gros_plan.png")
    bpy.ops.render.render(write_still=True)
    poser(None, 0)


def principal():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=PACK)
    creer_materiaux()
    squelette = bpy.data.objects["Rig"]
    corps = bpy.data.objects["Mannequin"]
    for objet in list(bpy.data.objects):
        if objet not in (squelette, corps):
            bpy.data.objects.remove(objet)
    habiller_le_corps(corps)

    faire_le_heaume()
    faire_le_plastron()
    faire_la_ceinture()
    faire_les_bras()
    faire_les_jambes()
    equipement = reunir(PIECES, "Equipement")
    equipement.parent = squelette
    equipement.modifiers.new("Squelette", 'ARMATURE').object = squelette

    # L'épée du jeu : un objet à part, sans squelette.
    pieces_epee = []
    faire_l_epee(pieces_epee)
    epee = reunir(pieces_epee, "Epee")
    epee.vertex_groups.clear()

    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    exporter([squelette, corps, equipement], os.path.join(DOSSIER_SORTIE, "chevalier.glb"))
    exporter([epee], os.path.join(DOSSIER_SORTIE, "epee.glb"))

    if DOSSIER_APERCUS:
        # Pour les photos seulement : une épée dans la main droite.
        epee.hide_render = True
        pieces = []
        main = Matrix.Translation((-0.800, 0.070, 1.405)) @ Euler((math.radians(90), 0, 0)).to_matrix().to_4x4()
        faire_l_epee(pieces, os_="DEF-hand.R", repere=main)
        epee_en_main = reunir(pieces, "EpeeEnMain")
        epee_en_main.parent = squelette
        epee_en_main.modifiers.new("Squelette", 'ARMATURE').object = squelette
        os.makedirs(DOSSIER_APERCUS, exist_ok=True)
        photographier(squelette, DOSSIER_APERCUS)
        bpy.data.objects.remove(epee_en_main)
        epee.hide_render = False

    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(
        os.path.join(DOSSIER_SORTIE, "..", "sources_blender", "chevalier.blend")))


principal()
