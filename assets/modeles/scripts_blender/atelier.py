# atelier.py : les outils communs pour fabriquer un personnage dans Blender.
#
# Ce fichier ne fabrique rien tout seul. Les scripts `chevalier.py` et
# `creatures.py` s'en servent : ils y trouvent les couleurs du jeu, les
# formes de base (boîte, tube, coque, profil) et le studio photo.
#
# La méthode est la même pour tous les personnages :
#   1. On ouvre le pack d'animations Quaternius. Il contient un squelette
#      humain et un corps de mannequin aux bonnes proportions.
#   2. On colorie ce corps (peau, mailles, tissu...).
#   3. On construit l'équipement pièce par pièce avec des formes simples.
#      Chaque pièce est accrochée à UN os : elle le suit sans se déformer.
#
# Repères dans Blender : Z = le haut, -Y = devant le personnage,
# +X = SA gauche. Les mesures sont en mètres. Le mannequin fait 1,83 m.

import math
import os

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

# --- Les couleurs de la direction artistique -------------------------------
# Une palette sourde : acier sombre, mailles, cuir, tissu rouge foncé, un peu
# de laiton pour le héros ; chair cendrée, os et haillons pour les créatures.
# Pas de bleu : il est réservé aux portails et aux pouvoirs.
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
    # Les créatures du néant.
    "Chair":      ((0.060, 0.058, 0.070), 0.78, 0.0),
    "ChairSombre": ((0.026, 0.024, 0.032), 0.85, 0.0),
    "Os":         ((0.560, 0.500, 0.390), 0.70, 0.0),
    "OsSombre":   ((0.250, 0.210, 0.150), 0.80, 0.0),
    "Haillons":   ((0.050, 0.038, 0.034), 0.98, 0.0),
    "HaillonsClairs": ((0.130, 0.105, 0.080), 0.98, 0.0),
    "Corde":      ((0.210, 0.160, 0.095), 0.95, 0.0),
    "Rouille":    ((0.130, 0.070, 0.040), 0.75, 0.6),
    "Cristal":    ((0.110, 0.030, 0.210), 0.25, 0.0),
    "Ombre":      ((0.016, 0.015, 0.024), 0.70, 0.0),
    "OmbreClaire": ((0.050, 0.046, 0.070), 0.80, 0.0),
    "Voile":      ((0.075, 0.032, 0.095), 0.95, 0.0),
    "Robe":       ((0.045, 0.020, 0.070), 0.95, 0.0),
    "RobeClaire": ((0.120, 0.060, 0.170), 0.95, 0.0),
    "Bois":       ((0.070, 0.045, 0.030), 0.85, 0.0),
    "AcierNeant": ((0.030, 0.028, 0.045), 0.38, 1.0),
    "OrTerni":    ((0.300, 0.210, 0.080), 0.45, 1.0),
    # Le décor : la cour en ruine.
    "Pierre":     ((0.150, 0.146, 0.142), 0.93, 0.0),
    "PierreClaire": ((0.205, 0.196, 0.185), 0.93, 0.0),
    "PierreSombre": ((0.095, 0.093, 0.100), 0.95, 0.0),
    "Terre":      ((0.060, 0.046, 0.032), 1.00, 0.0),
    "Mousse":     ((0.085, 0.140, 0.060), 1.00, 0.0),
    "Paille":     ((0.520, 0.400, 0.180), 0.95, 0.0),
    "Toile":      ((0.300, 0.250, 0.170), 0.98, 0.0),
    "ToileCiree": ((0.150, 0.128, 0.090), 0.62, 0.0),
    # Les fruits de pouvoir : la peau de chacun.
    "PeauSeuil":  ((0.060, 0.110, 0.260), 0.45, 0.0),
    "PeauEcho":   ((0.330, 0.300, 0.400), 0.35, 0.0),
    "PeauRonce":  ((0.200, 0.035, 0.060), 0.50, 0.0),
    "Feuille":    ((0.070, 0.160, 0.060), 0.80, 0.0),
}
# Les couleurs qui brillent toutes seules : (rouge, vert, bleu), force.
LUEURS = {
    "Braise":     ((0.75, 0.25, 1.00), 6.0),
    "CristalVif": ((0.38, 0.08, 0.95), 1.5),
    "Feu":        ((1.00, 0.42, 0.08), 5.0),
    "SeveSeuil":  ((0.25, 0.60, 1.00), 3.0),
    "SeveEcho":   ((0.85, 0.75, 1.00), 2.5),
    "SeveRonce":  ((0.55, 1.00, 0.25), 2.5),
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
    for nom, (couleur, force) in LUEURS.items():
        materiau = bpy.data.materials.new(nom)
        materiau.use_nodes = True
        shader = materiau.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*couleur, 1.0)
        shader.inputs["Emission Color"].default_value = (*couleur, 1.0)
        shader.inputs["Emission Strength"].default_value = force
        MATERIAUX[nom] = materiau


def ouvrir_le_pack(chemin):
    """Ouvre le pack d'animations et ne garde que le squelette et le mannequin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Blender en français traduirait le nom des nœuds (« BSDF guidée ») :
    # on les veut en anglais.
    bpy.context.preferences.view.use_translate_new_dataname = False
    bpy.ops.import_scene.gltf(filepath=chemin)
    creer_materiaux()
    squelette = bpy.data.objects["Rig"]
    corps = bpy.data.objects["Mannequin"]
    for objet in list(bpy.data.objects):
        if objet not in (squelette, corps):
            bpy.data.objects.remove(objet)
    corps.name = "Corps"
    return squelette, corps


def colorier_le_corps(corps, couleurs, choisir):
    """Pose des couleurs sur le mannequin.

    couleurs : la liste des couleurs utilisées.
    choisir(nom_de_l_os, est_une_articulation) : rend la couleur d'une face.
    """
    maillage = corps.data
    maillage.materials.clear()
    for nom in couleurs:
        maillage.materials.append(MATERIAUX[nom])
    noms_des_groupes = {groupe.index: groupe.name for groupe in corps.vertex_groups}

    def os_principal(sommet):
        if not sommet.groups:
            return ""
        plus_fort = max(sommet.groups, key=lambda g: g.weight)
        return noms_des_groupes[plus_fort.group]

    os_des_sommets = [os_principal(s) for s in maillage.vertices]
    for face in maillage.polygons:
        est_une_articulation = face.material_index == 1
        noms = [os_des_sommets[i] for i in face.vertices]
        nom = max(set(noms), key=noms.count)
        face.material_index = couleurs.index(choisir(nom, est_une_articulation))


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


def cape(squelette, os_parent, haut, bas, materiau, chaines=3, segments=5, nom="Cape",
         liste=None):
    """Une cape en tissu souple, avec ses propres os pour pouvoir bouger.

    haut, bas : (demi-largeur, y, z) du bord du haut et du bord du bas.
    chaines : combien de rangées d'os côte à côte ; segments : os par rangée.
    Les os s'appellent « Cape.1.1 » (rangée 1, os 1), « Cape.1.2 »...
    Dans le jeu, c'est `scenes/ennemis/cape.gd` qui fait bouger ces os.
    """
    def point(u, v):
        # u : de -1 (bord droit) à 1 (bord gauche) ; v : de 0 (haut) à 1 (bas).
        largeur = haut[0] + (bas[0] - haut[0]) * v
        return Vector((u * largeur, haut[1] + (bas[1] - haut[1]) * v - 0.05 * (1 - u * u) * v * 0,
                       haut[2] + (bas[2] - haut[2]) * v))

    # 1. Les os : dans Blender, on ne peut en ajouter qu'en « mode édition ».
    bpy.context.view_layer.objects.active = squelette
    bpy.ops.object.mode_set(mode='EDIT')
    os_edition = squelette.data.edit_bones
    for c in range(chaines):
        u = -1 + 2 * (c + 0.5) / chaines
        parent = os_edition[os_parent]
        for i in range(segments):
            os_ = os_edition.new("%s.%d.%d" % (nom, c + 1, i + 1))
            os_.head = point(u, i / segments)
            os_.tail = point(u, (i + 1) / segments)
            os_.parent = parent
            os_.use_connect = i > 0
            parent = os_
    bpy.ops.object.mode_set(mode='OBJECT')

    # 2. Le tissu : une grille de points, avec un bord du bas déchiré.
    colonnes, lignes = chaines * 4, segments * 3
    bm = bmesh.new()
    grille = []
    for j in range(lignes + 1):
        rangee = []
        for i in range(colonnes + 1):
            u, v = -1 + 2 * i / colonnes, j / lignes
            p = point(u, v)
            if j == lignes:
                p.z += (0.0, 0.07, 0.02, 0.11, 0.04)[i % 5]   # Le bas est déchiré.
            p.y += 0.035 * math.cos(u * 9.0) * v            # De grands plis.
            rangee.append(bm.verts.new(p))
        grille.append(rangee)
    for j in range(lignes):
        for i in range(colonnes):
            bm.faces.new((grille[j][i], grille[j][i + 1], grille[j + 1][i + 1], grille[j + 1][i]))
    maillage = bpy.data.meshes.new(nom)
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(MATERIAUX[materiau])
    MATERIAUX[materiau].use_backface_culling = False   # Visible des deux côtés.
    for face in maillage.polygons:
        face.use_smooth = True

    # 3. Chaque point suit les os les plus proches (un mélange, pour rester souple).
    groupes = {}
    def groupe(nom_de_l_os):
        if nom_de_l_os not in groupes:
            groupes[nom_de_l_os] = objet.vertex_groups.new(name=nom_de_l_os)
        return groupes[nom_de_l_os]
    numero = 0
    for j in range(lignes + 1):
        for i in range(colonnes + 1):
            u, v = -1 + 2 * i / colonnes, j / lignes
            # Entre quelles rangées d'os, et entre quels os de la rangée ?
            c = min(max((u + 1) / 2 * chaines - 0.5, 0.0), chaines - 1.0)
            s = min(max(v * segments - 0.5, 0.0), segments - 1.0)
            for cc, poids_c in ((int(c), 1 - (c - int(c))), (min(int(c) + 1, chaines - 1), c - int(c))):
                for ss, poids_s in ((int(s), 1 - (s - int(s))), (min(int(s) + 1, segments - 1), s - int(s))):
                    if poids_c * poids_s > 0.001:
                        groupe("%s.%d.%d" % (nom, cc + 1, ss + 1)).add([numero], poids_c * poids_s, 'ADD')
            numero += 1
    (PIECES if liste is None else liste).append(objet)
    return objet


def gauche_et_droite(fabriquer):
    """Appelle `fabriquer` deux fois : côté gauche (+1) puis côté droit (-1)."""
    fabriquer(1.0, ".L")
    fabriquer(-1.0, ".R")


# --- Réunir, exporter, photographier ---------------------------------------

def reunir(pieces, nom):
    """Fait un seul objet avec toutes les pièces."""
    with bpy.context.temp_override(active_object=pieces[0], selected_editable_objects=pieces,
                                   selected_objects=pieces):
        bpy.ops.object.join()
    pieces[0].name = nom
    pieces[0].data.name = nom
    return pieces[0]


def accrocher(objet, squelette):
    """Fait suivre le squelette à un objet (ses pièces bougent avec les os)."""
    objet.parent = squelette
    objet.modifiers.new("Squelette", 'ARMATURE').object = squelette


def exporter(objets, chemin, avec_les_gestes=False):
    bpy.ops.object.select_all(action='DESELECT')
    for objet in objets:
        objet.select_set(True)
    if avec_les_gestes:
        bpy.ops.export_scene.gltf(
            filepath=chemin, export_format='GLB', use_selection=True, export_yup=True,
            export_animations=True, export_animation_mode='ACTIONS',
            export_force_sampling=True, export_anim_single_armature=True,
            export_frame_range=False, export_optimize_animation_size=True)
    else:
        bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True,
                                  export_animations=False, export_yup=True)


def jouer_le_geste(squelette, nom_du_geste, image):
    """Met le squelette dans la pose d'un geste, à l'image demandée.
    Avec None : il revient à sa pose de départ, bras en croix."""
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
    bpy.context.scene.frame_set(image)


def installer_le_studio():
    """Prépare le décor des photos : ciel gris, soleil, sol. Rend l'appareil photo."""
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
    return camera


def photographier(squelette, dossier, vues, camera=None):
    """Prend une photo par vue.

    Une vue : (nom du fichier, geste ou None, image du geste, angle en degrés).
    On peut ajouter la distance, la hauteur de l'appareil et le point visé.
    """
    scene = bpy.context.scene
    if camera is None:
        camera = installer_le_studio()
    os.makedirs(dossier, exist_ok=True)
    for vue in vues:
        nom, geste, image, angle = vue[:4]
        distance = vue[4] if len(vue) > 4 else 5.2
        hauteur = vue[5] if len(vue) > 5 else 1.15
        cible = vue[6] if len(vue) > 6 else (0, 0, 0.95)
        jouer_le_geste(squelette, geste, image)
        a = math.radians(angle)
        camera.location = Vector((math.sin(a) * distance, -math.cos(a) * distance, hauteur))
        direction = Vector(cible) - camera.location
        camera.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = os.path.join(dossier, nom + ".png")
        bpy.ops.render.render(write_still=True)
    jouer_le_geste(squelette, None, 0)
    return camera


# --- Les gestes (animations) -----------------------------------------------
# Les créatures emportent leurs gestes dans leur fichier .glb, avec les noms
# que le jeu attend (« repos », « marche », « attaque »...). On les recopie
# depuis les packs Quaternius. Le pack 2 n'a pas les mêmes noms d'os que le
# pack 1 : la table ci-dessous dit quel os correspond à quel os.

def _os_du_pack_2():
    table = {"root": "root", "pelvis": "DEF-hips", "spine_01": "DEF-spine.001",
             "spine_02": "DEF-spine.002", "spine_03": "DEF-spine.003",
             "neck_01": "DEF-neck", "Head": "DEF-head"}
    for lettre, suffixe in (("l", ".L"), ("r", ".R")):
        table["clavicle_" + lettre] = "DEF-shoulder" + suffixe
        table["upperarm_" + lettre] = "DEF-upper_arm" + suffixe
        table["lowerarm_" + lettre] = "DEF-forearm" + suffixe
        table["hand_" + lettre] = "DEF-hand" + suffixe
        table["thigh_" + lettre] = "DEF-thigh" + suffixe
        table["calf_" + lettre] = "DEF-shin" + suffixe
        table["foot_" + lettre] = "DEF-foot" + suffixe
        table["ball_" + lettre] = "DEF-toe" + suffixe
        for doigt, nom in (("index", "f_index"), ("middle", "f_middle"), ("ring", "f_ring"),
                           ("pinky", "f_pinky"), ("thumb", "thumb")):
            for numero in ("01", "02", "03"):
                table["%s_%s_%s" % (doigt, numero, lettre)] = "DEF-%s.%s%s" % (nom, numero, suffixe)
    return table


def ouvrir_un_modele_de_gestes(chemin):
    """Ouvre un pack d'animations pour y lire des gestes.

    Rend (le squelette du pack, la table des os, les gestes du pack par nom).
    """
    avant_objets = set(bpy.data.objects)
    avant_gestes = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=chemin)
    modele = None
    for objet in set(bpy.data.objects) - avant_objets:
        if objet.type == 'ARMATURE':
            modele = objet
        else:
            bpy.data.objects.remove(objet)
    if "pelvis" in modele.data.bones:
        table = _os_du_pack_2()
    else:
        table = {os_.name: os_.name for os_ in modele.data.bones}
    # Un geste importé en double s'appelle « Nom.001 » : on retrouve le vrai nom.
    gestes = {geste.name.split(".")[0]: geste for geste in set(bpy.data.actions) - avant_gestes}
    modele.hide_render = True
    return modele, table, gestes


def copier_un_geste(squelette, source, nom, debut, fin, nouveau_nom, sur_place=False):
    """Recopie un geste d'un pack sur le squelette du personnage.

    source : ce que rend `ouvrir_un_modele_de_gestes`.
    debut, fin : les images du geste à garder (on peut n'en prendre qu'un bout).
    sur_place : le personnage ne s'éloigne pas de son point de départ.
    """
    modele, table, gestes = source
    scene = bpy.context.scene
    if modele.animation_data is None:
        modele.animation_data_create()
    geste = gestes[nom]
    modele.animation_data.action = geste
    if hasattr(modele.animation_data, "action_slot") and geste.slots:
        modele.animation_data.action_slot = geste.slots[0]

    # Les os du personnage, les parents avant les enfants, avec leur os modèle.
    paires = []
    for os_ in squelette.data.bones:
        for nom_modele, nom_cible in table.items():
            if nom_cible == os_.name and nom_modele in modele.data.bones:
                paires.append((os_, modele.data.bones[nom_modele], modele.pose.bones[nom_modele]))

    nouveau = bpy.data.actions.new(nouveau_nom)
    if squelette.animation_data is None:
        squelette.animation_data_create()
    squelette.animation_data.action = nouveau
    for os_pose in squelette.pose.bones:
        os_pose.rotation_mode = 'QUATERNION'
        os_pose.matrix_basis = Matrix.Identity(4)

    depart = None
    precedents = {}
    for image in range(debut, fin + 1):
        scene.frame_set(image)
        poses = {}   # La pose de chaque os du personnage, dans le repère du squelette.
        for os_, os_modele, pose_modele in paires:
            # Le mouvement de l'os modèle depuis son repos, appliqué au repos de notre os.
            poses[os_.name] = pose_modele.matrix @ os_modele.matrix_local.inverted() @ os_.matrix_local
        for os_, os_modele, pose_modele in paires:
            if os_.parent is not None and os_.parent.name in poses:
                repos_local = os_.parent.matrix_local.inverted() @ os_.matrix_local
                locale = repos_local.inverted() @ poses[os_.parent.name].inverted() @ poses[os_.name]
            else:
                locale = os_.matrix_local.inverted() @ poses[os_.name]
            os_pose = squelette.pose.bones[os_.name]
            rotation = locale.to_quaternion()
            if os_.name in precedents and rotation.dot(precedents[os_.name]) < 0:
                rotation.negate()   # Évite un tour complet entre deux images.
            precedents[os_.name] = rotation
            os_pose.rotation_quaternion = rotation
            os_pose.keyframe_insert("rotation_quaternion", frame=image - debut)
            # Seuls le bassin et la racine se déplacent ; les autres os tournent.
            if os_.name in ("DEF-hips", "root"):
                position = locale.to_translation()
                if os_.name == "DEF-hips" and sur_place:
                    if depart is None:
                        depart = position.copy()
                    # Dans le repère de cet os, Y est sa longueur : on ne garde que la hauteur.
                    monde = os_.matrix_local.to_3x3() @ (position - depart)
                    monde.x = 0.0
                    monde.y = 0.0
                    position = depart + os_.matrix_local.to_3x3().inverted() @ monde
                os_pose.location = position
                os_pose.keyframe_insert("location", frame=image - debut)
    nouveau.use_fake_user = True
    squelette.animation_data.action = None
    for os_pose in squelette.pose.bones:
        os_pose.matrix_basis = Matrix.Identity(4)
    return nouveau
