"""Boite a outils pour fabriquer des modeles 3D par le code dans Blender.

L'idee principale s'appelle un "loft" : on decrit une forme par une suite de
tranches (comme des rondelles de saucisson), et Blender tend une peau entre
les tranches. Un bras, une jambe, une lame, une meche de cheveux : tout se
decrit bien comme ca.

Ce fichier ne dessine rien tout seul. Ce sont heros.py et armes.py qui s'en
servent.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

_collection_courante = None


# --------------------------------------------------------------------------
# Scene, collections, couleurs
# --------------------------------------------------------------------------

def vider_scene() -> None:
    """Repart d'un fichier Blender completement vide."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def utiliser_collection(nom: str):
    """Cree un dossier d'objets (une "collection") et range les suivants dedans."""
    global _collection_courante
    col = bpy.data.collections.get(nom)
    if col is None:
        col = bpy.data.collections.new(nom)
        bpy.context.scene.collection.children.link(col)
    _collection_courante = col
    return col


def couleur(hexa: str) -> tuple:
    """Transforme une couleur web (#rrggbb) en couleur Blender.

    Blender calcule en couleurs "lineaires", le web ecrit en "sRGB" :
    il faut convertir, sinon tout sort trop clair.
    """
    hexa = hexa.lstrip("#")
    valeurs = []
    for i in (0, 2, 4):
        c = int(hexa[i:i + 2], 16) / 255.0
        valeurs.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (valeurs[0], valeurs[1], valeurs[2], 1.0)


def materiau(nom: str, hexa: str, rugosite: float = 0.8, metal: float = 0.0,
             lueur: str | None = None, force_lueur: float = 0.0):
    """Cree une matiere (couleur, brillance, et lueur si elle eclaire)."""
    mat = bpy.data.materials.get(nom)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(nom)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = couleur(hexa)
    bsdf.inputs["Roughness"].default_value = rugosite
    bsdf.inputs["Metallic"].default_value = metal
    if lueur is not None:
        bsdf.inputs["Emission Color"].default_value = couleur(lueur)
        bsdf.inputs["Emission Strength"].default_value = force_lueur
    mat.diffuse_color = couleur(hexa)
    return mat


# --------------------------------------------------------------------------
# Fabrication d'objets
# --------------------------------------------------------------------------

def _creer_objet(nom: str, bm, mats, lisse: bool = True, recalculer: bool = True):
    if recalculer:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    maillage = bpy.data.meshes.new(nom)
    bm.to_mesh(maillage)
    bm.free()
    if mats is not None:
        for m in (mats if isinstance(mats, (list, tuple)) else [mats]):
            maillage.materials.append(m)
    for poly in maillage.polygons:
        poly.use_smooth = lisse
    objet = bpy.data.objects.new(nom, maillage)
    (_collection_courante or bpy.context.scene.collection).objects.link(objet)
    return objet


def _finitions(objet, epaisseur: float, subdiv: int):
    if epaisseur > 0.0:
        mod = objet.modifiers.new("Epaisseur", "SOLIDIFY")
        mod.thickness = epaisseur
        mod.offset = 0.0
    if subdiv > 0:
        mod = objet.modifiers.new("Lissage", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
    return objet


def S(centre, rx: float, ry: float | None = None, ryb: float | None = None,
      n: float = 2.0, arc=None, zig: float = 0.0) -> dict:
    """Une tranche de loft.

    centre : le milieu de la tranche.
    rx     : demi-largeur.
    ry     : demi-profondeur vers l'avant (pareil que rx si on ne dit rien).
    ryb    : demi-profondeur vers l'arriere (pareil que ry si on ne dit rien).
    n      : 2 = ovale, plus grand = de plus en plus carre.
    arc    : (angle debut, angle fin) en degres pour une tranche ouverte.
    zig    : fait des dents de scie sur cette tranche (tissu dechire).
    """
    if ry is None:
        ry = rx
    if ryb is None:
        ryb = ry
    return {"c": Vector(centre), "rx": rx, "ry": ry, "ryb": ryb, "n": n,
            "arc": arc, "zig": zig}


def loft(nom: str, sections: list, mat, seg: int = 16, subdiv: int = 1,
         bouts=(True, True), arc=None, epaisseur: float = 0.0,
         ref=(0.0, -1.0, 0.0), profil=None, lisse: bool = True,
         mats_profil: dict | None = None):
    """Tend une peau entre des tranches.

    ref    : la direction "devant" des tranches (par defaut -Y, le devant du heros).
    profil : au lieu d'un ovale, une forme libre donnee point par point
             (utile pour une lame, qui a un tranchant).
    mats_profil : pour une forme libre, quel cote prend quelle matiere.
    """
    ref = Vector(ref)
    bm = bmesh.new()
    anneaux = []
    ouvert = False
    nb = len(sections)
    for i, sec in enumerate(sections):
        if i == 0:
            t = sections[1]["c"] - sec["c"]
        elif i == nb - 1:
            t = sec["c"] - sections[i - 1]["c"]
        else:
            t = sections[i + 1]["c"] - sections[i - 1]["c"]
        t.normalize()
        v = ref - t * ref.dot(t)
        if v.length < 1e-6:
            v = Vector((1.0, 0.0, 0.0)) - t * t.x
        v.normalize()
        u = t.cross(v)
        points = []
        if profil is not None:
            for pu, pv in profil:
                r = sec["ry"] if pv >= 0 else sec["ryb"]
                points.append(sec["c"] + u * (pu * sec["rx"]) + v * (pv * r))
        else:
            a = sec["arc"] or arc
            if a is None:
                angles = [2 * math.pi * k / seg for k in range(seg)]
            else:
                ouvert = True
                angles = [math.radians(a[0] + (a[1] - a[0]) * k / seg)
                          for k in range(seg + 1)]
            e = 2.0 / sec["n"]
            for k, ang in enumerate(angles):
                ca, sa = math.cos(ang), math.sin(ang)
                x = math.copysign(abs(ca) ** e, ca)
                y = math.copysign(abs(sa) ** e, sa)
                r = sec["ry"] if y >= 0 else sec["ryb"]
                p = sec["c"] + u * (x * sec["rx"]) + v * (y * r)
                if sec["zig"] and k % 2 == 0:
                    p = p - t * sec["zig"]
                points.append(p)
        anneaux.append([bm.verts.new(p) for p in points])

    nb_pts = len(anneaux[0])
    tours = nb_pts - 1 if ouvert else nb_pts
    for i in range(nb - 1):
        for k in range(tours):
            k2 = (k + 1) % nb_pts
            face = bm.faces.new((anneaux[i][k], anneaux[i][k2],
                                 anneaux[i + 1][k2], anneaux[i + 1][k]))
            if mats_profil and k in mats_profil:
                face.material_index = mats_profil[k]
    if not ouvert:
        for cote, anneau, sec in ((0, anneaux[0], sections[0]),
                                  (1, anneaux[-1], sections[-1])):
            if not bouts[cote]:
                continue
            milieu = bm.verts.new(sec["c"])
            for k in range(nb_pts):
                bm.faces.new((anneau[k], anneau[(k + 1) % nb_pts], milieu))
    objet = _creer_objet(nom, bm, mat, lisse)
    return _finitions(objet, epaisseur, subdiv)


def sphere(nom: str, centre, rayons, mat, seg: int = 16, anneaux: int = 10,
           subdiv: int = 0, garder=None, epaisseur: float = 0.0, rot=None):
    """Une boule ecrasee ou etiree. `garder` permet d'en couper un morceau :
    c'est une fonction qui dit, pour chaque point, si on le garde."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=anneaux, radius=1.0)
    rayons = Vector(rayons)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * rayons.x, vert.co.y * rayons.y,
                          vert.co.z * rayons.z))
    if garder is not None:
        a_enlever = [vert for vert in bm.verts if not garder(vert.co)]
        bmesh.ops.delete(bm, geom=a_enlever, context="VERTS")
    matrice = Matrix.Translation(Vector(centre))
    if rot is not None:
        matrice = matrice @ rot
    bmesh.ops.transform(bm, matrix=matrice, verts=bm.verts)
    objet = _creer_objet(nom, bm, mat, True)
    return _finitions(objet, epaisseur, subdiv)


def boite(nom: str, centre, dims, mat, biseau: float = 0.0, rot=None):
    """Une boite, avec les aretes adoucies si biseau > 0."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    dims = Vector(dims)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * dims.x, vert.co.y * dims.y,
                          vert.co.z * dims.z))
    if biseau > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=biseau, segments=2,
                        affect="EDGES", profile=0.5)
    matrice = Matrix.Translation(Vector(centre))
    if rot is not None:
        matrice = matrice @ rot
    bmesh.ops.transform(bm, matrix=matrice, verts=bm.verts)
    return _creer_objet(nom, bm, mat, False)


def cylindre(nom: str, centre, rayon: float, hauteur: float, mat, seg: int = 16,
             rot=None, echelle=(1.0, 1.0, 1.0), lisse: bool = False):
    """Un cylindre debout (axe Z), qu'on peut ecraser et tourner."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=rayon,
                          radius2=rayon, depth=hauteur)
    matrice = Matrix.Translation(Vector(centre))
    if rot is not None:
        matrice = matrice @ rot
    matrice = matrice @ Matrix.Diagonal(Vector((*echelle, 1.0)))
    bmesh.ops.transform(bm, matrix=matrice, verts=bm.verts)
    return _creer_objet(nom, bm, mat, lisse)


def tore(nom: str, centre, grand_rayon: float, petit_rayon: float, mat,
         rot=None, echelle=(1.0, 1.0, 1.0), seg: int = 20, seg_tube: int = 8):
    """Un anneau (comme un donut), a plat par defaut."""
    bm = bmesh.new()
    lignes = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        ligne = []
        for j in range(seg_tube):
            b = 2 * math.pi * j / seg_tube
            r = grand_rayon + petit_rayon * math.cos(b)
            ligne.append(bm.verts.new((r * math.cos(a), r * math.sin(a),
                                       petit_rayon * math.sin(b))))
        lignes.append(ligne)
    for i in range(seg):
        for j in range(seg_tube):
            bm.faces.new((lignes[i][j], lignes[(i + 1) % seg][j],
                          lignes[(i + 1) % seg][(j + 1) % seg_tube],
                          lignes[i][(j + 1) % seg_tube]))
    matrice = Matrix.Translation(Vector(centre))
    if rot is not None:
        matrice = matrice @ rot
    matrice = matrice @ Matrix.Diagonal(Vector((*echelle, 1.0)))
    bmesh.ops.transform(bm, matrix=matrice, verts=bm.verts)
    return _creer_objet(nom, bm, mat, True)


def rot(axe: str, degres: float) -> Matrix:
    """Une rotation autour de l'axe X, Y ou Z."""
    return Matrix.Rotation(math.radians(degres), 4, axe)


# --------------------------------------------------------------------------
# Dessins poses sur une surface (yeux, sourcils, embleme)
# --------------------------------------------------------------------------

def _poser_sur(points, cible, direction, decalage: float):
    """Projette des points sur un objet, comme un autocollant."""
    graphe = bpy.context.evaluated_depsgraph_get()
    graphe.update()
    arbre = BVHTree.FromObject(cible, graphe)
    direction = Vector(direction).normalized()
    resultat = []
    for p in points:
        touche = arbre.ray_cast(p - direction * 2.0, direction)[0]
        if touche is None:
            touche = p
        resultat.append(touche - direction * decalage)
    return resultat


def _affiner(points: list, ferme: bool, parts: int = 3) -> list:
    """Ajoute des points entre les points donnes, pour que la forme epouse
    mieux une surface courbe."""
    resultat = []
    nb = len(points)
    for i in range(nb if ferme else nb - 1):
        a, b = points[i], points[(i + 1) % nb]
        for k in range(parts):
            resultat.append(a.lerp(b, k / parts))
    if not ferme:
        resultat.append(points[-1])
    return resultat


def _tourner_vers(bm, direction) -> None:
    """Oriente toutes les faces a l'oppose de `direction` (donc vers nous)."""
    direction = Vector(direction)
    for face in bm.faces:
        face.normal_update()
        if face.normal.dot(direction) > 0:
            face.normal_flip()


def autocollant(nom: str, contour, cible, mat, decalage: float,
                direction=(0.0, 1.0, 0.0)):
    """Une forme plate (liste de points qui en font le tour) collee sur `cible`."""
    contour = _affiner([Vector(p) for p in contour], True, 2)
    milieu = sum(contour, Vector()) / len(contour)
    points = _poser_sur([milieu] + contour, cible, direction, decalage)
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in points]
    nb = len(contour)
    for k in range(nb):
        bm.faces.new((verts[0], verts[1 + k], verts[1 + (k + 1) % nb]))
    _tourner_vers(bm, direction)
    return _creer_objet(nom, bm, mat, True, recalculer=False)


def ruban_colle(nom: str, haut, bas, cible, mat, decalage: float,
                direction=(0.0, 1.0, 0.0)):
    """Une bande (ligne du haut + ligne du bas) collee sur `cible`."""
    haut = _poser_sur(_affiner([Vector(p) for p in haut], False), cible,
                      direction, decalage)
    bas = _poser_sur(_affiner([Vector(p) for p in bas], False), cible,
                     direction, decalage)
    bm = bmesh.new()
    vh = [bm.verts.new(p) for p in haut]
    vb = [bm.verts.new(p) for p in bas]
    for k in range(len(vh) - 1):
        bm.faces.new((vh[k], vh[k + 1], vb[k + 1], vb[k]))
    _tourner_vers(bm, direction)
    return _creer_objet(nom, bm, mat, True, recalculer=False)


def ellipse(cx: float, cz: float, rx: float, rz: float, y: float = -0.5,
            nb: int = 14) -> list:
    """Les points d'un ovale dessine face a nous (plan X-Z)."""
    return [Vector((cx + rx * math.cos(2 * math.pi * k / nb), y,
                    cz + rz * math.sin(2 * math.pi * k / nb))) for k in range(nb)]


# --------------------------------------------------------------------------
# Assemblage et export
# --------------------------------------------------------------------------

def fusionner(objets: list, nom: str, matrice=None, rangs: dict | None = None):
    """Colle plusieurs pieces en un seul objet, modificateurs appliques.

    Les pieces d'origine ne sont pas touchees : on travaille sur des copies.
    `matrice` donne la place de l'objet final (son origine et son orientation).
    `rangs`, si on en donne un (un dict vide), est rempli avec le nom de chaque
    piece et la place de ses points dans l'objet final : {nom: (debut, fin)}.
    Le squelette s'en sert pour savoir quelle piece suit quel os.
    """
    graphe = bpy.context.evaluated_depsgraph_get()
    graphe.update()
    inverse = matrice.inverted() if matrice is not None else Matrix.Identity(4)
    mats = []
    bm = bmesh.new()
    for objet in objets:
        copie = bpy.data.meshes.new_from_object(objet.evaluated_get(graphe))
        copie.transform(inverse @ objet.matrix_world)
        table = []
        for m in copie.materials:
            if m not in mats:
                mats.append(m)
            table.append(mats.index(m))
        if table:
            for poly in copie.polygons:
                poly.material_index = table[min(poly.material_index, len(table) - 1)]
        debut = len(bm.verts)
        bm.from_mesh(copie)
        if rangs is not None:
            rangs[objet.name] = (debut, len(bm.verts))
        bpy.data.meshes.remove(copie)
    maillage = bpy.data.meshes.new(nom)
    bm.to_mesh(maillage)
    bm.free()
    for m in mats:
        maillage.materials.append(m)
    resultat = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(resultat)
    if matrice is not None:
        resultat.matrix_world = matrice
    return resultat


def compter_triangles(objet) -> int:
    objet.data.calc_loop_triangles()
    return len(objet.data.loop_triangles)


def exporter_glb(objets: list, chemin: str) -> None:
    """Ecrit un fichier .glb (le format que Godot lit le mieux)."""
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in objets:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objets[0]
    bpy.ops.export_scene.gltf(filepath=chemin, export_format="GLB",
                              use_selection=True, export_apply=True,
                              export_yup=True, export_animations=False)


def supprimer(objets: list) -> None:
    for o in objets:
        maillage = o.data
        bpy.data.objects.remove(o)
        if maillage is not None and maillage.users == 0:
            bpy.data.meshes.remove(maillage)
