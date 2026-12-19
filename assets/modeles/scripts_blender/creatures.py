# creatures.py : fabrique les créatures du néant, avec leurs gestes.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/creatures.py -- \
#       rodeur \
#       assets/animations/quaternius/ual1_standard.glb \
#       assets/animations/quaternius/ual2_standard.glb \
#       assets/modeles/monstres
#
# Le premier mot est le nom de la créature à fabriquer (la liste est tout en
# bas : CREATURES). Un dernier dossier, en plus, reçoit des photos d'aperçu.
#
# Chaque créature tient une arme dans la main droite. L'arme est dessinée
# bras en croix : le manche traverse le poing d'arrière en avant, et la
# lame ou la tête de l'arme part vers l'avant (du côté du pouce).
#
# La méthode est celle du chevalier (voir `atelier.py`) : le mannequin du
# pack sert de corps, et on pose dessus des pièces accrochées chacune à un os.
# En plus, chaque créature emporte ses gestes dans son fichier .glb, avec les
# noms que le jeu attend : repos, marche, preparation, attaque, touche,
# etourdi, mort, apparition (voir scenes/ennemis/creature.gd).

import math
import os
import sys

import bpy

# Pour que Blender trouve `atelier.py`, rangé à côté de ce fichier.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from atelier import (PIECES, accrocher, boite, colorier_le_corps, copier_un_geste, coque,
                     exporter, gauche_et_droite, ouvrir_le_pack, ouvrir_un_modele_de_gestes,
                     photographier, profil, reunir, tube)

ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
NOM = ARGUMENTS[0]
PACK_1 = ARGUMENTS[1]
PACK_2 = ARGUMENTS[2]
DOSSIER_SORTIE = ARGUMENTS[3]
DOSSIER_APERCUS = ARGUMENTS[4] if len(ARGUMENTS) > 4 else ""

# Où est le poing droit quand le mannequin a les bras en croix.
POING_X, POING_Z = -0.830, 1.425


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
        # Des cornes de taureau, qui partent sur les côtés et reviennent devant.
        # (Droites vers le haut, elles lui faisaient des oreilles de lièvre.)
        corne(tete, [(c * 0.080, 0.020, 1.780), (c * 0.170, 0.030, 1.815),
                     (c * 0.255, 0.010, 1.825), (c * 0.315, -0.050, 1.850),
                     (c * 0.335, -0.130, 1.900)], 0.040, "OsSombre")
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
        # (La main droite tient la massue : ses griffes sont plus courtes.)
        taille = 1.0 if c > 0 else 0.45
        for y_doigt, longueur in ((0.020, 0.150), (0.052, 0.175), (0.084, 0.165), (0.114, 0.135)):
            longueur *= taille
            corne(main, [(c * 0.850, y_doigt, z + 0.004), (c * (0.850 + longueur * 0.6), y_doigt, z - 0.012),
                         (c * (0.850 + longueur), y_doigt, z - 0.050)], 0.015, "Noir")
        if c > 0:
            corne(main, [(c * 0.790, -0.010, z - 0.010), (c * 0.840, -0.060, z - 0.030),
                         (c * 0.880, -0.090, z - 0.070)], 0.014, "Noir")
    gauche_et_droite(cote)


def rodeur_massue():
    """Une massue faite d'un gros os, cerclée de fer rouillé et hérissée de pointes."""
    main = "DEF-hand.R"
    x, z = POING_X, POING_Z
    tube(main, (x, 0.130, z), (x, -0.380, z), 0.022, 0.030, "OsSombre", cotes=10, lisse=True)
    tube(main, (x, 0.130, z), (x, 0.165, z), 0.034, 0.028, "Os", cotes=10, lisse=True)
    tube(main, (x, -0.380, z), (x, -0.700, z), 0.046, 0.074, "Os", cotes=12, lisse=True)
    tube(main, (x, -0.700, z), (x, -0.745, z), 0.074, 0.040, "Os", cotes=12, lisse=True)
    for y in (-0.400, -0.560):
        tube(main, (x, y, z), (x, y - 0.030, z), 0.066, 0.070, "Rouille", cotes=12)
    for y, dx, dz in ((-0.480, 1, 0), (-0.480, -1, 0), (-0.480, 0, 1), (-0.480, 0, -1),
                      (-0.640, 0.7, 0.7), (-0.640, -0.7, 0.7), (-0.640, 0.7, -0.7),
                      (-0.640, -0.7, -0.7)):
        tube(main, (x + dx * 0.050, y, z + dz * 0.050), (x + dx * 0.145, y - 0.020, z + dz * 0.145),
             0.022, 0.0, "Rouille", cotes=6)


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
    rodeur_massue()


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



# --- L'Ombre rapide --------------------------------------------------------
# Une tueuse maigre et vive : capuche, masque lisse aux yeux fendus, longue
# écharpe en lambeaux, un sabre fin dans la main droite, une dague à gauche.

def ombre_tete():
    tete, haut = "DEF-head", "DEF-spine.003"
    # La capuche, avec sa pointe qui retombe derrière.
    coque(tete, (0, 0.028, 1.725), (0.128, 0.150, 0.140), "Voile")
    tube(tete, (0, 0.130, 1.790), (0, 0.290, 1.700), 0.070, 0.0, "Voile", cotes=10, lisse=True)
    # Le masque, lisse, et ses deux yeux fendus.
    boite(tete, (0, -0.112, 1.700), (0.128, 0.034, 0.176), "Os", biseau=0.022,
          tourne=(-6, 0, 0), effile=(0.72, 1.0))
    boite(tete, (0, -0.132, 1.640), (0.050, 0.012, 0.050), "OsSombre", biseau=0.006,
          tourne=(-6, 0, 0))
    def cote(c, suffixe):
        boite(tete, (c * 0.034, -0.131, 1.722), (0.046, 0.010, 0.013), "Braise", biseau=0.003,
              tourne=(-6, c * 22, 0))
    gauche_et_droite(cote)
    # L'écharpe autour du cou.
    profil(haut, [((0, 0.022, 1.455), 0.165, 0.150), ((0, 0.018, 1.515), 0.150, 0.142),
                  ((0, 0.012, 1.565), 0.118, 0.122)], "Voile", cotes=18)


def ombre_torse():
    haut, milieu, bassin = "DEF-spine.003", "DEF-spine.002", "DEF-hips"
    # Les deux pans de l'écharpe, qui flottent dans le dos.
    boite(haut, (0.060, 0.230, 1.330), (0.085, 0.014, 0.460), "Voile", biseau=0.004,
          tourne=(28, 0, 5))
    boite(haut, (-0.050, 0.210, 1.270), (0.075, 0.014, 0.560), "Voile", biseau=0.004,
          tourne=(22, 0, -6))
    # Un plastron de cuir, et les sangles croisées qui tiennent ses lames.
    profil(milieu, [((0, 0.004, 1.150), 0.156, 0.130), ((0, 0.006, 1.260), 0.176, 0.142),
                    ((0, 0.010, 1.350), 0.190, 0.146)], "CuirSombre", cotes=18)
    boite(milieu, (0, -0.146, 1.250), (0.340, 0.012, 0.036), "Cuir", biseau=0.004,
          tourne=(0, 38, 0))
    boite(milieu, (0, -0.146, 1.250), (0.340, 0.012, 0.036), "Cuir", biseau=0.004,
          tourne=(0, -38, 0))
    boite(milieu, (0, -0.154, 1.250), (0.044, 0.012, 0.044), "Rouille", biseau=0.008,
          tourne=(0, 45, 0))
    # La ceinture, et un pan de tissu sur la hanche.
    profil(bassin, [((0, 0.006, 0.990), 0.172, 0.148), ((0, 0.006, 1.040), 0.170, 0.146)],
           "Cuir", cotes=18)
    boite(bassin, (0.150, -0.060, 0.860), (0.014, 0.150, 0.280), "Voile", biseau=0.004,
          tourne=(0, 0, 14))
    boite(bassin, (-0.020, 0.156, 0.880), (0.170, 0.014, 0.240), "Voile", biseau=0.004,
          tourne=(-4, 0, 3))


def ombre_bras():
    def cote(c, suffixe):
        bras, avant_bras = "DEF-upper_arm" + suffixe, "DEF-forearm" + suffixe
        y, z = 0.070, 1.441
        # Une petite épaulière pointue, et un brassard de cuir clouté.
        coque(bras, (c * 0.232, y, 1.462), (0.088, 0.086, 0.066), "CuirSombre", coupe_sous=-0.005)
        tube(bras, (c * 0.250, y, 1.500), (c * 0.345, y, 1.545), 0.030, 0.0, "CuirSombre",
             cotes=8, lisse=True)
        profil(avant_bras, [((c * 0.540, y, z), 0.058, 0.058), ((c * 0.640, y, z), 0.054, 0.052),
                            ((c * 0.730, y, z), 0.046, 0.042)], "CuirSombre", axe='X', cotes=12)
        for x in (0.570, 0.640, 0.705):
            tube(avant_bras, (c * x, y, z + 0.046), (c * x, y, z + 0.072), 0.012, 0.0, "Rouille",
                 cotes=6)
    gauche_et_droite(cote)


def ombre_jambes():
    def cote(c, suffixe):
        cuisse, tibia = "DEF-thigh" + suffixe, "DEF-shin" + suffixe
        x = c * 0.089
        # Des bandes de tissu sur la cuisse et le tibia, une genouillère de cuir.
        profil(cuisse, [((x, 0.000, 0.640), 0.086, 0.094), ((x, 0.000, 0.760), 0.094, 0.104)],
               "Voile", cotes=12)
        coque(tibia, (x, -0.040, 0.520), (0.062, 0.050, 0.070), "CuirSombre")
        profil(tibia, [((x, 0.034, 0.120), 0.050, 0.056), ((x, 0.024, 0.300), 0.062, 0.068),
                       ((x, 0.012, 0.420), 0.060, 0.064)], "CuirSombre", cotes=12)
    gauche_et_droite(cote)


def ombre_lames():
    """Un sabre long et fin dans la main droite, une dague dans la main gauche."""
    for main, x, garde, longueur in (("DEF-hand.R", POING_X, 0.050, 0.860),
                                     ("DEF-hand.L", -POING_X, 0.036, 0.340)):
        z = POING_Z
        # La poignée et son pommeau, la garde, puis la lame, de plus en plus fine.
        tube(main, (x, 0.095, z), (x, -0.085, z), 0.017, 0.017, "CuirSombre", cotes=10, lisse=True)
        tube(main, (x, 0.095, z), (x, 0.125, z), 0.026, 0.018, "Rouille", cotes=8, lisse=True)
        boite(main, (x, -0.095, z), (garde * 0.5, 0.022, garde * 2.4), "Rouille", biseau=0.006)
        debut = -0.106
        for part, largeur in ((0.45, 0.046), (0.35, 0.040), (0.20, 0.030)):
            fin = debut - longueur * part
            boite(main, (x, (debut + fin) * 0.5, z), (0.008, debut - fin, largeur), "AcierSombre",
                  biseau=0.003)
            boite(main, (x, (debut + fin) * 0.5, z - largeur * 0.5), (0.010, debut - fin, 0.008),
                  "Cristal", biseau=0.003)
            debut = fin
        tube(main, (x, debut, z + 0.015), (x, debut - 0.075, z - 0.012), 0.016, 0.0, "AcierSombre",
             cotes=4)


def faire_l_ombre(corps):
    colorier_le_corps(corps, ["Ombre", "OmbreClaire"],
                      lambda nom_de_l_os, est_une_articulation:
                      "OmbreClaire" if est_une_articulation else "Ombre")
    ombre_tete()
    ombre_torse()
    ombre_bras()
    ombre_jambes()
    ombre_lames()


GESTES_OMBRE = [
    ("repos-loop", 1, "Sword_Idle", 0, 40),
    ("marche-loop", 1, "Sprint_Loop", 0, 16),
    # Le coup de sabre est coupé en deux : elle arme, puis elle tranche.
    ("preparation", 2, "Sword_Regular_A", 0, 4),
    ("attaque", 2, "Sword_Regular_A", 4, 10),
    ("touche", 1, "Hit_Chest", 0, 8),
    ("etourdi-loop", 2, "Idle_Shield_Break", 0, 25),
    ("mort", 1, "Death01", 0, 57),
    # Elle sort du portail en atterrissant d'un bond.
    ("apparition", 2, "NinjaJump_Land", 0, 30),
]


# --- Le Colosse ------------------------------------------------------------
# Une brute énorme et lente : casque de fer fermé, épaules comme des rochers,
# plaques rouillées, et une masse à pointes qu'il abat sur le sol.
# (Dans le jeu, sa scène le grossit : il fait presque 3 mètres.)

def colosse_tete():
    tete = "DEF-head"
    # Un casque en forme de seau, avec une fente qui brille et une crête de fer.
    profil(tete, [((0, 0.012, 1.585), 0.122, 0.134), ((0, 0.012, 1.790), 0.112, 0.124),
                  ((0, 0.012, 1.835), 0.070, 0.080)], "AcierSombre", cotes=16)
    boite(tete, (0, -0.122, 1.712), (0.150, 0.012, 0.020), "Braise", biseau=0.003)
    boite(tete, (0, -0.126, 1.640), (0.014, 0.012, 0.110), "Noir", biseau=0.003)
    boite(tete, (0, 0.012, 1.850), (0.022, 0.240, 0.050), "Rouille", biseau=0.008)
    profil(tete, [((0, 0.012, 1.585), 0.130, 0.142), ((0, 0.012, 1.610), 0.130, 0.142)],
           "Rouille", cotes=16)


def colosse_torse():
    haut, milieu, bas, bassin = "DEF-spine.003", "DEF-spine.002", "DEF-spine.001", "DEF-hips"
    # Un torse en tonneau : plastron rouillé, plaque de ventre, bosse dans le dos.
    profil(haut, [((0, 0.020, 1.230), 0.250, 0.205), ((0, 0.024, 1.370), 0.310, 0.230),
                  ((0, 0.024, 1.500), 0.250, 0.195), ((0, 0.020, 1.560), 0.150, 0.140)],
           "Rouille", cotes=18)
    profil(milieu, [((0, 0.004, 1.040), 0.225, 0.195), ((0, 0.006, 1.160), 0.262, 0.218),
                    ((0, 0.010, 1.240), 0.250, 0.208)], "AcierSombre", cotes=18)
    coque(haut, (0, 0.170, 1.440), (0.250, 0.150, 0.190), "ChairSombre")
    for x, z, taille in ((0.0, 1.560, 0.060), (-0.120, 1.470, 0.050), (0.120, 1.470, 0.050),
                         (0.0, 1.360, 0.044)):
        corne(haut, [(x, 0.280, z), (x * 1.2, 0.390, z + 0.060), (x * 1.3, 0.470, z + 0.170)],
              taille, "Cristal")
    # De gros rivets sur le plastron.
    for x in (-0.180, -0.060, 0.060, 0.180):
        coque(haut, (x, -0.196, 1.400), (0.020, 0.016, 0.020), "AcierSombre")
    # Une chaîne en guise de ceinture, et des peaux en lambeaux.
    profil(bassin, [((0, 0.006, 0.985), 0.205, 0.180), ((0, 0.006, 1.040), 0.210, 0.184)],
           "Rouille", cotes=18)
    boite(bassin, (0, -0.186, 0.830), (0.230, 0.016, 0.340), "Haillons", biseau=0.004,
          tourne=(3, 0, 0), effile=(0.8, 1.0))
    boite(bassin, (0, 0.186, 0.820), (0.260, 0.016, 0.360), "Haillons", biseau=0.004,
          tourne=(-3, 0, 0))
    boite(bassin, (0, -0.200, 0.960), (0.090, 0.020, 0.090), "AcierSombre", biseau=0.014,
          tourne=(0, 45, 0))


def colosse_bras():
    def cote(c, suffixe):
        bras, avant_bras, main = "DEF-upper_arm" + suffixe, "DEF-forearm" + suffixe, "DEF-hand" + suffixe
        y, z = 0.070, 1.441
        # Une épaule comme un rocher, avec ses pointes.
        coque(bras, (c * 0.270, y, 1.490), (0.185, 0.170, 0.150), "AcierSombre")
        for dy, hauteur in ((-0.070, 0.150), (0.060, 0.190)):
            tube(bras, (c * 0.290, y + dy, 1.600), (c * 0.340, y + dy, 1.600 + hauteur), 0.040, 0.0,
                 "Os", cotes=8, lisse=True)
        # Le haut du bras cerclé de fer, et un énorme brassard.
        profil(bras, [((c * 0.400, y, z), 0.088, 0.088), ((c * 0.450, y, z), 0.090, 0.090)],
               "Rouille", axe='X', cotes=12)
        profil(avant_bras, [((c * 0.510, y, z), 0.082, 0.082), ((c * 0.640, y, z), 0.104, 0.104),
                            ((c * 0.770, y, z), 0.094, 0.094), ((c * 0.800, y, z), 0.070, 0.070)],
               "Rouille", axe='X', cotes=14)
        for x in (0.560, 0.640, 0.720):
            tube(avant_bras, (c * x, y, z + 0.090), (c * x, y, z + 0.140), 0.022, 0.0, "Os", cotes=6)
        # Une plaque sur le dos de la main.
        coque(main, (c * 0.860, 0.070, z + 0.020), (0.070, 0.066, 0.040), "AcierSombre")
    gauche_et_droite(cote)


def colosse_jambes():
    def cote(c, suffixe):
        cuisse, tibia = "DEF-thigh" + suffixe, "DEF-shin" + suffixe
        x = c * 0.089
        # Des plaques épaisses sur les cuisses, des jambières comme des troncs.
        profil(cuisse, [((x, 0.000, 0.600), 0.100, 0.108), ((x, 0.000, 0.760), 0.114, 0.124),
                        ((x, 0.000, 0.860), 0.108, 0.118)], "AcierSombre", cotes=12)
        coque(tibia, (x, -0.050, 0.520), (0.080, 0.064, 0.086), "Rouille")
        profil(tibia, [((x, 0.030, 0.090), 0.082, 0.092), ((x, 0.024, 0.300), 0.094, 0.102),
                       ((x, 0.012, 0.450), 0.088, 0.094)], "Rouille", cotes=12)
        tube(tibia, (x, -0.060, 0.540), (x, -0.150, 0.600), 0.034, 0.0, "Os", cotes=8, lisse=True)
    gauche_et_droite(cote)


def colosse_masse():
    """Une masse de fer : long manche, grosse tête ronde hérissée de pointes."""
    main = "DEF-hand.R"
    x, z = POING_X, POING_Z
    tube(main, (x, 0.260, z), (x, -0.900, z), 0.030, 0.034, "AcierSombre", cotes=10, lisse=True)
    tube(main, (x, 0.260, z), (x, 0.320, z), 0.050, 0.030, "Rouille", cotes=10, lisse=True)
    for y in (-0.200, -0.500, -0.860):
        tube(main, (x, y, z), (x, y - 0.040, z), 0.044, 0.044, "Rouille", cotes=10)
    coque(main, (x, -1.080, z), (0.170, 0.190, 0.170), "Rouille")
    tube(main, (x, -1.250, z), (x, -1.400, z), 0.050, 0.0, "Os", cotes=8, lisse=True)
    for dy in (-0.070, 0.070):
        for i in range(6):
            angle = math.radians(i * 60 + (30 if dy > 0 else 0))
            dx, dz = math.cos(angle), math.sin(angle)
            tube(main, (x + dx * 0.130, -1.080 + dy, z + dz * 0.130),
                 (x + dx * 0.285, -1.080 + dy * 1.6, z + dz * 0.285), 0.040, 0.0, "Os",
                 cotes=8, lisse=True)


def faire_le_colosse(corps):
    colorier_le_corps(corps, ["Chair", "ChairSombre"],
                      lambda nom_de_l_os, est_une_articulation:
                      "ChairSombre" if est_une_articulation else "Chair")
    colosse_tete()
    colosse_torse()
    colosse_bras()
    colosse_jambes()
    colosse_masse()


GESTES_COLOSSE = [
    ("repos-loop", 1, "Idle_Loop", 0, 60),
    ("marche-loop", 1, "Walk_Loop", 0, 32),
    # Le coup de masse est coupé en deux : il la lève, puis il l'abat.
    ("preparation", 1, "Sword_Attack", 0, 9),
    ("attaque", 1, "Sword_Attack", 9, 37),
    ("touche", 1, "Hit_Chest", 0, 8),
    ("etourdi-loop", 2, "Idle_Shield_Break", 0, 25),
    ("mort", 1, "Death01", 0, 57),
    ("apparition", 1, "Jump_Land", 0, 30),
]


def vues(marche, image_de_frappe):
    """Les photos d'aperçu : la pose bras en croix, puis les gestes."""
    return [
        ("01_pose_face", None, 0, 0), ("02_pose_trois_quarts", None, 0, 35),
        ("03_pose_dos", None, 0, 180), ("04_pose_cote", None, 0, 90),
        ("05_repos_face", "repos-loop", 8, -20), ("06_repos_cote", "repos-loop", 8, 75),
        ("07_repos_dos", "repos-loop", 8, 150), ("08_course", "marche-loop", marche, 70),
        ("09_arme_le_coup", "preparation", 99, -40), ("10_frappe", "attaque", image_de_frappe, -40),
        ("11_frappe_cote", "attaque", image_de_frappe, 80), ("12_touche", "touche", 2, 50),
        ("13_mort", "mort", 50, 50),
        ("14_gros_plan", "repos-loop", 8, -25, 2.6, 1.35, (0, -0.15, 1.25)),
    ]


# Toutes les créatures : nom du fichier -> (fabrication, gestes, photos).
CREATURES = {
    "rodeur": (faire_le_rodeur, GESTES_RODEUR, vues(6, 3)),
    "ombre_rapide": (faire_l_ombre, GESTES_OMBRE, vues(4, 2)),
    "colosse": (faire_le_colosse, GESTES_COLOSSE, vues(8, 3)),
}


def principal():
    fabriquer, gestes, photos = CREATURES[NOM]
    squelette, corps = ouvrir_le_pack(PACK_1)
    for geste in list(bpy.data.actions):
        bpy.data.actions.remove(geste)
    fabriquer(corps)
    equipement = reunir(PIECES, "Equipement")
    accrocher(equipement, squelette)

    packs = {1: ouvrir_un_modele_de_gestes(PACK_1), 2: ouvrir_un_modele_de_gestes(PACK_2)}
    gestes_des_packs = set(bpy.data.actions)
    for nom, pack, geste, debut, fin in gestes:
        copier_un_geste(squelette, packs[pack], geste, debut, fin, nom,
                        sur_place=nom != "mort")
    # On ne garde que les gestes de la créature : les packs ont fini de servir.
    for geste in gestes_des_packs:
        bpy.data.actions.remove(geste)
    for modele, _table, _gestes in packs.values():
        bpy.data.objects.remove(modele)

    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    exporter([squelette, corps, equipement], os.path.join(DOSSIER_SORTIE, NOM + ".glb"),
             avec_les_gestes=True)
    if DOSSIER_APERCUS:
        photographier(squelette, DOSSIER_APERCUS, photos)


principal()
