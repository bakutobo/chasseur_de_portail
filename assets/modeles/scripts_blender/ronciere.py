# ronciere.py : la Roncière, le donjon de Vertombre.
#
# Ambiance : l'intérieur d'un chêne géant, mort et creux. Le bois est gris et
# fendu, la sève coule encore en longues plaies d'ambre, et des ronces grosses
# comme des troncs le serrent de partout. Des bûcherons y sont montés avant le
# héros : ils ont laissé leurs garde-corps, leurs lanternes et leurs haches.
#
# Pour refaire les deux fichiers (depuis le dossier du jeu) :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --factory-startup --python assets/modeles/scripts_blender/ronciere.py
#
# Il en sort, dans assets/modeles/decor/ronciere/ :
#   - ronciere.glb : tout le donjon. Les noms suivent ceux de Vertombre (voir
#     `vertombre.py`) : Details_*, Sol_*, Herbes_*, Lointain_*, Collisions-colonly,
#     et des repères vides : LanterneA_xx, LueurSeve_xx, LueurChampignon_xx ;
#   - mur_de_ronces.glb : un mur à casser, en dix morceaux `Tige_xx` qui
#     tombent séparément (voir `ronce_a_casser.gd`).
#
# LES MESURES sont celles de la maquette grise validée le 25 décembre 2026. Tout
# est rond : un angle autour de l'axe du tronc (0 à l'est, 90 au sud, 180 à
# l'ouest, 270 au nord), un rayon, une hauteur. Elles sont recopiées en haut de
# `scenes/zones/ronciere/ronciere.gd` : les changer aux deux endroits, puis
# relancer `scenes/outils/controle_ronciere`.

import math
import os
import random
import sys

import bpy                 # Avant le reste, sinon Python ne le trouve pas hors de Blender.
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import vertombre_outils as f
from village_outils import kit

DOSSIER = os.path.join(os.path.dirname(kit.ICI), "decor", "ronciere")
kit.MATIERES.update({"Seve": (0.9, 0.4, 0.05), "ChampignonLueur": (0.4, 0.7, 0.35), "BoisCoupe": (0.3, 0.22, 0.14)})

# --- Le plan --------------------------------------------------------------------
AXE = Vector((0, 0, -45))
RAYON, ECORCE = 22.0, 2.0
FOND_DU_BOIS = 23.9                  # Jusqu'où les planchers entrent dans l'écorce.
DEDANS, DEHORS, MILIEU = 16.6, 22.4, 19.2
HAUT_BRANCHE, HAUT_COEUR, HAUT_JARDIN = 14.0, 22.0, 32.0
HAUT_PONT_SUD, HAUT_PONT_NORD = 7.5, 9.0
TROU = 4.5
CORNICHE_1, CORNICHE_2, CORNICHE_3 = (-75.0, 90.0), (270.0, 345.0), (120.0, 300.0)
PALIER = 9.0
OUVERTURE = (217.5, 292.5)
FOURCHE, RAYON_FOURCHE = Vector((52, 17.5, -62)), 8.0
# Les portes de l'écorce : (angle, sol, hauteur).
PORTES = ((90.0, 0.0, 6.0), (0.0, HAUT_BRANCHE, 5.0), (315.0, HAUT_COEUR, 5.0))
DEMI_PORTE = 2.95
# Les fentes par où entre le soleil : (angle, bas, haut, demi-largeur en mètres).
FENTES = ((27, 10.0, 18.5, 0.4), (36, 13.0, 20.0, 0.55), (47, 11.5, 18.0, 0.38), (58, 14.0, 20.0, 0.3), (33, 25.0, 30.5, 0.4), (45, 24.5, 30.8, 0.5),
          (56, 26.0, 30.5, 0.32))
# Les plaies de sève : (angle, bas, haut).
SEVES = ((20, 1.0, 12.0), (150, 0.5, 20.0), (205, 6.0, 21.0), (250, 0.5, 8.0), (60, 23.0, 31.0), (180, 23.0, 31.0), (112, 9.5, 20.5), (285, 15.0, 20.5),
         (335, 23.5, 30.5), (225, 33.0, 37.0), (40, 33.0, 36.5))
RACINES_NOURRICIERES = (45.0, 135.0, 225.0, 315.0)


def pt(angle, rayon, y=0.0):
    a = math.radians(angle)
    return Vector((AXE.x + math.cos(a) * rayon, y, AXE.z + math.sin(a) * rayon))


def ecart(a, b):
    """L'écart entre deux angles, de -180 à 180."""
    return (a - b + 180.0) % 360.0 - 180.0


def melange(liste, t):
    """Une valeur sur une ligne brisée de points (t, valeur)."""
    if t <= liste[0][0]:
        return liste[0][1]
    for (t0, v0), (t1, v1) in zip(liste, liste[1:]):
        if t <= t1:
            return v0 + (v1 - v0) * (t - t0) / (t1 - t0)
    return liste[-1][1]


def nappe(place, uv, nu, nv, matiere, objet, vers, couleur=None, bord=None):
    """Une surface souple dont on choisit aussi l'image : `place(u, v)` donne le
    point, `uv(u, v)` la place dans l'image, en mètres (son fil monte avec v).
    `vers(p)` : de quel côté elle se montre. `bord(p)` perce des trous nets : les
    mailles entièrement dedans sautent, les autres s'arrêtent pile sur le bord."""
    points = [Vector(place(i / nu, j / nv)) for j in range(nv + 1) for i in range(nu + 1)]
    percees = [bord(p) if bord else None for p in points]
    points = [p if b is None else b for p, b in zip(points, percees)]
    faces, uvs = [], []
    n1 = nu + 1
    for j in range(nv):
        for i in range(nu):
            a = j * n1 + i
            coins = (a, a + 1, a + n1 + 1, a + n1)
            q = [points[c] for c in coins]
            milieu = (q[0] + q[1] + q[2] + q[3]) / 4
            if all(percees[c] is not None for c in coins):
                continue
            images = [uv(i / nu, j / nv), uv((i + 1) / nu, j / nv), uv((i + 1) / nu, (j + 1) / nv), uv(i / nu, (j + 1) / nv)]
            n = (q[2] - q[0]).cross(q[3] - q[1])
            if n.dot(vers(milieu)) < 0:
                coins, images = coins[::-1], images[::-1]
            faces.append(coins)
            uvs.append(images)
    couleurs = [couleur(p) if couleur else (0.6, 0.5, 0.0) for p in points]
    kit.MORCEAUX.setdefault(objet, []).append((points, faces, uvs, couleurs, matiere, True))


# --- L'écorce ---------------------------------------------------------------------

def haut_de_l_ecorce(angle):
    """La cime cassée : des dents de bois, plus hautes au nord-ouest."""
    a = math.radians(angle)
    x, z = math.cos(a) * 3.0, math.sin(a) * 3.0
    dents = max(0.0, kit.bruit(x * 2.2, 1.0, z * 2.2, 3)) * 6.5 + abs(kit.bruit(x * 7, 5.0, z * 7, 2)) * 2.2
    return 36.4 + dents + 2.5 * (0.5 - 0.5 * math.cos(math.radians(ecart(angle, 50))))


def au_bord_du_trou(p):
    """Là où l'écorce est percée (portes et fentes) : le point du bord le plus
    simple à rejoindre. Rien (None) si `p` n'est pas dans un trou."""
    dx, dz = p.x - AXE.x, p.z - AXE.z
    angle, r = math.degrees(math.atan2(dz, dx)), math.hypot(dx, dz)
    for porte, sol, haut in PORTES:
        d, h = math.radians(ecart(angle, porte)) * r, p.y - sol
        if abs(d) < DEMI_PORTE + 0.5 and h > -0.4:
            force = ((abs(d) / (DEMI_PORTE + 0.4)) ** 3.5 + (max(h, 0.0) / (haut + 0.45)) ** 3.5) ** (1 / 3.5)
            if force < 1.0:
                k = 1.0 / max(force, 0.05)
                return pt(porte + math.degrees(d * k / r), r, sol + (h * k if h > 0 else h))
    for fente, bas, haut, demi in FENTES:
        milieu = 0.5 * kit.bruit(p.y * 0.35, fente, 0, 2)
        d = math.radians(ecart(angle, fente)) * r - milieu
        t = (p.y - bas) / (haut - bas)
        if 0 < t < 1:
            large = (demi + 0.08) * math.sin(math.pi * t) ** 0.6
            if abs(d) < large:
                return pt(fente + math.degrees((math.copysign(large, d) + milieu) / r), r, p.y)
    return None


def paroi(angle, y):
    """Le rayon de la paroi, à l'intérieur : de grandes côtes de bois, des creux.
    Jamais moins de 22 m : c'est là que le héros est arrêté."""
    a = math.radians(angle)
    x, z = math.cos(a), math.sin(a)
    tord = 0.9 * kit.bruit(x * 1.5, y * 0.05, z * 1.5, 2)
    cote = abs(math.sin(a * 17 + y * 0.035 + tord)) ** 0.75
    fine = abs(math.sin(a * 61 + 1.4 * kit.bruit(x * 4, y * 0.12, z * 4, 2)))
    creux = max(0.0, kit.bruit(x * 2.4, y * 0.13, z * 2.4 + 7, 3))
    return RAYON + 0.02 + 0.55 * (1 - cote) + 0.12 * fine + 0.8 * creux + 0.05 * kit.bruit(x * 30, y * 0.9, z * 30, 2)


def peau(angle, y):
    """Le rayon de l'écorce, dehors : elle s'évase au pied, avec des gorges."""
    a = math.radians(angle)
    x, z = math.cos(a), math.sin(a)
    gorge = max(0.0, math.cos(a * 9 + y * 0.03 + kit.bruit(x * 2, y * 0.05, z * 2, 2))) ** 3
    pied = 5.5 * (0.45 + 0.55 * math.cos(a * 8 + 0.4)) * math.exp(-max(y + 1.0, 0.0) / 3.2)
    return RAYON + ECORCE + 1.5 - 0.7 * gorge + 0.6 * kit.bruit(x * 6, y * 0.16, z * 6, 3) + max(pied, 0.0)


def l_ecorce():
    def tour(rayon, bas, bosse=0.0):
        def place(u, v):
            angle = 360.0 * (u % 1.0)
            y = bas + (haut_de_l_ecorce(angle) + bosse - bas) * v
            return pt(angle, rayon(angle, y), y)
        return place

    def fil(bas):
        return lambda u, v: (u * 42 * f.TAILLE_ECORCE * 1.3, bas + (38 - bas) * v)
    nappe(tour(paroi, -0.4), fil(-0.4), 460, 88, "EcorceMorte", "Paroi", lambda p: AXE - Vector((p.x, 0, p.z)) + Vector((0, 0, 0)),
          lambda p: (0.75 - 0.6 * kit.lisse01(30, 36, p.y), 0.5 + 0.5 * kit.bruit(p.x / 5, p.y / 16, p.z / 5, 2), 0.5 * kit.lisse01(4, 0, p.y) + 0.35 * kit.lisse01(31, 34, p.y)),
          au_bord_du_trou)
    nappe(tour(peau, -3.0), fil(-3.0), 300, 64, "EcorceMorte", "EcorceDehors", lambda p: Vector((p.x, 0, p.z)) - Vector((AXE.x, 0, AXE.z)),
          lambda p: (0.0, 0.5 + 0.5 * kit.bruit(p.x / 6, p.y / 18, p.z / 6, 2), 0.7), au_bord_du_trou)

    # La tranche, en haut : le bois éclaté, plus clair.
    def tranche(u, v):
        angle = 360.0 * (u % 1.0)
        y = haut_de_l_ecorce(angle)
        r = paroi(angle, y) * (1 - v) + peau(angle, y) * v
        return pt(angle, r, y + 1.3 * math.sin(v * math.pi) * abs(kit.bruit(u * 260, v * 2.0, 1.0, 2)))
    nappe(tranche, lambda u, v: (v * 2.6, u * 150), 460, 5, "EcorceMorte", "Paroi", lambda p: Vector((0, 1, 0)), lambda p: (0.0, 1.0, 0.1))
    # Des échardes plantées dessus.
    for _ in range(150):
        angle = random.uniform(0, 360)
        y = haut_de_l_ecorce(angle)
        p = pt(angle, random.uniform(RAYON + 0.4, RAYON + 3.0), y - 0.6)
        h = random.uniform(0.9, 3.4)
        f.tube([p, p + Vector((random.uniform(-0.2, 0.2), h * 0.6, random.uniform(-0.2, 0.2))), p + Vector((random.uniform(-0.4, 0.4), h, random.uniform(-0.4, 0.4)))],
               [random.uniform(0.2, 0.5), 0.16, 0.02], "EcorceMorte", objet="Paroi", cotes=5, pas=0.9, sillons=0, noeuds=0.2, solide=False, mousse=0.0)

    # Les murs invisibles : 24 pans, percés par les portes.
    demi = (RAYON + ECORCE) * math.tan(math.radians(7.5)) + 0.05
    for i in range(24):
        angle = i * 15.0
        morceaux = [(-1.0, 41.0)]
        for porte, sol, haut in PORTES:
            if abs(ecart(angle, porte)) < 1:
                morceaux = [(-1.0, sol), (sol + haut, 41.0)]
        n, c = pt(angle, 1) - pt(angle, 0), pt(angle + 90, demi) - pt(angle + 90, 0)
        for bas, haut in morceaux:
            coins = [pt(angle, r, y) + c * s for y in (bas, haut) for r, s in ((RAYON, -1), (RAYON, 1), (RAYON + ECORCE, 1), (RAYON + ECORCE, -1))]
            kit.solide_hexa(coins)

    # L'épaisseur des portes et des fentes : le bois à vif, d'une peau à l'autre.
    def passage(angle, sol, contour, tour_en_metres, nu, abri):
        def place(u, v):
            d, k = contour(u)
            y = sol + k
            da = math.degrees(d / (RAYON + 1.0))
            r0, r1 = paroi(angle + da, y) - 0.08, peau(angle + da, y) + 0.1
            ride = 0.12 * abs(math.sin(u * 23 + v * 3)) * math.sin(math.pi * v)
            return pt(angle + da * (1 + ride * 0.3), r0 + (r1 - r0) * v, y + ride * 0.6)
        nappe(place, lambda u, v: (u * tour_en_metres, v * 3.5), nu, 7, "EcorceMorte", "Paroi",
              lambda p: pt(angle, (Vector((p.x, 0, p.z)) - Vector((AXE.x, 0, AXE.z))).length, sol + 1.0) - p, lambda p: (abri, 0.9, 0.0))
    for angle, sol, haut in PORTES:
        def arche(u, haut=haut):
            a = math.pi * (1 - u)
            c, s = math.cos(a), max(math.sin(a), 0.0)
            e = 2 / 3.5
            return math.copysign(abs(c) ** e, c) * (DEMI_PORTE + 0.45), s ** e * (haut + 0.5) - (0.4 if s < 0.02 else 0)
        passage(angle, sol, arche, 16.0, 46, 0.7)
    for angle, bas, haut, demi_l in FENTES:
        def bord(u, bas=bas, haut=haut, demi_l=demi_l, angle=angle):
            t = u * 2 if u < 0.5 else 2 - u * 2
            s = 1 if u < 0.5 else -1
            y = bas + (haut - bas) * t
            return s * (demi_l + 0.12) * math.sin(math.pi * t) ** 0.6 + 0.5 * kit.bruit(y * 0.35, angle, 0, 2), (haut - bas) * t
        passage(angle, bas, bord, (haut - bas) * 2, 44, 0.2)


# --- Les planchers ------------------------------------------------------------------

def bosse(p, force=0.035):
    return force * kit.bruit(p.x / 1.7, p.y / 3, p.z / 1.7, 3)


def corniche(de, a, haut, epais, objet):
    """Une langue de bois contre l'écorce, de l'angle `de` à `a`. `haut(angle)`
    et `epais(angle)` : la hauteur du dessus, et son épaisseur contre le mur."""
    profil = ((0.0, FOND_DU_BOIS, 0.0), (0.1, 22.3, 0.0), (0.18, 21.2, 0.0), (0.26, 20.0, 0.0), (0.34, 18.8, 0.0), (0.42, 17.7, 0.0), (0.48, 16.95, 0.0),
              (0.52, 16.55, -0.02), (0.56, 16.32, -0.09), (0.62, 16.3, -0.2), (0.7, 16.75, -0.32), (0.8, 18.2, -0.5), (0.9, 20.6, -0.75), (1.0, FOND_DU_BOIS, -1.0))
    nv = len(profil) - 1
    nu = round((a - de) / 1.1)

    def place(u, v):
        angle = de + (a - de) * u
        _, r, creux = profil[round(v * nv)]
        y = haut(angle)
        p = pt(angle, r, y)
        if creux < -0.05:                       # Le bord et le dessous : noueux.
            b = kit.bruit(p.x / 2.1, y / 2.5, p.z / 2.1, 3)
            return pt(angle, r + (0.32 * b if r < 21 else 0), y + creux * epais(angle) * (1.0 + 0.5 * b) + 0.15 * b)
        return p + Vector((0, bosse(p) - 0.02, 0))

    def image(u, v):
        r = profil[round(v * nv)][1]
        return (v * 15.0, (de + (a - de) * u) * math.pi / 180 * 19.0 if r else 0)
    nappe(place, image, nu, nv, "EcorceMorte", objet, lambda p: Vector((0, 0, 0)), lambda p: (0.35, 0.75, 0.55))
    # `vers` ne suffit pas pour une forme qui fait le tour : on retourne ici.
    points, faces, uvs, couleurs, matiere, lisse = kit.MORCEAUX[objet].pop()
    neuves, images = [], []
    for face, img in zip(faces, uvs):
        q = [points[c] for c in face]
        c = (q[0] + q[1] + q[2] + q[3]) / 4
        d = Vector((c.x - AXE.x, 0, c.z - AXE.z))
        angle = math.degrees(math.atan2(d.z, d.x))
        while angle < de - 1:
            angle += 360
        coeur = pt(angle, 19.5, haut(angle) - 0.3 * epais(angle) - 0.05)
        n = (q[2] - q[0]).cross(q[3] - q[1])
        if n.dot(c - coeur) < 0:
            face, img = face[::-1], img[::-1]
        neuves.append(face)
        images.append(img)
    kit.MORCEAUX[objet].append((points, neuves, images, couleurs, matiere, lisse))
    for angle in (de, a):                       # Les deux bouts : le bois cassé.
        t = 0.0 if angle == de else 1.0
        coins = [Vector(place(t, i / nv)) for i in range(nv + 1)]
        with kit.rangement(objet, abri=0.4):
            kit.piece(coins, [tuple(range(nv + 1))], "EcorceMorte", lisse=False, fermee=False, fil=(0, 1, 0))
            kit.piece(coins, [tuple(reversed(range(nv + 1)))], "EcorceMorte", lisse=False, fermee=False, fil=(0, 1, 0))


def solide_corniche(de, a, bas, haut):
    """Les dalles invisibles, comme dans la maquette : deux paliers et une pente."""
    solide_anneau(de - PALIER, de, DEDANS, DEHORS, bas + 0.03)
    solide_anneau(a, a + PALIER, DEDANS, DEHORS, haut)
    parts = math.ceil((a - de) / 5.0)
    for i in range(parts):
        p, q = (pt(de + (a - de) * k / parts, MILIEU + 0.3, bas + (haut - bas) * k / parts) for k in (i, i + 1))
        d = (q - p).normalized() * 0.15
        f.solide_pente(p - d, q + d, DEHORS - DEDANS)


def solide_anneau(de, a, dedans, dehors, y):
    parts = max(1, round((a - de) / 7.5))
    for i in range(parts):
        a0, a1 = de + (a - de) * i / parts, de + (a - de) * (i + 1) / parts
        coins = [pt(*c) for c in ((a0, dedans), (a0, dehors), (a1, dehors), (a1, dedans))]
        kit.solide_hexa([Vector((c.x, h, c.z)) for h in (y - 0.6, y) for c in coins])


def garde_corps_de_corniche(de, a, bas, haut, breches, bois):
    """`bois` : vrai pour le garde-corps des bûcherons, faux pour des racines."""
    parts = math.ceil((a - de) / 5.0)
    lignes, ligne = [], []
    for i in range(parts):
        a0, a1 = de + (a - de) * i / parts, de + (a - de) * (i + 1) / parts
        p, q = pt(a0, DEDANS + 0.3, bas + (haut - bas) * i / parts), pt(a1, DEDANS + 0.3, bas + (haut - bas) * (i + 1) / parts)
        if any(abs(b - (a0 + a1) / 2) < 6.0 for b in breches):
            if ligne:
                lignes.append(ligne)
            ligne = []
            continue
        f.solide_garde_corps(p, q)
        ligne = ligne or [p]
        ligne.append(q)
    if ligne:
        lignes.append(ligne)
    for ligne in lignes:
        garde_corps(ligne, bois, solide=False)
    # Là où il manque, il en reste deux poteaux penchés vers le vide.
    for b in breches:
        for s in (-3.0, 2.0):
            y = bas + (haut - bas) * (b + s - de) / (a - de)
            p = pt(b + s, DEDANS + 0.25, y)
            f.rondin(p - Vector((0, 0.3, 0)), pt(b + s, DEDANS - 0.45, y + 0.8), 0.07, "BoisGris", cotes=7)


def garde_corps(points, bois, solide=True):
    if bois:
        f.rambarde(points, solide=solide, pas=1.7)
        return
    points = [Vector(p) for p in points]
    if solide:
        for p, q in zip(points, points[1:]):
            f.solide_garde_corps(p, q)
    fins = [p for p, _ in f.courbe(points, [1] * len(points), 0.8)]
    for decalage, haut, rayon in ((0.0, 1.0, 0.13), (2.1, 0.62, 0.1), (4.0, 0.25, 0.12)):
        graine = random.uniform(0, 50)
        ligne = []
        for i, p in enumerate(fins):
            au_bout = min(i, len(fins) - 1 - i)
            h = haut * min(1.0, au_bout / 2.0 + 0.05) + 0.12 * math.sin(i * 1.3 + decalage) + 0.12 * kit.bruit(i * 0.4, graine, 0, 2)
            ligne.append(p + Vector((0.12 * kit.bruit(i * 0.5, 0, graine, 2), h - (0.2 if au_bout == 0 else 0), 0.12 * kit.bruit(0, i * 0.5, graine, 2))))
        if len(ligne) > 2:
            f.tube(ligne, [rayon * random.uniform(0.8, 1.2) for _ in ligne], "EcorceMorte", objet="Racines_%d" % (points[0].y // 10), cotes=7, pas=0.45,
                   sillons=0.1, noeuds=0.25, solide=False, mousse=0.4, taille=1.3)
    for i in range(0, len(fins), 2):          # Des radicelles les relient au sol.
        p = fins[i]
        f.tube([p - Vector((0, 0.2, 0)), p + Vector((random.uniform(-0.15, 0.15), 0.5, random.uniform(-0.15, 0.15))), p + Vector((0, 1.05, 0))],
               [0.11, 0.07, 0.05], "EcorceMorte", objet="Racines_%d" % (points[0].y // 10), cotes=6, pas=0.4, sillons=0, noeuds=0.2, solide=False, mousse=0.4)


def disque(y, dedans, dehors, matiere, objet, bas=False, de=0.0, a=360.0, couleur=None, pas=0.8):
    """Un plancher rond vu de dessus, ou de dessous (`bas`). Le fil du bois
    tourne autour de l'axe : ce sont les cernes de l'arbre."""
    nu, nv = max(3, round((a - de) / 360 * 150)), max(2, round((dehors - dedans) / pas))

    def place(u, v):
        angle, r = de + (a - de) * u, dedans + (dehors - dedans) * v
        p = pt(angle, r, y)
        if bas:
            cote = abs(math.sin(math.radians(angle) * 14 + 0.8 * kit.bruit(p.x / 6, 0, p.z / 6, 2)))
            return p + Vector((0, -0.75 * (1 - cote) - 0.5 * max(0, kit.bruit(p.x / 4, y, p.z / 4, 3)), 0))
        return p + Vector((0, bosse(p) - 0.02, 0))

    def image(u, v):
        r = dedans + (dehors - dedans) * v
        angle = math.radians(de + (a - de) * u)
        return (angle * 14, r) if bas else (r, angle * 14)
    nappe(place, image, nu, nv, matiere, objet, lambda p: Vector((0, -1 if bas else 1, 0)),
          couleur or (lambda p: (0.8 if bas else 0.35, 0.35 if bas else 0.8, 0.0 if bas else 0.5)))


def bord_rond(y, r, epaisseur, objet, de=0.0, a=360.0, vers_l_axe=True):
    """Le bord arrondi d'un plancher."""
    s = -1 if vers_l_axe else 1

    def place(u, v):
        angle = de + (a - de) * u
        p = pt(angle, r, y - epaisseur * v)
        return pt(angle, r + s * (0.28 * math.sin(math.pi * v) + 0.22 * v * kit.bruit(p.x / 1.5, v * 2, p.z / 1.5, 2)), y - 0.02 - epaisseur * v)
    nappe(place, lambda u, v: (v * 1.6, math.radians(de + (a - de) * u) * r), max(8, round((a - de) / 360 * max(40, r * 8))), 5, "EcorceMorte", objet,
          lambda p: (Vector((AXE.x, p.y, AXE.z)) - p) * (1 if vers_l_axe else -1), lambda p: (0.3, 0.8, 0.3))


# --- Les lieux ------------------------------------------------------------------------

def tapis(p, feuilles=0.5, mousse=0.3):
    """Les masques du sol de Vertombre : terre battue, feuilles, mousse."""
    return (max(0.0, min(1.0, 0.45 + 0.8 * kit.bruit(p.x / 5, 2.0, p.z / 5, 2))), max(0.0, min(1.0, feuilles + 0.7 * kit.bruit(p.x / 4, 4.0, p.z / 4, 3))),
            max(0.0, min(1.0, mousse + 0.8 * kit.bruit(p.x / 6, 7.0, p.z / 6, 3))))


def la_bouche():
    """Le tunnel entre deux racines : une seule gaine de bois, de z = 12 au tronc."""
    def demi(z):
        return melange(((-23.5, 3.5), (-2.0, 3.5), (0.5, 5.0), (12.0, 5.0)), z)

    def haut(z):
        return melange(((-23.5, 6.0), (-2.0, 6.0), (0.5, 6.5), (12.0, 6.5)), z)

    def place(u, v):
        z = 12.0 - 35.6 * v
        a = math.pi * (1 - (u * 1.12 - 0.06))
        c, s = math.cos(a), math.sin(a)
        e = 2 / 3.2
        cote = 1.0 + 0.06 * abs(math.sin(u * 19 + z * 0.05)) + 0.16 * max(0.0, kit.bruit(u * 5, z / 5, 2.0, 3))
        x = math.copysign(abs(c) ** e, c) * (demi(z) + 0.02) * cote
        y = math.copysign(abs(s) ** e, s) * (haut(z) + 0.05) * cote
        return (x, max(y, -0.25), z)
    nappe(place, lambda u, v: (u * 17, v * 35.6), 70, 66, "EcorceMorte", "Bouche", lambda p: Vector((0, 2.5, p.z)) - p, lambda p: (0.8, 0.45, 0.4 * kit.lisse01(2.5, 0, p.y)))
    with kit.rangement("Sol_Bouche"):
        kit.grille(lambda u, v: (-5.6 + 11.2 * u, 0.01 + 0.03 * kit.bruit(u * 6, 0, v * 18, 2), 12 - 36 * v), 16, 50, "SolForet", couleur=lambda p: tapis(p, 0.7, 0.4))
    # Le fond, derrière le portail : le jour passe entre des ronces.
    with kit.rangement("Bouche"):
        kit.grille(lambda u, v: (-5.4 + 10.8 * u, -0.3 + 7.2 * v, 11.7 - 0.8 * abs(kit.bruit(u * 5, v * 4, 0, 3))), 22, 14, "EcorceMorte", vers=(0, 0, -1),
                   couleur=lambda p: (0.9, 0.2, 0.0))
    for _ in range(16):
        x = random.uniform(-4.6, 4.6)
        f.tige_de_ronce([(x, -0.4, 10.6), (x + random.uniform(-1, 1), random.uniform(1.5, 3), 9.9), (x + random.uniform(-2, 2), random.uniform(3, 5), 10.2),
                         (x + random.uniform(-3, 3), 6.9, 11.0)], [0.26, 0.2, 0.16, 0.08], objet="Ronces_Bouche", feuilles=0.4)
    for s in (-1, 1):                 # Les deux racines qui le bordent.
        f.tube([(s * 4.6, -0.6, 10.5), (s * 4.5, 1.6, 4), (s * 3.95, 2.0, -1), (s * 3.75, 0.9, -9), (s * 4.2, 3.2, -19), (s * 6, 6.5, -23.4)],
               [0.8, 0.85, 0.75, 0.6, 0.75, 1.1], "EcorceMorte", objet="Bouche", cotes=18, pas=0.45, mousse=0.6, taille=2.2, solide=False)
        for _ in range(5):
            z = random.uniform(-20, 6)
            x = s * (demi(z) + 0.1)
            f.tube([(x, random.uniform(3, 5.5), z), (x - s * 0.45, random.uniform(1.4, 2.6), z + random.uniform(-1, 1)), (x - s * 0.1, -0.2, z + random.uniform(-2, 2))],
                   [0.2, 0.15, 0.05], "EcorceMorte", objet="Bouche", cotes=7, pas=0.5, mousse=0.5, solide=False)
    kit.solide((-6, -1, -1.5), (6, 0, 12))
    kit.solide((-4.5, -0.6, AXE.z + RAYON - 0.2), (4.5, 0, -1.5))
    kit.solide((-6, 6.5, -2), (6, 7.5, 12))
    kit.solide((-4.5, 6, AXE.z + RAYON - 0.2), (4.5, 7, -1.5))
    kit.solide((-6, 0, 11), (6, 6.5, 12))
    for s in (-1, 1):
        kit.solide((min(s * 5, s * 6), 0, -2), (max(s * 5, s * 6), 6.5, 11))
        kit.solide((min(s * 3.5, s * 4.5), 0, AXE.z + RAYON - 0.2), (max(s * 3.5, s * 4.5), 7, -1))
    # Dehors, de grosses racines couvrent le tunnel.
    for x, r, h in ((-7.5, 2.6, 4), (-3.2, 2.7, 7.8), (1.2, 2.9, 8.3), (5.2, 2.7, 6.8), (8.6, 2.4, 3.2)):
        f.tube([(x * 0.8, h + 6, -25), (x, h + 0.6, -17), (x * 1.05, h - 0.2, -5), (x * 1.25, h - 0.9, 7), (x * 1.7, -3, 19)], [r * 1.4, r, r, r * 0.95, r * 0.5],
               "EcorceMorte", objet="Lointain_RacinesDehors", cotes=18, pas=1.1, mousse=0.8, solide=False)


def lanterne_posee(p, penche=0.0):
    p = Vector(p)
    kit.lanterne(p.x, p.y + 0.24, p.z, "A", taille=0.95)


def lanterne_pendue(angle, y, cote=0.7):
    """Une lanterne de bûcheron pendue à un clou de l'écorce."""
    a, b = pt(angle, RAYON + 0.4, y + 0.35), pt(angle, RAYON - cote, y + 0.5)
    f.rondin(a, b, 0.05, "BoisGris", cotes=6)
    kit.cylindre(b, b - Vector((0, 0.35, 0)), 0.012, 0.012, "Fer", cotes=4, petite=True)
    kit.lanterne(b.x, b.y - 0.62, b.z, "A", taille=0.95)


def hache(x, y, z, ry, plantee=True):
    with kit.cadre(x, y, z, ry=ry, rz=-28 if plantee else 88):
        kit.poutre((0, 0.05, 0), (0.0, 0.95, 0), 0.045, 0.034, "BoisClair", petite=True)
        kit.boite((0.07, 0.06, 0), (0.24, 0.17, 0.035), "Acier", petite=True)


def souche_morte(angle, rayon, y, r, h):
    """Une vraie souche : le monstre du même nom se cache parmi elles."""
    p = pt(angle, rayon, y)
    f.tube([p - Vector((0, 0.4, 0)), p + Vector((0, 0.1, 0)), p + Vector((0.03, h, 0))], [r * 1.6, r * 1.15, r], "EcorceMorte", objet="Souches_%d" % (y // 10), cotes=20,
           pas=0.2, sillons=0.14, noeuds=0.12, solide=False, taille=1.6, mousse=0.7, bout=True)
    for i in range(5):
        a = math.tau * i / 5 + random.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), 0, math.sin(a)))
        f.tube([p + d * r * 0.8 + Vector((0, 0.35, 0)), p + d * r * 1.7 + Vector((0, 0.12, 0)), p + d * r * 2.5 - Vector((0, 0.15, 0))], [r * 0.34, r * 0.24, 0.05],
               "EcorceMorte", objet="Souches_%d" % (y // 10), cotes=8, pas=0.3, solide=False, taille=1.6, mousse=0.7)
    kit.solide((p.x - r * 0.8, y, p.z - r * 0.8), (p.x + r * 0.8, y + h, p.z + r * 0.8))


def champignons_du_sol(angle, rayon, y, n, luisant=True, etendue=0.9):
    """Un groupe de champignons fins, au chapeau qui luit un peu."""
    c = pt(angle, rayon, y)
    for _ in range(n):
        d = f.au_hasard(etendue)
        p = c + d * (1 - 0.4 * random.random())
        h = random.uniform(0.12, 0.5) * (1.3 - d.length / etendue * 0.5)
        r = h * random.uniform(0.28, 0.45)
        t = p + Vector((random.uniform(-0.07, 0.07), h, random.uniform(-0.07, 0.07)))
        with kit.rangement("Details_Champignons"):
            kit.cylindre(p - Vector((0, 0.05, 0)), t, r * 0.24, r * 0.16, "Champignon", cotes=6, petite=True)
            kit.caillou(t, (r, r * 0.62, r), "ChampignonLueur" if luisant else "Champignon", bosses=0.06, finesse=2, lisse=True, petite=True)
    if luisant:
        kit.marqueur("LueurChampignon_", c.x, y + 0.5, c.z)


def polypores(angle, y0, y1, n, taille=1.0):
    """De grands champignons en étagère sur la paroi."""
    for k in range(n):
        y = y0 + (y1 - y0) * (k + random.random() * 0.6) / n
        b = angle + random.uniform(-2.2, 2.2)
        r = taille * random.uniform(0.35, 1.0)
        p = pt(b, paroi(b, y) - 0.02, y)
        with kit.rangement("Polypores"):
            for etage in range(random.randint(2, 4)):
                q = p + Vector((random.uniform(-0.5, 0.5), etage * r * 0.42, random.uniform(-0.5, 0.5))) * 0.9
                s = r * (1 - 0.2 * etage)
                kit.caillou(q, (s, s * 0.2, s), "Champignon", bosses=0.1, finesse=3, lisse=True, petite=False)


def seve(angle, bas, haut):
    """Une plaie : l'écorce s'ouvre sur la sève, qui coule et fait des perles."""
    graine = random.uniform(0, 100)

    def au_milieu(y):
        return angle + 1.7 * kit.bruit(y * 0.22, graine, 0, 2)

    def demi(y):
        t = (y - bas) / (haut - bas)
        return (0.16 + 0.42 * max(0.0, 0.35 + kit.bruit(y * 0.5, 0, graine, 2))) * math.sin(math.pi * min(max(t, 0.0), 1.0)) ** 0.5

    def place(u, v):
        y = bas + (haut - bas) * v
        d = (u * 2 - 1) * (demi(y) + 0.02)
        b = au_milieu(y) + math.degrees(d / RAYON)
        # La sève déborde un peu de la paroi.
        return pt(b, paroi(b, y) - 0.1 * (1 - (u * 2 - 1) ** 2) - 0.03, y)
    n = round((haut - bas) / 0.3)
    nappe(place, lambda u, v: (u, (haut - bas) * v), 6, n, "Seve", "Seve", lambda p: AXE - Vector((p.x, 0, p.z)), lambda p: (0.0, 0.5, 0.0))
    for s in (-1, 1):                 # Les lèvres de bois.
        ligne = []
        for k in range(round((haut - bas) / 0.9) + 1):
            y = bas - 0.3 + (haut - bas + 0.6) * k / round((haut - bas) / 0.9)
            b = au_milieu(y) + s * math.degrees((demi(y) + 0.13) / RAYON)
            ligne.append(pt(b, paroi(b, y) + 0.02, y))
        f.tube(ligne, [0.2 + 0.08 * kit.bruit(i, graine, s, 2) for i in range(len(ligne))], "EcorceMorte", objet="Paroi", cotes=8, pas=0.4, sillons=0.1,
               noeuds=0.3, solide=False, mousse=0.0, taille=1.4)
    for _ in range(round((haut - bas) * 1.2)):
        y = random.uniform(bas, haut)
        b = au_milieu(y) + random.uniform(-1, 1) * math.degrees(demi(y) / RAYON)
        r = random.uniform(0.03, 0.12)
        with kit.rangement("Seve"):
            kit.caillou(pt(b, paroi(b, y) - 0.12, y), (r, r * random.uniform(1.2, 2.2), r), "Seve", bosses=0.05, finesse=2, lisse=True, petite=False)
    for k in range(max(1, round((haut - bas) / 9))):
        y = bas + (haut - bas) * (k + 0.5) / max(1, round((haut - bas) / 9))
        p = pt(angle, RAYON - 2.2, y)
        kit.marqueur("LueurSeve_", p.x, p.y, p.z)


def ronce_grimpante(angle, y0, y1, rayon, tour=20.0, objet="Ronces_Paroi", loin=0.5):
    """Une ronce plaquée contre la paroi, qui monte en tournant."""
    n = max(4, round((y1 - y0) / 2.5))
    points, rayons = [], []
    sens = random.choice((-1, 1))
    for k in range(n + 1):
        t = k / n
        b = angle + sens * tour * t + 2.0 * math.sin(t * 7 + angle)
        y = y0 + (y1 - y0) * t
        points.append(pt(b, RAYON + 0.15 - loin * (0.5 + 0.5 * math.sin(t * 11 + angle)), y))
        rayons.append(rayon * (1 - 0.75 * t))
    f.tige_de_ronce(points, rayons, epines=0.8, feuilles=0.25, objet="%s_%d" % (objet, int(y0 // 12)))


def le_pied():
    disque(0.0, 0.0, FOND_DU_BOIS, "SolForet", "Sol_Pied", couleur=lambda p: tapis(p, 0.55, 0.45), pas=0.6)
    solide_anneau(0, 360, 0.0, RAYON + 1.0, 0.0)
    # Des racines affleurent, trop basses pour gêner.
    for angle in range(12, 372, 24):
        if abs(ecart(angle, 90)) < 14 or -88 < ecart(angle, 0) < -40:
            continue
        r0 = random.uniform(5, 10)
        f.tube([pt(angle, 23, 0.6), pt(angle + random.uniform(-5, 5), 19, -0.02), pt(angle + random.uniform(-10, 10), 14, -0.12), pt(angle + random.uniform(-14, 14), r0, -0.4)],
               [0.75, 0.32, 0.26, 0.15], "EcorceMorte", objet="Sol_Racines", cotes=12, pas=0.4, mousse=0.8, solide=False, taille=1.8)
    for angle, rayon, r, h in ((168, 15.5, 0.85, 0.9), (228, 16.5, 1.0, 0.75), (143, 18.0, 0.7, 1.1), (262, 13.0, 0.75, 0.8)):
        souche_morte(angle, rayon, 0.0, r, h)
    # Le dernier camp des bûcherons, à gauche en entrant.
    c = pt(122, 17.5)
    for i in range(3):
        a = 2.1 * i
        f.rondin((c.x - 1.3 + 0.1 * i, 0.22 + 0.36 * (i == 2), c.z + 0.4 * (i % 2)), (c.x + 1.3, 0.22 + 0.36 * (i == 2), c.z + 0.5 * (i % 2) - 0.2), 0.2, "BoisGris")
    hache(c.x + 0.4, 0.6, c.z + 0.1, 40)
    lanterne_posee((c.x + 1.8, 0.0, c.z - 0.6))
    kit.tonneau(c.x - 2.2, 0.0, c.z + 0.6, couche=True, ry=30, neige=False)
    kit.caisse(c.x - 1.6, 0.0, c.z + 1.7, ry=18, neige=False)
    kit.solide((c.x - 1.4, 0, c.z - 0.4), (c.x + 1.4, 0.8, c.z + 0.9))
    for angle, rayon, n in ((200, 20.3, 12), (236, 20.5, 16), (158, 20.6, 10), (8, 14.5, 9), (47, 14.8, 12)):
        champignons_du_sol(angle, rayon, 0.0, n)
    for angle in (103, 77):
        lanterne_pendue(angle, 2.6)


def la_montee():
    def haut_1(angle):
        return max(0.03, HAUT_PONT_SUD * min(1.0, (angle - CORNICHE_1[0]) / (CORNICHE_1[1] - CORNICHE_1[0])))

    def epais_1(angle):
        # Au-dessus de la bouche, la corniche doit rester mince.
        return 4.6 - 3.5 * kit.lisse01(26, 17, abs(ecart(angle, 90))) - 2.6 * kit.lisse01(-60, -84, angle)
    corniche(CORNICHE_1[0] - PALIER, CORNICHE_1[1] + PALIER, haut_1, epais_1, "Corniche_1")
    solide_corniche(*CORNICHE_1, 0.0, HAUT_PONT_SUD)
    garde_corps_de_corniche(*CORNICHE_1, 0.0, HAUT_PONT_SUD, (10.0, 60.0), True)

    def haut_2(angle):
        return HAUT_PONT_NORD + (HAUT_BRANCHE - HAUT_PONT_NORD) * min(1.0, max(0.0, (angle - 270.0) / 75.0))
    corniche(CORNICHE_2[0] - PALIER, 372.0, haut_2, lambda a: 3.6, "Corniche_2")
    solide_corniche(*CORNICHE_2, HAUT_PONT_NORD, HAUT_BRANCHE)
    solide_anneau(354.0, 372.0, DEDANS, RAYON + 0.2, HAUT_BRANCHE)
    garde_corps_de_corniche(*CORNICHE_2, HAUT_PONT_NORD, HAUT_BRANCHE, (310.0,), True)
    garde_corps([pt(a, DEDANS + 0.3, HAUT_BRANCHE) for a in (354, 360, 366, 372)], True)
    for angle, y in ((99.0, HAUT_PONT_SUD), (261.0, HAUT_PONT_NORD), (372.0, HAUT_BRANCHE)):
        garde_corps([pt(angle, DEDANS, y), pt(angle, RAYON, y)], angle == 372.0)
    for angle in (-20, 35, 80, 300, 338, 366):
        y = haut_1(angle) if angle < 99 else haut_2(angle)
        lanterne_pendue(angle, y + 2.5)
    # La corniche effondrée à l'ouest : ses moignons dépassent encore de l'écorce.
    for angle in range(108, 256, 11):
        y = 7.5 + 1.5 * (angle - 99) / 162 + random.uniform(-0.8, 0.6)
        l = random.uniform(0.6, 2.4)
        f.tube([pt(angle, 23.4, y - 0.6), pt(angle + random.uniform(-2, 2), 22.2 - l * 0.4, y - 0.4), pt(angle + random.uniform(-4, 4), 22 - l, y - random.uniform(0.3, 1.2))],
               [1.0, 0.6, 0.08], "EcorceMorte", objet="Moignons", cotes=9, pas=0.5, solide=False, mousse=0.4, sillons=0.2, noeuds=0.3)
    le_pont_de_ronce()


def le_pont_de_ronce():
    """Une ronce géante, au dessus usé par les pas ; d'autres font ses bords."""
    a = pt(94.0, DEDANS + 0.6, HAUT_PONT_SUD)
    b = pt(266.0, DEDANS + 0.6, HAUT_PONT_NORD)
    plat = Vector((b.x - a.x, 0, b.z - a.z)).normalized() * 0.9
    points = [a] + [(a + plat).lerp(b - plat, i / 10) - Vector((0, 0.8 * 4 * (i / 10) * (1 - i / 10), 0)) for i in range(11)] + [b]
    cote = Vector((0, 1, 0)).cross((b - a).normalized()).normalized() * 1.7
    for p, q in zip(points, points[1:]):
        f.solide_pente(p, q, 3.6)
        for s in (-1, 1):
            f.solide_garde_corps(p + cote * s, q + cote * s)
    CREUX = 1.25
    ligne = [a - plat * 4 - Vector((0, 3.4, 0)), a - plat * 0.2 - Vector((0, CREUX, 0))] + [p - Vector((0, CREUX, 0)) for p in points[1:-1]] \
        + [b + plat * 0.2 - Vector((0, CREUX, 0)), b + plat * 4 + Vector((0, -2.0, 0))]

    def dessus_plat(p, dehors, angle, s, r):
        return min(r, (CREUX + 0.02 * kit.bruit(p.x * 2, p.z * 2, 0, 2)) / dehors.y) if dehors.y > 0.1 else r
    f.tube(ligne, [1.5] + [2.3 + 0.12 * math.sin(i * 1.9) for i in range(len(ligne) - 2)] + [1.6], "Ronce", objet="PontDeRonce", cotes=34, pas=0.4, sillons=0.06, noeuds=0.05,
           solide=False, forme=dessus_plat, taille=1.8, mousse=0.0)
    n = len(points)
    for s in (-1, 1):
        for k in range(3):          # Trois tiges tressées tiennent lieu de garde-corps.
            tresse = []
            for i in range(n * 2):
                t = i / (n * 2 - 1) * (n - 1)
                p = points[min(int(t), n - 2)].lerp(points[min(int(t), n - 2) + 1], t - min(int(t), n - 2))
                tour = t * 1.5 + k * math.tau / 3
                tresse.append(p + cote * s * (1.12 + 0.13 * math.cos(tour)) + Vector((0, 0.55 + 0.5 * math.sin(tour), 0)))
            f.tige_de_ronce(tresse, [0.2 - 0.03 * k] * len(tresse), epines=0.8, feuilles=0.35, objet="Ronces_Pont")
    for i in range(26):             # De grosses épines sous le pont.
        t = random.uniform(0.06, 0.94) * (n - 1)
        p = points[int(t)].lerp(points[int(t) + 1], t - int(t)) - Vector((0, CREUX, 0))
        d = (cote.normalized() * random.choice((-1, 1)) * random.uniform(0.4, 1) - Vector((0, random.uniform(0.2, 1), 0))).normalized()
        f.tube([p + d * 1.9, p + d * 2.9 + plat * 0.2, p + d * random.uniform(3.4, 4.2) + plat * 0.7], [0.42, 0.22, 0.01], "Ronce", objet="PontDeRonce", cotes=7, pas=0.4,
               sillons=0, noeuds=0.05, solide=False, mousse=0.0)


def les_ronces_geantes():
    """Celles qu'on ne touche pas : elles traversent le vide et serrent le tronc."""
    for points, rayons in (
            ([pt(160, 24, 2), pt(170, 8, 12), pt(350, 9, 17.5), pt(10, 24, 20.4)], [1.7, 1.2, 1.0, 0.7]),
            ([pt(220, 24, 10), pt(215, 12, 14), pt(120, 10, 16.5), pt(110, 24, 20.5)], [1.4, 1.1, 0.9, 0.6]),
            ([pt(190, 24, 6), pt(200, 15, 10.5), pt(240, 14, 15), pt(290, 23.5, 19.5)], [1.0, 0.75, 0.6, 0.4])):
        f.tige_de_ronce(points, rayons, epines=0.45, feuilles=0.3, objet="Ronces_Geantes")
    for angle, y0, y1, r in ((130, -0.5, 14, 0.5), (143, -0.5, 19, 0.4), (176, -0.5, 20, 0.55), (188, -0.5, 9, 0.35), (218, -0.5, 20, 0.6), (240, -0.5, 17, 0.45),
                             (254, -0.5, 8, 0.3), (65, 11, 20.5, 0.35), (25, 9, 13, 0.25), (52, 12, 21, 0.4), (90, 23.5, 31, 0.35), (15, 21.5, 31, 0.45), (75, 21.5, 30, 0.4),
                             (350, 21.5, 30.5, 0.4), (105, 21.5, 30, 0.35)):
        ronce_grimpante(angle, y0, y1, r)
    # Autour des deux murs à casser, elles débordent sur l'écorce.
    for angle, y in ((CORNICHE_1[0] - 1, 0.0), (CORNICHE_3[0] - 1, HAUT_COEUR)):
        for _ in range(9):
            b = angle + random.uniform(-9, 9)
            p = pt(b, 21.8, y - 0.3)
            q = pt(b + random.uniform(-7, 7), 21.9, y + random.uniform(3, 6.5))
            f.tige_de_ronce([p, p.lerp(q, 0.5) + (AXE - Vector((p.x, 0, p.z))).normalized() * random.uniform(0.1, 0.5), q], [0.24, 0.17, 0.05], epines=0.9, feuilles=0.4,
                            objet="Ronces_Murs")
    for angle, y0, y1, n, t in ((195, 3, 8, 4, 1.1), (232, 9, 13, 4, 1.0), (135, 4, 9, 4, 1.2), (165, 12, 18, 5, 1.0), (30, 14, 19, 4, 0.8), (320, 17, 20, 3, 0.8), (8, 25, 29, 3, 0.9),
                                (80, 25, 30, 4, 0.8)):
        polypores(angle, y0, y1, n, t)


def la_branche_morte():
    for angle, y in ((0.0, HAUT_BRANCHE), (315.0, HAUT_COEUR)):
        porte, coude = pt(angle, RAYON - 0.3, y), pt(angle, RAYON + 7.0, y)
        vers = FOURCHE - coude
        vers.y = 0
        vers.normalize()
        arrivee = FOURCHE - vers * (RAYON_FOURCHE - 1.0)
        for p, q in ((porte, coude), (coude, arrivee)):
            plat = Vector((q.x - p.x, 0, q.z - p.z)).normalized() * 2.0
            for m, n in ((p - plat * 0.5, p + plat), (p + plat, q - plat), (q - plat, q + plat * 0.5)):
                f.solide_pente(m, n, 4.6)
        f.solide_prisme([(coude.x + math.cos(math.tau * i / 16) * 2.6, coude.z + math.sin(math.tau * i / 16) * 2.6) for i in range(16)], y - 0.8, y)
        plat = vers * 2.0
        CREUX = 1.3
        bas = Vector((0, -CREUX, 0))
        dehors = (coude - porte).normalized()
        haut = [porte + dehors * 1.7, porte + dehors * 3.2, coude - dehors * 1.6, coude + vers * 1.6, coude + plat]
        n = 9
        haut += [(coude + plat).lerp(arrivee - plat, i / n) for i in range(1, n + 1)] + [arrivee, arrivee + vers * 2.5]

        def dessus_plat(p, d, a, s, r):
            return min(r, (CREUX - 0.02 + 0.03 * kit.bruit(p.x * 1.2, a * 3, p.z * 1.2, 2)) / d.y) if d.y > 0.1 else r
        f.tube([porte - dehors * 0.4 + bas] + [p + bas for p in haut], [2.7] * (len(haut) + 1), "EcorceMorte", objet="Branches", cotes=40, pas=0.5, sillons=0.07, noeuds=0.05,
               solide=False, forme=dessus_plat, taille=2.8, mousse=0.9)
        # Des moignons et des rameaux secs, sur les côtés et dessous.
        for i in range(9):
            t = random.uniform(0.12, 0.9)
            p = coude.lerp(arrivee, t) + bas
            cote = Vector((-vers.z, 0, vers.x)) * random.choice((-1, 1))
            l = random.uniform(1.5, 7)
            v = (cote + Vector((0, random.uniform(-0.6, 0.15), 0)) + vers * random.uniform(-0.3, 0.6)).normalized()
            q = p + v * (2.3 + l)
            f.tube([p + v * 1.6, p + v * (2.3 + l * 0.4) + f.au_hasard(0.3), q], [0.6, 0.3, 0.04], "EcorceMorte", objet="Branches", cotes=8, pas=0.7, solide=False, mousse=0.6)
            if l > 4:
                f.couronne(q, (1.6, 1.0, 1.6), 9, 1.7, "Lointain_FeuillesMortes")
    # La fourche : une loupe de bois, grosse comme une place.
    contour = [(FOURCHE.x + math.cos(math.tau * i / 16) * RAYON_FOURCHE, FOURCHE.z + math.sin(math.tau * i / 16) * RAYON_FOURCHE) for i in range(16)]
    f.solide_prisme(contour, FOURCHE.y - 1.2, FOURCHE.y)

    def loupe(u, v):
        a = math.tau * (u % 1.0)
        r, y = melange(((0, 0.01), (0.5, 7.2), (0.6, 8.0), (0.7, 8.25), (0.82, 7.4), (1, 3.0)), v), melange(((0, 0), (0.5, 0), (0.6, -0.12), (0.7, -0.9), (0.82, -2.4), (1, -4.4)), v)
        b = kit.bruit(math.cos(a) * r / 3, y / 2, math.sin(a) * r / 3 + 4, 3)
        r *= 1 + (0.09 * b if v > 0.62 else 0.0)
        p = Vector((FOURCHE.x + math.cos(a) * r, FOURCHE.y + y, FOURCHE.z + math.sin(a) * r))
        return p + Vector((0, bosse(p) - 0.015 if v <= 0.6 else 0.4 * b, 0))
    nappe(loupe, lambda u, v: (v * 16, u * 38), 72, 34, "EcorceMorte", "Branches", lambda p: p - (FOURCHE - Vector((0, 1.0, 0))), lambda p: (0.0, 0.8, 0.8))
    f.tube([FOURCHE + Vector((-3, -19, 6)), FOURCHE + Vector((-1.5, -9, 3)), FOURCHE + Vector((0, -2.8, 0))], [3.0, 2.8, 4.6], "EcorceMorte", objet="Branches", cotes=30, pas=0.7,
           mousse=0.7, solide=False)
    f.tube([FOURCHE + Vector((6, -1.5, -1)), FOURCHE + Vector((16, 4, -6)), FOURCHE + Vector((24, 14, -8))], [2.2, 1.2, 0.3], "EcorceMorte", objet="Branches", cotes=22, pas=0.6,
           mousse=0.6)
    f.tube([FOURCHE + Vector((3, -1.0, 6.5)), FOURCHE + Vector((6, 3, 11)), FOURCHE + Vector((8, 10, 13))], [1.1, 0.7, 0.05], "EcorceMorte", objet="Branches", cotes=14, pas=0.6, mousse=0.6,
           solide=False)
    for dx, dz, r, h in ((-3.5, 5.2, 0.7, 0.8), (4.5, 3.6, 0.8, 0.7)):
        p = FOURCHE + Vector((dx, 0, dz))
        d = p - AXE
        souche_morte(math.degrees(math.atan2(d.z, d.x)), math.hypot(d.x, d.z), FOURCHE.y, r, h)
    for _ in range(9):               # Des ronces rampent sur son bord.
        a = random.uniform(-1.0, 2.2)
        p = FOURCHE + Vector((math.cos(a) * 8.2, -0.8, math.sin(a) * 8.2))
        q = FOURCHE + Vector((math.cos(a + 0.5) * 7.0, 0.1, math.sin(a + 0.5) * 7.0))
        f.tige_de_ronce([p, p.lerp(q, 0.5) + Vector((0, random.uniform(0.6, 1.6), 0)), q], [0.2, 0.15, 0.05], objet="Ronces_Fourche")


def le_coeur():
    disque(HAUT_COEUR, TROU + 0.05, FOND_DU_BOIS, "EcorceMorte", "Sol_Coeur", pas=0.6)
    disque(HAUT_COEUR - 1.0, TROU + 0.1, FOND_DU_BOIS, "EcorceMorte", "Plafond_Pied", bas=True)
    bord_rond(HAUT_COEUR, TROU + 0.07, 1.1, "Sol_Coeur")
    solide_anneau(0, 360, TROU, RAYON + 0.4, HAUT_COEUR)
    for de, a in ((0, 150), (210, 330)):
        n = round((a - de) / 7.5)
        garde_corps([pt(de + (a - de) * i / n, TROU + 0.3, HAUT_COEUR) for i in range(n + 1)], False)
    # Quatre fibres du tronc, derrière lesquelles se cacher.
    for angle in (20.0, 75.0, 175.0, 235.0):
        def evase(p, dehors, a, s, r):
            bout = min(p.y - HAUT_COEUR, HAUT_JARDIN - 0.6 - p.y)
            return r * (1 + 0.55 * math.exp(-max(bout, 0) / 0.8) * (0.6 + 0.4 * math.cos(a * 5)))
        points, rayons = [pt(angle, 12.5, HAUT_COEUR - 0.5), pt(angle + 4, 12.0, HAUT_COEUR + 5), pt(angle, 13.0, HAUT_JARDIN)], [1.5, 1.0, 1.6]
        f.tube(points, rayons, "EcorceMorte", objet="Fibres", cotes=30, pas=0.4, sillons=0.2, noeuds=0.12, forme=evase, taille=2.2, mousse=0.4)
        for k in range(2):
            b = angle + random.uniform(-6, 6)
            f.tige_de_ronce([pt(b, 14.5, HAUT_COEUR - 0.3), pt(angle + 5, 13.4, HAUT_COEUR + 2.5), pt(angle + 3, 10.8, HAUT_COEUR + 5), pt(angle - 3, 12.2, HAUT_COEUR + 8.5)],
                            [0.2, 0.16, 0.12, 0.05], objet="Ronces_Coeur")

    def haut_3(angle):
        return HAUT_COEUR + 0.03 + (HAUT_JARDIN - HAUT_COEUR - 0.03) * min(1.0, max(0.0, (angle - 120.0) / 180.0))
    corniche(CORNICHE_3[0] - PALIER, CORNICHE_3[1] + PALIER, haut_3, lambda a: 1.2 + 2.6 * kit.lisse01(120, 175, a) - 0.8 * kit.lisse01(285, 300, a), "Corniche_3")
    solide_corniche(*CORNICHE_3, HAUT_COEUR, HAUT_JARDIN)
    garde_corps_de_corniche(*CORNICHE_3, HAUT_COEUR, HAUT_JARDIN, (200.0,), False)
    for angle, rayon, r, h in ((50, 17.5, 0.9, 0.8), (340, 17.8, 0.8, 1.0), (268, 14.5, 0.8, 0.7), (100, 15.5, 0.9, 0.9)):
        souche_morte(angle, rayon, HAUT_COEUR, r, h)
    for angle, rayon, n in ((62, 20.4, 14), (10, 20.5, 12), (300, 14.2, 9), (330, 20.6, 10), (96, 20.5, 12)):
        champignons_du_sol(angle, rayon, HAUT_COEUR, n)
    for angle in (308, 322):
        lanterne_pendue(angle, HAUT_COEUR + 2.6)
    # Des radicelles pendent sous le plancher du cœur, dans le vide.
    for _ in range(70):
        angle, r = random.uniform(0, 360), random.uniform(TROU + 0.6, 15.5)
        l = random.uniform(0.8, 4.6)
        p = pt(angle, r, HAUT_COEUR - 1.2)
        f.tube([p, p + f.au_hasard(0.4) - Vector((0, l * 0.5, 0)), p + f.au_hasard(0.8) - Vector((0, l, 0))], [0.12, 0.07, 0.015], "EcorceMorte", objet="Radicelles", cotes=5, pas=0.7,
               sillons=0, noeuds=0.2, solide=False, mousse=0.0)


def le_jardin():
    def herbes(p):
        r = math.hypot(p.x - AXE.x, p.z - AXE.z)
        battu = kit.lisse01(14.5, 11.0, r + 1.5 * kit.bruit(p.x / 3, 0, p.z / 3, 2))
        return (0.75 * battu, max(0.0, min(1.0, 0.85 - 0.5 * battu + 0.5 * kit.bruit(p.x / 4, 4.0, p.z / 4, 3))), max(0.0, min(1.0, 0.55 - 0.4 * battu + 0.6 * kit.bruit(p.x / 5, 7.0, p.z / 5, 3))))
    de, a = OUVERTURE[1] + 16.5, OUVERTURE[0] + 360.0
    disque(HAUT_JARDIN, 0.0, DEDANS, "SolForet", "Sol_Jardin", couleur=herbes, pas=0.6)
    disque(HAUT_JARDIN, DEDANS, FOND_DU_BOIS, "SolForet", "Sol_Jardin", de=de, a=a, couleur=herbes, pas=0.6)
    disque(HAUT_JARDIN - 0.7, 0.0, DEDANS, "EcorceMorte", "Plafond_Coeur", bas=True)
    disque(HAUT_JARDIN - 0.7, DEDANS, FOND_DU_BOIS, "EcorceMorte", "Plafond_Coeur", bas=True, de=de, a=a)
    bord_rond(HAUT_JARDIN, DEDANS, 0.9, "Plafond_Coeur", de=OUVERTURE[0], a=de, vers_l_axe=False)
    for angle in (OUVERTURE[0], de):         # Les deux bouts de l'ouverture.
        nappe(lambda u, v, angle=angle: pt(angle, DEDANS + (FOND_DU_BOIS - DEDANS) * u, HAUT_JARDIN - 1.6 * v), lambda u, v: (v * 1.6, u * 7), 10, 2, "EcorceMorte", "Plafond_Coeur",
              lambda p, angle=angle: pt(255, 19, HAUT_JARDIN) - p, lambda p: (0.4, 0.8, 0.2))
    solide_anneau(0, 360, 0.0, DEDANS, HAUT_JARDIN)
    solide_anneau(de, a, DEDANS, RAYON + 0.4, HAUT_JARDIN)
    n = round((OUVERTURE[1] + 5.0 - OUVERTURE[0]) / 7.5)
    garde_corps([pt(OUVERTURE[0] + (OUVERTURE[1] + 5.0 - OUVERTURE[0]) * i / n, DEDANS - 0.2, HAUT_JARDIN) for i in range(n + 1)], False)
    garde_corps([pt(OUVERTURE[0], DEDANS, HAUT_JARDIN), pt(OUVERTURE[0], RAYON, HAUT_JARDIN)], False)
    # Les quatre racines où le Jardinier boit la force de l'arbre : la scène du
    # boss les dessine elle-même, on ne pose ici que leur pied et leur repère.
    for angle in RACINES_NOURRICIERES:
        p = pt(angle, 12, HAUT_JARDIN)
        kit.marqueur("RacineNourriciere_", p.x, p.y, p.z, ry=-angle)
    # Ce que le Jardinier cultive : des massifs de ronces bien rangés, au bord.
    for angle in range(-40, 210, 20):
        if min(abs(ecart(angle, b)) for b in RACINES_NOURRICIERES) < 9:
            continue
        for k in range(5):
            b = angle + (k - 2) * 2.6
            p = pt(b, 19.6 + 0.4 * (k % 2), HAUT_JARDIN - 0.2)
            h = random.uniform(1.6, 3.6)
            q = p + Vector((random.uniform(-0.4, 0.4), h, random.uniform(-0.4, 0.4)))
            f.tige_de_ronce([p, p.lerp(q, 0.5) + f.au_hasard(0.5), q, q + f.au_hasard(1.0) - Vector((0, 0.5, 0))], [0.16, 0.12, 0.09, 0.02], epines=1.0, feuilles=1.2, objet="Ronces_Jardin")
        c = pt(angle, 19.7, HAUT_JARDIN)
        f.solide_prisme([(c.x + math.cos(math.tau * i / 8) * 1.7, c.z + math.sin(math.tau * i / 8) * 1.7) for i in range(8)], HAUT_JARDIN, HAUT_JARDIN + 2.0)
        if random.random() < 0.7:
            f.rondin(c + Vector((0, -0.2, 0)), c + Vector((0, 2.7, 0)), 0.07, "BoisGris")      # Son tuteur.
    for _ in range(420):
        angle, r = random.uniform(-52, 218), 23.0 - 7.5 * random.random() ** 1.6
        p = pt(angle, r, HAUT_JARDIN)
        if random.random() < 0.5:
            f.fougere(p.x, p.y, p.z, random.uniform(0.5, 1.1))
        else:
            f.herbe_seche(p.x, p.y, p.z, random.uniform(0.7, 1.4))
    for _ in range(46):
        angle, r = random.uniform(0, 360), random.uniform(1.0, 15.5)
        if ecart(angle, 255) < 45 and ecart(angle, 255) > -45 and r > 13:
            continue
        p = pt(angle, r, HAUT_JARDIN - 1.0)
        l = random.uniform(0.5, 2.2)
        f.tube([p, p + f.au_hasard(0.3) - Vector((0, l * 0.5, 0)), p + f.au_hasard(0.6) - Vector((0, l, 0))], [0.12, 0.07, 0.015], "EcorceMorte", objet="Radicelles_Coeur", cotes=5,
               pas=0.7, sillons=0, noeuds=0.2, solide=False, mousse=0.0)


# --- Dehors -------------------------------------------------------------------------------

def dehors():
    def relief(x, z):
        return -1.6 + 3.0 * kit.bruit(x / 40, 0, z / 40, 2) + 0.6 * kit.bruit(x / 9, 3, z / 9, 2)
    with kit.rangement("Lointain_Relief"):
        kit.grille(lambda u, v: (-170 + 360 * u, relief(-170 + 360 * u, -220 + 340 * v), -220 + 340 * v), 90, 84, "SolForet", couleur=lambda p: (0.0, 0.8, 0.5))
    n = 0
    while n < 165:
        x, z = random.uniform(-150, 170), random.uniform(-200, 105)
        au_tronc = math.hypot(x - AXE.x, z - AXE.z)
        if au_tronc < 40 or math.hypot(x - FOURCHE.x, z - FOURCHE.z) < 20 or (abs(x) < 14 and z > -30 and z < 30) \
                or (0 < x < 60 and abs(z - AXE.z) < 32) or math.hypot(x - 61, z - 113) < 30:
            continue
        n += 1
        loin = max(0.0, au_tronc - 45)
        haut = random.uniform(9, 17) + min(loin * 0.12, 9)
        r = random.uniform(0.7, 1.6)
        p = Vector((x, relief(x, z), z))
        q = p + Vector((random.uniform(-2, 2), haut, random.uniform(-2, 2)))
        f.tube([p - Vector((0, 1, 0)), p.lerp(q, 0.5) + f.au_hasard(1.0), q], [r * 1.4, r, r * 0.4], objet="Lointain_Troncs", cotes=9, pas=3.0, sillons=0, noeuds=0.05, solide=False)
        large = random.uniform(5.5, 9.0)
        cadran = "Lointain_Couronnes_F%d%d" % (x > 10, z > -45)
        f.couronne(q, (large, large * 0.6, large), 46 if loin < 45 else 30, 4.6 if loin < 45 else 6.5, cadran)
        for _ in range(2):
            d = f.au_hasard(1).normalized() * large * 0.8
            f.couronne(q + d - Vector((0, 2.0, 0)), (large * 0.6, large * 0.4, large * 0.6), 16, 4.4, cadran, q)
    # Le Grand Chêne de Vertombre, au loin vers le sud : c'est de là qu'on vient.
    pied = Vector((61, -3, 113))
    f.tube([pied, pied + Vector((0, 30, 0)), pied + Vector((-2, 62, 0))], [11, 8.5, 5], objet="Lointain_GrandChene", cotes=18, pas=3, solide=False)
    for i in range(15):
        a = math.tau * i / 14
        r = 0 if i == 14 else 21
        p = pied + Vector((math.cos(a) * r, 60 + 8 * (i % 3), math.sin(a) * r))
        f.tube([pied + Vector((0, 44, 0)), pied.lerp(p, 0.5) + Vector((0, 26, 0)), p], [3, 1.6, 0.4], objet="Lointain_GrandChene", cotes=8, pas=3, sillons=0, solide=False)
        f.couronne(p, (13, 9, 13), 70, 8.0, "Lointain_Couronnes_Chene", pied + Vector((0, 58, 0)))
    for i in range(7):               # Les branches mortes de la Roncière elle-même.
        angle = 95 + i * 27
        y = random.uniform(18, 31)
        v = pt(angle, 1) - pt(angle, 0)
        v.normalize()
        p = pt(angle, 24, y)
        l = random.uniform(16, 30)
        q = p + v * l + Vector((0, l * random.uniform(0.2, 0.5), 0))
        f.tube([p - v * 1.5, p + v * l * 0.4 + Vector((0, 1.5, 0)), q], [2.6, 1.5, 0.12], "EcorceMorte", objet="Lointain_BranchesMortes", cotes=14, pas=1.0, solide=False, mousse=0.4)
        for _ in range(4):
            m = p.lerp(q, random.uniform(0.4, 0.85))
            w = (v + f.au_hasard(1.2) + Vector((0, 0.5, 0))).normalized() * random.uniform(4, 9)
            f.tube([m, m + w * 0.5 + f.au_hasard(0.8), m + w], [0.5, 0.25, 0.04], "EcorceMorte", objet="Lointain_BranchesMortes", cotes=6, pas=1.2, sillons=0, solide=False)


# --- Le mur à casser -------------------------------------------------------------------------

def le_mur_de_ronces():
    """6,8 m de large, 4,4 m de haut, centré : ses dix morceaux tombent chacun de leur côté."""
    demi, haut = 3.4, 4.4
    for i in range(10):
        s = 1 if i % 2 else -1
        nom = "Tige_%02d" % i
        y = haut * (i + 0.5) / 10
        f.tige_de_ronce([(-demi * s, random.uniform(-0.4, 0.4), random.uniform(-0.4, 0.4)), (-demi * 0.4 * s, y, random.uniform(-0.6, 0.6)),
                         (demi * 0.4 * s, haut - y * 0.6, random.uniform(-0.6, 0.6)), (demi * s, random.uniform(0.3, haut), random.uniform(-0.4, 0.4))], [0.4, 0.31, 0.27, 0.16],
                        epines=1.1, feuilles=0.5, objet=nom)
        for _ in range(4):           # Des tiges plus fines bouchent les trous.
            x = random.uniform(-demi, demi)
            f.tige_de_ronce([(x, -0.3, random.uniform(-0.7, 0.7)), (x + random.uniform(-1, 1), random.uniform(1, 2.4), random.uniform(-0.8, 0.8)),
                             (x + random.uniform(-2, 2), random.uniform(2, 4.3), random.uniform(-0.7, 0.7)), (x + random.uniform(-2.4, 2.4), random.uniform(0.6, 3.6), random.uniform(-0.6, 0.6))],
                            [0.15, 0.12, 0.09, 0.03], epines=1.0, feuilles=0.6, objet=nom)


if __name__ == "__main__":
    os.makedirs(DOSSIER, exist_ok=True)
    if "--mur" not in sys.argv:
        kit.preparer(2027)
        l_ecorce()
        la_bouche()
        le_pied()
        la_montee()
        les_ronces_geantes()
        la_branche_morte()
        le_coeur()
        le_jardin()
        for plaie in SEVES:
            seve(*plaie)
        dehors()
        f.finir(os.path.join(DOSSIER, "ronciere.glb"))
        for tout in (kit.MORCEAUX, f.o.CARTES, kit.REPERES, kit.COMPTEURS):
            tout.clear()
    kit.preparer(7)
    le_mur_de_ronces()
    f.finir(os.path.join(DOSSIER, "mur_de_ronces.glb"))
