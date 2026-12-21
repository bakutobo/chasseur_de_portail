# arc_photos.py : les photos d'aperçu de l'arc (appelé par `arc.py`).

import math
import os

import bpy
from mathutils import Euler, Matrix, Vector

import arc_pose


def _lampe(nom, position, cible, taille, force, couleur):
    lampe = bpy.data.objects.new(nom, bpy.data.lights.new(nom, 'AREA'))
    lampe.data.size = taille
    lampe.data.energy = force
    lampe.data.color = couleur
    lampe.location = position
    lampe.visible_camera = False
    lampe.rotation_euler = (Vector(cible) - Vector(position)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(lampe)


def _studio(cote=1, bas=0.0):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = 'AgX'
    monde = bpy.data.worlds.new("Monde")
    monde.use_nodes = True
    fond = monde.node_tree.nodes["Background"]
    fond.inputs[0].default_value = (0.10, 0.11, 0.13, 1)
    fond.inputs[1].default_value = 1.0
    scene.world = monde
    pierre = bpy.data.materials.new("FondPhoto")
    pierre.use_nodes = True
    shader = pierre.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0.085, 0.082, 0.078, 1)
    shader.inputs["Roughness"].default_value = 0.95
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -0.95))
    bpy.context.active_object.data.materials.append(pierre)
    # Un mur derrière, assez loin pour rester flou et sombre.
    bpy.ops.mesh.primitive_plane_add(size=60, location=(-9 * cote, 0, 0), rotation=(0, math.radians(90), 0))
    bpy.context.active_object.data.materials.append(pierre)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    _lampe("Principale", (cote * 2.5, -1.8, 2.6 + bas), (0, 0, bas), 1.2, 170, (1.0, 0.86, 0.70))
    _lampe("Contre", (cote * -2.6, 1.8, 1.6 + bas), (0, 0, bas), 1.0, 130, (0.70, 0.80, 1.0))
    _lampe("Douce", (cote * 3.0, 2.5, 0.8 + bas), (0, 0, bas), 2.5, 60, (1.0, 0.95, 0.9))
    return camera


def _photo(camera, dossier, nom, position, cible, objectif, taille):
    scene = bpy.context.scene
    camera.location = position
    camera.rotation_euler = (Vector(cible) - Vector(position)).to_track_quat('-Z', 'Y').to_euler()
    camera.data.lens = objectif
    scene.render.resolution_x, scene.render.resolution_y = taille
    scene.render.filepath = os.path.join(dossier, nom + ".png")
    bpy.ops.render.render(write_still=True)


def photographier(dossier, arc, fleche, carquois, fleches, allonge):
    os.makedirs(dossier, exist_ok=True)
    camera = _studio()

    def copie(objet, matrice):
        double = objet.copy()
        bpy.context.scene.collection.objects.link(double)
        double.matrix_world = matrice
        return double

    # L'arc au repos, l'arc bandé avec sa flèche, une flèche et le carquois.
    bande = copie(arc, Matrix.Translation((0, 0.70, 0)))
    bande.data = arc.data.copy()
    bande.data.shape_keys.key_blocks["Bande"].value = 1.0
    copie(fleche, Matrix.Translation((0.014, 0.70 - allonge, 0)))
    arc.location = (0, -0.62, 0)
    fleche.matrix_world = Matrix.Translation((0, -1.02, -0.42)) @ Euler((math.radians(90), 0, 0)).to_matrix().to_4x4()
    for objet in (carquois, fleches):
        objet.matrix_world = Matrix.Translation((0, -1.32, 0.10)) @ Euler((0, 0, math.radians(-90))).to_matrix().to_4x4()
    _photo(camera, dossier, "arc_01_ensemble", (5.2, -0.25, 0.25), (0, -0.25, 0), 62, (1500, 1050))
    _photo(camera, dossier, "arc_02_poignee", (0.75, -0.95, 0.22), (0, -0.62, 0.04), 60, (1100, 1100))
    _photo(camera, dossier, "arc_03_carquois", (0.95, -1.75, 0.62), (0, -1.32, 0.02), 50, (1000, 1200))
    _photo(camera, dossier, "arc_04_pointe", (0.42, -1.0, 0.62), (0, -1.02, 0.36), 60, (1000, 800))


# --- Le chevalier qui tire -------------------------------------------------

def photographier_le_chevalier(dossier, chevalier, arc, fleche, carquois, fleches, allonge, vues):
    """Pose le chevalier, arc bandé, et prend une photo par vue."""
    os.makedirs(dossier, exist_ok=True)
    camera = _studio(cote=-1, bas=1.0)
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=chevalier)
    nouveaux = set(bpy.data.objects) - avant
    squelette = next(o for o in nouveaux if o.type == 'ARMATURE')
    for objet in nouveaux:
        if objet.name.startswith("Icosphere"):
            objet.hide_render = True
    bpy.data.objects["Plane"].location.z = 0.0
    bpy.context.view_layer.update()

    def tourne(nom, degres, axe='Z'):
        arc_pose.tourner_os(squelette, nom, Matrix.Rotation(math.radians(degres), 3, axe))

    # Les pieds écartés, le buste de profil, la tête vers la cible.
    tourne("DEF-hips", -40)
    tourne("DEF-thigh.L", -14, 'X')
    tourne("DEF-thigh.R", 14, 'X')
    tourne("DEF-foot.L", 14, 'X')
    tourne("DEF-foot.R", -14, 'X')
    tourne("DEF-spine.001", -10)
    tourne("DEF-spine.002", -12)
    tourne("DEF-spine.003", -14)
    tourne("DEF-neck", 32)
    tourne("DEF-head", 40)
    # La ligne de la flèche : de l'encoche (main droite) à la poignée (main gauche).
    epaule = squelette.pose.bones["DEF-upper_arm.L"].head
    hauteur, cote = 1.565, -0.175
    poignee = Vector((cote, epaule.y - 0.62, hauteur - 0.02))
    encoche = Vector((cote, poignee.y + allonge, hauteur - 0.02))
    arc_pose.poser_le_bras(squelette, ".L", poignee + Vector((0.030, 0.085, -0.02)),
                           (0.6, 0, -0.8), (0, -1, 0.0), (-1, 0, 0))
    arc_pose.plier_les_doigts(squelette, ".L", (62, 70, 45), pouce=20)
    arc_pose.poser_le_bras(squelette, ".R", encoche + Vector((-0.022, 0.115, 0.0)),
                           (-0.5, 0.6, 0.35), (0.12, -1, 0), (1, 0.1, 0))
    arc_pose.plier_les_doigts(squelette, ".R", {
        "f_index": (15, 75, 50), "f_middle": (15, 75, 50), "f_ring": (20, 75, 50),
        "f_pinky": (55, 80, 50)})
    print("EPAULE", epaule, "POIGNEE", poignee, "ENCOCHE", encoche,
          "MAINS", *[squelette.pose.bones["DEF-hand" + c].head for c in (".L", ".R")])
    # L'arc est tourné : dans son repère, la flèche part vers +Y ; ici, vers -Y.
    demi_tour = Matrix.Rotation(math.pi, 4, 'Z')
    arc.data.shape_keys.key_blocks["Bande"].value = 1.0
    arc.matrix_world = Matrix.Translation(poignee) @ demi_tour
    fleche.matrix_world = Matrix.Translation(encoche + Vector((-0.012, 0, 0.022))) @ demi_tour
    # Le carquois, à la hanche droite, penché vers l'arrière.
    hanches = squelette.pose.bones["DEF-hips"]
    a_la_hanche = (Matrix.Translation((-0.245, 0.045, 1.02)) @ Matrix.Rotation(math.radians(28), 4, 'X')
                   @ Matrix.Rotation(math.radians(90), 4, 'Z'))
    suit = hanches.matrix @ hanches.bone.matrix_local.inverted()
    for objet in (carquois, fleches):
        objet.matrix_world = suit @ a_la_hanche
    for nom, position, cible, objectif, taille in vues:
        _photo(camera, dossier, nom, position, cible, objectif, taille)


VUES_DU_CHEVALIER = [
    ("arc_05_tir_cote", (-4.6, -1.6, 1.35), (0, -0.25, 1.12), 62, (1100, 1200)),
    ("arc_06_tir_trois_quarts", (-2.6, -4.2, 1.5), (0, -0.2, 1.12), 62, (1100, 1200)),
    ("arc_07_tir_dos", (-3.2, 3.0, 1.7), (0, -0.2, 1.15), 55, (1100, 1200)),
]
