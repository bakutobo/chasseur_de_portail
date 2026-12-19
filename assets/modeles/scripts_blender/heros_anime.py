"""Le heros avec son squelette et ses animations, pret a etre exporte.

Trois etapes, dans l'ordre :
1. on fabrique le heros (heros.py), on le soude en un seul objet ;
2. on cree le squelette et on colle le heros dessus (squelette.py) ;
3. on enregistre toutes les animations (animations.py).

Ce fichier ne fait que les enchainer. Il sert a generer.py (qui exporte le .glb)
et a apercu_animations.py (qui prend des photos des poses).
"""

import bpy
from mathutils import Matrix, Vector

import animations
import heros
import outils_modele as om
import squelette as sq


def construire_heros_anime() -> tuple:
    """Renvoie (maillage, armature, squelette_anime, pieces)."""
    # Les images par seconde de la scene doivent etre celles des animations,
    # sinon la duree d'un geste serait fausse a l'export.
    bpy.context.scene.render.fps = animations.IMAGES_PAR_SECONDE
    pieces = heros.construire_heros()
    rangs: dict = {}
    maillage = om.fusionner(pieces, "Heros", rangs=rangs)
    armature = sq.construire_squelette()
    sq.coller_sur_squelette(maillage, armature, rangs)
    bpy.context.view_layer.update()
    anime = animations.Squelette(armature, maillage)
    return maillage, armature, anime, pieces


def enregistrer_les_animations(anime, filtre=None) -> list:
    """Fabrique toutes les animations (ou seulement celles dont le nom est dans `filtre`)."""
    noms = []
    for nom, duree, cles in animations.toutes_les_animations():
        if filtre is not None and nom not in filtre:
            continue
        animations.fabriquer_clip(anime, nom, duree, cles)
        noms.append(nom)
        print(f"[animations] {nom} : {len(cles)} cles, {duree:.2f} s")
    return noms


def repere_arme_en_main(pieces: list) -> Matrix:
    """Ou l'arme se tient, dans le repere du squelette, quand le heros est au repos.

    L'origine est au creux du poing droit. La pointe de l'arme (son axe +Z)
    regarde vers l'avant du heros (-Y), le tranchant vers le bas : c'est le sens
    dans lequel les armes ont ete modelisees (voir armes.py).
    """
    points = []
    for piece in pieces:
        if piece.name.split(".")[0] == "Doigt":
            centre = sum((piece.matrix_world @ v.co for v in piece.data.vertices), Vector()) / len(piece.data.vertices)
            if centre.x < 0:   # les doigts de la main droite
                points.append(centre)
    prise = sum(points, Vector()) / len(points)
    return Matrix.Translation(prise) @ Matrix.Rotation(1.5707963, 4, "X")


def repere_os(armature, nom: str) -> Matrix:
    """Le repere d'un os au repos (origine = son articulation, axe Y = sa longueur)."""
    return armature.data.bones[nom].matrix_local.copy()
