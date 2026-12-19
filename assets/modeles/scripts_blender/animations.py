"""Les animations du heros, ecrites par le code (pas de souris, pas de capture).

Comment on decrit un geste
--------------------------
Une animation, c'est une suite de POSES a des instants precis ("cles").
Entre deux poses, Blender (puis Godot) calcule tout seul les images du milieu.

Une pose dit, pour quelques os, vers ou ils regardent. Les os qu'on ne
cite pas restent comme dans la pose de repos. Trois facons de parler a un os :

- `E(rx, ry, rz)`  pour le tronc et la tete : une rotation en degres.
      rx > 0 : penche vers l'avant     ry > 0 : penche vers la gauche du heros
      rz > 0 : tourne vers la gauche du heros
- `Vd(cote, dehors, avant, haut)`  pour un bras ou une jambe : la direction
  dans laquelle l'os pointe. `dehors` = vers le cote du membre, `avant` = vers
  l'avant du heros, `haut` = vers le haut. Exemple : un bras qui pend tout
  droit = (0, 0, -1) ; un avant-bras tendu vers l'avant = (0, 1, 0).
- `Vise(cote, dehors, avant, haut)`  pour la main qui tient une arme : la
  direction dans laquelle pointe la POINTE de l'arme.

Les chiffres n'ont pas besoin d'etre normalises : (0, 1, 1) veut dire
"a mi-chemin entre devant et en haut".

Les pieds au sol
----------------
Apres avoir pose le corps, le script mesure le point le plus bas du heros et
descend (ou monte) tout le corps pour que ce point touche exactement le sol.
Le heros ne s'enfonce donc jamais dans le sol et ne flotte pas, meme accroupi.
Pour les sauts, on coupe cette regle avec `sol=False`.

Les horaires des coups (duree, instant du coup) viennent de `armes.gd` dans Godot :
le coup touche au moment exact ou le bras est tendu.
"""

import math

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

V = Vector

IMAGES_PAR_SECONDE = 60

# Les os, du parent aux enfants (un parent est toujours avant ses enfants).
ORDRE = ["Racine", "Bassin", "Colonne", "Torse", "Cou", "Tete", "Cape1", "Cape2",
         "BrasG", "AvantBrasG", "MainG", "BrasD", "AvantBrasD", "MainD",
         "CuisseG", "TibiaG", "PiedG", "CuisseD", "TibiaD", "PiedD"]


# --------------------------------------------------------------------------
# Le vocabulaire des poses
# --------------------------------------------------------------------------

def E(rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> tuple:
    return ("e", rx, ry, rz)


def _vecteur(cote: int, dehors: float, avant: float, haut: float) -> Vector:
    """(dehors, avant, haut) du point de vue du heros -> axes de Blender."""
    return V((cote * dehors, -avant, haut)).normalized()


def Vd(cote: int, dehors: float, avant: float, haut: float) -> tuple:
    return ("v",) + tuple(_vecteur(cote, dehors, avant, haut))


def Vise(cote: int, dehors: float, avant: float, haut: float) -> tuple:
    return ("a",) + tuple(_vecteur(cote, dehors, avant, haut))


G, D = 1, -1                 # les deux cotes
LETTRE = {G: "G", D: "D"}


def _lacet(spec: tuple, degres: float) -> tuple:
    """Tourne une direction autour de la verticale (positif = vers la gauche du heros)."""
    a = math.radians(degres)
    x, y, z = spec[1:]
    return (spec[0], x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), z)


def bras(cote: int, haut_bras: tuple, avant_bras: tuple, main=None, lacet: float = 0.0) -> dict:
    """Un bras entier. Chaque tuple est (dehors, avant, haut).
    `lacet` : de combien le tronc est tourne (degres). Le bras est decrit comme
    si le tronc regardait droit devant, et suit le tronc tourne."""
    lettre = LETTRE[cote]
    pose = {"Bras" + lettre: _lacet(Vd(cote, *haut_bras), lacet),
            "AvantBras" + lettre: _lacet(Vd(cote, *avant_bras), lacet)}
    if main is not None:
        pose["Main" + lettre] = _lacet(Vise(cote, *main), lacet)
    return pose


def jambe(cote: int, hanche: float, genou: float, ecart: float = 0.0,
          talon: float = 0.0, pivot: float = 0.0) -> dict:
    """Une jambe. `hanche` : la cuisse part vers l'avant de tant de degres
    (negatif = vers l'arriere). `genou` : le genou se plie de tant de degres.
    `ecart` : la jambe s'ouvre vers le cote. `talon` : le talon se leve (degres).
    `pivot` : le pied tourne sur lui-meme (positif = vers la gauche)."""
    lettre = LETTRE[cote]
    h, k = math.radians(hanche), math.radians(genou)
    pied = V(_lacet(("v", 0.0, -1.0, -0.33 - math.tan(math.radians(talon))), pivot)[1:]).normalized()
    return {
        "Cuisse" + lettre: ("v",) + tuple(V((cote * ecart, -math.sin(h), -math.cos(h))).normalized()),
        "Tibia" + lettre: ("v",) + tuple(V((cote * ecart, -math.sin(h - k), -math.cos(h - k))).normalized()),
        "Pied" + lettre: ("v",) + tuple(pied),
    }


def jambes(hg: float, kg: float, hd: float, kd: float, ecart: float = 0.05,
           talon_g: float = 0.0, talon_d: float = 0.0, pivot_g: float = 0.0,
           pivot_d: float = 0.0) -> dict:
    return {**jambe(G, hg, kg, ecart, talon_g, pivot_g), **jambe(D, hd, kd, ecart, talon_d, pivot_d)}


def pose(*morceaux: dict, **os_: tuple) -> dict:
    """Assemble une pose : des morceaux (bras, jambes) et des os cites par nom."""
    resultat: dict = {}
    for morceau in morceaux:
        resultat.update(morceau)
    resultat.update(os_)
    return resultat


def cle(t: float, p: dict, sol: bool = True, haut: float = 0.0, deplace=(0.0, 0.0)) -> tuple:
    """Une cle : l'instant, la pose, et les options.
    sol=False : on ne colle pas les pieds au sol (sauts).
    haut : le corps monte de tant de metres en plus.
    deplace : (cote, avant) le corps glisse de tant de metres."""
    return (t, p, {"sol": sol, "haut": haut, "deplace": deplace})


# --------------------------------------------------------------------------
# Le calcul : d'une pose a de vraies rotations d'os
# --------------------------------------------------------------------------

class Squelette:
    """Connait le squelette au repos et sait le mettre en pose."""

    def __init__(self, armature, maillage, ordre=None, os_du_sol=None):
        # `ordre` : les os du parent aux enfants. Ceux du heros si on ne dit rien.
        # `os_du_sol` : pour poser les pieds au sol, on ne regarde que les points
        # qui suivent ces os (le boss : ses jambes, pas son epee). Tous si on ne dit rien.
        self.armature = armature
        self.maillage = maillage
        self.ordre = ordre if ordre is not None else ORDRE
        self.points_du_sol = None
        if os_du_sol is not None:
            numeros = {maillage.vertex_groups[nom].index for nom in os_du_sol}
            self.points_du_sol = [v.index for v in maillage.data.vertices
                                  if any(g.group in numeros and g.weight > 0.5 for g in v.groups)]
        self.repos = {}
        for os_ in armature.data.bones:
            self.repos[os_.name] = {
                "q": os_.matrix_local.to_3x3(),
                "dir": (os_.tail_local - os_.head_local).normalized(),
                "parent": os_.parent.name if os_.parent else None,
            }
        for pb in armature.pose.bones:
            pb.rotation_mode = "QUATERNION"

    def mettre_en_pose(self, p: dict, haut: float = 0.0, deplace=(0.0, 0.0),
                       sol: bool = True) -> None:
        """Applique la pose p. Corrige la hauteur pour que les pieds touchent le sol."""
        cumul: dict = {}
        for nom in self.ordre:
            info = self.repos[nom]
            parent = cumul[info["parent"]] if info["parent"] else Matrix.Identity(3)
            racine = cumul.get("Racine", Matrix.Identity(3))
            spec = p.get(nom)
            if nom == "Cape1" and spec is None:
                total = self._suivre(cumul["Torse"], 0.45, p.get("traine", 0.0))
            elif nom == "Cape2" and spec is None:
                total = self._suivre(cumul["Cape1"], 0.65, p.get("traine", 0.0) * 0.6)
            elif spec is None:
                total = parent
            elif spec[0] == "e":
                total = parent @ Euler(tuple(math.radians(a) for a in spec[1:]), "XYZ").to_matrix()
            elif spec[0] == "v":
                total = racine @ info["dir"].rotation_difference(V(spec[1:])).to_matrix()
            else:   # "a" : on vise avec la pointe de l'arme (qui regarde vers -Y au repos)
                total = racine @ V((0.0, -1.0, 0.0)).rotation_difference(V(spec[1:])).to_matrix()
            cumul[nom] = total
            relatif = parent.inverted() @ total
            base = info["q"].inverted() @ relatif @ info["q"]
            self.armature.pose.bones[nom].rotation_quaternion = base.to_quaternion()
            self.armature.pose.bones[nom].location = (0.0, 0.0, 0.0)

        decalage = V((deplace[0], -deplace[1], 0.0))
        self._placer_racine(decalage)
        if sol:
            bpy.context.view_layer.update()
            decalage.z = -self._point_le_plus_bas() + haut
        else:
            decalage.z = haut
        self._placer_racine(decalage)

    @staticmethod
    def _suivre(parent: Matrix, part: float, traine_degres: float) -> Matrix:
        """La cape ne suit le corps qu'a moitie : elle pend, et trainasse en arriere."""
        moitie = Quaternion().slerp(parent.to_quaternion(), part)
        traine = Matrix.Rotation(math.radians(traine_degres), 3, "X")
        return traine @ moitie.to_matrix()

    def _placer_racine(self, decalage: Vector) -> None:
        racine = self.armature.pose.bones["Racine"]
        q = self.repos["Racine"]["q"]
        racine.location = q.inverted() @ decalage

    def _point_le_plus_bas(self) -> float:
        graphe = bpy.context.evaluated_depsgraph_get()
        evalue = self.maillage.evaluated_get(graphe)
        maillage = evalue.to_mesh()
        if self.points_du_sol is None:
            bas = min(v.co.z for v in maillage.vertices)
        else:
            bas = min(maillage.vertices[i].co.z for i in self.points_du_sol)
        evalue.to_mesh_clear()
        return bas


# --------------------------------------------------------------------------
# Fabriquer une animation a partir de ses cles
# --------------------------------------------------------------------------

def fabriquer_clip(squelette: Squelette, nom: str, duree: float, cles: list) -> None:
    """Pose le heros a chaque cle et enregistre les rotations dans une action."""
    arm = squelette.armature
    arm.animation_data_create()
    action = bpy.data.actions.new(nom)
    action.use_fake_user = True
    arm.animation_data.action = action
    for t, p, options in cles:
        squelette.mettre_en_pose(p, options["haut"], options["deplace"], options["sol"])
        image = round(t * IMAGES_PAR_SECONDE)
        for pb in arm.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=image)
            if pb.name == "Racine":
                pb.keyframe_insert("location", frame=image)
    arm.animation_data.action = None


# --------------------------------------------------------------------------
# Les poses de base
# --------------------------------------------------------------------------

def garde(souffle: float = 0.0, avant: float = 0.0) -> dict:
    """La position d'attente : genoux plies, poings devant, arme levee."""
    return pose(
        jambes(10 + avant, 18 + avant, -6, 20, ecart=0.07),
        bras(G, (0.4, 0.1, -0.7), (0.0, 0.8, 0.5)),
        bras(D, (0.4, 0.1, -0.7), (0.0, 0.8, 0.5), main=(0.0, 0.6, 0.8)),
        Colonne=E(4 + souffle), Torse=E(2 + souffle * 0.5, 0, -8), Tete=E(-5, 0, 6),
        Bassin=E(0, 0, 3),
    )


def _cycle(nom: str, duree: float, **r) -> tuple:
    """Marche ou course : une boucle fabriquee par des formules.

    Les parametres (en degres) : balance_h = amplitude de la hanche,
    genou0/genou1 = pli du genou au repos / en plus quand la jambe passe,
    balance_b = amplitude des bras, coude = pli du coude, penche = inclinaison
    du tronc, torsion = rotation des epaules, traine = la cape vole en arriere.
    """
    n = 8
    cles = []
    for i in range(n + 1):
        phi = 2 * math.pi * (i % n) / n
        t = duree * i / n
        jg = _jambe_cycle(phi, r)
        jd = _jambe_cycle(phi + math.pi, r)
        angle_bg = -r["balance_b"] * math.sin(phi)         # bras gauche (oppose a la jambe gauche)
        angle_bd = r["balance_b"] * math.sin(phi)
        p = pose(
            {**jambe(G, jg[0], jg[1], 0.05, jg[2]), **jambe(D, jd[0], jd[1], 0.05, jd[2])},
            _bras_cycle(G, angle_bg, r["coude"]),
            _bras_cycle(D, angle_bd, r["coude"]),
            Bassin=E(0, 2.5 * math.sin(phi), -r["torsion"] * 0.5 * math.sin(phi)),
            Colonne=E(r["penche"] * 0.6, 0, r["torsion"] * 0.4 * math.sin(phi)),
            Torse=E(r["penche"] * 0.5, 0, r["torsion"] * 0.8 * math.sin(phi)),
            Tete=E(-r["penche"] * 0.9, 0, -r["torsion"] * 0.8 * math.sin(phi)),
            traine=r["traine"],
        )
        cles.append(cle(t, p))
    return nom, duree, cles


def _jambe_cycle(phi: float, r: dict) -> tuple:
    hanche = r["balance_h"] * math.sin(phi) + r["hanche0"]
    passage = max(0.0, math.cos(phi + 0.35))
    genou = r["genou0"] + r["genou1"] * passage ** 1.5
    talon = r["talon"] * max(0.0, -math.sin(phi + 0.2)) ** 1.2
    return hanche, genou, talon


def _bras_cycle(cote: int, angle: float, coude: float) -> dict:
    a = math.radians(angle)
    haut_bras = (0.30, math.sin(a), -math.cos(a))
    f = math.radians(angle + coude)
    avant_bras = (0.15, math.sin(f), -math.cos(f))
    main = None
    if cote == D:   # la main de l'arme pointe l'arme vers l'avant et le haut
        main = (0.1, math.sin(f + 0.5), -math.cos(f + 0.5))
    return bras(cote, haut_bras, avant_bras, main)


# --------------------------------------------------------------------------
# Toutes les animations
# --------------------------------------------------------------------------

def toutes_les_animations() -> list:
    """Renvoie [(nom, duree, cles), ...]. Le nom finit par -loop si ca boucle."""
    clips = []

    # ---- au sol : repos, marche, course -------------------------------
    clips.append(("repos-loop", 2.4, [
        cle(0.0, garde(0.0)),
        cle(1.2, garde(1.8)),
        cle(2.4, garde(0.0)),
    ]))
    clips.append(_cycle("marche-loop", 0.64, balance_h=26, hanche0=4, genou0=14, genou1=48,
                        talon=30, balance_b=30, coude=75, penche=8, torsion=12, traine=12))
    clips.append(_cycle("course-loop", 0.46, balance_h=40, hanche0=10, genou0=26, genou1=70,
                        talon=45, balance_b=46, coude=95, penche=22, torsion=18, traine=35))

    # ---- saut ---------------------------------------------------------
    en_l_air = pose(
        jambes(34, 70, -12, 40, ecart=0.08),
        bras(G, (0.7, 0.2, 0.7), (0.6, 0.3, 0.8)),
        bras(D, (0.7, 0.2, 0.7), (0.6, 0.3, 0.8), main=(0.3, 0.4, 0.9)),
        Colonne=E(6), Torse=E(2), Tete=E(-6), traine=-10)
    clips.append(("saut", 0.22, [
        cle(0.0, pose(jambes(52, 100, 46, 100, 0.08), bras(G, (0.3, -0.5, -0.8), (0.0, 0.3, -0.9)),
                      bras(D, (0.3, -0.5, -0.8), (0.0, 0.3, -0.9), main=(0.0, 0.7, 0.7)),
                      Colonne=E(24), Torse=E(12), Tete=E(-18))),
        cle(0.12, pose(jambes(-6, 6, -10, 8, 0.05, 40, 40), bras(G, (0.4, 0.5, 0.9), (0.3, 0.5, 1.0)),
                       bras(D, (0.4, 0.5, 0.9), (0.3, 0.5, 1.0), main=(0.2, 0.6, 0.9)),
                       Colonne=E(-4), Torse=E(-2), Tete=E(2)), sol=False),
        cle(0.22, en_l_air, sol=False),
    ]))
    clips.append(("chute-loop", 0.6, [
        cle(0.0, en_l_air, sol=False),
        cle(0.3, pose(jambes(26, 62, -18, 48, 0.1), bras(G, (0.9, 0.0, 0.5), (0.8, 0.2, 0.5)),
                      bras(D, (0.9, 0.0, 0.5), (0.8, 0.2, 0.5), main=(0.5, 0.4, 0.8)),
                      Colonne=E(4), Torse=E(0), Tete=E(-4), traine=-25), sol=False),
        cle(0.6, en_l_air, sol=False),
    ]))
    clips.append(("atterrissage", 0.25, [
        cle(0.0, pose(jambes(60, 110, 54, 108, 0.12), bras(G, (0.6, 0.4, -0.5), (0.2, 0.7, 0.2)),
                      bras(D, (0.6, 0.4, -0.5), (0.2, 0.7, 0.2), main=(0.1, 0.7, 0.7)),
                      Colonne=E(28), Torse=E(12), Tete=E(-22))),
        cle(0.25, garde(0.0)),
    ]))

    # ---- esquive, touche, garde, K.O. ---------------------------------
    clips.append(("esquive", 0.28, [
        cle(0.0, garde(0.0, 4)),
        cle(0.07, pose(jambes(58, 78, -58, 18, 0.1), bras(G, (0.4, -0.8, -0.4), (0.2, -0.8, -0.4)),
                       bras(D, (0.4, -0.8, -0.4), (0.2, -0.8, -0.4), main=(0.1, 0.4, 0.2)),
                       Colonne=E(44), Torse=E(22), Tete=E(-50), Bassin=E(8), traine=40)),
        cle(0.18, pose(jambes(50, 66, -52, 14, 0.1), bras(G, (0.5, -0.7, -0.3), (0.3, -0.7, -0.3)),
                       bras(D, (0.5, -0.7, -0.3), (0.3, -0.7, -0.3), main=(0.1, 0.4, 0.2)),
                       Colonne=E(40), Torse=E(20), Tete=E(-46), Bassin=E(6), traine=38)),
        cle(0.28, garde(0.0, 6)),
    ]))
    clips.append(("touche", 0.45, [
        cle(0.0, garde(0.0)),
        cle(0.07, pose(jambes(4, 26, -14, 30, 0.09), bras(G, (0.8, -0.2, -0.3), (0.7, 0.2, -0.1)),
                       bras(D, (0.8, -0.2, -0.3), (0.7, 0.2, -0.1), main=(0.4, 0.4, 0.6)),
                       Colonne=E(-22), Torse=E(-14, 0, 8), Tete=E(-22, 0, -8), traine=20),
            deplace=(0.0, -0.10)),
        cle(0.22, pose(jambes(8, 26, -10, 26, 0.08), bras(G, (0.6, 0.0, -0.5), (0.3, 0.5, 0.2)),
                       bras(D, (0.6, 0.0, -0.5), (0.3, 0.5, 0.2), main=(0.2, 0.6, 0.8)),
                       Colonne=E(-8), Torse=E(-4, 0, 3), Tete=E(-8))),
        cle(0.45, garde(0.0)),
    ]))
    clips.append(("garde", 0.3, [
        cle(0.0, garde(0.0)),
        cle(0.10, pose(jambes(16, 34, -8, 32, 0.09),
                       bras(G, (0.2, 0.5, -0.1), (-0.7, 0.7, 0.8)),
                       bras(D, (0.2, 0.5, -0.1), (-0.7, 0.7, 0.8), main=(-0.5, 0.5, 0.9)),
                       Colonne=E(12), Torse=E(6), Tete=E(-12))),
        cle(0.3, pose(jambes(16, 34, -8, 32, 0.09),
                      bras(G, (0.2, 0.5, -0.1), (-0.7, 0.7, 0.8)),
                      bras(D, (0.2, 0.5, -0.1), (-0.7, 0.7, 0.8), main=(-0.5, 0.5, 0.9)),
                      Colonne=E(12), Torse=E(6), Tete=E(-12))),
    ]))
    couche = pose(
        jambes(10, 40, 4, 60, 0.18),
        bras(G, (1.0, -0.1, -0.1), (1.0, -0.3, -0.1)),
        bras(D, (1.0, -0.1, -0.1), (1.0, -0.3, -0.1), main=(0.8, 0.2, 0.1)),
        Racine=E(-90, 0, 6), Tete=E(-8), Colonne=E(-4))
    clips.append(("ko", 0.9, [
        cle(0.0, garde(0.0)),
        cle(0.12, pose(jambes(2, 24, -16, 34, 0.1), bras(G, (0.9, -0.3, -0.2), (0.8, -0.1, 0.0)),
                       bras(D, (0.9, -0.3, -0.2), (0.8, -0.1, 0.0), main=(0.4, 0.4, 0.6)),
                       Colonne=E(-26), Torse=E(-16), Tete=E(-26), traine=25),
            deplace=(0.0, -0.18)),
        cle(0.40, pose(jambes(6, 70, -2, 78, 0.1), bras(G, (1.0, -0.2, 0.2), (0.9, -0.2, 0.3)),
                       bras(D, (1.0, -0.2, 0.2), (0.9, -0.2, 0.3), main=(0.6, 0.2, 0.5)),
                       Racine=E(-34), Colonne=E(-14), Torse=E(-8), Tete=E(-14)),
            deplace=(0.0, -0.35)),
        cle(0.72, pose(couche, Racine=E(-82, 0, 4)), deplace=(0.0, -0.4)),
        cle(0.9, couche, deplace=(0.0, -0.4)),
    ]))
    clips.append(("releve", 0.9, [
        cle(0.0, couche, deplace=(0.0, -0.4)),
        cle(0.30, pose(jambes(60, 120, 30, 120, 0.2), bras(G, (0.5, 0.2, -0.9), (0.2, 0.2, -1.0)),
                       bras(D, (0.5, 0.2, -0.9), (0.2, 0.2, -1.0), main=(0.2, 0.5, 0.4)),
                       Racine=E(-52), Colonne=E(24), Torse=E(10), Tete=E(-30)),
            deplace=(0.0, -0.3)),
        cle(0.62, pose(jambes(56, 112, 48, 108, 0.12), bras(G, (0.4, 0.3, -0.7), (0.1, 0.6, -0.1)),
                       bras(D, (0.4, 0.3, -0.7), (0.1, 0.6, -0.1), main=(0.1, 0.6, 0.6)),
                       Colonne=E(30), Torse=E(12), Tete=E(-24))),
        cle(0.9, garde(0.0)),
    ]))

    clips += _attaques_poings()
    clips += _attaques_dague()
    clips += _attaques_katana()
    clips += _attaques_lance()
    return clips


# --------------------------------------------------------------------------
# Les coups
# --------------------------------------------------------------------------
# Pour chaque coup : la duree du geste et le "moment du coup" viennent de
# armes.gd. Les poses des cles tombent pile sur ces instants.

def _corps_boxe(lacet: float, penche: float = 0.0, incline: float = 0.0) -> dict:
    """Le tronc d'un boxeur : les hanches et les epaules tournent ensemble, la
    tete reste tournee vers la cible et le menton est rentre."""
    return dict(
        Bassin=E(0, 0, lacet * 0.30),
        Colonne=E(penche * 0.5, incline, lacet * 0.35),
        Torse=E(penche * 0.5, 0, lacet * 0.35),
        Tete=E(9 - penche * 0.3, 0, -lacet * 0.85),
    )


# La garde de boxe (droitier) : le pied gauche devant, le tronc tourne de 28 degres
# vers la droite, le poing gauche devant, le droit pres du menton, les coudes rentres.
GARDE_LACET = -28.0


def _bras_garde(lacet: float, gauche_haut: float = 0.65, droit_haut: float = 0.80) -> dict:
    return {**bras(G, (0.35, 0.30, -0.85), (0.05, 0.75, gauche_haut), lacet=lacet),
            **bras(D, (0.20, -0.05, -0.95), (-0.25, 0.55, droit_haut), lacet=lacet)}


def garde_boxe(souffle: float = 0.0) -> dict:
    return pose(
        jambes(16, 28, -12, 30, 0.09, 0, 12, -12, -42),
        _bras_garde(GARDE_LACET), _corps_boxe(GARDE_LACET, 6 + souffle))


def _attaques_poings() -> list:
    # 1. Direct du droit (le cross) : on charge un peu, puis la hanche et l'epaule
    # tournent d'un bloc, le poing part tout droit, la jambe arriere pivote.
    cross = [
        cle(0.0, garde_boxe()),
        cle(0.05, pose(jambes(10, 34, -10, 40, 0.09, 0, 14, -14, -50),
                       bras(G, (0.30, 0.30, -0.85), (0.05, 0.75, 0.70), lacet=-40),
                       bras(D, (0.30, -0.50, -0.80), (-0.10, 0.45, 0.85), lacet=-40),
                       _corps_boxe(-40, 4)), deplace=(0.0, -0.04)),
        cle(0.115, pose(jambes(30, 38, -22, 12, 0.09, 0, 38, 0, 16),
                        bras(G, (0.25, 0.10, -0.95), (0.00, 0.50, 0.85), lacet=8),
                        bras(D, (-0.05, 0.95, 0.30), (-0.05, 1.00, 0.28), lacet=8),
                        _corps_boxe(8, 12)), deplace=(0.0, 0.10)),
        cle(0.17, pose(jambes(30, 38, -22, 12, 0.09, 0, 38, 0, 16),
                       bras(G, (0.25, 0.10, -0.95), (0.00, 0.50, 0.85), lacet=10),
                       bras(D, (-0.05, 0.95, 0.30), (-0.05, 1.00, 0.28), lacet=10),
                       _corps_boxe(10, 12)), deplace=(0.0, 0.10)),
        cle(0.3, garde_boxe()),
    ]
    # 2. Crochet du gauche : le coude monte a hauteur d'epaule, le poing decrit un
    # arc de la gauche vers le centre, tout le tronc fouette vers la droite.
    crochet = [
        cle(0.0, garde_boxe()),
        cle(0.05, pose(jambes(22, 42, -12, 28, 0.09, 0, 18, 10, -40),
                       bras(G, (1.00, 0.00, 0.15), (0.45, 0.70, 0.15), lacet=4),
                       bras(D, (0.20, -0.05, -0.95), (-0.25, 0.55, 0.80), lacet=4),
                       _corps_boxe(4, 6)), deplace=(0.0, 0.02)),
        cle(0.115, pose(jambes(30, 44, -14, 24, 0.09, 0, 24, -34, -30),
                        bras(G, (0.75, 0.55, 0.15), (-0.25, 0.95, 0.00), lacet=0),
                        bras(D, (0.10, 0.15, -0.95), (-0.35, 0.60, 0.75), lacet=-40),
                        _corps_boxe(-44, 8)), deplace=(0.0, 0.08)),
        cle(0.17, pose(jambes(30, 44, -14, 24, 0.09, 0, 24, -34, -30),
                       bras(G, (0.60, 0.65, 0.10), (-0.45, 0.85, -0.05), lacet=0),
                       bras(D, (0.10, 0.15, -0.95), (-0.35, 0.60, 0.75), lacet=-42),
                       _corps_boxe(-48, 8)), deplace=(0.0, 0.08)),
        cle(0.3, garde_boxe()),
    ]
    # 3. Uppercut du droit : on plie les jambes, l'epaule droite plonge, puis les
    # jambes poussent et le poing monte du hanche au menton, le corps decolle un peu.
    uppercut = [
        cle(0.0, garde_boxe()),
        cle(0.12, pose(jambes(34, 78, 6, 84, 0.12, 0, 0, -14, -38),
                       bras(G, (0.35, 0.30, -0.85), (0.05, 0.75, 0.70), lacet=-36),
                       bras(D, (0.30, -0.25, -0.95), (0.05, 0.45, -0.85), lacet=-36),
                       _corps_boxe(-38, 20, -10)), deplace=(0.0, -0.03)),
        cle(0.24, pose(jambes(6, 10, -8, 8, 0.07, 40, 40, 0, 10),
                       bras(G, (0.50, -0.20, -0.75), (0.30, -0.10, -0.90), lacet=8),
                       bras(D, (0.05, 0.80, -0.35), (0.00, 0.35, 0.90), lacet=8),
                       _corps_boxe(10, -8, 8), traine=-8), sol=False, haut=0.15),
        cle(0.33, pose(jambes(22, 34, -6, 26, 0.09, 0, 0, 0, 0),
                       bras(G, (0.40, 0.20, -0.85), (0.05, 0.60, 0.70), lacet=4),
                       bras(D, (0.05, 0.50, 0.75), (0.00, 0.40, 0.90), lacet=4),
                       _corps_boxe(4, 4))),
        cle(0.48, garde_boxe()),
    ]
    return [("poings_1", 0.3, cross), ("poings_2", 0.3, crochet), ("poings_3", 0.48, uppercut)]


def _attaques_dague() -> list:
    # 1 et 2 : deux coups d'estoc rapides, le bras part de la hanche.
    def estoc(nom_haut: float, nom_bas: float) -> list:
        arme_arriere = bras(D, (0.5, -0.6, -0.8), (0.1, 0.7, 0.1 + nom_bas), main=(0.0, 0.9, 0.2 + nom_bas))
        return [
            cle(0.0, garde(0.0)),
            cle(0.045, pose(jambes(18, 30, -12, 26, 0.08), arme_arriere,
                            bras(G, (0.7, 0.1, -0.2), (0.2, 0.8, 0.4)),
                            Colonne=E(8, 0, -8), Torse=E(6, 0, -14), Tete=E(-8, 0, 14))),
            cle(0.095, pose(jambes(40, 52, -26, 12, 0.08),
                            bras(D, (-0.05, 1.0, nom_haut), (-0.05, 1.0, nom_haut), main=(0.0, 1.0, nom_haut)),
                            bras(G, (0.8, -0.4, -0.3), (0.5, -0.1, 0.1)),
                            Colonne=E(18, 0, 6), Torse=E(12, 0, 16), Tete=E(-16, 0, -14), Bassin=E(0, 0, 8)),
                deplace=(0.0, 0.12)),
            cle(0.16, pose(jambes(38, 50, -24, 12, 0.08),
                           bras(D, (-0.05, 1.0, nom_haut), (-0.05, 1.0, nom_haut), main=(0.0, 1.0, nom_haut)),
                           bras(G, (0.8, -0.4, -0.3), (0.5, -0.1, 0.1)),
                           Colonne=E(18, 0, 6), Torse=E(12, 0, 16), Tete=E(-16, 0, -14), Bassin=E(0, 0, 8)),
                deplace=(0.0, 0.12)),
            cle(0.26, garde(0.0)),
        ]

    # 3. Pas de l'ombre : une fente tres basse, la lame fauche de cote.
    ombre = [
        cle(0.0, garde(0.0)),
        cle(0.10, pose(jambes(36, 80, -30, 80, 0.14),
                       bras(D, (-0.8, -0.3, -0.1), (-0.7, 0.3, 0.1), main=(-0.9, 0.2, 0.3)),
                       bras(G, (0.8, 0.2, -0.2), (0.3, 0.8, 0.3)),
                       Colonne=E(24, 0, -14), Torse=E(16, 0, -34), Tete=E(-20, 0, 28), Bassin=E(0, 0, -10))),
        cle(0.22, pose(jambes(74, 86, -56, 8, 0.12),
                       bras(D, (-0.1, 0.9, -0.1), (-0.2, 1.0, 0.0), main=(-0.9, 0.7, 0.0)),
                       bras(G, (0.9, -0.5, 0.0), (0.7, -0.4, 0.2)),
                       Colonne=E(34, 0, 12), Torse=E(22, 0, 34), Tete=E(-34, 0, -30), Bassin=E(10, 0, 12),
                       traine=45),
            deplace=(0.0, 0.25)),
        cle(0.34, pose(jambes(64, 76, -48, 10, 0.12),
                       bras(D, (-0.3, 0.7, -0.2), (-0.5, 0.8, -0.1), main=(-1.0, 0.4, -0.2)),
                       bras(G, (0.9, -0.5, 0.0), (0.7, -0.4, 0.2)),
                       Colonne=E(28, 0, 16), Torse=E(18, 0, 40), Tete=E(-28, 0, -34), Bassin=E(8, 0, 12)),
            deplace=(0.0, 0.2)),
        cle(0.46, garde(0.0)),
    ]
    return [("dague_1", 0.26, estoc(0.15, 0.1)), ("dague_2", 0.26, estoc(0.55, -0.35)),
            ("dague_3", 0.46, ombre)]


def _attaques_katana() -> list:
    pas = jambes(26, 38, -18, 20, 0.1)
    # 1. Diagonale : de l'epaule droite vers le bas gauche.
    diagonale = [
        cle(0.0, garde(0.0)),
        cle(0.08, pose(jambes(14, 30, -12, 26, 0.09),
                       bras(D, (0.6, 0.0, 0.8), (0.6, -0.3, 0.9), main=(0.5, -0.2, 0.9)),
                       bras(G, (0.7, 0.2, -0.3), (0.3, 0.6, 0.3)),
                       Colonne=E(0, 0, -12), Torse=E(-2, 0, -28), Tete=E(-4, 0, 20), Bassin=E(0, 0, -8))),
        cle(0.18, pose(pas,
                       bras(D, (-0.2, 0.9, 0.1), (-0.3, 1.0, -0.1), main=(-0.5, 0.9, -0.1)),
                       bras(G, (0.8, -0.3, -0.3), (0.5, -0.2, 0.1)),
                       Colonne=E(12, 0, 8), Torse=E(8, 0, 24), Tete=E(-10, 0, -20), Bassin=E(0, 0, 8)),
            deplace=(0.0, 0.15)),
        cle(0.30, pose(pas,
                       bras(D, (-0.6, 0.6, -0.5), (-0.9, 0.5, -0.5), main=(-0.9, 0.3, -0.5)),
                       bras(G, (0.8, -0.3, -0.3), (0.5, -0.2, 0.1)),
                       Colonne=E(14, 0, 14), Torse=E(10, 0, 36), Tete=E(-10, 0, -32), Bassin=E(0, 0, 10)),
            deplace=(0.0, 0.15)),
        cle(0.46, garde(0.0)),
    ]
    # 2. Revers : de gauche a droite, la lame a plat.
    revers = [
        cle(0.0, garde(0.0)),
        cle(0.06, pose(pas,
                       bras(D, (-0.8, 0.4, -0.4), (-0.9, 0.4, -0.4), main=(-0.9, 0.3, -0.3)),
                       bras(G, (0.8, -0.3, -0.3), (0.5, -0.2, 0.1)),
                       Colonne=E(12, 0, 12), Torse=E(8, 0, 34), Tete=E(-10, 0, -28), Bassin=E(0, 0, 10))),
        cle(0.165, pose(pas,
                        bras(D, (0.0, 1.0, 0.1), (0.1, 1.0, 0.1), main=(0.3, 0.9, 0.1)),
                        bras(G, (0.8, -0.3, -0.3), (0.5, -0.2, 0.1)),
                        Colonne=E(10, 0, -6), Torse=E(8, 0, -16), Tete=E(-8, 0, 14), Bassin=E(0, 0, -6)),
            deplace=(0.0, 0.12)),
        cle(0.28, pose(pas,
                       bras(D, (0.8, 0.5, 0.3), (1.0, 0.3, 0.3), main=(1.0, 0.2, 0.3)),
                       bras(G, (0.8, -0.3, -0.3), (0.5, -0.2, 0.1)),
                       Colonne=E(10, 0, -12), Torse=E(8, 0, -32), Tete=E(-8, 0, 26), Bassin=E(0, 0, -10)),
            deplace=(0.0, 0.12)),
        cle(0.44, garde(0.0)),
    ]
    # 3. Coup final : on s'enroule, puis un grand fauchage tout autour.
    final = [
        cle(0.0, garde(0.0)),
        cle(0.18, pose(jambes(20, 70, -22, 70, 0.14),
                       bras(D, (0.9, -0.5, 0.5), (1.0, -0.4, 0.5), main=(0.8, -0.5, 0.4)),
                       bras(G, (0.9, 0.0, -0.1), (0.5, 0.6, 0.2)),
                       Colonne=E(14, 0, -22), Torse=E(8, 0, -52), Tete=E(-10, 0, 42), Bassin=E(0, 0, -16),
                       traine=-10)),
        cle(0.30, pose(jambes(24, 76, -24, 74, 0.14),
                       bras(D, (0.9, -0.6, 0.4), (1.0, -0.5, 0.4), main=(0.9, -0.5, 0.3)),
                       bras(G, (0.9, 0.0, -0.1), (0.5, 0.6, 0.2)),
                       Colonne=E(16, 0, -26), Torse=E(8, 0, -60), Tete=E(-12, 0, 50), Bassin=E(0, 0, -18))),
        cle(0.36, pose(jambes(52, 60, -34, 14, 0.14),
                       bras(D, (-0.1, 1.0, 0.0), (-0.2, 1.0, 0.0), main=(-0.2, 1.0, 0.0)),
                       bras(G, (0.9, -0.4, -0.2), (0.8, -0.3, 0.1)),
                       Colonne=E(16, 0, 6), Torse=E(10, 0, 14), Tete=E(-12, 0, -12), Bassin=E(0, 0, 8),
                       traine=40),
            deplace=(0.0, 0.25)),
        cle(0.52, pose(jambes(44, 54, -30, 16, 0.14),
                       bras(D, (-1.0, 0.1, 0.0), (-1.0, -0.2, 0.0), main=(-1.0, -0.2, 0.0)),
                       bras(G, (0.9, -0.4, -0.2), (0.8, -0.3, 0.1)),
                       Colonne=E(14, 0, 28), Torse=E(8, 0, 60), Tete=E(-10, 0, -50), Bassin=E(0, 0, 20),
                       traine=30),
            deplace=(0.0, 0.25)),
        cle(0.7, garde(0.0)),
    ]
    return [("katana_1", 0.46, diagonale), ("katana_2", 0.44, revers), ("katana_3", 0.7, final)]


def _attaques_lance() -> list:
    # La lance est tenue d'une main : le bras droit pousse, le gauche equilibre.
    def estoc(bas: float, torsion: float) -> list:
        return [
            cle(0.0, garde(0.0)),
            cle(0.12, pose(jambes(14, 36, -16, 30, 0.1),
                           bras(D, (0.5, -0.5, -0.5), (0.2, 0.2, 0.0 + bas), main=(0.0, 0.9, 0.3 + bas)),
                           bras(G, (0.8, 0.2, -0.3), (0.3, 0.7, 0.3)),
                           Colonne=E(8, 0, -12 + torsion), Torse=E(6, 0, -24 + torsion), Tete=E(-8, 0, 20))),
            cle(0.21, pose(jambes(52, 60, -34, 10, 0.1),
                           bras(D, (-0.05, 1.0, 0.1 + bas), (-0.05, 1.0, 0.1 + bas), main=(0.0, 1.0, 0.0 + bas)),
                           bras(G, (0.9, -0.3, -0.2), (0.7, -0.2, 0.0)),
                           Colonne=E(22, 0, 8), Torse=E(14, 0, 22), Tete=E(-20, 0, -18), Bassin=E(0, 0, 8)),
                deplace=(0.0, 0.2)),
            cle(0.34, pose(jambes(48, 56, -30, 12, 0.1),
                           bras(D, (-0.05, 1.0, 0.1 + bas), (-0.05, 1.0, 0.1 + bas), main=(0.0, 1.0, 0.0 + bas)),
                           bras(G, (0.9, -0.3, -0.2), (0.7, -0.2, 0.0)),
                           Colonne=E(20, 0, 8), Torse=E(12, 0, 20), Tete=E(-18, 0, -16), Bassin=E(0, 0, 8)),
                deplace=(0.0, 0.2)),
            cle(0.5, garde(0.0)),
        ]

    balayage = [
        cle(0.0, garde(0.0)),
        cle(0.22, pose(jambes(22, 80, -26, 76, 0.16),
                       bras(D, (1.0, -0.4, 0.2), (1.0, -0.3, 0.2), main=(1.0, -0.5, 0.15)),
                       bras(G, (0.9, 0.0, -0.1), (0.5, 0.6, 0.2)),
                       Colonne=E(14, 0, -24), Torse=E(8, 0, -62), Tete=E(-10, 0, 48), Bassin=E(0, 0, -18))),
        cle(0.34, pose(jambes(24, 84, -28, 80, 0.16),
                       bras(D, (1.0, -0.5, 0.2), (1.0, -0.4, 0.2), main=(1.0, -0.6, 0.15)),
                       bras(G, (0.9, 0.0, -0.1), (0.5, 0.6, 0.2)),
                       Colonne=E(16, 0, -28), Torse=E(8, 0, -70), Tete=E(-12, 0, 56), Bassin=E(0, 0, -20))),
        cle(0.46, pose(jambes(46, 58, -30, 16, 0.16),
                       bras(D, (0.0, 1.0, 0.1), (-0.05, 1.0, 0.1), main=(0.0, 1.0, 0.1)),
                       bras(G, (0.9, -0.4, -0.2), (0.8, -0.3, 0.1)),
                       Colonne=E(14, 0, 4), Torse=E(8, 0, 10), Tete=E(-10, 0, -8), Bassin=E(0, 0, 6),
                       traine=35),
            deplace=(0.0, 0.2)),
        cle(0.64, pose(jambes(40, 50, -28, 18, 0.16),
                       bras(D, (-1.0, 0.0, 0.1), (-1.0, -0.3, 0.1), main=(-1.0, -0.3, 0.1)),
                       bras(G, (0.9, -0.4, -0.2), (0.8, -0.3, 0.1)),
                       Colonne=E(12, 0, 30), Torse=E(8, 0, 68), Tete=E(-10, 0, -54), Bassin=E(0, 0, 22),
                       traine=28),
            deplace=(0.0, 0.2)),
        cle(0.82, garde(0.0)),
    ]
    return [("lance_1", 0.5, estoc(0.0, 0.0)), ("lance_2", 0.5, estoc(-0.25, 6.0)),
            ("lance_3", 0.82, balayage)]
