"""Export en lot : des .blend de decor vers des .glb, une piece = un fichier.

A lancer depuis un terminal ouvert dans le dossier du projet :

    blender -b --python assets/modeles/scripts_blender/exporter_lot.py

Que fait-il ? Il regarde tous les fichiers `sources_blender/decor_*.blend`.
Dans chacun, il cherche la collection "Pieces" et ecrit chaque objet dedans
dans son propre fichier .glb :

    sources_blender/decor_ville.blend  ->  decor/ville/mur_ruine.glb, pilier.glb ...

Ca veut dire qu'on peut retoucher un .blend a la main (deplacer un sommet,
changer une couleur), puis relancer cette commande : les .glb sont refaits
sans relancer les scripts qui fabriquent tout.

Le heros, les armes et les monstres ne sont pas touches : leurs .glb
(squelette, animations) sont fabriques par generer.py et generer_monstres.py.

Apres un `--`, on peut ecrire le nom d'un decor pour ne refaire que celui-la :

    blender -b --python assets/modeles/scripts_blender/exporter_lot.py -- ville
"""

import glob
import os
import sys

DOSSIER_SCRIPTS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, DOSSIER_SCRIPTS)

import bpy  # noqa: E402
from mathutils import Matrix  # noqa: E402

import outils_modele as om  # noqa: E402

RACINE = os.path.dirname(DOSSIER_SCRIPTS)   # le dossier assets/modeles
NOM_COLLECTION = "Pieces"


def exporter_blend(fichier_blend: str, dossier_sortie: str) -> int:
    """Ouvre un .blend et ecrit un .glb par objet de la collection "Pieces".
    Renvoie le nombre de fichiers ecrits."""
    bpy.ops.wm.open_mainfile(filepath=fichier_blend)
    collection = bpy.data.collections.get(NOM_COLLECTION)
    if collection is None:
        print(f"[export] {os.path.basename(fichier_blend)} : pas de collection "
              f"'{NOM_COLLECTION}', ignore.")
        return 0
    os.makedirs(dossier_sortie, exist_ok=True)
    nombre = 0
    for objet in list(collection.objects):
        if objet.type != "MESH":
            continue
        # On remet la piece a l'origine pour l'export (dans le .blend, elles
        # sont rangees en ligne pour qu'on puisse les voir toutes).
        place = objet.matrix_world.copy()
        objet.matrix_world = Matrix.Identity(4)
        om.exporter_glb([objet], os.path.join(dossier_sortie, f"{objet.name}.glb"))
        objet.matrix_world = place
        nombre += 1
    print(f"[export] {os.path.basename(fichier_blend)} : {nombre} fichier(s) .glb "
          f"dans {os.path.relpath(dossier_sortie, RACINE)}")
    return nombre


def main() -> None:
    # Ce qui suit un "--" dans la commande : les noms de decors voulus.
    apres = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    voulus = [mot for mot in apres if not mot.startswith("--")]
    total = 0
    for fichier in sorted(glob.glob(os.path.join(RACINE, "sources_blender", "decor_*.blend"))):
        nom = os.path.basename(fichier)[len("decor_"):-len(".blend")]
        if voulus and nom not in voulus:
            continue
        total += exporter_blend(fichier, os.path.join(RACINE, "decor", nom))
    print(f"[export] Termine : {total} fichier(s).")


main()
