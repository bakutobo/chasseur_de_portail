# village_monuments.py : les grands ouvrages du village d'accueil.
#
# Les remparts et leur porte, la place des portails et son arche, la terrasse
# haute et son escalier, le beffroi, le moulin et son canal, la vieille halle.
# Tout est en coordonnées GODOT, sauf la place (écrite avec les petits outils
# de Blender, voir `village_outils.py`).

import math
import random

from mathutils import Matrix, Vector

import village_maisons as m
import village_outils as o
from village_outils import kit

BORD = 31.0              # Les remparts ouest, est et sud.
NORD = -50.0             # Le rempart nord, derrière la terrasse.
TERRASSE = 3.0           # La hauteur de la terrasse haute...
Z_TERRASSE = -25.0       # ... et son bord.
DEMI_ESCALIER = 4.6
EPAIS = 2.2
HAUT_REMPART = 7.4
DEMI_PORTE = 2.2
CANAL = (17.2, 20.6, -24.6, -13.6)      # Le bassin du moulin : x0, x1, z0, z1.


# --- Les remparts ----------------------------------------------------------------

def courtine(ax, az, bx, bz, y=0.0, bannieres=()):
    """Un morceau de rempart de a à b ; la ville est à sa GAUCHE en allant de a
    vers b (côté +z du repère). Un mur épais au pied évasé, un chemin de ronde
    de bois côté ville, des créneaux chaperonnés côté campagne."""
    L = math.hypot(bx - ax, bz - az)
    with kit.cadre((ax + bx) / 2, 0, (az + bz) / 2, ry=math.degrees(math.atan2(-(bz - az), bx - ax))):
        d = EPAIS / 2
        nu, nv = max(4, int(L / 0.9)), 9
        graine = random.uniform(0, 100)
        for sens in (1, -1):
            def face(u, v, sens=sens):
                x, h = -L / 2 + L * u, (HAUT_REMPART + 1.0) * v - 1.0
                recul = 0.32 * max(0.0, 1 - max(h, 0) / 1.9) ** 1.6 + 0.05 * kit.bruit(x * 0.5 + graine, h * 0.6, sens, 3)
                return (x, h, sens * (d + recul))
            kit.grille(face, nu, nv, "PierreMur", vers=(0, 0, sens), petite=False)
            if sens < 0:
                continue                    # Côté campagne, personne ne vient voir les pierres de près.
            for _ in range(int(L * 1.7)):
                x, h = random.uniform(-L / 2 + 0.4, L / 2 - 0.4), max(y, 0) + random.uniform(0.3, HAUT_REMPART - 0.6 - max(y, 0))
                recul = 0.32 * max(0.0, 1 - h / 1.9) ** 1.6
                with o.sans_dos():
                    kit.boite((x, h, d + recul), (random.uniform(0.35, 0.75), random.uniform(0.2, 0.36), 0.14), "PierreMur",
                              biseau=0.035, jeu=0.025, petite=True, teinte=random.uniform(0.3, 0.65))
        kit.boite((0, HAUT_REMPART - 0.1, 0), (L, 0.2, EPAIS), "PierreMur", petite=False)
        n = max(2, int(L / 0.9))
        for i in range(n):              # Le bandeau sous le chemin de ronde.
            kit.boite((-L / 2 + L * (i + 0.5) / n, HAUT_REMPART - 0.16, d + 0.03), (L / n - 0.01, 0.24, 0.26), "PierreTaille", biseau=0.03,
                      jeu=0.01, petite=False)
        # Les créneaux.
        kit.boite((0, HAUT_REMPART + 0.42, -d + 0.25), (L, 0.85, 0.45), "PierreMur", petite=False, teinte=0.5)
        k = max(2, int(L / 1.9))
        for i in range(k):
            x = -L / 2 + L * (i + 0.5) / k
            h = 0.95 + random.uniform(-0.04, 0.04)
            kit.boite((x, HAUT_REMPART + 0.8 + h / 2, -d + 0.25), (1.12, h, 0.48), "PierreMur", biseau=0.04, jeu=0.02, petite=False)
            kit.boite((x, HAUT_REMPART + 0.82 + h, -d + 0.25), (1.28, 0.13, 0.64), "PierreTaille", biseau=0.04, jeu=0.015, petite=False)
        # La galerie de bois du chemin de ronde, son toit d'ardoises et ses potences.
        n = max(2, round(L / 2.6))
        for i in range(n + 1):
            x = -L / 2 + 0.12 + (L - 0.24) * i / n
            m.bois((x, HAUT_REMPART - 0.12, d + 0.55), (0.18, 0.2, 1.3))
            kit.poutre((x, HAUT_REMPART - 1.15, d + 0.05), (x, HAUT_REMPART - 0.22, d + 1.0), 0.15, 0.15, petite=False)
            m.bois((x, HAUT_REMPART + 0.5, d + 1.08), (0.13, 1.1, 0.13))
        kit.boite((0, HAUT_REMPART + 0.02, d + 0.55), (L, 0.07, 1.25), "Bois", petite=False)
        for h in (0.55, 1.02):
            m.bois((0, HAUT_REMPART + h, d + 1.08), (L, 0.09, 0.08))
        kit.solide((-L / 2 - 0.4, -1, -d), (L / 2 + 0.4, 12.0, d + 0.3))
        for x, couleur, motif in bannieres:
            banniere(x, HAUT_REMPART - 0.5, d + 1.3, couleur, motif)


def banniere(x, y, z, couleur, motif="TissuOcre", longueur=3.6, l=1.35):
    """Une longue bannière en pointe, qui ondule au vent (repère de mur)."""
    kit.boite((x, y + 0.04, z), (l + 0.3, 0.08, 0.08), "BoisSombre", petite=False)
    for s in (-1, 1):
        kit.cylindre((x + s * (l / 2 + 0.17), y + 0.04, z), (x + s * (l / 2 + 0.23), y + 0.04, z), 0.06, 0.02, "Laiton", cotes=8)
        kit.cylindre((x + s * l * 0.4, y + 0.06, z), (x + s * l * 0.4, y + 0.42, z - 0.12), 0.012, 0.012, "Corde", cotes=4)

    def pend(u, v, p):
        return max(0.0, (y - p.z) / longueur) ** 1.2
    yb = -z - 0.03
    for s in (-1, 1):
        bord, milieu = x + s * l / 2, x
        coins = [(bord, yb, y), (milieu, yb, y), (milieu, yb, y - longueur), (bord, yb, y - longueur + 0.5)]
        if s > 0:
            coins = [coins[1], coins[0], coins[3], coins[2]]
        o.toile(coins, couleur, pend, colonnes=5, lignes=16)
    for dz in (0.42, 0.62):
        o.toile(((x - l / 2, yb - 0.012, y - dz + 0.05), (x + l / 2, yb - 0.012, y - dz + 0.05), (x + l / 2, yb - 0.012, y - dz - 0.03),
                 (x - l / 2, yb - 0.012, y - dz - 0.03)), motif, pend, colonnes=8, lignes=1)
    # L'emblème : l'arche des voyages dans un losange.
    zl = y - 1.6
    for demi, mat, ecart in ((0.46, motif, 0.012), (0.38, couleur, 0.018)):
        o.toile(((x, yb - ecart, zl + demi), (x + demi, yb - ecart, zl), (x, yb - ecart, zl - demi), (x - demi, yb - ecart, zl)), mat,
                pend, colonnes=4, lignes=4)
    for k in range(9):
        a0, a1 = math.pi * k / 9, math.pi * (k + 1) / 9
        o.toile(((x + 0.2 * math.cos(a0), yb - 0.024, zl + 0.2 * math.sin(a0)), (x + 0.2 * math.cos(a1), yb - 0.024, zl + 0.2 * math.sin(a1)),
                 (x + 0.12 * math.cos(a1), yb - 0.024, zl + 0.12 * math.sin(a1)), (x + 0.12 * math.cos(a0), yb - 0.024, zl + 0.12 * math.sin(a0))),
                motif, pend, colonnes=1, lignes=1)
    for s in (-1, 1):
        o.toile(((x + s * 0.16 - 0.04, yb - 0.024, zl), (x + s * 0.16 + 0.04, yb - 0.024, zl), (x + s * 0.16 + 0.04, yb - 0.024, zl - 0.2),
                 (x + s * 0.16 - 0.04, yb - 0.024, zl - 0.2)), motif, pend, colonnes=1, lignes=2)


def tour(x, z, r, h, fanion=None, toit_h=7.2, y=0.0):
    """Une tour de rempart : un fût de moellons, une couronne en
    encorbellement sur des corbeaux, des créneaux, un toit pointu d'ardoise."""
    m.tambour(x, y, z, r, h, "PierreMur", fente=True, base=0.45, cotes=36)
    n = 18
    for i in range(n):
        with kit.cadre(x, y, z, ry=360.0 * i / n):
            kit.hexa([(-0.14, h - 1.0, r - 0.1), (0.14, h - 1.0, r - 0.1), (0.14, h - 0.75, r + 0.12), (-0.14, h - 0.75, r + 0.12),
                      (-0.14, h - 0.22, r - 0.1), (0.14, h - 0.22, r - 0.1), (0.14, h - 0.22, r + 0.42), (-0.14, h - 0.22, r + 0.42)],
                     "PierreTaille", petite=False)
    kit.cylindre((x, y + h - 0.22, z), (x, y + h + 0.95, z), r + 0.42, r + 0.42, "PierreMur", cotes=36, petite=False, teinte=0.5)
    kit.cylindre((x, y + h + 0.95, z), (x, y + h + 1.08, z), r + 0.5, r + 0.5, "PierreTaille", cotes=36, petite=False)
    for i in range(12):
        with kit.cadre(x, y, z, ry=30.0 * i):
            m.bois((0, h + 1.7, r + 0.2), (0.2, 1.35, 0.2))
            if i % 3 == 0:
                kit.boite((0, h + 0.45, r + 0.43), (0.14, 0.7, 0.05), "Noir", petite=False, abri=1.0)
    kit.cylindre((x, y + h + 1.0, z), (x, y + h + 2.3, z), r - 0.5, r - 0.5, "Noir", cotes=16, petite=False, abri=1.0)
    haut = o.toit_conique(x, y + h + 2.3, z, r + 0.5, toit_h, evase=0.55, cotes=30, pointe=1.6)
    if fanion:
        o.toile(((x + 0.03, -z, haut - 0.05), (x + 1.35, -z, haut - 0.2), (x + 1.35, -z, haut - 0.42), (x + 0.03, -z, haut - 0.62)), fanion,
                lambda u, v, p: u ** 1.3, colonnes=9, lignes=3)
    with kit.cadre(x, y, z):
        for a in (0, 45):
            kit.solide((-r * 0.92, -1, -r * 0.4), (r * 0.92, h, r * 0.4), ry=a)
            kit.solide((-r * 0.92, -1, -r * 0.4), (r * 0.92, h, r * 0.4), ry=a + 90)


def remparts():
    a = 9.4                 # Les tours de la porte finissent là.
    couleurs = (("TissuRouge", "TissuOcre"), ("TissuBleu", "TissuCreme"))
    courtine(-a, BORD, -BORD, BORD)
    courtine(BORD, BORD, a, BORD)
    courtine(-BORD, BORD, -BORD, NORD, bannieres=((-3.0, *couleurs[0]), (12.0, *couleurs[1])))
    courtine(BORD, NORD, BORD, BORD, bannieres=((-28.0, *couleurs[1]),))
    courtine(-BORD, NORD, BORD, NORD, y=TERRASSE)
    for x, z, r, h, f in ((-BORD, BORD, 2.9, 9.6, "TissuBleu"), (BORD, BORD, 2.9, 9.6, "TissuRouge"),
                          (-BORD, NORD, 3.2, 11.8, "TissuRouge"), (BORD, NORD, 3.2, 11.8, "TissuBleu"),
                          (-BORD - 0.4, -9.0, 2.6, 9.4, None), (BORD + 0.4, -12.5, 2.6, 9.4, None)):
        tour(x, z, r, h, f)
    chatelet()


def chatelet():
    """La porte du sud : deux grosses tours, un corps de garde à colombages
    au-dessus du passage voûté, la herse levée, les battants ouverts."""
    for s in (-1, 1):
        tour(s * 6.6, BORD, 3.0, 11.0, "TissuRouge", toit_h=8.6)
    h_arc, ep = 3.0, EPAIS / 2 + 0.75
    # Le massif, percé par le passage : deux piles et un linteau en gradins.
    haut_massif = 7.4
    for s in (-1, 1):
        kit.boite((s * (DEMI_PORTE + 0.8 + 0.05), haut_massif / 2 - 0.5, BORD), (1.7, haut_massif + 1.0, 2 * ep), "PierreMur", petite=False,
                  teinte=0.5)
    n = 14
    for i in range(n):                 # Au-dessus de la voûte, colonne par colonne.
        x0, x1 = -DEMI_PORTE + 2 * DEMI_PORTE * i / n, -DEMI_PORTE + 2 * DEMI_PORTE * (i + 1) / n
        y0, y1 = (h_arc + math.sqrt(max(0.0, DEMI_PORTE ** 2 - x * x)) for x in (x0, x1))
        kit.hexa([(x0, y0, BORD - ep), (x1, y1, BORD - ep), (x1, y1, BORD + ep), (x0, y0, BORD + ep), (x0, haut_massif, BORD - ep),
                  (x1, haut_massif, BORD - ep), (x1, haut_massif, BORD + ep), (x0, haut_massif, BORD + ep)], "PierreMur", (0, 1, 0),
                 petite=False, teinte=0.5)
    with kit.cadre(0, 0, BORD, ry=180):         # Vu de la ville.
        m.arc(0, h_arc, DEMI_PORTE, 0.62, ep - 0.3, ep + 0.09, n=17)
        y = 0.0
        while y < h_arc - 0.05:
            h = min(random.uniform(0.36, 0.5), h_arc - y)
            for s in (-1, 1):
                l = random.uniform(0.45, 0.75)
                kit.boite((s * (DEMI_PORTE + l / 2), y + h / 2, ep - 0.12), (l, h - 0.015, 0.42), "PierreTaille", biseau=0.03, jeu=0.01,
                          petite=False)
            y += h
        # L'écusson au-dessus de la clef.
        kit.boite((0, 6.35, ep + 0.06), (1.1, 1.2, 0.16), "PierreTaille", biseau=0.05, petite=False)
        m.arc(0, 6.3, 0.2, 0.09, ep + 0.1, ep + 0.18, "Laiton", n=9)
        for s in (-1, 1):
            kit.boite((s * 0.245, 6.12, ep + 0.14), (0.09, 0.38, 0.08), "Laiton")
        for s in (-1, 1):
            m.bois((s * 1.75, 6.0, ep + 0.3), (0.14, 0.14, 0.8))
        # Le corps de garde : un étage en pans de bois, son toit entre les tours.
        with kit.cadre():
            for angle, dz in ((0, ep + 0.35), (180, -ep - 0.1)):
                with kit.cadre(0, 0, dz, ry=angle):
                    trous = [(-1.9, 8.25, 0.9, 1.1), (0.0, 8.25, 0.9, 1.1), (1.9, 8.25, 0.9, 1.1)]
                    m.pan_de_colombage(7.6, haut_massif, haut_massif + 2.5, trous, "Enduit", "croix")
                    for fx, fy, fl, fh in trous:
                        with kit.cadre(0, 0, 0.09):
                            kit.fenetre(fx, fy, fl, fh, "A" if fx == 0 else "B", pierre=False)
                            m.volet(fx, fy, fl, fh, "VoletRouge")
            for i in range(11):
                kit.boite((-3.6 + 0.72 * i, haut_massif - 0.1, ep + 0.1), (0.16, 0.2, 0.85), "BoisSombre", biseau=0.02, petite=False)
            with kit.cadre(0, 0, 0.12):
                o.toit(7.6, 2 * ep + 0.4, haut_massif + 2.5, 50, bout=-0.1, matiere="Tuile", debord=0.55)
                m.lucarne(0.0, haut_massif + 2.5, (ep + 0.2) * math.tan(math.radians(50)), 2 * ep + 0.4, 50, "Tuile", "Enduit", "A")
        banniere(-3.35, 6.7, ep + 0.55, "TissuRouge", longueur=3.0, l=1.0)
        banniere(3.35, 6.7, ep + 0.55, "TissuRouge", longueur=3.0, l=1.0)
        # Les battants ouverts, plaqués dans le passage.
        for s in (-1, 1):
            for i in range(6):
                kit.boite((s * (DEMI_PORTE - 0.08), 1.65, ep + 0.35 + i * 0.34), (0.1, 3.3 + 0.5 * math.sin(i / 6 * 1.4), 0.33), "Bois",
                          petite=False, fil=(0, 1, 0))
            for h in (0.6, 1.7, 2.8):
                kit.boite((s * (DEMI_PORTE - 0.15), h, ep + 1.15), (0.03, 0.12, 1.9), "Fer", petite=False)
    for i in range(9):                # La herse levée.
        x = -DEMI_PORTE + 0.25 + i * (2 * DEMI_PORTE - 0.5) / 8
        kit.cylindre((x, 4.05, BORD + 0.4), (x, 6.0, BORD + 0.4), 0.045, 0.045, "Fer", cotes=6, petite=False)
        kit.cylindre((x, 3.8, BORD + 0.4), (x, 4.05, BORD + 0.4), 0.004, 0.06, "Fer", cotes=6, petite=False)
    for h in (4.3, 4.8):
        kit.boite((0, h, BORD + 0.4), (2 * DEMI_PORTE - 0.2, 0.07, 0.06), "Fer", petite=False)
    for s in (-1, 1):
        kit.solide((min(s * DEMI_PORTE, s * 4.2), -1, BORD - ep), (max(s * DEMI_PORTE, s * 4.2), 9, BORD + ep))
    kit.solide((-DEMI_PORTE, -1, BORD + 1.3), (DEMI_PORTE, 9, BORD + 1.9))       # On ne sort pas du village.


# --- La terrasse haute --------------------------------------------------------------

def terrasse():
    """Le mur qui tient la terrasse, son parapet, le grand escalier."""
    z = Z_TERRASSE
    for s in (-1, 1):
        x0, x1 = s * DEMI_ESCALIER, s * (BORD - 1.0)
        L, cx = abs(x1 - x0), (x0 + x1) / 2
        with kit.cadre(cx, 0, z):
            graine = random.uniform(0, 100)

            def face(u, v):
                x, h = -L / 2 + L * u, -0.6 + (TERRASSE + 0.6) * v
                return (x, h, 0.22 * (1 - v) + 0.05 * kit.bruit(x * 0.6 + graine, h * 0.8, 1, 3))
            kit.grille(face, int(L / 0.6), 6, "PierreMur", vers=(0, 0, 1), petite=False)
            for _ in range(int(L * 3)):
                x, h = random.uniform(-L / 2 + 0.3, L / 2 - 0.3), random.uniform(0.2, TERRASSE - 0.3)
                kit.boite((x, h, 0.2 * (1 - h / 3.6)), (random.uniform(0.3, 0.7), random.uniform(0.2, 0.34), 0.13), "PierreMur", biseau=0.035,
                          jeu=0.02, petite=True, teinte=random.uniform(0.3, 0.65))
            n = int(L / 4.2)
            for i in range(1, n):            # Les contreforts.
                x = -L / 2 + L * i / n
                kit.hexa([(x - 0.4, -0.4, 0), (x + 0.4, -0.4, 0), (x + 0.4, -0.4, 0.75), (x - 0.4, -0.4, 0.75), (x - 0.35, TERRASSE - 0.35, 0),
                          (x + 0.35, TERRASSE - 0.35, 0), (x + 0.35, TERRASSE - 0.75, 0.42), (x - 0.35, TERRASSE - 0.75, 0.42)], "PierreTaille",
                         petite=False)
            parapet(-L / 2, L / 2, TERRASSE, -0.12)
            o.lierre(-L / 2, L / 2, 0.0, TERRASSE + 0.5, z=0.24, densite=13, creux=0.5)
        kit.solide((min(x0, x1), -1, z - 0.4), (max(x0, x1), TERRASSE + 1.1, z + 0.3))
    kit.solide((-BORD, -1, NORD), (BORD, TERRASSE, z))
    escalier()


def parapet(x0, x1, y, z, ep=0.36, h=0.92):
    """Un parapet de pierre à piliers et balustres trapus (repère de mur)."""
    L = x1 - x0
    n = max(1, round(L / 2.8))
    for i in range(n + 1):
        x = x0 + L * i / n
        kit.boite((x, y + h / 2 + 0.02, z), (0.44, h + 0.1, ep + 0.14), "PierreTaille", biseau=0.04, jeu=0.012, petite=False)
        kit.boite((x, y + h + 0.12, z), (0.56, 0.12, ep + 0.26), "PierreTaille", biseau=0.04, petite=False)
    for i in range(n):
        a, c = x0 + L * i / n + 0.22, x0 + L * (i + 1) / n - 0.22
        kit.boite(((a + c) / 2, y + 0.12, z), (c - a, 0.24, ep), "PierreTaille", biseau=0.02, petite=False)
        kit.boite(((a + c) / 2, y + h - 0.06, z), (c - a, 0.15, ep + 0.06), "PierreTaille", biseau=0.03, petite=False)
        k = max(2, int((c - a) / 0.34))
        for j in range(k):
            x = a + (c - a) * (j + 0.5) / k
            for r0, r1, h0, h1 in ((0.075, 0.11, 0.24, 0.4), (0.11, 0.065, 0.4, 0.62), (0.065, 0.085, 0.62, h - 0.12)):
                kit.cylindre((x, y + h0, z), (x, y + h1, z), r0, r1, "PierreTaille", cotes=8, bouts=False, petite=False)


def escalier():
    """Le grand escalier de pierre qui monte à la terrasse, usé au milieu."""
    z0, z1, n = Z_TERRASSE + 5.6, Z_TERRASSE, 18
    for i in range(n):
        y = TERRASSE * (i + 1) / n
        z = z0 + (z1 - z0) * (i + 0.5) / n
        x = -DEMI_ESCALIER
        while x < DEMI_ESCALIER - 0.01:
            l = min(random.uniform(0.9, 1.7), DEMI_ESCALIER - x)
            if DEMI_ESCALIER - x - l < 0.4:
                l = DEMI_ESCALIER - x
            use = 0.018 * math.cos((x + l / 2) / DEMI_ESCALIER * 1.4)
            kit.boite((x + l / 2, y - 0.16 - use + random.uniform(-0.006, 0.006), z), (l - 0.012, 0.32, (z0 - z1) / n + 0.06), "Marche",
                      biseau=0.025, jeu=0.006, petite=False)
            x += l
    for s in (-1, 1):
        x = s * (DEMI_ESCALIER + 0.32)
        kit.hexa([(x - 0.32, -0.3, z0 + 0.3), (x + 0.32, -0.3, z0 + 0.3), (x + 0.32, -0.3, z1), (x - 0.32, -0.3, z1),
                  (x - 0.32, 0.55, z0 + 0.3), (x + 0.32, 0.55, z0 + 0.3), (x + 0.32, TERRASSE + 0.6, z1), (x - 0.32, TERRASSE + 0.6, z1)],
                 "PierreMur", (0, 0, 1), petite=False)
        for i in range(6):
            t0, t1 = i / 6, (i + 1) / 6
            a = Vector((x, 0.6 + (TERRASSE + 0.05) * t0, z0 + 0.3 + (z1 - z0 - 0.3) * t0))
            c = Vector((x, 0.6 + (TERRASSE + 0.05) * t1, z0 + 0.3 + (z1 - z0 - 0.3) * t1 + 0.01))
            kit.poutre(a, c, 0.76, 0.14, "PierreTaille", biseau=0.03, petite=False)
        kit.boite((x, 0.62, z0 + 0.55), (0.9, 1.3, 0.9), "PierreTaille", biseau=0.05, petite=False)
        kit.boite((x, 1.32, z0 + 0.55), (1.06, 0.14, 1.06), "PierreTaille", biseau=0.04, petite=False)
        vase(x, 1.38, z0 + 0.55)
        for i in range(6):
            t0, t1 = i / 6, (i + 1) / 6
            kit.solide((x - 0.36, -1, z0 + (z1 - z0) * t1), (x + 0.36, 1.2 + TERRASSE * t1, z0 + 0.3 + (z1 - z0) * t0))
        kit.solide((x - 0.5, -1, z0), (x + 0.5, 2.0, z0 + 1.05))
    # La pente invisible où l'on marche. Elle arrive un peu AU-DESSUS de la
    # terrasse, sur un palier plat : si elle finissait pile sur l'arête, le
    # héros buterait contre la dernière marche.
    d, haut, bas, fin = DEMI_ESCALIER, TERRASSE + 0.03, z0 + 0.12, z1 + 0.15
    kit.solide_hexa([(-d, -1, bas), (d, -1, bas), (d, -1, fin), (-d, -1, fin), (-d, 0.0, bas), (d, 0.0, bas), (d, haut, fin), (-d, haut, fin)])
    kit.solide((-d, 1.0, z1 - 0.6), (d, haut, fin))


def vase(x, y, z, taille=1.0):
    """Un grand vase de pierre fleuri."""
    with kit.cadre(x, y, z):
        o.tour_de_potier([(0.2 * taille, 0), (0.22 * taille, 0.06), (0.11 * taille, 0.12), (0.11 * taille, 0.2), (0.3 * taille, 0.36),
                          (0.38 * taille, 0.55), (0.42 * taille, 0.62), (0.36 * taille, 0.63), (0.3 * taille, 0.56)], "PierreTaille", cotes=20)
        kit.cylindre((0, 0.5, 0), (0, 0.57, 0), 0.33 * taille, 0.33 * taille, "Terreau", cotes=14)
        o.massif(0, 0.55, 0, 0.5 * taille, 0.5 * taille, h=0.45 * taille, fleurs=0.7, densite=70)


def beffroi(x, z):
    """Le beffroi : la grande tour du village, qu'on voit de partout. Une base
    de pierre avec sa porte, un étage de guet en bois où pend la cloche, une
    flèche d'ardoise à quatre pans et quatre clochetons."""
    y, c, h = TERRASSE, 7.0, 15.0
    d = c / 2
    with kit.cadre(x, y, z):
        for angle in (0, 90, 180, 270):
            with kit.cadre(0, 0, 0, ry=angle):
                with kit.cadre(0, 0, d):
                    devant = angle == 0
                    trous = [(0, 7.2, 1.0, 2.0)] + ([(0, -0.3, 2.0, 3.8)] if devant else [(0, 3.2, 0.7, 1.4)])
                    kit.pan_de_pierre(c, -0.3, h, trous, "PierreMur", e=0.6)
                    if devant:
                        m.porte_cintree(0, 2.0, 2.5)
                        for s in (-1, 1):
                            kit.applique(s * 2.1, 2.3, "A")
                    else:
                        kit.fenetre(0, 3.2, 0.7, 1.4, "B")
                    # Les baies hautes, sous un arc.
                    kit.fenetre(0, 7.2, 1.0, 2.0, "A")
                    m.arc(0, 9.2, 0.5, 0.3, -0.1, 0.09)
                    for hb in (5.6, 11.2):
                        for i in range(9):
                            kit.boite((-d + c * (i + 0.5) / 9, hb, 0.04), (c / 9 - 0.01, 0.26, 0.32), "PierreTaille", biseau=0.03, petite=False)
                    if not devant:
                        kit.boite((0, 0.35, 0.12), (c + 0.35, 1.0, 0.3), "PierreTaille", biseau=0.06, petite=False)
                    if devant:
                        for s in (-1, 1):
                            kit.boite((s * 2.45, 0.35, 0.12), (2.3, 1.0, 0.3), "PierreTaille", biseau=0.06, petite=False)
                        cadran(0, 12.9)
                    # Les arcatures sous le guet.
                    for i in range(8):
                        px = -d + 0.44 + (c - 0.88) * i / 7
                        kit.hexa([(px - 0.14, h - 0.9, 0), (px + 0.14, h - 0.9, 0), (px + 0.14, h - 0.7, 0.18), (px - 0.14, h - 0.7, 0.18),
                                  (px - 0.14, h, 0), (px + 0.14, h, 0), (px + 0.14, h, 0.6), (px - 0.14, h, 0.6)], "PierreTaille", petite=False)
                    if angle in (0, 180):
                        for s in (-1, 1):
                            kit.chainage(s * d, 0.0, h, s)
                # L'étage de guet : une galerie de bois ouverte.
                with kit.cadre(0, h, d + 0.55):
                    e = c + 1.1
                    m.bois((0, 0.12, 0), (e + 0.1, 0.3, 0.3))
                    m.bois((0, 3.5, 0), (e + 0.1, 0.3, 0.3))
                    m.bois((0, 1.15, 0), (e, 0.13, 0.16))
                    for i in range(6):
                        px = -e / 2 + 0.1 + (e - 0.2) * i / 5
                        m.bois((px, 1.8, 0), (0.24, 3.2, 0.24))
                        for s in (-1, 1):
                            if abs(px + s * 0.7) < e / 2:
                                kit.poutre((px, 2.65, 0), (px + s * 0.72, 3.36, 0), 0.14, 0.14, petite=False, haut=(0, 0, 1))
                    k = int(e / 0.26)
                    for i in range(k):
                        kit.boite((-e / 2 + e * (i + 0.5) / k, 0.62, 0.04), (e / k - 0.012, 0.95, 0.05), "Bois", petite=False, fil=(0, 1, 0))
        kit.boite((0, h + 0.1, 0), (c + 1.2, 0.2, c + 1.2), "Bois", petite=False)
        # La cloche et son mouton.
        m.bois((0, h + 3.2, 0), (0.3, 0.34, c + 1.0))
        with kit.cadre(0, h + 1.45, 0):
            o.tour_de_potier([(0.78, 0.0), (0.8, 0.08), (0.66, 0.24), (0.52, 0.6), (0.46, 1.0), (0.4, 1.22), (0.2, 1.34), (0.1, 1.38), (0.1, 1.6)],
                             "Bronze", cotes=28)
            kit.cylindre((0, -0.12, 0), (0, 0.6, 0), 0.1, 0.05, "Fer", cotes=8, petite=False)
        kit.REPERES.append(("Cloche", kit.REPERE @ Matrix.Translation((0, h + 2.2, 0))))
        fleche(0, h + 3.65, 0, (c + 1.3) / 2, 10.5)
        for sx in (-1, 1):
            for sz in (-1, 1):
                q = (c + 1.1) / 2 - 0.3
                kit.cylindre((sx * q, h + 3.6, sz * q), (sx * q, h + 4.9, sz * q), 0.62, 0.62, "Bois", cotes=8, petite=False, lisse=False)
                o.toit_conique(sx * q, h + 4.9, sz * q, 0.75, 2.6, evase=0.18, cotes=10, pointe=0.5)
        kit.solide((-d, -1, -d), (d, h, d))
    girouette(x, y + h + 3.65 + 10.5, z)


def cadran(x, y):
    """Un cadran solaire gravé (repère de mur)."""
    kit.cylindre((x, y, 0.0), (x, y, 0.1), 1.15, 1.15, "PierreTaille", cotes=32, petite=False)
    kit.cylindre((x, y, 0.1), (x, y, 0.13), 1.0, 1.0, "EnduitOcre", cotes=32, petite=False)
    for i in range(13):
        a = math.pi + math.pi * i / 12
        kit.poutre((x + 0.62 * math.cos(a), y + 0.62 * math.sin(a), 0.135), (x + 0.92 * math.cos(a), y + 0.92 * math.sin(a), 0.135), 0.05, 0.02,
                   "Fer", petite=False, haut=(0, 0, 1))
    kit.poutre((x, y + 0.1, 0.12), (x, y - 0.35, 0.55), 0.04, 0.04, "Laiton", petite=False)
    kit.poutre((x, y - 0.35, 0.55), (x, y - 0.4, 0.12), 0.03, 0.03, "Laiton", petite=False)


def fleche(x, y, z, demi, h, matiere="Ardoise"):
    """Un toit à quatre pans très pointu, évasé à la base, ardoise par ardoise."""
    n = int(h / 0.3)

    def profil(k):
        return demi * (1 - k) ** 1.05 + 0.7 * max(0.0, 1 - k / 0.2) ** 2, h * k
    kit.boite((x, y - 0.05, z), (2 * demi + 1.2, 0.1, 2 * demi + 1.2), "BoisSombre", petite=False, abri=1.0)
    for angle in (0, 90, 180, 270):
        with kit.cadre(x, y, z, ry=angle):
            graine = random.uniform(0, 100)
            for i in range(n):
                (r0, h0), (r1, h1) = profil(i / n), profil(min(1.0, (i + 1.45) / n))
                k = max(1, int(2 * r0 / 0.36))
                for j in range(k):
                    u0, u1 = -1 + 2 * (j + 0.02) / k, -1 + 2 * (j + 0.98) / k
                    if i % 2 and k > 1:
                        d = 0.5 / k
                        u0, u1 = max(-1, u0 - d), min(1, u1 - d if j < k - 1 else 1)
                    leve = 0.05 + random.uniform(0, 0.015)
                    dy = random.uniform(-0.015, 0.02)
                    p = [(u0 * r1, h1, r1), (u1 * r1, h1, r1), (u1 * (r0 + leve), h0 - dy, r0 + leve), (u0 * (r0 + leve), h0 - dy, r0 + leve),
                         (u1 * (r0 + leve), h0 - dy - 0.03, r0 + leve - 0.03), (u0 * (r0 + leve), h0 - dy - 0.03, r0 + leve - 0.03), (0, h0, 0)]
                    teinte = 0.5 + 0.3 * kit.bruit(u0 * r0 * 0.6 + graine, h0 * 0.5, graine, 2) + random.uniform(-0.2, 0.2)
                    kit.piece(p, [(0, 1, 2, 3), (2, 3, 5, 4)], matiere, Vector(p[0]) - Vector(p[3]), petite=False,
                              teinte=max(0.0, min(1.0, teinte)))
            for i in range(14):        # Les arêtiers de plomb.
                (r0, h0), (r1, h1) = profil(i / 14), profil((i + 1) / 14)
                kit.cylindre((r0 + 0.04, h0 + 0.02, r0 + 0.04), (r1 + 0.04, h1 + 0.02, r1 + 0.04), 0.07, 0.07, "Fer", cotes=6, bouts=False,
                             petite=False)


def girouette(x, y, z):
    kit.cylindre((x, y - 0.5, z), (x, y + 2.0, z), 0.09, 0.03, "Fer", cotes=8, petite=False)
    with kit.cadre(x, y, z):
        o.boule((0, 0, 0.25), (0.2, 0.2, 0.2), "Laiton", finesse=2)
        kit.boite((0.05, 1.45, 0), (1.3, 0.05, 0.03), "Fer", petite=False)
        kit.piece([(0.7, 1.45, 0.02), (0.45, 1.62, 0.02), (0.45, 1.28, 0.02), (0.7, 1.45, -0.02), (0.45, 1.62, -0.02), (0.45, 1.28, -0.02)],
                  [(0, 1, 2), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], "Laiton", petite=False)
        kit.boite((-0.5, 1.62, 0), (0.5, 0.34, 0.03), "Laiton", petite=False)


# --- Le moulin -------------------------------------------------------------------------

def moulin():
    """Le moulin à eau : un canal sort du mur de la terrasse, tombe sur la
    grande roue et traverse un bassin de pierre avant de filer sous terre."""
    x0, x1, z0, z1 = CANAL
    m.maison(x1 + 0.95, -18.2, -90, L=8.0, P=7.0, etages=1, faite="long", toit="Tuile", enduit="EnduitGris", volets="VoletVert", motif="epi",
             porte_x=2.7, cintre=True, avancee=0.0, lucarnes=1, planches=True, lierre_sur=(3,), fleuri=0.2)
    # Le quai entre le bassin et le moulin.
    kit.boite((x1 + 0.45, 0.02, (z0 + z1) / 2), (0.9, 0.16, z1 - z0), "Dalle", petite=False, biseau=0.03)
    # Les margelles du bassin, pierre par pierre.
    h = 0.62
    for (ax, az), (bx, bz) in (((x0, z1), (x1, z1)), ((x0, z0), (x0, z1)), ((x1, -14.6), (x1, z1))):
        L = math.hypot(bx - ax, bz - az)
        n = max(2, round(L / 0.85))
        for i in range(n):
            u = (i + 0.5) / n
            taille = (0.5, 0.17, L / n - 0.012) if ax == bx else (L / n - 0.012, 0.17, 0.5)
            corps = (0.4, h + 0.9, L / n) if ax == bx else (L / n, h + 0.9, 0.4)
            p = (ax + (bx - ax) * u, az + (bz - az) * u)
            kit.boite((p[0], (h - 0.9) / 2, p[1]), corps, "PierreMur", petite=False)
            kit.boite((p[0], h + 0.05, p[1]), taille, "PierreTaille", biseau=0.04, jeu=0.012, petite=False)
        kit.solide((min(ax, bx) - 0.22, -1, min(az, bz) - 0.22), (max(ax, bx) + 0.22, 1.3, max(az, bz) + 0.22))
    kit.solide((x0, -1, z0), (x1, 1.25, z1))
    kit.boite(((x0 + x1) / 2, -0.95, (z0 + z1) / 2), (x1 - x0, 0.1, z1 - z0), "Terreau", petite=False)
    with kit.rangement("EauCanal"):
        kit.grille(lambda u, v: (x0 + (x1 - x0) * u, -0.02, z0 + (z1 - z0) * v), 6, 16, "Eau")
    # La bouche du canal, dans le mur de la terrasse, et sa goulotte de bois.
    cx = 19.35
    with kit.cadre(cx, 0, Z_TERRASSE + 0.12):
        kit.boite((0, 3.55, 0.0), (1.3, 1.1, 0.5), "Noir", petite=False, abri=1.0)
        m.arc(0, 3.7, 0.62, 0.32, -0.2, 0.34, n=9)
        for s in (-1, 1):
            kit.boite((s * 0.78, 3.35, 0.06), (0.34, 0.8, 0.6), "PierreTaille", biseau=0.03, petite=False)
        for s in (-1, 1):
            kit.boite((s * 0.5, 3.42, 1.5), (0.08, 0.5, 3.0), "Bois", petite=False)
        kit.boite((0, 3.2, 1.5), (1.08, 0.08, 3.0), "Bois", petite=False)
        for zz in (0.9, 2.5):
            for s in (-1, 1):
                kit.poutre((s * 0.75, -0.8, zz), (s * 0.55, 3.15, zz), 0.15, 0.15, petite=False)
            m.bois((0, 3.08, zz), (1.5, 0.16, 0.16))
            kit.poutre((-0.7, 0.4, zz), (0.6, 2.6, zz), 0.1, 0.1, petite=False)
        with kit.rangement("EauGoulotte"):
            kit.grille(lambda u, v: (-0.46 + 0.92 * u, 3.5, 3.02 * v), 3, 8, "Eau")
    # La roue : un objet à part (`RoueDuMoulin`), que Godot fait tourner.
    roue_z, r = -20.3, 1.72
    axe = Vector((cx, 1.42, roue_z))
    with kit.rangement("RoueDuMoulin"):
        with kit.cadre():
            for s in (-0.48, 0.48):
                n = 24
                for i in range(n):
                    a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
                    kit.hexa([(s - 0.04, ra * math.cos(a), ra * math.sin(a)) for ra, a in ((r - 0.3, a0), (r, a0), (r, a1), (r - 0.3, a1))]
                             + [(s + 0.04, ra * math.cos(a), ra * math.sin(a)) for ra, a in ((r - 0.3, a0), (r, a0), (r, a1), (r - 0.3, a1))],
                             "Bois")
                for i in range(4):
                    a = math.pi * i / 4
                    kit.poutre((s, -(r - 0.15) * math.cos(a), -(r - 0.15) * math.sin(a)), (s, (r - 0.15) * math.cos(a), (r - 0.15) * math.sin(a)),
                               0.1, 0.13, "BoisSombre", haut=(1, 0, 0))
            for i in range(20):
                a = math.tau * i / 20
                p0 = Vector((0, (r - 0.32) * math.cos(a), (r - 0.32) * math.sin(a)))
                p1 = Vector((0, (r - 0.02) * math.cos(a - 0.14), (r - 0.02) * math.sin(a - 0.14)))
                d = Vector((0, -math.sin(a), math.cos(a))) * 0.022
                kit.hexa([(sx * 0.46, *(p + e).yz) for e in (-d, d) for sx, p in ((-1, p0), (1, p0), (1, p1), (-1, p1))], "Bois")
            kit.cylindre((-1.1, 0, 0), (2.4, 0, 0), 0.15, 0.15, "BoisSombre", cotes=12)
            for s in (-0.62, 0.62):
                kit.cylindre((s - 0.04, 0, 0), (s + 0.04, 0, 0), 0.19, 0.19, "Fer", cotes=12)
    kit.REPERES.append(("AxeDeLaRoue", Matrix.Translation(axe)))
    kit.boite((x0 + 0.95, 0.35, roue_z), (0.5, 1.75, 0.6), "PierreTaille", biseau=0.04, petite=False)
    kit.boite((x1 + 0.35, 0.6, roue_z), (0.6, 1.3, 0.7), "PierreTaille", biseau=0.04, petite=False)
    kit.REPERES.append(("ChuteDuMoulin", Matrix.Translation((cx, 3.5, Z_TERRASSE + 3.15))))
    # Des sacs de farine et des meules devant la porte.
    for i, (sx, sz) in enumerate(((21.3, -14.0), (21.9, -13.6), (22.6, -13.9))):
        with kit.cadre(sx, 0, sz):
            o.boule((0, 0, 0.32), (0.29, 0.25, 0.35), "Toile", finesse=2, bosses=0.05)
            o.t((0, 0, 0.6), (0, 0, 0.74), 0.1, 0.06, "Toile", cotes=8)
    kit.solide((20.9, 0, -14.3), (23.0, 0.9, -13.2))
    with kit.cadre(24.4, 0.62, -13.95, rx=-14):
        kit.cylindre((0, 0, 0), (0, 0, 0.24), 0.62, 0.62, "PierreTaille", cotes=26, petite=False)
        kit.cylindre((0, 0, 0.2), (0, 0, 0.245), 0.12, 0.12, "Noir", cotes=10)


# --- La halle -----------------------------------------------------------------------------

def halle(x, z, rue, L=9.0, P=6.0, y=0.0):
    """Une vieille halle ouverte : de gros poteaux sur des dés de pierre, une
    charpente apparente, un grand toit de tuiles."""
    with kit.cadre(x, y, z, ry=rue):
        n = 4
        for i in range(n):
            px = -L / 2 + 0.3 + (L - 0.6) * i / (n - 1)
            for s in (-1, 1):
                pz = s * (P / 2 - 0.3)
                kit.boite((px, 0.25, pz), (0.62, 0.55, 0.62), "PierreTaille", biseau=0.06, petite=False)
                m.bois((px, 1.75, pz), (0.3, 2.6, 0.3))
                for d in (-1, 1):
                    if abs(px + d * 0.9) < L / 2:
                        kit.poutre((px, 2.1, pz), (px + d * 0.9, 2.95, pz), 0.16, 0.16, petite=False)
                kit.poutre((px, 2.1, pz), (px, 2.95, pz - s * 0.9), 0.16, 0.16, petite=False)
                kit.solide((px - 0.3, 0, pz - 0.3), (px + 0.3, 3, pz + 0.3))
            m.bois((px, 3.05, 0), (0.28, 0.3, P + 0.3))
            m.bois((px, 4.2, 0), (0.2, 2.2, 0.2))
        for s in (-1, 1):
            m.bois((0, 3.1, s * (P / 2 - 0.3)), (L + 0.3, 0.3, 0.3))
        H = o.toit(L, P, 3.25, 47, matiere="Tuile", debord=0.7, bout=0.6, fleche=0.18)
        for angle, dx in ((90, L / 2), (-90, -L / 2)):
            with kit.cadre(dx, 0, 0, ry=angle):
                kit.pignon(P, 3.25, H)
        kit.solide((-L / 2, 3.3, -P / 2), (L / 2, 6, P / 2))


# --- La place des portails -------------------------------------------------------------

RAYON_PLACE = 7.0


def place_des_portails():
    """Un grand cercle de dalles gravées, des pierres levées tout autour, et
    au milieu une arche vide : c'est là que s'ouvrent les voyages. Mesures à
    garder : la séquence du portail et les essais comptent dessus."""
    o.placer()
    o.t((0, 0, -0.1), (0, 0, 0.07), 1.6, 1.6, "Dalle", cotes=40)
    for r1, r2, nombre in ((1.64, 2.9, 10), (2.93, 4.55, 16), (4.58, 5.5, 26), (5.53, RAYON_PLACE, 28)):
        for i in range(nombre):
            a1 = (i + 0.5 * (nombre % 4 == 0)) * math.tau / nombre + 0.03 / r2
            a2 = a1 + math.tau / nombre - 0.06 / r2
            o.secteur(r1, r2, a1, a2, -0.1, 0.066 + random.uniform(-0.008, 0.008), "Dalle", segments=4,
                      teinte=random.uniform(0.25, 0.75))
    for i in range(32):
        a1, a2 = i * math.tau / 32 + 0.006, (i + 1) * math.tau / 32 - 0.006
        o.secteur(RAYON_PLACE + 0.04, RAYON_PLACE + 0.5, a1, a2, -0.1, 0.105 + random.uniform(-0.006, 0.006), "PierreTaille", segments=2,
                  teinte=random.uniform(0.3, 0.7))
    # Les gravures : des cercles de laiton, une étoile à seize branches, des signes anciens.
    for rayon, large, matiere in ((2.6, 0.03, "Laiton"), (4.72, 0.025, "Gravure"), (5.36, 0.025, "Gravure"), (6.72, 0.035, "Laiton")):
        o.secteur(rayon - large, rayon + large, 0, math.tau, 0.05, 0.08, matiere, segments=110)
    for i in range(16):
        a = i * math.tau / 16
        loin = 2.52 if i % 2 == 0 else 1.35
        pointe = [(loin, 0), (0.42, 0.2), (0.42, -0.2)]
        points = [o.g((r * math.cos(a) - k * math.sin(a), r * math.sin(a) + k * math.cos(a), 0.0785)) for r, k in pointe]
        kit.piece(points + [o.g((math.cos(a), math.sin(a), -1.0))], [(0, 1, 2)], "Laiton" if i % 4 == 0 else "Gravure", petite=False)
    for i in range(36):
        a, r = i * math.tau / 36, 5.04
        for _ in range(random.randint(2, 4)):          # Un signe : quelques traits.
            angle = math.degrees(a) + random.choice((0, 45, 90, -45))
            dx, dy = random.uniform(-0.11, 0.11), random.uniform(-0.11, 0.11)
            o.b((math.cos(a) * r + dx, math.sin(a) * r + dy, 0.078), (random.uniform(0.14, 0.32), 0.032, 0.008), "Gravure",
                tourne=(0, 0, angle), biseau=0.0)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        pierre_levee(math.cos(a) * 8.9, math.sin(a) * 8.9, math.degrees(a) + 90)
    arche_des_voyages()


def cercle_des_autels(x, z, vers=-135.0):
    """Le petit cercle de dalles où Godot pose les autels des fruits (voir
    `autels_des_fruits.gd` : rayon 3,4 m), fermé derrière par un muret, son
    banc de fleurs et deux pierres levées. `vers` : le côté ouvert, en degrés
    dans le plan de Blender."""
    o.placer()
    y, dos = -z, math.radians(vers + 180.0)
    o.t((x, y, -0.1), (x, y, 0.045), 0.8, 0.8, "Dalle", cotes=28)
    for r1, r2, nombre in ((0.84, 2.0, 8), (2.04, 3.0, 13), (3.03, 3.95, 17)):
        for i in range(nombre):
            a1 = i * math.tau / nombre + r1 + 0.025 / r2
            o.secteur(r1, r2, a1, a1 + math.tau / nombre - 0.05 / r2, -0.1, 0.04 + random.uniform(-0.007, 0.007), "Dalle", segments=3, cx=x,
                      cy=y, teinte=random.uniform(0.2, 0.8))
    for r, matiere in ((1.42, "Laiton"), (2.52, "Gravure")):
        o.secteur(r - 0.02, r + 0.02, 0, math.tau, 0.02, 0.052, matiere, segments=64, cx=x, cy=y)
    demi, n = math.radians(98.0), 17
    for i in range(n):
        a1, a2 = dos - demi + 2 * demi * i / n + 0.004, dos - demi + 2 * demi * (i + 1) / n - 0.004
        o.secteur(4.0, 4.32, a1, a2, -0.1, 0.4 + random.uniform(-0.01, 0.01), "PierreTaille", segments=1, cx=x, cy=y,
                  teinte=random.uniform(0.25, 0.75))
        if i % 2 == 0:
            o.secteur(3.96, 4.38, a1, dos - demi + 2 * demi * min(i + 2, n) / n - 0.004, 0.4, 0.5, "PierreTaille", segments=2, cx=x, cy=y,
                      teinte=random.uniform(0.3, 0.7))
        milieu = (a1 + a2) / 2
        px, py = x + 4.16 * math.cos(milieu), y + 4.16 * math.sin(milieu)
        o.solide((px, py, 0.25), (0.45, 0.85, 0.5), math.degrees(milieu))
        o.massif(x + 4.72 * math.cos(milieu), 0.0, -(y + 4.72 * math.sin(milieu)), 0.8, 0.7, h=0.62, fleurs=0.65, densite=8)
    for cote in (-1, 1):
        a = dos + cote * (demi + 0.16)
        pierre_levee(x + 4.35 * math.cos(a), y + 4.35 * math.sin(a), math.degrees(a) + 90)
    o.placer()


def pierre_levee(x, y, angle):
    """Une haute pierre gravée, moussue, sur son socle (Blender)."""
    h = random.uniform(2.7, 3.7)
    o.placer(x, y, angle)
    o.b((0, 0, 0.02), (1.7, 1.3, 0.3), "PierreTaille", biseau=0.05)
    o.b((0, 0, 0.24), (1.4, 1.0, 0.22), "PierreTaille", biseau=0.05)
    graine, penche = random.uniform(0, 100), random.uniform(-0.12, 0.12)
    cotes, rangs = 14, 12
    points = []
    for j in range(rangs + 1):
        v = j / rangs
        large = 0.6 * (1 - 0.34 * v ** 1.5) * (1.0 if v < 0.9 else 1 - (v - 0.9) * 4.5)
        epais = 0.36 * (1 - 0.3 * v) * (1.0 if v < 0.9 else 1 - (v - 0.9) * 4.5)
        for i in range(cotes):
            a = math.tau * i / cotes
            ca, sa = math.cos(a), math.sin(a)
            k = (abs(ca) ** 3.4 + abs(sa) ** 3.4) ** (-1 / 3.4)       # Un rectangle aux coins ronds.
            k *= 1 + 0.09 * kit.bruit(ca * 1.2 + graine, v * h * 1.1, sa * 1.2, 3)
            points.append(o.g((ca * k * large + penche * v, sa * k * epais, 0.3 + v * (h - 0.3) + 0.1 * ca * (v > 0.95))))
    faces = [(j * cotes + i, j * cotes + (i + 1) % cotes, (j + 1) * cotes + (i + 1) % cotes, (j + 1) * cotes + i)
             for j in range(rangs) for i in range(cotes)] + [tuple(rangs * cotes + i for i in range(cotes))]
    kit.piece(points, faces, "PierreLevee", (0, 1, 0), lisse=True, petite=False)
    # Des signes gravés sur la face qui regarde le centre, et un cercle de laiton.
    zc = h * 0.66
    for k in range(14):
        a0, a1 = math.tau * k / 14, math.tau * (k + 1) / 14
        dx = penche * zc / h
        kit.poutre(o.g((dx + 0.2 * math.cos(a0), 0.3, zc + 0.2 * math.sin(a0))), o.g((dx + 0.2 * math.cos(a1), 0.3, zc + 0.2 * math.sin(a1))),
                   0.035, 0.06, "Laiton", petite=False, haut=(0, 0, 1))
    for k in range(4):
        o.b((random.uniform(-0.1, 0.1), 0.325, zc - 0.45 - k * 0.27), (random.uniform(0.2, 0.36), 0.04, 0.045), "Gravure",
            tourne=(0, random.choice((0, 35, -35, 90)), 0), biseau=0.0)
    o.solide((0, 0, h / 2), (1.15, 0.75, h))
    for _ in range(3):
        o.touffe(random.uniform(-0.9, 0.9), 0.0, random.choice((-1, 1)) * random.uniform(0.6, 0.85), random.uniform(0.6, 1.0))


def arche_des_voyages():
    """La grande arche de pierre, seule au milieu de la place, qui ne mène
    nulle part. Elle regarde le sud (la porte du village)."""
    ecart, naissance, rayon = 3.35, 5.44, 2.73
    for s in (-1, 1):
        x = s * ecart
        for y, h, l, p in ((0.16, 0.36, 1.95, 2.05), (0.44, 0.22, 1.72, 1.82), (0.62, 0.16, 1.56, 1.66)):
            kit.boite((x, y, 0), (l, h, p), "PierreTaille", biseau=0.05, jeu=0.008, petite=False)
        y, k = 0.7, 0
        while y < 4.99:                    # Le pilier, assise par assise.
            h = min(random.uniform(0.42, 0.56), 5.0 - y)
            if 5.0 - y - h < 0.2:
                h = 5.0 - y
            coupe = (0.42, 0.58)[k % 2]
            for a, c in ((-0.6, -0.6 + 1.2 * coupe), (-0.6 + 1.2 * coupe, 0.6)):
                kit.boite((x + (a + c) / 2, y + h / 2, 0), (c - a - 0.012, h - 0.014, 1.28), "PierreTaille", biseau=0.03, jeu=0.007, petite=False)
            y += h
            k += 1
        for dz in (-0.66, 0.66):           # Des colonnettes engagées, devant et derrière.
            for dx in (-0.36, 0.36):
                kit.cylindre((x + dx, 0.7, dz), (x + dx, 0.88, dz), 0.17, 0.13, "PierreTaille", cotes=14, petite=False)
                kit.cylindre((x + dx, 0.88, dz), (x + dx, 4.7, dz), 0.105, 0.1, "PierreTaille", cotes=14, bouts=False, petite=False)
                kit.cylindre((x + dx, 2.72, dz), (x + dx, 2.84, dz), 0.135, 0.135, "Laiton", cotes=14, petite=False)
                kit.cylindre((x + dx, 4.7, dz), (x + dx, 5.0, dz), 0.11, 0.2, "PierreTaille", cotes=14, petite=False)
        for y, h, l, p in ((5.07, 0.14, 1.5, 1.72), (5.22, 0.17, 1.66, 1.88), (5.36, 0.12, 1.5, 1.72)):
            kit.boite((x, y, 0), (l, h, p), "PierreTaille", biseau=0.04, petite=False)
        for dz in (-1, 1):                 # Des signes gravés, devant, derrière et dedans.
            for k in range(6):
                kit.boite((x, 1.35 + k * 0.52, dz * 0.645), (random.uniform(0.16, 0.34), 0.05, 0.02), "Gravure",
                          rz=random.choice((0, 40, -40, 90)), petite=False)
        for k in range(6):
            kit.boite((x - s * 0.605, 1.35 + k * 0.58, 0), (0.02, 0.05, random.uniform(0.3, 0.55)), "Gravure", rx=random.choice((0, 40, -40)),
                      petite=False)
        kit.solide((x - 0.75, 0, -0.8), (x + 0.75, 7.0, 0.8))
    # La voûte : deux rouleaux de claveaux, le second en retrait, et un cordon.
    m.arc(0, naissance, rayon, 0.66, -0.64, 0.64, n=17)
    m.arc(0, naissance, rayon + 0.68, 0.46, -0.5, 0.5, n=25)
    for z in (-0.66, 0.64):
        m.arc(0, naissance, rayon + 0.3, 0.07, z, z + 0.03, "Laiton", n=41)
    # La clef, et l'œil de l'arche.
    haut = naissance + rayon
    kit.hexa([(-0.3, haut - 0.12, -0.74), (0.3, haut - 0.12, -0.74), (0.3, haut - 0.12, 0.74), (-0.3, haut - 0.12, 0.74),
              (-0.46, haut + 1.35, -0.74), (0.46, haut + 1.35, -0.74), (0.46, haut + 1.35, 0.74), (-0.46, haut + 1.35, 0.74)], "PierreTaille",
             petite=False)
    for z in (-1, 1):
        kit.cylindre((0, haut + 0.62, z * 0.73), (0, haut + 0.62, z * 0.78), 0.27, 0.27, "Laiton", cotes=24, petite=False)
        kit.cylindre((0, haut + 0.62, z * 0.77), (0, haut + 0.62, z * 0.795), 0.19, 0.19, "Gravure", cotes=24, petite=False)
        kit.cylindre((0, haut + 0.62, z * 0.78), (0, haut + 0.62, z * 0.81), 0.07, 0.07, "Laiton", cotes=16, petite=False)
    kit.boite((0, haut + 1.42, 0), (1.2, 0.15, 1.7), "PierreTaille", biseau=0.04, petite=False)
    # Le temps a passé : du lierre sur un pilier et une épaule.
    with kit.cadre(-ecart, 0, 0.7):
        o.lierre(-0.75, 0.75, 0.1, 5.6, z=0.05, densite=30, creux=0.6)
    with kit.cadre(-ecart - 0.66, 0, 0, ry=-90):
        o.lierre(-0.7, 0.7, 0.1, 6.0, z=0.03, densite=30, creux=0.4)


# --- Le petit mobilier ----------------------------------------------------------------------

def lampadaire(x, z, vers=0.0, y=0.0):
    """Un poteau de bois à potence sur un dé de pierre, sa lanterne de fer."""
    with kit.cadre(x, y, z, ry=vers + random.uniform(-5, 5), rz=random.uniform(-1.2, 1.2)):
        haut = 3.35
        m.bois((0, haut / 2, 0), (0.17, haut, 0.17))
        kit.boite((0, 0.2, 0), (0.44, 0.46, 0.44), "PierreTaille", biseau=0.05, jeu=0.02, petite=False)
        m.bois((0, haut - 0.22, 0.36), (0.11, 0.12, 0.95))
        kit.poutre((0, haut - 0.85, 0.06), (0, haut - 0.28, 0.55), 0.08, 0.08, petite=False)
        kit.cylindre((0, haut, 0), (0, haut + 0.14, 0), 0.13, 0.02, "BoisSombre", cotes=4, petite=False)
        kit.cylindre((0, haut - 0.28, 0.72), (0, haut - 0.42, 0.72), 0.012, 0.012, "Fer", cotes=4, petite=False)
        kit.lanterne(0, haut - 0.82, 0.72, "A")
        kit.solide((-0.16, 0, -0.16), (0.16, haut, 0.16))


def banc_rond(x, y, z, r=1.7):
    """Un banc de bois qui fait le tour d'un arbre."""
    with kit.cadre(x, y, z):
        n = 10
        for i in range(n):
            with kit.cadre(0, 0, 0, ry=360.0 * i / n):
                for k, dz in enumerate((-0.16, 0.0, 0.16)):
                    rr = r + dz
                    kit.boite((0, 0.47, rr), (2 * rr * math.tan(math.pi / n) - 0.02, 0.05, 0.145), "Bois", biseau=0.01, petite=False)
                kit.boite((0, 0.22, r), (0.12, 0.44, 0.34), "PierreTaille", biseau=0.03, petite=False)
        kit.solide((-r * 0.85, 0, -r * 0.85), (r * 0.85, 0.5, r * 0.85))
        kit.solide((-r * 0.6, 0, -r - 0.2), (r * 0.6, 0.5, r + 0.2))
        kit.solide((-r - 0.2, 0, -r * 0.6), (r + 0.2, 0.5, r * 0.6))


def banc(x, z, rue, y=0.0):
    with kit.cadre(x, y, z, ry=rue):
        for dz in (-0.14, 0.02, 0.18):
            kit.boite((0, 0.46, dz), (1.7, 0.05, 0.145), "Bois", biseau=0.01, petite=False)
        for s in (-1, 1):
            kit.boite((s * 0.62, 0.22, 0.02), (0.14, 0.44, 0.42), "PierreTaille", biseau=0.03, petite=False)
        kit.solide((-0.85, 0, -0.22), (0.85, 0.5, 0.26))


def four(x, z, rue):
    """Le four à pain du village : une voûte de pierre sous un petit toit, sa
    pelle, son bois, des miches qui refroidissent."""
    with kit.cadre(x, 0, z, ry=rue):
        kit.boite((0, 0.45, -0.9), (2.7, 0.9, 2.3), "PierreMaison", petite=False, biseau=0.04)
        kit.boite((0, 0.94, -0.8), (2.95, 0.12, 2.6), "PierreTaille", petite=False, biseau=0.03)
        kit.caillou((0, 1.0, -1.0), (1.22, 1.05, 1.15), "EnduitOcre", bosses=0.03, finesse=3, lisse=True, petite=False, teinte=0.5)
        m.arc(0, 1.05, 0.38, 0.26, -0.2, 0.28, n=9)
        kit.boite((0, 1.22, 0.14), (0.74, 0.44, 0.1), "Noir", petite=False, abri=1.0)
        kit.boite((0, 1.08, 0.2), (0.46, 0.06, 0.06), "Feu", petite=False, abri=1.0)
        kit.cheminee(0.0, -1.75, 0.9, 4.2, l=0.7, sorte=None)
        m.cheminee_qui_fume(kit.REPERE @ Vector((0, 4.8, -1.75)))
        for sx in (-1, 1):
            for pz in (0.75, -2.2):
                m.bois((sx * 1.6, 1.2, pz), (0.16, 2.4, 0.16))
            kit.poutre((sx * 1.6, 1.8, 0.75), (sx * 1.1, 2.35, 0.75), 0.1, 0.1, petite=False)
        with kit.cadre(0, 0, -0.72):
            H = o.toit(3.4, 3.1, 2.4, 40, matiere="Tuile", debord=0.35, bout=0.25, fleche=0.05)
        for angle, dx in ((90, 1.7), (-90, -1.7)):
            with kit.cadre(dx, 0, -0.72, ry=angle):
                kit.pignon(3.1, 2.4, H)
        kit.poutre((1.95, 0.02, 0.5), (1.75, 2.1, 0.75), 0.04, 0.04, "BoisClair")
        kit.boite((1.75, 2.15, 0.76), (0.3, 0.42, 0.03), "BoisClair", biseau=0.01)
        kit.boite((-2.6, 0.72, -0.4), (0.8, 0.07, 1.9), "BoisClair", biseau=0.01, petite=False)
        for dz in (-1.2, 0.4):
            kit.boite((-2.6, 0.35, dz), (0.6, 0.7, 0.08), "BoisSombre", petite=False)
        for i in range(10):
            kit.caillou((-2.75 + 0.32 * (i % 2), 0.83, -1.15 + 0.34 * (i // 2)), (0.13, 0.08, 0.11), "Pain", bosses=0.05, finesse=1, lisse=True)
        kit.solide((-1.7, 0, -2.4), (1.7, 2.4, 0.4))
        kit.solide((-3.0, 0, -1.4), (-2.2, 0.9, 0.6))


def tas_de_bois(x, z, rue, L=2.0, h=1.1, y=0.0):
    """Des bûches rangées contre un mur."""
    with kit.cadre(x, y, z, ry=rue):
        yy = 0.09
        k = 0
        while yy < h:
            px = -L / 2 + 0.1 + 0.08 * (k % 2)
            while px < L / 2 - 0.08:
                r = random.uniform(0.07, 0.1)
                bout = Vector((px + random.uniform(-0.02, 0.02), yy, 0.24 + random.uniform(-0.03, 0.05)))
                kit.cylindre((px, yy, -0.24), bout, r, r, "BoisGris", cotes=7, lisse=False, petite=True, bouts=False)
                kit.cylindre(bout - Vector((0, 0, 0.01)), bout, r * 0.96, r * 0.94, "BoisClair", cotes=7, petite=True)      # La coupe.
                px += 0.18
            yy += 0.155
            k += 1
        for s in (-1, 1):
            m.bois((s * (L / 2 + 0.05), h / 2 + 0.1, 0), (0.1, h + 0.2, 0.12))
        kit.solide((-L / 2, 0, -0.25), (L / 2, h, 0.25))


def fanions(a, c, ventre=0.55, pas=0.55):
    """Une guirlande de fanions de toile, tendue en travers d'une rue."""
    points = o.corde(a, c, ventre, 0.012, n=18)
    couleurs = ("TissuRouge", "TissuCreme", "TissuOcre", "TissuBleu")
    a, c = Vector(a), Vector(c)
    n = int((c - a).length / pas)
    d = (c - a).normalized() * 0.16
    for i in range(1, n):
        u = i / n * (len(points) - 1)
        k = min(int(u), len(points) - 2)
        p = points[k].lerp(points[k + 1], u - k)
        q = [p - d, p + d, p + Vector((0, -0.42, 0)) + d * 0.08, p + Vector((0, -0.42, 0)) - d * 0.08]
        o.toile([(v.x, -v.z, v.y) for v in q], couleurs[i % 4], lambda u, v, p: 0.15 + 0.7 * v, colonnes=1, lignes=3)
