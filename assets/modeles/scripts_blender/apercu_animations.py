"""Prend des photos des poses d'une animation, pour voir si le geste est bon.

A lancer depuis la racine du projet :

    blender -b --python assets/modeles/scripts_blender/apercu_animations.py -- katana_1 marche-loop

Apres le `--`, on ecrit le nom des animations voulues (voir animations.py), ou
`tout` pour toutes. Ca ecrit, pour chaque animation, deux images dans
`assets/modeles/apercus/animations/` :
  NOM_profil.png   le heros vu de son cote droit, une pose par cle, de gauche a droite
  NOM_face.png     le heros vu de face

Un arme (katana, dague ou lance) est mise dans la main droite pour les coups
qui en ont une, afin de verifier que la pointe va bien ou on veut.
"""

import os
import sys

DOSSIER_SCRIPTS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, DOSSIER_SCRIPTS)

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import animations  # noqa: E402
import armes  # noqa: E402
import heros_anime  # noqa: E402
import outils_modele as om  # noqa: E402
import rendu  # noqa: E402

RACINE = os.path.dirname(DOSSIER_SCRIPTS)
ARMES_PAR_PREFIXE = {"katana": armes.construire_katana, "dague": armes.construire_dague,
                     "lance": armes.construire_lance}


def _arme_pour(nom_clip: str):
    prefixe = nom_clip.split("_")[0]
    return ARMES_PAR_PREFIXE.get(prefixe)


def _copie_figee(objet, decalage, matrice=None):
    """Une copie de l'objet tel qu'il est maintenant (pose comprise), decalee."""
    graphe = bpy.context.evaluated_depsgraph_get()
    maillage = bpy.data.meshes.new_from_object(objet.evaluated_get(graphe))
    copie = bpy.data.objects.new(objet.name + "_copie", maillage)
    bpy.context.scene.collection.objects.link(copie)
    base = matrice if matrice is not None else Matrix.Identity(4)
    copie.matrix_world = Matrix.Translation(decalage) @ base
    return copie


def main() -> None:
    demandes = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["marche-loop"]
    om.vider_scene()
    maillage, armature, anime, pieces = heros_anime.construire_heros_anime()
    tout = [nom for nom, _d, _c in animations.toutes_les_animations()]
    noms = tout if demandes == ["tout"] else demandes
    heros_anime.enregistrer_les_animations(anime, filtre=noms)

    repere_main = heros_anime.repere_arme_en_main(pieces)
    decalage_arme = armature.data.bones["MainD"].matrix_local.inverted() @ repere_main

    rendu.preparer_studio()
    for o in [maillage, armature] + pieces:
        o.hide_render = True
    sol = om.boite("Sol", (0, 0, -0.02), (40, 40, 0.04), om.materiau("SolApercu", "#3a4058", 0.9))
    sol.hide_render = False

    dossier = os.path.join(RACINE, "apercus", "animations")
    os.makedirs(dossier, exist_ok=True)

    for nom in noms:
        donnees = {c[0]: c for c in animations.toutes_les_animations()}[nom]
        _nom, duree, cles = donnees
        temps = sorted({t for t, _p, _o in cles})
        action = bpy.data.actions[nom]
        armature.animation_data_create()
        armature.animation_data.action = action

        construire_arme = _arme_pour(nom)
        arme_objet = None
        if construire_arme is not None:
            morceaux = construire_arme()
            arme_objet = om.fusionner(morceaux, "ArmeApercu")
            om.supprimer(morceaux)
            arme_objet.hide_render = True

        copies = []
        for i, t in enumerate(temps):
            bpy.context.scene.frame_set(round(t * animations.IMAGES_PAR_SECONDE))
            bpy.context.view_layer.update()
            copies.append((i, t, _copie_figee(maillage, (0, 0, 0)),
                           _copie_arme(arme_objet, armature, decalage_arme)))

        # Deux rangees : de profil (decalees le long de Y), et de face (le long de X).
        ecart = 2.0 if nom.startswith("lance") else 1.7
        n = len(temps)
        bases = {id(o): o.matrix_world.copy() for _i, _t, c, a in copies for o in (c, a) if o}
        for vue, direction, axe in (("profil", (-1, 0, 0.05), 1), ("face", (0, -1, 0.05), 0)):
            for i, _t, corps, arme in copies:
                decalage = Vector((ecart * i, 0, 0)) if axe == 0 else Vector((0, -ecart * i, 0))
                for objet in (corps, arme):
                    if objet is not None:
                        objet.hide_render = False
                        objet.matrix_world = Matrix.Translation(decalage) @ bases[id(objet)]
            milieu = ecart * (n - 1) / 2
            centre = (milieu, 0, 1.0) if axe == 0 else (0, -milieu, 1.0)
            rendu.photographier(os.path.join(dossier, f"{nom}_{vue}.png"), centre,
                                ecart * n + 0.8, taille=(min(2600, 330 * n + 300), 560),
                                direction=direction)
        for _i, _t, corps, arme in copies:
            for objet in (corps, arme):
                if objet is not None:
                    om.supprimer([objet])
        if arme_objet is not None:
            om.supprimer([arme_objet])
        print(f"[apercu] {nom} : {n} poses photographiees")


def _copie_arme(arme_objet, armature, decalage_arme):
    if arme_objet is None:
        return None
    main = armature.pose.bones["MainD"].matrix
    graphe = bpy.context.evaluated_depsgraph_get()
    maillage = bpy.data.meshes.new_from_object(arme_objet.evaluated_get(graphe))
    copie = bpy.data.objects.new("ArmeCopie", maillage)
    bpy.context.scene.collection.objects.link(copie)
    copie.matrix_world = armature.matrix_world @ main @ decalage_arme
    return copie


main()
