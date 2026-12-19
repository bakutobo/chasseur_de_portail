"""Fabrique tous les modeles d'un coup : heros + 4 armes.

A lancer depuis un terminal ouvert dans le dossier du projet :

    blender -b --python assets/modeles/scripts_blender/generer.py

("-b" veut dire "sans ouvrir la fenetre de Blender".)

Ce que ca ecrit dans assets/modeles :
- sources_blender/*.blend  les modeles en pieces detachees, a retoucher a la main
- heros/heros.glb          le heros en un seul objet, pour Godot
- armes/*.glb              pareil pour chaque arme
- apercus/*.png          les images d'apercu

Ajouter "-- --sans-images" a la fin pour sauter les images (plus rapide).
"""

import os
import sys

DOSSIER_SCRIPTS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, DOSSIER_SCRIPTS)

import bpy  # noqa: E402
from mathutils import Matrix  # noqa: E402

import animations  # noqa: E402
import armes  # noqa: E402
import heros  # noqa: E402
import heros_anime  # noqa: E402
import outils_modele as om  # noqa: E402
import rendu  # noqa: E402

RACINE = os.path.dirname(DOSSIER_SCRIPTS)   # le dossier assets/modeles


def chemin(*morceaux: str) -> str:
    complet = os.path.join(RACINE, *morceaux)
    os.makedirs(os.path.dirname(complet), exist_ok=True)
    return complet


def _poser_gantelets(pieces_par_main: dict) -> dict:
    """Place chaque gantelet la ou est le poignet du heros."""
    places = {}
    for nom, pieces in pieces_par_main.items():
        cote = 1 if nom == "GanteletGauche" else -1
        place = armes.place_gantelet(cote)
        for piece in pieces:
            piece.matrix_world = place
        places[nom] = place
    bpy.context.view_layer.update()
    return places


def fabriquer_heros() -> None:
    """Le heros avec son squelette et toutes ses animations, dans un seul .glb."""
    om.vider_scene()
    maillage, armature, anime, pieces = heros_anime.construire_heros_anime()
    print(f"[modeles] Heros : {om.compter_triangles(maillage)} triangles")
    heros_anime.enregistrer_les_animations(anime)
    armature.animation_data.action = None
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in (maillage, armature):
        o.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.export_scene.gltf(
        filepath=chemin("heros", "heros.glb"), export_format="GLB", use_selection=True,
        export_apply=True, export_yup=True, export_skins=True, export_animations=True,
        export_animation_mode="ACTIONS", export_force_sampling=True,
        export_optimize_animation_size=True, export_anim_single_armature=True,
        export_frame_range=False, export_def_bones=False)
    # La liste des animations, pour la retrouver facilement.
    for nom, duree, _cles in animations.toutes_les_animations():
        print(f"[modeles]   animation {nom} ({duree:.2f} s)")
    # Le .blend garde les pieces detachees ET le heros colle au squelette.
    bpy.ops.wm.save_as_mainfile(filepath=chemin("sources_blender", "heros.blend"), compress=True)


def fabriquer_arme(nom: str, construire) -> None:
    om.vider_scene()
    pieces = construire()
    entier = om.fusionner(pieces, nom.capitalize())
    print(f"[modeles] {nom} : {om.compter_triangles(entier)} triangles")
    om.exporter_glb([entier], chemin("armes", f"{nom}.glb"))
    om.supprimer([entier])
    bpy.ops.wm.save_as_mainfile(filepath=chemin("sources_blender", f"{nom}.blend"), compress=True)


def fabriquer_gantelets() -> None:
    om.vider_scene()
    par_main = armes.construire_gantelets()
    places = _poser_gantelets(par_main)
    entiers = [om.fusionner(par_main[nom], nom, places[nom]) for nom in par_main]
    total = sum(om.compter_triangles(e) for e in entiers)
    print(f"[modeles] gantelets : {total} triangles (les deux)")
    # Un fichier par main : chaque gantelet s'accroche a l'os de sa main.
    for entier, fichier in zip(entiers, ("gantelet_gauche", "gantelet_droit")):
        om.exporter_glb([entier], chemin("armes", f"{fichier}.glb"))
    om.supprimer(entiers)
    bpy.ops.wm.save_as_mainfile(filepath=chemin("sources_blender", "gantelets.blend"),
                                compress=True)


def fabriquer_images() -> None:
    """Reconstruit tout dans une scene "studio photo" et prend les photos."""
    om.vider_scene()
    pieces = heros.construire_heros()
    h = om.fusionner(pieces, "Heros")
    om.supprimer(pieces)
    par_main = armes.construire_gantelets()
    places = _poser_gantelets(par_main)
    gants = [om.fusionner(par_main[nom], nom, places[nom]) for nom in par_main]
    for liste in par_main.values():
        om.supprimer(liste)
    armes_entieres = {}
    for nom, construire in (("katana", armes.construire_katana),
                            ("dague", armes.construire_dague),
                            ("lance", armes.construire_lance)):
        morceaux = construire()
        armes_entieres[nom] = om.fusionner(morceaux, nom.capitalize())
        om.supprimer(morceaux)
    katana, dague, lance = (armes_entieres[n] for n in ("katana", "dague", "lance"))

    rendu.preparer_studio()
    rendu.preparer_style([h] + gants, 0.0045)
    rendu.preparer_style([katana, lance], 0.0030)
    rendu.preparer_style([dague], 0.0016)
    tout = [h, katana, dague, lance] + gants

    def cacher_sauf(visibles: list) -> None:
        for objet in bpy.context.scene.objects:
            if objet.type == "MESH":
                objet.hide_render = objet not in visibles

    # 1. Le heros sous quatre angles
    copies = [rendu.copie_tournee(h, -1.5, 90), rendu.copie_tournee(h, 1.5, -40),
              rendu.copie_tournee(h, 3.0, 180)]
    cacher_sauf([h] + copies)
    rendu.photographier(chemin("apercus", "heros_quatre_vues.png"),
                        (0.75, 0, 1.02), 6.3, taille=(2800, 1050))
    om.supprimer(copies)

    # 2. Le visage de pres
    cacher_sauf([h])
    rendu.photographier(chemin("apercus", "heros_visage.png"), (0.02, 0, 1.76),
                        0.82, taille=(1400, 1150), direction=(0.28, -1, 0.04))

    # 3. Le heros equipe, avec ses armes a cote (pour voir les tailles)
    de_face = Matrix.Rotation(1.5708, 4, "Z")
    katana.matrix_world = Matrix.Translation((-0.95, 0, 0.95)) @ de_face
    dague.matrix_world = Matrix.Translation((-1.40, 0, 1.05)) @ de_face
    lance.matrix_world = Matrix.Translation((1.05, 0, 1.125)) @ de_face
    h.rotation_euler = (0, 0, -0.42)
    for g, nom in zip(gants, par_main):
        g.matrix_world = Matrix.Rotation(-0.42, 4, "Z") @ places[nom]
    cacher_sauf(tout)
    rendu.photographier(chemin("apercus", "heros_et_armes.png"), (-0.17, 0, 1.44),
                        4.9, taille=(2400, 1500), direction=(0, -1, 0.06))

    # 4. Lance et katana couches, vus de pres
    couche = Matrix.Rotation(1.5708, 4, "Y") @ Matrix.Rotation(1.5708, 4, "Z")
    lance.matrix_world = Matrix.Translation((-0.30, 0, 1.45)) @ couche
    katana.matrix_world = Matrix.Translation((-0.35, 0, 1.05)) @ couche
    cacher_sauf([lance, katana])
    rendu.photographier(chemin("apercus", "armes_lance_katana.png"), (0, 0, 1.25),
                        3.0, taille=(2400, 800), direction=(0, -1, 0))

    # 5. Dague et gantelets, vus de pres
    dague.matrix_world = Matrix.Translation((-0.42, 0, 1.0)) @ couche
    a_plat = Matrix.Rotation(1.0, 4, "X")   # penches vers nous : on voit le dessus
    gants[0].matrix_world = Matrix.Translation((0.13, 0, 0.86)) @ a_plat
    gants[1].matrix_world = (Matrix.Translation((0.13, 0, 1.22)) @ a_plat
                             @ Matrix.Rotation(3.1416, 4, "Z"))
    cacher_sauf([dague] + gants)
    rendu.photographier(chemin("apercus", "armes_dague_gantelets.png"),
                        (0, 0, 1.03), 1.15, taille=(2400, 1150), direction=(0, -1, 0))


def main() -> None:
    fabriquer_heros()
    fabriquer_arme("katana", armes.construire_katana)
    fabriquer_arme("dague", armes.construire_dague)
    fabriquer_arme("lance", armes.construire_lance)
    fabriquer_gantelets()
    if "--sans-images" not in sys.argv:
        fabriquer_images()
    print("[modeles] Termine.")


main()
