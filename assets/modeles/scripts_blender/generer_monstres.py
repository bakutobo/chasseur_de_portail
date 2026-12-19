"""Fabrique les 4 creatures et le boss : modele, squelette, animations, images.

A lancer depuis un terminal ouvert dans le dossier du projet :

    blender -b --python assets/modeles/scripts_blender/generer_monstres.py

Ce que ca ecrit dans assets/modeles :
- monstres/NOM.glb             la creature, son squelette et ses 8 animations, pour Godot
- sources_blender/NOM.blend    la meme en pieces detachees, a retoucher a la main
- apercus/monstres/NOM.png     la creature sous quatre angles
- apercus/monstres/NOM_ANIMATION.png   les poses des animations, de gauche a droite

Apres un `--`, on peut ecrire :
- le nom d'une ou plusieurs creatures pour ne refaire que celles-la
  (rodeur, ombre_rapide, colosse, mage_neant, chevalier_neant) ;
- `--sans-images` pour sauter les images (plus rapide).

Exemple : refaire seulement le Colosse, sans images

    blender -b --python assets/modeles/scripts_blender/generer_monstres.py -- colosse --sans-images
"""

import os
import sys

DOSSIER_SCRIPTS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, DOSSIER_SCRIPTS)

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import animations  # noqa: E402
import animations_boss  # noqa: E402
import animations_monstres  # noqa: E402
import boss  # noqa: E402
import monstres  # noqa: E402
import outils_modele as om  # noqa: E402
import rendu  # noqa: E402
import squelette as sq  # noqa: E402

RACINE = os.path.dirname(DOSSIER_SCRIPTS)   # le dossier assets/modeles

# Le boss se fabrique comme une creature : on l'ajoute aux deux listes.
monstres.CREATURES.update(boss.CREATURES)
animations_monstres.ANIMATIONS.update(animations_boss.ANIMATIONS)

# Les animations dont on photographie les poses (les autres se regardent dans Godot).
ANIMATIONS_EN_IMAGES = ["marche-loop", "preparation", "attaque", "mort", "apparition"]


def chemin(*morceaux: str) -> str:
    complet = os.path.join(RACINE, *morceaux)
    os.makedirs(os.path.dirname(complet), exist_ok=True)
    return complet


def construire(nom: str) -> tuple:
    """Fabrique une creature collee a son squelette, avec ses animations.
    Renvoie (maillage, armature, pieces, clips)."""
    fiche = monstres.CREATURES[nom]
    # Les images par seconde de la scene doivent etre celles des animations.
    bpy.context.scene.render.fps = animations.IMAGES_PAR_SECONDE
    pieces = fiche["construire"]()
    rangs: dict = {}
    nom_objet = "".join(mot.capitalize() for mot in nom.split("_"))
    maillage = om.fusionner(pieces, nom_objet, rangs=rangs)
    armature = sq.construire_squelette(fiche["os"]())
    sq.coller_sur_squelette(maillage, armature, rangs, fiche["os"](),
                            fiche.get("regles", monstres.REGLES))
    bpy.context.view_layer.update()

    anime = animations.Squelette(armature, maillage, fiche["ordre"], fiche.get("os_du_sol"))
    clips = animations_monstres.ANIMATIONS[nom]()
    for nom_clip, duree, cles in clips:
        animations.fabriquer_clip(anime, nom_clip, duree, cles)
        print(f"[monstres]   animation {nom_clip} ({duree:.2f} s, {len(cles)} cles)")
    _remettre_au_repos(armature)
    return maillage, armature, pieces, clips


def _remettre_au_repos(armature) -> None:
    armature.animation_data.action = None
    for os_ in armature.pose.bones:
        os_.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        os_.location = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()


def exporter(nom: str, maillage, armature) -> None:
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in (maillage, armature):
        o.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.export_scene.gltf(
        filepath=chemin("monstres", f"{nom}.glb"), export_format="GLB", use_selection=True,
        export_apply=True, export_yup=True, export_skins=True, export_animations=True,
        export_animation_mode="ACTIONS", export_force_sampling=True,
        export_optimize_animation_size=True, export_anim_single_armature=True,
        export_frame_range=False, export_def_bones=False)
    bpy.ops.wm.save_as_mainfile(filepath=chemin("sources_blender", f"{nom}.blend"), compress=True)


def _copie_figee(objet, decalage: Vector, tourne: float = 0.0):
    """Une copie de l'objet tel qu'il est maintenant (pose comprise)."""
    graphe = bpy.context.evaluated_depsgraph_get()
    maillage = bpy.data.meshes.new_from_object(objet.evaluated_get(graphe))
    copie = bpy.data.objects.new(objet.name + "_copie", maillage)
    bpy.context.scene.collection.objects.link(copie)
    copie.matrix_world = Matrix.Translation(decalage) @ Matrix.Rotation(tourne, 4, "Z")
    return copie


def photographier(nom: str, maillage, armature, pieces: list, clips: list) -> None:
    fiche = monstres.CREATURES[nom]
    hauteur = fiche["hauteur"]
    rendu.preparer_studio()
    rendu.preparer_style([maillage], fiche["contour"])
    for o in [maillage, armature] + pieces:
        o.hide_render = True
    om.boite("Sol", (0, 0, -0.02), (60, 60, 0.04), om.materiau("SolApercu", "#3a4058", 0.9))

    # 1. Quatre angles : face, trois quarts, profil, dos.
    ecart = hauteur * 0.95
    copies = [_copie_figee(maillage, Vector((ecart * i, 0, 0)), angle)
              for i, angle in enumerate((0.0, -0.7, 1.5708, 3.1416))]
    rendu.photographier(chemin("apercus", "monstres", f"{nom}.png"),
                        (ecart * 1.5, 0, hauteur * 0.5), ecart * 4.3,
                        taille=(2200, 760), direction=(0, -1, 0.10))
    om.supprimer(copies)

    # 2. Les poses des animations, vues de trois quarts.
    par_nom = {clip[0]: clip for clip in clips}
    for nom_clip in fiche.get("images", ANIMATIONS_EN_IMAGES):
        _n, _duree, cles = par_nom[nom_clip]
        temps = sorted({t for t, _p, _o in cles})
        if nom_clip.endswith("-loop"):
            temps = temps[:-1:2]   # une boucle : une pose sur deux suffit
        armature.animation_data.action = bpy.data.actions[nom_clip]
        copies = []
        for i, t in enumerate(temps):
            bpy.context.scene.frame_set(round(t * animations.IMAGES_PAR_SECONDE))
            bpy.context.view_layer.update()
            copies.append(_copie_figee(maillage, Vector((ecart * 1.25 * i, 0, 0)), -1.0))
        n = len(temps)
        rendu.photographier(chemin("apercus", "monstres", f"{nom}_{nom_clip}.png"),
                            (ecart * 1.25 * (n - 1) / 2, 0, hauteur * 0.5), ecart * 1.25 * n + 0.6,
                            taille=(min(2400, 420 * n + 200), 620), direction=(0, -1, 0.10))
        om.supprimer(copies)
    _remettre_au_repos(armature)


def main() -> None:
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    avec_images = "--sans-images" not in arguments
    demandes = [a for a in arguments if not a.startswith("--")] or list(monstres.CREATURES)
    for nom in demandes:
        om.vider_scene()
        print(f"[monstres] {nom}")
        maillage, armature, pieces, clips = construire(nom)
        print(f"[monstres]   {om.compter_triangles(maillage)} triangles")
        exporter(nom, maillage, armature)
        if avec_images:
            photographier(nom, maillage, armature, pieces, clips)
    print("[monstres] Termine.")


main()
