# tenue_du_boss.py : retouche les gestes du Chevalier du Néant après leur copie.
#
# Les gestes viennent des packs Quaternius (voir creatures.py, GESTES_BOSS).
# Ils sont faits pour un personnage sans arme, ou avec une petite épée : le
# grand espadon du boss passait à travers son corps quand il courait (le bras
# balance d'avant en arrière). Ici, on corrige trois choses :
#
#   1. LA TENUE DE L'ÉPÉE. Pour certains gestes, on recalcule le bras droit
#      (épaule, coude, poignet) pour que la main soit à un endroit choisi et
#      que la lame pointe dans une direction choisie : c'est de la
#      « cinématique inverse » à deux os (le bras et l'avant-bras).
#        - au repos : la pointe posée au sol à sa droite, la main sur le pommeau ;
#        - en marche et en course : l'épée basse sur le côté, la lame vers
#          l'arrière, loin des jambes ;
#        - assis sur le trône : la pointe plantée au sol entre ses pieds, les
#          deux mains posées sur le pommeau ;
#        - en se levant : il garde les mains sur le pommeau, puis arrache
#          l'épée du sol et la porte basse sur le côté.
#   2. LA POSTURE. Le dos est redressé, les épaules ouvertes, le menton levé :
#      il doit en imposer (sauf quand il est à genoux, touché ou mort).
#
# Tout est décrit dans le repère du torse au repos (le mannequin regarde
# vers -Y ; pour le bras droit, « dehors » est -X ; le haut est +Z), en mètres.

import math

import bpy
from mathutils import Matrix, Quaternion, Vector

V = Vector

TORSE = "DEF-spine.003"
DOS = ("DEF-spine.001", "DEF-spine.002", "DEF-spine.003")
COU, TETE = "DEF-neck", "DEF-head"
BRAS = {"D": ("DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R"),
        "G": ("DEF-upper_arm.L", "DEF-forearm.L", "DEF-hand.L")}

# La posture : de combien on redresse chaque os (degrés, autour de son axe X ;
# le signe a été choisi en regardant le résultat).
REDRESSE_DOS = -5.0
REDRESSE_COU = -3.0
LEVE_MENTON = -6.0
GESTES_SANS_POSTURE = ("genoux-loop", "etourdi-loop", "touche", "mort", "assis-loop", "se_lever")

# Les tenues : où va le poignet (par rapport à l'épaule, dans le repère du
# torse), vers où pointe la lame, et vers où plie le coude.
EPEE_SUR_LE_COTE = {"poignet": (-0.16, 0.10, -0.50), "lame": (-0.25, 1.0, -1.15), "coude": (-0.4, 1.0, 0.0)}
# Au repos : la pointe posée au sol à sa droite, la main sur le pommeau.
EPEE_POSEE_A_DROITE = {"poignet": (-0.22, -0.22, -0.42), "lame": (-0.12, -0.18, -1.0), "coude": (-1.0, 0.3, -0.2)}
POMMEAU_ENTRE_LES_GENOUX = {"poignet": (0.20, -0.42, -0.52), "lame": (0.0, 0.0, -1.0), "coude": (-1.0, 0.0, -0.3)}
MAIN_GAUCHE_SUR_LA_DROITE = {"poignet": (-0.23, -0.44, -0.44), "lame": None, "coude": (1.0, 0.0, -0.3)}
# Le rugissement (passage en phase 2, entrée en scène) : debout, il plante
# l'épée dans le sol devant lui, les deux mains sur le pommeau, et lève la
# tête pour hurler. (Avant, le geste du pack « Idle_Rail_Call » lui donnait
# une pose bizarre : bras écartés, épée en l'air, buste cambré.)
POMMEAU_DEVANT_LUI = {"poignet": (0.18, -0.40, -0.55), "lame": (0.0, -0.12, -1.0), "coude": (-1.0, 0.0, -0.3)}
MAIN_GAUCHE_SUR_LE_POMMEAU = {"poignet": (-0.21, -0.42, -0.47), "lame": None, "coude": (1.0, 0.0, -0.3)}
RUGISSEMENT = "rugissement"
# Les mains vont au pommeau pendant le premier quart, y restent, et le
# lâchent pendant le dernier cinquième.
RUGISSEMENT_PRISE = 0.22
RUGISSEMENT_LACHE = 0.82
# Le hurlement : de combien il lève la tête, le cou et le dos en plus (degrés,
# même sens que LEVE_MENTON), au plus fort du cri, et le tremblement.
RUGISSEMENT_TETE = -16.0
RUGISSEMENT_COU = -7.0
RUGISSEMENT_DOS = -3.0
RUGISSEMENT_TREMBLEMENT = 2.5

# Pour chaque geste : (tenue du bras droit, tenue du bras gauche, poids au
# début, poids à la fin). Le poids passe de l'un à l'autre au fil du geste
# (1 = la tenue remplace le geste, 0 = le geste du pack). Un cinquième
# nombre, s'il y en a un : la part du geste avant laquelle on ne touche à rien.
RETOUCHES = {
    "repos-loop": (EPEE_POSEE_A_DROITE, None, 1.0, 1.0),
    # Après le grand coup, la lame revenait en travers du corps : il la
    # ramène à sa droite (à partir de 55 % du geste).
    "attaque": (EPEE_POSEE_A_DROITE, None, 0.0, 1.0, 0.55),
    "combo_3": (EPEE_POSEE_A_DROITE, None, 0.0, 1.0, 0.6),
    "marche-loop": (EPEE_SUR_LE_COTE, None, 1.0, 1.0),
    "marche_lente-loop": (EPEE_SUR_LE_COTE, None, 1.0, 1.0),
    "charge-loop": (EPEE_SUR_LE_COTE, None, 1.0, 1.0),
    "assis-loop": (POMMEAU_ENTRE_LES_GENOUX, MAIN_GAUCHE_SUR_LA_DROITE, 1.0, 1.0),
}
# En se levant : les mains restent sur le pommeau la première moitié, puis il
# arrache l'épée et la porte sur le côté.
SE_LEVER = "se_lever"


def _quaternion_de(matrice3):
    return matrice3.to_quaternion().normalized()


def _repere(a, b):
    """Une base orthonormée dont le premier axe est `a` et le second est `b`
    redressé pour être perpendiculaire à `a`."""
    a = a.normalized()
    b = (b - a * b.dot(a)).normalized()
    c = a.cross(b)
    return Matrix((a, b, c)).transposed()


def _poser_bras(squelette, cote, tenue, poids):
    """Pose le bras `cote` dans la `tenue`, mélangée au geste à `poids`."""
    if tenue is None or poids <= 0.0:
        return
    os_bras, os_avant, os_main = (squelette.pose.bones[n] for n in BRAS[cote])
    torse = squelette.pose.bones[TORSE]
    tourne = torse.matrix.to_3x3() @ torse.bone.matrix_local.to_3x3().inverted()

    epaule = os_bras.head.copy()
    l1 = os_bras.bone.length
    l2 = os_avant.bone.length
    poignet = epaule + tourne @ V(tenue["poignet"])
    vers = poignet - epaule
    d = min(vers.length, (l1 + l2) * 0.999)
    u = vers.normalized()
    poignet = epaule + u * d
    pole = tourne @ V(tenue["coude"])
    pole = (pole - u * pole.dot(u)).normalized()
    a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    h = math.sqrt(max(0.0, l1 * l1 - a * a))
    coude = epaule + u * a + pole * h

    def viser(os_pose, depart, arrivee):
        repos = os_pose.bone.matrix_local.to_3x3()
        dir_repos = (os_pose.bone.tail_local - os_pose.bone.head_local).normalized()
        voulu = (arrivee - depart).normalized()
        cible = dir_repos.rotation_difference(voulu).to_matrix() @ repos
        _melanger(os_pose, cible, depart, poids)

    viser(os_bras, epaule, coude)
    bpy.context.view_layer.update()
    viser(os_avant, coude, poignet)
    bpy.context.view_layer.update()
    if tenue["lame"] is not None:
        # La main : sa longueur continue l'avant-bras, la lame (vers -Y au repos) vise `lame`.
        repos = os_main.bone.matrix_local.to_3x3()
        dir_repos = (os_main.bone.tail_local - os_main.bone.head_local).normalized()
        lame_voulue = (tourne @ V(tenue["lame"])).normalized()
        longueur_voulue = (poignet - coude).normalized()
        avant = _repere(V((0.0, -1.0, 0.0)), dir_repos)
        apres = _repere(lame_voulue, longueur_voulue)
        cible = apres @ avant.transposed() @ repos
        _melanger(os_main, cible, poignet, poids)
        bpy.context.view_layer.update()


def _melanger(os_pose, cible3, tete, poids):
    """Mélange l'orientation `cible3` (dans le repère du squelette) avec celle
    du geste, à `poids`, puis l'enregistre dans l'os."""
    actuelle = os_pose.matrix.to_3x3()
    q = _quaternion_de(actuelle).slerp(_quaternion_de(cible3), poids)
    m = q.to_matrix().to_4x4()
    m.translation = os_pose.matrix.translation
    os_pose.matrix = m


def _redresser(squelette):
    for nom, angle in [(n, REDRESSE_DOS) for n in DOS] + [(COU, REDRESSE_COU), (TETE, LEVE_MENTON)]:
        os_pose = squelette.pose.bones[nom]
        os_pose.rotation_quaternion = os_pose.rotation_quaternion @ Quaternion((1, 0, 0), math.radians(angle))


def _hurler(squelette, part):
    """Pendant le rugissement : la tête se lève, le buste s'ouvre, et ça tremble."""
    if part <= RUGISSEMENT_PRISE or part >= 1.0:
        return
    force = math.sin(math.pi * (part - RUGISSEMENT_PRISE) / (1.0 - RUGISSEMENT_PRISE))
    tremble = RUGISSEMENT_TREMBLEMENT * math.sin(part * 60.0) * force
    for nom, angle in [(n, RUGISSEMENT_DOS) for n in DOS] + [(COU, RUGISSEMENT_COU), (TETE, RUGISSEMENT_TETE)]:
        os_pose = squelette.pose.bones[nom]
        extra = angle * force + (tremble if nom == TETE else 0.0)
        os_pose.rotation_quaternion = os_pose.rotation_quaternion @ Quaternion((1, 0, 0), math.radians(extra))


def retoucher(squelette, actions):
    """Retouche chaque geste du boss (`actions` : nom -> action Blender)."""
    scene = bpy.context.scene
    os_touches = set(BRAS["D"] + BRAS["G"] + DOS + (COU, TETE))
    for nom, action in actions.items():
        retouche = RETOUCHES.get(nom)
        se_lever = nom == SE_LEVER
        rugit = nom == RUGISSEMENT
        posture = nom not in GESTES_SANS_POSTURE
        if retouche is None and not se_lever and not rugit and not posture:
            continue
        squelette.animation_data.action = action
        if hasattr(squelette.animation_data, "action_slot") and action.slots:
            squelette.animation_data.action_slot = action.slots[0]
        debut, fin = (int(v) for v in action.frame_range)
        poses = {}
        for image in range(debut, fin + 1):
            scene.frame_set(image)
            if posture:
                _redresser(squelette)
                bpy.context.view_layer.update()
            part = (image - debut) / max(1, fin - debut)
            if rugit:
                _hurler(squelette, part)
                bpy.context.view_layer.update()
                if part < RUGISSEMENT_PRISE:
                    poids = part / RUGISSEMENT_PRISE
                elif part > RUGISSEMENT_LACHE:
                    poids = (1.0 - part) / (1.0 - RUGISSEMENT_LACHE)
                else:
                    poids = 1.0
                _poser_bras(squelette, "D", POMMEAU_DEVANT_LUI, poids)
                _poser_bras(squelette, "G", MAIN_GAUCHE_SUR_LE_POMMEAU, poids)
            elif se_lever:
                # Mains sur le pommeau jusqu'à la moitié, puis l'épée part sur le côté.
                if part < 0.5:
                    _poser_bras(squelette, "D", POMMEAU_ENTRE_LES_GENOUX, 1.0)
                    _poser_bras(squelette, "G", MAIN_GAUCHE_SUR_LA_DROITE, 1.0 - part * 2.0)
                else:
                    _poser_bras(squelette, "D", EPEE_SUR_LE_COTE, min(1.0, (part - 0.5) * 2.5))
            elif retouche is not None:
                droite, gauche, p0, p1 = retouche[:4]
                depart = retouche[4] if len(retouche) > 4 else 0.0
                if part < depart:
                    poids = 0.0
                else:
                    poids = p0 + (p1 - p0) * (part - depart) / max(0.001, 1.0 - depart)
                _poser_bras(squelette, "D", droite, poids)
                _poser_bras(squelette, "G", gauche, poids)
            poses[image] = {n: squelette.pose.bones[n].rotation_quaternion.copy() for n in os_touches}
        for image, rotations in poses.items():
            for n, q in rotations.items():
                os_pose = squelette.pose.bones[n]
                os_pose.rotation_quaternion = q
                os_pose.keyframe_insert("rotation_quaternion", frame=image)
        print("[boss] geste retouché :", nom)
    squelette.animation_data.action = None
