# vertombre_outils.py : la boîte à outils de la ville de la forêt.
#
# Ce fichier ne fabrique rien tout seul : `vertombre.py` s'en sert. Il reprend
# les outils du village (`village_outils.py`, donc aussi ceux de Brumefer) et y
# ajoute ce qui est propre à la forêt : les troncs et les racines, les couronnes
# de feuilles, les ronces, et la charpente des hauteurs (planchers, ponts de
# corde, escaliers, garde-corps).
#
# Tout parle en coordonnées GODOT : x à droite, y vers le HAUT, z vers le sud.
#
# CE QU'ON VOIT ET CE QUI ARRÊTE LE HÉROS sont fabriqués ensemble : chaque outil
# pose aussi ses murs invisibles (`Collisions-colonly`), aux mesures exactes de
# la maquette grise validée le 24 décembre 2026.
#
# LES DEUX VISAGES DE LA VILLE : dans un bloc `with visage("Etouffee"):` (ou
# "Delivree"), les pièces vont dans des objets à part, que Godot enlève quand la
# ville a l'autre visage.

import contextlib
import math
import random

from mathutils import Matrix, Vector, noise

import village_outils as o
from village_outils import kit

kit.MATIERES.update({
    "Ecorce": (0.11, 0.09, 0.065), "EcorceMorte": (0.22, 0.2, 0.18), "Ronce": (0.06, 0.035, 0.03),
    "Rocher": (0.13, 0.13, 0.12), "SolForet": (0.12, 0.09, 0.05), "Rameaux": (0.45, 0.2, 0.04),
    "SousBois": (0.12, 0.16, 0.05), "Lueur": (0.4, 0.8, 0.2), "Champignon": (0.32, 0.2, 0.1),
    "Fiole": (0.35, 0.03, 0.03), "FioleVerte": (0.06, 0.25, 0.08),
})

TAILLE_ECORCE = 2.6         # Combien de mètres couvre la photo d'écorce (comme dans Godot).
PAS = 0.8                   # La distance entre deux anneaux d'un tronc.
HAUT_GARDE_CORPS = 1.2      # Plus haut que le saut du héros (0,96 m).
VISAGE = ""


@contextlib.contextmanager
def visage(nom):
    """Les pièces du bloc n'existent que pour ce visage : "Etouffee" ou "Delivree"."""
    global VISAGE
    avant = VISAGE
    VISAGE = nom + "_"
    morceaux, cartes = kit.MORCEAUX, o.CARTES
    premier = len(kit.REPERES)
    kit.MORCEAUX, o.CARTES = {}, {}
    try:
        yield
    finally:
        a_ranger = (kit.MORCEAUX, morceaux), (o.CARTES, cartes)
        kit.MORCEAUX, o.CARTES = morceaux, cartes
        for neufs, tous in a_ranger:
            for objet, liste in neufs.items():
                tous.setdefault(VISAGE + objet, []).extend(liste)
        kit.REPERES[premier:] = [(VISAGE + repere, m) for repere, m in kit.REPERES[premier:]]
        VISAGE = avant


# --- Les murs invisibles ------------------------------------------------------

def solide_pente(a, b, largeur, epaisseur=0.5):
    """Une dalle en pente : on marche dessus de `a` à `b` (au milieu)."""
    a, b = Vector(a), Vector(b)
    axe = (b - a).normalized()
    cote = Vector((0, 1, 0)).cross(axe).normalized() * largeur / 2
    bas = axe.cross(cote.normalized()) * -epaisseur
    if bas.y > 0:
        bas = -bas
    kit.solide_hexa([a + cote + bas, a - cote + bas, b - cote + bas, b + cote + bas, a + cote, a - cote, b - cote, b + cote])


def solide_garde_corps(a, b):
    """Le mur invisible d'un garde-corps, à plat ou en pente."""
    a, b = Vector(a), Vector(b)
    cote = Vector((0, 1, 0)).cross((b - a).normalized()).normalized() * 0.15
    haut = Vector((0, HAUT_GARDE_CORPS, 0))
    kit.solide_hexa([a + cote, a - cote, b - cote, b + cote, a + cote + haut, a - cote + haut, b - cote + haut, b + cote + haut])


def solide_prisme(contour, bas, haut):
    """Un pilier dont on donne le contour vu de dessus, des points (x, z)."""
    n = len(contour)
    points = [(x, y, z) for y in (bas, haut) for x, z in contour]
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))]
    with kit.rangement("Collisions-colonly"):
        kit.piece(points, faces, "Noir")


# --- Le bois vivant : troncs, racines, branches ---------------------------------

def courbe(points, rayons, pas=PAS):
    """Des points serrés sur une courbe douce qui passe par tous les `points`,
    avec un rayon pour chacun."""
    points = [Vector(p) for p in points]
    fins = []
    for i in range(len(points) - 1):
        a, b = points[i], points[i + 1]
        avant = points[i - 1] if i > 0 else a * 2 - b
        apres = points[i + 2] if i + 2 < len(points) else b * 2 - a
        n = max(1, math.ceil((b - a).length / pas))
        for k in range(n + (1 if i == len(points) - 2 else 0)):
            t = k / n
            p = 0.5 * (2 * a + (b - avant) * t + (2 * avant - 5 * a + 4 * b - apres) * t * t
                       + (3 * a - avant - 3 * b + apres) * t * t * t)
            fins.append((p, rayons[i] + (rayons[i + 1] - rayons[i]) * t))
    return fins


def anneaux(fins, cotes, forme=None):
    """Les anneaux d'un tube, sans vriller. `forme(p, dehors, angle, s, r)` peut
    changer le rayon (sillons, contreforts)."""
    resultat, longueur = [], 0.0
    cote = None
    for i, (p, r) in enumerate(fins):
        avant, apres = fins[max(i - 1, 0)][0], fins[min(i + 1, len(fins) - 1)][0]
        sens = (apres - avant).normalized()
        if i:
            longueur += (p - fins[i - 1][0]).length
        if cote is None:
            cote = sens.cross(Vector((1, 0, 0)) if abs(sens.x) < 0.8 else Vector((0, 1, 0)))
        cote = (cote - sens * cote.dot(sens)).normalized()
        dessus = sens.cross(cote)
        anneau = []
        for c in range(cotes + 1):          # +1 : la couture de l'image.
            a = math.tau * (c % cotes) / cotes
            dehors = cote * math.cos(a) + dessus * math.sin(a)
            rr = forme(p, dehors, a, longueur, r) if forme else r
            anneau.append(p + dehors * rr)
        resultat.append((anneau, longueur))
    return resultat


def tube(points, rayons, matiere="Ecorce", objet=None, cotes=16, pas=PAS, sillons=0.1, noeuds=0.12, solide=True, forme=None,
         garder=None, taille=TAILLE_ECORCE, mousse=0.5, bout=False, cotes_solides=9):
    """Un tronc, une racine, une branche. `sillons` : la profondeur des grosses
    côtes du bois, en part du rayon ; `noeuds` : les bosses. `garder(p)` : faux
    pour percer un trou. `bout` : on voit la coupe à la fin."""
    fins = courbe(points, rayons, pas)
    graine = random.uniform(0, 200)
    moyen = sum(rayons) / len(rayons)
    cotes_du_bois = round(max(random.uniform(5, 8), moyen * 2.1))

    def ecorce(p, dehors, a, s, r):
        # Des côtes qui suivent le fil, et serpentent un peu.
        vrille = a * cotes_du_bois + 1.6 * kit.bruit(s * 0.13 + graine, a, 0.0, 2)
        cote = 1.0 - abs(math.sin(vrille * 0.5)) ** 0.7
        fin = kit.bruit(dehors.x * 3.1 + graine, dehors.y * 3.1 + s * 0.1, dehors.z * 3.1, 3)
        bosse = kit.bruit(dehors.x * 0.9 + graine, s / max(r, 0.4) * 0.42, dehors.z * 0.9 + dehors.y * 0.6, 2)
        rr = r * (1.0 - sillons * cote + sillons * 0.6 * fin + noeuds * bosse)
        return forme(p, dehors, a, s, rr) if forme else rr
    tour = anneaux(fins, cotes, ecorce if sillons or noeuds else forme)
    tuiles = max(1, round(math.tau * moyen / taille)) * taille
    monde, faces, uvs, couleurs = [], [], [], []
    M = kit.REPERE
    teinte = random.random()
    for anneau, s in tour:
        for c, p in enumerate(anneau):
            monde.append(M @ p)
            couleurs.append((kit.ABRI, teinte, mousse))
    n = cotes + 1
    for k in range(len(tour) - 1):
        for c in range(cotes):
            i = k * n + c
            f = (i, i + 1, i + n + 1, i + n)
            if garder is not None and not garder((monde[f[0]] + monde[f[2]]) / 2):
                continue
            faces.append(f)
            uvs.append([((c + dc) / cotes * tuiles, tour[k + dk][1]) for dc, dk in ((0, 0), (1, 0), (1, 1), (0, 1))])
    if objet is None:
        m = monde[len(monde) // 2]
        objet = "Bois_%d_%d" % (math.floor((m.x + 48) / 32), math.floor((m.z + 96) / 32))
    kit.MORCEAUX.setdefault(kit.GENRE or objet, []).append((monde, faces, uvs, couleurs, matiere, True))
    if bout:
        coupe, _ = tour[-1]
        with kit.rangement(kit.GENRE or objet):
            kit.piece(coupe[:-1] + [fins[-2][0]], [tuple(range(cotes))], "BoisClair", fins[-1][0] - fins[-2][0], lisse=False)
    if solide:
        gros = anneaux(courbe(points, rayons, max(1.6, moyen * 0.6)), cotes_solides)
        pts = [p for anneau, _ in gros for p in anneau[:-1]]
        f = [(k * cotes_solides + c, k * cotes_solides + (c + 1) % cotes_solides, (k + 1) * cotes_solides + (c + 1) % cotes_solides,
              (k + 1) * cotes_solides + c) for k in range(len(gros) - 1) for c in range(cotes_solides)]
        with kit.rangement("Collisions-colonly"):
            kit.piece(pts, f, "Noir", fermee=False)
    return [p for p, _ in fins]


# --- Les feuilles ---------------------------------------------------------------

def carte_de_feuilles(base, sens, taille, normale, quart, matiere, objet, vent=0.5, nuance=0.5, large=1.0):
    """Un rameau : une carte dont le pied est à `base`, et qui va vers `sens`."""
    base, sens = Vector(base), Vector(sens).normalized()
    cote = sens.cross(Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1)))).normalized()
    o.carte(base + sens * taille / 2, cote * taille * large / 2, sens * taille / 2, normale, quart, matiere, vent=vent, nuance=nuance,
            objet=objet)


def couronne(centre, rayons, nombre, taille, objet, coeur=None):
    """Une masse de feuilles : des rameaux posés sur une boule cabossée. Leur
    lumière suit la boule (`coeur` : le milieu de tout l'arbre), pas chaque carte."""
    centre = Vector(centre)
    coeur = Vector(coeur) if coeur is not None else centre
    nuance = random.random()
    graine = random.uniform(0, 100)
    for _ in range(nombre):
        d = Vector((random.gauss(0, 1), random.gauss(0, 1) + 0.25, random.gauss(0, 1))).normalized()
        k = random.uniform(0.35, 0.95) * (1.0 + 0.35 * kit.bruit(d.x * 1.7 + graine, d.y * 1.7, d.z * 1.7, 2))
        p = centre + Vector((d.x * rayons[0], d.y * rayons[1], d.z * rayons[2])) * k
        dehors = (d * 0.8 + (p - coeur).normalized() * 0.7).normalized()
        sens = (dehors + Vector((0, 0.35, 0)) + Vector([random.uniform(-0.6, 0.6) for _ in range(3)])).normalized()
        carte_de_feuilles(p - sens * taille * 0.45, sens, taille * random.uniform(0.75, 1.2), dehors + Vector((0, 0.35, 0)),
                          random.randrange(4), "Rameaux", objet, vent=random.uniform(0.5, 1.0),
                          nuance=max(0.0, min(1.0, nuance * 0.5 + 0.5 * k + random.uniform(-0.15, 0.15))))


def fougere(x, y, z, taille=1.0, matiere="SousBois"):
    """Une touffe de fougères : trois cartes croisées, penchées vers dehors."""
    depart = random.uniform(0, math.tau)
    nuance = random.random()
    objet = "Herbes_Bois_%d_%d" % (math.floor((x + 48) / 24), math.floor((z + 96) / 24))
    for i in range(3):
        a = depart + math.tau * i / 3
        r = taille * random.uniform(0.55, 0.8)
        cote = Vector((math.cos(a), 0, math.sin(a))) * r
        haut = Vector((-math.sin(a) * 0.25, 1.0, math.cos(a) * 0.25)).normalized() * r * 0.8
        o.carte(Vector((x, y - 0.03, z)) + haut, cote, haut, (0, 1, 0), random.randrange(2), matiere, vent=0.45, nuance=nuance, objet=objet,
                pied_fixe=True)


def herbe_seche(x, y, z, taille=1.0):
    depart = random.uniform(0, math.pi)
    objet = "Herbes_Bois_%d_%d" % (math.floor((x + 48) / 24), math.floor((z + 96) / 24))
    nuance = random.random()
    for i in range(2):
        a = depart + math.pi * (i + 0.5) / 2
        r = 0.4 * taille * random.uniform(0.8, 1.2)
        o.carte((x, y + r - 0.04, z), Vector((math.cos(a), 0, math.sin(a))) * r, (0, r, 0), (0, 1, 0), 3, "SousBois", vent=0.8,
                nuance=nuance, objet=objet, pied_fixe=True)


# --- Les ronces -------------------------------------------------------------------

def tige_de_ronce(points, rayons, epines=1.0, feuilles=0.5, objet=None):
    """Une ronce géante : une tige noueuse couverte d'épines, et quelques
    feuilles sombres qui s'y accrochent encore."""
    if objet is None:
        m = Vector(points[len(points) // 2])
        objet = "Lointain_Ronces_%d_%d" % (math.floor((m.x + 48) / 32), math.floor((m.z + 96) / 32))
    fins = courbe(points, rayons, max(0.4, max(rayons) * 1.6))
    graine = random.uniform(0, 100)
    # La tige zigzague : une ronce n'est jamais une belle courbe.
    fins = [(p + Vector((kit.bruit(i * 0.31 + graine, 0, 0, 2), kit.bruit(i * 0.31, graine, 0, 2), kit.bruit(0, i * 0.31, graine, 2))) * r * 2.0, r)
            for i, (p, r) in enumerate(fins)]
    lisse = [p for p, _ in fins]
    tube(lisse, [r for _, r in fins], "Ronce", objet=objet, cotes=8, pas=max(0.22, max(rayons) * 0.8), sillons=0.16, noeuds=0.2, solide=False, taille=1.2,
         mousse=0.0)
    for i in range(1, len(fins)):
        (a, r), (b, _) = fins[i - 1], fins[i]
        axe = (b - a)
        n = max(1, round(axe.length / 0.34 * epines))
        for k in range(n):
            if random.random() < 0.25:
                continue
            p = a + axe * (k + random.random()) / n
            dehors = axe.cross(Vector([random.gauss(0, 1) for _ in range(3)])).normalized()
            long = r * random.uniform(1.0, 1.9) + 0.1
            pointe = p + dehors * (r * 0.85 + long) + axe.normalized() * long * 0.55
            large = r * 0.34 + 0.02
            c1 = axe.normalized() * large * 1.5
            c2 = axe.cross(dehors).normalized() * large
            pied = p + dehors * r * 0.72
            with kit.rangement(objet):
                kit.piece([pied + c1, pied + c2, pied - c1, pied - c2, pointe], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], "Ronce", dehors,
                          lisse=False, teinte=random.uniform(0.6, 1.0))
        if random.random() < feuilles * 1.5 * axe.length:
            dehors = axe.cross(Vector([random.gauss(0, 1) for _ in range(3)])).normalized()
            carte_de_feuilles(a, dehors + axe.normalized() * 0.8, random.uniform(0.35, 0.8), dehors + Vector((0, 0.4, 0)), 2, "SousBois",
                              objet.replace("Ronces", "FeuillesDeRonce"), vent=0.3, nuance=random.uniform(0.0, 0.3))


def au_hasard(ecart):
    return Vector((random.uniform(-ecart, ecart), 0, random.uniform(-ecart, ecart)))


def ronce(depart, arrivee, haut, rayon):
    """Une tige qui sort de terre, monte et retombe."""
    depart, arrivee = Vector(depart), Vector(arrivee)
    milieu = depart.lerp(arrivee, 0.5) + Vector((0, haut, 0)) + au_hasard(0.8)
    points = [depart - Vector((0, 0.5, 0)), depart.lerp(milieu, 0.55) + au_hasard(1.0) + Vector((0, haut * 0.2, 0)), milieu,
              arrivee.lerp(milieu, 0.55) + au_hasard(1.0), arrivee - Vector((0, 0.5, 0))]
    tige_de_ronce(points, [rayon, rayon * 0.9, rayon * 0.75, rayon * 0.55, rayon * 0.3])


def mur_de_ronces(a, b, haut, serre=1.2):
    """Un fouillis de ronces entre deux points du sol, qu'on ne traverse pas."""
    a, b = Vector(a), Vector(b)
    longueur = (b - a).length
    cote = (b - a).normalized().cross(Vector((0, 1, 0)))
    for _ in range(math.ceil(longueur * serre) + 5):
        debut = random.uniform(-0.05, 0.85)
        fin = min(debut + random.uniform(4.0, 11.0) / longueur, 1.05)
        ecart = cote * random.uniform(-1.2, 1.2)
        ronce(a.lerp(b, debut) + ecart, a.lerp(b, fin) - ecart, random.uniform(0.25, 1.0) * haut, random.uniform(0.13, 0.36))
    # Un tapis de petites tiges bouche le bas.
    for _ in range(math.ceil(longueur * serre * 1.4)):
        p = a.lerp(b, random.uniform(0.0, 1.0)) + cote * random.uniform(-1.4, 1.4)
        ronce(p, p + au_hasard(3.0) * 0.8 + (b - a).normalized() * random.uniform(-2, 2), random.uniform(0.7, 2.2), random.uniform(0.05, 0.11))
    c = cote * 0.8
    d = (b - a).normalized() * 0.3
    h = Vector((0, haut + 8.0, 0))
    kit.solide_hexa([a + c - d, a - c - d, b - c + d, b + c + d, a + c - d + h, a - c - d + h, b - c + d + h, b + c + d + h])


# --- La charpente des hauteurs ------------------------------------------------------

def rondin(a, b, r, matiere="BoisSombre", cotes=9, petite=False, bouts=True):
    """Un rondin à peine équarri."""
    kit.cylindre(a, b, r * random.uniform(0.95, 1.08), r * random.uniform(0.88, 1.0), matiere, cotes=cotes, tordu=0.05, petite=petite,
                 bouts=bouts)


def planche(coins, y, epaisseur=0.07, **options):
    """Une planche à plat : quatre coins (x, z) en tournant."""
    leve = random.uniform(-0.012, 0.004)
    points = [(x, y + leve - epaisseur, z) for x, z in coins] + [(x, y + leve + random.uniform(-0.004, 0.004), z) for x, z in coins]
    kit.hexa(points, options.pop("matiere", "Bois"), options.pop("fil"), petite=False, **options)


def plancher(x0, x1, z0, z1, y, poutres=True, epaisseur=0.5):
    """Un plancher droit : des planches le long de x, posées sur des solives."""
    z = z0
    while z < z1 - 0.02:
        l = min(random.uniform(0.24, 0.34), z1 - z)
        x = x0 - random.uniform(0, 0.06)
        while x < x1 - 0.05:
            fin = min(x + random.uniform(2.4, 4.6), x1 + random.uniform(0, 0.06))
            if x1 - fin < 0.8:
                fin = x1 + random.uniform(0, 0.06)
            planche([(x + 0.006, z + 0.008), (fin - 0.006, z + 0.008), (fin - 0.006, z + l - 0.008), (x + 0.006, z + l - 0.008)], y, fil=(1, 0, 0))
            x = fin
        z += l
    if poutres:
        n = max(2, round((x1 - x0) / 1.4))
        for i in range(n + 1):
            x = x0 + 0.12 + (x1 - x0 - 0.24) * i / n
            kit.boite((x, y - 0.2, (z0 + z1) / 2), (0.16, 0.24, z1 - z0 + 0.3), "BoisSombre", petite=False, biseau=0.02, abri=1.0)
        for z in (z0 + 0.1, z1 - 0.1):
            rondin((x0 - 0.25, y - 0.44, z), (x1 + 0.25, y - 0.44, z), 0.15)
    kit.solide((x0, y - epaisseur, z0), (x1, y, z1))


def plancher_rond(centre, dedans, dehors, y, angle=0.0, tronc=None):
    """Le plancher d'une plateforme : des planches parallèles, coupées en rond
    au bord et contre le tronc (`tronc` : son rayon, là où elles s'arrêtent)."""
    cx, cz = centre
    tronc = tronc or dedans
    ca, sa = math.cos(angle), math.sin(angle)

    def monde(u, v):
        return (cx + u * ca - v * sa, cz + u * sa + v * ca)

    def corde(r, v):
        return math.sqrt(max(0.0, r * r - v * v))
    v = -dehors
    while v < dehors - 0.03:
        l = min(random.uniform(0.25, 0.36), dehors - v)
        a, b = v + 0.007, v + l - 0.007
        ext = (corde(dehors, a), corde(dehors, b))
        inter = (corde(tronc, a), corde(tronc, b))
        bandes = [(-1, 1)] if max(inter) <= 0.05 else [(-1, 0), (0, 1)]
        for g, d in bandes:
            u0 = (-ext[0], -ext[1]) if g == -1 else inter
            u1 = ext if d == 1 else (-inter[0], -inter[1])
            if max(u1) - min(u0) < 0.1 or u1[0] <= u0[0] or u1[1] <= u0[1]:
                continue
            coupes = [0.0]
            long = max(u1) - min(u0)
            while (1 - coupes[-1]) * long > 5.0:
                coupes.append(coupes[-1] + random.uniform(2.4, 4.2) / long)
            coupes.append(1.0)
            for t0, t1 in zip(coupes, coupes[1:]):
                e = 0.006
                planche([monde(u0[0] + (u1[0] - u0[0]) * t0 + e, a), monde(u0[0] + (u1[0] - u0[0]) * t1 - e, a),
                         monde(u0[1] + (u1[1] - u0[1]) * t1 - e, b), monde(u0[1] + (u1[1] - u0[1]) * t0 + e, b)], y, fil=(ca, 0, sa))
        v += l
    # Les solives, en étoile, et la ceinture de rondins.
    n = max(12, round(dehors * 1.5))
    for i in range(n):
        a = math.tau * (i + 0.5) / n
        d = Vector((math.cos(a), 0, math.sin(a)))
        c = Vector((cx, y - 0.21, cz))
        kit.poutre(c + d * (tronc - 0.6), c + d * (dehors + 0.12), 0.18, 0.26, petite=False, abri=1.0)
    for r in (dehors - 0.35, (tronc + dehors) / 2):
        m = max(16, round(r * 2.4))
        for i in range(m):
            a0, a1 = math.tau * i / m, math.tau * (i + 1.04) / m
            rondin((cx + math.cos(a0) * r, y - 0.47, cz + math.sin(a0) * r), (cx + math.cos(a1) * r, y - 0.47, cz + math.sin(a1) * r), 0.14, cotes=7,
                   bouts=False)
    # Les parts de tarte invisibles sur lesquelles on marche.
    for i in range(32):
        a0, a1 = math.tau * i / 32, math.tau * (i + 1) / 32
        coins = [(cx + math.cos(a) * r, cz + math.sin(a) * r) for a, r in ((a0, dedans), (a0, dehors), (a1, dehors), (a1, dedans))]
        kit.solide_hexa([(px, h, pz) for h in (y - 0.5, y) for px, pz in coins])


def rambarde(points, solide=True, pas=1.5, lanternes=0.0):
    """Un garde-corps de branches écorcées et de cordes le long de `points`
    (au sol), avec son mur invisible."""
    points = [Vector(p) for p in points]
    if solide:
        for a, b in zip(points, points[1:]):
            solide_garde_corps(a, b)
    # Les poteaux, à distances égales le long de la ligne.
    longueurs = [0.0]
    for a, b in zip(points, points[1:]):
        longueurs.append(longueurs[-1] + (b - a).length)
    total = longueurs[-1]
    if total < 0.25:
        return
    n = max(1, round(total / pas))

    def sur(s):
        for k in range(len(points) - 1):
            if s <= longueurs[k + 1] + 1e-6:
                return points[k].lerp(points[k + 1], (s - longueurs[k]) / max(longueurs[k + 1] - longueurs[k], 1e-6))
        return points[-1]
    pieds = [sur(total * i / n) for i in range(n + 1)]
    for i, p in enumerate(pieds):
        au_bout = i in (0, n)
        r = 0.095 if au_bout else 0.07
        h = 1.32 if au_bout else 1.16
        rondin(p - Vector((0, 0.45, 0)), p + Vector((random.uniform(-0.03, 0.03), h, random.uniform(-0.03, 0.03))), r, "BoisSombre", cotes=8)
        if au_bout or random.random() < 0.3:       # La corde fait trois tours autour du poteau.
            for k in range(3):
                kit.cylindre(p + Vector((0, 0.98 + 0.035 * k, 0)), p + Vector((0, 1.012 + 0.035 * k, 0)), r + 0.022, r + 0.022, "Corde", cotes=8,
                             bouts=False)
        if lanternes and not au_bout and random.random() < lanternes:
            haut = p + Vector((0, 1.16, 0))
            rondin(haut - Vector((0, 0.5, 0)), haut + Vector((0, 1.0, 0)), 0.05, cotes=7)
            kit.lanterne(haut.x, haut.y + 1.05, haut.z, "A", taille=0.9)
    for a, b in zip(pieds, pieds[1:]):
        d = Vector((0, 1.08, 0))
        rondin(a + d + (a - b) * 0.04, b + d + (b - a) * 0.04, 0.055, "Bois", cotes=7)
        for h in (0.38, 0.72):
            o.corde(a + Vector((0, h, 0)), b + Vector((0, h, 0)), 0.05, 0.018, n=4)


def escalier(depart, arrivee, largeur, fond, jupe=2.6):
    """Un escalier droit : des marches de bois entre deux limons. Dessous, la
    rampe invisible de la maquette, pleine jusqu'à la hauteur `fond`. `jupe` :
    la hauteur des rondins qui ferment le dessous."""
    a, b = Vector(depart), Vector(arrivee)
    plat = Vector((b.x - a.x, 0, b.z - a.z))
    avant = plat.normalized()
    cote = Vector((0, 1, 0)).cross(avant)
    montee = b.y - a.y
    n = max(1, round(abs(montee) / 0.2))
    prof = plat.length / n
    demi = cote * largeur / 2
    kit.solide_hexa([a - demi + Vector((0, fond - 0.5 - a.y, 0)), a + demi + Vector((0, fond - 0.5 - a.y, 0)),
                     b + demi + Vector((0, fond - 0.5 - b.y, 0)), b - demi + Vector((0, fond - 0.5 - b.y, 0)), a - demi, a + demi, b + demi, b - demi])
    with kit.rangement("Sol_Marches"):
        for i in range(n):
            y = a.y + montee * (i + 0.5) / n
            c = a + avant * prof * (i + 0.5)
            jeu = random.uniform(-0.01, 0.01)
            for k in (0, 1):                      # Deux planches par marche.
                p = c + avant * prof * (k * 0.5 - 0.25)
                p.y = y - 0.04 + jeu
                q = cote * (largeur / 2 - 0.02)
                kit.poutre(p - q, p + q, prof * 0.5 + (0.03 if k == 0 else -0.008), 0.08, "Bois", biseau=0.012, petite=False)
    for s in (-1, 1):
        d = cote * (largeur / 2 - 0.06) * s
        kit.poutre(a + d - Vector((0, 0.16, 0)), b + d - Vector((0, 0.16, 0)), 0.14, 0.42, petite=False)
        m = max(1, round(plat.length / 2.4))
        for i in range(1, m + 1):
            p = a.lerp(b, i / m) + d
            if p.y - fond > 0.8:
                rondin((p.x, fond - 0.2, p.z), p - Vector((0, 0.3, 0)), 0.15)
                if i > 1 and p.y - fond > jupe + 1.0:
                    q = a.lerp(b, (i - 1) / m) + d
                    rondin((q.x, fond + jupe, q.z), p - Vector((0, 0.5, 0)), 0.08, "Bois")
        h = fond + 0.13
        while h < min(b.y, fond + jupe):          # Des rondins couchés ferment le bas.
            t = max(0.0, (h + 0.3 - a.y) / montee)
            if t < 0.97:
                p, q = a.lerp(b, t) + d, b + d
                rondin((p.x, h, p.z), (q.x, h, q.z), 0.13, random.choice(("Bois", "BoisGris")), cotes=8)
            h += 0.25


def passerelle(depart, arrivee, largeur, creux):
    """Un pont suspendu : ses planches, ses cordes, et ses deux portiques. Il
    pend de `creux` mètres au milieu ; ses bouts sont à plat."""
    a, b = Vector(depart), Vector(arrivee)
    plat = Vector((b.x - a.x, 0, b.z - a.z)).normalized() * 0.9
    cote = Vector((0, 1, 0)).cross((b - a).normalized()).normalized()
    points = [a] + [(a + plat).lerp(b - plat, i / 10) - Vector((0, creux * 4 * (i / 10) * (1 - i / 10), 0)) for i in range(11)] + [b]
    bord = cote * (largeur / 2 - 0.1)
    for p, q in zip(points, points[1:]):
        solide_pente(p, q, largeur)
        for s in (-1, 1):
            solide_garde_corps(p + bord * s, q + bord * s)

    def sur(t):                       # Une courbe douce, la même que les dalles.
        k = min(int(t * 12), 11)
        return points[k].lerp(points[k + 1], t * 12 - k)
    n = round((b - a).length / 0.3)
    for i in range(n):
        p, q = sur((i + 0.04) / n), sur((i + 0.96) / n)
        lm = largeur / 2 - 0.02 + random.uniform(-0.07, 0.05)
        d = cote * lm
        penche = Vector((0, random.uniform(-0.012, 0.012), 0))
        haut = [p - d + penche, p + d - penche, q + d - penche, q - d + penche]
        kit.hexa([v - Vector((0, 0.065, 0)) for v in haut] + haut, "Bois", cote, petite=False)
    for s in (-1, 1):
        for t in range(24):           # Les deux grosses cordes qui portent les planches.
            p, q = sur(t / 24), sur((t + 1) / 24)
            kit.cylindre(p + bord * s * 0.96 - Vector((0, 0.12, 0)), q + bord * s * 0.96 - Vector((0, 0.12, 0)), 0.05, 0.05, "Corde", cotes=6, bouts=False,
                         petite=False)
        m = round((b - a).length / 1.0)
        main = []
        for i in range(m + 1):
            t = i / m
            main.append(sur(t) + bord * s + Vector((0, 1.08 + 0.9 * (2 * t - 1) ** 4, 0)))
        for i, p in enumerate(main):
            pied = sur(i / m) + bord * s
            kit.cylindre(pied - Vector((0, 0.1, 0)), p, 0.017, 0.017, "Corde", cotes=5, bouts=False, petite=False)
            if i:
                kit.cylindre(main[i - 1], p, 0.045, 0.045, "Corde", cotes=7, bouts=False, petite=False)
                avant = sur((i - 1) / m) + bord * s
                kit.cylindre(avant + Vector((0, 0.5, 0)), pied + Vector((0, 0.5, 0)), 0.022, 0.022, "Corde", cotes=5, bouts=False, petite=False)
    for bout, vers in ((a, 1), (b, -1)):          # Les portiques.
        base = bout + plat * vers * 0.25
        for s in (-1, 1):
            p = base + bord * s * 1.08
            rondin(p - Vector((0, 0.6, 0)), p + Vector((0, 2.75, 0)), 0.14, cotes=10)
        rondin(base + bord * -1.45 + Vector((0, 2.55, 0)), base + bord * 1.45 + Vector((0, 2.55, 0)), 0.11, cotes=9)
        c = base + Vector((0, 2.1, 0))
        kit.cylindre(c + Vector((0, 0.35, 0)), c, 0.012, 0.012, "Fer", cotes=4, petite=False)
        kit.lanterne(c.x, c.y - 0.38, c.z, "A")


def finir(chemin):
    """Assemble tout, et écrit le `.glb`."""
    import bpy
    total = 0
    for nom in sorted(kit.MORCEAUX):
        _, t = kit.assembler(nom, kit.MORCEAUX[nom])
        if not nom.endswith("-colonly"):
            total += t
        print("[vertombre] %-34s %7d triangles, %5d pièces" % (nom, t, len(kit.MORCEAUX[nom])))
    feuilles = o.assembler_les_cartes()
    vers_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    for nom, m in kit.REPERES:
        vide = bpy.data.objects.new(nom, None)
        bpy.context.scene.collection.objects.link(vide)
        vide.matrix_world = vers_blender @ m @ vers_blender.inverted()
    print("[vertombre] TOTAL %d triangles de décor, %d de feuilles, %d objets, %d repères" % (
        total, feuilles, len(kit.MORCEAUX) + len(o.CARTES), len(kit.REPERES)))
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', export_animations=False, export_yup=True, export_vertex_color='ACTIVE',
                              export_all_vertex_colors=False)
