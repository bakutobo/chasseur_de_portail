# fabriquer_feuilles.py : les images à trous de la forêt de Vertombre, dessinées
# par le calcul (aucune photo).
#
# Pour les refaire (Python avec Pillow) :
#   python assets/textures/vertombre/fabriquer_feuilles.py
#
# Il en sort, dans ce dossier, deux images de quatre dessins chacune :
#   rameaux.png    quatre gros rameaux de chêne, serrés, pour les couronnes ;
#   sousbois.png   en bas : deux touffes de fougères ; en haut : une branche de
#                  ronce feuillue et une touffe d'herbes sèches.
#
# CE NE SONT PAS LES VRAIES COULEURS : rouge = l'ombre et la lumière du dessin,
# vert = la place dans la palette (0 à 1), bleu = 1 sur le bois. Le shader
# `feuilles_vertombre.gdshader` y met les teintes de l'automne ou du printemps :
# la même image sert aux deux visages de la ville.

import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

ICI = os.path.dirname(os.path.abspath(__file__))
TAILLE = 2048           # L'image finie ; on dessine deux fois plus grand.
DEMI = TAILLE           # Un quart d'image, à la taille du dessin.


def couleur(ombre, palette, bois=False):
    return (int(255 * max(0.0, min(1.0, ombre))), int(255 * max(0.0, min(1.0, palette))), 255 if bois else 0, 255)


def trait(d, points, r0, r1, teinte):
    """Une tige qui s'affine."""
    n = len(points) - 1
    for i in range(n):
        (x0, y0), (x1, y1) = points[i], points[i + 1]
        r = r0 + (r1 - r0) * i / n
        d.line((x0, y0, x1, y1), fill=teinte, width=max(1, int(r * 2)))
        d.ellipse((x1 - r, y1 - r, x1 + r, y1 + r), fill=teinte)


def feuille_de_chene(d, x, y, angle, long, ombre, palette):
    """Une feuille à lobes ronds : une moitié plus claire que l'autre."""
    ca, sa = math.cos(angle), math.sin(angle)
    large = long * random.uniform(0.26, 0.34)
    plie = random.uniform(0.35, 1.0)

    def point(t, w):
        return (x + ca * t * long - sa * w, y + sa * t * long + ca * w)
    for cote, force in ((-1, 1.0), (1, 0.8)):
        k = 1.0 if cote < 0 else plie
        bord = [point(0, 0)]
        for i in range(25):
            t = i / 24
            profil = math.sin(math.pi * min(1.0, t * 0.96 + 0.04)) ** 0.7 * (0.55 + 0.55 * t)
            lobe = 0.74 + 0.26 * math.cos(t * math.tau * 3.5 + 2.6)
            bord.append(point(0.08 + 0.92 * t, cote * large * profil * lobe * k))
        d.polygon(bord, fill=couleur(ombre * force, palette))
    d.line((*point(0, 0), *point(0.92, 0)), fill=couleur(ombre * 1.25, palette - 0.08), width=max(2, int(long * 0.025)))
    for i in range(1, 5):
        t = 0.12 + 0.17 * i
        for cote in (-1, 1):
            d.line((*point(t, 0), *point(t + 0.12, cote * large * 0.55 * (1.0 if cote < 0 else plie))),
                   fill=couleur(ombre * 1.1, palette - 0.05), width=max(1, int(long * 0.014)))


def rameau(d, ox, oy, graine):
    """Un gros rameau vu de côté : il part du milieu du bas du quart."""
    random.seed(graine)
    bas = (ox + DEMI / 2, oy + DEMI * 0.985)
    tiges, feuilles = [], []

    def pousser(x, y, angle, long, r, etage):
        points = [(x, y)]
        n = 7
        for _ in range(n):
            angle += random.uniform(-0.16, 0.16)
            x += math.cos(angle) * long / n
            y += math.sin(angle) * long / n
            points.append((x, y))
        tiges.append((points, r, r * 0.45))
        if etage < 2:
            for i in range(2, n + 1):
                for sens in (-1, 1):
                    if random.random() < (0.95 if etage == 0 else 0.6):
                        pousser(*points[i], angle + sens * random.uniform(0.5, 1.05), long * random.uniform(0.38, 0.6), r * 0.5, etage + 1)
        if etage:
            for i in range(1, n + 1):
                for _ in range(2 if etage == 2 else 1):
                    feuilles.append((*points[i], angle + random.uniform(-1.3, 1.3)))
            for _ in range(3):
                feuilles.append((*points[-1], angle + random.uniform(-0.9, 0.9)))
    pousser(*bas, -math.pi / 2, DEMI * 0.62, 15, 0)
    dedans = [(x, y, a) for x, y, a in feuilles
              if ((x - ox - DEMI / 2) / (DEMI * 0.4)) ** 2 + ((y - oy - DEMI * 0.47) / (DEMI * 0.4)) ** 2 < 1.0]
    random.shuffle(dedans)
    for points, r0, r1 in tiges:
        if all(ox + 20 < x < ox + DEMI - 20 and oy + 20 < y for x, y in points):
            trait(d, points, r0, r1, couleur(0.34, 0.5, True))
    for i, (x, y, a) in enumerate(dedans):
        # Les premières dessinées sont derrière : plus sombres.
        devant = i / len(dedans)
        haut = 1.0 - (y - oy) / DEMI
        ombre = 0.26 + 0.42 * devant ** 1.4 + 0.2 * haut + random.uniform(-0.08, 0.08)
        feuille_de_chene(d, x, y, a, DEMI * random.uniform(0.062, 0.094), ombre, random.gauss(0.5, 0.21))


def fougere(d, ox, oy, graine):
    """Une touffe de fougères : des palmes qui partent du pied et retombent."""
    random.seed(graine)
    n = 11
    ordre = sorted(range(n), key=lambda i: -abs(i - (n - 1) / 2))
    for rang, i in enumerate(ordre):
        ecart = (i - (n - 1) / 2) / ((n - 1) / 2)
        angle = -math.pi / 2 + ecart * 1.02 + random.uniform(-0.08, 0.08)
        long = DEMI * (0.82 - 0.2 * abs(ecart)) * random.uniform(0.82, 1.0)
        x, y = ox + DEMI / 2 + ecart * 26, oy + DEMI * 0.985
        ombre = 0.3 + 0.38 * rang / n
        palette = random.uniform(0.25, 0.75)
        points = [(x, y)]
        pas = 46
        for k in range(pas):
            angle += (0.022 if ecart > 0 else -0.022) * (abs(ecart) * 1.3 + 0.12) * (k / pas) * 2.0
            x += math.cos(angle) * long / pas
            y += math.sin(angle) * long / pas
            points.append((x, y))
        for k in range(5, pas):
            t = k / pas
            l = DEMI * 0.105 * math.sin(math.pi * min(1.0, 0.13 + t * 0.87)) ** 0.8 * (1.12 - 0.45 * t)
            px, py = points[k]
            a = math.atan2(points[k + 1][1] - py, points[k + 1][0] - px) if k < pas else angle
            for sens in (-1, 1):
                b = a + sens * 1.12
                for m in range(5):        # Les petites folioles de chaque foliole.
                    s = (m + 0.5) / 5
                    qx, qy = px + math.cos(b) * l * s, py + math.sin(b) * l * s
                    r = l * 0.15 * (1.15 - s)
                    e = l * 0.13
                    d.polygon([(qx + math.cos(b) * e, qy + math.sin(b) * e), (qx - math.sin(b) * r, qy + math.cos(b) * r),
                               (qx - math.cos(b) * e, qy - math.sin(b) * e), (qx + math.sin(b) * r, qy - math.cos(b) * r)],
                              fill=couleur(ombre * (1.12 if sens < 0 else 0.86) + random.uniform(-0.03, 0.03), palette + 0.1 * t))
        trait(d, points, 6, 2, couleur(ombre * 0.9, palette - 0.15))


def branche_de_ronce(d, ox, oy, graine):
    random.seed(graine)
    x, y, angle = ox + DEMI / 2, oy + DEMI * 0.985, -math.pi / 2 - 0.25
    points = [(x, y)]
    for _ in range(26):
        angle += random.uniform(-0.1, 0.13)
        x += math.cos(angle) * DEMI * 0.034
        y += math.sin(angle) * DEMI * 0.034
        points.append((x, y))
    trait(d, points, 15, 5, couleur(0.3, 0.5, True))
    for i in range(1, 26):
        px, py = points[i]
        for sens in (-1, 1):
            a = angle + sens * 1.3 + random.uniform(-0.3, 0.3)
            d.polygon([(px - 9, py), (px + 9, py), (px + math.cos(a) * 40, py + math.sin(a) * 40)], fill=couleur(0.42, 0.5, True))
        if i % 2:
            sens = 1 if i % 4 == 1 else -1
            a = angle + sens * random.uniform(0.7, 1.2)
            qx, qy = px + math.cos(a) * DEMI * 0.08, py + math.sin(a) * DEMI * 0.08
            trait(d, [(px, py), (qx, qy)], 5, 3, couleur(0.35, 0.5, True))
            for k in (-1, 1, 0):          # Trois folioles pointues.
                b = a + k * 0.95
                long = DEMI * random.uniform(0.09, 0.115)
                ombre = random.uniform(0.38, 0.62)
                for cote, force in ((-1, 1.0), (1, 0.78)):
                    bord = [(qx, qy)]
                    for m in range(13):
                        t = m / 12
                        w = cote * long * 0.36 * math.sin(math.pi * t ** 0.75) * (1.0 + 0.14 * (m % 2))
                        bord.append((qx + math.cos(b) * t * long - math.sin(b) * w, qy + math.sin(b) * t * long + math.cos(b) * w))
                    d.polygon(bord, fill=couleur(ombre * force, random.uniform(0.3, 0.8)))


def herbes_seches(d, ox, oy, graine):
    random.seed(graine)
    for i in range(150):
        x, y = ox + DEMI * (0.5 + random.gauss(0, 0.1)), oy + DEMI * 0.985
        angle = -math.pi / 2 + (x - ox - DEMI / 2) / DEMI * 2.2 + random.gauss(0, 0.16)
        long = DEMI * random.uniform(0.35, 0.86)
        plie = random.uniform(-0.05, 0.05)
        points = [(x, y)]
        for _ in range(14):
            angle += plie
            x += math.cos(angle) * long / 14
            y += math.sin(angle) * long / 14
            points.append((x, y))
        if min(p[0] for p in points) < ox + 10 or max(p[0] for p in points) > ox + DEMI - 10:
            continue
        trait(d, points, random.uniform(5, 9), 1.5, couleur(0.25 + 0.5 * i / 150 + random.uniform(-0.06, 0.06), random.uniform(0.2, 0.9)))


def finir(image, nom):
    """Réduit, puis étale les couleurs sous les trous : sans cela, un bord noir
    entoure chaque feuille vue de loin."""
    petite = image.convert("RGBa").resize((TAILLE, TAILLE), Image.LANCZOS).convert("RGBA")
    alpha = petite.getchannel("A")
    fond = petite.convert("RGBa")
    for rayon in (3, 9, 30):
        etalee = fond.filter(ImageFilter.GaussianBlur(rayon)).convert("RGBA")
        etalee.putalpha(etalee.getchannel("A").point(lambda a: 255 if a > 3 else 0))
        dessous = etalee.copy()
        dessous.alpha_composite(petite)
        petite = dessous
    rvb = Image.new("RGB", petite.size, (110, 128, 0))
    rvb.paste(petite, (0, 0), petite)
    rvb.putalpha(alpha)
    rvb.save(os.path.join(ICI, nom))
    print(nom, "couvert à %.0f %%" % (100 * sum(alpha.resize((256, 256), Image.BOX).getdata()) / 255 / 65536))


if __name__ == "__main__":
    for nom, dessins in (("rameaux.png", (rameau, rameau, rameau, rameau)),
                         ("sousbois.png", (branche_de_ronce, herbes_seches, fougere, fougere))):
        image = Image.new("RGBA", (2 * DEMI, 2 * DEMI), (0, 0, 0, 0))
        crayon = ImageDraw.Draw(image)
        for i, dessin in enumerate(dessins):
            dessin(crayon, (i % 2) * DEMI, (i // 2) * DEMI, 40 + i)
        finir(image, nom)
