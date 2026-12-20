# cinematique_boss.py : les gestes du Chevalier du Néant pour son entrée,
# animés « à la main » (image clé par image clé), sur son trône.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python \
#       assets/modeles/scripts_blender/cinematique_boss.py -- . [dossier_des_photos]
#
# Il écrit `assets/modeles/monstres/chevalier_neant_cinematique.glb` : le
# squelette du boss et trois gestes, que le jeu ajoute au boss pendant la
# cinématique (`scenes/zones/chateau/gestes_de_la_cinematique.gd`) :
#   - assis-loop   assis au bord du trône, le dos droit, les deux mains sur le
#                  pommeau ; la pointe de l'épée est plantée devant lui ;
#   - se_lever     il arrache l'épée du sol d'un coup sec (image
#                  `IMAGE_ARRACHE`), pousse sur l'accoudoir, se lève et se
#                  tient droit, l'épée basse à sa droite ;
#   - debout-loop  debout, droit et immobile, l'épée basse sur le côté.
# Le modèle du boss (`chevalier_neant.glb`) ne change pas.
#
# LA MÉTHODE (comme un animateur). On ne tourne pas les os un par un : on
# pose des REPÈRES (des « empties ») là où doivent être le bassin, les
# chevilles et les poings, et Blender plie les bras et les jambes tout seul
# pour les atteindre (la « cinématique inverse », IK). Les chevilles ne
# bougent jamais : les pieds ne glissent pas. Les poings restent sur le
# pommeau tant que la pointe est plantée : l'épée ne bouge pas. Puis Blender
# « cuit » le tout en vraies images clés sur les os.
#
# L'ÉPÉE MESURE 1,96 m (×1,8 dans le jeu : 3,5 m). Assis, il ne peut pas la
# planter droite entre ses pieds : la pointe passerait sous le sol. Elle est
# donc plantée devant lui, penchée vers lui, et ses bras tendus tiennent le
# pommeau.
#
# LE TRÔNE (fichier `chateau.py`, fonction `trone`), ici à la taille du boss
# (les mesures du château divisées par 1,8). Le boss regarde vers -Y ; le
# milieu du trône est à `TRONE_Y` derrière ses pieds.
#
# Les nombres sont en mètres, dans le repère du boss (X : sa gauche, -Y :
# devant lui, Z : le haut). Le sol de l'estrade est à Z = 0.

import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

V = Vector
ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
RACINE = os.path.abspath(ARGUMENTS[0])
DOSSIER_PHOTOS = ARGUMENTS[1] if len(ARGUMENTS) > 1 else ""
SORTIE = os.path.join(RACINE, "assets", "modeles", "monstres", "chevalier_neant_cinematique.glb")
DOSSIER_TEMPORAIRE = os.path.join(os.environ.get("TEMP", "/tmp"), "boss_cinematique")

# On fabrique le boss exactement comme `creatures.py` (même squelette, même
# repos des os) : on le lance, en lui donnant ses arguments habituels.
sys.argv = ["blender", "--", "chevalier_neant",
            os.path.join(RACINE, "assets", "animations", "quaternius", "ual1_standard.glb"),
            os.path.join(RACINE, "assets", "animations", "quaternius", "ual2_standard.glb"),
            DOSSIER_TEMPORAIRE]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import creatures  # noqa: E402,F401  (fabrique le boss dans la scène)
from atelier import installer_le_studio  # noqa: E402

ECHELLE_DU_BOSS = 1.8
IMAGES_PAR_SECONDE = 30

# --- Le trône, à la taille du boss ------------------------------------------
TRONE_Y = 0.62                      # le milieu du trône, derrière ses pieds
COUSSIN_HAUT = 1.12 / ECHELLE_DU_BOSS
SIEGE = {"centre": (0.0, TRONE_Y, 0.5 / ECHELLE_DU_BOSS), "taille": (2.4, 1.6, 1.0)}
DOSSIER = {"centre": (0.0, TRONE_Y + 0.65 / ECHELLE_DU_BOSS, 3.0 / ECHELLE_DU_BOSS), "taille": (2.4, 0.4, 5.0)}
ACCOUDOIRS = [{"centre": (c * 1.25 / ECHELLE_DU_BOSS, TRONE_Y, 1.4 / ECHELLE_DU_BOSS), "taille": (0.35, 1.6, 0.8)}
              for c in (-1, 1)]
COUSSIN = {"centre": (0.0, TRONE_Y - 0.1 / ECHELLE_DU_BOSS, 1.06 / ECHELLE_DU_BOSS), "taille": (2.0, 1.4, 0.12)}
BLOCS_DU_TRONE = [("siège", SIEGE), ("dossier", DOSSIER), ("accoudoir droit", ACCOUDOIRS[0]),
                  ("accoudoir gauche", ACCOUDOIRS[1])]

# --- L'épée (voir `creatures.py`, `boss_epee`) -------------------------------
# Au repos (bras en croix), elle est dans le poing droit : son axe passe par
# POING, le long de -Y (vers la pointe). Le pommeau est à +0,33, la pointe à -1,63.
POING_DROIT_REPOS = V((-0.830, 0.0, 1.425))
POING_GAUCHE_REPOS = V((0.830, 0.0, 1.425))
LAME_REPOS = V((0.0, -1.0, 0.0))
POINTE = 1.63          # du poing à la pointe
DEUX_POINGS = 0.12     # la main gauche, au-dessus de la droite, vers le pommeau

# La pointe plantée devant lui (elle ne bouge pas tant que l'épée est plantée).
POINTE_PLANTEE = V((0.0, -1.50, 0.0))
# Les chevilles : elles ne bougent pas de toute la scène.
CHEVILLES = {"G": V((0.115, 0.036, 0.112)), "D": V((-0.115, 0.036, 0.112))}

# --- Les poses-clés ----------------------------------------------------------
# Une pose : le bassin (position de la tête de l'os DEF-hips, et son
# inclinaison en degrés : + vers l'avant), le dos (inclinaison de chaque
# vertèbre, du cou et de la tête), les deux poings (position, et la direction
# de la lame : `None` = le poing gauche lâche l'épée et pend le long du corps).
# Le poing droit est toujours sur l'épée.


def poing_sur_l_epee(hauteur):
    """Le poing droit sur la poignée, à `hauteur`, quand la pointe est plantée."""
    distance = math.sqrt(POINTE * POINTE - hauteur * hauteur)
    poing = POINTE_PLANTEE + V((0.0, distance, hauteur))
    return poing, (POINTE_PLANTEE - poing).normalized()


def pose(bassin, bassin_penche, dos, cou, tete, poing_d, lame, poing_g=None, souffle=0.0):
    return {"bassin": V(bassin), "bassin_penche": bassin_penche, "dos": dos, "cou": cou, "tete": tete,
            "poing_d": V(poing_d), "lame": V(lame).normalized(), "poing_g": poing_g, "souffle": souffle}


# Assis, les poings restent loin de la poitrine : le pommeau (33 cm
# au-dessus du poing, du côté du corps) ne doit pas entrer dedans.
ASSIS_POING, ASSIS_LAME = poing_sur_l_epee(1.05)
# Une fois l'épée arrachée : basse à sa droite, la pointe vers l'avant, au-
# dessus du sol. (Pas vers l'arrière : derrière lui, il y a le trône.)
PORTE_POING = V((-0.33, -0.02, 0.92))
PORTE_LAME = V((-0.2, -0.85, -0.45))
MAIN_GAUCHE_LIBRE = (V((0.30, 0.02, 0.86)), V((0.15, -0.15, -1.0)))
# La main gauche pousse sur l'accoudoir gauche pour l'aider à se lever.
ACCOUDOIR_GAUCHE_HAUT = 1.8 / ECHELLE_DU_BOSS
MAIN_SUR_L_ACCOUDOIR = (V((0.66, TRONE_Y - 0.30, ACCOUDOIR_GAUCHE_HAUT + 0.06)), V((0.0, -1.0, -0.35)))

BASSIN_ASSIS = (0.0, TRONE_Y - 0.17, COUSSIN_HAUT + 0.10)
POSES = {
    "assis": pose(BASSIN_ASSIS, -4, 6, -5, -11, ASSIS_POING, ASSIS_LAME, "epee"),
    "assis_inspire": pose(BASSIN_ASSIS, -4, 4.5, -5, -12, ASSIS_POING, ASSIS_LAME, "epee", souffle=1.0),
    # Il arrache l'épée du sol d'un coup sec, encore assis ; sa main gauche
    # va se poser sur l'accoudoir.
    "arrache": pose(BASSIN_ASSIS, -4, 2, -5, -10, (-0.30, -0.12, 1.06), (-0.2, -0.9, -0.22),
                    MAIN_SUR_L_ACCOUDOIR),
    # Il pousse sur l'accoudoir : le buste part en avant.
    "penche": pose((0.0, TRONE_Y - 0.24, COUSSIN_HAUT + 0.16), 3, 7, -3, -12, (-0.32, -0.10, 0.98),
                   (-0.2, -0.9, -0.3), MAIN_SUR_L_ACCOUDOIR),
    # Il décolle du siège : le bassin monte et avance au-dessus des pieds.
    "decolle": pose((0.0, 0.24, 0.80), 10, 4, -3, -10, (-0.33, -0.12, 0.95), (-0.2, -0.9, -0.38),
                    (V((0.68, TRONE_Y - 0.40, ACCOUDOIR_GAUCHE_HAUT + 0.07)), V((0.0, -1.0, -0.4)))),
    # Presque debout : la main gauche lâche l'accoudoir.
    "monte": pose((0.0, 0.10, 0.88), 4, 1, -4, -8, (-0.33, -0.06, 0.93), PORTE_LAME, MAIN_GAUCHE_LIBRE),
    # Debout, droit, le menton levé : il en impose.
    "porte": pose((0.0, 0.05, 0.915), -2, -5, -2, -5, PORTE_POING, PORTE_LAME, MAIN_GAUCHE_LIBRE),
    "porte_inspire": pose((0.0, 0.05, 0.917), -2, -6, -2, -6, PORTE_POING, PORTE_LAME, MAIN_GAUCHE_LIBRE,
                          souffle=1.0),
}

# Les gestes : (nom, [(image, pose)]). Dans « se_lever », la pointe quitte le
# sol à l'image IMAGE_ARRACHE (le jeu y lance l'onde de choc).
IMAGE_ARRACHE = 8
GESTES = [
    ("assis-loop", [(0, "assis"), (45, "assis_inspire"), (90, "assis")]),
    ("se_lever", [(0, "assis"), (6, "assis"), (14, "arrache"), (28, "penche"), (44, "decolle"),
                  (58, "monte"), (70, "porte"), (84, "porte")]),
    ("debout-loop", [(0, "porte"), (50, "porte_inspire"), (100, "porte")]),
]
# La marche lente (pour descendre de l'estrade) : le geste « marche_lente »
# du boss, dont seul le bras droit change : il porte l'épée comme dans
# « porte », attachée à son buste.
MARCHE = "marche_lente-loop"
IMAGE_DE_LA_MARCHE = 2000

# --- Le squelette ------------------------------------------------------------

squelette = bpy.data.objects["Rig"]
OS_DOS = ("DEF-spine.001", "DEF-spine.002", "DEF-spine.003")
JAMBES = {"G": ("DEF-thigh.L", "DEF-shin.L", "DEF-foot.L"), "D": ("DEF-thigh.R", "DEF-shin.R", "DEF-foot.R")}
BRAS = {"G": ("DEF-upper_arm.L", "DEF-forearm.L", "DEF-hand.L"), "D": ("DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R")}
DOIGTS = [n for n in squelette.data.bones.keys() if n.startswith(("DEF-f_", "DEF-thumb")) and n.endswith(".R")]


def repos(nom):
    return squelette.data.bones[nom].matrix_local.copy()


def repere(nom, forme='PLAIN_AXES'):
    vide = bpy.data.objects.new(nom, None)
    vide.empty_display_type = forme
    vide.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(vide)
    vide.rotation_mode = 'QUATERNION'
    return vide


def base(a, b):
    """Une base orthonormée : premier axe `a`, second axe `b` redressé."""
    a = a.normalized()
    b = (b - a * b.dot(a)).normalized()
    return Matrix((a, b, a.cross(b))).transposed()


def orientation_du_poing(cote, lame, avant_bras):
    """La rotation (dans le monde) de l'os de la main pour que l'épée tenue
    pointe vers `lame`, la main dans le prolongement de `avant_bras`."""
    main = repos(BRAS[cote][2])
    sens_de_l_os = (main.to_3x3() @ V((0, 1, 0))).normalized()
    avant = base(LAME_REPOS, sens_de_l_os)
    apres = base(lame, avant_bras)
    return (apres @ avant.transposed() @ main.to_3x3()).to_quaternion()


# Les repères que le squelette suit.
BASSIN = repere("Bassin")
CHEVILLE = {c: repere("Cheville" + c) for c in "GD"}
GENOU = {c: repere("Genou" + c) for c in "GD"}
POING = {c: repere("Poing" + c) for c in "GD"}
COUDE = {c: repere("Coude" + c) for c in "GD"}
PIED_A_PLAT = {c: repere("PiedAPlat" + c) for c in "GD"}

for os_pose in squelette.pose.bones:
    os_pose.rotation_mode = 'QUATERNION'
    os_pose.matrix_basis = Matrix.Identity(4)
    for contrainte in list(os_pose.constraints):
        os_pose.constraints.remove(contrainte)

# Le bassin suit son repère (position et orientation).
hanches = squelette.pose.bones["DEF-hips"]
copie = hanches.constraints.new('COPY_TRANSFORMS')
copie.target = BASSIN
for c in "GD":
    cuisse, tibia, pied = (squelette.pose.bones[n] for n in JAMBES[c])
    ik = tibia.constraints.new('IK')
    ik.target, ik.pole_target, ik.chain_count = CHEVILLE[c], GENOU[c], 2
    CHEVILLE[c].location = CHEVILLES[c]
    GENOU[c].location = CHEVILLES[c] + V((0.06 if c == "G" else -0.06, -0.9, 0.45))
    # Le pied reste à plat, comme au repos.
    PIED_A_PLAT[c].rotation_quaternion = repos(JAMBES[c][2]).to_quaternion()
    a_plat = pied.constraints.new('COPY_ROTATION')
    a_plat.target = PIED_A_PLAT[c]
    bras, avant_bras, main = (squelette.pose.bones[n] for n in BRAS[c])
    ik = avant_bras.constraints.new('IK')
    ik.target, ik.pole_target, ik.chain_count = POING[c], COUDE[c], 2
    oriente = main.constraints.new('COPY_ROTATION')
    oriente.target = POING[c]

# Le poing : la tête de l'os de la main est au poignet, le poing un peu plus
# loin, sur l'axe de l'épée. On place donc le repère au poignet voulu.
DU_POIGNET_AU_POING = {c: repos(BRAS[c][2]).inverted() @ (POING_DROIT_REPOS if c == "D" else POING_GAUCHE_REPOS)
                       for c in "GD"}


def poser_le_poing(c, poing, lame, image):
    epaule = squelette.pose.bones[BRAS[c][0]].head
    rotation = orientation_du_poing(c, lame, (poing - epaule).normalized())
    main_repos = repos(BRAS[c][2])
    # La rotation de la main, depuis son repos, appliquée au décalage poignet -> poing.
    tourne = rotation.to_matrix() @ main_repos.to_3x3().inverted()
    decalage = tourne @ (main_repos.to_3x3() @ DU_POIGNET_AU_POING[c])
    POING[c].location = poing - decalage
    POING[c].rotation_quaternion = rotation
    POING[c].keyframe_insert("location", frame=image)
    POING[c].keyframe_insert("rotation_quaternion", frame=image)
    dehors = 1.0 if c == "G" else -1.0
    COUDE[c].location = epaule + V((dehors * 0.7, 0.55, -0.35))
    COUDE[c].keyframe_insert("location", frame=image)


def poser(nom_de_la_pose, image):
    p = POSES[nom_de_la_pose]
    scene = bpy.context.scene
    scene.frame_set(image)
    # Le bassin : sa position, et son inclinaison autour de l'axe X.
    hanche_repos = repos("DEF-hips")
    m = Matrix.Rotation(math.radians(p["bassin_penche"]), 4, 'X') @ Matrix.Translation(-hanche_repos.translation) \
        @ hanche_repos
    m.translation = p["bassin"]
    BASSIN.location = m.translation
    BASSIN.rotation_quaternion = m.to_quaternion()
    BASSIN.keyframe_insert("location", frame=image)
    BASSIN.keyframe_insert("rotation_quaternion", frame=image)
    # Le dos, le cou, la tête : inclinés autour de leur axe X (+ = vers l'avant).
    for nom, angle in [(n, p["dos"]) for n in OS_DOS] + [("DEF-neck", p["cou"]), ("DEF-head", p["tete"])]:
        os_pose = squelette.pose.bones[nom]
        os_pose.rotation_quaternion = Quaternion((1, 0, 0), math.radians(angle))
        os_pose.keyframe_insert("rotation_quaternion", frame=image)
    # Le souffle : la poitrine se soulève un peu, les épaules s'ouvrent.
    for nom, angle in (("DEF-shoulder.L", 2.5), ("DEF-shoulder.R", 2.5)):
        os_pose = squelette.pose.bones[nom]
        os_pose.rotation_quaternion = Quaternion((0, 0, 1), math.radians(angle * p["souffle"] * (1 if nom.endswith("L") else -1)))
        os_pose.keyframe_insert("rotation_quaternion", frame=image)
    bpy.context.view_layer.update()
    poser_le_poing("D", p["poing_d"], p["lame"], image)
    if p["poing_g"] == "epee":
        poser_le_poing("G", p["poing_d"] - p["lame"] * DEUX_POINGS, p["lame"], image)
    else:
        poser_le_poing("G", p["poing_g"][0], p["poing_g"][1].normalized(), image)


def poings_fermes():
    """Les doigts serrés, pris dans le geste « repos » (la main droite tient
    l'épée), recopiés en miroir sur la main gauche."""
    action = bpy.data.actions["repos-loop"]
    squelette.animation_data.action = action
    if hasattr(squelette.animation_data, "action_slot") and action.slots:
        squelette.animation_data.action_slot = action.slots[0]
    bpy.context.scene.frame_set(0)
    serres = {n: squelette.pose.bones[n].rotation_quaternion.copy() for n in DOIGTS}
    squelette.animation_data.action = None
    for nom, q in serres.items():
        squelette.pose.bones[nom].rotation_quaternion = q
        miroir = squelette.pose.bones[nom[:-2] + ".L"]
        miroir.rotation_quaternion = Quaternion((q.w, q.x, -q.y, -q.z))
    return list(serres.keys()) + [n[:-2] + ".L" for n in serres]


def regler_les_poles():
    """Choisit, pour chaque chaîne IK, l'angle du pôle qui plie le genou vers
    l'avant et le coude vers l'arrière (Blender a besoin de ce réglage)."""
    poser("assis", 0)
    for chaines, vers_de_base in ((JAMBES, V((0, -1, 0))), (BRAS, V((0.6, 0.2, -1.0)))):
        for c in "GD":
            vers = V((vers_de_base.x * (1 if c == "G" else -1), vers_de_base.y, vers_de_base.z))
            milieu = squelette.pose.bones[chaines[c][1]]
            ik = milieu.constraints[0]
            meilleur, meilleur_score = 0.0, -2.0
            for degres in range(-180, 180, 15):
                ik.pole_angle = math.radians(degres)
                bpy.context.view_layer.update()
                haut = squelette.pose.bones[chaines[c][0]]
                articulation = milieu.head
                ligne = (milieu.tail - haut.head)
                pli = articulation - haut.head
                pli = (pli - ligne.normalized() * pli.dot(ligne.normalized()))
                score = pli.normalized().dot(vers.normalized()) if pli.length > 1e-5 else -1.0
                # La main ou la cheville doit vraiment atteindre son repère.
                if score > meilleur_score:
                    meilleur, meilleur_score = degres, score
            ik.pole_angle = math.radians(meilleur)
            print("[cinematique] pôle %s %s : %d°" % (chaines[c][1], c, meilleur))


# --- Fabrication -------------------------------------------------------------

def fabriquer():
    scene = bpy.context.scene
    scene.render.fps = IMAGES_PAR_SECONDE
    doigts = poings_fermes()
    regler_les_poles()
    for vide in [BASSIN] + list(POING.values()) + list(COUDE.values()):
        vide.animation_data_clear()
    squelette.animation_data_clear()
    gestes = {}
    debut = 0
    for nom, cles in GESTES:
        for image, nom_de_pose in cles:
            poser(nom_de_pose, debut + image)
        fin = debut + cles[-1][0]
        gestes[nom] = (debut, fin)
        debut = fin + 20
    # Des courbes douces : chaque pose s'installe et repart en souplesse.
    for objet in [squelette, BASSIN] + list(POING.values()) + list(COUDE.values()):
        if objet.animation_data and objet.animation_data.action:
            for courbe in _courbes(objet.animation_data.action):
                for cle in courbe.keyframe_points:
                    cle.interpolation = 'BEZIER'
                    cle.easing = 'AUTO'
                    cle.handle_left_type = cle.handle_right_type = 'AUTO_CLAMPED'
    return gestes, doigts


def _courbes(action):
    if hasattr(action, "fcurves") and len(action.fcurves):
        return list(action.fcurves)
    courbes = []
    for couche in getattr(action, "layers", []):
        for bande in couche.strips:
            for sac in bande.channelbags:
                courbes.extend(sac.fcurves)
    return courbes


def preparer_la_marche():
    """La tenue de l'épée, attachée au buste : on la mesure dans « porte »,
    puis on la pose sur chaque image de la marche lente."""
    scene = bpy.context.scene
    debut_porte = [g for g in GESTES if g[0] == "debout-loop"][0]
    poser("porte", IMAGE_DE_LA_MARCHE - 10)
    scene.frame_set(IMAGE_DE_LA_MARCHE - 10)
    bpy.context.view_layer.update()
    buste = squelette.pose.bones["DEF-spine.003"].matrix.copy()
    poing_local = buste.inverted() @ POSES["porte"]["poing_d"]
    # En marchant, le buste se penche : l'épée est tenue un peu plus à
    # l'horizontale, pour que la pointe ne touche jamais le sol.
    lame_locale = buste.to_3x3().inverted() @ V((-0.2, -0.9, -0.18)).normalized()
    source = bpy.data.actions[MARCHE]
    longueur = int(source.frame_range[1] - source.frame_range[0])
    return source, longueur, poing_local, lame_locale, debut_porte


def capturer_la_marche(source, longueur, poing_local, lame_locale):
    """Joue la marche lente (jambes, dos, bras gauche du geste d'origine) et
    garde le bras droit sur sa tenue. Rend la pose de chaque image."""
    scene = bpy.context.scene
    # Le bassin, les jambes et le bras gauche suivent le geste, pas les repères.
    for nom in ["DEF-hips"] + [JAMBES[c][1] for c in "GD"] + [JAMBES[c][2] for c in "GD"] + list(BRAS["G"]):
        for contrainte in squelette.pose.bones[nom].constraints:
            contrainte.mute = True
    debut = int(source.frame_range[0])
    poses = []
    for image in range(longueur + 1):
        squelette.animation_data.action = source
        if hasattr(squelette.animation_data, "action_slot") and source.slots:
            squelette.animation_data.action_slot = source.slots[0]
        scene.frame_set(debut + image)
        bpy.context.view_layer.update()
        buste = squelette.pose.bones["DEF-spine.003"].matrix
        poser_le_poing("D", buste @ poing_local, buste.to_3x3() @ lame_locale, debut + image)
        scene.frame_set(debut + image)
        bpy.context.view_layer.update()
        poses.append({os_pose.name: os_pose.matrix.copy() for os_pose in squelette.pose.bones})
    squelette.animation_data.action = None
    return poses


def _epee_plantee(nom, image):
    return nom == "assis-loop" or (nom == "se_lever" and image <= 6)


def _garder_la_pointe_plantee():
    """Entre deux poses-clés, les poings glissent en ligne droite : la pointe
    de l'épée s'enfoncerait dans le sol ou s'en décollerait. On remet donc
    les poings, à chaque image, à la bonne distance de la pointe plantée."""
    poignet = POING["D"].location.copy()
    rotation = POING["D"].rotation_quaternion.to_matrix()
    main_repos = repos(BRAS["D"][2]).to_3x3()
    poing = poignet + rotation @ main_repos.inverted() @ (main_repos @ DU_POIGNET_AU_POING["D"])
    vers_le_poing = (poing - POINTE_PLANTEE).normalized()
    poing = POINTE_PLANTEE + vers_le_poing * POINTE
    lame = -vers_le_poing
    image = bpy.context.scene.frame_current
    poser_le_poing("D", poing, lame, image)
    poser_le_poing("G", poing - lame * DEUX_POINGS, lame, image)
    bpy.context.view_layer.update()


def cuire(gestes, doigts):
    """Transforme les repères en vraies images clés sur chaque os."""
    scene = bpy.context.scene
    actions = {}
    source, longueur, poing_local, lame_locale, _ = preparer_la_marche()
    for nom, (debut, fin) in gestes.items():
        poses = []
        for image in range(debut, fin + 1):
            scene.frame_set(image)
            bpy.context.view_layer.update()
            if _epee_plantee(nom, image - debut):
                _garder_la_pointe_plantee()
            poses.append({os_pose.name: os_pose.matrix.copy() for os_pose in squelette.pose.bones})
        actions[nom] = poses
    actions[MARCHE] = capturer_la_marche(source, longueur, poing_local, lame_locale)
    # On enlève les contraintes et les repères : on garde les poses calculées.
    for os_pose in squelette.pose.bones:
        for contrainte in list(os_pose.constraints):
            os_pose.constraints.remove(contrainte)
    squelette.animation_data_clear()
    squelette.animation_data_create()
    # Le geste d'origine garde son nom jusqu'ici : on le renomme pour laisser
    # la place au nouveau.
    resultats = {}
    for nom in actions:
        # Un ancien geste du même nom (celui du boss) : on lui laisse sa place.
        if nom in bpy.data.actions:
            bpy.data.actions[nom].name = nom + "_origine"
    for nom, poses in actions.items():
        action = bpy.data.actions.new(nom)
        squelette.animation_data.action = action
        precedentes = {}
        for image, pose_image in enumerate(poses):
            for os_pose in squelette.pose.bones:
                os_pose.matrix = pose_image[os_pose.name]
                bpy.context.view_layer.update()
            for os_pose in squelette.pose.bones:
                q = os_pose.rotation_quaternion.copy()
                if os_pose.name in precedentes and q.dot(precedentes[os_pose.name]) < 0:
                    q.negate()
                precedentes[os_pose.name] = q
                os_pose.rotation_quaternion = q
                os_pose.keyframe_insert("rotation_quaternion", frame=image)
                if os_pose.name in ("DEF-hips", "root"):
                    os_pose.keyframe_insert("location", frame=image)
        resultats[nom] = action
        print("[cinematique] geste « %s » : %d images" % (nom, len(poses)))
    return resultats


# --- Vérifications -----------------------------------------------------------

def _dans_le_bloc(point, bloc):
    c, t = V(bloc["centre"]), V(bloc["taille"]) / ECHELLE_DU_BOSS * 0.5
    d = point - c
    profondeurs = [t[i] - abs(d[i]) for i in range(3)]
    return min(profondeurs)


def verifier(actions):
    """Pour chaque image : la lame entre-t-elle dans le sol ou le trône ? Le
    corps (son maillage déformé) entre-t-il dans le trône ?"""
    scene = bpy.context.scene
    corps = [bpy.data.objects[n] for n in ("Corps", "Equipement")]
    # La cape est du tissu (le jeu la fait flotter, `cape.gd`) : on ne la compte pas.
    sommets_de_la_cape = {}
    for objet in corps:
        groupes = {g.index: g.name for g in objet.vertex_groups}
        sommets_de_la_cape[objet.name] = {
            v.index for v in objet.data.vertices
            if v.groups and groupes[max(v.groups, key=lambda g: g.weight).group].startswith("Cape")}
    main_repos = repos("DEF-hand.R")
    pire = {}
    for nom, action in actions.items():
        squelette.animation_data.action = action
        if hasattr(squelette.animation_data, "action_slot") and action.slots:
            squelette.animation_data.action_slot = action.slots[0]
        debut, fin = (int(v) for v in action.frame_range)
        for image in range(debut, fin + 1, 2):
            scene.frame_set(image)
            main = squelette.pose.bones["DEF-hand.R"].matrix @ main_repos.inverted()
            for i in range(41):
                s = 0.33 - (0.33 + POINTE) * i / 40.0
                point = main @ (POING_DROIT_REPOS - LAME_REPOS * s)
                _noter(pire, nom, "épée dans le sol", -point.z, image)
                for nom_bloc, bloc in BLOCS_DU_TRONE:
                    _noter(pire, nom, "épée dans le " + nom_bloc, _dans_le_bloc(point, bloc), image)
            depsgraph = bpy.context.evaluated_depsgraph_get()
            for objet in corps:
                evalue = objet.evaluated_get(depsgraph)
                maillage = evalue.to_mesh()
                for numero in range(0, len(maillage.vertices), 7):
                    if numero in sommets_de_la_cape[objet.name]:
                        continue
                    sommet = maillage.vertices[numero]
                    p = objet.matrix_world @ sommet.co
                    for nom_bloc, bloc in BLOCS_DU_TRONE[1:]:
                        _noter(pire, nom, "corps dans le " + nom_bloc, _dans_le_bloc(p, bloc), image)
                    # Le siège : il est assis DESSUS (on tolère l'armure qui s'enfonce dans le coussin).
                    _noter(pire, nom, "corps dans le siège", _dans_le_bloc(p, SIEGE) - 0.03, image)
                    _noter(pire, nom, "corps dans le sol", -p.z - 0.01, image)
                evalue.to_mesh_clear()
    print("[cinematique] VÉRIFICATION (profondeur en cm, à la taille du jeu ; ≤ 0 = rien ne traverse) :")
    for (nom, quoi), (profondeur, image) in sorted(pire.items()):
        print("[cinematique]   %-12s %-28s %6.1f cm (image %d)" % (nom, quoi, profondeur * 100 * ECHELLE_DU_BOSS, image))
    return pire


def _noter(pire, nom, quoi, profondeur, image):
    cle = (nom, quoi)
    if cle not in pire or profondeur > pire[cle][0]:
        pire[cle] = (profondeur, image)


# --- Photos ------------------------------------------------------------------

def trone_visible():
    materiau = bpy.data.materials.new("Trone")
    materiau.use_nodes = True
    materiau.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.08, 0.08, 0.09, 1)
    for _nom, bloc in BLOCS_DU_TRONE + [("coussin", COUSSIN)]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=bloc["centre"])
        cube = bpy.context.active_object
        cube.scale = V(bloc["taille"]) / ECHELLE_DU_BOSS
        cube.data.materials.append(materiau)


def photographier(actions, dossier):
    camera = installer_le_studio()
    bpy.context.scene.render.resolution_x = 900
    bpy.context.scene.render.resolution_y = 900
    trone_visible()
    vues = [("assis_face", "assis-loop", 0, -25), ("assis_cote", "assis-loop", 0, 70),
            ("se_lever_arrache", "se_lever", 14, -25), ("se_lever_penche", "se_lever", 28, 60),
            ("se_lever_decolle", "se_lever", 44, 60), ("se_lever_debout", "se_lever", 84, -25),
            ("debout_face", "debout-loop", 0, -25), ("debout_cote", "debout-loop", 0, 70),
            ("marche_cote", MARCHE, 8, 70)]
    os.makedirs(dossier, exist_ok=True)
    for nom, geste, image, angle in vues:
        action = actions[geste]
        squelette.animation_data.action = action
        if hasattr(squelette.animation_data, "action_slot") and action.slots:
            squelette.animation_data.action_slot = action.slots[0]
        bpy.context.scene.frame_set(image)
        a = math.radians(angle)
        cible = V((0, -0.2, 0.9))
        camera.location = V((math.sin(a) * 4.0, -math.cos(a) * 4.0, 0.55))
        camera.rotation_euler = (cible - camera.location).to_track_quat('-Z', 'Y').to_euler()
        bpy.context.scene.render.filepath = os.path.join(dossier, nom + ".png")
        bpy.ops.render.render(write_still=True)


def exporter(actions):
    for action in list(bpy.data.actions):
        if action not in actions.values():
            bpy.data.actions.remove(action)
    squelette.animation_data.action = None
    bpy.ops.object.select_all(action='DESELECT')
    squelette.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True,
        export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=True,
        export_anim_single_armature=True, export_frame_range=False, export_optimize_animation_size=True)
    print("[cinematique] écrit :", SORTIE)


gestes, doigts = fabriquer()
actions = cuire(gestes, doigts)
verifier(actions)
if DOSSIER_PHOTOS:
    photographier(actions, DOSSIER_PHOTOS)
exporter(actions)
