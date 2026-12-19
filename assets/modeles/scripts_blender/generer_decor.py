"""Fabrique le kit de decor de la Ville en ruine.

A lancer depuis un terminal ouvert dans le dossier du projet :

    blender -b --python assets/modeles/scripts_blender/generer_decor.py

Ce que ca ecrit dans assets/modeles :
- sources_blender/decor_ville.blend   toutes les pieces rangees en ligne
- decor/ville/*.glb                   une piece = un fichier, pour Godot
- apercus/decor_ville.png             une photo du kit

Les .glb sont ecrits par exporter_lot.py (tache 14) : ce script fabrique le
.blend, puis lui passe la main.

Ajouter `-- --sans-images` a la fin pour sauter la photo.
"""

import os
import sys

DOSSIER_SCRIPTS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, DOSSIER_SCRIPTS)

import bpy  # noqa: E402

import decor  # noqa: E402
import outils_modele as om  # noqa: E402
import rendu  # noqa: E402

RACINE = os.path.dirname(DOSSIER_SCRIPTS)   # le dossier assets/modeles
ECART_ENTRE_PIECES = 6.0                    # metres, dans le .blend seulement


def chemin(*morceaux: str) -> str:
    complet = os.path.join(RACINE, *morceaux)
    os.makedirs(os.path.dirname(complet), exist_ok=True)
    return complet


def fabriquer_kit() -> list:
    """Fabrique les pieces, les colle une par une et les range en ligne."""
    om.vider_scene()
    om.utiliser_collection("Pieces")
    entieres = []
    for rang, (nom, construire) in enumerate(decor.PIECES.items()):
        morceaux = construire()
        entiere = om.fusionner(morceaux, nom)
        om.supprimer(morceaux)
        # fusionner() range l'objet dans la scene : on le met dans "Pieces".
        for col in list(entiere.users_collection):
            col.objects.unlink(entiere)
        bpy.data.collections["Pieces"].objects.link(entiere)
        entiere.location = (rang * ECART_ENTRE_PIECES, 0.0, 0.0)
        entieres.append(entiere)
    return entieres


def fabriquer_image(pieces: list) -> None:
    rendu.preparer_studio("#59627f")
    rendu.preparer_style(pieces, 0.012)
    largeur = len(pieces) * ECART_ENTRE_PIECES
    rendu.photographier(chemin("apercus", "decor_ville.png"),
                        (largeur / 2 - ECART_ENTRE_PIECES / 2, 0, 2.2), largeur + 2,
                        taille=(3200, 700), direction=(0.0, -1.0, 0.35))


def main() -> None:
    pieces = fabriquer_kit()
    for piece in pieces:
        print(f"[decor] {piece.name} : {om.compter_triangles(piece)} triangles")
    bpy.ops.wm.save_as_mainfile(filepath=chemin("sources_blender", "decor_ville.blend"),
                                compress=True)
    # Tache 14 : l'export en lot lit le .blend qu'on vient d'ecrire.
    import exporter_lot  # noqa: F401  (le script s'execute a l'import)
    if "--sans-images" not in sys.argv:
        bpy.ops.wm.open_mainfile(filepath=chemin("sources_blender", "decor_ville.blend"))
        fabriquer_image([o for o in bpy.data.collections["Pieces"].objects])
    print("[decor] Termine.")


main()
