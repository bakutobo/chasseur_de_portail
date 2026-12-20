# Les fruits de pouvoir, et le socle de pierre sur lequel ils poussent.
#
# Même méthode que le reste (voir atelier.py). Trois fruits, inventés pour ce
# jeu : chacun a sa forme, pour qu'on le reconnaisse de loin.
#   - fruit_seuil : rond, entouré d'une spirale de sève bleue (la couleur des portails) ;
#   - fruit_echo  : deux fruits jumeaux collés, l'un plus petit, comme un son et son écho ;
#   - fruit_ronce : allongé et hérissé d'épines.
#
# Pour refaire les fichiers :
#   blender -b --python assets/modeles/scripts_blender/fruits.py -- assets/modeles/objets
#
# Un fruit fait environ 30 cm (c'est gros : on doit le voir). Son origine est
# au milieu du fruit. Le socle a son origine au sol.

import math
import os
import random
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import atelier
from atelier import boite, coque, creer_materiaux, exporter, profil, reunir, tube

DOSSIER_SORTIE = sys.argv[sys.argv.index("--") + 1]
PIECES = []


def b(centre, taille, materiau, tourne=(0, 0, 0), biseau=0.02, effile=(1.0, 1.0)):
    return boite("objet", centre, taille, materiau, tourne=tourne, biseau=biseau, effile=effile, liste=PIECES)


def t(depart, arrivee, rayon_depart, rayon_arrivee, materiau, cotes=8, lisse=True):
    return tube("objet", depart, arrivee, rayon_depart, rayon_arrivee, materiau, cotes=cotes, lisse=lisse,
                liste=PIECES)


def boule(centre, rayons, materiau):
    coque("objet", centre, rayons, materiau, segments=14, anneaux=10)
    PIECES.append(atelier.PIECES.pop())


def finir(nom):
    objet = reunir(list(PIECES), nom)
    exporter([objet], os.path.join(DOSSIER_SORTIE, nom + ".glb"))
    bpy.data.objects.remove(objet)
    PIECES.clear()


def queue_et_feuille(haut):
    """La queue du fruit, et une feuille."""
    t((0, 0, haut - 0.01), (0.02, 0.01, haut + 0.07), 0.012, 0.008, "Bois", cotes=6)
    b((0.06, 0.01, haut + 0.06), (0.11, 0.05, 0.008), "Feuille", tourne=(0, -25, 10), biseau=0.003, effile=(0.4, 0.6))


def fruit_seuil():
    boule((0, 0, 0), (0.15, 0.15, 0.14), "PeauSeuil")
    # La spirale de sève : des petits tronçons qui montent en tournant.
    precedent = None
    for i in range(41):
        part = i / 40.0
        hauteur = -0.125 + part * 0.25
        rayon = 0.152 * math.sqrt(max(0.0, 1 - (hauteur / 0.14) ** 2))
        angle = part * math.tau * 2.5
        point = (math.cos(angle) * rayon, math.sin(angle) * rayon, hauteur)
        if precedent is not None:
            t(precedent, point, 0.009, 0.009, "SeveSeuil", cotes=5)
        precedent = point
    queue_et_feuille(0.14)
    finir("fruit_seuil")


def fruit_echo():
    boule((0, 0, 0), (0.13, 0.13, 0.14), "PeauEcho")
    boule((0.15, 0.0, 0.03), (0.085, 0.085, 0.09), "PeauEcho")
    boule((0.245, 0.0, 0.06), (0.05, 0.05, 0.055), "PeauEcho")
    # Des anneaux de sève, comme des ondes.
    for x, rayon in ((0.0, 0.134), (0.15, 0.089), (0.245, 0.054)):
        t((x - 0.006, 0, 0.03 * (x / 0.15)), (x + 0.006, 0, 0.03 * (x / 0.15)), rayon, rayon, "SeveEcho", cotes=14)
    queue_et_feuille(0.14)
    finir("fruit_echo")


def fruit_ronce():
    profil("objet", [((0, 0, -0.17), 0.03, 0.03), ((0, 0, -0.08), 0.11, 0.11), ((0, 0, 0.04), 0.12, 0.12),
                     ((0, 0, 0.13), 0.07, 0.07), ((0, 0, 0.16), 0.02, 0.02)], "PeauRonce", cotes=12)
    PIECES.append(atelier.PIECES.pop())
    for rangee, (hauteur, rayon, nombre) in enumerate(((-0.09, 0.10, 6), (-0.01, 0.12, 7), (0.07, 0.105, 6))):
        for i in range(nombre):
            angle = math.tau * (i + rangee * 0.5) / nombre
            pied = (math.cos(angle) * rayon, math.sin(angle) * rayon, hauteur)
            pointe = (math.cos(angle) * (rayon + 0.07), math.sin(angle) * (rayon + 0.07), hauteur + 0.03)
            t(pied, pointe, 0.016, 0.0, "SeveRonce" if (i + rangee) % 3 == 0 else "Os", cotes=5, lisse=False)
    queue_et_feuille(0.16)
    finir("fruit_ronce")


def socle():
    """Un petit autel de pierre, avec une racine qui en sort pour porter le fruit."""
    b((0, 0, 0.09), (0.9, 0.9, 0.18), "PierreSombre", biseau=0.03)
    b((0, 0, 0.26), (0.7, 0.7, 0.16), "Pierre", biseau=0.03)
    b((0, 0, 0.55), (0.46, 0.46, 0.42), "PierreClaire", biseau=0.03, effile=(0.85, 0.85))
    b((0, 0, 0.80), (0.6, 0.6, 0.1), "Pierre", biseau=0.03)
    # Des racines qui grimpent le long de l'autel.
    for angle_depart in (0.4, 2.5, 4.4):
        precedent = (math.cos(angle_depart) * 0.5, math.sin(angle_depart) * 0.5, 0.0)
        for i in range(1, 7):
            part = i / 6.0
            angle = angle_depart + part * 1.2
            rayon = 0.5 - part * 0.42
            point = (math.cos(angle) * rayon, math.sin(angle) * rayon, part * 0.9)
            t(precedent, point, 0.035 - part * 0.02, 0.032 - part * 0.02, "Bois", cotes=6)
            precedent = point
    b((0.2, 0.25, 0.33), (0.14, 0.02, 0.1), "Mousse", tourne=(0, 0, 50), biseau=0.005)
    finir("socle_fruit")


bpy.ops.wm.read_factory_settings(use_empty=True)
creer_materiaux()
os.makedirs(DOSSIER_SORTIE, exist_ok=True)
random.seed(4)
fruit_seuil()
fruit_echo()
fruit_ronce()
socle()
