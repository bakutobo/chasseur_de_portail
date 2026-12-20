# Le décor de la salle de départ : une cour d'entraînement en ruine, et les
# mannequins de bois sur lesquels on essaie ses armes.
#
# Même méthode que pour les personnages (voir atelier.py) : des formes simples
# posées à la main, dans la même palette de couleurs.
#
# Pour refaire les fichiers :
#   blender -b --python assets/modeles/scripts_blender/cour.py -- dossier_de_sortie
#
# Il en sort :
#   cour.glb               toute la cour (sol, murs, colonnes, arches, objets)
#   mannequin_socle.glb    le pied du mannequin
#   mannequin_corps.glb    son corps de paille et son casque
#   mannequin_bras.glb     sa barre de bras, avec bouclier et épée de bois
#
# Les repères : X vers la droite, Y vers le fond de la cour, Z vers le haut.
# (Dans Godot, le fond de la cour est du côté -Z.) Le héros apparaît au milieu.
# La cour ne contient que ce qui se VOIT : les murs invisibles qui arrêtent
# le héros sont dans `scenes/zones/salle_test/salle_test.tscn`.

import math
import os
import random
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import atelier
from atelier import boite, coque, creer_materiaux, exporter, profil, reunir, tube

DOSSIER_SORTIE = sys.argv[sys.argv.index("--") + 1]
PIECES = []          # Les pièces de l'objet en cours de fabrication.
PIERRES = ["Pierre", "Pierre", "PierreClaire", "PierreSombre"]

# Le bord de la cour : les murs sont à cette distance du milieu.
BORD = 18.5


def b(centre, taille, materiau, tourne=(0, 0, 0), biseau=0.03, effile=(1.0, 1.0)):
    return boite("decor", centre, taille, materiau, tourne=tourne, biseau=biseau,
                 effile=effile, liste=PIECES)


def t(depart, arrivee, rayon_depart, rayon_arrivee, materiau, cotes=10, lisse=True):
    return tube("decor", depart, arrivee, rayon_depart, rayon_arrivee, materiau,
                cotes=cotes, lisse=lisse, liste=PIECES)


def finir(nom):
    """Réunit les pièces en un seul objet, l'exporte, et vide la liste."""
    objet = reunir(list(PIECES), nom)
    exporter([objet], os.path.join(DOSSIER_SORTIE, nom + ".glb"))
    bpy.data.objects.remove(objet)
    PIECES.clear()


# --- La cour ---------------------------------------------------------------

def sol():
    """De grandes dalles de pierre, toutes un peu différentes. Il en manque
    quelques-unes : la terre et l'herbe ont repris leur place."""
    b((0, 0, -0.30), (BORD * 2 + 2, BORD * 2 + 2, 0.5), "Terre", biseau=0.0)
    b((0, 0, -0.60), (160, 160, 0.2), "Terre", biseau=0.0)      # Le sol au loin.
    for i in range(-9, 9):
        for j in range(-9, 9):
            x, y = i * 2 + 1.0, j * 2 + 1.0
            if random.random() < 0.06 and math.hypot(x, y) > 4:
                for _ in range(4):   # Une touffe d'herbe à la place de la dalle.
                    hx, hy = x + random.uniform(-0.7, 0.7), y + random.uniform(-0.7, 0.7)
                    t((hx, hy, -0.06), (hx + random.uniform(-0.1, 0.1), hy, random.uniform(0.15, 0.3)),
                      0.09, 0.0, "Mousse", cotes=5, lisse=False)
                continue
            creux = random.uniform(0.0, 0.02)
            b((x, y, -0.10 - creux), (random.uniform(1.90, 1.96), random.uniform(1.90, 1.96), 0.2),
              random.choice(PIERRES), tourne=(0, 0, random.uniform(-0.6, 0.6)), biseau=0.02)


def hauteur_du_mur(cote, position):
    """Combien de rangées de pierres le mur garde à cet endroit (il est en ruine)."""
    vague = math.sin(position * 0.45 + cote * 1.7) + 0.6 * math.sin(position * 1.1 + cote * 4.0)
    hauteur = 4.4 + vague * 1.3
    # Une brèche par mur, pas au même endroit.
    breche = (-9.0, 7.0, 11.0, -5.0)[cote]
    if abs(position - breche) < 2.2:
        hauteur = 1.2 + abs(position - breche) * 0.8
    return int(round(hauteur))


def murs():
    """Quatre murs de gros blocs, plus ou moins écroulés, avec des contreforts."""
    for cote in range(4):
        for rangee in range(7):
            decalage = 1.0 if rangee % 2 else 0.0   # Les pierres sont croisées.
            position = -BORD - 1.0 + decalage
            while position <= BORD + 1.0:
                if rangee < hauteur_du_mur(cote, position):
                    long_ = random.uniform(1.86, 1.96)
                    epais = random.uniform(0.95, 1.15)
                    z = rangee * 0.9 + 0.45
                    if cote < 2:    # Les murs du fond et de devant.
                        y = BORD + 0.5 if cote == 0 else -BORD - 0.5
                        b((position, y, z), (long_, epais, 0.86), random.choice(PIERRES), biseau=0.04)
                    else:           # Les murs de gauche et de droite.
                        x = BORD + 0.5 if cote == 2 else -BORD - 0.5
                        b((x, position, z), (epais, long_, 0.86), random.choice(PIERRES), biseau=0.04)
                position += 2.0
        # Les contreforts, tous les 7 mètres, côté cour.
        for position in (-14.0, -7.0, 0.0, 7.0, 14.0):
            haut = max(1, hauteur_du_mur(cote, position) - 1) * 0.9
            if cote < 2:
                y = (BORD - 0.35) * (1 if cote == 0 else -1)
                b((position, y, haut / 2), (1.3, 0.9, haut), "PierreSombre", biseau=0.05, effile=(0.85, 0.7))
            else:
                x = (BORD - 0.35) * (1 if cote == 2 else -1)
                b((x, position, haut / 2), (0.9, 1.3, haut), "PierreSombre", biseau=0.05, effile=(0.7, 0.85))


def colonne(x, y, hauteur, cassee=False):
    """Une colonne ronde en tambours de pierre. Cassée, ses morceaux sont par terre."""
    b((x, y, 0.20), (1.5, 1.5, 0.4), "PierreSombre", biseau=0.05)
    b((x, y, 0.52), (1.25, 1.25, 0.24), "Pierre", biseau=0.05)
    z = 0.64
    while z < hauteur - 0.01:
        haut = min(0.8, hauteur - z)
        t((x, y, z), (x, y, z + haut - 0.02), 0.50, 0.49, random.choice(PIERRES), cotes=14)
        z += haut
    if cassee:
        # Le dernier tambour est de travers, deux autres ont roulé au sol.
        t((x + 1.6, y - 0.6, 0.48), (x + 2.35, y - 0.9, 0.48), 0.48, 0.48, "Pierre", cotes=14)
        t((x - 1.2, y + 1.5, 0.46), (x - 1.5, y + 2.2, 0.50), 0.46, 0.46, "PierreClaire", cotes=14)
        b((x + 0.9, y + 1.1, 0.16), (0.7, 0.5, 0.34), "PierreSombre", tourne=(10, 5, 30), biseau=0.06)
    else:
        b((x, y, hauteur + 0.14), (1.3, 1.3, 0.28), "Pierre", biseau=0.05)
        b((x, y, hauteur + 0.42), (1.6, 1.6, 0.28), "PierreSombre", biseau=0.05)


def arche(x, y):
    """Une arche de pierre : chaque portail s'ouvre dedans. Elle regarde le milieu."""
    for cote in (-1, 1):
        for rangee in range(5):
            b((x, y + cote * 2.55, rangee * 0.9 + 0.45), (1.25, 1.15, 0.86), random.choice(PIERRES),
              biseau=0.05)
        b((x, y + cote * 2.55, 0.14), (1.6, 1.5, 0.28), "PierreSombre", biseau=0.05)
    # Les pierres de la voûte, en demi-cercle.
    for i in range(9):
        angle = math.radians(i * 22.5)
        b((x, y + math.cos(angle) * 2.55, 4.5 + math.sin(angle) * 1.5), (1.2, 1.02, 0.95),
          "PierreClaire" if i == 4 else random.choice(PIERRES),
          tourne=(90 - i * 22.5, 0, 0) if False else (i * 22.5 - 90, 0, 0), biseau=0.05)


def brasero(x, y):
    """Un panier de fer sur trois pieds, avec des braises qui brillent."""
    for i in range(3):
        angle = math.radians(i * 120 + 30)
        t((x + math.cos(angle) * 0.42, y + math.sin(angle) * 0.42, 0.0),
          (x + math.cos(angle) * 0.18, y + math.sin(angle) * 0.18, 0.95), 0.03, 0.03, "AcierSombre", cotes=6)
    profil("decor", [((x, y, 0.92), 0.16, 0.16), ((x, y, 1.05), 0.36, 0.36), ((x, y, 1.26), 0.42, 0.42)],
           "AcierSombre", cotes=12).name = "Panier"
    PIECES.append(atelier.PIECES.pop())
    t((x, y, 1.24), (x, y, 1.28), 0.43, 0.43, "Rouille", cotes=12)
    coque("decor", (x, y, 1.26), (0.36, 0.36, 0.16), "Feu", segments=10, anneaux=6)
    PIECES.append(atelier.PIECES.pop())
    for _ in range(5):
        fx, fy = x + random.uniform(-0.2, 0.2), y + random.uniform(-0.2, 0.2)
        t((fx, fy, 1.30), (fx * 0.3 + x * 0.7, fy * 0.3 + y * 0.7, 1.30 + random.uniform(0.25, 0.5)),
          0.10, 0.0, "Feu", cotes=6)


def tonneau(x, y):
    profil("decor", [((x, y, 0.0), 0.30, 0.30), ((x, y, 0.45), 0.37, 0.37), ((x, y, 0.9), 0.30, 0.30)],
           "Bois", cotes=12)
    PIECES.append(atelier.PIECES.pop())
    for z in (0.12, 0.45, 0.78):
        rayon = 0.385 if z == 0.45 else 0.335
        t((x, y, z - 0.03), (x, y, z + 0.03), rayon, rayon, "Rouille", cotes=12)


def caisse(x, y, z, taille, angle):
    b((x, y, z + taille / 2), (taille, taille, taille), "Bois", tourne=(0, 0, angle), biseau=0.02)
    for cz in (0.12, taille - 0.12):
        b((x, y, z + cz), (taille + 0.04, taille + 0.04, 0.10), "Cuir", tourne=(0, 0, angle), biseau=0.01)


def ratelier(x, y):
    """Un râtelier d'armes : deux poteaux, deux barres, des épées et des lances."""
    for cx in (-1.1, 1.1):
        b((x + cx, y, 0.9), (0.14, 0.14, 1.8), "Bois", biseau=0.02)
        b((x + cx, y, 0.05), (0.2, 0.9, 0.1), "Bois", biseau=0.02)
    for z in (0.5, 1.5):
        b((x, y, z), (2.4, 0.10, 0.10), "Bois", biseau=0.02)
    for cx in (-0.7, -0.25, 0.2):      # Trois épées, la pointe en bas.
        b((x + cx, y + 0.10, 1.05), (0.07, 0.02, 1.1), "Acier", biseau=0.008, tourne=(6, 0, 0))
        b((x + cx, y + 0.16, 1.62), (0.30, 0.04, 0.05), "Laiton", biseau=0.01)
        t((x + cx, y + 0.17, 1.64), (x + cx, y + 0.19, 1.86), 0.022, 0.022, "Cuir", cotes=8)
    for cx in (0.6, 0.9):              # Deux lances.
        t((x + cx, y + 0.12, 0.0), (x + cx, y + 0.20, 2.5), 0.025, 0.025, "Bois", cotes=8)
        t((x + cx, y + 0.20, 2.5), (x + cx, y + 0.21, 2.85), 0.05, 0.0, "Acier", cotes=4, lisse=False)


def banniere(x, y):
    """Une bannière déchirée, pendue en haut du mur du fond."""
    b((x, y, 5.0), (1.8, 0.08, 0.08), "Bois", biseau=0.02)
    for i, (longueur, couleur) in enumerate(((2.6, "Tissu"), (2.1, "TissuSombre"), (2.9, "Tissu"))):
        cx = x - 0.5 + i * 0.5
        b((cx, y - 0.02, 5.0 - longueur / 2), (0.48, 0.02, longueur), couleur, biseau=0.005)
    b((x, y - 0.04, 4.3), (0.5, 0.02, 0.5), "Laiton", tourne=(0, 45, 0), biseau=0.005)


def gravats(x, y, nombre):
    for _ in range(nombre):
        taille = random.uniform(0.25, 0.8)
        gx, gy = x + random.uniform(-1.6, 1.6), y + random.uniform(-1.2, 1.2)
        b((gx, gy, taille * 0.3), (taille * 1.3, taille, taille * 0.7), random.choice(PIERRES),
          tourne=(random.uniform(-20, 20), random.uniform(-20, 20), random.uniform(0, 180)), biseau=0.06)


def arbre_mort(x, y):
    tronc = [(x, y, 0.0), (x + 0.2, y + 0.1, 1.6), (x - 0.1, y + 0.3, 3.0), (x + 0.3, y + 0.2, 4.2)]
    rayons = [0.34, 0.26, 0.18, 0.10]
    for i in range(3):
        t(tronc[i], tronc[i + 1], rayons[i], rayons[i + 1], "Bois", cotes=8)
    for depart, arrivee in (((x + 0.2, y + 0.1, 1.6), (x + 1.4, y - 0.3, 2.7)),
                            ((x - 0.1, y + 0.3, 3.0), (x - 1.3, y + 0.8, 3.9)),
                            ((x + 0.3, y + 0.2, 4.2), (x + 0.9, y + 0.9, 5.3)),
                            ((x + 1.4, y - 0.3, 2.7), (x + 1.9, y - 0.2, 3.6))):
        t(depart, arrivee, 0.10, 0.02, "Bois", cotes=6)


def faire_la_cour():
    random.seed(7)     # Toujours le même hasard : la cour ne change pas d'un essai à l'autre.
    sol()
    murs()
    colonne(-13, 13, 5.2)
    colonne(13, 13, 2.0, cassee=True)
    colonne(-13, -13, 2.6, cassee=True)
    colonne(13, -13, 5.2)
    arche(-11.2, 1.0)          # Derrière le portail de l'arène.
    arche(11.2, 1.0)           # Derrière le portail du donjon.
    for x, y in ((-4.5, 10.5), (4.5, 10.5), (-16.5, -16.5), (16.5, -16.5)):
        brasero(x, y)
    ratelier(-7.5, -16.6)
    tonneau(6.0, -16.8)
    tonneau(6.8, -16.6)
    tonneau(6.4, -16.0)
    caisse(8.2, -16.7, 0.0, 0.9, 8)
    caisse(9.2, -16.6, 0.0, 0.8, -12)
    caisse(8.6, -16.7, 0.9, 0.7, 25)
    banniere(-6.0, BORD - 0.15)
    banniere(6.0, BORD - 0.15)
    gravats(7.0, BORD - 1.6, 9)        # Au pied des brèches.
    gravats(-9.0, -BORD + 1.6, 8)
    gravats(BORD - 1.6, 11.0, 8)
    gravats(-BORD + 1.6, -5.0, 8)
    arbre_mort(-22.0, 9.0)             # Dehors, visibles par-dessus les murs.
    arbre_mort(23.0, -6.0)
    arbre_mort(4.0, 24.0)
    finir("cour")


# --- Le mannequin d'entraînement -------------------------------------------
# Trois morceaux, pour que le jeu puisse en faire bouger deux : le corps
# (il tangue quand il est sonné) et les bras (ils se lèvent avant un coup).
# Le corps et les bras sont fabriqués autour de la hauteur 0 : c'est le jeu
# qui les pose à la bonne hauteur. Le visage regarde vers +Y.

def faire_le_mannequin():
    # Le socle : un pied en croix et un poteau.
    b((0, 0, 0.06), (1.0, 0.16, 0.12), "Bois", biseau=0.02)
    b((0, 0, 0.06), (0.16, 1.0, 0.12), "Bois", biseau=0.02)
    for dx, dy in ((0.3, 0), (-0.3, 0), (0, 0.3), (0, -0.3)):
        t((dx, dy, 0.10), (dx * 0.15, dy * 0.15, 0.55), 0.035, 0.035, "Bois", cotes=6)
    t((0, 0, 0.0), (0, 0, 1.0), 0.07, 0.065, "Bois", cotes=8)
    finir("mannequin_socle")

    # Le corps (son milieu est à 1,3 m du sol) : un sac de toile bourré de paille.
    profil("decor", [((0, 0, -0.50), 0.20, 0.17), ((0, 0, -0.25), 0.30, 0.24), ((0, 0, 0.15), 0.33, 0.25),
                     ((0, 0, 0.40), 0.28, 0.22), ((0, 0, 0.50), 0.12, 0.12)], "Toile", cotes=14)
    PIECES.append(atelier.PIECES.pop())
    for z in (-0.38, 0.05):           # Des cordes qui serrent le sac.
        t((0, 0, z), (0, 0, z + 0.035), 0.315 if z > 0 else 0.26, 0.315 if z > 0 else 0.26, "Corde", cotes=14)
    for _ in range(10):               # De la paille qui dépasse en bas.
        angle = random.uniform(0, math.tau)
        t((math.cos(angle) * 0.14, math.sin(angle) * 0.12, -0.48),
          (math.cos(angle) * 0.24, math.sin(angle) * 0.2, -0.70), 0.02, 0.0, "Paille", cotes=4, lisse=False)
    # Une cible peinte sur la poitrine.
    t((0, 0.235, 0.10), (0, 0.262, 0.10), 0.14, 0.14, "Tissu", cotes=14)
    t((0, 0.250, 0.10), (0, 0.272, 0.10), 0.07, 0.07, "Os", cotes=12)
    # La tête : un sac de toile sous un vieux casque de fer rouillé.
    coque("decor", (0, 0, 0.68), (0.20, 0.20, 0.22), "Toile", segments=12, anneaux=8)
    PIECES.append(atelier.PIECES.pop())
    coque("decor", (0, 0, 0.72), (0.23, 0.24, 0.22), "Rouille", coupe_sous=0.70, segments=12, anneaux=8)
    PIECES.append(atelier.PIECES.pop())
    b((0, 0.20, 0.64), (0.05, 0.05, 0.20), "Rouille", biseau=0.01)      # Le nasal du casque.
    t((0, 0, 0.70), (0, 0, 0.73), 0.26, 0.26, "Rouille", cotes=12)
    finir("mannequin_corps")

    # Les bras (à 1,5 m du sol) : une barre, un bouclier de bois, une épée de bois.
    t((-0.75, 0, 0), (0.75, 0, 0), 0.045, 0.045, "Bois", cotes=8)
    for x in (-0.45, 0.45):
        t((x - 0.04, 0, 0), (x + 0.04, 0, 0), 0.06, 0.06, "Corde", cotes=8)
    t((-0.72, 0.06, -0.05), (-0.72, 0.11, -0.05), 0.30, 0.30, "Bois", cotes=14)
    t((-0.72, 0.11, -0.05), (-0.72, 0.15, -0.05), 0.09, 0.05, "Rouille", cotes=10)
    t((-0.72, 0.105, -0.05), (-0.72, 0.115, -0.05), 0.31, 0.31, "Rouille", cotes=14)
    b((0.74, 0.30, 0.0), (0.06, 0.9, 0.03), "Bois", biseau=0.01)
    b((0.74, -0.08, 0.0), (0.05, 0.05, 0.26), "Bois", biseau=0.01)
    finir("mannequin_bras")


bpy.ops.wm.read_factory_settings(use_empty=True)
creer_materiaux()
os.makedirs(DOSSIER_SORTIE, exist_ok=True)
faire_la_cour()
random.seed(3)
faire_le_mannequin()
