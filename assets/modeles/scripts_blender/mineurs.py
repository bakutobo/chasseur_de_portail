# mineurs.py : les maudits de la mine de Brumefer, pour `creatures.py`.
#
#   - le Piocheur : un mineur trapu, casque de fer à large bord, tablier de
#     cuir, l'épaule gauche mangée par les cristaux ; une pioche énorme ;
#   - le Porte-lanterne : grand et maigre dans un long manteau de toile cirée,
#     chapeau à large bord ; une perche fixée dans son dos porte, au-dessus de
#     lui, une grosse lanterne violette. On la voit de loin, quoi qu'il fasse.
#     Dans la main droite, un crochet de mine.
#
# La lanterne (fer et cristal) suit l'os du haut du dos. Quand elle se brise, le
# jeu couvre le cristal éteint (voir porte_lanterne.gd).
#
# Mêmes repères que `creatures.py` : bras en croix, -Y devant, +X sa gauche.

import math

import bmesh
import bpy
from mathutils import Vector

from atelier import (MATERIAUX, PIECES, boite, colorier_le_corps, coque, gauche_et_droite, profil, tube)

POING_X, POING_Z = -0.830, 1.425
# Le bout de la perche et la lanterne, dans la pose de départ.
LANTERNE = Vector((0.0, -0.340, 2.280))


def branche(os_, points, rayons, materiau, cotes=8, liste=None):
    """Des tubes bout à bout : une perche courbe, un bec de pioche."""
    for (a, b), (r0, r1) in zip(zip(points, points[1:]), zip(rayons, rayons[1:])):
        tube(os_, a, b, r0, r1, materiau, cotes=cotes, lisse=True, liste=liste)


def eclat(os_, pied, bout, rayon, materiau="Cristal", liste=None):
    """Un cristal : un prisme à cinq faces, puis sa pointe."""
    pied, bout = Vector(pied), Vector(bout)
    milieu = pied.lerp(bout, 0.62)
    tube(os_, pied, milieu, rayon * 0.8, rayon, materiau, cotes=5, liste=liste)
    tube(os_, milieu, bout, rayon, 0.0, "CristalVif" if materiau == "Cristal" else materiau, cotes=5, liste=liste)


def jupe(haut, bas, rayon_haut, rayon_bas, materiau, fente=0.0, dechire=0.08, plis=9, cotes=36, rangs=9, ouvert=None):
    """Un vêtement qui tombe des hanches et suit les jambes sans se déchirer :
    chaque point est partagé entre le bassin et la jambe de son côté.

    rayon_haut, rayon_bas : (en X, en Y). fente : l'ouverture devant (radians).
    ouvert : (de, à) en degrés, pour ne faire qu'un morceau (0 = devant)."""
    debut, fin = (fente / 2, 2 * math.pi - fente / 2) if ouvert is None else [math.radians(a) for a in ouvert]
    ferme = ouvert is None and fente == 0
    bm = bmesh.new()
    grille, poids = [], []
    for j in range(rangs + 1):
        v = j / rangs
        rang = []
        for i in range(cotes + (0 if ferme else 1)):
            a = debut + (fin - debut) * i / cotes
            pli = 1 + v * 0.07 * math.sin(a * plis + 1.0) + v * 0.03 * math.sin(a * plis * 2.3)
            rx = (rayon_haut[0] + (rayon_bas[0] - rayon_haut[0]) * v) * pli
            ry = (rayon_haut[1] + (rayon_bas[1] - rayon_haut[1]) * v) * pli
            z = haut + (bas - haut) * v
            if j == rangs:
                z += dechire * abs(math.sin(i * 2.7) * math.sin(i * 1.3 + 0.5))
            p = Vector((math.sin(a) * rx, 0.006 - math.cos(a) * ry, z))
            rang.append(bm.verts.new(p))
            t = max(0.0, min(1.0, (0.97 - z) / 0.24))         # la part de la jambe
            g = max(0.0, min(1.0, 0.5 + p.x / 0.22))           # la part de la jambe gauche
            tibia = max(0.0, min(1.0, (0.50 - z) / 0.30)) * 0.75
            poids.append({"DEF-hips": 1 - 0.94 * t, "DEF-thigh.L": 0.94 * t * g * (1 - tibia), "DEF-thigh.R": 0.94 * t * (1 - g) * (1 - tibia),
                          "DEF-shin.L": 0.94 * t * g * tibia, "DEF-shin.R": 0.94 * t * (1 - g) * tibia})
        grille.append(rang)
    n = len(grille[0])
    for j in range(rangs):
        for i in range(n if ferme else n - 1):
            k = (i + 1) % n
            bm.faces.new((grille[j][i], grille[j][k], grille[j + 1][k], grille[j + 1][i]))
    maillage = bpy.data.meshes.new("Jupe")
    bm.to_mesh(maillage)
    bm.free()
    objet = bpy.data.objects.new("Jupe", maillage)
    bpy.context.scene.collection.objects.link(objet)
    maillage.materials.append(MATERIAUX[materiau])
    MATERIAUX[materiau].use_backface_culling = False
    for face in maillage.polygons:
        face.use_smooth = True
    groupes = {}
    for i, partage in enumerate(poids):
        for os_, p in partage.items():
            if p > 0.001:
                if os_ not in groupes:
                    groupes[os_] = objet.vertex_groups.new(name=os_)
                groupes[os_].add([i], p, 'REPLACE')
    PIECES.append(objet)
    return objet


# --- Le Piocheur -------------------------------------------------------------

def piocheur_tete():
    tete, haut = "DEF-head", "DEF-spine.003"
    # Le casque de mineur : une calotte de fer cabossée, un bord large.
    coque(tete, (0, 0.012, 1.755), (0.132, 0.148, 0.130), "Rouille", coupe_sous=0.0)
    profil(tete, [((0, -0.004, 1.748), 0.196, 0.214), ((0, 0.000, 1.764), 0.190, 0.208), ((0, 0.010, 1.790), 0.132, 0.148)], "Rouille", cotes=22)
    boite(tete, (0, 0.010, 1.880), (0.030, 0.230, 0.026), "AcierSombre", biseau=0.008)
    # Sa lampe de front est morte ; un cristal a poussé à la place.
    tube(tete, (0, -0.128, 1.815), (0, -0.178, 1.812), 0.044, 0.050, "AcierSombre", cotes=12, lisse=True)
    eclat(tete, (0, -0.160, 1.812), (0.012, -0.236, 1.850), 0.024)
    # Un visage qu'on ne voit plus : du noir, deux yeux, un linge sur la bouche.
    coque(tete, (0, -0.052, 1.690), (0.086, 0.066, 0.092), "Noir")
    gauche_et_droite(lambda c, _s: boite(tete, (c * 0.036, -0.119, 1.706), (0.032, 0.012, 0.014), "Braise", biseau=0.003, tourne=(0, c * 14, 0)))
    profil(tete, [((0, -0.022, 1.560), 0.104, 0.108), ((0, -0.030, 1.625), 0.098, 0.106), ((0, -0.026, 1.668), 0.094, 0.104)], "HaillonsClairs", cotes=16)
    profil(haut, [((0, 0.024, 1.475), 0.190, 0.168), ((0, 0.018, 1.530), 0.168, 0.158), ((0, 0.010, 1.580), 0.126, 0.128)], "HaillonsClairs", cotes=20)


def piocheur_torse():
    haut, milieu, bassin = "DEF-spine.003", "DEF-spine.002", "DEF-hips"
    # Un torse large, le dos bossu sous la veste.
    profil(haut, [((0, 0.024, 1.215), 0.216, 0.174), ((0, 0.036, 1.340), 0.262, 0.204), ((0, 0.036, 1.450), 0.240, 0.186), ((0, 0.024, 1.530), 0.140, 0.140)],
           "Haillons", cotes=20)
    profil(milieu, [((0, 0.006, 1.010), 0.206, 0.170), ((0, 0.010, 1.130), 0.216, 0.180), ((0, 0.020, 1.235), 0.224, 0.184)], "Haillons", cotes=20)
    coque(haut, (0.020, 0.170, 1.420), (0.200, 0.120, 0.170), "Haillons")
    # Le tablier de cuir : une bavette, les bretelles, un grand pan devant.
    boite(haut, (0, -0.176, 1.330), (0.270, 0.022, 0.230), "Cuir", biseau=0.008, tourne=(-7, 0, 0), effile=(0.82, 1.0))
    boite(milieu, (0, -0.186, 1.130), (0.320, 0.022, 0.240), "Cuir", biseau=0.008)
    gauche_et_droite(lambda c, _s: boite(haut, (c * 0.120, -0.128, 1.470), (0.040, 0.150, 0.016), "CuirSombre", biseau=0.004, tourne=(38, 0, 0)))
    for x in (-0.095, 0.095):
        coque(haut, (x, -0.194, 1.420), (0.016, 0.012, 0.016), "Rouille", segments=8, anneaux=6)
    profil(bassin, [((0, 0.006, 0.955), 0.206, 0.176), ((0, 0.006, 1.015), 0.212, 0.182)], "CuirSombre", cotes=20)
    boite(bassin, (0, -0.186, 0.985), (0.070, 0.020, 0.064), "Rouille", biseau=0.008)
    jupe(1.000, 0.420, (0.204, 0.186), (0.250, 0.262), "Cuir", dechire=0.07, plis=5, cotes=16, ouvert=(-62, 62))
    jupe(0.990, 0.560, (0.198, 0.172), (0.240, 0.230), "Haillons", dechire=0.12, ouvert=(55, 305), cotes=26)
    # Ce qui pend à sa ceinture : une sacoche, un marteau, une corde.
    boite(bassin, (0.225, 0.030, 0.900), (0.070, 0.130, 0.140), "CuirSombre", biseau=0.014, tourne=(0, -6, 0))
    boite(bassin, (0.232, 0.030, 0.950), (0.076, 0.138, 0.060), "Cuir", biseau=0.012, tourne=(0, -6, 0))
    tube(bassin, (-0.225, 0.060, 0.980), (-0.262, 0.060, 0.700), 0.013, 0.015, "Bois", cotes=8, lisse=True)
    boite(bassin, (-0.224, 0.060, 0.990), (0.044, 0.120, 0.050), "AcierSombre", biseau=0.008)
    # Le Néant l'a pris par l'épaule gauche : les cristaux lui sortent du dos.
    for pied, bout, r in (((0.130, 0.190, 1.480), (0.215, 0.340, 1.790), 0.050), ((0.060, 0.220, 1.460), (0.070, 0.420, 1.660), 0.040),
                          ((0.190, 0.130, 1.480), (0.320, 0.200, 1.720), 0.036), ((0.125, 0.230, 1.390), (0.200, 0.420, 1.470), 0.032),
                          ((0.020, 0.250, 1.370), (-0.010, 0.390, 1.480), 0.026)):
        eclat(haut, pied, bout, r)


def piocheur_bras():
    def cote(c, suffixe):
        bras, avant, main = "DEF-upper_arm" + suffixe, "DEF-forearm" + suffixe, "DEF-hand" + suffixe
        y, z = 0.070, 1.441
        # De grosses manches retroussées, des avant-bras bandés, des gants épais.
        coque(bras, (c * 0.245, y, 1.450), (0.120, 0.112, 0.102), "Haillons")
        profil(bras, [((c * 0.250, y, z), 0.100, 0.096), ((c * 0.400, y, z), 0.088, 0.086), ((c * 0.455, y, z), 0.094, 0.092), ((c * 0.490, y, z), 0.084, 0.082)],
               "Haillons", axe='X', cotes=14)
        for k in range(6):
            x = 0.535 + k * 0.034
            profil(avant, [((c * x, y, z), 0.062 - k * 0.0015, 0.060 - k * 0.0015), ((c * (x + 0.026), y, z + 0.004 * (-1) ** k), 0.064 - k * 0.0015, 0.062 - k * 0.0015)],
                   "HaillonsClairs", axe='X', cotes=12)
        profil(avant, [((c * 0.735, y, z), 0.066, 0.062), ((c * 0.790, y, z), 0.056, 0.054)], "CuirSombre", axe='X', cotes=12)
        coque(main, (c * 0.845, 0.070, z + 0.010), (0.066, 0.056, 0.038), "CuirSombre")
    gauche_et_droite(cote)
    # L'épaule gauche : une croûte de cristaux par-dessus la manche.
    bras = "DEF-upper_arm.L"
    for pied, bout, r in (((0.240, 0.070, 1.510), (0.290, 0.050, 1.735), 0.042), ((0.300, 0.040, 1.510), (0.400, -0.010, 1.650), 0.034),
                          ((0.290, 0.110, 1.510), (0.375, 0.170, 1.665), 0.034), ((0.350, 0.070, 1.500), (0.450, 0.080, 1.590), 0.026),
                          ((0.235, 0.000, 1.500), (0.250, -0.085, 1.630), 0.028)):
        eclat(bras, pied, bout, r)


def piocheur_jambes():
    def cote(c, suffixe):
        cuisse, tibia, pied = "DEF-thigh" + suffixe, "DEF-shin" + suffixe, "DEF-foot" + suffixe
        x = c * 0.089
        profil(cuisse, [((x, 0.004, 0.520), 0.092, 0.100), ((x, 0.000, 0.700), 0.108, 0.116), ((x, 0.000, 0.900), 0.112, 0.122)], "Gambison", cotes=14)
        coque(tibia, (x, -0.046, 0.510), (0.074, 0.050, 0.082), "Cuir")
        # De grosses bottes cerclées de fer.
        profil(tibia, [((x, 0.032, 0.080), 0.074, 0.084), ((x, 0.026, 0.260), 0.082, 0.090), ((x, 0.014, 0.400), 0.088, 0.096), ((x, 0.014, 0.430), 0.096, 0.104)],
               "CuirSombre", cotes=14)
        for h in (0.170, 0.330):
            profil(tibia, [((x, 0.026, h), 0.090, 0.098), ((x, 0.026, h + 0.026), 0.091, 0.099)], "Rouille", cotes=14)
        boite(pied, (x, -0.040, 0.050), (0.120, 0.300, 0.090), "CuirSombre", biseau=0.028)
        boite(pied, (x, -0.150, 0.052), (0.124, 0.090, 0.092), "Rouille", biseau=0.028)
    gauche_et_droite(cote)


def piocheur_pioche():
    """Une pioche bien trop grosse. Dans le geste, c'est le bec du haut (+Z) qui touche le sol."""
    main = "DEF-hand.R"
    x, z = POING_X, POING_Z
    bout = -0.930
    tube(main, (x, 0.300, z), (x, bout, z), 0.026, 0.030, "Bois", cotes=10, lisse=True)
    # Des liens de cuir tout le long : c'est ce qui la tient d'un bloc.
    for k in range(9):
        y = 0.270 - k * 0.040 if k < 5 else -0.330 - (k - 5) * 0.130
        tube(main, (x, y, z), (x, y - 0.024, z), 0.033, 0.033, "CuirSombre", cotes=10, lisse=True)
    boite(main, (x, bout + 0.030, z), (0.090, 0.130, 0.130), "Rouille", biseau=0.018)
    boite(main, (x, bout + 0.030, z), (0.100, 0.040, 0.140), "AcierSombre", biseau=0.008)
    # Les deux becs : courbes, de plus en plus fins ; le bec du bas est rongé de cristal.
    for s in (-1, 1):
        precedent = None
        for k in range(6):
            t = k / 5
            p = Vector((x, bout + 0.030 + 0.150 * t * t, z + s * (0.050 + 0.470 * t)))
            l = 0.078 * (1 - t) + 0.012
            if precedent is not None:
                q, l0 = precedent
                tube(main, q, p, l0 * 0.62, l * 0.62, "AcierSombre" if k < 5 else "AcierLame", cotes=4)
            precedent = (p, l)
    for pied, but, r in (((x, bout, z - 0.120), (x + 0.050, bout - 0.090, z - 0.160), 0.022), ((x, bout + 0.010, z - 0.210), (x - 0.050, bout - 0.050, z - 0.270), 0.018),
                         ((x, bout - 0.020, z + 0.020), (x + 0.030, bout - 0.120, z + 0.060), 0.024)):
        eclat(main, pied, but, r)


def faire_le_piocheur(corps, _squelette):
    colorier_le_corps(corps, ["Gambison", "Noir"], lambda nom, est_une_articulation: "Noir" if est_une_articulation else "Gambison")
    piocheur_tete()
    piocheur_torse()
    piocheur_bras()
    piocheur_jambes()
    piocheur_pioche()


GESTES_PIOCHEUR = [
    ("repos-loop", 2, "Zombie_Idle_Loop", 0, 32),
    ("marche-loop", 2, "Zombie_Walk_Fwd_Loop", 0, 17),
    # La pioche est au plus haut à l'image 8 ; le bec entre dans le sol 0,1 s après le début de l'attaque.
    ("preparation", 1, "Sword_Attack", 0, 9),
    ("attaque", 1, "Sword_Attack", 9, 37),
    ("touche", 1, "Hit_Chest", 0, 8),
    ("etourdi-loop", 2, "Idle_Shield_Break", 0, 25),
    ("mort", 1, "Death01", 0, 57),
    ("apparition", 2, "Zombie_Walk_Fwd_Loop", 0, 17),
]


# --- Le Porte-lanterne ---------------------------------------------------------

def porteur_tete():
    tete, haut = "DEF-head", "DEF-spine.003"
    # Un chapeau de toile cirée à large bord, tombant : on ne voit que ses yeux.
    profil(tete, [((0, 0.020, 1.715), 0.262, 0.290), ((0, 0.016, 1.745), 0.210, 0.232), ((0, 0.012, 1.768), 0.140, 0.156)], "CuirSombre", cotes=24)
    profil(tete, [((0, 0.012, 1.760), 0.134, 0.150), ((0, 0.016, 1.850), 0.122, 0.136), ((0, 0.022, 1.905), 0.096, 0.108), ((0, 0.030, 1.925), 0.050, 0.060)],
           "CuirSombre", cotes=20)
    profil(tete, [((0, 0.012, 1.768), 0.140, 0.156), ((0, 0.013, 1.796), 0.137, 0.153)], "Rouille", cotes=20)
    coque(tete, (0, -0.046, 1.675), (0.090, 0.072, 0.100), "Noir")
    gauche_et_droite(lambda c, _s: boite(tete, (c * 0.034, -0.119, 1.688), (0.026, 0.012, 0.012), "Braise", biseau=0.003))
    # Un haut col relevé.
    profil(haut, [((0, 0.030, 1.440), 0.200, 0.170), ((0, 0.026, 1.520), 0.158, 0.148), ((0, 0.030, 1.620), 0.146, 0.150), ((0, 0.034, 1.665), 0.158, 0.164)],
           "ToileCiree", cotes=20, ferme=False)
    MATERIAUX["ToileCiree"].use_backface_culling = False


def porteur_torse():
    haut, milieu, bassin = "DEF-spine.003", "DEF-spine.002", "DEF-hips"
    profil(haut, [((0, 0.012, 1.200), 0.184, 0.148), ((0, 0.018, 1.340), 0.206, 0.160), ((0, 0.020, 1.450), 0.196, 0.152), ((0, 0.016, 1.530), 0.120, 0.120)],
           "ToileCiree", cotes=20)
    profil(milieu, [((0, 0.006, 1.010), 0.170, 0.144), ((0, 0.008, 1.110), 0.172, 0.146), ((0, 0.012, 1.225), 0.186, 0.152)], "ToileCiree", cotes=20)
    # La pèlerine sur les épaules, et la boutonnière.
    profil(haut, [((0, 0.022, 1.330), 0.250, 0.206), ((0, 0.022, 1.420), 0.238, 0.186), ((0, 0.018, 1.520), 0.150, 0.140)], "CuirSombre", cotes=22, ferme=False)
    MATERIAUX["CuirSombre"].use_backface_culling = False
    for h in (1.030, 1.120, 1.210):
        coque(milieu, (0.030, -0.146, h), (0.014, 0.010, 0.014), "Rouille", segments=8, anneaux=6)
    profil(bassin, [((0, 0.006, 0.965), 0.176, 0.150), ((0, 0.006, 1.020), 0.176, 0.150)], "Cuir", cotes=20)
    boite(bassin, (0, -0.152, 0.992), (0.060, 0.018, 0.058), "Rouille", biseau=0.008)
    # Le long manteau, fendu devant.
    jupe(1.000, 0.170, (0.200, 0.172), (0.330, 0.320), "ToileCiree", fente=0.35, dechire=0.13, plis=8, cotes=44, rangs=12)
    # Le harnais qui tient la perche : un bât de bois et de fer dans le dos.
    boite(haut, (0, 0.215, 1.360), (0.170, 0.070, 0.330), "Bois", biseau=0.012)
    for h in (1.250, 1.460):
        boite(haut, (0, 0.226, h), (0.190, 0.080, 0.032), "Rouille", biseau=0.006)
    # La perche : elle monte, passe au-dessus du chapeau et se courbe vers l'avant.
    points = [(0, 0.250, 1.220), (0, 0.262, 1.700), (0, 0.250, 2.120), (0, 0.170, 2.400), (0, 0.020, 2.590), (0, -0.160, 2.650), (0, -0.300, 2.610), tuple(LANTERNE + Vector((0, 0, 0.300)))]
    branche(haut, points, [0.032, 0.030, 0.027, 0.025, 0.023, 0.021, 0.018, 0.012], "AcierSombre")
    for p in points[1:5]:
        coque(haut, p, (0.042, 0.042, 0.036), "Rouille", segments=10, anneaux=8)
    porteur_lanterne(haut)


def porteur_lanterne(os_):
    """Une grosse lanterne de fer à six pans, un cristal du Néant dedans."""
    c = LANTERNE
    # Un anneau, un toit en pointe, le fond, six montants.
    tube(os_, c + Vector((0, 0, 0.210)), c + Vector((0, 0, 0.300)), 0.012, 0.012, "Rouille", cotes=8)
    profil(os_, [(c + Vector((0, 0, 0.130)), 0.170, 0.170), (c + Vector((0, 0, 0.150)), 0.160, 0.160), (c + Vector((0, 0, 0.225)), 0.050, 0.050)], "AcierSombre", cotes=6, lisse=False)
    profil(os_, [(c + Vector((0, 0, -0.170)), 0.090, 0.090), (c + Vector((0, 0, -0.140)), 0.140, 0.140), (c + Vector((0, 0, -0.115)), 0.140, 0.140)], "AcierSombre", cotes=6, lisse=False)
    for i in range(6):
        a = math.tau * i / 6
        d = Vector((math.cos(a), math.sin(a), 0))
        tube(os_, c + d * 0.128 + Vector((0, 0, -0.120)), c + d * 0.142 + Vector((0, 0, 0.140)), 0.011, 0.011, "Rouille", cotes=6)
    tube(os_, c + Vector((0, 0, -0.170)), c + Vector((0, 0, -0.230)), 0.030, 0.0, "Rouille", cotes=6)
    eclat(os_, c + Vector((0, 0, -0.120)), c + Vector((0.010, 0, 0.110)), 0.046, "Braise")
    eclat(os_, c + Vector((0.030, 0.010, -0.120)), c + Vector((0.085, 0.030, 0.020)), 0.026, "Braise")
    eclat(os_, c + Vector((-0.030, -0.010, -0.120)), c + Vector((-0.080, -0.030, 0.000)), 0.024, "Braise")


def porteur_bras():
    def cote(c, suffixe):
        bras, avant, main = "DEF-upper_arm" + suffixe, "DEF-forearm" + suffixe, "DEF-hand" + suffixe
        y, z = 0.070, 1.441
        profil(bras, [((c * 0.215, y, z), 0.098, 0.096), ((c * 0.350, y, z), 0.084, 0.080), ((c * 0.495, y, z), 0.074, 0.072)], "ToileCiree", axe='X', cotes=14)
        profil(avant, [((c * 0.475, y, z), 0.074, 0.072), ((c * 0.640, y, z - 0.006), 0.074, 0.078), ((c * 0.770, y, z - 0.014), 0.078, 0.092)], "ToileCiree", axe='X', cotes=14)
        profil(avant, [((c * 0.735, y, z - 0.012), 0.080, 0.094), ((c * 0.775, y, z - 0.014), 0.081, 0.095)], "CuirSombre", axe='X', cotes=14)
        coque(main, (c * 0.845, 0.070, z + 0.008), (0.062, 0.052, 0.034), "CuirSombre")
    gauche_et_droite(cote)


def porteur_jambes():
    def cote(c, suffixe):
        tibia, pied = "DEF-shin" + suffixe, "DEF-foot" + suffixe
        x = c * 0.089
        profil(tibia, [((x, 0.032, 0.080), 0.060, 0.070), ((x, 0.022, 0.300), 0.068, 0.076), ((x, 0.012, 0.450), 0.074, 0.080)], "CuirSombre", cotes=12)
        boite(pied, (x, -0.035, 0.045), (0.100, 0.270, 0.080), "CuirSombre", biseau=0.024)
    gauche_et_droite(cote)


def porteur_crochet():
    """Un crochet de mine : un manche court, un bec d'acier recourbé."""
    main = "DEF-hand.R"
    x, z = POING_X, POING_Z
    tube(main, (x, 0.170, z), (x, -0.420, z), 0.018, 0.020, "Bois", cotes=8, lisse=True)
    for k in range(4):
        tube(main, (x, 0.120 - k * 0.055, z), (x, 0.090 - k * 0.055, z), 0.024, 0.024, "CuirSombre", cotes=8, lisse=True)
    tube(main, (x, -0.380, z), (x, -0.460, z), 0.028, 0.026, "Rouille", cotes=8, lisse=True)
    branche(main, [(x, -0.440, z), (x, -0.560, z + 0.010), (x, -0.640, z - 0.030), (x, -0.655, z - 0.110), (x, -0.610, z - 0.190), (x, -0.550, z - 0.215)],
            [0.022, 0.021, 0.019, 0.016, 0.011, 0.0], "AcierSombre")


def faire_le_porte_lanterne(corps, _squelette):
    colorier_le_corps(corps, ["Gambison", "Noir"], lambda nom, est_une_articulation: "Noir" if est_une_articulation else "Gambison")
    porteur_tete()
    porteur_torse()
    porteur_bras()
    porteur_jambes()
    porteur_crochet()


GESTES_PORTE_LANTERNE = [
    ("repos-loop", 1, "Idle_Loop", 0, 60),
    ("marche-loop", 1, "Walk_Loop", 0, 32),
    ("preparation", 1, "Sword_Attack", 0, 9),
    ("attaque", 1, "Sword_Attack", 9, 37),
    ("touche", 1, "Hit_Chest", 0, 8),
    ("etourdi-loop", 2, "Idle_Shield_Break", 0, 25),
    ("mort", 1, "Death01", 0, 57),
    ("apparition", 1, "Walk_Loop", 0, 32),
]
