# La ville d'accueil : un bourg fortifié, en plein jour, où l'on arrive au
# lancement du jeu. C'est le contraire du château en ruine : tout est vieux et
# vécu, mais propre, entretenu, habité.
#
# Même méthode que la cour (voir cour.py et atelier.py) : des formes simples
# posées à la main, dans la palette du jeu, plus quelques couleurs chaudes.
#
# Pour refaire le fichier :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/ville_accueil.py -- assets/modeles/decor
#
# Il en sort, dans assets/modeles/decor/ville_accueil/ :
#   ville_accueil.glb   toute la ville, plus un objet « Collisions-colonly » :
#                       des boîtes invisibles que Godot transforme tout seul en
#                       murs solides (le suffixe -colonly veut dire « seulement
#                       une collision, rien à dessiner »).
#
# Le plan (en mètres, X vers la droite, Y vers le nord, Z vers le haut ;
# dans Godot, le nord est du côté -Z) :
#   - les remparts font un carré de 60 m, la porte est au sud (Y = -31) ;
#   - la place des portails est au milieu (0, 0), avec l'arche vide ;
#   - l'armurier est à l'ouest (-24, -1), l'écurie à l'est (24, 4) ;
#   - la fontaine est au sud-ouest de la grand-rue (-8, -16).
# Si on déplace un lieu ici, on déplace aussi son Marker3D dans
# `scenes/zones/ville_accueil/ville_accueil.tscn`.

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import atelier
from atelier import boite, creer_materiaux, exporter, reunir, tube

if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 1:
    DOSSIER = sys.argv[sys.argv.index("--") + 1]
else:
    DOSSIER = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "decor")
DOSSIER_SORTIE = os.path.join(DOSSIER, "ville_accueil")

# --- Les couleurs de la ville ----------------------------------------------
# Chaudes et passées : bois brut, enduit crème, tuiles, pierre dorée.
# Rien de saturé : les couleurs vives restent à la magie et au feu.
# Chaque ligne : (rouge, vert, bleu) en valeurs « linéaires » de Blender,
# rugosité (jamais sous 0,6, sauf le métal et l'eau), métal.
COULEURS_VILLE = {
    "BoisBrut":      ((0.102, 0.056, 0.030), 0.85, 0.0),   # #5a4330
    "BoisClair":     ((0.190, 0.120, 0.065), 0.85, 0.0),
    "BoisGris":      ((0.120, 0.100, 0.080), 0.90, 0.0),   # le bois vieilli dehors
    "Ecorce":        ((0.055, 0.042, 0.030), 0.95, 0.0),
    "Enduit":        ((0.450, 0.390, 0.290), 0.95, 0.0),   # crème
    "EnduitOcre":    ((0.400, 0.290, 0.165), 0.95, 0.0),
    "EnduitRose":    ((0.420, 0.310, 0.250), 0.95, 0.0),
    "Tuile":         ((0.300, 0.105, 0.050), 0.85, 0.0),
    "TuileSombre":   ((0.200, 0.070, 0.038), 0.88, 0.0),
    "TuileClaire":   ((0.380, 0.160, 0.080), 0.85, 0.0),
    "Ardoise":       ((0.060, 0.064, 0.075), 0.70, 0.0),
    "ArdoiseClaire": ((0.090, 0.095, 0.108), 0.70, 0.0),
    "Bardeau":       ((0.130, 0.090, 0.060), 0.90, 0.0),
    "PierreChaude":  ((0.260, 0.220, 0.170), 0.92, 0.0),
    "PierreChaudeClaire": ((0.330, 0.290, 0.230), 0.92, 0.0),
    "PierreChaudeSombre": ((0.170, 0.145, 0.115), 0.94, 0.0),
    "Pave":          ((0.170, 0.150, 0.125), 0.90, 0.0),
    "PaveClair":     ((0.230, 0.200, 0.165), 0.90, 0.0),
    "PaveSombre":    ((0.110, 0.100, 0.085), 0.92, 0.0),
    "DalleGravee":   ((0.300, 0.280, 0.245), 0.88, 0.0),
    "DalleGraveeSombre": ((0.220, 0.205, 0.180), 0.90, 0.0),
    "Gravure":       ((0.080, 0.075, 0.068), 0.95, 0.0),
    "TerreBattue":   ((0.190, 0.140, 0.085), 1.00, 0.0),
    "Herbe":         ((0.085, 0.150, 0.040), 1.00, 0.0),
    "HerbeSombre":   ((0.055, 0.100, 0.030), 1.00, 0.0),
    "Feuillage":     ((0.050, 0.110, 0.028), 0.90, 0.0),
    "FeuillageClair": ((0.090, 0.165, 0.040), 0.90, 0.0),
    "FeuillageSombre": ((0.030, 0.070, 0.022), 0.92, 0.0),
    "TissuRouge":    ((0.195, 0.014, 0.014), 0.95, 0.0),   # #7a1f1f, passé
    "TissuOcre":     ((0.380, 0.240, 0.070), 0.95, 0.0),
    "TissuBleu":     ((0.100, 0.155, 0.220), 0.95, 0.0),   # bleu délavé
    "TissuCreme":    ((0.550, 0.500, 0.400), 0.95, 0.0),
    "VoletBleu":     ((0.075, 0.115, 0.150), 0.85, 0.0),
    "VoletRouge":    ((0.150, 0.030, 0.022), 0.85, 0.0),
    "VoletVert":     ((0.060, 0.090, 0.050), 0.85, 0.0),
    "Fenetre":       ((0.014, 0.017, 0.022), 0.60, 0.0),
    "TerreCuite":    ((0.300, 0.110, 0.050), 0.90, 0.0),
    "FleurRouge":    ((0.330, 0.040, 0.030), 0.80, 0.0),
    "FleurJaune":    ((0.500, 0.340, 0.060), 0.80, 0.0),
    "FleurMauve":    ((0.240, 0.120, 0.260), 0.80, 0.0),
    "Legume":        ((0.150, 0.220, 0.060), 0.80, 0.0),
    "Pomme":         ((0.300, 0.060, 0.035), 0.70, 0.0),
    "Courge":        ((0.450, 0.200, 0.040), 0.80, 0.0),
    "Corne":         ((0.420, 0.320, 0.180), 0.60, 0.0),   # le « verre » des lanternes
    "Charbon":       ((0.018, 0.016, 0.015), 0.95, 0.0),
    "Eau":           ((0.030, 0.055, 0.060), 0.15, 0.0),   # l'eau brille : seule exception
    "Fer":           ((0.110, 0.110, 0.115), 0.55, 1.0),
}
PIERRES = ["PierreChaude", "PierreChaude", "PierreChaudeClaire", "PierreChaudeSombre"]
PAVES = ["Pave", "Pave", "PaveClair", "PaveSombre"]

# La taille de la ville : les remparts sont à cette distance du milieu.
BORD = 31.0
EPAISSEUR_REMPART = 2.2
HAUT_REMPART = 7.2
LARGEUR_PORTE = 4.4

PIECES = []        # Ce qu'on voit.
COLLISIONS = []    # Ce qui arrête le héros (boîtes invisibles).
REPERE = Matrix.Identity(4)   # Le repère du bâtiment en cours de construction.


# --- Les outils -------------------------------------------------------------

def placer(x=0.0, y=0.0, angle=0.0):
    """Les pièces suivantes sont posées dans le repère d'un bâtiment :
    son milieu en (x, y), tourné de `angle` degrés. Le devant d'un bâtiment
    regarde vers -Y (angle 0 = il regarde le sud)."""
    global REPERE
    REPERE = Matrix.Translation((x, y, 0.0)) @ Matrix.Rotation(math.radians(angle), 4, 'Z')


def b(centre, taille, materiau, tourne=(0, 0, 0), biseau=0.02, effile=(1.0, 1.0)):
    return boite("decor", centre, taille, materiau, tourne=tourne, biseau=biseau,
                 effile=effile, repere=REPERE, liste=PIECES)


def t(depart, arrivee, rayon_depart, rayon_arrivee, materiau, cotes=10, lisse=True):
    return tube("decor", depart, arrivee, rayon_depart, rayon_arrivee, materiau,
                cotes=cotes, lisse=lisse, repere=REPERE, liste=PIECES)


def solide(centre, taille, tourne_z=0.0):
    """Une boîte invisible qui arrête le héros (dans le repère en cours)."""
    boite("decor", centre, taille, "Pierre", tourne=(0, 0, tourne_z), biseau=0.0,
          repere=REPERE, liste=COLLISIONS)


def boule(centre, rayons, materiau, finesse=2, bosses=0.0, lisse=True):
    """Une boule (feuillage, sac, tas de foin). `bosses` la rend irrégulière."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=finesse, radius=1.0)
    for sommet in bm.verts:
        k = 1.0 + random.uniform(-bosses, bosses)
        sommet.co.x *= rayons[0] * k
        sommet.co.y *= rayons[1] * k
        sommet.co.z *= rayons[2] * k
    bm.transform(REPERE @ Matrix.Translation(Vector(centre)))
    return atelier._finir(bm, "decor", materiau, lisse, PIECES)


def secteur(r1, r2, a1, a2, z0, z1, materiau, segments=4, cx=0.0, cy=0.0):
    """Un morceau d'anneau (une dalle courbe, une margelle) entre les rayons
    r1 et r2, les angles a1 et a2 (en radians), les hauteurs z0 et z1."""
    bm = bmesh.new()
    angles = [a1 + (a2 - a1) * i / segments for i in range(segments + 1)]

    def anneau(r, z):
        return [bm.verts.new((cx + r * math.cos(a), cy + r * math.sin(a), z)) for a in angles]
    ib, ob, it, ot = anneau(r1, z0), anneau(r2, z0), anneau(r1, z1), anneau(r2, z1)
    for i in range(segments):
        bm.faces.new((it[i], ot[i], ot[i + 1], it[i + 1]))
        bm.faces.new((ib[i + 1], ob[i + 1], ob[i], ib[i]))
        bm.faces.new((ob[i], ob[i + 1], ot[i + 1], ot[i]))
        bm.faces.new((ib[i + 1], ib[i], it[i], it[i + 1]))
    bm.faces.new((ib[0], ob[0], ot[0], it[0]))
    bm.faces.new((ib[-1], it[-1], ot[-1], ob[-1]))
    bm.transform(REPERE)
    return atelier._finir(bm, "decor", materiau, False, PIECES)


def piece_de_bois(depart, arrivee, epaisseur, materiau="BoisBrut", plan="x"):
    """Une poutre droite entre deux points d'une façade.
    plan « x » : la façade est le plan X-Z (devant, derrière) ;
    plan « y » : la façade est le plan Y-Z (les côtés)."""
    d, a = Vector(depart), Vector(arrivee)
    milieu = (d + a) / 2
    longueur = (a - d).length
    if plan == "x":
        angle = math.degrees(math.atan2(a.x - d.x, a.z - d.z))
        b(milieu, (epaisseur, 0.07, longueur), materiau, tourne=(0, angle, 0), biseau=0.01)
    else:
        angle = math.degrees(math.atan2(-(a.y - d.y), a.z - d.z))
        b(milieu, (0.07, epaisseur, longueur), materiau, tourne=(angle, 0, 0), biseau=0.01)


# --- Le sol -----------------------------------------------------------------

def est_pave(x, y):
    """Vrai là où la ville est pavée : la grand-rue, la place, les deux rues
    vers l'armurier et l'écurie, le tour de la fontaine et le marché."""
    if abs(x) < 3.6 and -BORD - 1.0 < y < -10.0:
        return True                               # La grand-rue, de la porte à la place.
    if math.hypot(x, y) < 13.0:
        return True                               # La place des portails.
    if -18.5 < x < -10.0 and -5.0 < y < 3.0:
        return True                               # La rue de l'armurier.
    if 10.0 < x < 18.0 and -2.0 < y < 8.0:
        return True                               # La rue de l'écurie.
    if math.hypot(x + 8.0, y + 16.0) < 4.6:
        return True                               # Le tour de la fontaine.
    if 3.0 < x < 8.0 and -19.0 < y < -11.0:
        return True                               # Le marché.
    return False


def sol():
    # Dehors : une prairie, et une route de terre qui part de la porte.
    b((0, 0, -0.35), (400, 400, 0.6), "Herbe", biseau=0.0)
    b((0, -BORD - 30.0, -0.04), (5.0, 60.0, 0.1), "TerreBattue", biseau=0.0)
    # Dedans : de la terre battue.
    b((0, 0, -0.06), (BORD * 2, BORD * 2, 0.1), "TerreBattue", biseau=0.0)
    # Des touffes d'herbe au pied des murs et des maisons.
    for _ in range(260):
        x, y = random.uniform(-BORD + 1, BORD - 1), random.uniform(-BORD + 1, BORD - 1)
        if est_pave(x, y) or (abs(x) < 26 and abs(y) < 26 and random.random() < 0.7):
            continue
        for _ in range(3):
            hx, hy = x + random.uniform(-0.3, 0.3), y + random.uniform(-0.3, 0.3)
            t((hx, hy, -0.02), (hx + random.uniform(-0.08, 0.08), hy, random.uniform(0.15, 0.32)),
              0.06, 0.0, random.choice(("Herbe", "HerbeSombre")), cotes=4, lisse=False)
    paves()


def paves():
    """Des pavés irréguliers, posés en rangées décalées (pas de damier) :
    chacun a sa longueur, sa teinte, et penche un tout petit peu."""
    y = -BORD - 1.0
    while y < 14.0:
        x = -20.0 + random.uniform(0.0, 0.5)
        profondeur = random.uniform(0.36, 0.46)
        while x < 20.0:
            longueur = random.uniform(0.38, 0.78)
            cx, cy = x + longueur / 2, y + profondeur / 2
            if est_pave(cx, cy) and math.hypot(cx, cy) > 7.3:
                b((cx, cy, 0.005 + random.uniform(-0.012, 0.012)),
                  (longueur - 0.05, profondeur - 0.05, 0.10), random.choice(PAVES),
                  tourne=(random.uniform(-1.5, 1.5), random.uniform(-1.5, 1.5), random.uniform(-3, 3)),
                  biseau=0.035)
            x += longueur
        y += profondeur


# --- Les remparts -----------------------------------------------------------

def tour(x, y, rayon, hauteur, avec_banniere=None):
    """Une tour ronde en pierre, crénelée, coiffée d'un toit pointu d'ardoise."""
    placer()
    z = 0.0
    rangee = 0
    while z < hauteur - 0.01:
        haut = min(0.9, hauteur - z)
        r = rayon + (0.25 if rangee == 0 else 0.0)            # La base est plus large.
        t((x, y, z), (x, y, z + haut - 0.03), r, r, random.choice(PIERRES), cotes=20)
        z += haut
        rangee += 1
    t((x, y, hauteur - 0.4), (x, y, hauteur), rayon + 0.18, rayon + 0.18, "PierreChaudeSombre", cotes=20)
    # Les créneaux.
    for i in range(12):
        a = i * math.tau / 12
        b((x + math.cos(a) * (rayon - 0.05), y + math.sin(a) * (rayon - 0.05), hauteur + 0.45),
          (0.9, 0.5, 0.9), random.choice(PIERRES), tourne=(0, 0, math.degrees(a) + 90), biseau=0.04)
    # Des meurtrières, tout autour.
    for i in range(8):
        a = i * math.tau / 8 + 0.3
        for zz in (2.6, 5.8):
            b((x + math.cos(a) * (rayon + 0.02), y + math.sin(a) * (rayon + 0.02), zz),
              (0.16, 0.12, 1.1), "Fenetre", tourne=(0, 0, math.degrees(a) + 90), biseau=0.0)
    # Le toit : des bandes d'ardoise de plus en plus étroites.
    base, sommet = hauteur + 0.55, hauteur + 0.55 + rayon * 2.1
    bandes = 7
    for i in range(bandes):
        z0 = base + (sommet - base) * i / bandes
        z1 = base + (sommet - base) * (i + 1) / bandes
        r0 = (rayon + 0.55) * (1 - i / bandes)
        r1 = (rayon + 0.55) * (1 - (i + 1) / bandes)
        t((x, y, z0), (x, y, z1 + 0.05), r0, max(r1, 0.0), random.choice(("Ardoise", "ArdoiseClaire")),
          cotes=20)
    t((x, y, sommet), (x, y, sommet + 1.3), 0.03, 0.02, "Fer", cotes=6)
    if avec_banniere is not None:
        # Un fanion au bout de la flèche.
        b((x + 0.45, y, sommet + 1.05), (0.85, 0.02, 0.4), avec_banniere, biseau=0.0)
    solide((x, y, hauteur / 2), (rayon * 1.8, rayon * 1.8, hauteur))


def remparts():
    placer()
    demi = EPAISSEUR_REMPART / 2
    for cote in range(4):
        for rangee in range(8):
            decalage = 1.0 if rangee % 2 else 0.0
            position = -BORD - 1.0 + decalage
            z = rangee * 0.9 + 0.45
            while position <= BORD + 1.0:
                if cote == 1 and abs(position) < 3.6:     # La porte (au sud).
                    position += 2.0
                    continue
                longueur = random.uniform(1.88, 1.97)
                materiau = random.choice(PIERRES)
                if cote == 0:
                    b((position, BORD, z), (longueur, EPAISSEUR_REMPART, 0.86), materiau, biseau=0.04)
                elif cote == 1:
                    b((position, -BORD, z), (longueur, EPAISSEUR_REMPART, 0.86), materiau, biseau=0.04)
                else:
                    xx = BORD if cote == 2 else -BORD
                    b((xx, position, z), (EPAISSEUR_REMPART, longueur, 0.86), materiau, biseau=0.04)
                position += 2.0
        # Les créneaux, du côté de dehors, et le chemin de ronde.
        position = -BORD
        while position <= BORD:
            if not (cote == 1 and abs(position) < 3.6):
                if cote < 2:
                    yy = (BORD + demi - 0.25) * (1 if cote == 0 else -1)
                    b((position, yy, HAUT_REMPART + 0.45), (1.0, 0.5, 0.9), random.choice(PIERRES), biseau=0.04)
                else:
                    xx = (BORD + demi - 0.25) * (1 if cote == 2 else -1)
                    b((xx, position, HAUT_REMPART + 0.45), (0.5, 1.0, 0.9), random.choice(PIERRES), biseau=0.04)
            position += 2.0
    # Le bandeau de pierre claire en haut du mur, côté ville.
    for signe in (-1, 1):
        b((0, signe * (BORD - demi - 0.05), HAUT_REMPART - 0.1), (BORD * 2, 0.25, 0.22), "PierreChaudeClaire",
          biseau=0.03)
        b((signe * (BORD - demi - 0.05), 0, HAUT_REMPART - 0.1), (0.25, BORD * 2, 0.22), "PierreChaudeClaire",
          biseau=0.03)
    porte()
    for sx in (-1, 1):
        tour(sx * 6.6, -BORD, 3.0, 11.0, "TissuRouge")         # Les deux tours de la porte.
    for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        tour(sx * BORD, sy * BORD, 2.6, 9.6, "TissuBleu" if sy > 0 else None)
    # Les murs invisibles : quatre côtés, la porte reste ouverte... mais
    # fermée plus loin par une herse invisible (on ne sort pas de la ville).
    placer()
    epais = EPAISSEUR_REMPART
    solide((0, BORD, 4), (BORD * 2 + 4, epais, 8))
    solide((BORD, 0, 4), (epais, BORD * 2 + 4, 8))
    solide((-BORD, 0, 4), (epais, BORD * 2 + 4, 8))
    for sx in (-1, 1):
        solide((sx * (BORD + 3.6) / 2, -BORD, 4), (BORD - 3.6 + 2, epais, 8))
    solide((0, -BORD - 1.5, 4), (LARGEUR_PORTE + 2, 0.6, 8))


def porte():
    """La porte de la ville : une voûte en plein cintre dans un massif de
    pierre, deux battants de bois ouverts, une herse levée."""
    placer()
    demi_largeur = LARGEUR_PORTE / 2
    centre_voute = 3.1
    # Le massif, en petits blocs, troué par la voûte.
    z = 0.0
    rangee = 0
    while z < HAUT_REMPART:
        x = -3.6 + (0.35 if rangee % 2 else 0.0)
        while x < 3.6:
            longueur = min(random.uniform(0.6, 0.8), 3.6 - x)
            cx, cz = x + longueur / 2, z + 0.225
            dans_la_porte = abs(cx) < demi_largeur + 0.05 and (
                cz < centre_voute or cx * cx + (cz - centre_voute) ** 2 < (demi_largeur + 0.55) ** 2)
            if not dans_la_porte and longueur > 0.15:
                b((cx, -BORD, cz), (longueur - 0.03, EPAISSEUR_REMPART + 0.1, 0.42), random.choice(PIERRES),
                  biseau=0.03)
            x += longueur
        z += 0.45
        rangee += 1
    # Les claveaux de la voûte, en pierre claire.
    for i in range(13):
        a = math.pi * i / 12
        cx = math.cos(a) * (demi_largeur + 0.28)
        cz = centre_voute + math.sin(a) * (demi_largeur + 0.28)
        b((cx, -BORD, cz), (0.32, EPAISSEUR_REMPART + 0.2, 0.62), "PierreChaudeClaire",
          tourne=(0, 90 - math.degrees(a), 0), biseau=0.03)
    # Le seuil.
    b((0, -BORD, 0.03), (LARGEUR_PORTE, EPAISSEUR_REMPART, 0.12), "PierreChaudeSombre", biseau=0.03)
    # Les deux battants, ouverts vers l'intérieur et collés au mur.
    for sx in (-1, 1):
        x = sx * (demi_largeur + 0.12)
        for i in range(5):
            b((x, -BORD + 1.15 + 0.22 + i * 0.42, 1.9), (0.1, 0.41, 3.8),
              random.choice(("BoisBrut", "BoisBrut", "BoisClair")), biseau=0.01)
        for zz in (0.7, 1.9, 3.1):
            b((x + sx * 0.06, -BORD + 2.2, zz), (0.03, 2.1, 0.12), "Fer", biseau=0.005)
    # La herse levée : on voit seulement ses pointes sous la voûte.
    for i in range(9):
        x = -demi_largeur + 0.3 + i * (LARGEUR_PORTE - 0.6) / 8
        t((x, -BORD - 0.6, 4.2), (x, -BORD - 0.6, 5.6), 0.04, 0.04, "Fer", cotes=6)
        t((x, -BORD - 0.6, 4.0), (x, -BORD - 0.6, 4.2), 0.0, 0.05, "Fer", cotes=6)
    b((0, -BORD - 0.6, 4.5), (LARGEUR_PORTE - 0.4, 0.06, 0.08), "Fer", biseau=0.005)


def banniere(x, y, angle, couleur, hauteur_haut=6.6, longueur=3.4, motif="TissuOcre"):
    """Une longue bannière de tissu pendue au mur, avec un motif au milieu.
    Elle fait quelques plis (des bandes un peu décalées)."""
    placer(x, y, angle)
    b((0, -0.15, hauteur_haut + 0.05), (1.6, 0.08, 0.08), "BoisBrut", biseau=0.01)
    for bout in (-0.85, 0.85):
        boule((bout, -0.15, hauteur_haut + 0.05), (0.06, 0.06, 0.06), "Laiton", finesse=1)
    bandes = 6
    for i in range(bandes):
        cx = -0.7 + (i + 0.5) * 1.4 / bandes
        pli = 0.05 * math.sin(i * 1.9)
        long_ = longueur - (0.35 if i in (0, bandes - 1) else 0.0) * 0  # Le bas est en pointe.
        long_ = longueur - abs(cx) * 0.6
        b((cx, -0.2 + pli, hauteur_haut - long_ / 2), (1.4 / bandes + 0.01, 0.02, long_), couleur, biseau=0.0)
    # Le motif : une bande et un losange.
    b((0, -0.235, hauteur_haut - 0.5), (1.42, 0.02, 0.14), motif, biseau=0.0)
    b((0, -0.235, hauteur_haut - 1.45), (0.55, 0.02, 0.55), motif, tourne=(0, 45, 0), biseau=0.0)
    b((0, -0.245, hauteur_haut - 1.45), (0.25, 0.02, 0.25), couleur, tourne=(0, 45, 0), biseau=0.0)


# --- Les maisons ------------------------------------------------------------

def fenetre(cx, y_face, zc, sens, volets, largeur=0.75, hauteur=1.0, jardiniere=False):
    """Une fenêtre sur une façade (plan X-Z) : vitre sombre, cadre, croisée,
    deux volets ouverts. `sens` : -1 si la façade regarde -Y, +1 sinon."""
    y = y_face
    b((cx, y, zc), (largeur, 0.05, hauteur), "Fenetre", biseau=0.0)
    for dx in (-1, 1):
        b((cx + dx * (largeur / 2 + 0.03), y + sens * 0.03, zc), (0.07, 0.07, hauteur + 0.1), "BoisBrut", biseau=0.01)
    for dz in (-1, 1):
        b((cx, y + sens * 0.03, zc + dz * (hauteur / 2 + 0.03)), (largeur + 0.14, 0.07, 0.07), "BoisBrut",
          biseau=0.01)
    b((cx, y + sens * 0.035, zc), (0.04, 0.04, hauteur), "BoisBrut", biseau=0.0)          # La croisée.
    b((cx, y + sens * 0.035, zc + 0.12), (largeur, 0.04, 0.04), "BoisBrut", biseau=0.0)
    if volets:
        for dx in (-1, 1):
            vx = cx + dx * (largeur / 2 + 0.07 + largeur / 4)
            b((vx, y + sens * 0.05, zc), (largeur / 2, 0.035, hauteur), volets, biseau=0.006)
            for dz in (-0.3, 0.3):
                b((vx, y + sens * 0.075, zc + dz * hauteur), (largeur / 2 - 0.04, 0.02, 0.07), volets, biseau=0.0)
    if jardiniere:
        jy = y + sens * 0.2
        b((cx, jy, zc - hauteur / 2 - 0.12), (largeur + 0.1, 0.26, 0.2), "BoisBrut", biseau=0.01)
        for i in range(5):
            fx = cx - largeur / 2 + 0.08 + i * (largeur - 0.16) / 4
            boule((fx, jy, zc - hauteur / 2 + 0.03), (0.11, 0.1, 0.1), "Feuillage", finesse=1, bosses=0.2)
            boule((fx + 0.04, jy + sens * 0.06, zc - hauteur / 2 + 0.1), (0.04, 0.04, 0.04),
                  random.choice(("FleurRouge", "FleurJaune", "FleurMauve")), finesse=1)


def pot_de_fleurs(x, y, taille=1.0):
    t((x, y, 0.0), (x, y, 0.34 * taille), 0.15 * taille, 0.21 * taille, "TerreCuite", cotes=10)
    t((x, y, 0.32 * taille), (x, y, 0.36 * taille), 0.22 * taille, 0.22 * taille, "TerreCuite", cotes=10)
    boule((x, y, 0.48 * taille), (0.24 * taille, 0.24 * taille, 0.2 * taille), "Feuillage", finesse=1, bosses=0.25)
    couleur = random.choice(("FleurRouge", "FleurJaune", "FleurMauve"))
    for _ in range(5):
        a = random.uniform(0, math.tau)
        boule((x + math.cos(a) * 0.15 * taille, y + math.sin(a) * 0.15 * taille, 0.58 * taille),
              (0.045, 0.045, 0.04), couleur, finesse=1)


def lanterne_murale(x, y, z, sens):
    """Une lanterne de fer pendue à une potence, sur une façade (plan X-Z)."""
    b((x, y, z + 0.25), (0.08, 0.04, 0.3), "Fer", biseau=0.005)
    b((x, y + sens * 0.22, z + 0.35), (0.03, 0.44, 0.03), "Fer", biseau=0.0)
    lanterne(x, y + sens * 0.42, z - 0.15)


def lanterne(x, y, z):
    """Une lanterne de fer et de corne (éteinte : il fait jour)."""
    b((x, y, z), (0.2, 0.2, 0.3), "Corne", biseau=0.01)
    for dx, dy in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        b((x + dx * 0.1, y + dy * 0.1, z), (0.025, 0.025, 0.32), "Fer", biseau=0.0)
    b((x, y, z - 0.17), (0.24, 0.24, 0.04), "Fer", biseau=0.005)
    t((x, y, z + 0.15), (x, y, z + 0.3), 0.15, 0.03, "Fer", cotes=8, lisse=False)
    t((x, y, z + 0.3), (x, y, z + 0.38), 0.025, 0.025, "Fer", cotes=6)


def maison(x, y, angle, L=7.0, P=6.0, etages=1, toit="Tuile", enduit="Enduit", volets="VoletBleu",
           avec_cheminee=True, devanture=None):
    """Une maison à colombages : rez-de-chaussée en pierre, un ou deux
    étages en encorbellement (ils dépassent un peu sur la rue), colombages de
    bois brut sur enduit, toit à deux pentes en tuiles ou en ardoise.
    `devanture` : une couleur de tissu pour un auvent de boutique, ou None."""
    placer(x, y, angle)
    H0, HE, DEB = 3.0, 2.7, 0.35
    tuiles = {"Tuile": ("Tuile", "Tuile", "TuileSombre", "TuileClaire"),
              "Ardoise": ("Ardoise", "Ardoise", "ArdoiseClaire")}[toit]

    # Le rez-de-chaussée en pierre, et ses chaînages d'angle.
    b((0, 0, H0 / 2), (L, P, H0), "PierreChaude", biseau=0.04)
    for sx in (-1, 1):
        for sy in (-1, 1):
            for k in range(6):
                long_x, long_y = (0.62, 0.46) if k % 2 else (0.46, 0.62)
                b((sx * (L / 2 - long_x / 2 + 0.03), sy * (P / 2 - long_y / 2 + 0.03), 0.25 + k * 0.5),
                  (long_x, long_y, 0.46), "PierreChaudeClaire", biseau=0.03)
    # Quelques pierres qui ressortent : on devine l'appareil du mur.
    for _ in range(int(L * 2.2)):
        sy = random.choice((-1, 1))
        b((random.uniform(-L / 2 + 0.7, L / 2 - 0.7), sy * (P / 2 + 0.01), random.uniform(0.3, H0 - 0.4)),
          (random.uniform(0.35, 0.6), 0.04, random.uniform(0.2, 0.3)), random.choice(PIERRES), biseau=0.01)
    # La porte, sur la rue (-Y), et son encadrement de pierre.
    porte_x = -L / 2 + 1.4
    yf = -P / 2
    b((porte_x, yf - 0.02, 1.15), (1.15, 0.08, 2.3), "BoisBrut", biseau=0.01)
    for i in range(4):
        b((porte_x - 0.42 + i * 0.28, yf - 0.06, 1.15), (0.25, 0.03, 2.25),
          random.choice(("BoisBrut", "BoisClair")), biseau=0.005)
    for dz in (0.5, 1.8):
        b((porte_x, yf - 0.085, dz), (0.9, 0.02, 0.07), "Fer", biseau=0.0)
    for dx in (-1, 1):
        for k in range(5):
            b((porte_x + dx * 0.72, yf - 0.04, 0.24 + k * 0.48), (0.3 if k % 2 else 0.22, 0.1, 0.44),
              "PierreChaudeClaire", biseau=0.02)
    b((porte_x, yf - 0.05, 2.5), (1.7, 0.12, 0.34), "PierreChaudeClaire", biseau=0.02)
    # Une ou deux fenêtres à barreaux au rez-de-chaussée.
    for fx in [porte_x + 2.1 + i * 1.9 for i in range(int((L - 3.0) // 1.9))]:
        if fx > L / 2 - 0.8:
            break
        if devanture is not None:
            break
        b((fx, yf - 0.01, 1.6), (0.7, 0.05, 0.8), "Fenetre", biseau=0.0)
        b((fx, yf - 0.05, 1.12), (0.9, 0.14, 0.12), "PierreChaudeClaire", biseau=0.02)
        for i in range(3):
            t((fx - 0.2 + i * 0.2, yf - 0.06, 1.2), (fx - 0.2 + i * 0.2, yf - 0.06, 2.0), 0.015, 0.015, "Fer", cotes=5)
    # La boutique : un auvent de tissu rayé au-dessus d'un comptoir.
    if devanture is not None:
        bx = porte_x + 1.1 + (L / 2 - porte_x - 1.1) / 2
        largeur = L / 2 - porte_x - 1.6
        b((bx, yf - 0.01, 1.5), (largeur, 0.05, 1.3), "Fenetre", biseau=0.0)
        b((bx, yf - 0.3, 0.9), (largeur + 0.2, 0.6, 0.08), "BoisClair", biseau=0.01)
        b((bx, yf - 0.3, 0.45), (largeur, 0.5, 0.9), "BoisBrut", biseau=0.01)
        auvent(bx, yf, 2.45, largeur + 0.4, 1.3, devanture)
    lanterne_murale(porte_x + 0.9, yf - 0.02, 2.35, -1)

    # Les étages à colombages.
    for e in range(etages):
        z = H0 + e * HE
        prof = P + 2 * DEB
        b((0, 0, z + HE / 2), (L - 0.02, prof - 0.02, HE), enduit, biseau=0.02)
        b((0, 0, z + 0.1), (L + 0.1, prof + 0.1, 0.22), "BoisBrut", biseau=0.02)
        b((0, 0, z + HE - 0.08), (L + 0.1, prof + 0.1, 0.18), "BoisBrut", biseau=0.02)
        if e == 0:
            # Les bouts des solives sous l'encorbellement.
            n = int(L / 0.55)
            for sy in (-1, 1):
                for i in range(n + 1):
                    b((-L / 2 + 0.1 + i * (L - 0.2) / n, sy * (P / 2 + DEB / 2), z - 0.08), (0.14, DEB + 0.12, 0.16),
                      "BoisBrut", biseau=0.01)
        for sy in (-1, 1):
            yf = sy * (prof / 2 + 0.035)
            n = max(3, round(L / 1.35))
            pas = L / n
            for i in range(n + 1):
                b((-L / 2 + i * pas, yf, z + HE / 2), (0.18, 0.07, HE), "BoisBrut", biseau=0.01)
            b((0, yf, z + 1.0), (L, 0.07, 0.14), "BoisBrut", biseau=0.01)
            for i in range(n):
                cx = -L / 2 + (i + 0.5) * pas
                x0, x1 = cx - pas / 2 + 0.09, cx + pas / 2 - 0.09
                if (i + e + (1 if sy > 0 else 0)) % 2 == 0:
                    fenetre(cx, sy * (prof / 2 + 0.01), z + 1.75, sy, volets,
                            largeur=min(0.8, pas - 0.6), jardiniere=(sy < 0 and random.random() < 0.5))
                    piece_de_bois((x0, yf, z + 0.2), (cx, yf, z + 0.92), 0.13)       # Une allège en V.
                    piece_de_bois((x1, yf, z + 0.2), (cx, yf, z + 0.92), 0.13)
                else:
                    piece_de_bois((x0, yf, z + 0.2), (x1, yf, z + HE - 0.2), 0.15)  # Une croix de Saint-André.
                    piece_de_bois((x1, yf, z + 0.2), (x0, yf, z + HE - 0.2), 0.15)
        for sx in (-1, 1):
            xf = sx * (L / 2 + 0.035)
            m = max(2, round(prof / 1.5))
            pas = prof / m
            for i in range(m + 1):
                b((xf, -prof / 2 + i * pas, z + HE / 2), (0.07, 0.18, HE), "BoisBrut", biseau=0.01)
            b((xf, 0, z + 1.0), (0.07, prof, 0.14), "BoisBrut", biseau=0.01)
            for i in range(m):
                cy = -prof / 2 + (i + 0.5) * pas
                if i % 2:
                    piece_de_bois((xf, cy - pas / 2 + 0.09, z + 0.2), (xf, cy + pas / 2 - 0.09, z + HE - 0.2), 0.15,
                                  plan="y")
                elif i == m // 2 or random.random() < 0.3:
                    b((xf, cy, z + 1.75), (0.05, min(0.7, pas - 0.5), 0.9), "Fenetre", biseau=0.0)

    # Le toit à deux pentes : des rangs de tuiles qui se chevauchent.
    z0 = H0 + etages * HE
    D = P / 2 + DEB
    a = math.radians(42)
    Hr = D * math.tan(a)
    longueur_pente = D / math.cos(a)
    debord = 0.45
    for sy in (-1, 1):
        # Le dessous du toit, en planches.
        s = (longueur_pente - debord) / 2
        b((0, sy * (D - s * math.cos(a)), z0 + s * math.sin(a)), (L + 0.9, longueur_pente + debord, 0.06),
          "BoisBrut", tourne=(-sy * math.degrees(a), 0, 0), biseau=0.0)
        n = math.ceil((longueur_pente + debord) / 0.34)
        for i in range(n):
            s = -debord + 0.21 + i * 0.34
            if s > longueur_pente + 0.05:
                break
            leve = 0.07 + (i % 2) * 0.02
            yy = sy * (D - s * math.cos(a)) + sy * math.sin(a) * leve
            zz = z0 + s * math.sin(a) + math.cos(a) * leve
            b((random.uniform(-0.04, 0.04), yy, zz), (L + 0.9, 0.42, 0.07), random.choice(tuiles),
              tourne=(-sy * math.degrees(a), 0, random.uniform(-0.3, 0.3)), biseau=0.015)
    t((-(L / 2 + 0.5), 0, z0 + Hr + 0.12), (L / 2 + 0.5, 0, z0 + Hr + 0.12), 0.14, 0.14, tuiles[1], cotes=8)
    # Les pignons, avec leurs bois.
    for sx in (-1, 1):
        b((sx * (L / 2 - 0.12), 0, z0 + Hr / 2), (0.24, 2 * D, Hr), enduit, effile=(1.0, 0.002), biseau=0.0)
        xf = sx * (L / 2 + 0.0)
        piece_de_bois((xf, 0, z0), (xf, 0, z0 + Hr - 0.1), 0.18, plan="y")
        piece_de_bois((xf, -D * 0.5, z0 + 0.1), (xf, -D * 0.12, z0 + Hr * 0.8), 0.14, plan="y")
        piece_de_bois((xf, D * 0.5, z0 + 0.1), (xf, D * 0.12, z0 + Hr * 0.8), 0.14, plan="y")
        b((xf, 0, z0 + Hr * 0.45), (0.07, D * 1.1, 0.14), "BoisBrut", biseau=0.01)
        if Hr > 2.2:
            b((sx * (L / 2 + 0.01), 0, z0 + Hr * 0.3 + 0.1), (0.05, 0.45, 0.6), "Fenetre", biseau=0.0)
        # Les planches de rive, le long des pentes.
        for sy in (-1, 1):
            s = (longueur_pente + debord) / 2 - debord
            b((sx * (L / 2 + 0.47), sy * (D - s * math.cos(a)), z0 + s * math.sin(a) + 0.08),
              (0.08, longueur_pente + debord, 0.26), "BoisBrut", tourne=(-sy * math.degrees(a), 0, 0), biseau=0.01)
    if avec_cheminee:
        cx, cy = L / 2 - 1.0, D * 0.35
        haut = z0 + Hr * (1 - 0.35) + 1.0
        b((cx, cy, haut / 2 + z0 / 2), (0.8, 0.8, haut - z0), "PierreChaude", biseau=0.03)
        b((cx, cy, haut + 0.05), (1.0, 1.0, 0.16), "PierreChaudeSombre", biseau=0.02)
        b((cx, cy, haut + 0.2), (0.5, 0.5, 0.2), "TerreCuite", biseau=0.02)
    solide((0, 0, 3.0), (L + 0.1, P + 0.1, 6.0))


def auvent(x, y_face, z_haut, largeur, avancee, couleur):
    """Un auvent de toile rayée sur sa barre, qui penche vers la rue (-Y).
    Il est posé dans le repère en cours (celui d'une maison)."""
    a = math.radians(22)
    longueur = avancee / math.cos(a)
    bandes = max(3, int(largeur / 0.42))
    for i in range(bandes):
        cx = x - largeur / 2 + (i + 0.5) * largeur / bandes
        mat = couleur if i % 2 == 0 else "TissuCreme"
        b((cx, y_face - avancee / 2, z_haut - math.sin(a) * longueur / 2), (largeur / bandes + 0.005, longueur, 0.03),
          mat, tourne=(-math.degrees(a), 0, 0), biseau=0.0)
        # Le lambrequin : la bande qui pend au bord, en festons.
        b((cx, y_face - avancee, z_haut - math.sin(a) * longueur - 0.12), (largeur / bandes - 0.02, 0.02, 0.24),
          mat, biseau=0.0)
    for dx in (-1, 1):
        b((x + dx * largeur / 2, y_face - avancee / 2, z_haut - math.sin(a) * longueur / 2 - 0.05),
          (0.04, longueur, 0.04), "Fer", tourne=(-math.degrees(a), 0, 0), biseau=0.0)


# --- La place des portails --------------------------------------------------

RAYON_PLACE = 7.0


def place_des_portails():
    """Un grand cercle de dalles gravées, des pierres levées tout autour, et
    au milieu une arche vide : c'est là que s'ouvrent les voyages."""
    placer()
    # Le disque du centre et deux anneaux de dalles courbes.
    t((0, 0, -0.1), (0, 0, 0.07), 1.6, 1.6, "DalleGravee", cotes=28)
    for r1, r2, nombre in ((1.66, 4.2, 10), (4.26, RAYON_PLACE, 16)):
        for i in range(nombre):
            a1 = i * math.tau / nombre + 0.012
            a2 = (i + 1) * math.tau / nombre - 0.012
            secteur(r1, r2, a1, a2, -0.1, 0.07 + random.uniform(-0.008, 0.008),
                    random.choice(("DalleGravee", "DalleGravee", "DalleGraveeSombre")), segments=6)
    # La margelle autour, un peu plus haute.
    for i in range(24):
        a1, a2 = i * math.tau / 24 + 0.01, (i + 1) * math.tau / 24 - 0.01
        secteur(RAYON_PLACE + 0.04, RAYON_PLACE + 0.5, a1, a2, -0.1, 0.11, "PierreChaudeClaire", segments=3)
    # Les gravures : deux cercles, des rayons, une étoile au centre, et une
    # rangée de signes anciens.
    for rayon in (2.95, 5.55):
        secteur(rayon - 0.035, rayon + 0.035, 0, math.tau, 0.07, 0.077, "Gravure", segments=96)
    for i in range(16):
        a = i * math.tau / 16 + math.tau / 32
        r_milieu = (4.3 + 6.9) / 2
        b((math.cos(a) * r_milieu, math.sin(a) * r_milieu, 0.074), (2.4, 0.05, 0.008), "Gravure",
          tourne=(0, 0, math.degrees(a)), biseau=0.0)
    for i in range(8):
        a = i * math.tau / 8
        longueur = 1.5 if i % 2 == 0 else 0.9
        b((math.cos(a) * longueur / 2, math.sin(a) * longueur / 2, 0.074), (longueur, 0.06, 0.008), "Gravure",
          tourne=(0, 0, math.degrees(a)), biseau=0.0)
    for i in range(30):
        a = i * math.tau / 30
        r = 4.85
        for k in range(random.randint(2, 4)):          # Un signe : quelques traits.
            angle = math.degrees(a) + random.choice((0, 45, 90, -45))
            dx, dy = random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12)
            b((math.cos(a) * r + dx, math.sin(a) * r + dy, 0.074), (random.uniform(0.15, 0.35), 0.035, 0.008),
              "Gravure", tourne=(0, 0, angle), biseau=0.0)
    # Les pierres levées, entre les rues.
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        x, y = math.cos(a) * 8.9, math.sin(a) * 8.9
        hauteur = random.uniform(2.6, 3.6)
        placer(x, y, math.degrees(a) + 90)
        b((0, 0, 0.0), (1.6, 1.2, 0.3), "PierreChaudeSombre", biseau=0.05)
        b((0, 0, hauteur / 2), (1.05, 0.62, hauteur), random.choice(("PierreChaudeSombre", "PierreChaude")),
          tourne=(random.uniform(-3, 3), random.uniform(-3, 3), 0), biseau=0.08, effile=(0.72, 0.85))
        for k in range(3):     # Des signes gravés sur la face qui regarde le centre.
            b((random.uniform(-0.15, 0.15), 0.32, hauteur * 0.45 + k * 0.32), (0.3, 0.02, 0.05), "Gravure",
              tourne=(0, random.choice((0, 35, -35, 90)), 0), biseau=0.0)
        solide((0, 0, hauteur / 2), (1.1, 0.7, hauteur))
    arche_des_voyages()


def arche_des_voyages():
    """Une grande arche de pierre, seule au milieu de la place, qui ne mène
    nulle part. Elle regarde le sud (la porte de la ville)."""
    placer()
    ecart = 3.35            # Le milieu de chaque pilier.
    haut_piliers = 5.2
    for sx in (-1, 1):
        x = sx * ecart
        b((x, 0, 0.2), (1.8, 1.9, 0.4), "PierreChaudeSombre", biseau=0.05)
        b((x, 0, 0.55), (1.5, 1.6, 0.3), "PierreChaudeClaire", biseau=0.05)
        z = 0.7
        k = 0
        while z < haut_piliers - 0.01:
            haut = min(0.75, haut_piliers - z)
            large = 1.2 if k % 2 else 1.28
            b((x, 0, z + haut / 2), (large, 1.3, haut - 0.03), random.choice(PIERRES), biseau=0.05)
            z += haut
            k += 1
        b((x, 0, haut_piliers + 0.12), (1.5, 1.55, 0.24), "PierreChaudeClaire", biseau=0.04)
        # Des signes gravés sur la face intérieure des piliers.
        for k in range(5):
            b((x - sx * 0.61, 0, 1.4 + k * 0.7), (0.02, 0.5, 0.06), "Gravure",
              tourne=(random.choice((0, 40, -40)), 0, 0), biseau=0.0)
        solide((x, 0, 3.5), (1.5, 1.6, 7.0))
    # La voûte : des claveaux en demi-cercle, une clef plus grosse au sommet.
    nombre = 15
    rayon = ecart
    for i in range(nombre):
        a = math.pi * i / (nombre - 1)
        cx = math.cos(a) * rayon
        cz = haut_piliers + 0.24 + math.sin(a) * rayon
        clef = i == nombre // 2
        b((cx, 0, cz), (0.62 if not clef else 0.75, 1.3 if not clef else 1.45, 1.25 if not clef else 1.5),
          "PierreChaudeClaire" if clef else random.choice(PIERRES), tourne=(0, 90 - math.degrees(a), 0), biseau=0.04)
    # Deux anneaux de fer forgé aux piliers, d'où pendent des chaînes.
    for sx in (-1, 1):
        t((sx * (ecart - 0.62), -0.4, 4.4), (sx * (ecart - 0.7), -0.4, 4.4), 0.1, 0.1, "Fer", cotes=10)


# --- La fontaine --------------------------------------------------------------

def fontaine(x, y):
    placer(x, y, 0)
    # Le bassin à huit pans, son eau, et son rebord.
    for i in range(8):
        a1, a2 = i * math.tau / 8 + math.pi / 8, (i + 1) * math.tau / 8 + math.pi / 8
        secteur(2.0, 2.35, a1, a2, 0.0, 0.62, random.choice(("PierreChaudeClaire", "PierreChaude")), segments=1)
        secteur(1.98, 2.45, a1, a2, 0.62, 0.74, "PierreChaudeClaire", segments=1)
    t((0, 0, 0.0), (0, 0, 0.5), 2.02, 2.02, "Eau", cotes=8, lisse=False)
    # La colonne, la vasque du haut, et le pommeau.
    t((0, 0, 0.0), (0, 0, 1.7), 0.32, 0.26, "PierreChaudeClaire", cotes=12)
    t((0, 0, 1.6), (0, 0, 1.85), 0.3, 0.95, "PierreChaudeClaire", cotes=16)
    t((0, 0, 1.85), (0, 0, 1.95), 0.95, 0.95, "PierreChaudeClaire", cotes=16)
    t((0, 0, 1.88), (0, 0, 1.92), 0.86, 0.86, "Eau", cotes=16)
    t((0, 0, 1.9), (0, 0, 2.5), 0.16, 0.12, "PierreChaude", cotes=10)
    boule((0, 0, 2.6), (0.17, 0.17, 0.17), "PierreChaudeClaire", finesse=2)
    # Quatre filets d'eau qui tombent de la vasque.
    for i in range(4):
        a = i * math.tau / 4 + math.pi / 4
        x1, y1 = math.cos(a) * 0.92, math.sin(a) * 0.92
        x2, y2 = math.cos(a) * 1.15, math.sin(a) * 1.15
        t((x1, y1, 1.9), (x2, y2, 1.4), 0.03, 0.025, "Eau", cotes=6)
        t((x2, y2, 1.4), (math.cos(a) * 1.22, math.sin(a) * 1.22, 0.5), 0.025, 0.035, "Eau", cotes=6)
    solide((0, 0, 0.6), (4.6, 4.6, 1.2))
    # Deux bancs de pierre.
    for sx in (-1, 1):
        placer(x + sx * 3.6, y + 0.3, 90)
        b((0, 0, 0.42), (1.8, 0.5, 0.1), "PierreChaudeClaire", biseau=0.03)
        for dx in (-0.65, 0.65):
            b((dx, 0, 0.2), (0.25, 0.4, 0.4), "PierreChaude", biseau=0.03)
        solide((0, 0, 0.3), (1.8, 0.5, 0.6))


# --- Les objets de la vie ---------------------------------------------------

def tonneau(x, y, z=0.0, couche=False, angle=0.0):
    """Un tonneau de bois cerclé de fer (dans le repère en cours)."""
    if couche:
        a = math.radians(angle)
        d = Vector((math.cos(a), math.sin(a), 0))
        c = Vector((x, y, z + 0.37))
        for k, (r0, r1) in enumerate(((0.3, 0.37), (0.37, 0.3))):
            t(c + d * (-0.45 + k * 0.45), c + d * (k * 0.45), r0, r1, "BoisClair", cotes=12)
        for s in (-0.33, 0.0, 0.33):
            r = 0.385 if s == 0.0 else 0.34
            t(c + d * (s - 0.03), c + d * (s + 0.03), r, r, "Fer", cotes=12)
        return
    t((x, y, z), (x, y, z + 0.45), 0.3, 0.37, "BoisClair", cotes=12)
    t((x, y, z + 0.45), (x, y, z + 0.9), 0.37, 0.3, "BoisClair", cotes=12)
    for zz in (0.1, 0.45, 0.8):
        r = 0.385 if zz == 0.45 else 0.335
        t((x, y, z + zz - 0.03), (x, y, z + zz + 0.03), r, r, "Fer", cotes=12)
    t((x, y, z + 0.88), (x, y, z + 0.9), 0.28, 0.28, "BoisBrut", cotes=12)


def caisse(x, y, z, taille, angle, contenu=None):
    b((x, y, z + taille / 2), (taille, taille, taille), "BoisClair", tourne=(0, 0, angle), biseau=0.02)
    for cz in (0.08, taille - 0.08):
        b((x, y, z + cz), (taille + 0.03, taille + 0.03, 0.08), "BoisBrut", tourne=(0, 0, angle), biseau=0.01)
    if contenu is not None:
        for _ in range(7):
            boule((x + random.uniform(-0.25, 0.25) * taille, y + random.uniform(-0.25, 0.25) * taille,
                   z + taille + 0.02), (0.1, 0.1, 0.09), contenu, finesse=1, bosses=0.15)


def sac(x, y, z=0.0, couche=False):
    if couche:
        boule((x, y, z + 0.2), (0.42, 0.28, 0.22), "Toile", finesse=2, bosses=0.06)
    else:
        boule((x, y, z + 0.32), (0.27, 0.24, 0.34), "Toile", finesse=2, bosses=0.06)
        t((x, y, z + 0.6), (x, y, z + 0.72), 0.09, 0.05, "Toile", cotes=8)
        t((x, y, z + 0.6), (x, y, z + 0.64), 0.1, 0.1, "Corde", cotes=8)


def arbre(x, y, taille=1.0):
    """Un arbre feuillu : un tronc, trois branches, une couronne de boules."""
    placer()
    s = taille
    t((x, y, -0.1), (x + 0.1 * s, y, 2.2 * s), 0.32 * s, 0.22 * s, "Ecorce", cotes=10)
    for a in (0.3, 2.4, 4.4):
        t((x + 0.1 * s, y, 2.0 * s), (x + math.cos(a) * 1.3 * s, y + math.sin(a) * 1.3 * s, 3.4 * s),
          0.14 * s, 0.07 * s, "Ecorce", cotes=8)
    for i in range(11):
        a = random.uniform(0, math.tau)
        d = random.uniform(0.0, 1.6) * s
        r = random.uniform(1.0, 1.6) * s
        boule((x + math.cos(a) * d, y + math.sin(a) * d, (3.6 + random.uniform(-0.6, 1.2)) * s), (r, r, r * 0.8),
              random.choice(("Feuillage", "Feuillage", "FeuillageClair", "FeuillageSombre")), finesse=2, bosses=0.12)
    solide((x, y, 1.5), (0.7 * s, 0.7 * s, 3.0))


def lampe_sur_poteau(x, y):
    """Un poteau de bois avec une lanterne pendue à sa potence."""
    placer()
    t((x, y, 0.0), (x, y, 3.0), 0.09, 0.07, "BoisBrut", cotes=8)
    b((x, y, 0.1), (0.35, 0.35, 0.2), "PierreChaude", biseau=0.03)
    b((x + 0.35, y, 2.9), (0.7, 0.06, 0.06), "Fer", biseau=0.0)
    piece_de_bois((x + 0.05, y, 2.4), (x + 0.5, y, 2.88), 0.04, "Fer")
    t((x + 0.65, y, 2.88), (x + 0.65, y, 2.62), 0.01, 0.01, "Fer", cotes=4)
    lanterne(x + 0.65, y, 2.45)
    solide((x, y, 1.5), (0.3, 0.3, 3.0))


def roue(x, y, z, rayon=0.62):
    """Une roue de bois à rayons, cerclée de fer, dans le plan Y-Z."""
    t((x - 0.08, y, z), (x + 0.08, y, z), 0.13, 0.13, "BoisBrut", cotes=10)
    t((x - 0.1, y, z), (x + 0.1, y, z), 0.06, 0.06, "Fer", cotes=8)
    n = 14
    for i in range(n):
        a1, a2 = i * math.tau / n, (i + 1) * math.tau / n
        p1 = (x, y + math.cos(a1) * rayon, z + math.sin(a1) * rayon)
        p2 = (x, y + math.cos(a2) * rayon, z + math.sin(a2) * rayon)
        t(p1, p2, 0.055, 0.055, "BoisBrut", cotes=6)
        q1 = (x, y + math.cos(a1) * (rayon + 0.04), z + math.sin(a1) * (rayon + 0.04))
        q2 = (x, y + math.cos(a2) * (rayon + 0.04), z + math.sin(a2) * (rayon + 0.04))
        t(q1, q2, 0.025, 0.025, "Fer", cotes=5)
    for i in range(8):
        a = i * math.tau / 8 + 0.2
        t((x, y, z), (x, y + math.cos(a) * rayon, z + math.sin(a) * rayon), 0.03, 0.025, "BoisBrut", cotes=6)


def charrette(x, y, angle, charge="Paille"):
    """Une charrette à deux roues, chargée de foin ou de tonneaux."""
    placer(x, y, angle)
    b((0, 0, 0.85), (1.6, 2.6, 0.1), "BoisClair", biseau=0.02)
    for sx in (-1, 1):
        b((sx * 0.78, 0, 1.12), (0.06, 2.6, 0.45), "BoisBrut", biseau=0.01)
        for i in range(5):
            b((sx * 0.8, -1.2 + i * 0.6, 1.05), (0.07, 0.07, 0.55), "BoisBrut", biseau=0.01)
        roue(sx * 0.97, 0.0, 0.62)
        # Les brancards, posés au sol devant.
        piece_de_bois((sx * 0.5, -1.2, 0.85), (sx * 0.45, -3.0, 0.08), 0.08, "BoisBrut", plan="y")
    if charge == "Paille":
        boule((0, 0, 1.35), (0.9, 1.4, 0.55), "Paille", finesse=2, bosses=0.12)
    else:
        tonneau(-0.35, -0.6, 0.9)
        tonneau(0.35, -0.6, 0.9)
        tonneau(0.0, 0.5, 0.9, couche=True, angle=0)
    solide((0, -0.4, 0.8), (2.2, 3.4, 1.6))


def ratelier_armes(x, y, angle):
    """Un râtelier : deux poteaux, deux barres, des épées et des lances."""
    placer(x, y, angle)
    for cx in (-1.1, 1.1):
        b((cx, 0, 0.95), (0.13, 0.13, 1.9), "BoisBrut", biseau=0.02)
        b((cx, 0, 0.05), (0.2, 0.8, 0.1), "BoisBrut", biseau=0.02)
    for z in (0.45, 1.55):
        b((0, 0, z), (2.35, 0.1, 0.1), "BoisBrut", biseau=0.02)
    for cx in (-0.8, -0.45, -0.1, 0.25):            # Des épées, la pointe en bas.
        b((cx, -0.1, 0.95), (0.06, 0.015, 1.0), "Acier", tourne=(5, 0, 0), biseau=0.005)
        b((cx, -0.15, 1.5), (0.26, 0.04, 0.045), "Laiton", biseau=0.008)
        t((cx, -0.16, 1.52), (cx, -0.18, 1.74), 0.02, 0.02, "Cuir", cotes=8)
        boule((cx, -0.18, 1.77), (0.035, 0.035, 0.035), "Laiton", finesse=1)
    for cx in (0.6, 0.85):                          # Des lances.
        t((cx, -0.1, 0.0), (cx, -0.18, 2.6), 0.022, 0.022, "BoisClair", cotes=8)
        t((cx, -0.18, 2.6), (cx, -0.19, 2.95), 0.045, 0.0, "Acier", cotes=4, lisse=False)
    solide((0, 0, 0.9), (2.5, 0.6, 1.8))


def bouclier(x, y, z, couleur, rayon=0.42, sens=-1):
    """Un bouclier rond de bois peint, cerclé de fer, avec son umbo."""
    t((x, y, z), (x, y + sens * 0.05, z), rayon, rayon, "BoisClair", cotes=18)
    t((x, y + sens * 0.05, z), (x, y + sens * 0.06, z), rayon - 0.02, rayon - 0.02, couleur, cotes=18)
    t((x, y + sens * 0.04, z), (x, y + sens * 0.065, z), rayon + 0.015, rayon + 0.015, "Fer", cotes=18)
    boule((x, y + sens * 0.07, z), (0.1, 0.06, 0.1), "Fer", finesse=2)
    b((x, y + sens * 0.065, z), (0.05, 0.012, rayon * 1.8), "TissuOcre", biseau=0.0)


def armurier():
    """L'armurier : sa maison au fond, un étal couvert d'une toile rouge,
    des râteliers, des boucliers au mur, l'enclume et la forge."""
    X, Y, ANGLE = -24.0, -1.0, 90.0     # La maison regarde l'est (vers la place).
    maison(X, Y, ANGLE, L=8.0, P=5.0, etages=1, toit="Ardoise", enduit="EnduitOcre", volets="VoletRouge",
           avec_cheminee=False)
    placer(X, Y, ANGLE)
    yf = -2.5
    # L'auvent : une grande toile rouge passée, sur quatre poteaux.
    for px in (-3.8, 3.8):
        b((px, yf - 3.2, 1.3), (0.16, 0.16, 2.6), "BoisBrut", biseau=0.02)
        b((px, yf - 1.6, 2.65), (0.12, 3.4, 0.14), "BoisBrut", tourne=(-9, 0, 0), biseau=0.01)
    a = math.radians(10)
    for i in range(9):
        cx = -3.9 + (i + 0.5) * 7.8 / 9
        b((cx, yf - 1.65, 2.82 - 0.1), (7.8 / 9 + 0.01, 3.5, 0.03), "TissuRouge" if i % 2 == 0 else "TissuOcre",
          tourne=(-math.degrees(a), 0, 0), biseau=0.0)
        b((cx, yf - 3.38, 2.42), (7.8 / 9 - 0.03, 0.02, 0.3), "TissuRouge" if i % 2 == 0 else "TissuOcre",
          biseau=0.0)
    # Le comptoir, et ce qu'il y a dessus.
    b((-0.8, yf - 3.0, 0.92), (4.2, 0.9, 0.08), "BoisClair", biseau=0.01)
    b((-0.8, yf - 3.4, 0.46), (4.2, 0.06, 0.86), "BoisBrut", biseau=0.01)
    for px in (-2.8, 1.2):
        for py in (-2.6, -3.4):
            b((px, yf + py, 0.45), (0.1, 0.1, 0.9), "BoisBrut", biseau=0.01)
    for i in range(5):                                  # Des épées couchées.
        px = -2.4 + i * 0.6
        b((px, yf - 3.0, 0.975), (0.06, 0.85, 0.015), "AcierLame", tourne=(0, 0, 8), biseau=0.003)
        b((px - 0.05, yf - 2.6, 0.98), (0.22, 0.04, 0.03), "Laiton", tourne=(0, 0, 8), biseau=0.005)
    boule((0.6, yf - 2.9, 1.06), (0.16, 0.18, 0.13), "Acier", finesse=2)        # Un casque.
    t((0.6, yf - 2.9, 0.96), (0.6, yf - 2.9, 1.0), 0.18, 0.18, "Acier", cotes=14)
    for dx in (0.95, 1.1):                              # Des dagues.
        b((dx, yf - 3.1, 0.975), (0.04, 0.35, 0.012), "AcierLame", biseau=0.003)
    # Les râteliers, contre la façade et sur le côté.
    ratelier_armes(*(REPERE @ Vector((-1.6, yf - 0.5, 0)))[:2], ANGLE)
    ratelier_armes(*(REPERE @ Vector((-3.6, yf - 2.0, 0)))[:2], ANGLE + 90)
    placer(X, Y, ANGLE)
    # Des boucliers pendus à la façade.
    for i, couleur in enumerate(("VoletRouge", "VoletBleu", "TissuOcre", "VoletVert")):
        bouclier(-3.3 + i * 0.95 + (1.9 if i > 1 else 0.0), yf - 0.08, 2.0 + (i % 2) * 0.35, couleur)
    # La forge : un foyer de pierre, ses braises, sa hotte et sa cheminée.
    fx, fy = 2.4, yf - 1.2
    b((fx, fy, 0.45), (1.6, 1.3, 0.9), "PierreChaude", biseau=0.04)
    b((fx, fy, 0.92), (1.7, 1.4, 0.08), "PierreChaudeSombre", biseau=0.02)
    for _ in range(14):
        boule((fx + random.uniform(-0.45, 0.45), fy + random.uniform(-0.35, 0.35), 0.97),
              (0.09, 0.09, 0.06), random.choice(("Charbon", "Charbon", "Feu")), finesse=1, bosses=0.3)
    boule((fx, fy, 0.96), (0.42, 0.32, 0.07), "Feu", finesse=2)          # Le cœur de braise.
    b((fx, fy + 0.1, 2.6), (1.9, 1.6, 1.5), "PierreChaude", effile=(0.45, 0.45), biseau=0.03)   # La hotte.
    b((fx, fy + 0.3, 4.6), (0.75, 0.75, 3.0), "PierreChaude", biseau=0.03)
    b((fx, fy + 0.3, 6.15), (0.95, 0.95, 0.15), "PierreChaudeSombre", biseau=0.02)
    for dx in (-0.85, 0.85):
        b((fx + dx, fy - 0.45, 1.4), (0.14, 0.14, 1.1), "PierreChaudeSombre", biseau=0.02)
    # Le soufflet, en cuir, à côté.
    b((fx + 1.15, fy, 0.75), (0.5, 0.9, 0.28), "Cuir", effile=(0.6, 0.4), tourne=(90, 0, 0), biseau=0.03)
    t((fx + 1.15, fy - 0.5, 0.75), (fx + 0.8, fy - 0.2, 0.8), 0.04, 0.03, "Fer", cotes=6)
    solide((fx, fy, 1.2), (2.2, 1.6, 2.4))
    # L'enclume sur sa souche, le marteau posé dessus, le baquet d'eau.
    ex, ey = 0.9, yf - 1.9
    t((ex, ey, 0.0), (ex, ey, 0.55), 0.3, 0.27, "BoisBrut", cotes=12)
    b((ex, ey, 0.62), (0.32, 0.26, 0.14), "Fer", biseau=0.02, effile=(0.8, 0.8))
    b((ex, ey, 0.73), (0.2, 0.16, 0.1), "Fer", biseau=0.01)
    b((ex, ey, 0.84), (0.5, 0.2, 0.12), "Fer", biseau=0.015)
    t((ex + 0.25, ey, 0.85), (ex + 0.52, ey, 0.87), 0.075, 0.0, "Fer", cotes=8)
    t((ex - 0.12, ey + 0.02, 0.92), (ex + 0.1, ey + 0.05, 0.92), 0.018, 0.018, "BoisClair", cotes=6)
    b((ex - 0.12, ey + 0.02, 0.93), (0.05, 0.1, 0.05), "Fer", biseau=0.005)
    solide((ex, ey, 0.5), (0.7, 0.7, 1.0))
    tonneau(fx + 0.4, fy - 1.3)
    t((fx + 0.4, fy - 1.3, 0.8), (fx + 0.4, fy - 1.3, 0.84), 0.3, 0.3, "Eau", cotes=12)
    solide((fx + 0.4, fy - 1.3, 0.5), (0.8, 0.8, 1.0))
    # Une meule à aiguiser.
    gx, gy = -3.0, yf - 3.9
    for dy in (-0.25, 0.25):
        b((gx, gy + dy, 0.4), (0.08, 0.08, 0.8), "BoisBrut", biseau=0.01)
    t((gx - 0.08, gy, 0.75), (gx + 0.08, gy, 0.75), 0.32, 0.32, "PierreChaudeClaire", cotes=16)
    b((gx, gy, 0.12), (0.6, 0.6, 0.08), "BoisBrut", biseau=0.01)
    solide((gx, gy, 0.5), (0.7, 0.8, 1.0))
    # Le comptoir est solide aussi (on ne passe pas derrière).
    solide((-0.8, yf - 3.0, 0.5), (4.2, 0.9, 1.0))
    solide((-1.6, yf - 0.5, 0.9), (2.5, 0.6, 1.8))
    # Des caisses et des sacs de charbon, sur le côté.
    for i, (dx, dy) in enumerate(((3.6, -0.6), (3.9, -1.3))):
        caisse(dx, yf + dy, 0.0, 0.7, 15 * i)
    sac(3.5, yf - 2.3)
    sac(3.95, yf - 2.6, couche=True)
    solide((3.75, yf - 1.4, 0.5), (1.1, 2.6, 1.0))


def ecurie():
    """L'écurie : un abri de bois ouvert, quatre stalles, du foin, un
    abreuvoir, un enclos, des selles sur leur chevalet. Pas de chevaux."""
    X, Y, ANGLE = 24.0, 4.0, -90.0      # Elle regarde l'ouest (vers la place).
    placer(X, Y, ANGLE)
    L, P = 12.0, 5.0
    # Le mur du fond et les côtés : des planches verticales sur un muret.
    b((0, P / 2, 0.3), (L, 0.5, 0.6), "PierreChaude", biseau=0.04)
    for i in range(int(L / 0.32)):
        px = -L / 2 + 0.16 + i * 0.32
        b((px, P / 2, 2.2), (0.3, 0.1, 3.2), random.choice(("BoisGris", "BoisBrut", "BoisClair")), biseau=0.01)
    for sx in (-1, 1):
        b((sx * L / 2, 0, 0.3), (0.5, P, 0.6), "PierreChaude", biseau=0.04)
        for i in range(int(P / 0.32)):
            py = -P / 2 + 0.16 + i * 0.32
            haut = 3.0 + (py + P / 2) / P * 0.8
            b((sx * L / 2, py, 0.6 + haut / 2), (0.1, 0.3, haut), random.choice(("BoisGris", "BoisBrut")), biseau=0.01)
    # Les poteaux de devant et la panne.
    for i in range(5):
        px = -L / 2 + i * L / 4
        b((px, -P / 2, 1.5), (0.22, 0.22, 3.0), "BoisBrut", biseau=0.02)
        piece_de_bois((px, -P / 2 + 0.05, 2.3), (px + (0.6 if i < 4 else -0.6), -P / 2 + 0.05, 2.95), 0.12)
    b((0, -P / 2, 3.05), (L + 0.3, 0.26, 0.26), "BoisBrut", biseau=0.02)
    # Le toit en appentis, en bardeaux de bois.
    a = math.atan2(0.85, P)
    longueur = P / math.cos(a) + 1.2
    n = math.ceil(longueur / 0.3)
    for i in range(n):
        s = -0.7 + i * 0.3
        yy = -P / 2 + s * math.cos(a)
        zz = 3.2 + s * math.sin(a) + (i % 2) * 0.02
        b((0, yy, zz), (L + 0.8, 0.36, 0.05), random.choice(("Bardeau", "Bardeau", "BoisGris")),
          tourne=(math.degrees(a), 0, 0), biseau=0.01)
    # Les stalles : des cloisons de planches, des demi-portes ouvertes.
    for i in range(1, 4):
        px = -L / 2 + i * L / 4
        b((px, 0.4, 0.8), (0.1, 3.4, 1.6), "BoisBrut", biseau=0.01)
        b((px, -1.3, 1.25), (0.14, 0.14, 2.5), "BoisBrut", biseau=0.01)
        b((px, 0.4, 1.65), (0.14, 3.5, 0.12), "BoisClair", biseau=0.01)
    for i in range(4):
        cx = -L / 2 + (i + 0.5) * L / 4
        # Le râtelier à foin, au fond.
        b((cx, P / 2 - 0.3, 1.6), (1.8, 0.5, 0.08), "BoisBrut", biseau=0.01)
        for k in range(6):
            piece_de_bois((cx - 0.8 + k * 0.32, P / 2 - 0.15, 1.6), (cx - 0.8 + k * 0.32, P / 2 - 0.5, 2.3), 0.04,
                          plan="y")
        boule((cx, P / 2 - 0.35, 1.95), (0.8, 0.22, 0.3), "Paille", finesse=2, bosses=0.15)
        # De la paille au sol.
        boule((cx + random.uniform(-0.5, 0.5), random.uniform(-0.5, 1.0), 0.0), (1.2, 1.1, 0.18), "Paille",
              finesse=2, bosses=0.2)
        # La demi-porte, ouverte à 90°.
        if i in (0, 2):
            for k in range(4):
                b((cx - 1.25, -P / 2 - 0.3 - k * 0.27, 0.75), (0.06, 0.25, 1.3), "BoisClair", biseau=0.008)
            piece_de_bois((cx - 1.22, -P / 2 - 0.15, 0.2), (cx - 1.22, -P / 2 - 1.2, 1.3), 0.1, "BoisBrut", plan="y")
    solide((0, P / 2, 2.0), (L, 0.6, 4.0))
    for sx in (-1, 1):
        solide((sx * L / 2, 0, 2.0), (0.6, P, 4.0))
    for i in range(1, 4):
        solide((-L / 2 + i * L / 4, 0.4, 1.0), (0.3, 3.6, 2.0))
    # L'abreuvoir.
    b((-2.5, -P / 2 - 0.9, 0.35), (2.4, 0.7, 0.7), "BoisBrut", biseau=0.02)
    b((-2.5, -P / 2 - 0.9, 0.62), (2.25, 0.55, 0.04), "Eau", biseau=0.0)
    for dx in (-1.25, 1.25):
        b((-2.5 + dx, -P / 2 - 0.9, 0.36), (0.08, 0.8, 0.72), "Fer", biseau=0.0)
    solide((-2.5, -P / 2 - 0.9, 0.4), (2.5, 0.8, 0.8))
    # L'enclos devant : des poteaux et deux lisses, avec une entrée.
    def barriere(x0, y0, x1, y1):
        longueur = math.hypot(x1 - x0, y1 - y0)
        angle = math.degrees(math.atan2(y1 - y0, x1 - x0))
        n = max(1, round(longueur / 2.0))
        for k in range(n + 1):
            px, py = x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n
            b((px, py, 0.6), (0.14, 0.14, 1.2), "BoisGris", tourne=(0, 0, random.uniform(-4, 4)), biseau=0.02)
        for z in (0.5, 1.0):
            b(((x0 + x1) / 2, (y0 + y1) / 2, z), (longueur, 0.08, 0.1), "BoisGris", tourne=(0, 0, angle), biseau=0.01)
        solide(((x0 + x1) / 2, (y0 + y1) / 2, 0.6), (longueur, 0.3, 1.2), angle)
    barriere(-L / 2, -P / 2 - 0.2, -L / 2, -P / 2 - 4.5)
    barriere(-L / 2, -P / 2 - 4.5, -1.0, -P / 2 - 4.5)
    barriere(2.4, -P / 2 - 4.5, L / 2, -P / 2 - 4.5)
    barriere(L / 2, -P / 2 - 4.5, L / 2, -P / 2 - 0.2)
    # Les selles sur leur chevalet, et des brides au mur.
    for k, sx in enumerate((2.4, 3.9)):
        cy = -P / 2 - 2.0
        for dx in (-0.45, 0.45):
            for dy in (-0.25, 0.25):
                piece_de_bois((sx + dx, cy + dy, 0.0), (sx + dx * 0.8, cy, 0.95), 0.07, "BoisGris")
        b((sx, cy, 0.97), (1.1, 0.1, 0.1), "BoisGris", biseau=0.01)
        # La selle : un siège de cuir creusé, un pommeau, des quartiers, des étriers.
        b((sx, cy, 1.08), (0.62, 0.44, 0.12), "Cuir", biseau=0.05, effile=(0.85, 0.9))
        b((sx + 0.3, cy, 1.16), (0.1, 0.3, 0.16), "Cuir", biseau=0.03)
        b((sx - 0.32, cy, 1.18), (0.08, 0.42, 0.2), "Cuir", biseau=0.03)
        for dy in (-1, 1):
            b((sx, cy + dy * 0.26, 0.85), (0.45, 0.04, 0.45), "CuirSombre", tourne=(dy * 12, 0, 0), biseau=0.02)
            t((sx, cy + dy * 0.3, 0.75), (sx, cy + dy * 0.3, 0.45), 0.012, 0.012, "Cuir", cotes=4)
            t((sx - 0.06, cy + dy * 0.3, 0.42), (sx + 0.06, cy + dy * 0.3, 0.42), 0.05, 0.05, "Fer", cotes=8)
        b((sx, cy, 1.02), (0.7, 0.5, 0.03), random.choice(("TissuBleu", "TissuRouge")), biseau=0.0)   # Le tapis.
        solide((sx, cy, 0.6), (1.2, 0.9, 1.2))
    for k in range(3):
        bx = 1.0 + k * 0.6
        b((bx, P / 2 - 0.12, 2.4), (0.06, 0.08, 0.06), "Fer", biseau=0.0)
        t((bx, P / 2 - 0.15, 2.38), (bx, P / 2 - 0.15, 1.6), 0.015, 0.015, "Cuir", cotes=4)
    # Des bottes de foin entassées au bout, des sacs d'avoine, un seau, une fourche.
    for k, (dx, dy, dz) in enumerate(((7.0, 1.4, 0), (7.0, 0.3, 0), (7.0, -0.8, 0), (7.0, 0.85, 0.5),
                                      (7.0, -0.25, 0.5), (7.2, 0.3, 1.0))):
        b((dx, dy, dz + 0.25), (0.9, 1.05, 0.5), "Paille", tourne=(0, 0, random.uniform(-6, 6)), biseau=0.06)
        for zz in (0.1, 0.4):
            b((dx, dy, dz + zz), (0.92, 0.02, 0.03), "Corde", biseau=0.0)
    solide((7.0, 0.3, 0.75), (1.2, 3.4, 1.5))
    for dx in (-5.2, -4.7):
        sac(dx, -P / 2 - 0.8)
    t((-4.2, -P / 2 - 1.5, 0.0), (-4.2, -P / 2 - 1.5, 0.35), 0.15, 0.19, "BoisClair", cotes=10)
    t((-4.2, -P / 2 - 1.5, 0.1), (-4.2, -P / 2 - 1.5, 0.13), 0.17, 0.17, "Fer", cotes=10)
    piece_de_bois((5.5, -P / 2 + 0.2, 0.0), (5.6, -P / 2 + 0.15, 1.7), 0.035, "BoisClair")
    for k in range(3):
        t((5.48 + k * 0.05, -P / 2 + 0.15, 1.7), (5.48 + k * 0.06, -P / 2 + 0.1, 2.0), 0.01, 0.005, "Fer", cotes=4)
    charrette(*(REPERE @ Vector((-8.6, -2.5, 0)))[:2], ANGLE + 160, "Paille")


def marche(x, y):
    """Un étal de marché : une table sous une toile ocre, des cagettes de
    légumes et de pommes, des paniers et des sacs."""
    placer(x, y, -90)
    for px in (-1.6, 1.6):
        for py in (-0.5, 0.9):
            b((px, py, 1.25), (0.1, 0.1, 2.5 if py > 0 else 2.2), "BoisBrut", biseau=0.01)
    a = math.radians(12)
    for i in range(7):
        cx = -1.75 + (i + 0.5) * 3.5 / 7
        b((cx, 0.2, 2.35), (3.5 / 7 + 0.01, 1.9, 0.03), "TissuOcre" if i % 2 == 0 else "TissuCreme",
          tourne=(-math.degrees(a), 0, 0), biseau=0.0)
    b((0, -0.2, 0.85), (3.3, 1.0, 0.07), "BoisClair", biseau=0.01)
    for px in (-1.5, 1.5):
        for py in (-0.6, 0.2):
            b((px, py, 0.42), (0.08, 0.08, 0.84), "BoisBrut", biseau=0.01)
    for i, contenu in enumerate(("Pomme", "Legume", "Courge", "Pomme")):
        caisse(-1.2 + i * 0.8, -0.2, 0.89, 0.5, random.uniform(-5, 5), contenu)
    caisse(1.9, -0.9, 0.0, 0.55, 10, "Legume")
    caisse(1.9, -0.9, 0.55, 0.45, -8, "Pomme")
    sac(-2.1, -0.7)
    sac(-2.4, -0.3, couche=True)
    solide((0, 0, 0.9), (4.0, 2.0, 1.8))


def vie_de_la_ville():
    """Ce qui rend la ville habitée : tonneaux, caisses, sacs, pots de fleurs,
    charrettes, lanternes, arbres."""
    # Les lanternes le long de la grand-rue.
    for y in (-26.0, -19.0, -12.0):
        lampe_sur_poteau(-4.3, y)
        lampe_sur_poteau(4.3, y)
    # Une charrette chargée de tonneaux près de la porte, une autre de foin.
    charrette(-6.2, -27.5, 15, "Tonneaux")
    # Des tonneaux et des caisses le long des murs.
    placer()
    for (x, y) in ((5.5, -27.8), (6.2, -27.2), (5.7, -26.5), (-13.0, 8.0), (-12.4, 8.6), (12.5, -8.6)):
        tonneau(x, y)
        solide((x, y, 0.45), (0.75, 0.75, 0.9))
    for (x, y, taille, angle) in ((7.0, -28.0, 0.8, 10), (7.0, -28.0, 0.0, 0), (-13.6, 9.6, 0.75, -12)):
        if taille > 0:
            caisse(x, y, 0.0, taille, angle)
            solide((x, y, taille / 2), (taille, taille, taille), angle)
    caisse(7.0, -28.0, 0.8, 0.6, 30)
    sac(-12.0, 9.6)
    sac(-11.6, 9.0, couche=True)
    # Des pots de fleurs devant les portes et autour de la place.
    for (x, y) in ((-3.0, -22.5), (3.0, -22.5), (-9.5, 13.0), (9.8, 12.5), (-12.5, -9.5), (12.0, 10.0),
                   (-18.0, 18.6), (17.5, 18.6), (-21.5, -12.0), (21.0, -12.5)):
        pot_de_fleurs(x, y, random.uniform(0.9, 1.3))
    # Les arbres de la ville.
    arbre(0.0, 21.0, 1.35)
    arbre(-11.5, 10.5, 1.0)
    arbre(11.5, -9.5, 0.95)
    arbre(-15.5, 16.5, 0.9)
    arbre(15.0, 16.5, 1.0)
    arbre(-13.0, -11.0, 0.85)
    # Dehors : une forêt et des collines, qu'on voit par-dessus les murs.
    placer()
    for _ in range(70):
        a = random.uniform(0, math.tau)
        d = random.uniform(44.0, 85.0)
        x, y = math.cos(a) * d, math.sin(a) * d
        if abs(x) < 8.0 and y < 0:
            continue                       # La route reste dégagée.
        arbre(x, y, random.uniform(1.1, 1.7))
    placer()
    for _ in range(9):
        a = random.uniform(0, math.tau)
        d = random.uniform(110.0, 160.0)
        boule((math.cos(a) * d, math.sin(a) * d, -6.0), (random.uniform(30, 55), random.uniform(30, 55),
                                                           random.uniform(12, 22)),
              random.choice(("Herbe", "HerbeSombre", "FeuillageSombre")), finesse=3, bosses=0.04)


def les_maisons():
    # Au nord, derrière l'arche (elles regardent le sud).
    for x, L, enduit, toit, volets, etages in ((-22.0, 7.0, "Enduit", "Tuile", "VoletBleu", 2),
                                                 (-14.0, 7.0, "EnduitRose", "Tuile", "VoletVert", 1),
                                                 (-6.0, 6.5, "Enduit", "Ardoise", "VoletRouge", 2),
                                                 (6.0, 6.5, "EnduitOcre", "Tuile", "VoletBleu", 1),
                                                 (14.0, 7.0, "Enduit", "Tuile", "VoletRouge", 2),
                                                 (22.0, 7.0, "EnduitRose", "Ardoise", "VoletVert", 1)):
        maison(x, 24.6, 0, L=L, P=5.6, etages=etages, toit=toit, enduit=enduit, volets=volets)
    # À l'ouest (elles regardent l'est).
    maison(-25.6, 13.0, 90, L=8.0, P=5.6, etages=2, enduit="Enduit", volets="VoletBleu")
    maison(-25.6, -17.0, 90, L=7.0, P=5.6, etages=1, toit="Ardoise", enduit="EnduitOcre", volets="VoletVert")
    # À l'est (elles regardent l'ouest).
    maison(25.6, 15.0, -90, L=8.0, P=5.6, etages=1, enduit="EnduitRose", volets="VoletRouge",
           devanture="TissuBleu")
    maison(25.6, -17.0, -90, L=7.0, P=5.6, etages=2, enduit="Enduit", volets="VoletBleu")
    # Au sud, contre le rempart (elles regardent le nord).
    for x, L, enduit, toit, volets in ((-22.0, 6.0, "Enduit", "Tuile", "VoletRouge"),
                                       (-15.0, 6.0, "EnduitOcre", "Ardoise", "VoletBleu"),
                                       (15.0, 6.0, "EnduitRose", "Tuile", "VoletVert"),
                                       (22.0, 6.0, "Enduit", "Tuile", "VoletBleu")):
        maison(x, -26.4, 180, L=L, P=5.0, etages=1, toit=toit, enduit=enduit, volets=volets)
    # Le long de la grand-rue : une auberge à l'ouest, une boutique à l'est.
    maison(-8.6, -23.4, -90, L=6.0, P=5.6, etages=2, enduit="Enduit", volets="VoletRouge",
           devanture="TissuRouge")
    maison(8.6, -22.6, 90, L=6.0, P=5.6, etages=1, toit="Ardoise", enduit="EnduitOcre", volets="VoletBleu",
           devanture="TissuOcre")


def les_bannieres():
    # Contre la face intérieure des remparts, et des tours de la porte.
    interieur = BORD - EPAISSEUR_REMPART / 2
    for x, couleur in ((-15.0, "TissuRouge"), (-5.0, "TissuBleu"), (5.0, "TissuBleu"), (15.0, "TissuRouge")):
        banniere(x, interieur, 0, couleur)
    for y, couleur in ((-8.0, "TissuRouge"), (8.0, "TissuBleu")):
        banniere(-interieur, y, 90, couleur)
        banniere(interieur, y, -90, couleur)
    for sx in (-1, 1):
        banniere(sx * 6.6, -BORD + 3.05, 180, "TissuRouge", hauteur_haut=9.5, longueur=4.2)
        banniere(sx * 3.0, -interieur, 180, "TissuOcre", hauteur_haut=6.8, longueur=2.6, motif="TissuRouge")


def finir(nom):
    objet = reunir(list(PIECES), nom)
    collisions = reunir(list(COLLISIONS), "Collisions-colonly")
    exporter([objet, collisions], os.path.join(DOSSIER_SORTIE, nom + ".glb"))
    print("[ville] %s : %d triangles" % (nom, sum(len(p.vertices) - 2 for p in objet.data.polygons)))


bpy.ops.wm.read_factory_settings(use_empty=True)
# Blender en français traduit aussi le nom des nœuds (« BSDF guidée ») :
# atelier.py les cherche par leur nom anglais.
bpy.context.preferences.view.use_translate_new_dataname = False
atelier.COULEURS.update(COULEURS_VILLE)
creer_materiaux()
os.makedirs(DOSSIER_SORTIE, exist_ok=True)
random.seed(20)        # Toujours le même hasard : la ville ne change pas d'un essai à l'autre.
sol()
remparts()
les_bannieres()
les_maisons()
place_des_portails()
fontaine(-8.0, -16.0)
armurier()
ecurie()
marche(5.6, -15.0)
vie_de_la_ville()
finir("ville_accueil")
