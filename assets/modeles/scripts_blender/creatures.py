# creatures.py : fabrique les créatures du néant, avec leurs gestes.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/creatures.py -- \
#       assets/animations/quaternius/ual1_standard.glb \
#       assets/animations/quaternius/ual2_standard.glb \
#       assets/modeles/monstres
#
# (Un quatrième dossier, en plus, reçoit des photos d'aperçu.)
#
# La méthode est celle du chevalier (voir `atelier.py`) : le mannequin du
# pack sert de corps, et on pose dessus des pièces accrochées chacune à un os.
# En plus, chaque créature emporte ses gestes dans son fichier .glb, avec les
# noms que le jeu attend : repos, marche, preparation, attaque, touche,
# etourdi, mort, apparition (voir scenes/ennemis/creature.gd).

import os
import sys

import bpy

# Pour que Blender trouve `atelier.py`, rangé à côté de ce fichier.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from atelier import (PIECES, accrocher, boite, colorier_le_corps, copier_un_geste, coque,
                     exporter, gauche_et_droite, ouvrir_le_pack, ouvrir_un_modele_de_gestes,
                     photographier, profil, reunir, tube)

ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
PACK_1 = ARGUMENTS[0]
PACK_2 = ARGUMENTS[1]
DOSSIER_SORTIE = ARGUMENTS[2]
DOSSIER_APERCUS = ARGUMENTS[3] if len(ARGUMENTS) > 3 else ""


def corne(os_, points, rayon, materiau):
    """Une corne ou une griffe courbe : des tubes de plus en plus fins, bout à bout."""
    nombre = len(points) - 1
    for i in range(nombre):
        tube(os_, points[i], points[i + 1], rayon * (nombre - i) / nombre,
             rayon * (nombre - i - 1) / nombre, materiau, cotes=8, lisse=True)


# --- Le Rôdeur -------------------------------------------------------------
# Une goule maigre sortie d'un portail : masque de crâne à cornes, haillons,
# côtes apparentes, longues griffes, éclats de cristal sombre dans le dos.

def rodeur_tete():
    tete = "DEF-head"
    coque(tete, (0, 0.012, 1.715), (0.108, 0.128, 0.118), "Os")
    # Le museau du crâne, la mâchoire et les dents.
    boite(tete, (0, -0.120, 1.668), (0.104, 0.150, 0.086), "Os", biseau=0.022,
          tourne=(-10, 0, 0), effile=(0.6, 0.8))
    boite(tete, (0, -0.196, 1.672), (0.034, 0.012, 0.040), "Noir", biseau=0.004,
          tourne=(-10, 0, 0), effile=(0.3, 1.0))
    # Les pommettes, de chaque côté.
    boite(tete, (0.078, -0.060, 1.672), (0.034, 0.090, 0.040), "OsSombre", biseau=0.012)
    boite(tete, (-0.078, -0.060, 1.672), (0.034, 0.090, 0.040), "OsSombre", biseau=0.012)
    boite(tete, (0, -0.105, 1.606), (0.092, 0.130, 0.028), "OsSombre", biseau=0.010,
          tourne=(6, 0, 0))
    for x in (-0.040, -0.016, 0.016, 0.040):
        tube(tete, (x, -0.185, 1.640), (x, -0.188, 1.598), 0.009, 0.0, "Os", cotes=6)
    def cote(c, suffixe):
        # L'orbite, noire, et la lueur au fond.
        boite(tete, (c * 0.046, -0.098, 1.722), (0.046, 0.030, 0.036), "Noir", biseau=0.008,
              tourne=(0, c * 12, 0))
        boite(tete, (c * 0.046, -0.112, 1.720), (0.014, 0.008, 0.014), "Braise", biseau=0.003)
        corne(tete, [(c * 0.075, 0.010, 1.790), (c * 0.140, 0.060, 1.860),
                     (c * 0.170, 0.150, 1.930), (c * 0.160, 0.250, 1.975),
                     (c * 0.135, 0.330, 1.985)], 0.034, "OsSombre")
    gauche_et_droite(cote)


def rodeur_torse():
    haut, milieu, bas, bassin = "DEF-spine.003", "DEF-spine.002", "DEF-spine.001", "DEF-hips"
    # Le col de haillons sur les épaules.
    profil(haut, [((0, 0.030, 1.385), 0.235, 0.172), ((0, 0.030, 1.465), 0.205, 0.160),
                  ((0, 0.022, 1.535), 0.125, 0.128)], "Haillons", cotes=18)
    boite(haut, (0.050, -0.158, 1.300), (0.170, 0.014, 0.200), "Haillons", biseau=0.004,
          tourne=(-4, 0, 7))
    # Les côtes apparentes et le sternum.
    for z in (1.140, 1.195, 1.250):
        profil(milieu, [((0, 0.002, z), 0.160, 0.136), ((0, 0.002, z + 0.022), 0.162, 0.138)],
               "Os", cotes=18)
    boite(milieu, (0, -0.138, 1.210), (0.030, 0.018, 0.170), "Os", biseau=0.006)
    # Les lambeaux de cape dans le dos, de longueurs différentes.
    boite(milieu, (-0.085, 0.150, 1.200), (0.130, 0.014, 0.340), "Haillons", biseau=0.004,
          tourne=(5, 0, -3))
    boite(milieu, (0.070, 0.156, 1.220), (0.150, 0.014, 0.320), "HaillonsClairs", biseau=0.004,
          tourne=(6, 0, 4))
    # Les éclats de cristal le long de la colonne.
    corne(haut, [(0, 0.150, 1.440), (0, 0.250, 1.520), (0, 0.330, 1.630)], 0.040, "Cristal")
    corne(haut, [(0, 0.150, 1.320), (0, 0.270, 1.380), (0, 0.380, 1.470)], 0.046, "Cristal")
    corne(milieu, [(0, 0.150, 1.190), (0, 0.260, 1.220), (0, 0.360, 1.280)], 0.040, "Cristal")
    corne(bas, [(0, 0.140, 1.070), (0, 0.230, 1.080), (0, 0.300, 1.110)], 0.032, "Cristal")
    # La corde à la taille et le pagne en lambeaux.
    profil(bassin, [((0, 0.006, 0.995), 0.176, 0.152), ((0, 0.006, 1.030), 0.174, 0.150)],
           "Corde", cotes=18)
    boite(bassin, (0.010, -0.150, 0.870), (0.170, 0.014, 0.260), "Haillons", biseau=0.004,
          tourne=(3, 0, 2))
    boite(bassin, (-0.060, -0.158, 0.880), (0.090, 0.012, 0.230), "HaillonsClairs", biseau=0.004,
          tourne=(3, 0, -6))
    boite(bassin, (0.030, 0.158, 0.860), (0.200, 0.014, 0.280), "Haillons", biseau=0.004,
          tourne=(-3, 0, -2))
    boite(bassin, (0.180, 0.010, 0.900), (0.014, 0.150, 0.190), "HaillonsClairs", biseau=0.004)
    boite(bassin, (-0.180, 0.010, 0.915), (0.014, 0.140, 0.160), "Haillons", biseau=0.004)


def rodeur_bras():
    def cote(c, suffixe):
        bras, avant_bras, main = "DEF-upper_arm" + suffixe, "DEF-forearm" + suffixe, "DEF-hand" + suffixe
        y, z = 0.070, 1.441
        # Une plaque d'os sur l'épaule, avec sa pointe.
        coque(bras, (c * 0.235, y, 1.455), (0.105, 0.098, 0.082), "OsSombre", coupe_sous=-0.010)
        corne(bras, [(c * 0.235, y, 1.520), (c * 0.300, y + 0.020, 1.600),
                     (c * 0.345, y + 0.050, 1.690)], 0.036, "Os")
        # Des bandelettes sur l'avant-bras, et une lame d'os vers le coude.
        profil(avant_bras, [((c * 0.520, y, z), 0.056, 0.056), ((c * 0.620, y, z), 0.052, 0.050),
                            ((c * 0.715, y, z), 0.044, 0.040)], "HaillonsClairs", axe='X', cotes=12)
        corne(avant_bras, [(c * 0.560, y + 0.050, z), (c * 0.490, y + 0.110, z),
                           (c * 0.410, y + 0.190, z + 0.020)], 0.030, "Os")
        # Les griffes : quatre longues, une pour le pouce.
        for y_doigt, longueur in ((0.020, 0.150), (0.052, 0.175), (0.084, 0.165), (0.114, 0.135)):
            corne(main, [(c * 0.850, y_doigt, z + 0.004), (c * (0.850 + longueur * 0.6), y_doigt, z - 0.012),
                         (c * (0.850 + longueur), y_doigt, z - 0.050)], 0.015, "Noir")
        corne(main, [(c * 0.790, -0.010, z - 0.010), (c * 0.840, -0.060, z - 0.030),
                     (c * 0.880, -0.090, z - 0.070)], 0.014, "Noir")
    gauche_et_droite(cote)


def rodeur_jambes():
    def cote(c, suffixe):
        cuisse, tibia, orteils = "DEF-thigh" + suffixe, "DEF-shin" + suffixe, "DEF-toe" + suffixe
        x = c * 0.089
        # Un anneau de fer rouillé à la cuisse, des bandelettes au tibia.
        profil(cuisse, [((x, 0.000, 0.690), 0.090, 0.098), ((x, 0.000, 0.725), 0.092, 0.100)],
               "Rouille", cotes=12)
        profil(tibia, [((x, 0.034, 0.140), 0.052, 0.058), ((x, 0.024, 0.320), 0.064, 0.070),
                       ((x, 0.010, 0.440), 0.062, 0.066)], "HaillonsClairs", cotes=12)
        # Une pointe d'os au genou, des griffes aux pieds.
        corne(tibia, [(x, -0.060, 0.525), (x, -0.130, 0.560), (x, -0.185, 0.620)], 0.034, "Os")
        for dx in (-0.034, 0.0, 0.034):
            corne(orteils, [(x + dx, -0.200, 0.036), (x + dx * 1.3, -0.275, 0.034),
                            (x + dx * 1.5, -0.335, 0.006)], 0.018, "Noir")
    gauche_et_droite(cote)


def faire_le_rodeur(corps):
    colorier_le_corps(corps, ["Chair", "ChairSombre"],
                      lambda nom_de_l_os, est_une_articulation:
                      "ChairSombre" if est_une_articulation else "Chair")
    rodeur_tete()
    rodeur_torse()
    rodeur_bras()
    rodeur_jambes()


# Les gestes : (nom dans le jeu, pack, geste du pack, première image, dernière image).
# Un nom qui finit par « -loop » tourne en boucle dans Godot.
# Le pack compte 24 images par seconde.
GESTES_RODEUR = [
    ("repos-loop", 2, "Zombie_Idle_Loop", 0, 32),
    ("marche-loop", 1, "Jog_Fwd_Loop", 0, 22),
    # Le coup de griffe est coupé en deux : il arme (0,5 s), puis il frappe.
    ("preparation", 2, "Zombie_Scratch", 0, 12),
    ("attaque", 2, "Zombie_Scratch", 12, 43),
    ("touche", 1, "Hit_Chest", 0, 8),
    ("etourdi-loop", 2, "Idle_Shield_Break", 0, 25),
    ("mort", 1, "Death01", 0, 57),
    ("apparition", 2, "Zombie_Walk_Fwd_Loop", 0, 17),
]

VUES_RODEUR = [
    ("01_pose_face", None, 0, 0), ("02_pose_trois_quarts", None, 0, 35),
    ("03_pose_dos", None, 0, 180), ("04_pose_cote", None, 0, 90),
    ("05_repos_face", "repos-loop", 8, -20), ("06_repos_cote", "repos-loop", 8, 75),
    ("07_repos_dos", "repos-loop", 8, 150), ("08_course", "marche-loop", 6, 70),
    ("09_arme_le_coup", "preparation", 11, -40), ("10_frappe", "attaque", 3, -40),
    ("11_frappe_cote", "attaque", 3, 80), ("12_touche", "touche", 2, 50),
    ("13_mort", "mort", 50, 50),
    ("14_gros_plan", "repos-loop", 8, -25, 2.6, 1.35, (0, -0.15, 1.25)),
]


def principal():
    squelette, corps = ouvrir_le_pack(PACK_1)
    for geste in list(bpy.data.actions):
        bpy.data.actions.remove(geste)
    faire_le_rodeur(corps)
    equipement = reunir(PIECES, "Equipement")
    accrocher(equipement, squelette)

    packs = {1: ouvrir_un_modele_de_gestes(PACK_1), 2: ouvrir_un_modele_de_gestes(PACK_2)}
    gestes_des_packs = set(bpy.data.actions)
    for nom, pack, geste, debut, fin in GESTES_RODEUR:
        copier_un_geste(squelette, packs[pack], geste, debut, fin, nom,
                        sur_place=nom != "mort")
    # On ne garde que les gestes de la créature : les packs ont fini de servir.
    for geste in gestes_des_packs:
        bpy.data.actions.remove(geste)
    for modele, _table, _gestes in packs.values():
        bpy.data.objects.remove(modele)

    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    exporter([squelette, corps, equipement], os.path.join(DOSSIER_SORTIE, "rodeur.glb"),
             avec_les_gestes=True)
    if DOSSIER_APERCUS:
        photographier(squelette, DOSSIER_APERCUS, VUES_RODEUR)


principal()
