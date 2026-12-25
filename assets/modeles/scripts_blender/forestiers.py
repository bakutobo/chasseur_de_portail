# forestiers.py : les maudits de la Roncière, faits de racines et d'écorce.
#
#   - la Souche : trapue, longs bras de racines ; sa tête EST une souche. Plantée
#     dans le sol, rien ne la distingue de celles du décor ;
#   - le Semeur : grand et maigre sous un manteau de feuilles mortes ; sa tête
#     est une capsule de pavot sèche et fendue ; un panier de graines à la hanche ;
#   - le Jardinier : le boss. Un géant voûté sous un chapeau taillé dans une
#     tranche de tronc, une faux immense dans les mains.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/forestiers.py -- souche semeur
#
# COMMENT C'EST FAIT. Pas de mannequin : des brins de bois (`brin`) suivent les os
# du squelette Quaternius, tressés autour d'un cœur de sève qui luit entre eux.
# Chaque point suit les os les plus proches, parmi ceux qu'on lui donne. Les
# matières n'ont qu'un nom : c'est Godot qui pose la vraie écorce
# (`scenes/zones/ronciere/matieres_ronciere.gd`). La couleur des sommets porte
# l'ombre des creux.
#
# Mêmes repères que `creatures.py` : bras en croix, Z en haut, -Y devant, +X sa
# gauche. Le corps de départ fait 1,83 m ; la scène Godot le grandit.

import contextlib
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import atelier  # noqa: E402

RACINE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
PACKS = [os.path.join(os.environ.get("PACKS_DE_GESTES", os.path.join(RACINE, "assets/animations/quaternius")), "ual%d_standard.glb" % n) for n in (1, 2)]
SORTIE = os.path.join(RACINE, "assets/modeles/monstres")
MATIERES = ("BoisMort", "Ronce", "Seve", "BoisClair", "Feuilles", "Champignon", "Capsule", "Fer", "Osier", "Noir")

OS = {}             # Le nom d'un os -> (sa tête, son bout), bras en croix.
MORCEAUX = []       # (points, faces, uvs, couleurs, poids, matière, lisse)

TRONC = ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]


def jambe(c):
    return ["DEF-thigh" + c, "DEF-shin" + c, "DEF-foot" + c, "DEF-toe" + c]


def bras(c):
    return ["DEF-upper_arm" + c, "DEF-forearm" + c, "DEF-hand" + c]


def allonger(squelette, facteurs):
    """Change la longueur de certains os (« DEF-forearm » vaut pour les deux côtés)
    avant de fabriquer le corps : les gestes tournent les os, ils restent justes."""
    bpy.context.view_layer.objects.active = squelette
    bpy.ops.object.mode_set(mode='EDIT')
    os_ = squelette.data.edit_bones
    avant = {b.name: (b.head.copy(), b.tail.copy()) for b in os_}
    parents = {b.name: b.parent.name if b.parent else None for b in os_}
    facteur = {n: facteurs.get(n, facteurs.get(n[:-2], 1.0)) for n in avant}
    neufs = {}

    def placer(nom):
        if nom in neufs:
            return neufs[nom]
        tete, bout = avant[nom]
        p = parents[nom]
        if p is None:
            neuve = tete.copy()
        else:
            sens = (avant[p][1] - avant[p][0]).normalized()
            ecart = tete - avant[p][0]
            neuve = placer(p)[0] + ecart + sens * ecart.dot(sens) * (facteur[p] - 1)
        neufs[nom] = (neuve, neuve + (bout - tete) * facteur[nom])
        return neufs[nom]
    for nom in avant:
        placer(nom)
    monte = avant["DEF-foot.L"][0].z - neufs["DEF-foot.L"][0].z      # Les pieds restent par terre.
    for b in os_:
        b.use_connect = False
    for nom, (tete, bout) in neufs.items():
        z = Vector((0, 0, monte if parents[nom] is not None else 0))
        os_[nom].head, os_[nom].tail = tete + z, bout + z
    bpy.ops.object.mode_set(mode='OBJECT')
    return monte


# --- Les formes -----------------------------------------------------------------

def poids_de(p, os_, durete=5.0):
    """Quels os suit ce point : les plus proches, trois au plus."""
    if len(os_) == 1:
        return [(os_[0], 1.0)]
    liste = []
    for nom in os_:
        a, b = OS[nom]
        ab = b - a
        t = min(max((p - a).dot(ab) / max(ab.length_squared, 1e-9), 0.0), 1.0)
        liste.append(((p - a - ab * t).length + 0.015, nom))
    liste.sort()
    forces = [(nom, (liste[0][0] / d) ** durete) for d, nom in liste[:3]]
    total = sum(f for _, f in forces)
    return [(nom, f / total) for nom, f in forces if f / total > 0.02]


def courbe(points, rayons, pas):
    """Une courbe douce qui passe par tous les points (Catmull-Rom)."""
    p = [Vector(q) for q in points]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    r = [rayons[0]] + list(rayons) + [rayons[-1]]
    sortie = []
    for i in range(1, len(p) - 2):
        n = max(2, round((p[i + 1] - p[i]).length / pas))
        for k in range(n + (1 if i == len(p) - 3 else 0)):
            t = k / n
            a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
            q = 0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
            sortie.append((q, r[i] + (r[i + 1] - r[i]) * t))
    return sortie


def brin(points, rayons, os_, matiere="BoisMort", cotes=9, pas=0.045, coeur=None, relief=0.16, clarte=1.0, plat=1.0, durete=5.0):
    """Un brin de bois, du premier point au dernier. `coeur(p)` : le milieu du
    membre, pour assombrir ce qui regarde dedans. `plat` : 0,5 = un ruban."""
    fins = courbe(points, rayons, pas)
    graine = random.uniform(0, 100)
    teinte = clarte * random.uniform(0.82, 1.12)
    pts, faces, uvs, couleurs, poids = [], [], [], [], []
    n1 = cotes + 1
    haut, long_ = None, 0.0
    tours = max(1, round(math.tau * max(rayons) / 0.35)) * 0.35
    longs = []
    for k, (c, r) in enumerate(fins):
        sens = (fins[min(k + 1, len(fins) - 1)][0] - fins[max(k - 1, 0)][0]).normalized()
        if haut is None:
            haut = sens.orthogonal().normalized()
        haut = (haut - sens * haut.dot(sens)).normalized()
        cote = sens.cross(haut)
        if k:
            long_ += (c - fins[k - 1][0]).length
        longs.append(long_)
        for i in range(n1):
            a = math.tau * (i % cotes) / cotes
            d = haut * math.cos(a) + cote * math.sin(a) * plat
            bosse = noise.noise(Vector((math.cos(a) * 1.3 + graine, math.sin(a) * 1.3, long_ * 7)))
            cote_du_bois = abs(math.sin(a * 2.5 + long_ * 5 + graine))
            p = c + d * r * (1 + relief * (bosse * 1.2 + cote_du_bois - 0.6))
            ombre = 1.0
            if coeur is not None:
                dehors = c - coeur(c)
                if dehors.length > 1e-4:
                    ombre = 0.34 + 0.66 * min(1.0, max(0.0, 0.62 + 0.62 * d.normalized().dot(dehors.normalized())))
            ombre *= 0.72 + 0.28 * cote_du_bois
            pts.append(p)
            couleurs.append(min(1.0, ombre * teinte))
            poids.append(poids_de(c, os_, durete))
    for k in range(len(fins) - 1):
        for i in range(cotes):
            q = k * n1 + i
            faces.append((q, q + 1, q + n1 + 1, q + n1))
            uvs.append([((i + di) / cotes * tours, longs[k + dk]) for di, dk in ((0, 0), (1, 0), (1, 1), (0, 1))])
    # Les deux bouts sont fermés : on voit parfois une racine coupée.
    for debut, sens in ((0, -1), (len(fins) - 1, 1)):
        boucle = [debut * n1 + i for i in range(cotes)]
        faces.append(tuple(boucle[::sens]))
        uvs.append([(pts[q].x, pts[q].z) for q in boucle[::sens]])
    MORCEAUX.append((pts, faces, uvs, couleurs, poids, matiere, True))


@contextlib.contextmanager
def plus_haut(monte):
    """Le bloc est écrit pour le corps des packs : on le décale avec le bassin."""
    premier = len(MORCEAUX)
    vrais = dict(OS)
    for nom, (a, b) in vrais.items():
        OS[nom] = (a - Vector((0, 0, monte)), b - Vector((0, 0, monte)))
    yield
    OS.update(vrais)
    for morceau in MORCEAUX[premier:]:
        for p in morceau[0]:
            p.z += monte


def epine(pied, sens, longueur, rayon, os_, matiere="Ronce"):
    pied, sens = Vector(pied), Vector(sens).normalized()
    creux = sens.orthogonal() * longueur * 0.12
    brin([pied - sens * rayon, pied + sens * longueur * 0.5 + creux, pied + sens * longueur], [rayon, rayon * 0.55, 0.002], os_, matiere, cotes=6, pas=longueur / 3, relief=0.05)


def tour(profil, centre, os_, matiere, cotes=28, relief=0.0, forme=None, clarte=None, uv=0.35):
    """Une forme tournée autour de Z : `profil` = [(rayon, hauteur)...] de bas en
    haut. `forme(angle, k)` multiplie le rayon."""
    centre = Vector(centre)
    pts, faces, uvs, couleurs, poids = [], [], [], [], []
    n1 = cotes + 1
    longs = [0.0]
    for a, b in zip(profil, profil[1:]):
        longs.append(longs[-1] + math.dist(a, b))
    for k, (r, h) in enumerate(profil):
        for i in range(n1):
            a = math.tau * (i % cotes) / cotes
            m = forme(a, k / (len(profil) - 1)) if forme else 1.0
            m *= 1 + relief * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, h * 5)))
            p = centre + Vector((math.cos(a) * r * m, math.sin(a) * r * m, h))
            pts.append(p)
            couleurs.append(clarte(a, k / (len(profil) - 1)) if clarte else 1.0)
            poids.append(poids_de(p, os_))
    for k in range(len(profil) - 1):
        for i in range(cotes):
            q = k * n1 + i
            faces.append((q, q + 1, q + n1 + 1, q + n1))
            uvs.append([((i + di) / cotes * math.tau * uv, longs[k + dk]) for di, dk in ((0, 0), (1, 0), (1, 1), (0, 1))])
    MORCEAUX.append((pts, faces, uvs, couleurs, poids, matiere, True))


def boule(centre, rayons, os_, matiere, cotes=14, relief=0.0):
    n = cotes // 2
    x, y, z = rayons
    tour([(max(math.sin(math.pi * k / n), 0.001), -math.cos(math.pi * k / n) * z) for k in range(n + 1)], centre, os_, matiere, cotes, relief,
         forme=lambda a, _: math.hypot(math.cos(a) * x, math.sin(a) * y))


def carte(pied, sens, cote, normale_, taille, os_, quart, matiere="Feuilles", clarte=1.0):
    """Une touffe de feuilles : un rectangle, un quart de la planche d'images."""
    pied, sens, cote = Vector(pied), Vector(sens).normalized(), Vector(cote).normalized()
    creux = Vector(normale_).normalized() * taille * 0.12
    u0, v0 = (quart % 2) * 0.5, (quart // 2) * 0.5
    pts, uvs_p, couleurs, poids = [], [], [], []
    for k in range(3):
        for s in (-1, 1):
            p = pied + sens * taille * k / 2 + cote * s * taille * 0.5 + creux * (1 if k == 1 else 0)
            pts.append(p)
            uvs_p.append((u0 + 0.25 + 0.25 * s, v0 + 0.25 * k))
            couleurs.append(clarte * (0.6 + 0.2 * k))
            poids.append(poids_de(pied, os_))
    faces = [(0, 1, 3, 2), (2, 3, 5, 4)]
    MORCEAUX.append((pts, faces, [[uvs_p[i] for i in f] for f in faces], couleurs, poids, matiere, True))


def assembler(squelette):
    """Tous les morceaux dans un seul maillage, attaché au squelette."""
    maillage = bpy.data.meshes.new("Corps")
    pts, faces, matieres, uvs, couleurs, poids = [], [], [], [], [], []
    for p, f, u, c, w, matiere, _ in MORCEAUX:
        base = len(pts)
        pts += p
        faces += [tuple(i + base for i in face) for face in f]
        matieres += [MATIERES.index(matiere)] * len(f)
        uvs += u
        couleurs += c
        poids += w
    maillage.from_pydata(pts, [], faces)
    servies = sorted(set(matieres))
    for i in servies:
        maillage.materials.append(bpy.data.materials.new(MATIERES[i]))
    maillage.polygons.foreach_set("material_index", [servies.index(m) for m in matieres])
    maillage.polygons.foreach_set("use_smooth", [True] * len(faces))
    calque = maillage.uv_layers.new(name="UVMap")
    calque.data.foreach_set("uv", [x for face in uvs for uv in face for x in uv])
    couleur = maillage.color_attributes.new("Couleur", 'BYTE_COLOR', 'POINT')
    couleur.data.foreach_set("color", [x for c in couleurs for x in (c, c, c, 1.0)])
    maillage.validate()
    objet = bpy.data.objects.new("Corps", maillage)
    bpy.context.scene.collection.objects.link(objet)
    groupes = {}
    for i, liste in enumerate(poids):
        for nom, force in liste:
            groupes.setdefault(nom, objet.vertex_groups.new(name=nom) if nom not in groupes else groupes[nom]).add([i], force, 'REPLACE')
    if squelette is not None:
        atelier.accrocher(objet, squelette)
    maillage.calc_loop_triangles()
    print("[forestiers]", len(maillage.loop_triangles), "triangles,", len(servies), "matières")
    return objet


# --- Les membres, communs aux trois ------------------------------------------------

def tresse(axe, rayons, os_, brins, grosseur, tours=0.6, matieres=("BoisMort",), pas=0.05, ecrase=1.0, cotes=8, depart=0.0, clarte=1.0, trou=None):
    """Des brins qui s'enroulent autour d'un axe. `rayons` : la grosseur du membre
    à chaque point ; `trou` : (angle, largeur) où il n'y a pas de brin."""
    fins = courbe(axe, rayons, 0.09)
    for b in range(brins):
        a0 = math.tau * b / brins + depart + random.uniform(-0.14, 0.14)
        if trou is not None and abs((a0 - trou[0] + math.pi) % math.tau - math.pi) < trou[1]:
            continue
        points, gros = [], []
        haut = None
        for k, (c, r) in enumerate(fins):
            sens = (fins[min(k + 1, len(fins) - 1)][0] - fins[max(k - 1, 0)][0]).normalized()
            if haut is None:
                haut = Vector((0, 1, 0)) if abs(sens.y) < 0.8 else Vector((0, 0, 1))
            haut = (haut - sens * haut.dot(sens)).normalized()
            t = k / (len(fins) - 1)
            a = a0 + math.tau * tours * t
            points.append(c + (haut * math.cos(a) * ecrase + sens.cross(haut) * math.sin(a)) * r)
            gros.append(grosseur * (0.75 + 0.5 * r / max(rayons)) * random.uniform(0.9, 1.1))
        milieu = lambda p: min((c for c, _ in fins), key=lambda q: (q - p).length_squared)  # noqa: E731
        brin(points, gros, os_, matieres[b % len(matieres)], cotes=cotes, pas=pas, coeur=milieu, clarte=clarte)


def une_jambe(c, gros, brins, grosseur, orteils=4, long_orteil=0.2, matieres=("BoisMort",)):
    hanche, genou = OS["DEF-thigh" + c]
    cheville = OS["DEF-shin" + c][1]
    os_ = ["DEF-hips"] + jambe(c)
    tresse([hanche + Vector((0, 0, 0.05)), hanche.lerp(genou, 0.45), genou, genou.lerp(cheville, 0.45), cheville + Vector((0, 0, -0.03))],
           [gros * 1.25, gros * 1.15, gros * 0.85, gros * 0.95, gros * 0.8], os_, brins, grosseur, 0.7, matieres)
    pied = Vector((cheville.x, cheville.y, 0.03))
    for i in range(orteils + 1):
        a = -math.pi / 2 + (i - (orteils - 1) / 2) * 0.62 if i < orteils else math.pi / 2
        d = Vector((math.cos(a), math.sin(a), 0))
        l = long_orteil * random.uniform(0.85, 1.2) * (0.7 if i == orteils else 1.0)
        brin([cheville + Vector((0, 0, 0.09)), pied + d * l * 0.35 + Vector((0, 0, 0.045)), pied + d * l * 0.8, pied + d * l * 1.25 - Vector((0, 0, 0.02))],
             [gros * 0.5, grosseur * 1.05, grosseur * 0.75, 0.006], ["DEF-foot" + c, "DEF-toe" + c], cotes=8, pas=0.035)


def un_bras(c, gros, brins, grosseur, griffe=0.1, matieres=("BoisMort",), avant_bras=1.25, matiere_griffe="BoisMort"):
    epaule, coude = OS["DEF-upper_arm" + c]
    poignet = OS["DEF-forearm" + c][1]
    s = 1 if c == ".L" else -1
    tresse([epaule - Vector((s * 0.1, 0, -0.01)), epaule.lerp(coude, 0.4), coude, coude.lerp(poignet, 0.5), poignet + Vector((s * 0.02, 0, 0))],
           [gros * 1.2, gros, gros * 0.85, gros * avant_bras, gros * 0.75], ["DEF-spine.003", "DEF-shoulder" + c] + bras(c), brins, grosseur, 0.8, matieres)
    # Les doigts : une racine par doigt, qui finit en griffe.
    for doigt in ("thumb", "f_index", "f_middle", "f_ring", "f_pinky"):
        os_ = ["DEF-%s.0%d%s" % (doigt, n, c) for n in (1, 2, 3)]
        a, b, d, e = OS[os_[0]][0], OS[os_[1]][0], OS[os_[2]][0], OS[os_[2]][1]
        bout = e + (e - d).normalized() * griffe
        brin([poignet - Vector((s * 0.03, 0, 0)), a, b, d, e, bout], [grosseur * 1.1, grosseur * 0.95, grosseur * 0.8, grosseur * 0.65, grosseur * 0.5, 0.002],
             ["DEF-hand" + c] + os_, matiere_griffe if griffe > 0.12 else "BoisMort", cotes=7, pas=0.03)


# --- La Souche -----------------------------------------------------------------------

def la_souche(monte):
    random.seed(41)
    for c in (".L", ".R"):
        une_jambe(c, 0.085, 6, 0.042, 4, 0.24)
        un_bras(c, 0.075, 6, 0.036, 0.13, avant_bras=1.5)
        # Des radicelles qui pendent des avant-bras.
        coude, poignet = OS["DEF-forearm" + c]
        for i in range(8):
            q = coude.lerp(poignet, 0.05 + 0.11 * i)
            brin([q + Vector((0, 0.04, 0)), q + Vector((0, 0.10, -0.06)), q + Vector((0, 0.11, -0.16 - 0.04 * (i % 3)))], [0.018, 0.011, 0.002], bras(c), cotes=5, pas=0.05)
    with plus_haut(monte):
        # Le tronc : un tonneau de racines, ouvert devant sur le cœur de sève.
        axe = [(0, 0.02, 0.86), (0, 0.03, 1.0), (0, 0.02, 1.18), (0, 0.01, 1.36), (0, 0.01, 1.5)]
        tresse(axe, [0.15, 0.17, 0.20, 0.22, 0.16], TRONC, 13, 0.047, 0.1, ecrase=0.82, cotes=9, trou=(math.pi, 0.42))
        tresse([(p[0], p[1], p[2]) for p in axe], [0.11, 0.12, 0.15, 0.16, 0.12], TRONC, 8, 0.05, -0.3, ecrase=0.8, clarte=0.4, trou=(math.pi, 0.5))
        boule((0, -0.01, 1.2), (0.15, 0.135, 0.25), ["DEF-spine.002", "DEF-spine.001"], "Seve")
        # Sa tête : une souche coupée net, comme celles du décor.
        tete = ["DEF-head"]
        pied, haut, r = 1.44, 2.02, 0.29

        def cotes_du_bois(a, t):
            cote = 1 - abs(math.sin(a * 3.5 + 1.2 * noise.noise(Vector((math.cos(a), math.sin(a), t * 2))))) ** 0.7
            return (1.0 - 0.13 * cote) * (1 + 0.45 * (1 - t) ** 2.2) * (1 + 0.07 * noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3, t * 4))))
        etapes = 14
        tour([(r, pied + (haut - pied) * k / etapes) for k in range(etapes + 1)], (0, 0.02, 0), tete, "BoisMort", 40, 0.0, cotes_du_bois,
             lambda a, t: 0.62 + 0.38 * abs(math.sin(a * 3.5)) ** 0.5, uv=r)
        tour([(r * 0.985, haut), (r * 0.9, haut + 0.012), (r * 0.5, haut + 0.004), (0.001, haut - 0.004)], (0, 0.02, 0), tete, "BoisClair", 40, 0.0,
             lambda a, t: cotes_du_bois(a, 1.0), uv=0.3)
        tour([(0.001, pied + 0.02), (r * 0.95, pied + 0.01)], (0, 0.02, 0), tete, "Noir", 24)
        # Ses racines tombent sur ses épaules, comme une crinière.
        for i in range(9):
            a = math.tau * (i + 0.5) / 9 + random.uniform(-0.1, 0.1)
            d = Vector((math.cos(a), math.sin(a), 0))
            if d.y < -0.8:
                continue
            brin([d * r * 0.8 + Vector((0, 0.02, 1.74)), d * r * 1.28 + Vector((0, 0.02, 1.55)), d * r * 1.65 + Vector((0, 0.02, 1.4)), d * r * 1.8 + Vector((0, 0.02, 1.2 + 0.1 * (i % 3)))],
                 [0.075, 0.06, 0.035, 0.004], ["DEF-head", "DEF-spine.003", "DEF-shoulder.L", "DEF-shoulder.R"], cotes=9, pas=0.05, durete=3.0)
        # Son visage : deux trous de sève sous une arcade, une gueule en éclats de bois.
        devant = -r * 1.02
        for s in (-1, 1):
            boule((s * 0.105, devant + 0.012, 1.735), (0.038, 0.028, 0.022), tete, "Seve", 12)
            brin([(s * 0.03, devant - 0.03, 1.74), (s * 0.10, devant - 0.055, 1.785), (s * 0.19, devant + 0.02, 1.80), (s * 0.24, devant + 0.11, 1.76)],
                 [0.026, 0.036, 0.032, 0.012], tete, cotes=8, pas=0.03)
            brin([(s * 0.045, devant - 0.03, 1.70), (s * 0.12, devant - 0.02, 1.695), (s * 0.2, devant + 0.05, 1.71)], [0.012, 0.022, 0.008], tete, cotes=7, pas=0.03)
        boule((0, devant + 0.03, 1.60), (0.13, 0.045, 0.045), tete, "Seve", 14)
        for i in range(13):
            x = -0.15 + 0.3 * i / 12
            y = devant - 0.035 + 1.6 * x * x
            bas = i % 2 == 0
            brin([(x, y, 1.66 if bas else 1.535), (x * 0.96, y - 0.012, 1.61 if bas else 1.585), (x * 0.94, y, 1.565 if bas else 1.63)], [0.022, 0.016, 0.002], tete,
                 "BoisClair" if i % 3 == 0 else "BoisMort", cotes=6, pas=0.025, clarte=0.9)
        # Des champignons en console, sur le côté et dans le dos.
        for a, z, t in ((0.4, 1.80, 0.09), (0.62, 1.70, 0.07), (2.4, 1.86, 0.08), (1.7, 1.66, 0.1), (1.45, 1.76, 0.06)):
            d = Vector((math.cos(a), math.sin(a), 0))
            tour([(0.001, -0.022), (t * 0.7, -0.014), (t, 0.0), (t * 0.75, 0.012), (0.001, 0.02)], d * r * 1.02 + Vector((0, 0.02, z)), tete, "Champignon", 14)


# --- Le Semeur ---------------------------------------------------------------------------

def le_semeur(monte):
    random.seed(17)
    deux = ("BoisMort", "BoisMort", "Ronce")
    for c in (".L", ".R"):
        une_jambe(c, 0.042, 4, 0.026, 3, 0.2, deux)
        un_bras(c, 0.034, 4, 0.021, 0.09, deux, avant_bras=1.1)
    with plus_haut(monte):
        tresse([(0, 0.02, 0.88), (0, 0.03, 1.0), (0, 0.02, 1.16), (0, 0.01, 1.34), (0, 0.02, 1.5)], [0.1, 0.085, 0.11, 0.14, 0.05], TRONC, 9, 0.03, 0.4, deux, ecrase=0.75)
        boule((0, 0.0, 1.26), (0.07, 0.06, 0.13), ["DEF-spine.002", "DEF-spine.003"], "Seve")
        cou = ["DEF-spine.003", "DEF-neck", "DEF-head"]
        for i in range(4):
            a = math.tau * i / 4
            d = Vector((math.cos(a), math.sin(a), 0)) * 0.03
            brin([d * 1.4 + Vector((0, 0.02, 1.44)), Vector((d.y, -d.x + 0.01, 1.54)), -d * 0.6 + Vector((0, -0.01, 1.64))], [0.022, 0.017, 0.02], cou, deux[i % 3], cotes=7, pas=0.03)
        # Sa tête : une capsule de pavot, côtelée, coiffée de sa couronne.
        tete, c0 = ["DEF-head"], (0, -0.02, 1.60)

        def cotelee(a, t):
            fente = math.exp(-((a - 1.5 * math.pi) / 0.24) ** 2) * math.sin(math.pi * min(t * 1.05, 1.0)) ** 2
            return 1 - 0.09 * abs(math.sin(a * 5)) - 0.75 * fente
        profil = [(0.02, 0.0), (0.05, 0.012), (0.095, 0.05), (0.132, 0.11), (0.142, 0.17), (0.135, 0.225), (0.108, 0.275), (0.075, 0.305), (0.06, 0.318)]
        tour(profil, c0, tete, "Capsule", 60, 0.03, cotelee, lambda a, t: 0.55 + 0.45 * abs(math.sin(a * 5)) ** 0.6)
        boule((0, -0.045, 1.76), (0.085, 0.07, 0.105), tete, "Seve", 16)
        for i in range(12):
            a = math.tau * i / 12
            d = Vector((math.cos(a), math.sin(a), 0))
            m = Vector((0, -0.02, 1.925))
            brin([m + d * 0.01, m + d * 0.075 + Vector((0, 0, 0.012)), m + d * 0.125 - Vector((0, 0, 0.012 + 0.01 * (i % 2)))], [0.016, 0.02, 0.007], tete, "Capsule", cotes=6, pas=0.03, plat=0.45)
        # Le manteau de feuilles mortes : quatre rangs qui se couvrent, du col aux genoux.
        rangs = ((1.50, 0.12, 0.30, 15, 0.7), (1.38, 0.18, 0.34, 15, 0.42), (1.2, 0.19, 0.38, 14, 0.3), (1.03, 0.19, 0.42, 13, 0.32), (0.86, 0.2, 0.5, 12, 0.3))
        for rang, (z, r, taille, n, ouvre) in enumerate(rangs):
            for i in range(n):
                a = math.tau * (i + 0.5 * (rang % 2)) / n + random.uniform(-0.08, 0.08)
                d = Vector((math.cos(a), math.sin(a) * 0.8, 0))
                if d.y < -0.5 and abs(d.x) < 0.35 and rang > 0:
                    continue        # Ouvert devant : on voit la sève battre.
                os_ = TRONC + (["DEF-shoulder.L", "DEF-shoulder.R"] if rang == 0 else [])
                if rang >= 3:
                    os_ = ["DEF-hips", "DEF-thigh.L" if d.x > 0 else "DEF-thigh.R"]
                carte(d * r + Vector((0, 0.02, z)), Vector((d.x * ouvre, d.y * ouvre, -1)), Vector((-d.y, d.x, random.uniform(-0.25, 0.25))), d, taille * random.uniform(0.85, 1.15), os_,
                      random.randrange(4), clarte=random.uniform(0.7, 1.0))
        # Le panier d'osier à la hanche gauche, plein de graines qui luisent.
        hanche, p = ["DEF-hips"], (0.27, -0.02, 0.80)
        for k in range(7):
            z, r = p[2] + 0.03 * k, 0.075 + 0.008 * k
            brin([(p[0] + math.cos(math.tau * i / 12) * r, p[1] + math.sin(math.tau * i / 12) * r, z + 0.006 * (i % 2)) for i in range(13)], [0.013] * 13, hanche, "Osier", cotes=6, pas=0.03, relief=0.1)
        tour([(0.001, 0), (0.07, 0.0), (0.085, 0.12), (0.11, 0.17)], p, hanche, "Osier", 20)
        for i in range(26):
            a, r = random.uniform(0, math.tau), 0.09 * math.sqrt(random.random())
            boule((p[0] + math.cos(a) * r, p[1] + math.sin(a) * r, p[2] + 0.17 + random.uniform(0, 0.03)), (0.017, 0.013, 0.013), hanche, "Seve", 6)
        brin([(0.24, -0.05, 0.98), (0.12, -0.15, 1.15), (-0.05, -0.14, 1.36), (-0.14, 0.0, 1.5), (-0.06, 0.14, 1.36), (0.12, 0.15, 1.15), (0.26, 0.05, 0.98)], [0.013] * 7, TRONC, "Osier", cotes=6, pas=0.05, plat=0.5)
        # Des épines sur les épaules et les bras.
        for i in range(18):
            s = random.choice((-1, 1))
            x = random.uniform(0.12, 0.62)
            epine((s * x, 0.02, 1.455), (s * 0.3, random.uniform(-0.6, 0.6), 1), random.uniform(0.04, 0.09), 0.01, ["DEF-shoulder" + (".L" if s > 0 else ".R")] + bras(".L" if s > 0 else ".R"))


# --- Les ronces semées --------------------------------------------------------------------------
# Un buisson de tiges épineuses, pied au sol : pas de squelette, Godot le fait grandir.

def la_ronce_semee():
    random.seed(5)
    OS["Racine"] = (Vector((0, 0, 0)), Vector((0, 0, 1)))
    os_ = ["Racine"]
    for i in range(15):
        a = math.tau * i / 15 + random.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        pied = d * random.uniform(0.1, 0.75)
        haut = random.uniform(0.9, 1.9) * (1.15 - pied.length * 0.45)
        tourne = Vector((-d.y, d.x, 0)) * random.uniform(-0.4, 0.4)
        points = [pied - Vector((0, 0, 0.35)), pied + d * 0.08 + Vector((0, 0, haut * 0.4)), pied + d * 0.3 + tourne * 0.6 + Vector((0, 0, haut * 0.8)), pied + d * 0.62 + tourne + Vector((0, 0, haut))]
        brin(points, [0.085, 0.066, 0.042, 0.004], os_, "Ronce", cotes=8, pas=0.09)
        for q, r in courbe(points, [0.085, 0.066, 0.042, 0.004], 0.17)[2:-1]:
            b = random.uniform(0, math.tau)
            epine(q, (math.cos(b), math.sin(b), random.uniform(0.1, 0.8)), 0.06 + r * 1.6, 0.012 + r * 0.16, os_)


# --- Les gestes ------------------------------------------------------------------------------
# Ceux des packs, faits par un animateur : (nom, pack, geste, première image, dernière).

GESTES = {
    "souche": [
        ("repos-loop", 2, "Zombie_Idle_Loop", 0, 32), ("marche-loop", 2, "Zombie_Walk_Fwd_Loop", 0, 32),
        ("preparation", 2, "Zombie_Scratch", 0, 12), ("attaque", 2, "Zombie_Scratch", 12, 43),
        ("touche", 1, "Hit_Chest", 0, 8), ("etourdi-loop", 2, "Idle_Shield_Break", 0, 25), ("mort", 1, "Death01", 0, 57),
        ("apparition", 1, "Jump_Land", 0, 28), ("cachee", 1, "Idle_Loop", 0, 2),
    ],
    "semeur": [
        ("repos-loop", 1, "Idle_Loop", 0, 60), ("marche-loop", 1, "Walk_Loop", 0, 32),
        ("preparation", 2, "OverhandThrow", 0, 14), ("attaque", 2, "OverhandThrow", 14, 32),
        ("touche", 1, "Hit_Chest", 0, 8), ("etourdi-loop", 2, "Idle_Shield_Break", 0, 25), ("mort", 1, "Death01", 0, 57),
        ("apparition", 1, "Walk_Loop", 0, 32), ("planter", 2, "Farm_PlantSeed", 0, None),
    ],
}
# La longueur des os, comparée au corps des packs.
TAILLES = {
    "souche": {"DEF-upper_arm": 1.25, "DEF-forearm": 1.45, "DEF-thigh": 0.78, "DEF-shin": 0.8},
    "semeur": {"DEF-upper_arm": 1.15, "DEF-forearm": 1.3, "DEF-thigh": 1.12, "DEF-shin": 1.16},
}
OBJETS = {"ronce_semee": la_ronce_semee}
FORMES = {"souche": la_souche, "semeur": le_semeur}


def fabriquer(nom):
    MORCEAUX.clear()
    squelette, corps = atelier.ouvrir_le_pack(PACKS[0])
    bpy.data.objects.remove(corps)
    for geste in list(bpy.data.actions):
        bpy.data.actions.remove(geste)
    for matiere in list(bpy.data.materials):
        bpy.data.materials.remove(matiere)
    monte = allonger(squelette, TAILLES[nom])
    OS.clear()
    OS.update({os_.name: (os_.head_local.copy(), os_.tail_local.copy()) for os_ in squelette.data.bones})
    FORMES[nom](monte)
    corps = assembler(squelette)
    packs = {i + 1: atelier.ouvrir_un_modele_de_gestes(chemin) for i, chemin in enumerate(PACKS)}
    a_enlever = set(bpy.data.actions)
    for clip, pack, geste, debut, fin in GESTES[nom]:
        if fin is None:
            fin = int(packs[pack][2][geste].frame_range[1])
        atelier.copier_un_geste(squelette, packs[pack], geste, debut, fin, clip, sur_place=clip != "mort")
    for geste in a_enlever:
        bpy.data.actions.remove(geste)
    for modele, _, _ in packs.values():
        bpy.data.objects.remove(modele)
    bpy.ops.object.select_all(action='DESELECT')
    for objet in (squelette, corps):
        objet.select_set(True)
    chemin = os.path.join(SORTIE, nom + ".glb")
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True, export_yup=True, export_animations=True, export_animation_mode='ACTIONS',
                              export_force_sampling=True, export_anim_single_armature=True, export_frame_range=False, export_optimize_animation_size=True,
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False)
    print("[forestiers]", nom, os.path.getsize(chemin) // 1024, "Ko")


def fabriquer_un_objet(nom):
    """Un modèle sans squelette ni geste."""
    MORCEAUX.clear()
    OS.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    OBJETS[nom]()
    objet = assembler(None)
    objet.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(SORTIE, nom + ".glb"), export_format='GLB', use_selection=True, export_yup=True, export_animations=False,
                              export_skins=False, export_vertex_color='ACTIVE', export_all_vertex_colors=False)


if __name__ == "__main__":
    noms = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(FORMES) + list(OBJETS)
    for nom_ in noms:
        (fabriquer if nom_ in FORMES else fabriquer_un_objet)(nom_)
