# Cherche les trous d'un décor : les endroits où le héros marche (les collisions
# le portent) sans rien voir sous ses pieds.
#
#   python chercher_les_trous.py decor.glb 0.08 0.18 0,0,50 [autre départ x,y,z...]
#
# Il faut le module bpy (Blender 5.3). Les nombres : le pas de la grille et le vide
# toléré, en mètres, puis un ou plusieurs départs, en coordonnées Godot. Depuis
# chaque départ, il visite tout ce qu'on peut atteindre à pied, marche par marche.
# Ne voit pas ce qui n'est pas dans le fichier (un sol ajouté dans la scène Godot).
import math
import sys
from collections import deque

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

MARCHE = 0.45          # la plus haute marche que le héros monte
TAILLE = 1.7
RAYON = 0.3
EN_DESSOUS, AU_DESSUS = Vector((0, 0, -1)), Vector((0, 0, 1))


def arbre(objets):
    points, faces = [], []
    for o in objets:
        debut = len(points)
        points += [o.matrix_world @ v.co for v in o.data.vertices]
        faces += [tuple(i + debut for i in p.vertices) for p in o.data.polygons]
    return BVHTree.FromPolygons(points, faces)


def visiter(collisions, pas, departs):
    """Tous les points où l'on peut aller : {(i, k, étage): hauteur}."""
    def sol(i, k, y):
        touche, normale, _, _ = collisions.ray_cast(Vector((i * pas, -k * pas, y + MARCHE)), EN_DESSOUS, 1.0)
        if touche is None or normale.z < 0.6:
            return None
        if collisions.ray_cast(touche + Vector((0, 0, 0.05)), AU_DESSUS, TAILLE)[0] is not None:
            return None
        return touche.z

    def le_corps_passe(i, k, y):
        return all(collisions.ray_cast(Vector((i * pas, -k * pas, y + h)), Vector((math.cos(a), math.sin(a), 0)), RAYON)[0] is None
                   for h in (0.6, 1.2) for a in (0, math.pi / 2, math.pi, -math.pi / 2))

    vus, file = {}, deque()
    for x, y, z in departs:
        i, k = round(x / pas), round(z / pas)
        s = sol(i, k, y)
        if s is None:
            print("départ impossible :", x, y, z)
            continue
        vus[(i, k, round(s * 2))] = s
        file.append((i, k, s))
    while file:
        i, k, y = file.popleft()
        for a, b in ((i + 1, k), (i - 1, k), (i, k + 1), (i, k - 1)):
            s = sol(a, b, y)
            if s is None or (a, b, round(s * 2)) in vus or not le_corps_passe(a, b, s):
                continue
            vus[(a, b, round(s * 2))] = s
            file.append((a, b, s))
    return vus


def grouper(trous):
    faits, groupes = set(), []
    for cle in trous:
        if cle in faits:
            continue
        pile, groupe = [cle], []
        faits.add(cle)
        while pile:
            c = pile.pop()
            groupe.append(trous[c])
            for voisin in [(c[0] + a, c[1] + b, c[2] + e) for a in range(-2, 3) for b in range(-2, 3) for e in (-1, 0, 1)]:
                if voisin in trous and voisin not in faits:
                    faits.add(voisin)
                    pile.append(voisin)
        groupes.append(groupe)
    return sorted(groupes, key=len, reverse=True)


def main():
    fichier, pas, tolere = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
    departs = [tuple(map(float, d.split(","))) for d in sys.argv[4:]]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=fichier)
    maillages = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    solides = [o for o in maillages if "ollision" in o.name or "colonly" in o.name]
    visibles = arbre([o for o in maillages if o not in solides])
    vus = visiter(arbre(solides), pas, departs)
    trous = {}
    for (i, k, etage), y in vus.items():
        # De haut : une congère peut monter plus haut que les pieds.
        touche = visibles.ray_cast(Vector((i * pas, -k * pas, y + 1.6)), EN_DESSOUS, 60)[0]
        vide = 99.0 if touche is None else y - touche.z
        if vide > tolere:
            trous[(i, k, etage)] = (i * pas, y, k * pas, vide)
    print("%d points visités, %d sans sol visible" % (len(vus), len(trous)))
    for groupe in grouper(trous)[:25]:
        bornes = ["%.2f à %.2f" % (min(t[n] for t in groupe), max(t[n] for t in groupe)) for n in range(4)]
        print("  %5d points   x %s   y %s   z %s   vide %s" % (len(groupe), *bornes))


main()
