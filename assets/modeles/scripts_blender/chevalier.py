# chevalier.py : fabrique le héros, un chevalier en armure, et son épée.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/chevalier.py -- \
#       assets/animations/quaternius/ual1_standard.glb \
#       assets/modeles/chevalier
#
# (Un troisième dossier, en plus, reçoit des photos d'aperçu.)
#
# Ce que fait le script (les outils communs sont dans `atelier.py`) :
#   1. Il ouvre le pack d'animations Quaternius. Ce pack contient un squelette
#      humain et un corps de mannequin aux bonnes proportions.
#   2. Il garde ce corps comme « corps sous l'armure » : la cotte de mailles,
#      les gants et le cuir ne sont que des couleurs posées sur le mannequin.
#   3. Il construit l'armure pièce par pièce (heaume, plastron, épaulières,
#      gantelets, jambières, bouclier...) avec des formes simples.
#      Chaque pièce est accrochée à UN os : elle le suit sans se déformer,
#      comme une vraie plaque d'armure.
#   4. Il exporte le chevalier (chevalier.glb), l'épée (epee.glb) et le
#      bouclier (bouclier.glb).
#
# Comme le chevalier garde le squelette du pack, tous les gestes du pack
# marchent sur lui sans réglage.

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

# Pour que Blender trouve `atelier.py`, rangé à côté de ce fichier.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from atelier import (PIECES, _finir, accrocher, boite, colorier_le_corps, coque, exporter,
                     gauche_et_droite, ouvrir_le_pack, photographier, profil, reunir, tube)

ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
PACK = ARGUMENTS[0]
DOSSIER_SORTIE = ARGUMENTS[1]
DOSSIER_APERCUS = ARGUMENTS[2] if len(ARGUMENTS) > 2 else ""


# --- Le corps : le mannequin en tenue --------------------------------------

def habiller_le_corps(corps):
    """Pose les couleurs sur le mannequin : c'est ce qu'on voit sous l'armure."""
    def choisir(nom_de_l_os, est_une_articulation):
        if "hand" in nom_de_l_os or "f_" in nom_de_l_os or "thumb" in nom_de_l_os \
                or "palm" in nom_de_l_os:
            return "Gants"
        return "Gambison" if est_une_articulation else "Maille"
    colorier_le_corps(corps, ["Maille", "Gambison", "Gants"], choisir)


# --- L'armure --------------------------------------------------------------

def faire_le_heaume():
    tete = "DEF-head"
    # La cloche du heaume, du bas (protège-nuque) jusqu'au sommet.
    profil(tete, [
        ((0, 0.012, 1.555), 0.112, 0.132),
        ((0, 0.010, 1.620), 0.116, 0.138),
        ((0, 0.008, 1.700), 0.120, 0.144),
        ((0, 0.008, 1.770), 0.116, 0.138),
        ((0, 0.008, 1.830), 0.094, 0.112),
        ((0, 0.008, 1.868), 0.050, 0.062),
        ((0, 0.008, 1.880), 0.012, 0.016),
    ], "Acier", cotes=20)
    # La visière : une plaque en pointe vers l'avant, avec sa fente pour voir.
    boite(tete, (0, -0.128, 1.650), (0.176, 0.060, 0.150), "AcierSombre",
          biseau=0.022, effile=(0.86, 0.8))
    boite(tete, (0, -0.150, 1.640), (0.030, 0.050, 0.150), "AcierSombre", biseau=0.012)
    boite(tete, (-0.046, -0.1585, 1.690), (0.060, 0.006, 0.013), "Noir", biseau=0.0)
    boite(tete, (0.046, -0.1585, 1.690), (0.060, 0.006, 0.013), "Noir", biseau=0.0)
    for x in (-0.050, -0.030, 0.030, 0.050):
        boite(tete, (x, -0.157, 1.615), (0.007, 0.006, 0.040), "Noir", biseau=0.0)
    # Le cimier : une crête de crin rouge sombre, du sommet vers la nuque.
    boite(tete, (0, 0.000, 1.905), (0.022, 0.110, 0.070), "Tissu", biseau=0.010,
          tourne=(-8, 0, 0), effile=(1.0, 0.7))
    boite(tete, (0, 0.085, 1.885), (0.022, 0.100, 0.085), "Tissu", biseau=0.010,
          tourne=(-28, 0, 0), effile=(1.0, 0.7))
    boite(tete, (0, 0.150, 1.825), (0.020, 0.075, 0.110), "TissuSombre", biseau=0.010,
          tourne=(-50, 0, 0), effile=(1.0, 0.6))
    # L'arête sur le dessus, et un bandeau de laiton autour du front.
    boite(tete, (0, 0.005, 1.850), (0.018, 0.250, 0.060), "AcierSombre", biseau=0.008)
    profil(tete, [((0, 0.008, 1.742), 0.1215, 0.1455), ((0, 0.008, 1.760), 0.1195, 0.1425)],
           "Laiton", cotes=20)

    def cote(c, suffixe):
        # Le rivet qui tient la visière.
        tube(tete, (c * 0.112, -0.030, 1.690), (c * 0.130, -0.030, 1.690), 0.020, 0.016,
             "Laiton", cotes=10)
    gauche_et_droite(cote)

    # Le gorgerin (protège-cou) et un col de tissu.
    profil("DEF-neck", [((0, 0.020, 1.470), 0.135, 0.130), ((0, 0.018, 1.530), 0.112, 0.118),
                        ((0, 0.014, 1.565), 0.104, 0.118)], "AcierSombre", cotes=16)
    profil("DEF-spine.003", [((0, 0.020, 1.455), 0.175, 0.150), ((0, 0.020, 1.492), 0.130, 0.128)],
           "Tissu", cotes=16)


def faire_le_plastron():
    haut = "DEF-spine.003"
    milieu = "DEF-spine.002"
    bas = "DEF-spine.001"
    # Le plastron : large aux épaules, serré à la taille.
    profil(haut, [
        ((0, 0.005, 1.215), 0.150, 0.132),
        ((0, 0.000, 1.290), 0.180, 0.158),
        ((0, 0.005, 1.390), 0.200, 0.168),
        ((0, 0.012, 1.465), 0.185, 0.150),
        ((0, 0.018, 1.500), 0.140, 0.120),
    ], "Acier", cotes=20)
    # L'arête au milieu du plastron et un liseré de laiton en bas.
    boite(haut, (0, -0.158, 1.350), (0.022, 0.030, 0.250), "Acier", biseau=0.010,
          effile=(1.0, 0.4))
    profil(haut, [((0, 0.005, 1.205), 0.153, 0.135), ((0, 0.005, 1.228), 0.156, 0.138)],
           "Laiton", cotes=20)
    # Les lames de taille : deux anneaux d'acier qui se chevauchent.
    profil(milieu, [((0, 0.000, 1.130), 0.158, 0.136), ((0, 0.003, 1.215), 0.146, 0.128)],
           "AcierSombre", cotes=20)
    profil(bas, [((0, 0.000, 1.060), 0.170, 0.146), ((0, 0.000, 1.140), 0.154, 0.132)],
           "AcierSombre", cotes=20)


def faire_la_ceinture():
    bassin = "DEF-hips"
    # Une courte jupe de mailles sous la ceinture, et une écharpe de tissu.
    profil(bassin, [((0, 0.008, 0.905), 0.196, 0.168), ((0, 0.006, 1.040), 0.172, 0.148)],
           "Maille", cotes=20)
    profil(bassin, [((0, 0.006, 1.052), 0.180, 0.156), ((0, 0.006, 1.092), 0.170, 0.146)],
           "Tissu", cotes=20)
    boite(bassin, (-0.060, -0.150, 0.985), (0.060, 0.016, 0.150), "Tissu", biseau=0.006,
          tourne=(0, -6, 0))
    boite(bassin, (-0.105, -0.146, 1.000), (0.050, 0.014, 0.120), "TissuSombre", biseau=0.006,
          tourne=(0, -14, 0))
    # La ceinture de cuir et sa boucle.
    profil(bassin, [((0, 0.006, 1.008), 0.182, 0.156), ((0, 0.006, 1.058), 0.176, 0.152)],
           "Cuir", cotes=20)
    boite(bassin, (0, -0.152, 1.033), (0.062, 0.018, 0.060), "Laiton", biseau=0.008)
    boite(bassin, (-0.120, -0.118, 1.000), (0.070, 0.045, 0.085), "Cuir", biseau=0.010)
    # Le fourreau de l'épée, sur la hanche gauche, pointé vers l'arrière.
    haut_fourreau = Vector((0.215, -0.070, 1.010))
    bas_fourreau = Vector((0.256, 0.620, 0.437))
    milieu = (haut_fourreau + bas_fourreau) / 2
    axe = (bas_fourreau - haut_fourreau)
    repere = Matrix.Translation(milieu) @ axe.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    boite(bassin, (0, 0, 0), (0.064, 0.026, axe.length), "CuirSombre", biseau=0.008, repere=repere)
    boite(bassin, (0, 0, -axe.length / 2 + 0.035), (0.070, 0.032, 0.07), "Laiton",
          biseau=0.006, repere=repere)
    boite(bassin, (0, 0, axe.length / 2 - 0.040), (0.070, 0.032, 0.08), "Laiton",
          biseau=0.006, repere=repere)
    boite(bassin, (0.195, -0.020, 1.010), (0.030, 0.070, 0.090), "Cuir", biseau=0.006)


def faire_les_bras():
    def cote(c, suffixe):
        bras = "DEF-upper_arm" + suffixe
        avant_bras = "DEF-forearm" + suffixe
        main = "DEF-hand" + suffixe
        y, z = 0.070, 1.440
        # L'épaulière : une grande coque et une lame en dessous, bord en laiton.
        coque(bras, (c * 0.225, y, 1.452), (0.128, 0.118, 0.105), "Acier", coupe_sous=-0.012)
        coque(bras, (c * 0.290, y, 1.440), (0.105, 0.100, 0.088), "AcierSombre", coupe_sous=-0.020)
        boite(bras, (c * 0.225, y, 1.556), (0.050, 0.170, 0.016), "Laiton", biseau=0.006)
        # Le brassard, la cubitière (coude) et le canon d'avant-bras.
        profil(bras, [((c * 0.300, y, z), 0.074, 0.074), ((c * 0.445, y, z), 0.066, 0.066)],
               "AcierSombre", axe='X', cotes=14)
        coque(avant_bras, (c * 0.470, y + 0.012, z - 0.004), (0.066, 0.080, 0.074), "Acier")
        boite(avant_bras, (c * 0.470, y + 0.085, z - 0.004), (0.050, 0.040, 0.085), "Acier",
              biseau=0.014, effile=(0.5, 1.0))
        profil(avant_bras, [((c * 0.505, y, z - 0.003), 0.068, 0.066),
                            ((c * 0.600, y, z - 0.003), 0.062, 0.058),
                            ((c * 0.690, y, z - 0.004), 0.052, 0.046)],
               "Acier", axe='X', cotes=14)
        boite(avant_bras, (c * 0.600, y, z + 0.056), (0.170, 0.018, 0.012), "Laiton", biseau=0.004)
        # Le gantelet : une manchette évasée et des plaques sur la main.
        profil(avant_bras, [((c * 0.665, y, z - 0.004), 0.070, 0.064),
                            ((c * 0.735, y, z - 0.004), 0.058, 0.046)],
               "AcierSombre", axe='X', cotes=14)
        boite(main, (c * 0.790, y, z + 0.026), (0.090, 0.094, 0.018), "Acier", biseau=0.006)
    gauche_et_droite(cote)


def faire_les_jambes():
    def cote(c, suffixe):
        cuisse = "DEF-thigh" + suffixe
        tibia = "DEF-shin" + suffixe
        pied = "DEF-foot" + suffixe
        orteils = "DEF-toe" + suffixe
        x = c * 0.090
        # Les tassettes : deux plaques qui pendent sur le haut de la cuisse.
        boite(cuisse, (c * 0.098, -0.092, 0.885), (0.150, 0.030, 0.200), "Acier",
              biseau=0.012, effile=(0.9, 1.0), tourne=(6, 0, 0))
        boite(cuisse, (c * 0.098, -0.104, 0.795), (0.152, 0.012, 0.022), "Laiton", biseau=0.004)
        boite(cuisse, (c * 0.186, 0.005, 0.885), (0.030, 0.160, 0.200), "AcierSombre",
              biseau=0.012, effile=(1.0, 0.9))
        # Le cuissot (devant et côtés de la cuisse).
        profil(cuisse, [((x, 0.000, 0.585), 0.080, 0.088), ((x, 0.000, 0.700), 0.090, 0.098),
                        ((x, 0.002, 0.830), 0.096, 0.104)], "AcierSombre", cotes=14)
        boite(cuisse, (x, -0.094, 0.720), (0.020, 0.022, 0.240), "Acier", biseau=0.008)
        # La genouillère : une coque et son aileron sur le côté.
        coque(tibia, (x, -0.022, 0.530), (0.078, 0.092, 0.084), "Acier")
        boite(tibia, (c * 0.172, 0.000, 0.530), (0.030, 0.090, 0.095), "Acier",
              biseau=0.014, effile=(1.0, 0.5))
        boite(tibia, (x, -0.112, 0.530), (0.036, 0.016, 0.060), "Laiton", biseau=0.006)
        # La grève (protège-tibia), qui s'évase sur la cheville.
        profil(tibia, [((x, 0.040, 0.105), 0.062, 0.070), ((x, 0.036, 0.170), 0.056, 0.064),
                       ((x, 0.022, 0.330), 0.070, 0.080), ((x, 0.008, 0.460), 0.068, 0.074)],
               "Acier", cotes=14)
        boite(tibia, (x, -0.052, 0.310), (0.018, 0.024, 0.270), "AcierSombre", biseau=0.008)
        # Le soleret (chaussure d'armure) : talon, dessus du pied, pointe.
        boite(pied, (c * 0.098, 0.010, 0.020), (0.116, 0.210, 0.040), "CuirSombre", biseau=0.010)
        boite(pied, (c * 0.098, -0.022, 0.078), (0.116, 0.170, 0.072), "AcierSombre",
              biseau=0.022, tourne=(-20, 0, 0))
        boite(pied, (c * 0.098, 0.070, 0.070), (0.110, 0.070, 0.100), "AcierSombre", biseau=0.020)
        boite(orteils, (c * 0.098, -0.160, 0.020), (0.116, 0.110, 0.040), "CuirSombre", biseau=0.010)
        boite(orteils, (c * 0.098, -0.158, 0.054), (0.112, 0.110, 0.050), "Acier",
              biseau=0.020, tourne=(0, 0, 0))
        boite(orteils, (c * 0.098, -0.218, 0.040), (0.070, 0.050, 0.044), "Acier", biseau=0.016)
    gauche_et_droite(cote)


# --- L'épée ----------------------------------------------------------------

def faire_l_epee(liste, os_="Epee", repere=None):
    """Une épée droite de chevalier. La lame monte le long de Z, la main est en Z = 0."""
    options = {"repere": repere, "liste": liste}
    # Pommeau et poignée.
    boite(os_, (0, 0, -0.150), (0.040, 0.048, 0.044), "Laiton", biseau=0.010, **options)
    tube(os_, (0, 0, -0.130), (0, 0, 0.075), 0.017, 0.019, "Cuir", cotes=8, **options)
    for z in (-0.095, -0.050, -0.005, 0.040):
        tube(os_, (0, 0, z), (0, 0, z + 0.012), 0.021, 0.021, "CuirSombre", cotes=8, **options)
    # La garde.
    boite(os_, (0, 0, 0.088), (0.030, 0.210, 0.024), "Laiton", biseau=0.008, **options)
    boite(os_, (0, 0, 0.108), (0.024, 0.066, 0.022), "AcierSombre", biseau=0.006, **options)
    # La lame : un long plat, une gouttière au milieu, une pointe.
    boite(os_, (0, 0, 0.480), (0.010, 0.056, 0.730), "AcierLame", biseau=0.004, **options)
    boite(os_, (0, 0, 0.440), (0.013, 0.014, 0.520), "Acier", biseau=0.003, **options)
    bm = bmesh.new()
    sommets = [bm.verts.new(p) for p in (
        (-0.005, -0.028, 0.845), (0.005, -0.028, 0.845),
        (0.005, 0.028, 0.845), (-0.005, 0.028, 0.845), (0, 0, 0.950))]
    bm.faces.new(sommets[0:4])
    for i in range(4):
        bm.faces.new((sommets[i], sommets[(i + 1) % 4], sommets[4]))
    if repere is not None:
        bm.transform(repere)
    _finir(bm, os_, "AcierLame", False, liste)



# --- Le bouclier -----------------------------------------------------------

def faire_le_bouclier(liste, os_="Bouclier", repere=None):
    """Un écu, la pointe vers le bas. Son centre est en (0, 0, 0) et sa face
    décorée regarde vers +Y. Dans le jeu, il est accroché dans le dos ou au bras gauche."""
    options = {"repere": repere, "liste": liste}
    boite(os_, (0, 0, 0), (0.400, 0.030, 0.520), "AcierSombre",
          biseau=0.014, effile=(0.42, 1.0), tourne=(0, 180, 0), **options)
    boite(os_, (0, 0.017, 0), (0.340, 0.012, 0.450), "Tissu",
          biseau=0.006, effile=(0.36, 1.0), tourne=(0, 180, 0), **options)
    # Le blason : une bande de laiton et un losange d'acier au centre.
    boite(os_, (0, 0.025, 0), (0.036, 0.010, 0.400), "Laiton", biseau=0.004, **options)
    boite(os_, (0, 0.031, 0.070), (0.085, 0.010, 0.085), "Acier", biseau=0.004,
          tourne=(0, 45, 0), **options)
    # La sangle, derrière.
    boite(os_, (0, -0.030, 0.080), (0.050, 0.040, 0.300), "CuirSombre", biseau=0.006, **options)


# --- Les photos d'aperçu ---------------------------------------------------

VUES = [
    ("01_pose_face", None, 0, 0), ("02_pose_trois_quarts", None, 0, 35),
    ("03_pose_dos", None, 0, 180), ("04_pose_cote", None, 0, 90),
    ("05_garde_face", "Sword_Idle", 30, 0), ("06_garde_dos", "Sword_Idle", 30, 150),
    ("07_garde_epee", "Sword_Idle", 10, -30), ("08_garde_epee_cote", "Sword_Idle", 10, 60),
    ("09_course_cote", "Jog_Fwd_Loop", 6, 90), ("10_course_trois_quarts", "Jog_Fwd_Loop", 14, 35),
    ("11_course_dos", "Jog_Fwd_Loop", 6, 160), ("12_coup_epee", "Sword_Attack", 14, -35),
    ("13_roulade", "Roll", 16, 60), ("14_marche", "Walk_Loop", 10, 40),
    # Un gros plan sur le buste.
    ("15_gros_plan", "Idle_Loop", 10, -25, 2.4, 1.55, (0, 0, 1.45)),
]


def principal():
    squelette, corps = ouvrir_le_pack(PACK)
    habiller_le_corps(corps)

    faire_le_heaume()
    faire_le_plastron()
    faire_la_ceinture()
    faire_les_bras()
    faire_les_jambes()
    equipement = reunir(PIECES, "Equipement")
    accrocher(equipement, squelette)

    # L'épée du jeu : un objet à part, sans squelette.
    pieces_epee = []
    faire_l_epee(pieces_epee)
    epee = reunir(pieces_epee, "Epee")
    epee.vertex_groups.clear()

    # Le bouclier du jeu : un objet à part lui aussi.
    pieces_bouclier = []
    faire_le_bouclier(pieces_bouclier)
    bouclier = reunir(pieces_bouclier, "Bouclier")
    bouclier.vertex_groups.clear()

    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    exporter([squelette, corps, equipement], os.path.join(DOSSIER_SORTIE, "chevalier.glb"))
    exporter([epee], os.path.join(DOSSIER_SORTIE, "epee.glb"))
    exporter([bouclier], os.path.join(DOSSIER_SORTIE, "bouclier.glb"))

    if DOSSIER_APERCUS:
        # Pour les photos seulement : une épée dans la main droite.
        epee.hide_render = True
        bouclier.hide_render = True
        pieces = []
        faire_le_bouclier(pieces, os_="DEF-spine.003", repere=Matrix.Translation((0, 0.205, 1.300)))
        main = Matrix.Translation((-0.800, 0.070, 1.405)) @ Euler((math.radians(90), 0, 0)).to_matrix().to_4x4()
        faire_l_epee(pieces, os_="DEF-hand.R", repere=main)
        epee_en_main = reunir(pieces, "EpeeEnMain")
        accrocher(epee_en_main, squelette)
        photographier(squelette, DOSSIER_APERCUS, VUES)
        bpy.data.objects.remove(epee_en_main)
        epee.hide_render = False
        bouclier.hide_render = False

    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(
        os.path.join(DOSSIER_SORTIE, "..", "sources_blender", "chevalier.blend")))


principal()
