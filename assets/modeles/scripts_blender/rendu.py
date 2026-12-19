"""Les images d'apercu : style dessin anime (aplats + contours noirs).

Attention : ce style est fabrique ici, dans Blender, seulement pour les images.
Les fichiers .glb gardent des matieres simples (couleur + lueur). Dans Godot,
les aplats et les contours viendront d'un shader, a une etape suivante.
"""

import math

import bpy
from mathutils import Vector

import outils_modele as om

EPAISSEUR_CONTOUR: float = 0.0045


def _passer_en_dessin_anime(mat) -> None:
    """Remplace l'eclairage realiste par deux ou trois aplats de couleur."""
    arbre = mat.node_tree
    bsdf = arbre.nodes.get("Principled BSDF")
    if bsdf is None:
        return
    base = tuple(bsdf.inputs["Base Color"].default_value)
    lueur = tuple(bsdf.inputs["Emission Color"].default_value)
    force = bsdf.inputs["Emission Strength"].default_value
    metal = bsdf.inputs["Metallic"].default_value
    arbre.nodes.clear()
    n = arbre.nodes.new
    lien = arbre.links.new

    diffus = n("ShaderNodeBsdfDiffuse")
    vers_couleur = n("ShaderNodeShaderToRGB")
    rampe = n("ShaderNodeValToRGB")
    rampe.color_ramp.interpolation = "CONSTANT"
    e = rampe.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.36, 0.38, 0.50, 1)
    e[1].position, e[1].color = 0.30, (0.68, 0.70, 0.80, 1)
    e3 = e.new(0.62)
    e3.color = (1, 1, 1, 1)
    melange = n("ShaderNodeMixRGB")
    melange.blend_type = "MULTIPLY"
    melange.inputs[0].default_value = 1.0
    melange.inputs[2].default_value = base
    lien(diffus.outputs[0], vers_couleur.inputs[0])
    lien(vers_couleur.outputs[0], rampe.inputs[0])
    lien(rampe.outputs[0], melange.inputs[1])
    sortie_couleur = melange.outputs[0]

    if metal > 0.5:   # un reflet net sur le metal
        brillant = n("ShaderNodeBsdfGlossy")
        brillant.inputs["Roughness"].default_value = 0.25
        b2 = n("ShaderNodeShaderToRGB")
        r2 = n("ShaderNodeValToRGB")
        r2.color_ramp.interpolation = "CONSTANT"
        r2.color_ramp.elements[0].color = (0, 0, 0, 1)
        r2.color_ramp.elements[1].position = 0.55
        r2.color_ramp.elements[1].color = (0.55, 0.6, 0.75, 1)
        ajout = n("ShaderNodeMixRGB")
        ajout.blend_type = "ADD"
        ajout.inputs[0].default_value = 1.0
        lien(brillant.outputs[0], b2.inputs[0])
        lien(b2.outputs[0], r2.inputs[0])
        lien(sortie_couleur, ajout.inputs[1])
        lien(r2.outputs[0], ajout.inputs[2])
        sortie_couleur = ajout.outputs[0]

    emission = n("ShaderNodeEmission")
    lien(sortie_couleur, emission.inputs[0])
    sortie = n("ShaderNodeOutputMaterial")
    if force > 0.0:
        emission2 = n("ShaderNodeEmission")
        emission2.inputs[0].default_value = lueur
        emission2.inputs[1].default_value = force
        somme = n("ShaderNodeAddShader")
        lien(emission.outputs[0], somme.inputs[0])
        lien(emission2.outputs[0], somme.inputs[1])
        lien(somme.outputs[0], sortie.inputs[0])
    else:
        lien(emission.outputs[0], sortie.inputs[0])


def _ajouter_contour(objet, epaisseur: float) -> None:
    """Le contour noir : une coque un peu plus grosse, retournee, dont on ne
    voit que l'interieur. C'est l'astuce classique des jeux en dessin anime."""
    noir = bpy.data.materials.get("Contour")
    if noir is None:
        noir = bpy.data.materials.new("Contour")
        noir.use_nodes = True
        noir.node_tree.nodes.clear()
        e = noir.node_tree.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value = (0.012, 0.012, 0.03, 1)
        s = noir.node_tree.nodes.new("ShaderNodeOutputMaterial")
        noir.node_tree.links.new(e.outputs[0], s.inputs[0])
        noir.use_backface_culling = True
    objet.data.materials.append(noir)
    mod = objet.modifiers.new("Contour", "SOLIDIFY")
    mod.thickness = epaisseur
    mod.offset = 1.0
    mod.use_flip_normals = True
    mod.use_rim = False
    mod.material_offset = len(objet.data.materials)


def preparer_style(objets: list, epaisseur: float = EPAISSEUR_CONTOUR) -> None:
    faits = set()
    for objet in objets:
        for mat in objet.data.materials:
            if mat is not None and mat.name not in faits and mat.name != "Contour":
                faits.add(mat.name)
                _passer_en_dessin_anime(mat)
    for objet in objets:
        _ajouter_contour(objet, epaisseur)


def preparer_studio(fond: str = "#59627f") -> None:
    """Le decor photo : un fond uni, un soleil devant, un contre-jour bleu."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = False
    monde = bpy.data.worlds.new("Studio")
    monde.use_nodes = True
    fond_noeud = monde.node_tree.nodes["Background"]
    fond_noeud.inputs[0].default_value = om.couleur(fond)
    fond_noeud.inputs[1].default_value = 1.0
    scene.world = monde

    def soleil(nom, rotation, force, teinte):
        lampe = bpy.data.lights.new(nom, "SUN")
        lampe.energy = force
        lampe.color = teinte
        lampe.angle = math.radians(2)
        lampe.use_shadow = False   # pas d'ombres portees : aplats plus propres
        objet = bpy.data.objects.new(nom, lampe)
        objet.rotation_euler = [math.radians(a) for a in rotation]
        scene.collection.objects.link(objet)

    soleil("SoleilPrincipal", (58, 0, 32), 3.2, (1.0, 0.97, 0.92))
    soleil("ContreJour", (-62, 0, 205), 1.2, (0.5, 0.7, 1.0))

    # Un halo doux autour de ce qui brille
    try:
        scene.use_nodes = True
        arbre = scene.node_tree
        arbre.nodes.clear()
        couches = arbre.nodes.new("CompositorNodeRLayers")
        halo = arbre.nodes.new("CompositorNodeGlare")
        halo.glare_type = "FOG_GLOW"
        halo.threshold = 1.2
        halo.size = 6
        sortie = arbre.nodes.new("CompositorNodeComposite")
        arbre.links.new(couches.outputs["Image"], halo.inputs["Image"])
        arbre.links.new(halo.outputs["Image"], sortie.inputs["Image"])
    except Exception as erreur:   # le halo est un bonus, pas une obligation
        print("Halo indisponible :", erreur)
        scene.use_nodes = False


def photographier(chemin: str, cible, largeur_vue: float, taille=(2400, 1350),
                  direction=(0.0, -1.0, 0.12), perspective: bool = False) -> None:
    """Prend une photo. `cible` est le point regarde, `largeur_vue` la largeur
    de scene visible (en metres)."""
    scene = bpy.context.scene
    ancienne = scene.camera
    donnees = bpy.data.cameras.new("Camera")
    camera = bpy.data.objects.new("Camera", donnees)
    scene.collection.objects.link(camera)
    cible = Vector(cible)
    direction = Vector(direction).normalized()
    if perspective:
        donnees.lens = 70
        distance = largeur_vue * 70 / 36.0
    else:
        donnees.type = "ORTHO"
        donnees.ortho_scale = largeur_vue
        distance = 12.0
    camera.location = cible + direction * distance
    camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    donnees.clip_end = 100
    scene.camera = camera
    scene.render.resolution_x, scene.render.resolution_y = taille
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = chemin
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(camera)
    scene.camera = ancienne


def copie_tournee(objet, x: float, degres: float, y: float = 0.0):
    """Une copie de l'objet, decalee et tournee, pour le montrer sous un autre angle."""
    copie = objet.copy()
    bpy.context.scene.collection.objects.link(copie)
    copie.location = (x, y, 0.0)
    copie.rotation_euler = (0.0, 0.0, math.radians(degres))
    return copie
