# Fabrique givre.png : le dessin commun à toute la glace du Fruit de Givre.
#   rouge : des fougères de givre (sol gelé, corps gelés)
#   vert  : des cassures, comme au cœur d'un glaçon
#   bleu  : un nuage doux (neige, voile blanc)
# L'image se répète sans bord visible.
#
#     python3 givre.py ../givre.png
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.spatial import cKDTree

N = 1024
GRAND = 2            # dessiné deux fois plus grand, puis réduit : des traits doux
hasard = np.random.default_rng(11)


def nuage(graine, tailles):
    """Un bruit doux qui se répète."""
    r = np.random.default_rng(graine)
    total = np.zeros((N, N))
    for taille in tailles:
        couche = nd.gaussian_filter(r.standard_normal((N, N)), taille, mode="wrap")
        total += couche / couche.std() * taille ** 0.75
    total /= total.std()
    return np.clip(0.5 + total * 0.2, 0, 1)


def fougeres(nombre):
    """Des tiges courbes ; de chaque côté, des branches à 60 degrés, qui se
    ramifient encore : la forme que prend le givre sur une vitre."""
    cote = N * GRAND
    image = Image.new("L", (cote, cote), 0)
    crayon = ImageDraw.Draw(image)

    def trait(a, b, largeur, force):
        for dx in (-cote, 0, cote):
            for dy in (-cote, 0, cote):
                p, q = (a[0] + dx, a[1] + dy), (b[0] + dx, b[1] + dy)
                if max(p[0], q[0]) < -9 or min(p[0], q[0]) > cote + 9 or max(p[1], q[1]) < -9 or min(p[1], q[1]) > cote + 9:
                    continue
                crayon.line([p, q], fill=int(force), width=max(1, int(round(largeur))))

    def branche(point, angle, longueur, niveau, force):
        pas = 9.0 * GRAND
        etapes = max(2, int(longueur / pas))
        courbure = hasard.normal(0, 0.028)
        for k in range(etapes):
            part = k / etapes
            suivant = (point[0] + np.cos(angle) * pas, point[1] + np.sin(angle) * pas)
            trait(point, suivant, (3.4 - niveau * 0.9) * GRAND * 0.5 * (1.15 - part), force * (1 - 0.45 * part))
            point = suivant
            angle += courbure + hasard.normal(0, 0.03)
            if niveau < 2 and k > 0:
                reste = longueur * (1 - part) * (0.42 if niveau == 0 else 0.36) * hasard.uniform(0.6, 1.1)
                for sens in (-1, 1):
                    if hasard.random() < 0.93:
                        branche(point, angle + sens * np.radians(58), reste, niveau + 1, force * 0.86)

    for _ in range(nombre):
        depart = hasard.uniform(0, cote, 2)
        tour = hasard.uniform(0, 2 * np.pi)
        for k in range(int(hasard.integers(2, 5))):
            branche(tuple(depart), tour + k * np.pi / 3 * hasard.integers(1, 3), hasard.uniform(150, 330) * GRAND, 0, hasard.uniform(165, 255))
    return np.asarray(image.resize((N, N), Image.BOX)) / 255.0


def cassures():
    """Des facettes : le trait fin entre deux cellules, et un dégradé dedans."""
    total = np.zeros((N, N))
    y, x = np.mgrid[0:N, 0:N]
    for nombre, force, finesse in ((16, 1.0, 2.2), (60, 0.5, 1.4)):
        points = hasard.uniform(0, N, (nombre, 2))
        teinte = hasard.uniform(0, 1, nombre)
        tous = np.concatenate([points + (dx, dy) for dx in (-N, 0, N) for dy in (-N, 0, N)])
        # On tord un peu l'espace : une cassure n'est jamais toute droite.
        tord = 26 * (nuage(nombre, (30, 14)) - 0.5), 26 * (nuage(nombre + 1, (30, 14)) - 0.5)
        distances, numeros = cKDTree(tous).query(np.stack([x + tord[0], y + tord[1]], -1).reshape(-1, 2), k=2)
        ecart = (distances[:, 1] - distances[:, 0]).reshape(N, N)
        trait = np.exp(-ecart / finesse)
        voile = np.exp(-ecart / 38.0) * teinte[numeros[:, 0] % nombre].reshape(N, N) ** 2
        total = np.maximum(total, force * (0.85 * trait * (0.35 + 0.65 * nuage(nombre + 2, (40, 20))) + 0.5 * voile))
    return np.clip(total, 0, 1)


feuilles = fougeres(34)
rouge = np.clip(feuilles + 0.55 * nd.gaussian_filter(feuilles, 2.5, mode="wrap") + 0.35 * nd.gaussian_filter(feuilles, 9, mode="wrap"), 0, 1)
image = np.stack([rouge, cassures(), nuage(5, (60, 28, 12, 5, 2))], -1)
Image.fromarray((image * 255).astype(np.uint8)).save(sys.argv[1])
