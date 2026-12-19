"""Le kit de decor modulaire de la premiere zone : la Ville en ruine.

Chaque fonction `construire_xxx()` fabrique UNE piece de decor, en pieces
detachees (des boites, des cylindres...). Elle renvoie la liste des objets.
C'est generer_decor.py qui les colle, les range en ligne et les exporte.

Regles du kit (pour que les pieces s'emboitent comme des Lego) :
- 1 unite = 1 metre, l'origine est AU SOL, au milieu de la base de la piece ;
- la grille de base fait 4 m : une dalle fait 4 x 4, un mur fait 4 de long ;
- les murs sont ranges le long de l'axe X, leur face avant regarde -Y ;
- tout est en blocs simples (boites et cylindres) : la ruine, c'est du beton
  casse, pas besoin de courbes. Ca coute peu a afficher et le style
  dessin anime viendra du shader toon (tache 16).

Pour changer les couleurs : `palette()`. Pour une ruine plus ou moins abimee :
les listes de hauteurs au debut de `construire_mur_ruine`.
"""

import math
import random

import outils_modele as om
from outils_modele import boite, cylindre, rot

# Les dimensions de collision (largeur X, hauteur Z, profondeur Y) de chaque
# piece. Godot s'en sert pour fabriquer les formes de collision.
TAILLES: dict = {
    "dalle_sol": (4.0, 0.3, 4.0),
    "dalle_fissuree": (4.0, 0.3, 4.0),
    "mur_ruine": (4.0, 6.0, 0.8),
    "mur_fenetre": (4.0, 6.0, 0.8),
    "pilier": (1.0, 5.0, 1.0),
    "pilier_casse": (1.0, 2.2, 1.0),
    "gravats": (2.6, 0.9, 2.6),
    "caisse": (1.2, 1.2, 1.2),
    "barriere_beton": (3.0, 1.0, 0.6),
    "lampadaire": (0.5, 5.0, 0.5),
    "epave_voiture": (4.2, 1.5, 1.9),
}


def palette() -> dict:
    """Les couleurs du decor : beton bleute, brique rouille, lueur orange."""
    return {
        "beton": om.materiau("Beton", "#7b8094", 0.95),
        "beton_sombre": om.materiau("BetonSombre", "#4d5164", 0.95),
        "brique": om.materiau("Brique", "#8a5d58", 0.95),
        "metal": om.materiau("Metal", "#3a3e4c", 0.6, 0.6),
        "rouille": om.materiau("Rouille", "#7a4a35", 0.8, 0.3),
        "bois": om.materiau("Bois", "#6e5543", 0.9),
        "verre": om.materiau("Verre", "#2c3350", 0.2),
        "lueur": om.materiau("Lueur", "#ffb866", 0.5, 0.0, "#ff9a3c", 6.0),
        "pneu": om.materiau("Pneu", "#1e2029", 0.9),
    }


def construire_dalle_sol() -> list:
    """Une dalle de sol 4 x 4. Le dessus est a la hauteur 0."""
    m = palette()
    return [
        boite("Dalle", (0, 0, -0.15), (3.96, 3.96, 0.3), m["beton"], biseau=0.03),
        boite("Joint", (0, 0, -0.14), (4.0, 4.0, 0.26), m["beton_sombre"]),
    ]


def construire_dalle_fissuree() -> list:
    """Une dalle dont un coin s'est enfonce."""
    m = palette()
    return [
        boite("DalleBase", (0, 0, -0.18), (4.0, 4.0, 0.24), m["beton_sombre"]),
        boite("MorceauA", (-0.9, -0.9, -0.12), (2.1, 2.1, 0.24), m["beton"], biseau=0.03),
        boite("MorceauB", (1.05, -0.8, -0.1), (1.7, 2.2, 0.2), m["beton"], biseau=0.03,
              rot=rot("Z", 5)),
        boite("MorceauC", (0.2, 1.1, -0.06), (3.5, 1.6, 0.12), m["beton"], biseau=0.03),
    ]


def construire_mur_ruine() -> list:
    """Un mur de 4 m, haut de 6 m, dont le haut est casse en marches."""
    m = palette()
    hauteurs = [6.0, 5.1, 3.6, 4.5]   # une colonne de 1 m de large chacune
    pieces = []
    for i, h in enumerate(hauteurs):
        x = -1.5 + i
        pieces.append(boite(f"Colonne{i}", (x, 0, h / 2), (0.98, 0.8, h), m["beton"],
                            biseau=0.03))
    pieces.append(boite("Socle", (0, 0, 0.5), (4.0, 0.9, 1.0), m["beton_sombre"], biseau=0.04))
    pieces.append(boite("Bande", (0, 0, 2.6), (4.0, 0.86, 0.18), m["beton_sombre"]))
    # Un trou dans le beton : la brique apparait
    pieces.append(boite("Brique", (0.5, -0.36, 1.9), (1.5, 0.2, 1.1), m["brique"]))
    pieces.append(boite("Brique2", (-1.2, -0.36, 4.0), (0.9, 0.2, 0.8), m["brique"]))
    return pieces


def construire_mur_fenetre() -> list:
    """Un mur de 4 m avec une grande fenetre sans vitre."""
    m = palette()
    return [
        boite("PiedGauche", (-1.4, 0, 3.0), (1.2, 0.8, 6.0), m["beton"], biseau=0.03),
        boite("PiedDroit", (1.4, 0, 2.6), (1.2, 0.8, 5.2), m["beton"], biseau=0.03),
        boite("Appui", (0, 0, 1.0), (1.6, 0.8, 2.0), m["beton"], biseau=0.03),
        boite("Linteau", (0, 0, 5.1), (1.6, 0.8, 1.8), m["beton"], biseau=0.03),
        boite("CadreBas", (0, -0.1, 2.05), (1.7, 0.95, 0.1), m["beton_sombre"]),
        boite("Socle", (0, 0, 0.35), (4.0, 0.9, 0.7), m["beton_sombre"], biseau=0.04),
        boite("Barreau", (0.0, 0, 3.0), (0.08, 0.1, 2.0), m["metal"]),
        boite("Brique", (-1.4, -0.36, 3.6), (0.9, 0.2, 1.2), m["brique"]),
    ]


def construire_pilier() -> list:
    """Un pilier de 5 m : base carree, fut rond, chapiteau carre."""
    m = palette()
    return [
        boite("Base", (0, 0, 0.25), (1.0, 1.0, 0.5), m["beton_sombre"], biseau=0.04),
        cylindre("Fut", (0, 0, 2.5), 0.38, 4.0, m["beton"], seg=12),
        boite("Chapiteau", (0, 0, 4.75), (1.0, 1.0, 0.5), m["beton_sombre"], biseau=0.04),
    ]


def construire_pilier_casse() -> list:
    """Le meme pilier, casse net a 2 m, avec son morceau tombe a cote."""
    m = palette()
    return [
        boite("Base", (0, 0, 0.25), (1.0, 1.0, 0.5), m["beton_sombre"], biseau=0.04),
        cylindre("Fut", (0, 0, 1.2), 0.38, 1.4, m["beton"], seg=12),
        cylindre("Cassure", (0.03, 0, 1.95), 0.3, 0.2, m["beton"], seg=7,
                 rot=rot("X", 12)),
        cylindre("Morceau", (0.55, -0.25, 0.3), 0.36, 0.8, m["beton"], seg=12,
                 rot=rot("Y", 80) @ rot("Z", 30)),
    ]


def construire_gravats() -> list:
    """Un tas de blocs de beton et de briques, pose au hasard (mais toujours pareil)."""
    m = palette()
    hasard = random.Random(7)
    pieces = []
    for i in range(11):
        matiere = hasard.choice([m["beton"], m["beton"], m["beton_sombre"], m["brique"]])
        taille = hasard.uniform(0.3, 0.85)
        distance = hasard.uniform(0.0, 1.0) ** 0.7 * 1.1
        angle = hasard.uniform(0, 2 * math.pi)
        hauteur = 0.12 + (1.0 - distance / 1.1) * 0.35
        pieces.append(boite(
            f"Bloc{i}", (math.cos(angle) * distance, math.sin(angle) * distance, hauteur),
            (taille, taille * hasard.uniform(0.6, 1.2), taille * hasard.uniform(0.4, 0.9)),
            matiere, biseau=0.03,
            rot=rot("Z", hasard.uniform(0, 180)) @ rot("X", hasard.uniform(-18, 18))))
    pieces.append(boite("Ferraille", (0.2, 0.1, 0.55), (0.05, 0.05, 1.1), m["rouille"],
                        rot=rot("Y", 35)))
    return pieces


def construire_caisse() -> list:
    """Une caisse en bois cerclee de metal."""
    m = palette()
    pieces = [boite("Caisse", (0, 0, 0.6), (1.2, 1.2, 1.2), m["bois"], biseau=0.03)]
    for i, z in enumerate((0.12, 1.08)):
        pieces.append(boite(f"Cerclage{i}", (0, 0, z), (1.24, 1.24, 0.1), m["metal"]))
    for i, x in enumerate((-0.5, 0.5)):
        pieces.append(boite(f"Montant{i}", (x, 0, 0.6), (0.1, 1.24, 1.2), m["metal"]))
    return pieces


def construire_barriere_beton() -> list:
    """Une barriere de chantier en beton (large en bas, etroite en haut)."""
    m = palette()
    return [
        boite("Pied", (0, 0, 0.2), (3.0, 0.6, 0.4), m["beton"], biseau=0.03),
        boite("Milieu", (0, 0, 0.6), (3.0, 0.4, 0.4), m["beton"], biseau=0.03),
        boite("Haut", (0, 0, 0.88), (3.0, 0.24, 0.24), m["beton"], biseau=0.03),
        boite("Rayure", (0.5, -0.21, 0.6), (0.9, 0.04, 0.3), m["rouille"]),
    ]


def construire_lampadaire() -> list:
    """Un lampadaire tordu dont l'ampoule brille encore."""
    m = palette()
    return [
        cylindre("Socle", (0, 0, 0.25), 0.22, 0.5, m["metal"], seg=8),
        cylindre("Poteau", (0, 0, 2.5), 0.07, 4.6, m["metal"], seg=8),
        boite("Bras", (0.45, 0, 4.85), (1.0, 0.1, 0.1), m["metal"], rot=rot("Y", -8)),
        boite("Abat", (0.95, 0, 4.82), (0.5, 0.3, 0.1), m["metal"]),
        boite("Ampoule", (0.95, 0, 4.74), (0.4, 0.24, 0.08), m["lueur"]),
    ]


def construire_epave_voiture() -> list:
    """Une voiture rouillee, sans roues du cote visible."""
    m = palette()
    pieces = [
        boite("Caisse", (0, 0, 0.62), (4.2, 1.85, 0.7), m["rouille"], biseau=0.08),
        boite("Habitacle", (-0.2, 0, 1.1), (2.3, 1.65, 0.62), m["rouille"], biseau=0.1),
        boite("Vitres", (-0.2, 0, 1.12), (2.34, 1.69, 0.36), m["verre"]),
        boite("Capot", (1.5, 0, 0.98), (1.2, 1.8, 0.1), m["metal"], rot=rot("Y", -4)),
    ]
    for i, (x, y) in enumerate(((1.35, -0.95), (1.35, 0.95), (-1.35, -0.95), (-1.35, 0.95))):
        pieces.append(cylindre(f"Roue{i}", (x, y, 0.36), 0.36, 0.28, m["pneu"], seg=12,
                               rot=rot("X", 90)))
    return pieces


# L'ordre de cette liste est l'ordre dans lequel les pieces sont rangees dans le .blend.
PIECES: dict = {
    "dalle_sol": construire_dalle_sol,
    "dalle_fissuree": construire_dalle_fissuree,
    "mur_ruine": construire_mur_ruine,
    "mur_fenetre": construire_mur_fenetre,
    "pilier": construire_pilier,
    "pilier_casse": construire_pilier_casse,
    "gravats": construire_gravats,
    "caisse": construire_caisse,
    "barriere_beton": construire_barriere_beton,
    "lampadaire": construire_lampadaire,
    "epave_voiture": construire_epave_voiture,
}
