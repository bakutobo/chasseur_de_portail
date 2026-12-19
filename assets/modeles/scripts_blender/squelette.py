"""Le squelette du heros : les os, et quelle partie du corps suit quel os.

Un squelette, c'est des "os" accroches les uns aux autres (le bras tient a
l'epaule, l'avant-bras au bras...). Quand on tourne un os, tout ce qui est
accroche dessous le suit. Le modele 3D, lui, est colle sur les os : chaque point
du modele a un "poids" par os (0 = ne le suit pas, 1 = le suit entierement).
Aux articulations, un point du coude suit un peu le bras et un peu l'avant-bras :
c'est ce qui evite un coude qui se casse net.

Ici on ne dessine pas ces poids a la main. Le script les calcule : pour chaque
piece du heros, on dit quels os elle a le droit de suivre, et chaque point
choisit selon sa distance a ces os (plus il est pres d'un os, plus il le suit).

Noms des os : G = gauche, D = droite (du point de vue du heros). Dans Blender,
le heros regarde vers -Y, sa gauche est du cote +X.
"""

import math

import bpy
from mathutils import Vector

from heros import ANGLE_BRAS, repere_bras

V = Vector

NOM_SQUELETTE = "Squelette"

# Les os, du bas vers le haut : (nom, parent, debut, fin).
# Le debut d'un os est son articulation (la ou il pivote).


def _os_du_heros() -> list:
    os_ = [
        ("Racine", None, V((0, 0, 0)), V((0, 0, 0.18))),
        ("Bassin", "Racine", V((0, 0, 1.00)), V((0, 0, 1.13))),
        ("Colonne", "Bassin", V((0, 0, 1.13)), V((0, 0, 1.40))),
        ("Torse", "Colonne", V((0, 0, 1.40)), V((0, 0, 1.66))),
        ("Cou", "Torse", V((0, 0, 1.66)), V((0, 0, 1.76))),
        ("Tete", "Cou", V((0, 0, 1.76)), V((0, 0, 2.02))),
        # La cape pend dans le dos, en deux morceaux pour pouvoir onduler.
        ("Cape1", "Torse", V((0, 0.14, 1.68)), V((0, 0.17, 1.28))),
        ("Cape2", "Cape1", V((0, 0.17, 1.28)), V((0, 0.20, 0.88))),
    ]
    for cote, lettre in ((1, "G"), (-1, "D")):
        P, d, paume = repere_bras(cote, ANGLE_BRAS)
        os_ += [
            ("Bras" + lettre, "Torse", P(0.0), P(0.32)),
            ("AvantBras" + lettre, "Bras" + lettre, P(0.32), P(0.63)),
            ("Main" + lettre, "AvantBras" + lettre, P(0.63), P(0.80)),
        ]
        x = cote * 0.095
        os_ += [
            ("Cuisse" + lettre, "Bassin", V((x, 0.0, 1.00)), V((x, 0.0, 0.545))),
            ("Tibia" + lettre, "Cuisse" + lettre, V((x, 0.0, 0.545)), V((x, 0.0, 0.10))),
            ("Pied" + lettre, "Tibia" + lettre, V((x, 0.0, 0.10)), V((x, -0.20, 0.03))),
        ]
    return os_


# Quels os chaque famille de pieces a le droit de suivre.
# "S" est remplace par G ou D selon le cote de la piece.
# Une seule ligne dans la liste = la piece suit cet os sans nuance.
REGLES: dict = {}
for _noms, _os in (
    (("Tete", "Oreille", "Nez", "OeilBlanc", "Iris", "Pupille", "Reflet", "Cil",
      "Sourcil", "Bouche", "CheveuxCalotte", "Frange", "MecheCote", "Meche", "Epi"),
     ["Tete"]),
    (("Cou",), ["Torse", "Cou", "Tete"]),
    (("Col",), ["Torse", "Cou"]),
    (("Bassin", "Ceinture", "BoucleCeinture", "BoucleGemme"), ["Bassin", "Colonne"]),
    (("Sacoche", "SacocheRabat", "SacocheDos"), ["Bassin"]),
    (("Torse", "ManteauHaut", "Embleme"), ["Colonne", "Torse"]),
    (("Jambe",), ["CuisseS", "TibiaS"]),
    (("Genouillere",), ["CuisseS", "TibiaS"]),
    (("BotteTige",), ["TibiaS", "PiedS"]),
    (("Sangle", "Boucle"), ["TibiaS"]),
    (("BottePied", "Semelle"), ["PiedS"]),
    (("SangleCuisse", "Etui", "EtuiRabat"), ["CuisseS"]),
    (("Manche", "Brassard", "BrassardLueur"), ["BrasS", "AvantBrasS"]),
    (("Paume", "Doigt", "Pouce"), ["MainS"]),
    (("Manchette",), ["AvantBrasS", "MainS"]),
    (("EpauliereHaut", "EpauliereBas", "EpauliereGemme"), ["Torse", "BrasS"]),
    (("ManteauPan", "ManteauLisere"), ["Bassin", "CuisseS"]),
    (("Cape",), ["Torse", "Cape1", "Cape2"]),
    (("CapeAttache", "CapeGemme"), ["Torse"]),
):
    for _nom in _noms:
        REGLES[_nom] = _os

PUISSANCE = 3.0     # plus c'est grand, plus un point colle a l'os le plus proche
INFLUENCES_MAX = 4  # un point ne suit jamais plus de 4 os (limite de Godot)


def _distance_segment(p: Vector, a: Vector, b: Vector) -> float:
    """Distance entre le point p et le segment [a, b] (un os)."""
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def construire_squelette(os_=None):
    """Cree l'armature (le squelette) dans la scene et la renvoie.

    `os_` : la liste des os (nom, parent, debut, fin). Si on ne dit rien, ce
    sont ceux du heros. Les monstres donnent les leurs (voir monstres.py).
    """
    if os_ is None:
        os_ = _os_du_heros()
    donnees = bpy.data.armatures.new(NOM_SQUELETTE)
    objet = bpy.data.objects.new(NOM_SQUELETTE, donnees)
    bpy.context.scene.collection.objects.link(objet)
    bpy.context.view_layer.objects.active = objet
    objet.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for nom, parent, debut, fin in os_:
        nouvel_os = donnees.edit_bones.new(nom)
        nouvel_os.head, nouvel_os.tail = debut, fin
        if parent is not None:
            nouvel_os.parent = donnees.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    donnees.display_type = "STICK"
    return objet


def coller_sur_squelette(maillage, squelette, rangs: dict, os_=None, regles=None) -> None:
    """Calcule les poids de chaque point et accroche le maillage au squelette.

    `rangs` vient de `fusionner(..., rangs={})` : il dit quels points du
    maillage viennent de quelle piece.
    `os_` et `regles` : ceux du heros si on ne dit rien, sinon ceux d'un monstre.
    """
    if os_ is None:
        os_ = _os_du_heros()
    if regles is None:
        regles = REGLES
    os_ = {nom: (debut, fin) for nom, _p, debut, fin in os_}
    points = [v.co.copy() for v in maillage.data.vertices]
    groupes = {nom: maillage.vertex_groups.new(name=nom) for nom in os_}
    inconnues = set()

    for nom_piece, (debut, fin) in rangs.items():
        famille = nom_piece.split(".")[0]
        regle = regles.get(famille)
        if regle is None:
            inconnues.add(famille)
            regle = ["Torse"]
        # Le cote : les pieces a gauche du heros (x > 0) sont des pieces G.
        centre_x = sum(points[i].x for i in range(debut, fin)) / max(1, fin - debut)
        lettre = "G" if centre_x > 0 else "D"
        permis = [nom.replace("S", lettre) if nom.endswith("S") else nom for nom in regle]
        for i in range(debut, fin):
            if len(permis) == 1:
                groupes[permis[0]].add([i], 1.0, "REPLACE")
                continue
            poids = []
            for nom in permis:
                a, b = os_[nom]
                distance = _distance_segment(points[i], a, b)
                poids.append((1.0 / (distance + 0.02) ** PUISSANCE, nom))
            poids.sort(reverse=True)
            poids = poids[:INFLUENCES_MAX]
            total = sum(p for p, _n in poids)
            for p, nom in poids:
                groupes[nom].add([i], p / total, "REPLACE")

    if inconnues:
        print("[squelette] Pieces sans regle (collees au torse) :", sorted(inconnues))

    modificateur = maillage.modifiers.new("Squelette", "ARMATURE")
    modificateur.object = squelette
    maillage.parent = squelette


def accrocher_un_objet(objet, squelette, nom_os: str) -> None:
    """Colle un objet a un os (pour une arme ou un gantelet tenu par une main)."""
    objet.parent = squelette
    objet.parent_type = "BONE"
    objet.parent_bone = nom_os
