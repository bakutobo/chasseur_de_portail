# Les fruits de pouvoir, et le socle de pierre sur lequel ils poussent.
#
# Même méthode que le reste (voir atelier.py). Trois fruits, inventés pour ce
# jeu : chacun a sa forme et sa matière, pour qu'on le reconnaisse de loin.
#   - fruit_seuil : une coque pâle de pierre grise rugueuse, fendue par deux
#     failles verticales qui brillent en bleu ;
#   - fruit_echo  : un fruit d'or sombre, un peu métallique (les anneaux de
#     lumière qui descendent sont ajoutés et animés dans Godot, fruit.gd) ;
#   - fruit_ronce : du bois brûlé presque noir, couvert de 16 épines coniques,
#     avec des veines cramoisies (Godot les fait battre).
# Chacun a une petite tige.
#
# Pour refaire les fichiers :
#   blender -b --python assets/modeles/scripts_blender/fruits.py -- assets/modeles/objets
# Ajouter un 2e dossier après le premier pour avoir aussi des aperçus (images).
#
# Un fruit fait environ 25 cm. Son origine est au milieu du fruit. Le socle a
# son origine au sol.

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, noise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import atelier
from atelier import boite, creer_materiaux, exporter, reunir, tube

ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
DOSSIER_SORTIE = ARGUMENTS[0]
DOSSIER_APERCUS = ARGUMENTS[1] if len(ARGUMENTS) > 1 else None
PIECES = []
RAYON = 0.125

# Les matières des fruits. Les couleurs vives sont celles de la magie du jeu :
# bleu voyage #5fc8ff, or pâle #e8d38a, cramoisi #c4283f (ici en « lumière
# réelle », comme Blender les veut).
atelier.COULEURS.update({
    "CoqueSeuil": ((0.17, 0.17, 0.175), 0.97, 0.0),
    "OrSombre":   ((0.20, 0.13, 0.045), 0.36, 0.85),
    "BoisBrule":  ((0.025, 0.018, 0.016), 0.92, 0.0),
    "Tige":       ((0.050, 0.035, 0.025), 0.85, 0.0),
})
atelier.LUEURS.update({
    "FailleSeuil": ((0.115, 0.578, 1.00), 6.0),
    "VeineRonce":  ((0.552, 0.021, 0.050), 4.0),
})


def b(centre, taille, materiau, tourne=(0, 0, 0), biseau=0.02, effile=(1.0, 1.0)):
    return boite("objet", centre, taille, materiau, tourne=tourne, biseau=biseau, effile=effile, liste=PIECES)


def t(depart, arrivee, rayon_depart, rayon_arrivee, materiau, cotes=8, lisse=True):
    return tube("objet", depart, arrivee, rayon_depart, rayon_arrivee, materiau, cotes=cotes, lisse=lisse,
                liste=PIECES)


def objet_a_plusieurs_matieres(bm, matieres, nom="Piece"):
    """Fait un objet Blender d'une forme dont les faces ont déjà leur
    numéro de matière (face.material_index), dans l'ordre de `matieres`."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    maillage = bpy.data.meshes.new(nom)
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(objet)
    for matiere in matieres:
        maillage.materials.append(atelier.MATERIAUX[matiere])
    for face in maillage.polygons:
        face.use_smooth = True
    PIECES.append(objet)
    return objet


def boule(segments=48, anneaux=32):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=anneaux, radius=RAYON)
    return bm


def bosseler(bm, force, finesse, graine=0.0):
    """Rend une surface rugueuse : chaque point avance ou recule un peu."""
    for sommet in bm.verts:
        p = sommet.co * finesse + Vector((graine, graine * 0.7, graine * 1.3))
        sommet.co += sommet.co.normalized() * noise.noise(p) * force


def tige(haut):
    """Une petite tige courbée, et c'est tout (pas de feuille)."""
    t((0, 0, haut - 0.01), (0.008, 0.004, haut + 0.035), 0.011, 0.009, "Tige", cotes=7)
    t((0.008, 0.004, haut + 0.035), (0.026, 0.01, haut + 0.06), 0.009, 0.006, "Tige", cotes=7)


def sur_la_peau(direction, etirement_z):
    """Le point de la peau du fruit dans cette direction (le fruit est une
    boule de rayon RAYON, étirée en hauteur de `etirement_z`)."""
    d = direction.normalized()
    return Vector((d.x * RAYON, d.y * RAYON, d.z * RAYON * etirement_z))


def ligne_sur_la_peau(points, rayons, materiau, enfoncement=0.996):
    """Une ligne lumineuse posée sur la peau : des petits tubes bout à bout."""
    for (a, b_), (ra, rb) in zip(zip(points, points[1:]), zip(rayons, rayons[1:])):
        t(tuple(a * enfoncement), tuple(b_ * enfoncement), ra, rb, materiau, cotes=6)


def fruit_seuil():
    bm = boule()
    # Un peu plus haut que large, comme une graine, et rugueux comme une pierre.
    for sommet in bm.verts:
        sommet.co.z *= 1.08
    bosseler(bm, 0.008, 35.0, 1.0)
    bosseler(bm, 0.004, 110.0, 4.0)
    objet_a_plusieurs_matieres(bm, ["CoqueSeuil"])
    # Les deux failles : deux lignes verticales qui zigzaguent, de part et
    # d'autre du fruit. Plus larges au milieu, fines aux bouts.
    for depart in (-math.pi * 0.5 + 0.35, math.pi * 0.5 + 0.2):
        points, rayons = [], []
        for i in range(25):
            hauteur = -0.82 + 1.64 * i / 24
            angle = depart + 0.16 * math.sin(hauteur * 7.0 + depart * 3.0) + 0.07 * math.sin(hauteur * 19.0)
            couche = math.sqrt(1.0 - hauteur * hauteur)
            points.append(sur_la_peau(Vector((math.cos(angle) * couche, math.sin(angle) * couche, hauteur)), 1.08))
            rayons.append(0.004 + 0.008 * couche ** 2)
        ligne_sur_la_peau(points, rayons, "FailleSeuil")
        # Deux petites fissures qui partent de la faille.
        for depart_branche, sens in ((8, 1), (15, -1)):
            base = points[depart_branche]
            branche = [base]
            direction = base.normalized()
            for k in range(1, 5):
                tourne = Vector((-direction.y, direction.x, 0.0)).normalized() * 0.18 * sens
                direction = (direction + tourne + Vector((0, 0, 0.05 * sens))).normalized()
                branche.append(sur_la_peau(direction, 1.08))
            ligne_sur_la_peau(branche, [0.005, 0.004, 0.003, 0.002, 0.0005], "FailleSeuil")
    tige(RAYON * 1.08)
    finir("fruit_seuil")


def fruit_echo():
    bm = boule()
    # Une forme de poire : plus large en bas.
    for sommet in bm.verts:
        hauteur = sommet.co.z / RAYON
        sommet.co.x *= 1.0 - 0.12 * hauteur
        sommet.co.y *= 1.0 - 0.12 * hauteur
        sommet.co.z *= 1.05
    bosseler(bm, 0.002, 60.0, 2.0)
    objet_a_plusieurs_matieres(bm, ["OrSombre"])
    tige(RAYON * 1.05 * 0.95)
    finir("fruit_echo")


def fruit_ronce():
    bm = boule()
    # Un peu allongé, et l'écorce est bosselée comme du bois brûlé.
    for sommet in bm.verts:
        sommet.co.z *= 1.12
    bosseler(bm, 0.009, 30.0, 3.0)
    bosseler(bm, 0.004, 90.0, 7.0)
    objet_a_plusieurs_matieres(bm, ["BoisBrule"])
    # Les veines : sept chemins qui serpentent sur l'écorce.
    for _ in range(7):
        direction = Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-0.8, 0.8))).normalized()
        cap = Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))).normalized()
        points, rayons = [], []
        for k in range(14):
            points.append(sur_la_peau(direction, 1.12))
            rayons.append(0.0045 * math.sin(math.pi * (k + 0.5) / 14) + 0.001)
            # On avance un peu dans le sens du cap, qui tourne au hasard.
            cap = (cap + Vector((random.uniform(-0.6, 0.6), random.uniform(-0.6, 0.6),
                                 random.uniform(-0.6, 0.6)))).normalized()
            direction = (direction + cap.cross(direction).cross(direction) * -0.16).normalized()
        ligne_sur_la_peau(points, rayons, "VeineRonce", enfoncement=0.99)
    # 16 épines coniques, réparties régulièrement sur la surface
    # (la « spirale de tournesol » : chaque épine tourne de 137,5° de plus).
    angle_d_or = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(16):
        hauteur = 1.0 - (i + 0.5) / 16 * 2.0
        hauteur *= 0.85          # Pas d'épine tout en haut ni tout en bas.
        rayon_anneau = math.sqrt(1.0 - hauteur * hauteur)
        angle = i * angle_d_or
        direction = Vector((math.cos(angle) * rayon_anneau, math.sin(angle) * rayon_anneau, hauteur))
        pied = sur_la_peau(direction, 1.12) * 0.92
        longueur = random.uniform(0.07, 0.10)
        t(tuple(pied), tuple(pied + direction * longueur), 0.016, 0.0, "BoisBrule", cotes=7, lisse=False)
    tige(RAYON * 1.12)
    finir("fruit_ronce")


def socle():
    """Un petit autel de pierre, avec une racine qui en sort pour porter le fruit."""
    b((0, 0, 0.09), (0.9, 0.9, 0.18), "PierreSombre", biseau=0.03)
    b((0, 0, 0.26), (0.7, 0.7, 0.16), "Pierre", biseau=0.03)
    b((0, 0, 0.55), (0.46, 0.46, 0.42), "PierreClaire", biseau=0.03, effile=(0.85, 0.85))
    b((0, 0, 0.80), (0.6, 0.6, 0.1), "Pierre", biseau=0.03)
    # Des racines qui grimpent le long de l'autel.
    for angle_depart in (0.4, 2.5, 4.4):
        precedent = (math.cos(angle_depart) * 0.5, math.sin(angle_depart) * 0.5, 0.0)
        for i in range(1, 7):
            part = i / 6.0
            angle = angle_depart + part * 1.2
            rayon = 0.5 - part * 0.42
            point = (math.cos(angle) * rayon, math.sin(angle) * rayon, part * 0.9)
            t(precedent, point, 0.035 - part * 0.02, 0.032 - part * 0.02, "Bois", cotes=6)
            precedent = point
    b((0.2, 0.25, 0.33), (0.14, 0.02, 0.1), "Mousse", tourne=(0, 0, 50), biseau=0.005)
    finir("socle_fruit")


def finir(nom):
    objet = reunir(list(PIECES), nom)
    exporter([objet], os.path.join(DOSSIER_SORTIE, nom + ".glb"))
    if DOSSIER_APERCUS and nom.startswith("fruit_"):
        photographier(objet, nom)
    bpy.data.objects.remove(objet)
    PIECES.clear()


def photographier(objet, nom):
    """Une photo du fruit de près, sur fond sombre, pour le montrer avant le jeu."""
    scene = bpy.context.scene
    if scene.camera is None:
        scene.render.engine = 'BLENDER_EEVEE_NEXT'
        scene.render.resolution_x = 700
        scene.render.resolution_y = 700
        scene.view_settings.view_transform = 'AgX'
        monde = bpy.data.worlds.new("Monde")
        monde.use_nodes = True
        monde.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.03, 0.04, 1)
        scene.world = monde
        lampe = bpy.data.objects.new("Lampe", bpy.data.lights.new("Lampe", 'AREA'))
        lampe.data.energy = 40
        lampe.data.size = 0.6
        lampe.location = (0.6, -0.6, 0.7)
        lampe.rotation_euler = (math.radians(50), 0, math.radians(45))
        scene.collection.objects.link(lampe)
        camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
        camera.data.lens = 85
        camera.location = (0.0, -1.1, 0.25)
        camera.rotation_euler = (math.radians(79), 0, 0)
        scene.collection.objects.link(camera)
        scene.camera = camera
    os.makedirs(DOSSIER_APERCUS, exist_ok=True)
    scene.render.filepath = os.path.join(DOSSIER_APERCUS, nom + ".png")
    bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
creer_materiaux()
os.makedirs(DOSSIER_SORTIE, exist_ok=True)
random.seed(4)
fruit_seuil()
fruit_echo()
fruit_ronce()
socle()
