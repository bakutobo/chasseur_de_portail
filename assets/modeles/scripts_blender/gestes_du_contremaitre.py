# gestes_du_contremaitre.py : les gestes du Contremaître, posés à la main.
#
# Pour l'instant : le COUP DE MASSE. C'est une première version, faite sans
# vidéo de référence, d'après des règles de métier :
#
#   1. TROIS POSES qui se lisent d'un coup d'œil : l'élan, l'impact, le retour.
#   2. LE CORPS TIRE LA MASSE. Le bassin part d'abord, puis le dos, puis les
#      mains, et la tête de la masse arrive en dernier (voir AVANCE). C'est ce
#      retard qui la rend lourde.
#   3. ON S'ACCROUPIT AVANT DE SOULEVER, les jambes poussent, et en haut on se
#      grandit : dos cambré, un pied levé, un court temps d'arrêt.
#   4. LA MAIN DU HAUT GLISSE le long du manche, comme avec une vraie masse.
#   5. LA FRAPPE EST TRÈS COURTE (0,2 s) après un élan long (1,6 s), et la
#      pose finale est tenue : le joueur voit le coup venir, puis a le temps
#      de répondre.
#
# Une pose est une liste de réglages (voir `pose`). Entre deux poses, les
# courbes ne s'arrêtent pas (voir `Courbe`) : il ne s'arrête que là où il change
# de sens. Bras et jambes sont calculés (cinématique inverse), et le bout de
# chaîne qui pend est simulé.
#
# Il regarde vers -Y : devant est -Y, sa gauche est +X. Mesures en mètres,
# avant l'agrandissement du jeu.

import math

import bpy
from mathutils import Matrix, Quaternion, Vector

V = Vector
IPS = 60
# L'instant où la masse touche le sol. Le jeu devra infliger les dégâts là.
TOUCHE = 1.86
# Dans le jeu il est 1,75 fois plus grand : la chaîne tombe donc plus lentement.
GRAVITE = 9.8 / 1.75
# La tête de la masse, vue du poing : distance le long du manche, demi-épaisseur,
# demi-longueur. Elle peut mordre un peu dans le sol, pas plus.
TETE = (1.074, 0.1438, 0.2785)
SOL = -0.035
# Le moins d'écart possible entre les deux poings sur le manche.
MAINS_JOINTES = 0.115
# La hauteur des hanches : le bassin tourne autour d'elles.
HANCHES = 0.9238
# Comment chaque main tient le manche, le personnage étant au repos, bras en croix :
# le creux du poing, le sens du manche (vers la tête de la masse) et le sens de
# frappe (l'axe long de la tête). Ces nombres viennent du modèle ; s'il change,
# les remplacer ici (ou les donner à `poser_les_gestes`).
PRISE = {
    ".R": {"poing": (-1.1465, -0.067, 1.3439), "manche": (-0.2002, -0.9797, 0.0008),
           "bras": (-0.9797, 0.2002, 0.0032)},
    ".L": {"poing": (1.1483, -0.067, 1.3439), "manche": (0.2002, -0.9797, 0.0008),
           "bras": (0.9797, 0.2002, 0.0032)},
}


def pose(t, bassin, incline, dos, mains, masse, glisse, pied_d, pied_g, regard, avance=1.0):
    """Une pose à l'instant t.

    bassin   déplacement du bassin (x, y, z) ;
    incline  le bassin : (penché en avant, tourné vers sa gauche, penché à gauche), degrés ;
    dos      la même chose pour tout le dos, en plus du bassin ;
    mains    où est le poing droit, au bout du manche ;
    masse    (angle du manche, direction) : 0 = droit devant, 90 = vers le ciel,
             180 = derrière lui ; direction : vers sa gauche ;
    glisse   distance entre les deux mains le long du manche ;
    pied_*   (x, y, angle, hauteur, talon levé en degrés) ;
    regard   la tête : (vers le bas, vers sa gauche), en degrés, dans le monde ;
    avance   de combien le bassin devance la masse à cette pose (1 = normal)."""
    return {"t": t, "avance": avance, "bassin": bassin, "incline": incline, "dos": dos, "mains": mains,
            "masse": masse, "glisse": (glisse,), "pied_d": pied_d, "pied_g": pied_g, "regard": regard}


# De combien de secondes chaque partie est en avance (-) ou en retard (+).
AVANCE = {"bassin": -0.050, "incline": -0.050, "dos": -0.015, "mains": 0.020, "masse": 0.055, "glisse": 0.030,
          "pied_d": 0.0, "pied_g": 0.0, "regard": -0.030}

ARRIERE = (0.250, 0.230, 32, 0, 0)
AVANT = (-0.230, -0.130, -12, 0, 0)
FENTE = (-0.260, -0.500, -8, 0, 0)

COUP_DE_MASSE = [
    # En garde : la masse devant lui, la tête posée au sol, à sa gauche.
    pose(0.00, (0.02, 0.02, -0.09), (6, -6, 0), (12, -21, 0), (-0.20, -0.26, 0.97), (-40, 24), 0.22, AVANT, ARRIERE, (8, 0), 0),
    # Il s'accroupit au-dessus d'elle et prend sa respiration.
    pose(0.36, (0.04, -0.01, -0.27), (20, -6, 2), (26, -22, 0), (-0.21, -0.38, 0.83), (-31, 26), 0.36, AVANT, ARRIERE, (22, 14)),
    # Les jambes poussent : le bassin monte, la masse traîne encore.
    pose(0.74, (0.07, 0.06, -0.13), (10, -4, 2), (14, -22, 0), (-0.17, -0.31, 0.95), (-6, 24), 0.32, AVANT, ARRIERE, (14, 12)),
    # Elle décolle et passe devant lui.
    pose(1.04, (0.08, 0.10, -0.07), (0, -2, 0), (-4, -12, 0), (0.05, -0.32, 1.29), (62, 14), 0.34, AVANT, ARRIERE, (6, 6)),
    # Tout en haut : dos cambré, le poids sur la jambe arrière, le pied avant se lève.
    pose(1.34, (0.09, 0.14, -0.06), (-9, 0, 0), (-24, -2, 0), (0.01, 0.01, 1.82), (138, 6), 0.16, (-0.230, -0.180, -12, 0.13, -8), ARRIERE, (4, -2)),
    # Le temps d'arrêt : il s'étire encore un peu. C'est le signe pour le joueur.
    pose(1.58, (0.09, 0.17, -0.09), (-12, 0, 0), (-30, -2, 0), (0.01, 0.08, 1.82), (160, 4), 0.15, (-0.235, -0.270, -12, 0.21, -14), ARRIERE, (6, -4), 0),
    # Il écrase son pied avant ; le bassin part, la masse est encore derrière.
    pose(1.67, (0.03, -0.05, -0.12), (0, 0, 0), (-20, 0, 0), (-0.01, -0.08, 1.86), (146, 2), 0.14, FENTE, (0.250, 0.230, 32, 0, 14), (10, 0), 0.4),
    pose(1.768, (0.01, -0.17, -0.22), (14, 0, 0), (12, 0, 0), (-0.02, -0.52, 1.46), (76, 0), 0.13, FENTE, (0.250, 0.230, 32, 0, 28), (16, 0), 0.2),
    # L'impact.
    pose(TOUCHE, (0.00, -0.25, -0.38), (24, -3, 0), (40, -2, 0), (-0.02, -0.74, 0.43), (-7, 0), 0.12, FENTE, (0.250, 0.230, 32, 0, 40), (22, 0), 0),
    # Tout le corps s'enfonce derrière la masse...
    pose(1.94, (0.00, -0.27, -0.44), (28, -4, 0), (47, -3, 0), (-0.02, -0.75, 0.425), (-7.5, 0), 0.12, FENTE, (0.250, 0.230, 32, 0, 44), (30, 0), 0),
    # ... puis le choc lui remonte dans les bras.
    pose(2.05, (0.00, -0.25, -0.40), (25, -3, 0), (39, -2, 0), (-0.02, -0.73, 0.475), (-4, 0), 0.12, FENTE, (0.250, 0.230, 32, 0, 41), (18, 0), 0),
    # La pose finale, tenue. Il relève la tête vers le joueur.
    pose(2.22, (0.00, -0.26, -0.42), (26, -3, 0), (42, -2, 0), (-0.02, -0.74, 0.43), (-7, 0), 0.12, FENTE, (0.250, 0.230, 32, 0, 42), (10, 0), 0),
    pose(2.62, (0.00, -0.25, -0.40), (25, -2, 0), (39, -1, 0), (-0.02, -0.73, 0.43), (-7, 0), 0.13, FENTE, (0.250, 0.230, 32, 0, 40), (4, 0), 0),
    # Il se rejette en arrière pour ramener la masse, qui racle le sol.
    pose(2.98, (0.03, -0.02, -0.28), (14, -5, 0), (26, -13, 0), (-0.17, -0.34, 0.70), (-24, 12), 0.27, (-0.250, -0.420, -10, 0.05, -10), (0.250, 0.230, 32, 0, 8), (6, 0)),
    pose(3.32, (0.05, 0.05, -0.10), (4, -5, 0), (8, -21, 0), (-0.21, -0.20, 1.01), (-42, 28), 0.27, (-0.230, -0.150, -12, 0.03, 0), ARRIERE, (4, 2)),
    pose(3.72, (0.02, 0.02, -0.09), (6, -6, 0), (12, -21, 0), (-0.20, -0.26, 0.97), (-40, 24), 0.22, AVANT, ARRIERE, (8, 0), 0),
]

GESTES = [("coup_de_masse", COUP_DE_MASSE)]


# --- Les courbes ---------------------------------------------------------------

class Courbe:
    """Une courbe qui passe par des points sans jamais les dépasser, et ne ralentit
    à zéro que là où la valeur change de sens (Fritsch et Carlson)."""

    def __init__(self, ts, vs):
        self.ts, self.vs = ts, vs
        h = [b - a for a, b in zip(ts, ts[1:])]
        d = [(b - a) / e for a, b, e in zip(vs, vs[1:], h)]
        self.m = [0.0] * len(ts)
        for i in range(1, len(ts) - 1):
            if d[i - 1] * d[i] > 0:
                w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
                self.m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def __call__(self, t):
        ts, vs, m = self.ts, self.vs, self.m
        if t <= ts[0]:
            return vs[0]
        for i in range(len(ts) - 1):
            if t <= ts[i + 1]:
                h = ts[i + 1] - ts[i]
                u = (t - ts[i]) / h
                return ((2 * u**3 - 3 * u**2 + 1) * vs[i] + (u**3 - 2 * u**2 + u) * h * m[i]
                        + (3 * u**2 - 2 * u**3) * vs[i + 1] + (u**3 - u**2) * h * m[i + 1])
        return vs[-1]


def courbes(poses):
    """Une courbe par chiffre, chaque partie du corps avec son avance."""
    resultat = {}
    for partie, decalage in AVANCE.items():
        ts = [p["t"] + decalage * p["avance"] for p in poses]
        resultat[partie] = [Courbe(ts, [p[partie][k] for p in poses]) for k in range(len(poses[0][partie]))]
    return resultat


# --- Le squelette ----------------------------------------------------------------

def tour(axe, degres):
    return Matrix.Rotation(math.radians(degres), 3, axe)


def repere(direction, cote):
    """Trois axes : la direction, le côté rendu bien perpendiculaire, et le troisième."""
    d = direction.normalized()
    c = (cote - d * cote.dot(d)).normalized()
    return Matrix((d, c, d.cross(c))).transposed()


class Poseur:
    """Calcule la place de chaque os pour une pose donnée."""

    def __init__(self, squelette):
        self.sq = squelette
        self.repos = {b.name: b.matrix_local.copy() for b in squelette.data.bones}
        self.parent = {b.name: b.parent.name if b.parent else None for b in squelette.data.bones}
        self.ordre = [b.name for b in squelette.data.bones]
        self.ordre.sort(key=lambda n: len(squelette.data.bones[n].parent_recursive))
        self.manques = {}      # Ce qui est hors de portée, pour vérifier les poses.
        self.chaine = None

    def tete(self, os_):
        return self.repos[os_].translation

    def membre(self, m, haut, bas, bout, racine, cible, coude, coude_repos, nom):
        """Deux os (bras ou jambe) : place l'articulation du milieu."""
        a, b = (self.tete(bas) - self.tete(haut)).length, (self.tete(bout) - self.tete(bas)).length
        vers = cible - racine
        distance = vers.length
        if distance > (a + b) * 0.999:
            self.manques[nom] = max(self.manques.get(nom, 0.0), distance - (a + b))
            distance = (a + b) * 0.999
        d = vers.normalized()
        c = (coude - d * coude.dot(d)).normalized()
        x = (a * a - b * b + distance * distance) / (2 * distance)
        milieu = racine + d * x + c * math.sqrt(max(a * a - x * x, 0.0))
        fin = racine + d * distance
        for os_, p, q, depuis, jusque in ((haut, racine, milieu, haut, bas), (bas, milieu, fin, bas, bout)):
            r0 = repere(self.tete(jusque) - self.tete(depuis), coude_repos)
            r1 = repere(q - p, c if (q - p).normalized().cross(c).length > 1e-3 else coude)
            m[os_] = (r1 @ r0.transposed() @ self.repos[os_].to_3x3()).to_4x4()
            m[os_].translation = p
        return fin

    def suivre(self, m, os_, rotation=None):
        """Un os qui suit son parent, avec en plus une rotation dans le monde."""
        p = self.parent[os_]
        locale = self.repos[p].inverted() @ self.repos[os_] if p else self.repos[os_]
        m[os_] = (m[p] @ locale) if p else locale.copy()
        if rotation is not None:
            place = m[os_].translation.copy()
            m[os_] = (rotation @ m[os_].to_3x3()).to_4x4()
            m[os_].translation = place

    def epauler(self, m, s, poignet):
        """La clavicule accompagne le bras. Rend la place de l'épaule, et de combien
        le poignet est trop loin pour elle (négatif : il est à portée)."""
        os_, bras = "DEF-shoulder" + s, "DEF-upper_arm" + s
        en_place = self.repos[os_].inverted() @ self.tete(bras)
        self.suivre(m, os_)
        pied = m[os_].translation.copy()
        tourne = (m[os_] @ en_place - pied).rotation_difference(poignet - pied)
        self.suivre(m, os_, Quaternion().slerp(tourne, 0.24).to_matrix())
        epaule = m[os_] @ en_place
        long = (self.tete("DEF-forearm" + s) - self.tete(bras)).length + (self.tete("DEF-hand" + s) - self.tete("DEF-forearm" + s)).length
        return epaule, (poignet - epaule).length - long * 0.998

    def poser_au_sol(self, angle, hauteur):
        """Redresse le manche si la tête de la masse passait sous le sol."""
        def dessous(a):
            loin, epais, demi = TETE
            return hauteur + math.sin(a) * loin - abs(math.sin(a)) * epais - abs(math.cos(a)) * demi - SOL
        if abs(angle) > math.pi / 2 or dessous(angle) >= 0:
            return angle
        bas, haut = angle, math.pi / 2
        for _essai in range(24):
            milieu = (bas + haut) / 2
            bas, haut = (milieu, haut) if dessous(milieu) < 0 else (bas, milieu)
        return haut

    def poser(self, p):
        """Rend la matrice de chaque os, dans le repère du squelette."""
        m = {"root": self.repos["root"].copy()}
        # Le bassin et le dos.
        avant, gauche, penche = p["incline"]
        r = tour('Z', gauche) @ tour('X', avant) @ tour('Y', penche)
        m["DEF-hips"] = (r @ self.repos["DEF-hips"].to_3x3()).to_4x4()
        # Il tourne autour de ses hanches, pas autour du bas du dos.
        pivot = V((0.0, 0.0, HANCHES))
        m["DEF-hips"].translation = pivot + V(p["bassin"]) + r @ (self.tete("DEF-hips") - pivot)
        avant, gauche, penche = p["dos"]
        for os_, part in (("DEF-spine.001", 0.26), ("DEF-spine.002", 0.36), ("DEF-spine.003", 0.38)):
            r = r @ tour('Z', gauche * part) @ tour('X', avant * part) @ tour('Y', penche * part)
            self.suivre(m, os_)
            place = m[os_].translation.copy()
            m[os_] = (r @ self.repos[os_].to_3x3()).to_4x4()
            m[os_].translation = place
        torse = r
        # Le cou fait la moitié du chemin, la tête finit.
        bas, cote = p["regard"]
        but = (tour('Z', cote) @ tour('X', bas)).to_quaternion()
        for os_, part in (("DEF-neck", 0.45), ("DEF-head", 0.92)):
            self.suivre(m, os_)
            place = m[os_].translation.copy()
            m[os_] = (torse.to_quaternion().slerp(but, part).to_matrix() @ self.repos[os_].to_3x3()).to_4x4()
            m[os_].translation = place
        # La masse, et les deux mains dessus.
        direction = tour('Z', p["masse"][1])
        poing = V(p["mains"])
        angle = self.poser_au_sol(math.radians(p["masse"][0]), poing.z)
        manche = direction @ V((0, -math.cos(angle), math.sin(angle)))
        bras = direction @ V((0, -math.sin(angle), -math.cos(angle)))
        self.manche, self.poing = manche, poing
        for c, s in ((-1.0, ".R"), (1.0, ".L")):
            prise = PRISE[s]
            long0, manche0 = V(prise["bras"]), V(prise["manche"])
            m0 = Matrix((long0, manche0, long0.cross(manche0) * (-c))).transposed()
            m1 = Matrix((bras, manche, bras.cross(manche) * (-c))).transposed()
            rotation = m1 @ m0.transposed()
            du_poing = rotation @ (V(prise["poing"]) - self.tete("DEF-hand" + s))
            glisse = 0.0 if s == ".R" else p["glisse"][0]
            if s == ".L" and self.epauler(m, s, poing + manche * glisse - du_poing)[1] > 0:
                # Trop loin pour son bras : la main glisse vers lui juste ce qu'il faut.
                pres, loin = MAINS_JOINTES, glisse
                for _essai in range(18):
                    milieu = (pres + loin) / 2
                    trop = self.epauler(m, s, poing + manche * milieu - du_poing)[1] > 0
                    pres, loin = (pres, milieu) if trop else (milieu, loin)
                glisse = pres
            poignet = poing + manche * glisse - du_poing
            epaule, _trop = self.epauler(m, s, poignet)
            # Le coude : en bas et en arrière, puis vers l'extérieur et l'avant bras levés.
            leve = max(0.0, min(1.0, ((poignet - epaule).normalized().dot(torse @ V((0, 0, 1))) + 0.1) / 0.8))
            coude = torse @ (V((c * 0.75, 0.35, -0.65)).lerp(V((c * 0.85, -0.55, 0.0)), leve))
            self.membre(m, "DEF-upper_arm" + s, "DEF-forearm" + s, "DEF-hand" + s, epaule, poignet, coude, V((0, 1, 0)), "bras" + s)
            m["DEF-hand" + s] = (rotation @ self.repos["DEF-hand" + s].to_3x3()).to_4x4()
            m["DEF-hand" + s].translation = poignet
        # Les jambes. Si une jambe est trop courte, le talon se lève.
        for s, cle in ((".R", "pied_d"), (".L", "pied_g")):
            x, y, lacet, hauteur, talon = p[cle]
            cheville0, pointe0 = self.tete("DEF-foot" + s), self.tete("DEF-toe" + s)
            hanche = m["DEF-hips"] @ self.repos["DEF-hips"].inverted() @ self.tete("DEF-thigh" + s)
            portee = (self.tete("DEF-shin" + s) - self.tete("DEF-thigh" + s)).length + (cheville0 - self.tete("DEF-shin" + s)).length
            a_plat = tour('Z', lacet)
            appui = V((x, y, cheville0.z + hauteur)) + a_plat @ (pointe0 - cheville0)
            for _essai in range(60):
                pied = a_plat @ tour('X', talon)
                cheville = appui + pied @ (cheville0 - pointe0)
                if (cheville - hanche).length < portee * 0.992 or hauteur > 0.01:
                    break
                talon += 1.0
            genou = a_plat @ V((0.10 if s == ".L" else -0.10, -1, 0))
            self.membre(m, "DEF-thigh" + s, "DEF-shin" + s, "DEF-foot" + s, hanche, cheville, genou, V((0, -1, 0)), "jambe" + s)
            m["DEF-foot" + s] = (pied @ self.repos["DEF-foot" + s].to_3x3()).to_4x4()
            m["DEF-foot" + s].translation = cheville
            orteils = a_plat if hauteur < 0.02 else pied
            m["DEF-toe" + s] = (orteils @ self.repos["DEF-toe" + s].to_3x3()).to_4x4()
            m["DEF-toe" + s].translation = cheville + pied @ (pointe0 - cheville0)
        for os_ in self.ordre:
            if os_ not in m:
                self.suivre(m, os_)
        return m

    # --- La chaîne qui pend -------------------------------------------------------

    def balancer(self, m, dt):
        """Avance la chaîne d'une image : des points lourds reliés par des bouts de
        longueur fixe, accrochés à l'avant-bras, qui ne traversent pas le sol."""
        os_chaine = [o for o in self.ordre if o.startswith("Chaine.")]
        if not os_chaine:
            return
        os_chaine.sort()
        long = self.sq.data.bones[os_chaine[0]].length
        attache = m[os_chaine[0]].translation.copy()
        if self.chaine is None:
            self.chaine = [attache + V((0, 0, -long * k)) for k in range(len(os_chaine) + 1)]
            self.avant = [q.copy() for q in self.chaine]
            self.attache = attache.copy()
        pas = 8
        h = dt / pas
        depart = self.attache
        for i in range(pas):
            ici = depart.lerp(attache, (i + 1) / pas)
            for k in range(1, len(self.chaine)):
                q = self.chaine[k]
                suivant = q + (q - self.avant[k]) * 0.997 + V((0, 0, -GRAVITE)) * h * h
                self.avant[k] = q
                self.chaine[k] = suivant
            self.chaine[0] = ici
            for _tour in range(14):
                for k in range(len(self.chaine) - 1):
                    a, b = self.chaine[k], self.chaine[k + 1]
                    ecart = b - a
                    trop = ecart * (1 - long / max(ecart.length, 1e-6))
                    if k == 0:
                        self.chaine[1] = b - trop
                    else:
                        self.chaine[k], self.chaine[k + 1] = a + trop * 0.5, b - trop * 0.5
                for q in self.chaine[1:]:
                    if q.z < 0.03:
                        q.z = 0.03
        self.attache = attache.copy()
        parent = m[self.parent[os_chaine[0]]].to_3x3() @ self.repos[self.parent[os_chaine[0]]].to_3x3().inverted()
        for k, os_ in enumerate(os_chaine):
            sens = (self.chaine[k + 1] - self.chaine[k]).normalized()
            au_repos = self.repos[os_].to_3x3() @ V((0, 1, 0))
            tourne = (parent @ au_repos).rotation_difference(sens).to_matrix()
            parent = tourne @ parent
            m[os_] = (parent @ self.repos[os_].to_3x3()).to_4x4()
            m[os_].translation = self.chaine[k]


def lire(courbes_, t):
    return {partie: tuple(c(t) for c in liste) for partie, liste in courbes_.items()}


def poser_les_gestes(squelette):
    """Fabrique tous les gestes, image par image. Rend le poseur (pour les contrôles)."""
    scene = bpy.context.scene
    scene.render.fps, scene.render.fps_base = IPS, 1.0
    if squelette.animation_data is None:
        squelette.animation_data_create()
    for os_ in squelette.pose.bones:
        os_.rotation_mode = 'QUATERNION'
    poseur = Poseur(squelette)
    for nom, poses in GESTES:
        lignes = courbes(poses)
        geste = bpy.data.actions.new(nom)
        geste.use_fake_user = True
        squelette.animation_data.action = geste
        poseur.chaine = None
        # Une seconde pour rien : la chaîne se calme avant la première image.
        for _i in range(IPS):
            poseur.balancer(poseur.poser(lire(lignes, 0.0)), 1 / IPS)
        precedents = {}
        for image in range(round(poses[-1]["t"] * IPS) + 1):
            m = poseur.poser(lire(lignes, image / IPS))
            poseur.balancer(m, 1 / IPS)
            for os_ in poseur.ordre:
                p = poseur.parent[os_]
                locale = poseur.repos[p].inverted() @ poseur.repos[os_] if p else poseur.repos[os_]
                base = locale.inverted() @ (m[p].inverted() @ m[os_] if p else m[os_])
                q = base.to_quaternion()
                if os_ in precedents and q.dot(precedents[os_]) < 0:
                    q.negate()
                precedents[os_] = q
                os_pose = squelette.pose.bones[os_]
                os_pose.rotation_quaternion = q
                os_pose.keyframe_insert("rotation_quaternion", frame=image)
                if os_ == "DEF-hips":
                    os_pose.location = base.translation
                    os_pose.keyframe_insert("location", frame=image)
        print("[contremaitre] %s : %.2f s, hors de portée : %s" % (nom, poses[-1]["t"], {k: round(v, 3) for k, v in poseur.manques.items()} or "rien"))
    return poseur
