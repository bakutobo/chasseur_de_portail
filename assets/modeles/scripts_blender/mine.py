# mine.py : l'intérieur de la mine de Brumefer, cinq lieux qui s'enfoncent.
#
# Ambiance : roche taillée à la pioche, étais de bois, rails, fer rouillé.
# Lumière chaude des lanternes ; le violet est réservé aux cristaux du Néant.
#
# Pour refaire le fichier (depuis le dossier du jeu) :
#   "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --factory-startup --python assets/modeles/scripts_blender/mine.py
#
# Il en sort assets/modeles/decor/mine/mine.glb, qui contient, pour chaque LIEU
# (Entree, Puits, Galerie, Veine, Fonderie) :
#   - Roche_<Lieu>    les parois et les voûtes ;
#   - Sol_<Lieu>      ce sur quoi on marche ;
#   - Gros_<Lieu>     les grosses pièces (étais, passerelles, machines) ;
#   - Details_<Lieu>  les petites pièces (sans ombre, cachées de loin) ;
#   - des repères vides, le nom du lieu d'abord : Puits_LanterneA_01,
#     Veine_Cristal_03, Fonderie_Brasero_02...
# et Collisions-colonly : les volumes solides, invisibles. Ce sont EXACTEMENT
# ceux de la maquette grise (`BlocsGris`), plus les objets posés.
# et Pilier1_Fonderie à Pilier4_Fonderie, que le boss peut casser. Il en sort
# aussi pilier_casse.glb, le même pilier en morceaux.
# Rangé par lieu, le décor peut être montré lieu par lieu (voir
# `ambiance_mine.gd`) : depuis l'entrée, on ne dessine pas la fonderie.
#
# La boîte à outils (boite, poutre, wagonnet, lanterne...) est celle de
# `brumefer.py` : on lit ce fichier jusqu'à l'endroit où il commence à bâtir la
# ville. Coordonnées GODOT partout : y vers le haut, on descend vers -z.
#
# LES COULEURS DES SOMMETS servent au shader `matiere_mine.gdshader` :
#   rouge = humidité, vert = la teinte propre à la pièce, bleu = les filons du
#   Néant (la roche se veine de violet autour des cristaux).

import math
import os
import random
import types

import bpy
import bmesh
from mathutils import Matrix, Vector, noise

ICI = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(ICI, "brumefer.py"), encoding="utf-8") as fichier:
    _source = fichier.read().split("\nbpy.ops.wm.read_factory_settings")[0]
B = types.ModuleType("boite_a_outils")
B.__file__ = os.path.join(ICI, "brumefer.py")
exec(compile(_source, B.__file__, "exec"), B.__dict__)

DOSSIER_SORTIE = os.path.join(os.path.dirname(ICI), "decor", "mine")
cadre, rangement, bruit, lisse01 = B.cadre, B.rangement, B.bruit, B.lisse01
boite, hexa, poutre, cylindre, caillou = B.boite, B.hexa, B.poutre, B.cylindre, B.caillou
solide, solide_hexa = B.solide, B.solide_hexa
tas, pioche, pelle, rails, wagonnet = B.tas, B.pioche, B.pelle, B.rails, B.wagonnet

# --- Le plan : les mesures de la maquette (voir mine.gd) -----------------------
PUITS, VIDE, Z_PUITS, FOND_DU_PUITS = 16.0, 11.5, -46.0, -34.0
FONDERIE = Vector((24, -27, -182))
PILIERS = ((-1, -1), (-1, 1), (1, -1), (1, 1))     # x, z : le coin de chaque pilier.
EPAISSEUR_RAMPE, EPAISSEUR_MUR = 0.5, 1.0

LIEU = "Entree"
FILONS = []          # (point, rayon) : autour, la roche se veine de violet

B.MATIERES.update({
    "RocheMine": (0.1, 0.1, 0.11), "SolMine": (0.12, 0.11, 0.1), "Houille": (0.02, 0.02, 0.022),
    "Brique": (0.16, 0.1, 0.08), "Fonte": (1.0, 0.4, 0.1), "Jour": (0.6, 0.7, 0.9), "Planche": (0.15, 0.12, 0.09),
})
B.neige_sur = lambda *a, **k: None      # Il ne neige pas dans la montagne.

_piece = B.piece


def piece(points, faces, matiere, *a, petite=None, **k):
    """Range la pièce dans son lieu, avec les grosses ou les petites."""
    if B.GENRE is not None:
        _piece(points, faces, matiere, *a, petite=petite, **k)
        return
    m = [B.REPERE @ Vector(p) for p in points]
    if petite is None:
        petite = max(max(p[i] for p in m) - min(p[i] for p in m) for i in range(3)) < 0.95
    B.GENRE = ("Details_" if petite else "Gros_") + LIEU
    _piece(points, faces, matiere, *a, petite=petite, **k)
    B.GENRE = None


B.piece = piece


def marqueur(nom, x, y, z, ry=0.0):
    _marqueur(LIEU + "_" + nom, x, y, z, ry)


_marqueur = B.marqueur
B.marqueur = marqueur


def lieu(nom):
    global LIEU
    LIEU = nom


# --- Les volumes solides de la maquette ------------------------------------------

def rampe_solide(a, b, largeur):
    a, b = Vector(a), Vector(b)
    avant = (b - a).normalized()
    cote = Vector((0, 1, 0)).cross(avant).normalized() * largeur / 2
    bas = avant.cross(cote).normalized() * EPAISSEUR_RAMPE
    solide_hexa([a - cote - bas, a + cote - bas, b + cote - bas, b - cote - bas, a - cote, a + cote, b + cote, b - cote])


def mur_solide(mini, maxi, trous=()):
    axe = 0 if maxi[0] - mini[0] >= maxi[2] - mini[2] else 2

    def morceau(d, f, y0, y1):
        if f - d < 0.01 or y1 - y0 < 0.01:
            return
        a, b = list(mini), list(maxi)
        a[axe], b[axe], a[1], b[1] = d, f, y0, y1
        solide(a, b)
    debut = mini[axe]
    for d, f, y0, y1 in trous:
        morceau(debut, d, mini[1], maxi[1])
        morceau(d, f, mini[1], y0)
        morceau(d, f, y1, maxi[1])
        debut = f
    morceau(debut, maxi[axe], mini[1], maxi[1])


def salle_solide(a, b, trous):
    e = EPAISSEUR_MUR
    solide((a[0] - e, a[1] - e, a[2] - e), (b[0] + e, a[1], b[2] + e))
    solide((a[0] - e, b[1], a[2] - e), (b[0] + e, b[1] + e, b[2] + e))
    mur_solide((a[0] - e, a[1], a[2] - e), (b[0] + e, b[1], a[2]), trous.get("nord", ()))
    mur_solide((a[0] - e, a[1], b[2]), (b[0] + e, b[1], b[2] + e), trous.get("sud", ()))
    mur_solide((a[0] - e, a[1], a[2]), (a[0], b[1], b[2]), trous.get("ouest", ()))
    mur_solide((b[0], a[1], a[2]), (b[0] + e, b[1], b[2]), trous.get("est", ()))


def couloir_solide(a, b, largeur, hauteur):
    e = EPAISSEUR_MUR
    a, b = Vector(a), Vector(b)
    rampe_solide(a, b, largeur + 2 * e)
    haut = Vector((0, hauteur + EPAISSEUR_RAMPE, 0))
    rampe_solide(a + haut, b + haut, largeur + 2 * e)
    plat = Vector((b.x - a.x, 0, b.z - a.z)).normalized()
    cote = Vector((0, 1, 0)).cross(plat)
    y0, y1 = min(a.y, b.y) - e, max(a.y, b.y) + hauteur + e
    for s in (-1, 1):
        p, q = cote * s * largeur / 2, cote * s * (largeur / 2 + e)
        solide_hexa([Vector((v.x, y, v.z)) for y in (y0, y1) for v in (a + p, b + p, b + q, a + q)])


def garde_corps_solide(a, b):
    a, b = Vector(a), Vector(b)
    avant = (b - a).normalized()
    cote = Vector((0, 1, 0)).cross(avant).normalized() * 0.15
    haut = avant.cross(cote).normalized() * 1.2
    solide_hexa([a - cote, a + cote, b + cote, b - cote, a - cote + haut, a + cote + haut, b + cote + haut, b - cote + haut])


# --- La roche ----------------------------------------------------------------------

def filon(p, intense=0.0):
    """À quel point la roche est veinée de violet en ce point (0 à 1)."""
    v = intense
    for centre, rayon in FILONS:
        d = (p - centre).length / rayon
        if d < 1.0:
            v = max(v, (1.0 - d) ** 0.7)
    return v


def creux(p, m, libre):
    """De combien la paroi recule (+) ou avance (-) en ce point. `m` : la hauteur
    au-dessus du sol. En bas elle reste contre le mur invisible ; plus haut, là
    où personne ne peut la toucher, elle est libre."""
    gros = bruit(p.x * 0.17, p.y * 0.2, p.z * 0.17, 3)
    # Les coups de pioche : des facettes, des bancs qui avancent.
    banc = (p.y * 0.55 + 0.8 * bruit(p.x * 0.12, 7, p.z * 0.12, 2)) % 1.0
    marche = lisse01(0.0, 0.75, banc) * (1 - lisse01(0.8, 1.0, banc))
    fin = bruit(p.x * 0.75, p.y * 0.8, p.z * 0.75, 3)
    bas = max(-0.05, min(0.42, 0.14 + 0.18 * marche + 0.16 * fin + 0.12 * gros))
    haut = libre * (0.9 * gros + 0.45 * marche - 0.2) + 0.3 * fin
    t = lisse01(1.9, 3.6, m)
    return bas * (1 - t) + haut * t


def couleur_de_roche(p, humide=0.0, intense=0.0):
    eau = max(0.0, min(1.0, humide + 0.5 * bruit(p.x * 0.2, p.y * 0.07, p.z * 0.2, 3)))
    return (eau, 0.5, filon(p, intense))


def coque(a, b, trous, arrondi=1.6, libre=0.9, pas=0.62, matiere="RocheMine", humide=0.25, dome=1.0, y_bas=None):
    """Les quatre parois et la voûte d'une salle, d'un seul tenant. `a`, `b` : les
    coins de l'intérieur. `trous` : comme pour `salle_solide`. `arrondi` : le
    rayon de l'angle entre les murs et la voûte."""
    y0, y1 = a[1], b[1]
    cotes = [("sud", (a[0], b[2]), (b[0], b[2]), (0, 1)), ("est", (b[0], b[2]), (b[0], a[2]), (1, 0)),
             ("nord", (b[0], a[2]), (a[0], a[2]), (0, -1)), ("ouest", (a[0], a[2]), (a[0], b[2]), (-1, 0))]
    stations = []        # (x, z, normale, nom du mur, abscisse le long du mur)
    for nom, (xa, za), (xb, zb), n in cotes:
        axe = 0 if xa != xb else 1
        debut, fin = (xa, xb) if axe == 0 else (za, zb)
        points = {debut}
        coupes = sorted({c for t in trous.get(nom, ()) for c in t[:2]} | {debut, fin}, reverse=debut > fin)
        for c0, c1 in zip(coupes, coupes[1:]):
            k = max(1, round(abs(c1 - c0) / pas))
            for i in range(k):
                points.add(c0 + (c1 - c0) * i / k)
        for v in sorted(points, reverse=debut > fin):
            stations.append(((v, za) if axe == 0 else (xa, v), Vector((n[0], 0, n[1])), nom, v))
    N = len(stations)
    normales = []
    for i in range(N):
        n = stations[i][1] + stations[i - 1][1] * (1 if stations[i][3] in (a[0], b[0], a[2], b[2]) else 0)
        normales.append(n.normalized())
    # Les hauteurs : le mur, puis la voûte (part du chemin vers le milieu).
    bas_du_mur = y0 - 0.5 if y_bas is None else y_bas
    hauteurs = {bas_du_mur, y1 - arrondi}
    coupes = sorted({c for t in trous.values() for u in t for c in u[2:]} | hauteurs)
    coupes = [c for c in coupes if bas_du_mur <= c <= y1 - arrondi]
    for c0, c1 in zip(coupes, coupes[1:]):
        k = max(1, round((c1 - c0) / pas))
        hauteurs.update(c0 + (c1 - c0) * i / k for i in range(1, k + 1))
    rangs = [(0.0, y, 0.0) for y in sorted(hauteurs)]       # (rentrée en m, y, part vers le milieu)
    n_angle = max(3, round(arrondi * 1.6 / pas))
    for i in range(1, n_angle + 1):
        o = math.pi / 2 * i / n_angle
        rangs.append((arrondi * (1 - math.cos(o)), y1 - arrondi + arrondi * math.sin(o), 0.0))
    demi = min(b[0] - a[0], b[2] - a[2]) / 2 - arrondi
    n_voute = max(3, round(demi / pas))
    for i in range(1, n_voute + 1):
        rangs.append((arrondi, y1 + dome * math.sin(math.pi / 2 * i / n_voute), i / n_voute))
    cx, cz = (a[0] + b[0]) / 2, (a[2] + b[2]) / 2
    points, couleurs = [], []
    for rentre, y, part in rangs:
        for i in range(N):
            (x, z), _, nom, le_long = stations[i]
            n = normales[i]
            px, pz = x - (math.copysign(rentre, n.x) if abs(n.x) > 0.3 else 0), z - (math.copysign(rentre, n.z) if abs(n.z) > 0.3 else 0)
            # La voûte se referme vers la ligne du milieu, pas vers un point.
            lx, lz = max(0.0, (b[0] - a[0]) - (b[2] - a[2])) / 2, max(0.0, (b[2] - a[2]) - (b[0] - a[0])) / 2
            qx, qz = max(cx - lx, min(cx + lx, px)), max(cz - lz, min(cz + lz, pz))
            px, pz = px + (qx - px) * part, pz + (qz - pz) * part
            p = Vector((px, y, pz))
            d = creux(p, y - y0, libre)
            bord = 1.0
            for (t0, t1, h0, h1) in trous.get(nom, ()):
                ecart = max(t0 - le_long, le_long - t1, h0 - y, y - h1, 0.0)
                bord = min(bord, lisse01(0.05, 1.5, ecart))
            d *= bord
            dehors = (n * (1 - part) + Vector((0, 1, 0)) * (part + (y - (y1 - arrondi)) / arrondi * (1 - part) if y > y1 - arrondi else 0)).normalized()
            p = p + dehors * d
            points.append(p)
            couleurs.append(couleur_de_roche(p, humide))
    faces = []
    for j in range(len(rangs) - 1):
        for i in range(N):
            k = (i + 1) % N
            if rangs[j + 1][2] == 0.0 and rangs[j][0] == 0.0:
                nom, l0, l1 = stations[i][2], stations[i][3], stations[k][3] if stations[k][2] == stations[i][2] else None
                y = (rangs[j][1] + rangs[j + 1][1]) / 2
                if l1 is not None and any(t0 < (l0 + l1) / 2 < t1 and h0 < y < h1 for t0, t1, h0, h1 in trous.get(nom, ())):
                    continue
            faces.append((j * N + i, j * N + k, (j + 1) * N + k, (j + 1) * N + i))
    _vers_l_interieur(points, faces, Vector((cx, (y0 + y1) / 2, cz)), matiere, couleurs)


def _vers_l_interieur(points, faces, centre, matiere, couleurs, genre="Roche_"):
    # Le sens d'une face qui n'est pas dans un trou : toutes ont le même.
    votes = 0
    for f in faces[:: max(1, len(faces) // 200)]:
        n = (points[f[1]] - points[f[0]]).cross(points[f[2]] - points[f[0]])
        votes += 1 if n.dot(centre - points[f[0]]) > 0 else -1
    if votes < 0:
        faces = [tuple(reversed(f)) for f in faces]
    with rangement(genre + LIEU):
        piece(points, faces, matiere, lisse=True, fermee=False, couleurs=couleurs)


def boyau(a, b, largeur, hauteur, matiere="RocheMine", humide=0.3, pas=0.55, mur=2.3, intense=0.0, avant=1.0, apres=1.0, sol="SolMine"):
    """La roche et le sol d'un couloir. `a`, `b` : ceux de `couloir_solide` ; il
    déborde de `avant` et `apres` mètres, à plat, pour traverser le mur des salles."""
    a, b = Vector(a), Vector(b)
    plat = Vector((b.x - a.x, 0, b.z - a.z))
    L = plat.length
    plat.normalize()
    cote = Vector((0, 1, 0)).cross(plat)
    n = max(2, round((L + avant + apres) / pas))
    profil = [(-1, h, 1.0) for h in [-0.4, 0.0, 0.55, 1.1, 1.7]]
    profil += [(None, k / 14, 1.0) for k in range(15)]
    profil += [(1, h, 1.0) for h in [1.7, 1.1, 0.55, 0.0, -0.4]]
    points, couleurs = [], []
    for i in range(n + 1):
        s = -avant + (L + avant + apres) * i / n
        t = max(0.0, min(1.0, s / L))
        y = a.y + (b.y - a.y) * t
        axe = Vector((a.x, y, a.z)) + plat * s
        bout = min(lisse01(-avant, 1.2, s), 1 - lisse01(L - 1.2, L + apres, s))
        puissance = 2.0 / (2.4 + 12.0 * (1 - bout))
        for cote_s, k, _ in profil:
            if cote_s is None:
                o = math.pi * (1 - k)
                x = math.copysign(abs(math.cos(o)) ** puissance, math.cos(o)) * largeur / 2
                h = mur + (hauteur - mur) * abs(math.sin(o)) ** puissance
                dehors = (cote * math.cos(o) + Vector((0, 1, 0)) * math.sin(o)).normalized()
            else:
                x, h, dehors = cote_s * largeur / 2, k, cote * cote_s
            p = axe + cote * x + Vector((0, h, 0))
            d = creux(p, h, 0.35)
            if h > 2.0:
                d = max(-0.12, d)
            p += dehors * d * bout
            points.append(p)
            couleurs.append(couleur_de_roche(p, humide, intense))
    M = len(profil)
    faces = [(i * M + j, i * M + j + 1, (i + 1) * M + j + 1, (i + 1) * M + j) for i in range(n) for j in range(M - 1)]
    milieu = (a + b) / 2 + Vector((0, 1.5, 0))
    # Chaque face regarde l'axe : on vote avec un point de l'axe à la même place.
    f = faces[(n // 2) * (M - 1) + 2]
    centre = sum((points[i] for i in f), Vector()) / 4
    vers = -((centre - milieu).dot(cote)) * cote
    if (points[f[1]] - points[f[0]]).cross(points[f[2]] - points[f[0]]).dot(vers) < 0:
        faces = [tuple(reversed(g)) for g in faces]
    with rangement("Roche_" + LIEU):
        piece(points, faces, matiere, lisse=True, fermee=False, couleurs=couleurs)

    def place(u, v):
        s = -avant + (L + avant + apres) * v
        y = a.y + (b.y - a.y) * max(0.0, min(1.0, s / L))
        x = (u - 0.5) * (largeur + 0.9)
        p = Vector((a.x, y, a.z)) + plat * s + cote * x
        return p + Vector((0, bosse_du_sol(p, abs(x) / (largeur / 2)), 0))
    with rangement("Sol_" + LIEU):
        B.grille(place, 10, n, sol, couleur=lambda p: couleur_de_roche(p, humide + 0.1, intense))


def bosse_du_sol(p, vers_le_mur=0.0):
    """Un sol tassé, presque plat au milieu, avec des gravats au pied des murs."""
    h = 0.035 * bruit(p.x * 0.6, 3, p.z * 0.6, 3) - 0.015
    return h + 0.2 * lisse01(0.82, 1.1, vers_le_mur) * (0.6 + 0.5 * bruit(p.x, 9, p.z, 2))


def sol(a, b, y, matiere="SolMine", pas=0.7, humide=0.3, plat=False, debord=0.45):
    """Le sol d'une salle. `plat` : dallé, sans bosses."""
    lx, lz = b[0] - a[0], b[1] - a[1]

    def place(u, v):
        x, z = a[0] - debord + (lx + 2 * debord) * u, a[1] - debord + (lz + 2 * debord) * v
        p = Vector((x, y, z))
        if plat:
            return p
        m = max(abs(x - (a[0] + b[0]) / 2) - lx / 2, abs(z - (a[1] + b[1]) / 2) - lz / 2)
        return p + Vector((0, bosse_du_sol(p, 1.0 + m / 2.5), 0))
    with rangement("Sol_" + LIEU):
        B.grille(place, max(1, round(lx / pas)), max(1, round(lz / pas)), matiere,
                 couleur=lambda p: couleur_de_roche(p, humide))


def bouche(x, y, z, vers, l=2.6, h=2.9, fond=3.4):
    """La bouche d'une petite galerie dans une paroi, d'où sortent les maudits :
    un cadre de bois et un boyau qui se perd dans le noir. `vers` : le côté où
    elle s'ouvre (degrés, 0 = vers +z). Le trou de la coque est fait à part."""
    with cadre(x, y, z, ry=vers):
        a = B.REPERE @ Vector((0, 0, -0.25))
        b = B.REPERE @ Vector((0, 0, -fond))
        boyau(a, b, l, h, mur=1.7, humide=0.4, pas=0.5, avant=0.25, apres=0.0)
        boite((0, h / 2, -fond + 0.02), (l + 0.6, h + 0.6, 0.1), "Noir", petite=False)
        etai(0, 0.12, l + 0.1, h + 0.05, ep=0.28, coins=False)
        for i in range(4):
            caillou((random.choice((-1, 1)) * random.uniform(l * 0.35, l * 0.62), 0.05, random.uniform(0.2, 0.7)),
                    (0.2, 0.16, 0.2), "RocheMine", petite=True)


# --- Les bois, les rails, les objets -----------------------------------------------

def etai(x, z, largeur, hauteur, ep=0.3, coins=True, fer=False, y=0.0, use=False):
    """Un cadre de mine, en travers du passage : deux montants, un chapeau."""
    pousse = 0.12 if use else 0.05
    pos = [(-1, random.uniform(-pousse, pousse)), (1, random.uniform(-pousse, pousse))]
    for s, penche in pos:
        poutre((x + s * (largeur / 2 - ep * 0.15), y - 0.1, z), (x + s * (largeur / 2 - ep * 0.35) + penche * 0.4, y + hauteur - ep, z + penche),
               ep, ep, "BoisSombre", biseau=0.03, jeu=0.02, petite=False)
        # Un coin de bois entre le montant et le chapeau, une semelle au pied.
        boite((x + s * (largeur / 2 - ep * 0.25), y + 0.05, z), (ep * 1.7, 0.16, ep * 1.7), "Planche", biseau=0.02, jeu=0.02, petite=False)
        if coins:
            poutre((x + s * (largeur / 2 - ep * 0.4), y + hauteur - ep - 0.85, z), (x + s * (largeur / 2 - 1.05), y + hauteur - ep * 0.9, z), ep * 0.55,
                   ep * 0.55, "BoisSombre", petite=False)
        if fer:
            for h in (0.5, hauteur - ep - 0.4):
                boite((x + s * (largeur / 2 - ep * 0.25), y + h, z), (ep + 0.06, 0.12, ep + 0.06), "Rouille", petite=False)
    boite((x, y + hauteur - ep / 2, z), (largeur + 0.5, ep * 1.1, ep * 1.1), "BoisSombre", rz=random.uniform(-1.4, 1.4) if use else 0,
          biseau=0.035, jeu=0.025, petite=False)


def etais_du_couloir(a, b, largeur, hauteur, pas=3.0, use=False, planches=0.4, lanternes=()):
    """Des cadres tout le long d'un couloir en pente ; entre eux, des planches
    retiennent la voûte. `lanternes` : les numéros des cadres qui en portent."""
    a, b = Vector(a), Vector(b)
    plat = Vector((b.x - a.x, 0, b.z - a.z))
    L = plat.length
    angle = math.degrees(math.atan2(plat.x, plat.z))
    n = max(1, round(L / pas))
    for i in range(n + 1):
        t = i / n
        p = a.lerp(b, t)
        with cadre(p.x, p.y, p.z, ry=angle):
            etai(0, 0, largeur + 0.1, hauteur - 0.12, 0.3, use=use, fer=i % 3 == 0)
            if i in lanternes:
                lampe_pendue(random.choice((-1, 1)) * largeur * 0.28, hauteur - 0.45, 0, 0.55)
            if i < n:
                pente = (b.y - a.y) / L
                for s in (-1, 1):
                    for k in range(5):
                        if random.random() < planches:
                            h = 0.5 + k * 0.42
                            poutre((s * (largeur / 2 + 0.05), h, 0.1), (s * (largeur / 2 + 0.05), h + pente * pas, pas - 0.1), 0.06, 0.32,
                                   "Planche", biseau=0.01, petite=False)
                for k in range(7):
                    if random.random() < planches + 0.2:
                        x = -largeur * 0.3 + largeur * 0.6 * k / 6
                        poutre((x, hauteur - 0.06, 0.0), (x, hauteur - 0.06 + pente * pas, pas), 0.26, 0.05, "Planche", biseau=0.01, petite=False)


def lanterne(x, y, z, taille=1.0):
    B.lanterne(x, y, z, "A", taille)


def lampe_pendue(x, y_haut, z, longueur=0.5, taille=1.0):
    """Une lanterne au bout d'une chaîne. `y_haut` : l'accroche."""
    cylindre((x, y_haut, z), (x, y_haut - longueur, z), 0.014, 0.014, "Fer", cotes=4, petite=False)
    lanterne(x, y_haut - longueur - 0.42 * taille, z, taille)


def lampe_sur_poteau(x, y, z, vers=0.0, haut=2.3):
    """Un poteau de bois cloué au bord, sa lanterne à hauteur des yeux."""
    with cadre(x, y, z, ry=vers):
        boite((0, haut / 2, 0), (0.16, haut, 0.16), "BoisSombre", biseau=0.02, jeu=0.01, petite=False)
        boite((0, haut - 0.12, 0.24), (0.08, 0.09, 0.62), "BoisSombre", petite=False)
        poutre((0, haut - 0.55, 0.05), (0, haut - 0.16, 0.38), 0.06, 0.06, petite=False)
        lampe_pendue(0, haut - 0.15, 0.46, 0.05, 0.9)


def lampe_murale(x, y, z, vers):
    with cadre(x, y, z, ry=vers):
        B.applique(0, 0, "A")


def chaine(a, b, epaisseur=0.05):
    """Une chaîne de gros maillons."""
    a, b = Vector(a), Vector(b)
    n = max(1, int((b - a).length / (epaisseur * 3.0)))
    for i in range(n):
        c = a.lerp(b, (i + 0.5) / n)
        l = (epaisseur * 1.9, epaisseur * 3.4, epaisseur * 0.6) if i % 2 else (epaisseur * 0.6, epaisseur * 3.4, epaisseur * 1.9)
        boite(c, l, "Rouille", petite=False)


def corde(a, b, r=0.025, mou=0.0, matiere="Corde", n=8):
    a, b = Vector(a), Vector(b)
    points = [a.lerp(b, i / n) - Vector((0, mou * math.sin(math.pi * i / n), 0)) for i in range(n + 1)]
    for p, q in zip(points, points[1:]):
        cylindre(p, q, r, r, matiere, cotes=5, bouts=False, petite=False)


def cristal(p, direction, longueur, r, eclat=1.0):
    """Un cristal du Néant : un prisme à six faces, sa pointe taillée de biais."""
    p, d = Vector(p), Vector(direction).normalized()
    u = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))).normalized()
    v = d.cross(u)
    tour = random.uniform(0, math.tau)
    points = []
    for h, k in ((-0.12, 0.75), (0.45, 1.0), (0.74, 0.9)):
        for i in range(6):
            o = tour + math.tau * i / 6
            kk = k * (0.82 if i % 2 else 1.0)
            points.append(p + d * longueur * (h + (0.05 * math.sin(o * 1.0 + 1) if h > 0.6 else 0)) + (u * math.cos(o) + v * math.sin(o)) * r * kk)
    points.append(p + d * longueur + (u * math.cos(tour) + v * math.sin(tour)) * r * 0.25)
    faces = [(j * 6 + i, j * 6 + (i + 1) % 6, (j + 1) * 6 + (i + 1) % 6, (j + 1) * 6 + i) for j in range(2) for i in range(6)]
    faces += [(12 + i, 12 + (i + 1) % 6, 18) for i in range(6)]
    # Rouge : du pied (0) à la pointe (1), pour que le cœur s'éclaire vers le haut.
    couleurs = [(j * 0.4, random.random(), eclat) for j in range(3) for _ in range(6)] + [(1.0, 0.5, eclat)]
    piece(points, faces, "Cristal", d, couleurs=couleurs, petite=longueur < 0.7)


def amas(x, y, z, normale=(0, 1, 0), taille=1.0, n=9, lueur=True, collision=False):
    """Un amas de cristaux qui pousse d'une paroi ou du sol, vers `normale`."""
    c, d = Vector((x, y, z)), Vector(normale).normalized()
    u = d.cross(Vector((0.3, 1, 0.2))).normalized()
    v = d.cross(u)
    for i in range(n):
        o = random.uniform(0, math.tau)
        r = 0.0 if i == 0 else random.uniform(0.25, 1.0)
        cote = u * math.cos(o) + v * math.sin(o)
        l = taille * (1.5 if i == 0 else random.uniform(0.35, 1.15) * (1.25 - r * 0.6))
        cristal(c + cote * r * taille * 0.5, d + cote * r * 0.75, l, l * random.uniform(0.1, 0.16) + 0.02)
    for i in range(int(n * 0.8)):
        o, r = random.uniform(0, math.tau), random.uniform(0.4, 1.3) * taille
        k = random.uniform(0.1, 0.22) * taille
        caillou(c + (u * math.cos(o) + v * math.sin(o)) * r * 0.6, (k, k, k), "RocheMine", finesse=0)
    if lueur:
        q = c + d * taille * 0.8
        marqueur("Cristal_", q.x, q.y, q.z)
    if collision:
        solide((x - 0.55 * taille, y - 0.2, z - 0.55 * taille), (x + 0.55 * taille, y + 1.3 * taille, z + 0.55 * taille))


def rocher(x, y, z, r, haut=1.0, matiere="RocheMine", collision=True):
    caillou((x, y + r * 0.3 * haut, z), (r * random.uniform(0.85, 1.15), r * 0.85 * haut, r * random.uniform(0.85, 1.15)), matiere,
            bosses=0.26, finesse=3, lisse=False, petite=r < 0.45)
    if collision:
        solide((x - r * 0.62, y - 0.2, z - r * 0.62), (x + r * 0.62, y + r * 0.8 * haut, z + r * 0.62))


def eboulis(x, y, z, rayon, n=14, gros=0.4, matiere="RocheMine"):
    """Des pierres tombées, serrées au milieu."""
    for _ in range(n):
        o, r = random.uniform(0, math.tau), random.random() ** 0.8 * rayon
        k = gros * random.uniform(0.35, 1.0) * (1.15 - 0.6 * r / rayon)
        caillou((x + math.cos(o) * r, y + k * 0.25, z + math.sin(o) * r), (k, k * 0.75, k * random.uniform(0.8, 1.2)), matiere,
                finesse=1, petite=k < 0.4)


def gravats(a, b, y, n):
    """De petites pierres semées au sol, surtout vers les bords."""
    for _ in range(n):
        u, v = random.random(), random.random()
        if random.random() < 0.7:
            u = random.choice((random.uniform(0, 0.14), random.uniform(0.86, 1)))
        k = random.uniform(0.03, 0.11)
        haut = y(a[1] + (b[1] - a[1]) * v) if callable(y) else y
        caillou((a[0] + (b[0] - a[0]) * u, haut + k * 0.3, a[1] + (b[1] - a[1]) * v), (k, k * 0.7, k * 1.1), "RocheMine", finesse=0,
                petite=True)


def rails_en_pente(a, b, traverses=True):
    """La voie, de a à b (au sol), dans n'importe quelle direction."""
    a, b = Vector(a), Vector(b)
    avant = (b - a).normalized()
    cote = Vector((0, 1, 0)).cross(avant).normalized()
    haut = avant.cross(cote)
    for s in (-1, 1):
        poutre(a + cote * s * 0.65 + haut * 0.1, b + cote * s * 0.65 + haut * 0.1, 0.07, 0.09, "Rouille", biseau=0.0, petite=False)
    if traverses:
        L = (b - a).length
        for i in range(int(L / 0.8)):
            c = a + avant * (0.4 + i * 0.8) + haut * 0.03
            de_biais = avant * random.uniform(-0.05, 0.05)
            poutre(c - cote * 0.88 - de_biais, c + cote * 0.88 + de_biais, 0.22, 0.08, "BoisSombre", biseau=0.015, petite=False)


def seau(x, y, z, r=0.3, matiere="Bois"):
    cylindre((x, y, z), (x, y + r * 1.5, z), r * 0.8, r, matiere, cotes=12, petite=False)
    for h in (0.3, 1.2):
        cylindre((x, y + r * h, z), (x, y + r * h + 0.04, z), r * 1.0, r * 1.02, "Rouille", cotes=12, bouts=False)


def echelle(a, b, l=0.5, manque=0.12):
    a, b = Vector(a), Vector(b)
    axe = (b - a).normalized()
    cote = axe.cross(Vector((0, 1, 0)))
    cote = cote.normalized() if cote.length > 0.1 else Vector((1, 0, 0))
    for s in (-1, 1):
        poutre(a + cote * s * l / 2, b + cote * s * l / 2, 0.07, 0.09, "Bois", petite=False)
    for i in range(1, int((b - a).length / 0.32)):
        if random.random() > manque:
            c = a + axe * i * 0.32
            cylindre(c - cote * l / 2, c + cote * l / 2, 0.022, 0.022, "Bois", cotes=5, petite=False)


def treuil(x, y, z, ry=0.0, l=1.7):
    """Un treuil à manivelles : un tambour de corde entre deux chevalets."""
    with cadre(x, y, z, ry=ry):
        for s in (-1, 1):
            for t in (-1, 1):
                poutre((s * l / 2, 0, t * 0.55), (s * l / 2, 1.15, t * 0.08), 0.13, 0.13, petite=False)
            boite((s * l / 2, 1.15, 0), (0.18, 0.2, 0.34), "BoisSombre", biseau=0.02, petite=False)
            boite((s * l / 2, 0.06, 0), (0.18, 0.12, 1.45), "BoisSombre", biseau=0.02, petite=False)
            poutre((s * (l / 2 + 0.2), 1.12, 0), (s * (l / 2 + 0.2), 0.72, s * 0.32), 0.05, 0.05, "Fer", petite=False)
            cylindre((s * (l / 2 + 0.2), 0.72, s * 0.32), (s * (l / 2 + 0.5), 0.72, s * 0.32), 0.03, 0.03, "Bois", cotes=6, petite=False)
            cylindre((s * (l / 2 - 0.16), 1.12, 0), (s * (l / 2 - 0.22), 1.12, 0), 0.36, 0.36, "Rouille", cotes=16, petite=False)
        cylindre((-l / 2 - 0.22, 1.12, 0), (l / 2 + 0.22, 1.12, 0), 0.05, 0.05, "Fer", cotes=8, petite=False)
        k = int((l - 0.5) / 0.085)
        for i in range(k):
            px = -(l - 0.5) / 2 + (i + 0.5) * 0.085
            cylindre((px - 0.04, 1.12, 0), (px + 0.04, 1.12, 0), 0.23 + 0.015 * (i % 2), 0.215, "Corde", cotes=12, petite=False)
        solide((-l / 2 - 0.3, 0, -0.6), (l / 2 + 0.3, 1.5, 0.6))
        return B.REPERE @ Vector((0, 1.3, 0.1))


def plancher(a, b, cote_a, cote_b, epais=0.08, trous=0.0, manque=(), matiere="Planche", appui=True):
    """Des planches en travers, de a à b (le milieu, au ras où l'on marche).
    `cote_a`, `cote_b` : la largeur à gauche et à droite. `trous` : la part de
    planches cassées au bout. Dessous, trois longerons."""
    a, b = Vector(a), Vector(b)
    avant = (b - a).normalized()
    cote = Vector((0, 1, 0)).cross(avant).normalized()
    haut = avant.cross(cote)
    L = (b - a).length
    n = max(1, round(L / 0.3))
    with rangement("Sol_" + LIEU):
        for i in range(n):
            c = a + avant * L * (i + 0.5) / n
            g, d = cote_a + random.uniform(-0.02, 0.08), cote_b + random.uniform(-0.02, 0.08)
            if random.random() < trous:
                if random.random() < 0.5:
                    g -= random.uniform(0.15, 0.45)
                else:
                    d -= random.uniform(0.15, 0.45)
            z = random.uniform(-0.012, 0.004)
            de_biais = avant * random.uniform(-0.012, 0.012)
            poutre(c - cote * g + haut * (z - epais / 2) - de_biais, c + cote * d + haut * (z - epais / 2) + de_biais,
                   L / n - random.uniform(0.012, 0.03), epais, matiere, biseau=0.012, haut=haut)
    if appui:
        for x in (-cote_a + 0.25, (cote_b - cote_a) / 2, cote_b - 0.25):
            poutre(a + cote * x - haut * 0.24, b + cote * x - haut * 0.24, 0.22, 0.3, "BoisSombre", biseau=0.02, petite=False)


def garde_corps(a, b, casse_a=False, casse_b=False, collision=True):
    """Des poteaux, une main courante et une lisse. Cassé, il finit par un
    poteau penché et un bout de bois arraché."""
    a, b = Vector(a), Vector(b)
    if collision:
        garde_corps_solide(a, b)
    L = (b - a).length
    if L < 0.4:
        return
    avant = (b - a) / L
    n = max(1, round(L / 1.6))
    for i in range(n + 1):
        p = a + avant * min(max(L * i / n, 0.08), L - 0.08)
        bout = (i == 0 and casse_a) or (i == n and casse_b)
        penche = Vector((avant.z, 0, -avant.x)) * random.uniform(-0.03, 0.03) + avant * (random.uniform(0.1, 0.25) * (-1 if i == 0 else 1) if bout else 0)
        h = random.uniform(0.75, 1.0) if bout else 1.24
        poutre(p - Vector((0, 0.35, 0)), p + Vector((0, h, 0)) + penche, 0.13, 0.13, "BoisSombre", biseau=0.015, petite=False)
    for h, l in ((1.14, 0.12), (0.62, 0.09)):
        p, q = a + Vector((0, h, 0)), b + Vector((0, h, 0))
        if casse_a:
            p -= avant * random.uniform(0.15, 0.5) + Vector((0, random.uniform(0.0, 0.22), 0))
        if casse_b:
            q += avant * random.uniform(0.15, 0.5) - Vector((0, random.uniform(0.0, 0.22), 0))
        poutre(p, q, 0.07, l, "Planche", biseau=0.012, jeu=0.008, petite=False)


def garde_corps_casse(a, b, ou=0.5, breche=4.0):
    a, b = Vector(a), Vector(b)
    demi = (b - a).normalized() * breche / 2
    c = a.lerp(b, ou)
    garde_corps(a, c - demi, casse_b=True)
    garde_corps(c + demi, b, casse_a=True)
    # Le bord nu se voit : une planche claire arrachée, des éclats.
    for k in range(3):
        p = c + demi * random.uniform(-0.8, 0.8)
        poutre(p + Vector((0, 0.03, 0)), p + Vector((random.uniform(-0.6, 0.6), 0.06, random.uniform(-0.6, 0.6))), 0.09, 0.04, "Bois")
    marqueur("Breche_", c.x, c.y, c.z)


def console(p, vers, l, sous=2.2):
    """Deux jambes de force qui portent une passerelle, plantées dans la paroi.
    `p` : le bord extérieur, sous le plancher ; `vers` : la direction du mur."""
    p, vers = Vector(p), Vector(vers)
    poutre(p - Vector((0, 0.48, 0)) - vers * 0.1, p + vers * (l + 0.3) - Vector((0, 0.48, 0)), 0.26, 0.26, petite=False, biseau=0.025)
    poutre(p + vers * 0.3 - Vector((0, 0.6, 0)), p + vers * (l + 0.3) - Vector((0, 0.6 + sous, 0)), 0.24, 0.24, petite=False, biseau=0.025)


# --- 1. L'entrée ------------------------------------------------------------------------

def l_entree():
    lieu("Entree")
    a, b = (-7, 0, -20), (7, 8, 10)
    trous = {"nord": [(-3, 3, 0, 5)]}
    salle_solide(a, b, trous)
    coque(a, b, trous, arrondi=1.5, libre=0.5, dome=0.6)
    sol((-7, -20), (7, 10), 0.0, humide=0.15)
    for z in (-15.0, -7.0, 1.0):
        for s in (-1, 1):
            boite((s * 6.4, 3.6, z), (0.72, 7.4, 0.72), "BoisSombre", biseau=0.05, jeu=0.03, petite=False)
            boite((s * 6.35, 0.2, z), (1.05, 0.5, 1.05), "PierreTaille", biseau=0.05, jeu=0.02, petite=False)
            for h in (1.0, 4.6, 6.8):
                boite((s * 6.4, h, z), (0.8, 0.18, 0.8), "Rouille", biseau=0.01, petite=False)
            poutre((s * 6.2, 4.9, z), (s * 3.9, 7.3, z), 0.42, 0.42, petite=False, biseau=0.03)
            solide((s * 6.4 - 0.4, 0, z - 0.4), (s * 6.4 + 0.4, 7.2, z + 0.4))
        boite((0, 7.55, z), (14.2, 0.75, 0.78), "BoisSombre", biseau=0.05, jeu=0.04, petite=False)
        for x in (-3.0, 3.0):
            boite((x, 7.55, z), (0.25, 0.85, 0.86), "Rouille", biseau=0.01, petite=False)
        lampe_pendue(0.0, 7.2, z, 1.3, 1.5)
    # Entre les cadres : des pannes, et des planches qui retiennent la voûte.
    for z0, z1 in ((-20, -15), (-15, -7), (-7, 1), (1, 9.8)):
        for x in (-4.6, -1.6, 1.6, 4.6):
            boite((x, 7.98, (z0 + z1) / 2), (0.3, 0.26, z1 - z0 + 0.3), "BoisSombre", biseau=0.02, petite=False)
        for k in range(int((z1 - z0) / 0.42)):
            if random.random() < 0.6:
                boite((random.uniform(-1.5, 1.5), 8.15, z0 + 0.3 + k * 0.42), (random.uniform(6, 10), 0.06, 0.36), "Planche",
                      ry=random.uniform(-2, 2), biseau=0.01, petite=False)
        # Le bas des murs, bardé de planches debout.
        for s in (-1, 1):
            for k in range(int((z1 - z0 - 1.2) / 0.34)):
                if random.random() < 0.82:
                    h = random.uniform(2.1, 2.6)
                    boite((s * 6.98, h / 2, z0 + 0.8 + k * 0.34), (0.07, h, 0.31), "Planche", rx=random.uniform(-0.8, 0.8), fil=(0, 1, 0),
                          biseau=0.01, petite=False)
            boite((s * 6.92, 1.6, (z0 + z1) / 2), (0.09, 0.16, z1 - z0 - 0.9), "BoisSombre", petite=False)
    # Derrière le portail : la grande porte par où l'on descend, barrée.
    with cadre(0, 0, 9.9):
        for i in range(16):
            boite((-3.0 + (i + 0.5) * 0.375, 2.6, 0), (0.36, 5.2, 0.16), "Planche", fil=(0, 1, 0), biseau=0.012, petite=False)
        for h in (0.7, 2.6, 4.5):
            boite((0, h, -0.12), (6.1, 0.3, 0.08), "Rouille", biseau=0.012, petite=False)
        boite((0, 1.7, -0.24), (6.6, 0.3, 0.24), "BoisSombre", biseau=0.03, petite=False)
        for s in (-1, 1):
            boite((s * 3.25, 2.7, 0), (0.5, 5.5, 0.5), "BoisSombre", biseau=0.04, petite=False)
        boite((0, 5.45, 0), (7.4, 0.5, 0.55), "BoisSombre", biseau=0.04, petite=False)
        for s in (-1, 1):
            lampe_murale(s * 4.3, 2.6, -0.05, 180)
    # La voie, le wagonnet, les caisses : aux places de la maquette.
    rails(-20.9, 4.2, 0, 0)
    for s in (-1, 1):
        boite((s * 0.65, 0.35, 4.4), (0.24, 0.8, 0.24), "BoisSombre", biseau=0.02, petite=False)
    boite((0, 0.62, 4.3), (1.8, 0.26, 0.2), "BoisSombre", biseau=0.02, petite=False)
    rails(-14.4, -8.4, 4.4, 0)
    wagonnet(4.4, 0, -11.25)
    B.caisse(-5.0, 0, -3.4, 1.4, 0.8, 1.1, 4, "Minerai")
    B.caisse(-5.1, 0, -4.6, 1.2, 0.75, 0.9, -7)
    B.caisse(-5.0, 0.76, -4.5, 0.9, 0.6, 0.7, 14)
    B.tonneau(5.9, 0, -3.9)
    B.tonneau(5.7, 0, -4.8)
    B.tonneau(-5.9, 0, 3.6)
    tas(-5.4, 0, -18.2, 1.5, 0.95, "Minerai", 34)
    # Le vestiaire des mineurs : leurs manteaux et leurs casques y sont encore.
    boite((-6.82, 1.95, -1.4), (0.1, 0.22, 3.6), "BoisSombre", petite=False)
    for i in range(6):
        z = -2.95 + i * 0.62
        cylindre((-6.8, 1.95, z), (-6.55, 2.0, z), 0.02, 0.02, "Fer", cotes=5)
        if i in (1, 4):
            continue
        manteau(-6.62, 2.02, z)
        if i % 2 == 0:
            caillou((-6.6, 2.16, z), (0.16, 0.12, 0.19), "Rouille", bosses=0.02, finesse=1, lisse=True)
    boite((-6.55, 0.42, -1.4), (0.42, 0.08, 3.4), "Planche", biseau=0.015, petite=False)
    for z in (-2.8, 0.0):
        boite((-6.55, 0.2, z), (0.36, 0.4, 0.08), "BoisSombre")
    solide((-6.8, 0, -3.1), (-6.34, 0.46, 0.3))
    # Le râtelier d'outils, et l'établi du chef de poste.
    for i in range(5):
        (pioche if i % 2 else pelle)(6.62, 0, -1.8 + i * 0.5, 270, 14)
    with cadre(6.1, 0, 4.4, ry=-90):
        boite((0, 0.92, 0), (2.4, 0.09, 0.85), "Planche", biseau=0.02, petite=False)
        for x in (-1.05, 1.05):
            for z in (-0.32, 0.32):
                boite((x, 0.45, z), (0.12, 0.9, 0.12), "BoisSombre", petite=False)
        boite((0.4, 1.0, 0.05), (0.5, 0.05, 0.36), "Tissu", ry=12)
        boite((-0.6, 1.02, -0.1), (0.3, 0.1, 0.24), "Rouille", ry=-20)
        lanterne(0.95, 1.16, -0.1, 0.9)
        solide((-1.2, 0, -0.42), (1.2, 1.0, 0.42))
    eboulis(5.9, 0, -18.6, 1.1, 16, 0.55)
    solide((5.3, 0, -19.4), (6.8, 0.7, -17.9))
    eboulis(-6.2, 0, 8.6, 0.9, 10, 0.4)
    eboulis(6.1, 0, 8.6, 0.8, 9, 0.35)
    gravats((-6.8, -19.8), (6.8, 9.6), 0.0, 170)
    # La descente vers le puits.
    ca, cb = (0, 0, -21), (0, 0, -29)
    couloir_solide(ca, cb, 6.0, 5.0)
    boyau(ca, cb, 6.0, 5.0, mur=2.6)
    etais_du_couloir((0, 0, -20.2), (0, 0, -29.8), 6.0, 5.0, 2.4, planches=0.55, lanternes=(2,))
    rails(-30.2, -20.9, 0, 0)
    gravats((-2.8, -29), (2.8, -21), 0.0, 40)


# --- 2. Le puits ------------------------------------------------------------------------

# Les bouches des galeries d'où sortent les ennemis : (mur, milieu le long du mur, y).
BOUCHES_DU_PUITS = [("ouest", -32.25, 0.0), ("ouest", -59.75, -4.0), ("est", -59.75, -8.0), ("est", -32.25, -12.0)]


def le_puits():
    lieu("Puits")
    a, b = (-PUITS, FOND_DU_PUITS, Z_PUITS - PUITS), (PUITS, 12, Z_PUITS + PUITS)
    trous = {"sud": [(-3, 3, 0, 5)], "nord": [(-2.5, 2.5, -14, -9.5)]}
    salle_solide(a, b, trous)
    visibles = {"sud": trous["sud"], "nord": trous["nord"], "ouest": [], "est": []}
    for mur, z, y in BOUCHES_DU_PUITS:
        visibles[mur].append((z - 1.3, z + 1.3, y, y + 2.9))
    for mur in ("ouest", "est"):
        visibles[mur].sort()
    # Près des passerelles la roche reste contre le mur ; ailleurs elle est libre.
    FILONS.extend([(Vector((-12, -33, -36)), 15.0), (Vector((12, -33, -56)), 15.0), (Vector((-15, -26, -54)), 9.0),
                   (Vector((15, -20, -40)), 7.0)])
    ancien = globals()["creux"]

    def creux_du_puits(p, m, libre):
        # La hauteur « au-dessus de quelqu'un » : partout où l'on marche, contre le mur.
        return max(-0.04, min(0.75, 0.25 + 0.3 * bruit(p.x * 0.17, p.y * 0.2, p.z * 0.17, 3)
                              + 0.22 * lisse01(0.0, 0.75, (p.y * 0.42 + 0.8 * bruit(p.x * 0.12, 7, p.z * 0.12, 2)) % 1.0)
                              + 0.2 * bruit(p.x * 0.75, p.y * 0.8, p.z * 0.75, 3)))
    globals()["creux"] = creux_du_puits
    coque(a, b, visibles, arrondi=2.5, libre=0.6, pas=0.8, humide=0.45, dome=0.5)
    globals()["creux"] = ancien
    sol((a[0], a[2]), (b[0], b[2]), FOND_DU_PUITS, pas=1.6, humide=0.8)
    for mur, z, y in BOUCHES_DU_PUITS:
        s = -1 if mur == "ouest" else 1
        bouche(s * PUITS, y, z, 90 if s < 0 else -90)

    sud, nord, bs, bn = Z_PUITS + PUITS, Z_PUITS - PUITS, Z_PUITS + VIDE, Z_PUITS - VIDE
    m = (PUITS + VIDE) / 2
    large = PUITS - VIDE
    e = EPAISSEUR_RAMPE

    def palier(p, q):
        solide((p[0], p[1] - e, p[2]), q)
        x = (p[2] + q[2]) / 2
        plancher((p[0], p[1], x), (q[0], p[1], x), (q[2] - p[2]) / 2, (q[2] - p[2]) / 2, trous=0.1)
    # Les planches des paliers vont du mur au vide (le milieu suit x).
    palier((-PUITS, 0, bs), (6, 0, sud))
    palier((-PUITS, -4, nord), (-VIDE, -4, bn))
    palier((VIDE, -8, nord), (PUITS, -8, bn))
    palier((-3, -12, bs), (PUITS, -12, sud))
    palier((-4, -14, nord), (4, -14, bn))
    # Les passerelles et le pont.
    for p, q, l in (((-m, 0, bs), (-m, -4, bn), large), ((-VIDE, -4, Z_PUITS - m), (VIDE, -8, Z_PUITS - m), large),
                    ((m, -8, bn), (m, -12, bs), large), ((0, -12, bs), (0, -14, bn), 4.0)):
        rampe_solide(p, q, l)
        plancher(p, q, l / 2, l / 2, trous=0.13)
    # Ce qui les porte : des consoles dans la roche tous les quatre mètres.
    for i in range(6):
        t = (i + 0.5) / 6
        z = bs + (bn - bs) * t
        console((-VIDE, -4 * t, z), (-1, 0, 0), large)
        console((VIDE, -12 + 4 * t, z), (1, 0, 0), large)
        console((-VIDE + 2 * VIDE * t, -4 - 4 * t, bn), (0, 0, -1), large)
    for x in (-13.8, -9.5, -5.5, -1.5, 2.5, 5.5):
        console((x, 0, bs), (0, 0, 1), large)
    for x in (-2.5, 1.5, 5.5, 9.5, 13.5):
        console((x, -12, bs), (0, 0, 1), large)
    for x in (-3.5, 0, 3.5):
        console((x, -14, bn), (0, 0, -1), large)
    # Le pont : deux palées de bois qui montent du fond, et des tirants.
    for t in (0.3, 0.7):
        z, y = bs + (bn - bs) * t, -12 - 2 * t
        for s in (-1, 1):
            poutre((s * 4.2, FOND_DU_PUITS, z), (s * 1.7, y - 0.5, z), 0.42, 0.42, petite=False, biseau=0.03)
        for k in range(4):
            y0, y1 = FOND_DU_PUITS + 1 + k * 4.6, FOND_DU_PUITS + 1 + (k + 1) * 4.6
            l0, l1 = 4.2 - 2.5 * (y0 + 34) / 20.0, 4.2 - 2.5 * (y1 + 34) / 20.0
            poutre((-l0, y0, z + 0.1), (l1, y1, z + 0.1), 0.24, 0.24, petite=False)
            poutre((l0, y0, z - 0.1), (-l1, y1, z - 0.1), 0.24, 0.24, petite=False)
            poutre((-l1, y1, z), (l1, y1, z), 0.28, 0.28, petite=False)
        boite((0, y - 0.62, z), (4.6, 0.4, 0.44), "BoisSombre", biseau=0.03, petite=False)
    # Les garde-corps cassés le long du vide, puis ceux des paliers, entiers.
    garde_corps_casse((-VIDE - 0.15, 0, bs), (-VIDE - 0.15, -4, bn))
    garde_corps_casse((-VIDE, -4, bn - 0.15), (VIDE, -8, bn - 0.15), 0.76)
    garde_corps_casse((VIDE + 0.15, -8, bn), (VIDE + 0.15, -12, bs))
    for x in (-1.85, 1.85):
        garde_corps_casse((x, -12, bs), (x, -14, bn))
    for p, q in (((-VIDE, 0, bs + 0.15), (6, 0, bs + 0.15)), ((5.85, 0, bs), (5.85, 0, sud)),
                 ((-3, -12, bs + 0.15), (-2, -12, bs + 0.15)), ((2, -12, bs + 0.15), (VIDE, -12, bs + 0.15)),
                 ((-2.85, -12, bs), (-2.85, -12, sud)), ((-4, -14, bn - 0.15), (-2, -14, bn - 0.15)),
                 ((2, -14, bn - 0.15), (4, -14, bn - 0.15)), ((-3.85, -14, nord), (-3.85, -14, bn)),
                 ((3.85, -14, nord), (3.85, -14, bn))):
        garde_corps(p, q)
    # Les lanternes : sur le garde-corps, au bord du vide. On voit où il commence.
    for x, y, z, vers in ((-VIDE - 0.15, 0.0, bs + 0.2, -45), (-VIDE - 0.15, -1.15, bs - 6.6, -90), (-VIDE - 0.15, -2.75, bn + 7.2, -90),
                          (-VIDE + 0.1, -4.05, bn - 0.15, -135), (-3.5, -5.4, bn - 0.15, 180), (VIDE - 1.4, -7.75, bn - 0.15, 180),
                          (VIDE + 0.15, -8.05, bn - 0.1, 135), (VIDE + 0.15, -9.2, bn + 7, 90), (VIDE + 0.15, -10.8, bs - 7, 90),
                          (6.5, -12, bs + 0.15, 0), (-1.85, -12.0, bs - 0.2, 90), (1.85, -13.9, bn + 0.6, -90), (-5.0, 0, bs + 0.15, 0),
                          (3.85, -14, bn - 0.2, -90)):
        lampe_sur_poteau(x, y, z, vers)
    for s in (-1, 1):
        lampe_murale(s * 3.7, 2.7, sud - 0.05, 180)
        lampe_murale(s * 3.2, -11.7, nord + 0.05, 0)
    # Les cadres des deux passages.
    with cadre(0, 0, sud - 0.1):
        etai(0, 0, 6.3, 5.2, 0.45, fer=True)
    with cadre(0, -14, nord + 0.12):
        etai(0, 0, 5.3, 4.7, 0.42, fer=True)
    # En haut : le jour du chevalement, deux poutres et les molettes.
    for dz in (-1.5, 1.5):
        boite((0, 9.4, Z_PUITS + dz), (33, 0.8, 0.7), "BoisSombre", biseau=0.05, petite=False)
    for x in (-10, -4, 9.5):
        boite((x, 9.95, Z_PUITS), (0.5, 0.4, 4.6), "BoisSombre", biseau=0.03, petite=False)
    for x in (-13.0, 13.0):
        for dz in (-1.5, 1.5):
            poutre((x * 1.24, 5.5, Z_PUITS + dz), (x * 0.8, 9.1, Z_PUITS + dz), 0.45, 0.45, petite=False)
    c = Vector((6.0, 8.6, Z_PUITS))
    for i in range(20):
        o0, o1 = math.tau * i / 20, math.tau * (i + 1) / 20
        poutre(c + Vector((math.cos(o0), math.sin(o0), 0)) * 1.25, c + Vector((math.cos(o1), math.sin(o1), 0)) * 1.25, 0.2, 0.16, "Rouille",
               haut=(math.cos(o0), math.sin(o0), 0), biseau=0.0, petite=False)
    for i in range(6):
        o = math.tau * i / 6
        poutre(c, c + Vector((math.cos(o), math.sin(o), 0)) * 1.25, 0.1, 0.1, "Rouille", haut=(0, 0, 1), biseau=0.0, petite=False)
    cylindre(c - Vector((0, 0, 1.6)), c + Vector((0, 0, 1.6)), 0.12, 0.12, "Fer", cotes=8, petite=False)
    # Le treuil du palier haut, son câble, et la benne restée en l'air.
    depart = treuil(4.55, 0, -31.35, 0, 1.6)
    corde(depart, c + Vector((-1.25, 0.1, 0.0)), 0.03, 0.4, n=10)
    corde(c + Vector((1.25, 0, 0)), (7.25, -4.6, Z_PUITS), 0.03, 0.0, n=4)
    with cadre(7.25, -7.4, Z_PUITS, ry=25, rz=7):
        for s in (-1, 1):
            for t in (-1, 1):
                boite((s * 0.8, 1.2, t * 0.8), (0.12, 2.4, 0.12), "Rouille", petite=False)
                poutre((s * 0.8, 2.35, t * 0.8), (0, 2.85, 0), 0.05, 0.05, "Fer", petite=False)
            for h in (0.1, 1.0, 2.35):
                boite((s * 0.8, h, 0), (0.1, 0.1, 1.7), "Rouille", petite=False)
                boite((0, h, s * 0.8), (1.7, 0.1, 0.1), "Rouille", petite=False)
        for i in range(5):
            boite((-0.64 + i * 0.32, 0.12, 0), (0.3, 0.08, 1.6), "Planche", petite=False)
        tas(0, 0.15, 0, 0.6, 0.5, "Minerai", 18, au_sol=False)
        lampe_pendue(0.0, 2.8, 0.0, 0.2, 1.1)
    # Le fond, qu'on devine : des cristaux, une eau noire, des bois tombés.
    for x, z, n, t in ((-9, -37, (0.2, 1, 0.1), 3.4), (9, -55, (-0.2, 1, 0), 3.8), (-13, -53, (0.5, 1, 0), 2.6), (12, -38, (-0.3, 1, -0.2), 2.4),
                       (1, -45, (0.1, 1, 0.1), 2.0)):
        amas(x, FOND_DU_PUITS, z, n, t, 11)
    for x, y, z, n, t in ((-15.7, -22, -48, (1, 0.5, 0), 1.7), (15.7, -19, -43, (-1, 0.6, 0.1), 1.5), (4, -24, -61.7, (0.1, 0.6, 1), 1.6),
                          (-8, -19, -30.3, (0, 0.5, -1), 1.2)):
        amas(x, y, z, n, t, 8)
    for i in range(9):
        x, z = random.uniform(-10, 10), random.uniform(-56, -36)
        poutre((x, FOND_DU_PUITS + 0.2, z), (x + random.uniform(-3, 3), FOND_DU_PUITS + random.uniform(0.3, 2.2), z + random.uniform(-3, 3)), 0.3, 0.3,
               petite=False)
    # Ce que les mineurs ont laissé, contre les murs.
    B.tonneau(-15.2, 0, -30.8)
    B.caisse(-9.2, 0, -30.7, 1.0, 0.7, 0.8, 3, "Minerai")
    pioche(-10.4, 0, -30.35, 180)
    pelle(-7.8, 0, -30.35, 180)
    B.tonneau(9.0, -12, -30.7)
    B.caisse(10.4, -12, -30.7, 1.0, 0.7, 0.8, -4)
    tas(6.2, -12, -30.9, 0.9, 0.6, "Minerai", 24)
    seau(3.4, -14, -61.2, 0.28)
    pioche(-3.1, -14, -61.75, 0)
    echelle((-15.7, -14, -45.5), (-15.55, -2.6, -45.5), 0.55)
    echelle((15.7, -30, -50), (15.6, -10.8, -50), 0.55, 0.25)
    corde((-6, 9.0, Z_PUITS + 1.5), (-6, -3.5, Z_PUITS + 1.5), 0.028)
    chaine((-3, 9.0, Z_PUITS - 1.5), (-3, 1.5, Z_PUITS - 1.5), 0.05)
    # La voie s'arrête au bord : un heurtoir, un wagonnet basculé contre le garde-corps.
    rails(-33.2, -30.1, 0, 0.0)
    boite((0, 0.55, -33.5), (2.0, 0.3, 0.3), "BoisSombre", biseau=0.03, petite=False)
    marqueur("Jour", 0, 11.2, Z_PUITS)


# --- 3. La galerie noire -------------------------------------------------------------------

def la_galerie():
    lieu("Galerie")
    # Les premiers cristaux ont percé la houille.
    FILONS.extend([(Vector((3.8, -14.5, -87.5)), 3.5), (Vector((-2.4, -14.3, -76)), 2.6), (Vector((27.8, -15.5, -83)), 3.6),
                   (Vector((21.6, -17.5, -101)), 3.0), (Vector((12, -13.4, -88.4)), 2.6)])
    couloirs = [((0, -14, -63), (0, -16, -81)), ((5, -16, -86), (19, -18, -86)), ((24, -18, -91), (24, -20, -109))]
    for i, (p, q) in enumerate(couloirs):
        couloir_solide(p, q, 5.0, 4.5)
        boyau(p, q, 5.0, 4.5, "Houille", 0.35, mur=2.2)
    etais_du_couloir((0, -14, -63), (0, -16, -81), 5.0, 4.5, 3.0, True, 0.3, (1, 4))
    etais_du_couloir((5.2, -16, -86), (18.8, -18, -86), 5.0, 4.5, 2.8, True, 0.3, (2,))
    etais_du_couloir((24, -18, -91), (24, -20, -109), 5.0, 4.5, 3.0, True, 0.3, (2, 5))
    for a, b, trous, bouches in (
            ((-4, -16, -90), (4, -11.5, -82), {"sud": [(-2.5, 2.5, -16, -11.5)], "est": [(-88.5, -83.5, -16, -11.5)]},
             [("ouest", -86.0)]),
            ((20, -18, -90), (28, -13.5, -82), {"ouest": [(-88.5, -83.5, -18, -13.5)], "nord": [(21.5, 26.5, -18, -13.5)]},
             [("est", -86.0)])):
        salle_solide(a, b, trous)
        visibles = {k: list(v) for k, v in trous.items()}
        for mur, z in bouches:
            visibles.setdefault(mur, []).append((z - 1.3, z + 1.3, a[1], a[1] + 2.9))
            bouche(a[0] if mur == "ouest" else b[0], a[1], z, 90 if mur == "ouest" else -90)
        coque(a, b, visibles, arrondi=1.0, libre=0.3, pas=0.5, matiere="Houille", dome=0.6)
        sol((a[0], a[2]), (b[0], b[2]), a[1], humide=0.45, pas=0.5)
    # La voie, qui suit les coudes tant bien que mal.
    rails_en_pente((0, -14, -62.2), (0, -16, -81))
    rails_en_pente((0, -16, -81), (0, -16, -84.6))
    rails_en_pente((4.0, -16, -86), (5, -16, -86))
    rails_en_pente((5, -16, -86), (19, -18, -86))
    rails_en_pente((24, -18, -88.6), (24, -18, -91))
    rails_en_pente((24, -18, -91), (24, -20, -109))
    # Les coudes : une lanterne, un wagonnet abandonné, des étançons.
    lampe_pendue(0.4, -11.7, -86, 0.6, 1.2)
    lampe_pendue(24, -13.7, -86, 0.6, 1.2)
    wagonnet(-2.7, -16, -83.7, 38, "Charbon")
    B.caisse(2.9, -16, -89.2, 1.0, 0.7, 0.8, 6, "Charbon")
    tas(-2.7, -16, -89.0, 1.0, 0.7, "Charbon", 34)
    tas(26.9, -18, -89.1, 1.0, 0.7, "Charbon", 30)
    tas(21.2, -18, -83.0, 0.9, 0.6, "Charbon", 26)
    B.tonneau(22.6, -18, -82.7)
    for x, z in ((27.3, -83.0), (3.3, -83.0)):
        y = -18 if x > 10 else -16
        for k in range(2):
            boite((x - k * 0.5, y + 2.2, z), (0.26, 4.5, 0.26), "BoisSombre", rz=random.uniform(-3, 3), biseau=0.03, petite=False)
        solide((x - 0.65, y, z - 0.15), (x + 0.15, y + 3, z + 0.15))
    # Outils lâchés, lampes éteintes, éboulements au pied des parois.
    pioche(-2.35, -14.75, -70, 90)
    pelle(2.35, -15.3, -75.2, 270)
    pioche(10, -16.75, -88.35, 0)
    pioche(26.35, -19.3, -103, 270)
    seau(-2.0, -15.55, -77.4)
    seau(26.0, -18.65, -97.0)
    for x, y, z, r in ((2.2, -14.55, -68.2, 0.6), (-2.3, -15.2, -73.4, 0.7), (8.5, -16.5, -83.8, 0.6), (16.0, -17.55, -88.3, 0.7), (21.8, -18.7, -97.4, 0.7),
                       (26.2, -19.6, -106, 0.7)):
        eboulis(x, y, z, r, 11, 0.32, "Houille")
    for x, y, z, n, t in ((3.95, -15.6, -88.6, (-1, 0.7, 0.2), 0.7), (-2.55, -15.2, -76, (1, 0.6, 0), 0.6), (27.9, -17.2, -83.2, (-1, 0.5, -0.3), 0.8),
                          (21.55, -18.9, -101, (1, 0.6, 0), 0.65), (12, -16.6, -88.5, (0, 0.6, 1), 0.6), (26.45, -18.0, -94.5, (-1, 0.4, 0), 0.5)):
        amas(x, y, z, n, t, 7)
    gravats((-2.3, -81), (2.3, -63), lambda z: -14 - 2 * (-63 - z) / 18, 70)
    gravats((21.7, -109), (26.3, -91), lambda z: -18 - 2 * (-91 - z) / 18, 70)
    gravats((-3.8, -89.8), (3.8, -82.2), -16.0, 40)
    gravats((20.2, -89.8), (27.8, -82.2), -18.0, 40)


# --- 4. La grande veine ----------------------------------------------------------------------

def la_veine():
    lieu("Veine")
    a, b = (4, -23, -150), (44, -6, -110)
    trous = {"sud": [(21.5, 26.5, -20, -15.5)], "nord": [(21, 27, -23, -18)]}
    salle_solide(a, b, trous)
    # La veine traverse toute la caverne, de l'ouest à l'est, par la voûte.
    for i in range(15):
        t = i / 14
        FILONS.append((Vector((4 + 40 * t, -23 + 17.5 * math.sin(math.pi * min(1, max(0, t))) ** 0.45, -146 + 15 * t)), 5.5))
    FILONS.extend([(Vector((6, -20, -128)), 6), (Vector((43, -19, -146)), 6), (Vector((44, -16, -116)), 5)])
    bouches = [("ouest", -138.0, -23.0), ("est", -138.0, -23.0), ("ouest", -114.5, -20.0), ("est", -114.5, -20.0)]
    visibles = {k: list(v) for k, v in trous.items()}
    for mur, z, y in bouches:
        visibles.setdefault(mur, []).append((z - 1.3, z + 1.3, y, y + 2.9))
        bouche(4 if mur == "ouest" else 44, y, z, 90 if mur == "ouest" else -90)
    for mur in ("ouest", "est"):
        visibles[mur].sort()
    coque(a, b, visibles, arrondi=5.0, libre=1.5, pas=0.85, humide=0.3, dome=2.2)
    sol((4, -150), (44, -122), -23.0, humide=0.35, pas=0.8)
    sol((4, -122.35), (44, -110), -20.0, humide=0.3, pas=0.8, debord=0.0)
    solide((4, -23, -122), (44, -20, -110))
    # Le front du niveau haut : une falaise de trois mètres, taillée.
    for x0, x1 in ((3.6, 19.2), (28.8, 44.4)):
        def front(u, v, x0=x0, x1=x1):
            p = Vector((x0 + (x1 - x0) * u, -23.3 + 3.32 * v, -122.0))
            return p + Vector((0, 0, -0.06 - 0.32 * (1 - v) * (0.7 + bruit(p.x * 0.5, p.y * 0.8, 1, 3)) - 0.18 * abs(bruit(p.x * 1.3, p.y * 1.3, 2, 2)) * (1 - v)))
        with rangement("Roche_Veine"):
            B.grille(front, max(2, round((x1 - x0) / 0.5)), 7, "RocheMine", vers=(0, 0, -1), couleur=lambda p: couleur_de_roche(p, 0.2))
        # Le bord se voit : des pierres claires et une lisse de bois, basse.
        n = round((x1 - x0) / 1.15)
        for i in range(n):
            x = x0 + 0.5 + (x1 - x0 - 1) * i / (n - 1)
            caillou((x, -19.98, -121.8 + random.uniform(-0.1, 0.15)), (random.uniform(0.25, 0.5), 0.16, 0.22), "PierreTaille", finesse=1, petite=True)
    # La rampe large, en terre tassée sur des rondins.
    rampe_solide((24, -20, -122), (24, -23, -131), 10.0)

    def rampe(u, v):
        z = -121.6 - 9.6 * v
        y = -20 - 3 * max(0.0, min(1.0, (-122 - z) / 9.0))
        p = Vector((19 + 10 * u, y, z))
        return p + Vector((0, bosse_du_sol(p) + 0.01, 0))
    with rangement("Sol_Veine"):
        B.grille(rampe, 16, 16, "SolMine", couleur=lambda p: couleur_de_roche(p, 0.2))
    for i in range(9):
        z = -122.6 - i
        cylindre((19.1, -20.06 - i / 3 - 0.2, z), (28.9, -20.06 - i / 3 - 0.2, z), 0.12, 0.12, "BoisSombre", cotes=8, petite=False)
    for x0, s in ((19.0, 1), (28.5, -1)):
        solide((x0, -23, -127), (x0 + 0.5, -21.8, -122))
        x = x0 + (0.0 if s > 0 else 0.5)
        for k in range(7):
            z = -122.4 - k * 1.25
            h = -20 - (k * 1.25 + 0.4) / 3
            boite((x - s * 0.1, (h - 23.1) / 2 + 0.1, z), (0.26, h + 23.3, 0.26), "BoisSombre", biseau=0.03, jeu=0.02, petite=False)
        for k in range(8):
            y = -22.85 + k * 0.36
            longueur = min(9.0, (-20.1 - y) * 3)
            if longueur > 0.6:
                boite((x, y, -122 - longueur / 2), (0.1, 0.33, longueur), "Planche", biseau=0.012, petite=False)
    # Les rochers de la maquette, à leur place et à leur taille.
    for (x, y, z), cote in (((12, -23, -138), 4.0), ((35, -23, -140), 5.0), ((14, -20, -116), 3.0)):
        with cadre(x, y, z, ry=math.degrees(0.5)):
            solide((-cote / 2, 0, -cote / 2), (cote / 2, 5.0, cote / 2))
            caillou((0, 1.9, 0), (cote * 0.56, 3.1, cote * 0.56), "RocheMine", bosses=0.17, finesse=5, petite=False)
            for k in range(5):
                o = math.tau * k / 5 + 0.4
                caillou((math.cos(o) * cote * 0.42, 0.45, math.sin(o) * cote * 0.42), (cote * 0.24, 0.8, cote * 0.22), "RocheMine", bosses=0.2, finesse=3,
                        petite=False)
            amas(cote * 0.1, 4.6, -cote * 0.05, (0.15, 1, 0.1), 1.5, 10)
            amas(cote * 0.44, 1.9, cote * 0.3, (1, 0.7, 0.4), 0.9, 6, lueur=False)
            amas(-cote * 0.44, 2.2, -cote * 0.3, (-1, 0.6, -0.3), 0.8, 6, lueur=False)
    # La veine : des géants qui percent les parois et pendent de la voûte.
    for x, y, z, n, t in (
            (4.3, -21.5, -146, (1, 0.7, 0.3), 3.0), (4.2, -16, -143, (1, 0.2, 0.1), 3.4), (6.0, -11.5, -142.5, (0.9, -0.3, 0.1), 3.0),
            (43.7, -21.6, -132, (-1, 0.7, -0.1), 3.0), (43.8, -16.5, -131, (-1, 0.1, 0.1), 3.6), (42.0, -11.5, -131.5, (-0.9, -0.3, 0), 3.2),
            (12, -5.6, -142, (0.2, -1, 0), 3.4), (19, -4.2, -139.5, (0.1, -1, 0.1), 3.8), (27, -4.0, -137, (-0.1, -1, 0), 4.4), (35, -4.8, -134, (-0.2, -1, 0.1), 3.6),
            (23, -4.6, -128, (0, -1, 0.2), 2.4), (6, -22.9, -127, (0.5, 1, -0.2), 2.0), (42.6, -22.9, -147.5, (-0.6, 1, 0.5), 2.4),
            (43.6, -18.6, -119.5, (-1, 0.6, 0), 1.6), (5.0, -19.9, -120.4, (0.5, 1, 0), 1.3), (30.5, -22.9, -149.4, (0, 0.9, 1), 1.6),
            (15.5, -22.9, -149.3, (0.2, 0.9, 1), 1.8)):
        amas(x, y, z, n, t, 13)
    for x, y, z, r in ((7.2, -23, -127.6, 0.9), (41.6, -23, -146.6, 1.1)):
        rocher(x, y, z, r)
    # Le front de taille : un échafaudage, des paniers, des pioches plantées.
    with cadre(33.5, -23, -148.6):
        for x in (-2.2, 0, 2.2):
            for z in (-0.6, 0.9):
                boite((x, 2.3, z), (0.18, 4.6, 0.18), "BoisSombre", biseau=0.02, petite=False)
        for h in (2.0, 4.1):
            for k in range(5):
                boite((0, h, -0.5 + k * 0.32), (4.9, 0.07, 0.3), "Planche", ry=random.uniform(-0.8, 0.8), petite=False)
            boite((0, h - 0.12, -0.6), (4.8, 0.16, 0.14), "BoisSombre", petite=False)
            boite((0, h - 0.12, 0.9), (4.8, 0.16, 0.14), "BoisSombre", petite=False)
        poutre((-2.2, 0.2, 0.98), (0, 2.0, 0.98), 0.12, 0.08, petite=False)
        poutre((2.2, 0.2, 0.98), (0, 2.0, 0.98), 0.12, 0.08, petite=False)
        echelle((-1.2, 0, 1.6), (-1.2, 2.3, 1.0), 0.5, 0)
        lampe_pendue(1.4, 2.0, 1.0, 0.1, 1.1)
        seau(1.2, 2.05, 0.3)
        solide((-2.4, 0, -0.8), (2.4, 4.2, 1.1))
    # La voie qui descend la rampe, les wagonnets chargés de cristal.
    rails_en_pente((24, -20, -109), (24, -20, -122))
    rails_en_pente((24, -20, -122), (24, -23, -131))
    rails_en_pente((24, -23, -131), (24, -23, -150.6))
    wagonnet(33.0, -20, -113.2, 90, "Minerai")
    wagonnet(16.5, -23, -146.4, 62, None, renverse=True)
    for k in range(4):
        cristal((32.4 + k * 0.4, -18.75, -113.2 + random.uniform(-0.3, 0.3)), (random.uniform(-0.6, 0.6), 1, random.uniform(-0.6, 0.6)), 0.6, 0.09)
    for x, y, z in ((8.0, -23, -133.0), (40.3, -23, -127.4)):
        tas(x, y, z, 1.7, 1.2, "Minerai", 44)
    for x, z in ((38.6, -112.2), (39.8, -111.9), (10.2, -111.8)):
        B.caisse(x, -20, z, 1.0, 0.75, 0.8, random.uniform(-15, 15), "Minerai")
    B.tonneau(40.9, -20, -111.6)
    treuil(9.0, -20, -120.0, 180, 1.8)
    for x, y, z, ry in ((8.0, -20, -110.45, 180), (8.6, -20, -110.45, 180), (36.8, -20, -110.45, 180)):
        pioche(x, y, z, ry)
    for x, z in ((20.3, -133.5), (28.8, -143.2)):
        with cadre(x, -23, z, ry=random.uniform(0, 360), rx=24):        # Plantées dans le sol, abandonnées.
            cylindre((0, 0.02, 0), (0, 0.98, 0), 0.024, 0.028, "Bois", cotes=6, petite=True)
            poutre((0, -0.02, -0.3), (0, 0.06, 0), 0.03, 0.045, "Fer", petite=True)
            poutre((0, 0.06, 0), (0, -0.02, 0.3), 0.03, 0.045, "Fer", petite=True)
    # Des étançons géants le long des murs, les lanternes du poste.
    for x, z, y in ((9.5, -121.2, -20), (38.5, -121.2, -20)):
        lampe_sur_poteau(x, y, z, 180, 2.6)
    for x, z, vers in ((19.0, -121.7, 160), (29.0, -121.7, 200)):
        lampe_sur_poteau(x, -20, z, vers, 2.6)
    for x, z, vers in ((20.6, -147.0, 20), (27.4, -147.0, -20), (17.6, -131.0, 45), (30.4, -131.0, -45)):
        lampe_sur_poteau(x, -23, z, vers, 2.6)
    for s in (-1, 1):
        lampe_murale(24 + s * 3.4, -17.4, -110.05, 180)
        lampe_murale(24 + s * 3.8, -20.2, -149.95, 0)
    with cadre(24, -20, -110.1):
        etai(0, 0, 5.3, 4.7, 0.42, fer=True)
    with cadre(24, -23, -149.9):
        etai(0, 0, 6.3, 5.2, 0.46, fer=True)
    for x, z, r in ((6.2, -148.2, 1.3), (42.5, -124.0, 1.1), (5.2, -111.2, 0.9), (42.7, -111.0, 0.9), (22, -149.6, 0.5)):
        eboulis(x, -20 if z > -122 else -23, z, r, 16, 0.55)
    gravats((4.5, -149.5), (43.5, -123), -23.0, 260)
    gravats((4.5, -121), (43.5, -110.4), -20.0, 130)
    # La descente vers la fonderie : l'air y devient rouge.
    p, q = (24, -23, -151), (24, -27, -166)
    couloir_solide(p, q, 6.0, 5.0)
    boyau(p, q, 6.0, 5.0, mur=2.6, humide=0.05)
    etais_du_couloir(p, q, 6.0, 5.0, 3.0, planches=0.35, lanternes=(1, 4))
    rails_en_pente((24, -23, -150.6), p)
    rails_en_pente(p, q)
    gravats((21.3, -166), (26.7, -151), lambda z: -23 - 4 * (-151 - z) / 15, 50)


# --- 5. La fonderie ------------------------------------------------------------------------------

def la_fonderie():
    lieu("Fonderie")
    d = 15.0
    fx, fy, fz = FONDERIE
    a, b = (fx - d, fy, fz - d), (fx + d, fy + 13, fz + d)
    trous = {"sud": [(21, 27, -27, -22)]}
    salle_solide(a, b, trous)
    coque((a[0] - 0.35, a[1], a[2] - 0.35), (b[0] + 0.35, b[1] + 0.2, b[2] + 0.35), trous, arrondi=3.0, libre=0.8, pas=0.75, humide=0.0, dome=1.4)
    with cadre(fx, fy, fz):
        sol((-d, -d), (d, d), 0.0, "Dalle", pas=2.0, humide=0.05, plat=True)
        # Le bas des murs est bâti : un soubassement de briques, une corniche.
        for ry, trou in ((0, False), (90, False), (180, True), (-90, False)):
            with cadre(0, 0, 0, ry=ry):
                for x0, x1 in (((-15.2, -3.05), (3.05, 15.2)) if trou else ((-15.2, 15.2),)):
                    boite(((x0 + x1) / 2, 1.5, -d - 0.12), (x1 - x0, 3.3, 0.35), "Brique", petite=False, teinte=0.5)
                    boite(((x0 + x1) / 2, 3.25, -d - 0.02), (x1 - x0, 0.3, 0.6), "PierreTaille", biseau=0.05, petite=False)
                    boite(((x0 + x1) / 2, 0.14, -d - 0.02), (x1 - x0, 0.3, 0.46), "PierreTaille", biseau=0.04, petite=False)
        # Les quatre piliers : maçonnés, cerclés de fer. Le boss peut les casser :
        # chacun est un objet à part (Pilier1_Fonderie...), et c'est Godot qui le
        # rend solide (voir `pilier_fonderie.gd`).
        for i, (sx, sz) in enumerate(PILIERS):
            with cadre(sx * 8, 0, sz * 8), rangement("Pilier%d_Fonderie" % (i + 1)):
                un_pilier()
                with cadre(0, 0, 0, ry=0 if sz < 0 else 180):
                    lampe_murale(0, 3.4, 1.02, 0)
                # Une chaîne d'attache, au pied : on y pendait les gueuses.
                chaine((-sx * 1.16, 2.5, 0), (-sx * 1.18, 1.0, 0.1), 0.045)
        # Les poutres du plafond et le pont roulant, avec sa cuve pendue.
        for z in (-8, 8):
            boite((0, 11.9, z), (30, 0.8, 0.8), "BoisSombre", biseau=0.05, petite=False)
        for x in (-8, 8):
            boite((x, 11.2, 0), (0.55, 0.7, 30), "Rouille", biseau=0.03, petite=False)
        for x, z, h, plein in ((-3.4, -9.4, 5.6, True), (10.9, 5.6, 6.4, False)):
            boite((0, 11.0, z), (17.4, 0.6, 0.7), "Rouille", biseau=0.04, petite=False)
            boite((x, 10.5, z), (1.4, 0.6, 1.2), "Fer", biseau=0.04, petite=False)
            for s in (-1, 1):
                chaine((x + s * 0.5, 10.3, z), (x + s * 0.95, h + 1.7, z), 0.06)
            cuve(x, h, z, plein)
        # Le haut fourneau : la maquette donne son volume (10 × 10 × 2,5 m).
        solide((-5, 0, -d), (5, 10, -d + 2.5))
        haut_fourneau(-d)
        # Les coulées dans les murs, et leurs bacs.
        for s in (-1, 1):
            with cadre(s * d, 0, 0, ry=-s * 90):
                boite((0, 5.4, 0.02), (1.5, 9.4, 0.22), "Fonte", petite=False)
                for t in (-1, 1):
                    boite((t * 1.1, 5.4, 0.1), (0.75, 10.4, 0.7), "PierreTaille", biseau=0.06, petite=False)
                boite((0, 10.6, 0.15), (3.2, 0.8, 0.9), "PierreTaille", biseau=0.06, petite=False)
                boite((0, 0.3, 0.75), (3.0, 0.7, 1.7), "PierreTaille", biseau=0.05, petite=False)
                boite((0, 0.6, 0.75), (2.2, 0.16, 1.1), "Fonte", petite=False)
                solide((-1.5, 0, 0), (1.5, 0.75, 1.6))
                marqueur("Coulee_", 0, 2.2, 1.6)
        # La rigole qui part du fourneau s'est figée : du métal mort entre deux pierres.
        for z0, z1 in ((-12.2, -9.0),):
            boite((0, -0.02, (z0 + z1) / 2), (0.9, 0.08, z1 - z0), "Fonte", petite=False)
            for s in (-1, 1):
                boite((s * 0.62, 0.04, (z0 + z1) / 2), (0.32, 0.16, z1 - z0), "PierreTaille", biseau=0.03, petite=False)
        # Le milieu reste libre pour le combat : tout est rangé le long des murs.
        for x, z, ry in ((-12.7, -10.8, 0), (-12.7, 8.6, 0), (12.8, -10.4, 0)):
            moules(x, z, ry)
        cuve(-12.6, 0.0, 12.0, False, posee=True)
        cuve(12.4, 0.0, 11.8, False, posee=True)
        for x, z in ((12.9, 9.0), (13.4, 7.4)):
            lingots(x, z)
        tas(-12.4, 0, -13.0, 1.6, 1.3, "Charbon", 40)
        tas(12.6, 0, -13.0, 1.6, 1.2, "Minerai", 40)
        wagonnet(-7.2, 0, 13.2, 90, "Charbon")
        soufflet(8.6, -12.6)
        for x, z in ((-6.0, 13.9), (6.2, 13.9), (-13.8, 4.6), (13.8, -4.8)):
            brasero(x, z)
        for i in range(4):
            pelle(-10.0 + i * 0.45, 0, -14.65, 0) if i % 2 else pioche(-10.0 + i * 0.45, 0, -14.65, 0)
        for x, y, z, n, t in ((-14.8, 0.0, 14.5, (0.6, 1, -0.6), 1.0), (14.8, 0, -14.7, (-0.6, 1, 0.6), 0.9)):
            amas(x, y, z, n, t, 8)
        marqueur("BossSol", 0, 0, 0)
        rails_en_pente((0, 0, 15.8), (0, 0, 11.5))
        with cadre(0, 0, d - 0.1):
            etai(0, 0, 6.4, 5.3, 0.5, fer=True)
        gravats((-14.5, -14), (14.5, 14.5), 0.0, 120)


def un_pilier():
    boite((0, 6.5, 0), (2.0, 13.4, 2.0), "PierreMur", biseau=0.12, petite=False, teinte=0.5)
    le_pied_du_pilier()
    for h in (2.6, 5.4, 8.6):
        un_cerclage(h)
    boite((0, 11.4, 0), (2.5, 0.5, 2.5), "PierreTaille", biseau=0.08, petite=False)


def le_pied_du_pilier():
    boite((0, 0.35, 0), (2.5, 0.75, 2.5), "PierreTaille", biseau=0.08, petite=False)
    boite((0, 0.9, 0), (2.24, 0.4, 2.24), "PierreTaille", biseau=0.08, petite=False)


def un_cerclage(h):
    boite((0, h, 0), (2.12, 0.26, 2.12), "Rouille", biseau=0.03, petite=False)
    for t in (-1, 1):
        for k in (-1, 1):
            boite((t * 0.7, h, k * 1.08), (0.13, 0.13, 0.1), "Fer")
            boite((k * 1.08, h, t * 0.7), (0.1, 0.13, 0.13), "Fer")


# --- Le pilier cassé --------------------------------------------------------------

BAS_DE_LA_CASSE, HAUT_DE_LA_CASSE = 1.5, 9.3     # Entre les deux, tout tombe.


def eclater(mini, maxi, germes):
    """Découpe une boîte en éclats : à chaque germe, ce qui est plus près de lui
    que des autres (cellules de Voronoï). Rend une liste de (points, faces)."""
    eclats = []
    for g in germes:
        b = bmesh.new()
        bmesh.ops.create_cube(b, size=1.0)
        for v in b.verts:
            v.co = Vector([(mini[k] + maxi[k]) / 2 + v.co[k] * (maxi[k] - mini[k]) for k in range(3)])
        for autre in germes:
            if autre is g or not b.verts:
                continue
            bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(g + autre) / 2,
                                   plane_no=autre - g, clear_outer=True)
            bord = [a for a in b.edges if a.is_boundary]
            if bord:
                bmesh.ops.contextual_create(b, geom=bord)
        if len(b.verts) > 3:
            b.verts.index_update()
            eclats.append(([v.co.copy() for v in b.verts], [[v.index for v in f.verts] for f in b.faces]))
        b.free()
    return eclats


def le_pilier_casse():
    """Un fichier à part, `pilier_casse.glb`, avec l'origine au pied du pilier :
    la Souche et le Moignon restent en place, les Bloc_xx et les Cercle_x tombent."""
    random.seed(77)
    germes = [Vector((random.uniform(-0.95, 0.95), 0.55 + i * 0.43 + random.uniform(-0.35, 0.35), random.uniform(-0.95, 0.95)))
              for i in range(24)]
    bas, haut = (-1.0, -0.2, -1.0), (1.0, 11.0, 1.0)
    blocs = 0
    for points, faces in eclater(bas, haut, germes):
        y = sum(p.y for p in points) / len(points)
        nom = "Souche" if y < BAS_DE_LA_CASSE else "Moignon" if y > HAUT_DE_LA_CASSE else "Bloc_%02d" % blocs
        blocs += nom.startswith("Bloc")
        centre = sum(points, Vector()) / len(points)
        for face in faces:
            # Le parement garde ses pierres ; l'intérieur est brut.
            coins = [points[i] for i in face]
            dehors = any(all(abs(p[k] - m[k]) < 1e-3 for p in coins) for k in (0, 2) for m in (bas, haut))
            n = (coins[1] - coins[0]).cross(coins[2] - coins[0])
            if n.dot(sum(coins, Vector()) / len(coins) - centre) < 0:
                coins.reverse()
            with rangement(nom):
                piece(coins, [tuple(range(len(coins)))], "PierreMur" if dehors else "CoeurDePierre", fermee=False, teinte=0.5)
    with rangement("Souche"):
        le_pied_du_pilier()
    with rangement("Moignon"):
        boite((0, 12.0, 0), (2.0, 2.4, 2.0), "PierreMur", biseau=0.12, petite=False, teinte=0.5)
        boite((0, 11.4, 0), (2.5, 0.5, 2.5), "PierreTaille", biseau=0.08, petite=False)
    for i, h in enumerate((2.6, 5.4, 8.6)):
        with rangement("Cercle_%d" % i):
            un_cerclage(h)
    print("[mine] pilier cassé : %d blocs" % blocs)


def cuve(x, y, z, pleine, posee=False):
    """Une cuve de coulée en fer, son bec, ses tourillons."""
    with cadre(x, y, z, ry=random.uniform(-15, 15), rz=0 if posee else random.uniform(-4, 4)):
        for (h0, r0), (h1, r1) in zip(((0.0, 0.62), (0.25, 0.85), (1.5, 1.05)), ((0.25, 0.85), (1.5, 1.05), (1.62, 1.12))):
            cylindre((0, h0, 0), (0, h1, 0), r0, r1, "Rouille", cotes=20, petite=False, bouts=h0 == 0.0)
        cylindre((0, 1.62, 0), (0, 0.5, 0), 0.98, 0.75, "Noir", cotes=20, petite=False, bouts=False)
        cylindre((0, 1.3, 0), (0, 1.34, 0), 0.99, 0.99, "Fonte" if pleine else "Charbon", cotes=20, petite=False)
        for h in (0.55, 1.2):
            cylindre((0, h, 0), (0, h + 0.12, 0), 0.94 + h * 0.08, 0.96 + h * 0.08, "Fer", cotes=20, petite=False, bouts=False)
        for s in (-1, 1):
            cylindre((s * 0.95, 1.15, 0), (s * 1.3, 1.15, 0), 0.1, 0.1, "Fer", cotes=8, petite=False)
        poutre((0, 1.62, 0.95), (0, 1.72, 1.35), 0.4, 0.08, "Rouille", petite=False)
        if posee:
            solide((-1.0, 0, -1.0), (1.0, 1.6, 1.0))
        elif pleine:
            marqueur("Coulee_", 0, 2.2, 0)


def haut_fourneau(z):
    with cadre(0, 0, z):
        # Le corps : trois étages qui se resserrent, en brique, tenus par des fers.
        for l, h0, h1, p in ((10.0, 0, 3.6, 2.5), (8.6, 3.6, 7.0, 2.2), (7.0, 7.0, 10.4, 1.9), (5.0, 10.4, 13.4, 1.6)):
            boite((0, (h0 + h1) / 2, p / 2 - 0.2), (l, h1 - h0, p + 0.4), "Brique", biseau=0.05, petite=False, teinte=0.5)
            boite((0, h1 - 0.12, p / 2 - 0.15), (l + 0.3, 0.32, p + 0.6), "PierreTaille", biseau=0.05, petite=False)
            for s in (-1, 1):
                for k in (0.32, 0.92):
                    boite((s * l / 2 * k, (h0 + h1) / 2, p + 0.03), (0.22, h1 - h0, 0.14), "Rouille", petite=False)
            boite((0, h0 + (h1 - h0) * 0.55, p + 0.05), (l + 0.1, 0.2, 0.16), "Rouille", petite=False)
        # La gueule : une arche de pierre, la fonte qui rougeoie derrière la grille.
        boite((0, 1.55, 2.44), (3.4, 2.5, 0.16), "Fonte", petite=False)
        for i in range(9):
            o = math.pi * i / 8
            with cadre(math.cos(o) * 1.95, 1.75 + math.sin(o) * 1.35, 2.62, rz=math.degrees(o) - 90):
                boite((0, 0, 0), (0.72, 0.6, 0.6), "PierreTaille", biseau=0.05, jeu=0.02, petite=False)
        for s in (-1, 1):
            boite((s * 1.95, 0.85, 2.62), (0.62, 1.75, 0.6), "PierreTaille", biseau=0.05, petite=False)
        for i in range(6):
            boite((-1.3 + i * 0.52, 1.5, 2.6), (0.09, 2.7, 0.09), "Fer", petite=False)
        for h in (0.8, 2.0):
            boite((0, h, 2.62), (3.3, 0.1, 0.1), "Fer", petite=False)
        for s in (-1, 1):
            boite((s * 3.6, 5.2, 2.2), (0.8, 1.1, 0.12), "Fonte", petite=False)
            boite((s * 3.6, 5.2, 2.28), (0.08, 1.2, 0.08), "Fer", petite=False)
            boite((s * 3.6, 5.85, 2.3), (1.2, 0.25, 0.3), "PierreTaille", biseau=0.03, petite=False)
            # Les gros tuyaux de soufflerie.
            cylindre((s * 5.0, 2.4, 1.2), (s * 7.2, 2.4, 1.2), 0.34, 0.34, "Rouille", cotes=14, petite=False)
            cylindre((s * 7.2, 2.4, 1.2), (s * 7.2, 9.5, 0.6), 0.34, 0.34, "Rouille", cotes=14, petite=False)
        marqueur("FeuDuFourneau", 0, 1.2, 3.2)


def moules(x, z, ry):
    """Un bac de sable et ses moules, un mètre sur trois."""
    with cadre(x, 0, z, ry=ry):
        for s in (-1, 1):
            boite((s * 0.62, 0.22, 0), (0.12, 0.45, 3.0), "BoisSombre", biseau=0.02, petite=False)
            boite((0, 0.22, s * 1.5), (1.36, 0.45, 0.12), "BoisSombre", biseau=0.02, petite=False)
        boite((0, 0.2, 0), (1.2, 0.34, 2.9), "Charbon", petite=False)
        for k in range(5):
            boite((0, 0.38, -1.12 + k * 0.56), (0.85, 0.07, 0.26), "Fer" if k != 1 else "Fonte", biseau=0.02)
        solide((-0.7, 0, -1.56), (0.7, 0.46, 1.56))


def manteau(x, y, z):
    """Un long manteau pendu à son clou : des plis qui s'évasent vers le bas."""
    long, tour = random.uniform(0.95, 1.15), random.uniform(0, 6)

    def pli(u, v):
        a = math.tau * u
        l = 0.07 + 0.2 * lisse01(0.0, 0.2, v) + 0.05 * v
        creuse = 1 + 0.16 * v * math.sin(a * 7 + tour) + 0.05 * math.sin(a * 3)
        return (x + math.sin(a) * (0.05 + 0.07 * v) * creuse, y - long * v + 0.02 * math.sin(a * 2 + tour) * v, z + math.cos(a) * l * creuse)
    B.grille(pli, 40, 10, "Tissu", vers=(0, 0, 0), petite=False)
    for s in (-1, 1):
        cylindre((x, y - 0.18, z + s * 0.24), (x + 0.03, y - 0.78, z + s * 0.3), 0.075, 0.055, "Tissu", cotes=8, petite=False)


def lingots(x, z):
    for h in range(4):
        for k in range(4 - h):
            if h % 2 == 0:
                boite((x, 0.1 + h * 0.19, z - 0.4 + (k + h / 2) * 0.27), (0.95, 0.17, 0.22), "Fer", ry=random.uniform(-2, 2), biseau=0.03, petite=False)
            else:
                boite((x - 0.3 + (k + 0.5) * 0.25, 0.1 + h * 0.19, z), (0.2, 0.17, 0.9), "Fer", ry=random.uniform(-2, 2), biseau=0.03, petite=False)
    solide((x - 0.5, 0, z - 0.5), (x + 0.5, 0.75, z + 0.6))


def soufflet(x, z):
    """Le grand soufflet du fourneau : deux plateaux de bois, du cuir plissé."""
    with cadre(x, 0, z, ry=90):
        for h, rx in ((0.75, 0), (1.55, -14)):
            boite((0, h, 0), (1.2, 0.12, 2.2), "Bois", rx=rx, biseau=0.03, petite=False)
        for k in range(5):
            t = k / 4
            boite((0, 0.84 + t * 0.55, 0.1), (1.05 + 0.1 * (k % 2), 0.12, 1.9 + 0.12 * (k % 2)), "Tissu", rx=-14 * t, petite=False)
        for sx in (-1, 1):
            for sz in (-1, 1):
                boite((sx * 0.5, 0.36, sz * 0.9), (0.14, 0.74, 0.14), "BoisSombre", petite=False)
        cylindre((0, 0.95, -1.1), (0, 0.95, -1.9), 0.16, 0.08, "Fer", cotes=10, petite=False)
        solide((-0.65, 0, -1.2), (0.65, 1.8, 1.2))


def brasero(x, z):
    B.brasero(x, 0, z)


# --- Construire ------------------------------------------------------------------------------------

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.view.use_translate_new_dataname = False
random.seed(1871)
B.MATIERES["Dalle"] = (0.13, 0.13, 0.14)
B.MATIERES["CoeurDePierre"] = (0.2, 0.2, 0.2)
B.MAT = {}
for nom_, couleur_ in B.MATIERES.items():
    B.MAT[nom_] = bpy.data.materials.new(nom_)
    B.MAT[nom_].diffuse_color = (*couleur_, 1.0)
    B.MAT[nom_].use_nodes = True
    B.MAT[nom_].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*couleur_, 1.0)

l_entree()
le_puits()
la_galerie()
la_veine()
la_fonderie()



def exporter(fichier):
    """Assemble toutes les pièces et les repères en attente dans `fichier`."""
    total, objets = 0, []
    for nom in sorted(B.MORCEAUX):
        objet, triangles = B.assembler(nom, B.MORCEAUX[nom])
        objets.append(objet)
        total += triangles if nom != "Collisions-colonly" else 0
        print("[mine] %-22s %7d triangles, %5d pièces" % (nom, triangles, len(B.MORCEAUX[nom])))
    vers_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    for nom, m in B.REPERES:
        vide = bpy.data.objects.new(nom, None)
        bpy.context.scene.collection.objects.link(vide)
        vide.matrix_world = vers_blender @ m @ vers_blender.inverted()
        objets.append(vide)
    print("[mine] %s : %d triangles, %d repères" % (fichier, total, len(B.REPERES)))
    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(filepath=os.path.join(DOSSIER_SORTIE, fichier), export_format='GLB', export_animations=False,
                              export_yup=True, export_vertex_color='ACTIVE', export_all_vertex_colors=False)
    for objet in objets:
        bpy.data.objects.remove(objet)
    B.MORCEAUX.clear()
    B.REPERES.clear()


exporter("mine.glb")
le_pilier_casse()
exporter("pilier_casse.glb")
