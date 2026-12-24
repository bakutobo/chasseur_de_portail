# Les fruits de pouvoir, et le socle de pierre sur lequel ils poussent.
#
# Même méthode que le reste (voir atelier.py). Six fruits, inventés pour ce
# jeu : chacun a sa forme et sa matière, pour qu'on le reconnaisse de loin.
#   - fruit_seuil : une coque pâle de pierre grise rugueuse, fendue par deux
#     failles verticales qui brillent en bleu ;
#   - fruit_echo  : un fruit d'or sombre, un peu métallique (les anneaux de
#     lumière qui descendent sont ajoutés et animés dans Godot, fruit.gd) ;
#   - fruit_ronce : du bois brûlé presque noir, couvert de 16 épines coniques,
#     avec des veines cramoisies (Godot les fait battre) ;
#   - fruit_braise : une écorce noire craquelée en plaques, comme du charbon ;
#     le cœur de braise se voit dans les fentes (Godot le fait couver) ;
#   - fruit_serment : une peau d'argent martelé et patiné, en six côtes, avec
#     un filet de lumière pâle au fond des sillons et une couronne en bas,
#     comme une grenade ;
#   - fruit_givre : un cœur de glace taillé à facettes, coiffé de cristaux.
#     Godot remplace sa matière par la vraie glace du jeu (glace.gdshader).
# Chacun a une petite tige.
#
# Pour refaire les fichiers :
#   blender -b --python assets/modeles/scripts_blender/fruits.py -- assets/modeles/objets
# Ajouter un 2e dossier après le premier pour avoir aussi des aperçus (images).
# Pour n'en refaire qu'un : ajouter `seulement=fruit_givre` à la fin.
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
SEULEMENT = next((a.split("=")[1] for a in ARGUMENTS if a.startswith("seulement=")), None)
ARGUMENTS = [a for a in ARGUMENTS if "=" not in a]
DOSSIER_SORTIE = ARGUMENTS[0]
DOSSIER_APERCUS = ARGUMENTS[1] if len(ARGUMENTS) > 1 else None
PIECES = []
RAYON = 0.125
TAU = math.tau

# Les matières des fruits. Les couleurs vives sont celles de la magie du jeu :
# bleu voyage #5fc8ff, or pâle #e8d38a, cramoisi #c4283f, braise #e8622a,
# argent #c3cfdd (ici en « lumière réelle », comme Blender les veut).
atelier.COULEURS.update({
    "CoqueSeuil": ((0.17, 0.17, 0.175), 0.97, 0.0),
    "OrSombre":   ((0.20, 0.13, 0.045), 0.36, 0.85),
    "BoisBrule":  ((0.025, 0.018, 0.016), 0.92, 0.0),
    "Tige":       ((0.050, 0.035, 0.025), 0.85, 0.0),
    "EcorceBraise": ((0.022, 0.019, 0.018), 0.88, 0.0),
    "PeauSerment": ((0.420, 0.440, 0.470), 0.38, 0.92),
    "ArgentPatine": ((0.420, 0.440, 0.470), 0.38, 0.92),
    "PeauGivre":  ((0.300, 0.560, 0.640), 0.12, 0.0),
    "ArgentNoirci": ((0.090, 0.092, 0.102), 0.55, 0.85),
})
atelier.LUEURS.update({
    "FailleSeuil": ((0.115, 0.578, 1.00), 6.0),
    "VeineRonce":  ((0.552, 0.021, 0.050), 4.0),
    "CoeurBraise": ((1.000, 0.130, 0.012), 3.5),
    "LueurSerment": ((0.560, 0.680, 0.850), 1.6),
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


def boule_fine(finesse=6):
    """Une boule faite de petits triangles tous pareils : pour sculpter."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=finesse, radius=1.0)
    return bm


def peindre(objet, couleurs):
    """Donne une couleur à chaque point de la forme (elles se fondent entre
    elles), à la place de la couleur unie de sa matière."""
    calque = objet.data.color_attributes.new("Peinture", 'FLOAT_COLOR', 'POINT')
    for numero, couleur in enumerate(couleurs):
        calque.data[numero].color = (*couleur, 1.0)
    arbre = objet.data.materials[0].node_tree
    lecture = arbre.nodes.new("ShaderNodeVertexColor")
    lecture.layer_name = "Peinture"
    arbre.links.new(lecture.outputs["Color"], arbre.nodes["Principled BSDF"].inputs["Base Color"])


def melanger(a, b_, part):
    return tuple(x + (y - x) * part for x, y in zip(a, b_))


def alleger(objet, part):
    """Garde seulement `part` des triangles, là où la forme en a besoin."""
    reglage = objet.modifiers.new("Alleger", 'DECIMATE')
    reglage.ratio = part
    bpy.context.view_layer.objects.active = objet
    objet.select_set(True)
    bpy.ops.object.modifier_apply(modifier=reglage.name)
    objet.select_set(False)


def points_repartis(nombre, desordre):
    """Des directions bien réparties autour d'une boule (la « spirale de
    tournesol »), un peu bousculées pour ne pas faire un ballon de foot."""
    angle_d_or = math.pi * (3.0 - math.sqrt(5.0))
    points = []
    for i in range(nombre):
        z = 1.0 - (i + 0.5) / nombre * 2.0
        couche = math.sqrt(1.0 - z * z)
        point = Vector((math.cos(i * angle_d_or) * couche, math.sin(i * angle_d_or) * couche, z))
        bouscule = Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1)))
        points.append((point + bouscule * desordre).normalized())
    return points


def adoucir(a, b_, x):
    """0 avant `a`, 1 après `b_`, et une pente douce entre les deux."""
    x = min(1.0, max(0.0, (x - a) / (b_ - a)))
    return x * x * (3.0 - 2.0 * x)


def tige_noueuse(haut, materiau="Tige"):
    """Une tige d'un seul tenant, courbée, plus large au pied et au bout."""
    points = [Vector((0.030 * (k / 9) ** 2, 0.012 * math.sin(k / 9 * 2.0), haut - 0.012 + 0.075 * k / 9))
              for k in range(10)]
    bm = bmesh.new()
    anneaux = []
    for k, point in enumerate(points):
        part = k / 9
        rayon = 0.0075 + 0.008 * (1.0 - part) ** 3 + 0.003 * part ** 4
        anneau = []
        for i in range(10):
            angle = TAU * i / 10
            creux = 1.0 + 0.10 * math.sin(angle * 3.0 + k * 0.5)
            anneau.append(bm.verts.new(point + Vector((math.cos(angle), math.sin(angle), 0.0)) * rayon * creux))
        anneaux.append(anneau)
    for bas, haut_ in zip(anneaux, anneaux[1:]):
        for i in range(10):
            bm.faces.new((bas[i], bas[(i + 1) % 10], haut_[(i + 1) % 10], haut_[i]))
    bm.faces.new(anneaux[-1])
    objet_a_plusieurs_matieres(bm, [materiau], "Tige")


def fruit_braise():
    # Le cœur : une boule de braise, juste sous l'écorce.
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=RAYON * 0.93)
    for sommet in bm.verts:
        sommet.co.z *= 1.06
    objet_a_plusieurs_matieres(bm, ["CoeurBraise"], "Coeur")
    # L'écorce : des plaques. Entre deux plaques, elle plonge sous la braise :
    # c'est la fente.
    graines = points_repartis(30, 0.17)
    bm = boule_fine()
    couleurs = []
    noir, cendre, rouge = (0.020, 0.017, 0.016), (0.135, 0.120, 0.112), (0.300, 0.030, 0.006)
    for sommet in bm.verts:
        d = sommet.co.normalized()
        # Le bord des plaques tremble, comme une cassure.
        tremble = d + 0.075 * noise.noise_vector(d * 6.0) + 0.03 * noise.noise_vector(d * 17.0)
        distances = sorted((tremble - graine).length for graine in graines)
        bord = distances[1] - distances[0]       # 0 = au milieu de la fente
        # Des fentes larges par endroits, presque fermées ailleurs.
        ouverture = 0.040 + 0.045 * noise.noise(d * 2.3 + Vector((5.0, 1.0, 3.0)))
        ouverture = max(0.012, ouverture)
        hauteur = adoucir(ouverture * 0.55, ouverture * 1.7, bord)
        bombe = 0.030 * adoucir(0.0, 0.35, bord)
        grain = 0.022 * noise.noise(d * 13.0) + 0.013 * noise.noise(d * 34.0)
        rayon = 0.86 + hauteur * (0.115 + bombe + grain)
        # Noire au milieu, un voile de cendre vers les bords, encore rouge
        # tout au bord de la fente.
        ecart = bord / ouverture
        voile = (1.0 - adoucir(1.4, 4.5, ecart)) * (0.45 + 0.55 * noise.noise(d * 11.0))
        voile += 0.35 * adoucir(0.15, 0.6, noise.noise(d * 5.0 + Vector((9.0, 2.0, 4.0))))
        couleur = melanger(noir, cendre, min(1.0, max(0.0, voile)))
        couleurs.append(melanger(rouge, couleur, adoucir(0.75, 1.6, ecart)))
        sommet.co = Vector((d.x, d.y, d.z * 1.06)) * RAYON * rayon
    ecorce = objet_a_plusieurs_matieres(bm, ["EcorceBraise"], "Ecorce")
    peindre(ecorce, couleurs)
    alleger(ecorce, 0.6)
    tige_noueuse(RAYON * 1.06)
    finir("fruit_braise")


def fruit_serment():
    cotes = 6
    # La lumière, au fond des sillons : une boule cachée sous l'argent.
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=RAYON * 0.895)
    for sommet in bm.verts:
        sommet.co.z *= 0.955                     # pas de lumière autour de la tige
    objet_a_plusieurs_matieres(bm, ["LueurSerment"], "Lumiere")
    bosses = points_repartis(230, 0.05)          # les coups de marteau
    bm = boule_fine()
    couleurs = []
    argent, noirci = (0.470, 0.490, 0.525), (0.060, 0.060, 0.068)
    for sommet in bm.verts:
        d = sommet.co.normalized()
        angle = math.atan2(d.y, d.x)
        couche = math.sqrt(max(0.0, 1.0 - d.z * d.z))
        # Les sillons entre les côtes : ils s'effacent vers les deux bouts.
        ecart = abs(math.sin(angle * cotes / 2.0)) * couche
        sillon = 1.0 - adoucir(0.0, 0.17, ecart)
        cote = 0.055 * adoucir(0.0, 0.9, ecart)
        distance = min((d - bosse).length for bosse in bosses)
        coup = -0.012 * max(0.0, 1.0 - (distance / 0.11) ** 2)
        # Une bague gravée fait le tour, comme une promesse.
        bague = adoucir(0.12, 0.135, abs(d.z)) if abs(d.z) < 0.2 else 1.0
        relief = 0.022 * (1.0 - bague)
        rayon = 0.955 + cote + coup * bague + relief - 0.095 * sillon * bague
        # Un creux en haut, là où tient la tige.
        rayon -= 0.10 * adoucir(0.90, 1.0, d.z)
        # La patine : noire dans les sillons, le long de la bague et au creux
        # des coups de marteau ; ailleurs, un nuage de gris.
        noir = 1.15 * (1.0 - adoucir(0.05, 0.36, ecart)) * bague
        noir = max(noir, 0.9 * (1.0 - adoucir(0.0, 0.05, abs(abs(d.z) - 0.135))))
        noir = max(noir, 0.7 * adoucir(0.80, 1.0, abs(d.z)))
        nuage = noise.noise(d * 3.5) + 0.6 * noise.noise(d * 9.0) + 0.35 * noise.noise(d * 24.0)
        noir = max(noir, 0.75 * adoucir(0.05, 0.75, nuage)) - 10.0 * coup
        couleurs.append(melanger(argent, noirci, min(1.0, max(0.0, noir))))
        sommet.co = Vector((d.x, d.y, d.z * 1.02)) * RAYON * rayon
    peau = objet_a_plusieurs_matieres(bm, ["PeauSerment"], "Peau")
    peindre(peau, couleurs)
    alleger(peau, 0.6)
    # Les rivets de la bague, au milieu de chaque côte.
    for k in range(cotes):
        angle = TAU * (k + 0.5) / cotes
        dehors = Vector((math.cos(angle), math.sin(angle), 0.0))
        pied = dehors * RAYON * 1.005
        t(tuple(pied), tuple(pied + dehors * 0.0075), 0.0085, 0.0055, "ArgentNoirci", cotes=10)
    # La couronne, en bas, comme celle d'une grenade : six pointes d'argent.
    for k in range(cotes):
        angle = TAU * k / cotes
        dehors = Vector((math.cos(angle), math.sin(angle), 0.0))
        pied = dehors * 0.020 + Vector((0, 0, -RAYON * 0.96))
        bout = dehors * 0.036 + Vector((0, 0, -RAYON * 1.20))
        t(tuple(pied), tuple(bout), 0.013, 0.0012, "ArgentPatine", cotes=6, lisse=False)
    tige_noueuse(RAYON * 0.93, "ArgentNoirci")
    finir("fruit_serment")


def a_facettes(points, nom, materiau="PeauGivre"):
    """L'enveloppe d'un nuage de points : un bloc de glace à faces plates. Les
    deux jeux d'UV sont ceux que lit la glace du jeu : le dessin, en mètres le
    long de chaque face (agrandi : le fruit est petit), puis la hauteur."""
    bm = bmesh.new()
    for point in points:
        bm.verts.new(point)
    sortie = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.delete(bm, geom=[g for g in sortie["geom_interior"] if isinstance(g, bmesh.types.BMVert)], context='VERTS')
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(4), verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.split_edges(bm, edges=bm.edges[:])
    dessin, hauteur = bm.loops.layers.uv.new("UVMap"), bm.loops.layers.uv.new("Hauteur")
    bas, haut = -RAYON * 1.1, RAYON * 1.9
    for face in bm.faces:
        cote = face.normal.cross(Vector((0, 0, 1)))
        cote = cote.normalized() if cote.length > 0.01 else Vector((1, 0, 0))
        dessus = face.normal.cross(cote)
        for boucle in face.loops:
            p = boucle.vert.co
            boucle[dessin].uv = (p.dot(cote) * 5.0 + face.index * 0.13, p.dot(dessus) * 5.0)
            boucle[hauteur].uv = (0.35 + 0.65 * (p.z - bas) / (haut - bas), 1.0)
    maillage = bpy.data.meshes.new(nom)
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(atelier.MATERIAUX[materiau])
    PIECES.append(objet)


def fruit_givre():
    # Le cœur : une boule taillée, un peu en larme.
    coeur = []
    for direction in points_repartis(34, 0.16):
        rayon = RAYON * random.uniform(0.93, 1.05) * (1.0 - 0.10 * direction.z)
        coeur.append(Vector((direction.x, direction.y, direction.z * 1.08)) * rayon)
    a_facettes(coeur, "Coeur")
    # La couronne de cristaux, serrée autour de la tige, et trois petits en bas.
    for k in range(12):
        en_bas = k >= 9
        angle = TAU * (k * 0.382 if not en_bas else k / 3.0 + 0.1)
        dehors = Vector((math.cos(angle), math.sin(angle), 0.0))
        sens = (dehors * random.uniform(0.35, 0.95) + Vector((0, 0, -1.0 if en_bas else 1.0))).normalized()
        pied = dehors * RAYON * random.uniform(0.25, 0.5) + Vector((0, 0, RAYON * (-0.7 if en_bas else 0.72)))
        longueur = random.uniform(0.05, 0.075) if en_bas else random.uniform(0.075, 0.15)
        large = longueur * random.uniform(0.13, 0.18)
        cote = sens.orthogonal().normalized()
        autre = sens.cross(cote)
        points = [pied + sens * longueur + cote * large * 0.3]
        for i in range(6):
            tour = TAU * i / 6 + random.uniform(-0.2, 0.2)
            rond = (cote * math.cos(tour) + autre * math.sin(tour)) * large * random.uniform(0.8, 1.2)
            points.append(pied - sens * 0.02 + rond * 0.8)
            points.append(pied + sens * longueur * random.uniform(0.55, 0.8) + rond)
        a_facettes(points, "Cristal")
    tige_noueuse(RAYON * 1.10)
    finir("fruit_givre")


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
    if SEULEMENT not in (None, nom):
        for piece in PIECES:
            bpy.data.objects.remove(piece)
        PIECES.clear()
        return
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
fruit_ronce()
socle()
random.seed(11)
fruit_braise()
fruit_serment()
random.seed(23)
fruit_givre()
