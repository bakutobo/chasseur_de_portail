# arc.py : fabrique l'arc du chevalier, sa flèche et son carquois.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/arc.py -- \
#       assets/modeles/arc
#
# (Un deuxième dossier, en plus, reçoit des photos d'aperçu. Avec le mot
# « chevalier » à la suite, ce sont des photos du chevalier qui tire.)
#
# Ce que fait le script (les couleurs et les formes simples viennent de `atelier.py`) :
#   1. Il peint trois petites matières : le bois, le cuir, la plume.
#   2. Il construit un grand arc de chevalier en bois sombre. La corde et les
#      branches ont une « clé de forme » nommée `Bande` : à 0 l'arc est au
#      repos, à 1 il est bandé à fond. Le jeu fait varier ce chiffre.
#      La forme bandée est CALCULÉE pour que la corde garde sa longueur :
#      les branches plient juste ce qu'il faut, comme sur un vrai arc.
#   3. Il construit la flèche et le carquois.
#   4. Il exporte arc.glb, fleche.glb et carquois.glb.
#
# Repères dans Blender :
#   - l'arc est debout le long de Z, la main tient l'origine, la corde est du
#     côté de l'archer (-Y) et la flèche part vers +Y ;
#   - la flèche pointe vers +Y, son encoche est à l'origine ;
#   - le carquois a son ouverture vers +Z, l'origine est au milieu du bord.
# (+Y dans Blender devient -Z dans Godot, c'est-à-dire « devant ».)

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import atelier
from atelier import MATERIAUX, boite, creer_materiaux, exporter, reunir, tube

ARGUMENTS = sys.argv[sys.argv.index("--") + 1:]
DOSSIER_SORTIE = ARGUMENTS[0]
DOSSIER_APERCUS = ARGUMENTS[1] if len(ARGUMENTS) > 1 else ""

# --- Les mesures de l'arc (en mètres) --------------------------------------
LONGUEUR_BRANCHE = 0.86      # du milieu de la poignée au bout, le long du bois
DISTANCE_CORDE = 0.17        # entre la poignée et la corde, au repos
ALLONGE = 0.64               # entre la poignée et la corde, bandé à fond
LONGUEUR_FLECHE = 0.80
PAS_BRANCHE = 48             # nombre d'anneaux par branche


# --- Les matières peintes --------------------------------------------------

def bruit(hauteur, largeur, cases_h, cases_l, graine):
    """Un bruit doux qui se répète sans couture dans les deux sens."""
    hasard = np.random.default_rng(graine).random((cases_h, cases_l))
    y = np.arange(hauteur) * cases_h / hauteur
    x = np.arange(largeur) * cases_l / largeur
    y0, x0 = y.astype(int), x.astype(int)
    fy, fx = (y - y0)[:, None], (x - x0)[None, :]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    y1, x1 = (y0 + 1) % cases_h, (x0 + 1) % cases_l
    haut = hasard[y0][:, x0] * (1 - fx) + hasard[y0][:, x1] * fx
    bas = hasard[y1][:, x0] * (1 - fx) + hasard[y1][:, x1] * fx
    return haut * (1 - fy) + bas * fy


def image(nom, rouge_vert_bleu, est_une_couleur=True):
    hauteur, largeur = rouge_vert_bleu.shape[:2]
    pixels = np.ones((hauteur, largeur, 4), dtype=np.float32)
    pixels[..., :3] = np.clip(rouge_vert_bleu, 0, 1)
    resultat = bpy.data.images.new(nom, largeur, hauteur)
    if not est_une_couleur:
        resultat.colorspace_settings.name = "Non-Color"
    resultat.pixels.foreach_set(pixels.ravel())
    resultat.pack()
    return resultat


def relief(hauteurs, force):
    """Transforme une carte de hauteurs en « normal map » (les petits creux)."""
    dx = (np.roll(hauteurs, -1, 1) - np.roll(hauteurs, 1, 1)) * force
    dy = (np.roll(hauteurs, -1, 0) - np.roll(hauteurs, 1, 0)) * force
    n = np.dstack((-dx, -dy, np.ones_like(hauteurs)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


def matiere_peinte(nom, couleurs, hauteurs, force_relief, rugosite):
    materiau = bpy.data.materials.new(nom)
    materiau.use_nodes = True
    arbre = materiau.node_tree
    shader = arbre.nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = rugosite
    peinture = arbre.nodes.new("ShaderNodeTexImage")
    peinture.image = image(nom + "_couleur", couleurs)
    arbre.links.new(peinture.outputs["Color"], shader.inputs["Base Color"])
    creux = arbre.nodes.new("ShaderNodeTexImage")
    creux.image = image(nom + "_relief", relief(hauteurs, force_relief), False)
    normale = arbre.nodes.new("ShaderNodeNormalMap")
    arbre.links.new(creux.outputs["Color"], normale.inputs["Color"])
    arbre.links.new(normale.outputs["Normal"], shader.inputs["Normal"])
    MATERIAUX[nom] = materiau


def melange(a, b, part):
    return np.array(a) * (1 - part[..., None]) + np.array(b) * part[..., None]


def peindre_les_matieres():
    # La corne des bouts : sombre et un peu polie.
    corne = MATERIAUX["OsSombre"].copy()
    corne.name = "Corne"
    shader = corne.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0.105, 0.080, 0.056, 1)
    shader.inputs["Roughness"].default_value = 0.38
    MATERIAUX["Corne"] = corne
    # Le bois : des fibres très étirées dans la longueur, et des veines sombres.
    fibres = 0.55 * bruit(512, 256, 6, 64, 1) + 0.45 * bruit(512, 256, 16, 128, 2)
    veines = 0.5 + 0.5 * np.sin(2 * math.pi * (6 * np.arange(256) / 256)[None, :]
                                + 7 * bruit(512, 256, 4, 5, 3))
    usure = bruit(512, 256, 5, 4, 4)
    ton = np.clip(0.5 * fibres + 0.3 * veines + 0.35 * usure - 0.1, 0, 1)
    matiere_peinte("BoisArc", melange((0.085, 0.056, 0.038), (0.330, 0.225, 0.145), ton),
                   fibres, 2.5, 0.52)
    # Le cuir : un grain irrégulier, plus clair là où la main l'a usé.
    grain = 0.5 * bruit(256, 256, 48, 48, 5) + 0.5 * bruit(256, 256, 96, 96, 6)
    taches = bruit(256, 256, 5, 5, 7)
    matiere_peinte("CuirUse", melange((0.095, 0.064, 0.044), (0.290, 0.195, 0.125),
                                      np.clip(0.35 * grain + 0.75 * taches - 0.1, 0, 1)),
                   grain, 1.2, 0.68)
    # La plume : des barbes en biais de chaque côté de la tige.
    x, y = np.meshgrid(np.arange(128) / 128, np.arange(256) / 256)
    barbes = 0.5 + 0.5 * np.sin(2 * math.pi * (40 * y - 10 * x))
    for nom, sombre, clair in (("PlumeGrise", (0.26, 0.24, 0.22), (0.62, 0.59, 0.54)),
                               ("PlumeRouge", (0.20, 0.03, 0.03), (0.47, 0.10, 0.09))):
        ton = np.clip(0.55 * barbes + 0.6 * bruit(256, 128, 9, 3, 8) - 0.05, 0, 1)
        matiere_peinte(nom, melange(sombre, clair, ton), barbes, 1.0, 0.9)
        MATERIAUX[nom].use_backface_culling = False   # Visible des deux côtés.


# --- Une forme ronde qui suit un chemin ------------------------------------

def anneaux_le_long(points, rayons, cotes, plat=0.0):
    """Les anneaux de sommets posés le long d'un chemin (dans le plan YZ).

    rayons : (demi-largeur en X, demi-épaisseur) pour chaque point.
    plat : 0 = ovale ; vers 1, le côté de la corde s'aplatit (profil en D).
    """
    anneaux = []
    for i, p in enumerate(points):
        avant = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
        avant.normalize()
        dehors = Vector((0, avant.z, -avant.y))   # perpendiculaire, vers la cible
        large, epais = rayons[i]
        anneau = []
        for c in range(cotes):
            a = 2 * math.pi * c / cotes
            e = math.sin(a)
            if e < 0:
                e *= 1 - plat
            anneau.append(p + Vector((1, 0, 0)) * math.cos(a) * large + dehors * e * epais)
        anneaux.append(anneau)
    return anneaux


def forme(nom, anneaux, materiau, longueur_motif=0.35, tours=1.0, lisse=True, bandes=None):
    """Relie des anneaux en une surface, avec ses coordonnées de matière.
    bandes : les mêmes anneaux quand l'arc est bandé (clé de forme `Bande`)."""
    cotes = len(anneaux[0])
    maillage = bpy.data.meshes.new(nom)
    sommets = [p for anneau in anneaux for p in anneau]
    faces, uvs = [], []
    distances = [0.0]
    for a, b in zip(anneaux, anneaux[1:]):
        distances.append(distances[-1] + (sum(b, Vector()) - sum(a, Vector())).length / cotes)
    for i in range(len(anneaux) - 1):
        for c in range(cotes):
            d = (c + 1) % cotes
            faces.append((i * cotes + c, i * cotes + d, (i + 1) * cotes + d, (i + 1) * cotes + c))
            u0, u1 = c / cotes * tours, (c + 1) / cotes * tours
            v0, v1 = distances[i] / longueur_motif, distances[i + 1] / longueur_motif
            uvs += [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    dernier = (len(anneaux) - 1) * cotes
    faces.append(tuple(reversed(range(cotes))))
    faces.append(tuple(range(dernier, dernier + cotes)))
    uvs += [(0.5, 0.5)] * (2 * cotes)
    maillage.from_pydata(sommets, [], faces)
    maillage.uv_layers.new(name="UVMap").data.foreach_set("uv", [v for uv in uvs for v in uv])
    maillage.materials.append(MATERIAUX[materiau])
    for face in maillage.polygons:
        face.use_smooth = lisse and len(face.vertices) == 4
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(objet)
    # Les faces regardent dehors (à faire AVANT les clés de forme).
    bm = bmesh.new()
    bm.from_mesh(maillage)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(maillage)
    bm.free()
    if bandes is not None:
        objet.shape_key_add(name="Repos")
        cle = objet.shape_key_add(name="Bande")
        for i, p in enumerate(p for anneau in bandes for p in anneau):
            cle.data[i].co = p
    return objet


# --- La courbe des branches ------------------------------------------------

def branche(courbure):
    """Le chemin du bois, de la poignée au bout. `courbure` : combien il plie."""
    points = [Vector((0, 0, 0))]
    pas = LONGUEUR_BRANCHE / PAS_BRANCHE
    for i in range(PAS_BRANCHE):
        t = (i + 0.5) / PAS_BRANCHE
        # Rigide à la poignée, puis le bois plie de plus en plus régulièrement.
        plie = max(0.0, t - 0.10) / 0.90
        angle = courbure * plie ** 1.15
        # Les bouts repartent un peu vers l'avant : une touche de noblesse.
        angle -= 0.62 * max(0.0, (t - 0.84) / 0.16) ** 1.5
        points.append(points[-1] + Vector((0, -math.sin(angle), math.cos(angle))) * pas)
    return points


def chercher(fonction, bas, haut):
    """Trouve par essais où `fonction` passe par zéro (elle doit être croissante)."""
    for _ in range(60):
        milieu = (bas + haut) / 2
        if fonction(milieu) < 0:
            bas = milieu
        else:
            haut = milieu
    return (bas + haut) / 2


ACCROCHE = PAS_BRANCHE - 2       # l'anneau où la corde s'attache
COURBURE_REPOS = chercher(lambda c: -branche(c)[ACCROCHE].y - DISTANCE_CORDE, 0.0, 1.2)
DEMI_CORDE = branche(COURBURE_REPOS)[ACCROCHE].z
COURBURE_BANDEE = chercher(
    lambda c: DEMI_CORDE - (branche(c)[ACCROCHE] - Vector((0, -ALLONGE, 0))).length,
    COURBURE_REPOS, 2.2)


# --- L'arc -----------------------------------------------------------------

def rayons_du_bois(i):
    t = i / PAS_BRANCHE
    fin = 1 - t ** 1.6
    return 0.0085 + 0.0105 * fin, 0.0085 + 0.0095 * fin


def miroir(anneaux):
    """La branche du bas : la même, retournée."""
    return [[Vector((p.x, p.y, -p.z)) for p in anneau] for anneau in anneaux]


def morceau(nom, debut, fin, epaisseur, materiau, pieces, motif=0.35, tours=1.0, plat=0.35):
    """Une gaine posée sur le bois entre deux anneaux, sur les deux branches."""
    repos, bande = branche(COURBURE_REPOS), branche(COURBURE_BANDEE)
    indices = list(range(debut, fin + 1))
    rayons = [tuple(r + epaisseur for r in rayons_du_bois(i)) for i in indices]
    a = anneaux_le_long([repos[i] for i in indices], rayons, 14, plat)
    b = anneaux_le_long([bande[i] for i in indices], rayons, 14, plat)
    pieces.append(forme(nom, a, materiau, motif, tours, bandes=b))
    pieces.append(forme(nom, miroir(a), materiau, motif, tours, bandes=miroir(b)))


def bague(position, largeur, epaisseur, materiau, pieces):
    """Une petite bague autour du bois. position : entre 0 (poignée) et 1 (bout)."""
    def chemin(courbure):
        points = branche(courbure)
        i = min(int(position * PAS_BRANCHE), PAS_BRANCHE - 1)
        sens = (points[i + 1] - points[i]).normalized()
        centre = points[i].lerp(points[i + 1], position * PAS_BRANCHE - i)
        return [centre + sens * d * largeur for d in (-0.5, -0.32, 0.32, 0.5)]
    large, epais = rayons_du_bois(position * PAS_BRANCHE)
    r = [(large + e, epais + e) for e in (epaisseur * 0.4, epaisseur, epaisseur, epaisseur * 0.4)]
    a = anneaux_le_long(chemin(COURBURE_REPOS), r, 14, 0.35)
    b = anneaux_le_long(chemin(COURBURE_BANDEE), r, 14, 0.35)
    pieces.append(forme("Bague", a, materiau, bandes=b))
    pieces.append(forme("Bague", miroir(a), materiau, bandes=miroir(b)))


def faire_la_corde(pieces):
    def chemin(courbure, milieu):
        bout = branche(courbure)[ACCROCHE]
        centre = Vector((0, milieu, 0))
        haut = [centre.lerp(bout, i / 8) for i in range(1, 9)]
        return [Vector((0, p.y, -p.z)) for p in reversed(haut)] + [centre] + haut
    repos = chemin(COURBURE_REPOS, -DISTANCE_CORDE)
    bande = chemin(COURBURE_BANDEE, -ALLONGE)
    rayons = [(0.0022, 0.0022)] * len(repos)
    pieces.append(forme("Corde", anneaux_le_long(repos, rayons, 6), "Corde",
                        bandes=anneaux_le_long(bande, rayons, 6)))
    # Le fil enroulé au milieu de la corde, là où l'on pose la flèche.
    def milieu(chemin_):
        c = len(chemin_) // 2
        return [chemin_[c].lerp(chemin_[c - 1], 0.25), chemin_[c], chemin_[c].lerp(chemin_[c + 1], 0.25)]
    r = [(0.0034, 0.0034)] * 3
    pieces.append(forme("Fil", anneaux_le_long(milieu(repos), r, 6), "TissuSombre",
                        bandes=anneaux_le_long(milieu(bande), r, 6)))


def faire_l_arc():
    pieces = []
    morceau("Bois", 0, PAS_BRANCHE - 3, 0.0, "BoisArc", pieces, motif=0.45)
    # Les bouts en corne sombre, où la corde s'accroche.
    morceau("Corne", PAS_BRANCHE - 5, PAS_BRANCHE, 0.0022, "Corne", pieces)
    # La poignée : du cuir usé, serré par des liens et deux bagues de fer.
    morceau("Poignee", 0, 4, 0.0045, "CuirUse", pieces, motif=0.09)
    for position in (0.018, 0.040, 0.062):
        bague(position, 0.006, 0.0062, "CuirSombre", pieces)
    bague(0.090, 0.016, 0.0065, "AcierSombre", pieces)
    bague(0.106, 0.005, 0.0060, "Laiton", pieces)
    # Des ligatures de cuir et de corde le long des branches.
    for position, largeur, materiau in ((0.300, 0.034, "CuirSombre"), (0.580, 0.028, "CuirSombre")):
        bague(position, largeur, 0.0026, materiau, pieces)
        for bord in (-1, 1):
            bague(position + bord * (largeur / 2 + 0.003) / LONGUEUR_BRANCHE, 0.004, 0.0034,
                  "Corde", pieces)
    bague(0.880, 0.010, 0.0032, "AcierSombre", pieces)
    faire_la_corde(pieces)
    arc = reunir(pieces, "Arc")
    arc.data.shape_keys.key_blocks["Bande"].value = 0.0   # Au repos au départ.
    return arc


# --- La flèche -------------------------------------------------------------

def plume(angle, materiau, liste):
    """Une plume taillée : basse à l'avant, haute à l'arrière."""
    contour = [(0.030, 0.004), (0.032, 0.021), (0.060, 0.023), (0.105, 0.015), (0.150, 0.004)]
    bm = bmesh.new()
    sommets = [bm.verts.new((0, y, h)) for y, h in contour]
    face = bm.faces.new(sommets)
    couche = bm.loops.layers.uv.new("UVMap")
    for boucle, (y, h) in zip(face.loops, contour):
        boucle[couche].uv = (h / 0.024, (y - 0.03) / 0.12)
    bm.transform(Matrix.Rotation(angle, 4, 'Y'))
    maillage = bpy.data.meshes.new("Plume")
    bm.to_mesh(maillage)
    bm.free()
    maillage.materials.append(MATERIAUX[materiau])
    objet = bpy.data.objects.new("Plume", maillage)
    bpy.context.scene.collection.objects.link(objet)
    liste.append(objet)


def faire_la_fleche():
    liste = []
    L = LONGUEUR_FLECHE
    droit = {"cotes": 8, "lisse": True, "liste": liste}
    # Le fût : un anneau tous les 10 cm suffit, il est droit.
    chemin = [Vector((0, L * i / 8, 0)) for i in range(9)]
    anneaux = [[p + Vector((math.cos(a), 0, math.sin(a))) * 0.0048
                for a in (2 * math.pi * c / 8 for c in range(8))] for p in chemin]
    liste.append(forme("Fut", anneaux, "BoisArc", 0.45))
    # L'encoche et les fils qui tiennent les plumes et le fer.
    tube("", (0, -0.006, 0), (0, 0.014, 0), 0.0062, 0.0058, "Corne", **droit)
    for y, longueur in ((0.022, 0.008), (0.150, 0.012), (L - 0.030, 0.026)):
        tube("", (0, y, 0), (0, y + longueur, 0), 0.0058, 0.0058, "TissuSombre", **droit)
    for i, materiau in enumerate(("PlumeRouge", "PlumeGrise", "PlumeGrise")):
        plume(i * 2 * math.pi / 3, materiau, liste)
    # Le fer : une douille, puis une pointe en losange faite pour percer l'armure.
    tube("", (0, L - 0.006, 0), (0, L + 0.022, 0), 0.0072, 0.0060, "AcierSombre", **droit)
    bm = bmesh.new()
    contour = ((0.011, 0.0), (0.0, 0.0065), (-0.011, 0.0), (0.0, -0.0065))
    base = [bm.verts.new((x * 0.5, L + 0.018, z * 0.8)) for x, z in contour]
    large = [bm.verts.new((x, L + 0.036, z)) for x, z in contour]
    pointe = bm.verts.new((0, L + 0.092, 0))
    bm.faces.new(base)
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((base[i], base[j], large[j], large[i]))
        bm.faces.new((large[i], large[j], pointe))
    atelier._finir(bm, "", "Acier", False, liste)
    fleche = reunir(liste, "Fleche")
    fleche.vertex_groups.clear()
    return fleche


# --- Le carquois -----------------------------------------------------------

PROFONDEUR_CARQUOIS = 0.56

def ovale(z, a, b, y=0.0, cotes=20):
    return [Vector((math.cos(t) * a, math.sin(t) * b + y, z))
            for t in (2 * math.pi * c / cotes for c in range(cotes))]


def faire_le_carquois():
    P = PROFONDEUR_CARQUOIS
    liste = []
    # L'étui de cuir, creux en haut (on voit le noir du fond).
    etui = [ovale(-P, 0.030, 0.022), ovale(-P + 0.02, 0.040, 0.030), ovale(-P * 0.6, 0.047, 0.035),
            ovale(-P * 0.25, 0.053, 0.040), ovale(0, 0.062, 0.047), ovale(0.004, 0.056, 0.041),
            ovale(-0.05, 0.050, 0.036)]
    liste.append(forme("Etui", etui, "CuirUse", 0.22, 1.0))
    fond = ovale(-0.049, 0.0505, 0.0365)
    liste.append(forme("Fond", [fond, [p + Vector((0, 0, 0.001)) for p in fond]], "Noir"))

    def cerclage(z, a, b, hauteur, saillie, materiau):
        liste.append(forme("Cerclage", [
            ovale(z, a + saillie * 0.3, b + saillie * 0.3), ovale(z + 0.003, a + saillie, b + saillie),
            ovale(z + hauteur - 0.003, a + saillie, b + saillie),
            ovale(z + hauteur, a + saillie * 0.3, b + saillie * 0.3)], materiau))

    # Le fer du bout, les deux sangles, et le bord renforcé.
    cerclage(-P - 0.004, 0.038, 0.029, 0.055, 0.004, "AcierSombre")
    cerclage(-P + 0.052, 0.0405, 0.031, 0.006, 0.005, "Laiton")
    cerclage(-P * 0.62, 0.0475, 0.0355, 0.026, 0.004, "CuirSombre")
    cerclage(-P * 0.22, 0.0550, 0.0415, 0.026, 0.004, "CuirSombre")
    # Les bagues du bord, ouvertes au milieu : on ne bouche pas le carquois.
    for z, r, materiau in ((-0.012, 0.0070, "AcierSombre"), (-0.028, 0.0030, "Laiton")):
        tours = 28
        chemin = [Vector((math.cos(2 * math.pi * i / tours) * 0.0605,
                          math.sin(2 * math.pi * i / tours) * 0.0455, z)) for i in range(tours + 1)]
        anneaux = []
        for p in chemin:
            dehors = Vector((p.x, p.y, 0)).normalized()
            anneaux.append([p + dehors * math.cos(a) * r * 0.5 + Vector((0, 0, 1)) * math.sin(a) * r
                            for a in (2 * math.pi * c / 8 for c in range(8))])
        liste.append(forme("Bord", anneaux, materiau))
    # Une couture sur le devant, et des rivets sur les sangles.
    for i in range(15):
        z = -0.075 - i * 0.026
        b = 0.047 + (0.035 - 0.047) * min(1.0, -z / (P * 0.6))
        boite("", (0, b + 0.0015, z), (0.013, 0.004, 0.004), "Corde", biseau=0.001,
              tourne=(0, 28, 0), liste=liste)
    for z, a in ((-P * 0.62 + 0.013, 0.0515), (-P * 0.22 + 0.013, 0.0590)):
        for sens in (-1, 1):
            tube("", (sens * a, 0, z), (sens * (a + 0.005), 0, z), 0.007, 0.004, "Laiton",
                 cotes=8, lisse=True, liste=liste)
    # Les deux pattes de cuir qui montent à la ceinture (contre la hanche).
    for x in (-0.030, 0.030):
        boite("", (x, -0.044, -0.030), (0.020, 0.008, 0.170), "CuirSombre", biseau=0.002, liste=liste)
    carquois = reunir(liste, "Carquois")
    carquois.vertex_groups.clear()
    return carquois


def remplir_le_carquois(fleche):
    """Sept flèches qui dépassent, plumes en l'air. Un objet à part (`Fleches`) :
    le jeu le cache quand le carquois est vide."""
    copies = []
    places = [(0, 0), (0.030, 0.004), (-0.030, -0.003), (0.014, 0.020), (-0.016, 0.019),
              (0.015, -0.019), (-0.013, -0.020)]
    for i, (x, y) in enumerate(places):
        copie = fleche.copy()
        copie.data = fleche.data.copy()
        bpy.context.scene.collection.objects.link(copie)
        penche = Euler((math.radians(-90) + y * 1.6, 0, 0)).to_matrix().to_4x4()
        copie.data.transform(Matrix.Translation((x, y, 0.235 + 0.012 * ((i * 5) % 7 - 3)))
                             @ Matrix.Rotation(-x * 1.3, 4, 'Y') @ penche
                             @ Matrix.Rotation(i * 0.9, 4, 'Y'))
        # Le bas des flèches est caché dans l'étui : on ne le garde pas.
        bm = bmesh.new()
        bm.from_mesh(copie.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                               plane_co=(0, 0, -0.048), plane_no=(0, 0, -1), clear_outer=True)
        bm.to_mesh(copie.data)
        bm.free()
        copies.append(copie)
    return reunir(copies, "Fleches")


# --- Le programme ----------------------------------------------------------

def compter_les_triangles(objet):
    objet.data.calc_loop_triangles()
    return len(objet.data.loop_triangles)


def principal():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.view.use_translate_new_dataname = False
    creer_materiaux()
    peindre_les_matieres()
    arc = faire_l_arc()
    fleche = faire_la_fleche()
    carquois = faire_le_carquois()
    fleches = remplir_le_carquois(fleche)
    os.makedirs(DOSSIER_SORTIE, exist_ok=True)
    exporter([arc], os.path.join(DOSSIER_SORTIE, "arc.glb"))
    exporter([fleche], os.path.join(DOSSIER_SORTIE, "fleche.glb"))
    exporter([carquois, fleches], os.path.join(DOSSIER_SORTIE, "carquois.glb"))
    for objet in (arc, fleche, carquois, fleches):
        print("TRIANGLES", objet.name, compter_les_triangles(objet))
    print("COURBURES", COURBURE_REPOS, COURBURE_BANDEE, "bout", branche(COURBURE_BANDEE)[-1])
    if DOSSIER_APERCUS:
        import arc_photos
        choix = ARGUMENTS[2] if len(ARGUMENTS) > 2 else "objets"
        if choix == "objets":
            arc_photos.photographier(DOSSIER_APERCUS, arc, fleche, carquois, fleches, ALLONGE)
        else:
            chevalier = os.path.join(DOSSIER_SORTIE, "..", "chevalier", "chevalier.glb")
            arc_photos.photographier_le_chevalier(DOSSIER_APERCUS, chevalier, arc, fleche, carquois,
                                                  fleches, ALLONGE, arc_photos.VUES_DU_CHEVALIER)


if __name__ == "__main__":
    principal()
