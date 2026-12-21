# arc_pose.py : les outils pour poser le chevalier avec son arc.
#
# Repères : ceux du squelette dans Blender (Z = le haut, -Y = devant lui,
# +X = SA gauche). Toutes les positions sont en mètres.

import math

import bpy
from mathutils import Matrix, Vector

DOIGTS = ("f_index", "f_middle", "f_ring", "f_pinky")


def repere(direction, normale):
    """Une rotation dont le premier axe suit `direction`, le second `normale`."""
    d = Vector(direction).normalized()
    n = Vector(normale)
    n = (n - d * n.dot(d)).normalized()
    c = d.cross(n)
    return Matrix((d, n, c)).transposed()


def tourner_os(squelette, nom, rotation, autour_de=None):
    """Donne à un os une rotation (3x3) de plus, dans le repère du squelette."""
    os_ = squelette.pose.bones[nom]
    centre = autour_de if autour_de is not None else os_.head.copy()
    os_.matrix = Matrix.Translation(centre) @ rotation.to_4x4() @ Matrix.Translation(-centre) @ os_.matrix
    bpy.context.view_layer.update()


def orienter_os(squelette, nom, repere_repos, repere_voulu):
    """Oriente un os : ce qui suivait `repere_repos` au repos suit `repere_voulu`."""
    os_ = squelette.pose.bones[nom]
    rotation = repere_voulu @ repere_repos.inverted() @ os_.bone.matrix_local.to_3x3()
    os_.matrix = Matrix.Translation(os_.head) @ rotation.to_4x4()
    bpy.context.view_layer.update()


def poser_le_bras(squelette, cote, poignet, coude_vers, doigts, paume):
    """Pose un bras : le poignet à un endroit, le coude vers un côté.
    cote : ".L" ou ".R". doigts, paume : où pointent les doigts et la paume."""
    signe = 1.0 if cote == ".L" else -1.0
    bras, avant_bras, main = (squelette.pose.bones["DEF-" + n + cote]
                              for n in ("upper_arm", "forearm", "hand"))
    epaule = bras.head.copy()
    a = (avant_bras.bone.head_local - bras.bone.head_local).length
    b = (main.bone.head_local - avant_bras.bone.head_local).length
    vers = Vector(poignet) - epaule
    d = min(vers.length, (a + b) * 0.998)
    axe = vers.normalized()
    x = (a * a - b * b + d * d) / (2 * d)
    h = math.sqrt(max(a * a - x * x, 0.0))
    pole = Vector(coude_vers)
    pole = (pole - axe * pole.dot(axe)).normalized()
    coude = epaule + axe * x + pole * h
    main_ici = epaule + axe * d
    d1, d2 = (coude - epaule).normalized(), (main_ici - coude).normalized()
    plan = d1.cross(d2).normalized()
    # Au repos : bras en croix, le coude plie vers l'avant.
    repos = repere((signe, 0, 0), (0, 0, -signe))
    orienter_os(squelette, bras.name, repos, repere(d1, plan))
    # L'avant-bras vrille à moitié avec la main, comme un vrai (radius et cubitus).
    voulu_main = repere(doigts, paume)
    repos_main = repere((signe, 0, 0), (0, 0, -1))
    par_le_coude = repere(d2, plan) @ repos.inverted()
    paume_du_coude = par_le_coude @ Vector((0, 0, -1))
    p = Vector(paume).normalized()
    p = (p - d2 * p.dot(d2)).normalized()
    milieu = (paume_du_coude + p)
    if milieu.length < 0.2:
        milieu = paume_du_coude
    orienter_os(squelette, avant_bras.name, repos_main, repere(d2, milieu))
    orienter_os(squelette, main.name, repos_main, voulu_main)
    return main_ici


def plier_les_doigts(squelette, cote, angles, pouce=0.0):
    """Ferme la main. angles : degrés pour chaque phalange, ou par doigt."""
    main = squelette.pose.bones["DEF-hand" + cote]
    tourne = main.matrix.to_3x3() @ main.bone.matrix_local.to_3x3().inverted()
    signe = 1.0 if cote == ".L" else -1.0
    # Autour de l'axe du pouce, des doigts vers la paume.
    axe = tourne @ Vector((0, 1, 0)) * signe
    for doigt in DOIGTS:
        valeurs = angles[doigt] if isinstance(angles, dict) else angles
        for i, angle in enumerate(valeurs):
            nom = "DEF-%s.%02d%s" % (doigt, i + 1, cote)
            if nom in squelette.pose.bones:
                tourner_os(squelette, nom, Matrix.Rotation(math.radians(angle), 3, axe))
    if pouce:
        axe = tourne @ Vector((signe, 0, 0))
        nom = "DEF-thumb.01" + cote
        if nom in squelette.pose.bones:
            tourner_os(squelette, nom, Matrix.Rotation(math.radians(pouce) * signe, 3, axe))
