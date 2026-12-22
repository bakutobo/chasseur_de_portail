# arc.py : fabrique l'arc du chevalier, sa flèche et son carquois.
#
# Comment le lancer (depuis le dossier du projet) :
#
#   blender -b --python assets/modeles/scripts_blender/arc.py -- assets/modeles/arc
#
# Cette version (22 décembre 2026) est faite pour aller avec l'armure du
# nouveau chevalier : le même acier cannelé, le même or, le même rouge et le
# même soleil que sur son bouclier.
#
# Comment ça marche :
#   1. Chaque objet est fait de PIÈCES. Une pièce est une grille de points,
#      et un rectangle de peinture dans une grande image (`Toile`).
#   2. Pour chaque pièce, une petite fonction peint sa matière en vraies
#      mesures (des mètres) : la couleur, le brillant, le métal, le relief. Le
#      relief donne aussi l'usure : la crasse va dans les creux, l'éclat sur les
#      bords.
#   3. L'arc a une « clé de forme » nommée `Bande` : à 0 il est au repos, à 1
#      il est bandé à fond. Le jeu fait varier ce chiffre. La forme bandée est
#      CALCULÉE pour que la corde garde sa longueur, comme sur un vrai arc.
#
# Repères dans Blender :
#   - l'arc est debout le long de Z, la main tient l'origine, la corde est du
#     côté de l'archer (-Y) et la flèche part vers +Y ;
#   - la flèche pointe vers +Y, son encoche est à l'origine ;
#   - le carquois a son ouverture vers +Z, l'origine est au milieu du bord ; sa
#     belle face est vers +Y.
# (+Y dans Blender devient -Z dans Godot, c'est-à-dire « devant ».)

import math
import os
import sys
import tempfile

import bpy
import numpy as np

# --- Les mesures (en mètres). Le jeu en connaît trois : DISTANCE_CORDE, ALLONGE
# --- et LONGUEUR_FLECHE (voir geste_de_l_arc.gd et fleche.gd).
DISTANCE_CORDE = 0.17        # entre la poignée et la corde, au repos
ALLONGE = 0.64               # entre la poignée et la corde, bandé à fond
LONGUEUR_FLECHE = 0.80       # sans le fer
LONGUEUR_FER = 0.092
HAUTEUR_FLECHE = 0.022       # la flèche passe juste au-dessus de la main
DEMI_POIGNEE = 0.080
ENCOCHE = 0.800              # la corde s'accroche là, le long du bois
BOUT = 0.872
PROFONDEUR_CARQUOIS = 0.56

# Les couleurs de l'armure du chevalier.
ACIER, ACIER_CLAIR = (.36, .36, .37), (.78, .77, .75)
OR, OR_CLAIR = (.70, .45, .17), (.95, .72, .38)
ROUGE = (.20, .014, .011)
CRASSE = (.030, .022, .016)


# --- Petits outils de calcul -------------------------------------------------

def norme(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


def passage(a, b, x):
    """0 avant a, 1 après b, et une pente douce entre les deux."""
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bosse(x, largeur):
    return np.exp(-(x / largeur) ** 2)


def melange(a, b, part):
    return np.asarray(a) * (1 - part[..., None]) + np.asarray(b) * part[..., None]


def flou(image, rayon):
    """Un flou rapide : trois moyennes glissantes à la suite."""
    n = max(1, int(round(rayon)))
    for axe in (0, 1):
        for _ in range(3):
            bord = np.concatenate([np.repeat(np.take(image, [0], axe), n + 1, axe), image,
                                   np.repeat(np.take(image, [-1], axe), n, axe)], axe)
            somme = np.cumsum(bord, axis=axe, dtype=np.float64)
            t = image.shape[axe]
            image = (np.take(somme, np.arange(2 * n + 1, 2 * n + 1 + t), axe)
                     - np.take(somme, np.arange(t), axe)) / (2 * n + 1)
    return image


class Surface:
    """Ce qu'une fonction de peinture reçoit : pour chaque pixel, X et Y en
    mètres, U et V entre 0 et 1."""

    def __init__(self, large, haut, px_l, px_h, marge, graine):
        u = (np.arange(-marge, px_l + marge) + .5) / px_l
        v = (np.arange(-marge, px_h + marge) + .5) / px_h
        self.U, self.V = np.meshgrid(u, v)
        self.X, self.Y = self.U * large, self.V * haut
        self.large, self.haut = large, haut
        self.pas = (large / px_l, haut / px_h)
        self.graine = graine

    def bruit(self, taille_x, taille_y=None, details=1):
        """Un bruit doux ; `taille` : la grosseur des taches, en mètres."""
        taille_y = taille_y or taille_x
        total, poids = 0., 0.
        for k in range(details):
            self.graine += 1
            x = (self.X - self.X.min()) / taille_x * 2 ** k
            y = (self.Y - self.Y.min()) / taille_y * 2 ** k
            hasard = np.random.default_rng(self.graine).random((int(y.max()) + 2, int(x.max()) + 2))
            xi, yi = x.astype(int), y.astype(int)
            fx, fy = x - xi, y - yi
            fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
            valeur = ((hasard[yi, xi] * (1 - fx) + hasard[yi, xi + 1] * fx) * (1 - fy)
                      + (hasard[yi + 1, xi] * (1 - fx) + hasard[yi + 1, xi + 1] * fx) * fy)
            total = total + valeur * .55 ** k
            poids += .55 ** k
        return total / poids

    def rayures(self, longueur, epaisseur, combien):
        """Des petites rayures dans tous les sens."""
        traits = np.zeros_like(self.X)
        hasard = np.random.default_rng(self.graine + 91)
        for _ in range(combien):
            x, y = hasard.uniform(0, self.large), hasard.uniform(0, self.haut)
            a, l = hasard.uniform(0, math.pi), longueur * hasard.uniform(.3, 1)
            le_long = (self.X - x) * math.cos(a) + (self.Y - y) * math.sin(a)
            cote = -(self.X - x) * math.sin(a) + (self.Y - y) * math.cos(a) + 3 * le_long ** 2
            traits = np.maximum(traits, bosse(cote, epaisseur) * (np.abs(le_long) < l)
                                * hasard.uniform(.3, 1))
        return traits


# --- Les matières ------------------------------------------------------------
# Chacune répond : couleur, métal, rugosité, relief (en mètres), ombre.

def user(s, couleur, metal, rug, relief, clair, force=1.0, rayon=.0014):
    """L'usure : la crasse dans les creux, l'éclat sur les bords."""
    autour = flou(relief, rayon / s.pas[0])
    taches = s.bruit(.012, details=4)
    creux = np.clip((autour - relief) / .0004, 0, 1) * force
    bord = np.clip((relief - autour) / .0004, 0, 1) * passage(.3, .6, taches)
    crasse = np.clip(creux * .9 + .55 * passage(.56, .74, taches) * force, 0, 1)
    couleur = melange(couleur, np.broadcast_to(clair, couleur.shape), bord * .7)
    couleur = melange(couleur, np.broadcast_to(CRASSE, couleur.shape), crasse * .85)
    return (couleur, metal * (1 - .7 * crasse), np.clip(rug + .35 * crasse - .08 * bord, .08, 1),
            relief, 1 - .75 * creux)


def acier_et_or(s, relief, dore):
    """`dore` : 1 là où c'est de l'or, 0 là où c'est de l'acier."""
    n = s.bruit(.02, details=5)
    fin = s.bruit(.0012, details=2)
    rayures = s.rayures(.018, .00012, int(9000 * s.large * s.haut) + 6)
    acier = melange(np.multiply(ACIER, .72), ACIER, passage(.3, .7, n))
    or_ = melange(np.multiply(OR, .66), OR, passage(.3, .7, n))
    couleur = acier * (1 - dore[..., None]) + or_ * dore[..., None]
    couleur = melange(couleur, np.broadcast_to(ACIER_CLAIR, couleur.shape), rayures * .5 * (1 - dore))
    clair = np.asarray(ACIER_CLAIR) * (1 - dore[..., None]) + np.asarray(OR_CLAIR) * dore[..., None]
    rug = .27 + .14 * n + .08 * fin
    return user(s, couleur, np.ones_like(n), rug, relief + fin * .00002 - rayures * .00003, clair)


def cannelures(tours, creux):
    """Les cannelures de l'armure : des arêtes fines, des creux ronds."""
    f = np.abs(2 * (tours - np.floor(tours)) - 1)
    return creux * (1 - f) ** 1.5


def frise(s, x, y, largeur, motif):
    """Le petit dessin gravé dans l'or : une tige qui ondule et ses feuilles.
    x : en travers (0 au milieu), y : le long."""
    p = y / motif
    onde = np.sin(2 * math.pi * p) * largeur * .24
    tige = bosse(x - onde, largeur * .075)
    demi = np.floor(2 * p) % 2 * 2 - 1
    q = (2 * p) % 1 - .5
    cx, cy = x + demi * largeur * .13, q * motif * .5
    r, a = np.hypot(cx, cy), np.arctan2(cx, cy)
    volute = bosse(np.sin((r / (largeur * .30)) * 2 * math.pi - a * demi) * .5, .22) * (r < largeur * .27)
    return np.clip(np.maximum(tige, volute), 0, 1)


def soleil(x, y, taille):
    """Le soleil du bouclier. Répond un masque entre 0 et 1."""
    r, a = np.hypot(x, y) / taille + 1e-9, np.arctan2(y, x)
    doux = .008
    m = passage(.215 + doux, .215, r) * passage(.172 - doux, .172, r)
    for k in range(16):
        angle = 2 * math.pi * k / 16
        bout = .49 if k % 4 == 0 else .40 if k % 2 == 0 else .30
        ecart = np.abs((a - angle + math.pi) % (2 * math.pi) - math.pi)
        demi = (.030 if k % 2 == 0 else .020) * np.clip((bout - r) / (bout - .22), 0, 1)
        m = np.maximum(m, passage(demi + doux * .5, demi - doux * .5, r * np.sin(np.minimum(ecart, 1.5)))
                       * (r > .235) * (r < bout))
    losange = np.abs(x) / taille / .72 + np.abs(y) / taille
    m = np.maximum(m, passage(.15 + doux, .15, losange) * passage(.105 - doux, .105, losange))
    return np.maximum(m, passage(.07 + doux, .07, losange))


def bois(s):
    """De l'if sombre : des fibres dans la longueur, un filet d'or sur le dos,
    et sur les côtés les lamelles collées d'un arc de guerre."""
    fibres = .6 * s.bruit(.0011, .10, 3) + .4 * s.bruit(.0005, .03, 2)
    veines = .5 + .5 * np.sin(2 * math.pi * (s.X / .0068 + 1.6 * s.bruit(.012, .16, 2)))
    ton = np.clip(1.7 * (.55 * fibres + .30 * veines + .35 * s.bruit(.03, .09, 3) - .36), 0, 1)
    couleur = melange((.012, .005, .003), (.115, .040, .016), ton)
    pores = passage(.58, .72, s.bruit(.0008, .012, 2))
    couleur = couleur * (1 - .6 * pores[..., None])
    relief = fibres * .00016 - pores * .00010
    # u = 0 et 1 : côté corde ; 0,5 : côté cible ; 0,25 et 0,75 : les flancs.
    flanc = np.minimum(np.abs(s.U - .25), np.abs(s.U - .75)) * s.large
    lame = passage(.0022, .0018, flanc)
    couleur = melange(couleur, melange((.11, .052, .020), (.33, .19, .085), passage(.25, .75, fibres)), lame * .9)
    joint = bosse(flanc - .0022, .00035)
    couleur = couleur * (1 - .8 * joint[..., None])
    relief = relief - joint * .00015
    # Le décor incrusté sur le dos : deux filets et une tige qui ondule.
    x = (s.U - .5) * s.large
    filets = bosse(np.abs(x) - .0105, .00042)
    fondu = passage(.0, .04, s.V) * passage(1., .97, s.V)
    tige = frise(s, x, s.Y, .016, .064) * passage(.86, .80, s.V)
    or_ = np.clip(np.maximum(filets, passage(.35, .65, tige)) * fondu, 0, 1)
    or_ = or_ * passage(.18, .34, s.bruit(.006, details=3))      # usé par endroits
    couleur = melange(couleur, melange(np.multiply(OR, .7), OR, fibres), or_)
    relief = relief - or_ * .00004
    return user(s, couleur, or_, .42 + .16 * fibres - .10 * or_, relief, (.30, .16, .08), .7)


def cuir_tresse(s):
    """La poignée : une lanière de cuir rouge enroulée, cousue d'or."""
    tour = .0150
    p = (s.Y + s.U * tour) / tour
    q = (p % 1 - .5) * tour
    relief = .0011 * np.sqrt(np.clip(1 - (np.abs(q) / (tour * .5)) ** 4, 0, 1))
    grain = s.bruit(.0011, details=2)
    use = s.bruit(.02, details=4)
    couleur = melange(np.multiply(ROUGE, .22), np.multiply(ROUGE, .60), passage(.3, .7, use))
    couleur = melange(couleur, (.26, .055, .035), .35 * passage(.55, .75, use))
    fil = bosse(np.abs(q) - tour * .31, .00045) * (np.sin(2 * math.pi * s.X / .0042) > -.35)
    couleur = melange(couleur, (.50, .33, .13), fil * .9)
    return user(s, couleur, np.zeros_like(q), .52 + .2 * grain, relief + grain * .00016 + fil * .0003,
                (.34, .075, .045))


def cuir(s, relief, couleur=ROUGE, clair=(.34, .06, .04)):
    grain = .5 * s.bruit(.0016, details=2) + .5 * s.bruit(.0008, details=2)
    use = s.bruit(.05, details=5)
    teinte = melange(np.multiply(couleur, .26), np.multiply(couleur, .80), passage(.28, .70, use))
    plis = np.abs(s.bruit(.030, .012, 3) - .5)
    relief = relief + grain * .00022 - bosse(plis, .012) * .00012
    return user(s, teinte, np.zeros_like(use), .46 + .22 * grain + .10 * use, relief, clair, .8)


def fil_enroule(s, couleur, epaisseur=.0011):
    """Du fil de soie serré, tour contre tour."""
    q = (s.Y + s.U * epaisseur) / epaisseur
    relief = .00035 * np.sqrt(np.abs(np.sin(math.pi * q)))
    ton = s.bruit(.004, .0011, 2)
    teinte = melange(np.multiply(couleur, .45), couleur, ton)
    return user(s, teinte, np.zeros_like(q), .58 + .1 * ton, relief, np.multiply(couleur, 1.6), .7, .0006)


def corde(s):
    """Des brins de lin cirés, tordus ensemble."""
    q = s.U * 3 + s.Y / .011
    relief = .0006 * np.abs(np.sin(math.pi * q))
    ton = s.bruit(.003, details=2)
    couleur = melange((.24, .17, .10), (.52, .42, .28), np.clip(ton * .6 + relief / .0006 * .5, 0, 1))
    return couleur, np.zeros_like(q), .75 + .1 * ton, relief, .5 + .5 * relief / .0006


def noir(s):
    z = np.zeros_like(s.X)
    return np.zeros(z.shape + (3,)) + (.004, .003, .002), z, z + 1, z, z + .2


# --- La grande image d'un objet ------------------------------------------------

class Toile:
    """Range les rectangles des pièces dans une image, et les peint."""

    MARGE = 6

    def __init__(self, nom, largeur, hauteur):
        self.nom, self.l, self.h = nom, largeur, hauteur
        self.demandes, self.places = {}, {}

    def demander(self, nom, large, haut, matiere, densite=1.0):
        """large, haut : la taille de la pièce, en mètres."""
        if nom not in self.demandes:
            self.demandes[nom] = (large, haut, matiere, densite)
        return nom

    def ranger(self, pixels_par_metre):
        """Range les rectangles sur des étagères, du plus haut au plus bas. Une
        pièce plus haute que large est couchée. Répond faux si ça déborde."""
        tailles = {}
        for nom, (large, haut, _, densite) in self.demandes.items():
            l, h = (max(8, round(d * densite * pixels_par_metre)) for d in (large, haut))
            tailles[nom] = (h, l, True) if h > l else (l, h, False)
        x = y = etage = 0
        for nom in sorted(tailles, key=lambda n: -tailles[n][1]):
            l, h, couchee = tailles[nom]
            if x + l + 2 * self.MARGE > self.l:
                x, y, etage = 0, y + etage, 0
            if l + 2 * self.MARGE > self.l or y + h + 2 * self.MARGE > self.h:
                return False
            self.places[nom] = (x + self.MARGE, y + self.MARGE, l, h, couchee)
            x, etage = x + l + 2 * self.MARGE, max(etage, h + 2 * self.MARGE)
        return True

    def peindre(self):
        """Peint chaque pièce, le plus finement possible."""
        finesse = 6000.
        while not self.ranger(finesse):
            finesse *= .98
        self.ranger(finesse)
        print("TOILE", self.nom, round(finesse), "pixels par mètre")
        couleur = np.zeros((self.h, self.l, 3)) + .05
        orm = np.zeros((self.h, self.l, 3)) + (1, .7, 0)
        normale = np.zeros((self.h, self.l, 3)) + (.5, .5, 1)
        for i, (nom, (x, y, l, h, couchee)) in enumerate(self.places.items()):
            large, haut, matiere, _ = self.demandes[nom]
            m = self.MARGE
            s = Surface(large, haut, *((h, l) if couchee else (l, h)), m, 1000 * (i + 1))
            pas = s.pas
            c, metal, rug, relief, ombre = matiere(s)
            if couchee:
                c, pas = c.swapaxes(0, 1), pas[::-1]
                metal, rug, relief, ombre = metal.T, rug.T, relief.T, ombre.T
            dy, dx = np.gradient(relief, pas[1], pas[0])
            n = norme(np.dstack((-dx, -dy, np.ones_like(dx))))
            zone = np.s_[y - m:y + h + m, x - m:x + l + m]
            couleur[zone] = c * (.65 + .35 * ombre[..., None])
            orm[zone] = np.dstack((ombre, rug, metal))
            normale[zone] = n * .5 + .5
        c = np.clip(couleur, 0, 1)
        couleur = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
        self.materiau = faire_un_materiau(self.nom, couleur, orm, normale)
        return self

    def uv(self, nom, u, v):
        x, y, l, h, couchee = self.places[nom]
        if couchee:
            u, v = v, u
        return np.stack([(x + u * l) / self.l, (y + v * h) / self.h], -1)


def faire_une_image(nom, valeurs, est_une_couleur, avec_alpha=False):
    hauteur, largeur = valeurs.shape[:2]
    pixels = np.ones((hauteur, largeur, 4), np.float32)
    pixels[..., :valeurs.shape[2]] = np.clip(valeurs, 0, 1)
    image = bpy.data.images.new(nom, largeur, hauteur, alpha=avec_alpha)
    # Pendant l'écriture, « Non-Color » : sinon Blender glisse dans le fichier un
    # profil de couleur que Godot ne sait pas lire.
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(pixels.ravel())
    image.file_format = "PNG" if avec_alpha else "JPEG"
    image.filepath_raw = os.path.join(tempfile.mkdtemp(), nom + (".png" if avec_alpha else ".jpg"))
    image.save(quality=93)
    if est_une_couleur:
        image.colorspace_settings.name = "sRGB"
    return image


def faire_un_materiau(nom, couleur, orm, normale):
    materiau = bpy.data.materials.new(nom)
    materiau.use_nodes = True
    noeuds, relier = materiau.node_tree.nodes, materiau.node_tree.links.new
    shader = noeuds["Principled BSDF"]
    alpha = couleur.shape[2] == 4

    def texture(suffixe, valeurs, est_une_couleur):
        noeud = noeuds.new("ShaderNodeTexImage")
        noeud.image = faire_une_image(nom + suffixe, valeurs, est_une_couleur, valeurs.shape[2] == 4)
        return noeud.outputs
    c = texture("_couleur", couleur, True)
    relier(c["Color"], shader.inputs["Base Color"])
    if alpha:                      # Une plume : on voit à travers ses fentes.
        seuil = noeuds.new("ShaderNodeMath")
        seuil.operation = 'GREATER_THAN'
        seuil.inputs[1].default_value = .5
        relier(c["Alpha"], seuil.inputs[0])
        relier(seuil.outputs[0], shader.inputs["Alpha"])
    trois = noeuds.new("ShaderNodeSeparateColor")
    relier(texture("_orm", orm, False)["Color"], trois.inputs[0])
    relier(trois.outputs[1], shader.inputs["Roughness"])
    relier(trois.outputs[2], shader.inputs["Metallic"])
    creux = noeuds.new("ShaderNodeNormalMap")
    relier(texture("_normale", normale, False)["Color"], creux.inputs["Color"])
    relier(creux.outputs["Normal"], shader.inputs["Normal"])
    # L'ombre des creux : une case spéciale que l'export glTF reconnaît.
    groupe = bpy.data.node_groups.get("glTF Material Output")
    if groupe is None:
        groupe = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        groupe.interface.new_socket("Occlusion", in_out='INPUT', socket_type='NodeSocketFloat')
    sortie = noeuds.new("ShaderNodeGroup")
    sortie.node_tree = groupe
    relier(trois.outputs[0], sortie.inputs[0])
    materiau.use_backface_culling = not alpha
    return materiau


# --- Les pièces, et leur assemblage -------------------------------------------

class Piece:
    """points : une grille (rangées, colonnes, 3). bandes : la même grille quand
    l'arc est bandé."""

    def __init__(self, points, peinture, u, v, bandes=None, envers=False):
        self.points, self.bandes, self.peinture = points, bandes, peinture
        self.u, self.v, self.envers = u, v, envers

    def deplacer(self, matrice):
        points = self.points @ matrice[:3, :3].T + matrice[:3, 3]
        return Piece(points, self.peinture, self.u, self.v, None, self.envers)


def assembler(nom, pieces, toiles):
    """Une seule maille avec toutes les pièces. toiles : { peinture: Toile }."""
    sommets, bandes, faces, uvs, matieres = [], [], [], [], []
    debut = 0
    materiaux = []
    for piece in pieces:
        n, m = piece.points.shape[:2]
        toile = toiles[piece.peinture]
        if toile.materiau not in materiaux:
            materiaux.append(toile.materiau)
        sommets.append(piece.points.reshape(-1, 3))
        bandes.append((piece.points if piece.bandes is None else piece.bandes).reshape(-1, 3))
        uv = toile.uv(piece.peinture, np.broadcast_to(piece.u, (n, m)), np.broadcast_to(piece.v, (n, m))).reshape(-1, 2)
        i = np.arange(n * m).reshape(n, m)
        f = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
        if piece.envers:
            f = f[:, ::-1]
        faces.append(f + debut)
        uvs.append(uv[f].reshape(-1, 2))
        matieres += [materiaux.index(toile.materiau)] * len(f)
        debut += n * m
    sommets, bandes = np.concatenate(sommets), np.concatenate(bandes)
    maille = bpy.data.meshes.new(nom)
    maille.from_pydata(sommets.tolist(), [], np.concatenate(faces).tolist())
    maille.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(uvs).astype("f").ravel())
    for materiau in materiaux:
        maille.materials.append(materiau)
    maille.polygons.foreach_set("material_index", matieres)
    maille.polygons.foreach_set("use_smooth", np.ones(len(maille.polygons), bool))
    objet = bpy.data.objects.new(nom, maille)
    bpy.context.scene.collection.objects.link(objet)
    if not np.allclose(sommets, bandes):
        objet.shape_key_add(name="Repos")
        bande = objet.shape_key_add(name="Bande")
        bande.data.foreach_set("co", bandes.astype("f").ravel())
        bande.value = 0.0                    # Au repos au départ.
    # Les coutures (le premier et le dernier point d'un anneau) : une seule normale.
    souder(maille, sommets)
    return objet


def souder(maille, sommets):
    """Lisse la lumière à travers la couture des anneaux, sans toucher aux points."""
    maille.update()
    normales = np.zeros((len(sommets), 3), "f")
    maille.vertices.foreach_get("normal", normales.ravel())
    normales = np.array([v.normal[:] for v in maille.vertices])
    _, groupe = np.unique(np.round(sommets, 6), axis=0, return_inverse=True)
    groupe = groupe.ravel()
    somme = np.zeros((groupe.max() + 1, 3))
    np.add.at(somme, groupe, normales)
    memes = norme(somme[groupe])
    proches = (memes * normales).sum(-1) > .3        # Une arête vive reste vive.
    maille.normals_split_custom_set_from_vertices(np.where(proches[:, None], memes, normales).tolist())


# --- La courbe des branches ------------------------------------------------------

FIN = np.linspace(0, BOUT, 700)


def rayons_du_bois(s):
    """La demi-largeur et la demi-épaisseur du bois, le long de la branche."""
    t = np.clip(s / ENCOCHE, 0, 1.1)
    return .0205 - .0118 * t ** 1.7, .0168 - .0085 * t ** 1.15


def chemin(courbure):
    """Le chemin du bois : pour chaque endroit de FIN, le point (y, z) et l'angle."""
    plie = np.clip((FIN - .085) / (.64 - .085), 0, 1)
    angle = courbure * (plie ** 1.25)
    # Les bouts sont recourbés vers la cible, et finissent en crosse.
    angle = angle - .66 * passage(.52, .84, FIN) - 1.15 * passage(ENCOCHE + .004, BOUT + .012, FIN)
    pas = FIN[1]
    milieu = (angle[1:] + angle[:-1]) / 2
    y = np.concatenate([[0], np.cumsum(-np.sin(milieu)) * pas])
    z = np.concatenate([[0], np.cumsum(np.cos(milieu)) * pas])
    return y, z, angle


def poser(points, courbure):
    """Des points (x, dehors, le long du bois) posés sur la branche courbée."""
    y, z, angle = chemin(courbure)
    x, e, s = points[..., 0], points[..., 1], points[..., 2]
    a = np.interp(s, FIN, angle)
    droit = np.minimum(s, 0)                 # Sous la poignée, tout est droit.
    return np.stack([x, np.interp(s, FIN, y) + e * np.cos(a),
                     np.interp(s, FIN, z) + e * np.sin(a) + droit], -1)


def bout_de_corde(courbure):
    """Là où la corde touche le bois, côté archer."""
    e = rayons_du_bois(ENCOCHE)[1]
    return poser(np.array([0, -e - .0012, ENCOCHE]), courbure)


def chercher(fonction, bas, haut):
    """Trouve par essais où `fonction` passe par zéro (elle doit être croissante)."""
    for _ in range(50):
        milieu = (bas + haut) / 2
        bas, haut = (milieu, haut) if fonction(milieu) < 0 else (bas, milieu)
    return (bas + haut) / 2


def longueur_de_corde(courbure):
    _, y, z = bout_de_corde(courbure)
    return math.hypot(y + ALLONGE, z - HAUTEUR_FLECHE) + math.hypot(y + ALLONGE, z + HAUTEUR_FLECHE)


COURBURE_REPOS = chercher(lambda c: -bout_de_corde(c)[1] - DISTANCE_CORDE, 0.0, 1.6)
COURBURE_BANDEE = chercher(lambda c: 2 * bout_de_corde(COURBURE_REPOS)[2] - longueur_de_corde(c),
                           COURBURE_REPOS, 2.6)


# --- L'arc -------------------------------------------------------------------------

def anneau(a, b, puissance, cotes):
    """Un ovale un peu carré. Il commence et finit côté corde."""
    t = np.linspace(0, 2 * math.pi, cotes + 1)
    s, c = np.sin(t), np.cos(t)
    p = 2 / puissance
    return (np.sign(s) * np.abs(s) ** p * np.asarray(a)[..., None],
            -np.sign(c) * np.abs(c) ** p * np.asarray(b)[..., None])


def gaine(endroits, epaisseurs, cotes, puissance=2.5, bord=None):
    """Une surface autour du bois. endroits : où, le long de la branche ;
    epaisseurs : combien elle dépasse du bois ; bord(u) : décale la fin."""
    u = np.linspace(0, 1, cotes + 1)
    s = np.repeat(np.asarray(endroits, float)[:, None], cotes + 1, 1)
    if bord is not None:
        part = (s - s[0]) / (s[-1] - s[0])
        s = s + part * bord(u)[None]
    a, b = rayons_du_bois(s)
    e = np.asarray(epaisseurs, float)[:, None]
    t = 2 * math.pi * u
    p = 2 / puissance
    x = np.sign(np.sin(t)) * np.abs(np.sin(t)) ** p * (a + e)
    d = -np.sign(np.cos(t)) * np.abs(np.cos(t)) ** p * (b + e)
    return np.stack([x, d, s], -1)


def tour_du_bois(s, e=0.):
    a, b = rayons_du_bois(s)
    return 2 * math.pi * math.sqrt(((a + e) ** 2 + (b + e) ** 2) / 2)


def le_long(points):
    """La distance parcourue de rangée en rangée, ramenée entre 0 et 1."""
    d = np.linalg.norm(np.diff(points.mean(1) if False else points[:, points.shape[1] // 4], axis=0), axis=-1)
    d = np.concatenate([[0], np.cumsum(d)])
    return (d / d[-1])[:, None], d[-1]


def jusqu_a_une_pointe(u):
    """La distance (en part de tour) jusqu'au milieu de devant ou de derrière."""
    return np.abs((2 * u + .5) % 1 - .5) / 2


def pointe_du_manchon(u):
    """Le manchon d'acier finit en deux pointes, côté cible et côté corde."""
    ecart = jusqu_a_une_pointe(u) / .25
    return .034 * np.exp(-(ecart / .42) ** 1.6)


def peindre_le_manchon(s):
    fin = s.V * (1 + 0 * s.U)
    dessus = np.clip((1 - fin) * (.072 + pointe_du_manchon(s.U)), 0, 1)   # distance à la pointe
    bas = s.V * (.072 + pointe_du_manchon(s.U))
    dore = np.maximum(passage(.0088, .0080, dessus), passage(.0098, .0090, bas))
    relief = cannelures(s.U * 16, .0009) * passage(.009, .016, dessus) * passage(.011, .018, bas)
    grave = np.where(dessus < bas, frise(s, dessus - .0040, s.U * s.large, .0078, .0125),
                     frise(s, bas - .0046, s.U * s.large, .0080, .0125))
    relief = relief + dore * .0007 + dore * grave * .0004
    return acier_et_or(s, relief, dore)


def peindre_le_soleil(s):
    x, y = (s.U - .5) * s.large, (s.V - .5) * s.haut
    r = np.hypot(x, y)
    m = soleil(x, y, .047)
    bord = bosse(r - .0125, .0009)
    couleur, metal, rug, relief, ombre = acier_et_or(s, m * .0008 + bord * .0008, np.ones_like(r))
    # Le fond du disque est émaillé de rouge, comme le bouclier.
    email = passage(.5, .3, m) * passage(.0116, .0112, r)
    couleur = melange(couleur, np.broadcast_to((.24, .012, .010), couleur.shape), email * .92)
    return couleur, metal * (1 - email), rug * (1 - email) + .30 * email, relief, ombre


def medaillon(cote):
    """Un petit soleil d'or posé sur le flanc du manchon."""
    centre = .117
    r = np.array([0, .3, .6, .82, .92, 1., 1., .9])
    h = np.array([.0030, .0028, .0024, .0020, .0026, .0018, .0002, -.004])
    a = np.linspace(0, 2 * math.pi, 65)
    rayons = 1 + .42 * np.clip(np.cos(a * 8), 0, 1) ** 2.2 * np.where(np.arange(65) % 16 < 4, 1, 1)
    grand = np.outer(r, np.where(True, rayons, 1)) * .0132
    grand[:4] = np.outer(r[:4], np.ones(65)) * .0132
    e, l = grand * np.cos(a), grand * np.sin(a)
    x = rayons_du_bois(centre)[0] + .0036 + h[:, None] - 9 * e ** 2
    return np.stack([cote * x, e, centre + l], -1), e / .047 + .5, l / .047 + .5


def peindre_l_embout(s):
    """Le bout de la branche : une crosse d'acier cannelée, deux bagues d'or."""
    y = s.Y
    dore = np.maximum(passage(.0072, .0064, y), bosse(y - .046, .0045) > .5)
    dore = np.maximum(dore, passage(s.haut - .022, s.haut - .018, y))
    relief = cannelures(s.U * 8 + y / .030, .0007) * (1 - dore) + dore * .0006
    relief = relief + dore * .0004 * frise(s, y - .0035, s.X, .006, .010)
    return acier_et_or(s, relief, dore.astype(float))


def faire_l_arc():
    toile = Toile("Arc", 2048, 1024)
    pieces = []

    def ajouter(nom, points, matiere, u, v=None, densite=1., taille=None, deux=True, envers=False):
        """Pose la pièce sur la branche du haut, et son reflet sur celle du bas."""
        long_, metres = le_long(points)
        v = long_ if v is None else v
        toile.demander(nom, *(taille or (tour_du_bois(float(points[0, 0, 2])), metres)), matiere, densite)
        repos, bande = poser(points, COURBURE_REPOS), poser(points, COURBURE_BANDEE)
        pieces.append(Piece(repos, nom, u, v, bande, envers))
        if deux:
            bas = np.array([1, 1, -1])
            pieces.append(Piece(repos * bas, nom, u, v, bande * bas, not envers))

    def tour(n):
        return np.linspace(0, 1, n + 1)[None]

    # Le bois.
    ajouter("Bois", gaine(np.linspace(.135, .775, 44), np.zeros(44), 20), bois, tour(20),
            taille=(.112, .64), densite=1.15)
    # La poignée : elle ne se plie pas, et n'a pas de reflet.
    z = np.linspace(-DEMI_POIGNEE, DEMI_POIGNEE, 13)
    ventre = .0192 + .0022 * np.cos(z / DEMI_POIGNEE * math.pi / 2) ** 2
    x, e = anneau(ventre * .98, ventre * 1.02, 2.2, 20)
    ajouter("Poignee", np.stack([x, e, np.repeat(z[:, None], 21, 1)], -1), cuir_tresse, tour(20),
            taille=(.128, 2 * DEMI_POIGNEE), densite=.8, deux=False)
    # Le manchon d'acier : un gros anneau d'or, puis l'acier cannelé.
    endroits = np.concatenate([[.0745, .0745, .0755, .0775, .082, .0845, .086, .090], np.linspace(.097, .146, 8), [.1485, .150, .150]])
    epaisseurs = np.concatenate([[-.004, .0035, .0056, .0066, .0066, .0056, .0040, .0036], np.linspace(.0036, .0026, 8), [.0025, .0018, -.002]])
    ajouter("Manchon", gaine(endroits, epaisseurs, 48, bord=pointe_du_manchon), peindre_le_manchon, tour(48),
            v=np.clip((endroits - .0745) / .0755, 0, 1)[:, None], taille=(.142, .090), densite=1.3)
    toile.demander("Soleil", .047, .047, peindre_le_soleil, 3.2)
    for cote in (1, -1):
        points, u, v = medaillon(cote)
        ajouter("Soleil", points, None, u, v, envers=cote > 0)
    # Les ligatures de soie rouge, entre deux bagues d'or.
    for endroit, demi in ((.330, .024), (.560, .019)):
        a = np.linspace(endroit - demi, endroit + demi, 5)
        nom = "Soie%d" % round(endroit * 1000)
        ajouter(nom, gaine(a, [.0010, .0014, .0015, .0014, .0010], 20),
                lambda s: fil_enroule(s, (.19, .010, .008)), tour(20), densite=1.1)
        for sens in (-1, 1):
            m = endroit + sens * (demi + .0022)
            ajouter("Bague", gaine(m + np.array([-.0030, -.0028, -.0012, .0012, .0028, .0030]),
                                   [-.002, .0014, .0027, .0027, .0014, -.002], 20),
                    lambda s: acier_et_or(s, cannelures(s.U * 26 + s.V * 3, .0004), np.ones_like(s.U)), tour(20),
                    taille=(.10, .012), densite=.9)
    # L'embout, jusqu'au bout de la crosse.
    a = np.concatenate([[.750, .750, .752, .757, .760], np.linspace(.764, .790, 4),
                        [.7955, .7985, .8015, .8045], np.linspace(.810, BOUT, 15)])
    e = np.concatenate([[-.002, .0014, .0024, .0024, .0012], [.0010] * 4, [.0022, .0004, .0004, .0024], np.linspace(.0012, -.0030, 15)])
    ajouter("Embout", gaine(a, e, 16, 2.2), peindre_l_embout, tour(16), taille=(.064, BOUT - .750), densite=1.3)
    # La petite boule d'or qui termine la crosse.
    t = np.linspace(0, math.pi, 9)
    x, d = anneau(.0072 * np.sin(t), .0072 * np.sin(t), 2, 14)
    boule = np.stack([x, d, np.repeat((-.0072 * np.cos(t))[:, None], 15, 1)], -1)
    toile.demander("Boule", .045, .022, lambda s: acier_et_or(s, cannelures(s.U * 8, .0006), np.ones_like(s.U)), 1.2)
    for courbe in ((COURBURE_REPOS, COURBURE_BANDEE),):
        centres = [poser(np.array([0, 0, BOUT]), c) for c in courbe]
        for sens, envers in ((1, False), (-1, True)):
            m = np.array([1, 1, sens])
            pieces.append(Piece((boule + centres[0]) * m, "Boule", np.linspace(0, 1, 15)[None],
                                np.linspace(0, 1, 9)[:, None], (boule + centres[1]) * m, envers))
    faire_la_corde(toile, pieces)
    toile.peindre()
    return assembler("Arc", pieces, dict.fromkeys(toile.demandes, toile))


def tuyau(points, rayon, cotes):
    """Un tuyau fin qui suit des points du plan YZ."""
    avant = norme(np.gradient(points, axis=0))
    cote = np.stack([0 * avant[:, 0], avant[:, 2], -avant[:, 1]], -1)
    a = np.linspace(0, 2 * math.pi, cotes + 1)
    r = np.broadcast_to(np.asarray(rayon, float), (len(points),))[:, None, None]
    return points[:, None] + r * (np.cos(a)[None, :, None] * np.array([1., 0, 0]) + np.sin(a)[None, :, None] * cote[:, None])


def faire_la_corde(toile, pieces):
    def trait(courbure, recul, debut, fin, n):
        """La corde du milieu (là où l'on encoche) au bout, vers le haut ou le bas."""
        bout = bout_de_corde(courbure)
        centre = np.array([0, -recul, HAUTEUR_FLECHE])
        chemins = []
        for sens in (-1, 1):
            b = bout * (1, 1, sens)
            t = np.linspace(debut, fin, n)[:, None]
            chemins.append(centre + (b - centre) * t)
        return np.concatenate([chemins[0][::-1], chemins[1][1 if debut == 0 else 0:]])
    toile.demander("Corde", .016, .33, corde, .9)
    toile.demander("Tranchefile", .021, .13, lambda s: fil_enroule(s, (.19, .010, .008), .0014), 1.0)
    for nom, rayon, fin, n in (("Corde", .0023, 1., 9), ("Tranchefile", .0031, .075, 4)):
        a = trait(COURBURE_REPOS, DISTANCE_CORDE, 0, fin, n)
        b = trait(COURBURE_BANDEE, ALLONGE, 0, fin, n)
        v = np.linspace(0, 1, len(a))[:, None]
        pieces.append(Piece(tuyau(a, rayon, 8), nom, np.linspace(0, 1, 9)[None], v, tuyau(b, rayon, 8)))
    # La boucle de la corde, passée autour du bout.
    a = np.linspace(0, 2 * math.pi, 21)
    ra, rb = rayons_du_bois(ENCOCHE)
    centre = np.stack([np.sin(a) * (ra + .0022), -np.cos(a) * (rb + .0022), ENCOCHE + .0045 * -np.cos(a) - .0015], -1)
    avant = norme(np.gradient(centre, axis=0))
    haut = np.cross(avant, norme(centre - (0, 0, ENCOCHE)))
    dehors = np.cross(haut, avant)
    t = np.linspace(0, 2 * math.pi, 7)
    boucle = centre[:, None] + .0021 * (np.cos(t)[None, :, None] * dehors[:, None] + np.sin(t)[None, :, None] * haut[:, None])
    for sens, envers in ((1, True), (-1, False)):
        m = np.array([1, 1, sens])
        pieces.append(Piece(poser(boucle, COURBURE_REPOS) * m, "Corde", np.linspace(0, 1, 7)[None],
                            np.linspace(0, .2, 21)[:, None], poser(boucle, COURBURE_BANDEE) * m, envers))


# --- La flèche -----------------------------------------------------------------------

def tourne(profil, cotes=10):
    """Une forme ronde autour de Y. profil : des couples (y, rayon)."""
    profil = np.array(profil, float)
    a = np.linspace(0, 2 * math.pi, cotes + 1)
    return np.stack([np.outer(profil[:, 1], np.cos(a)), np.repeat(profil[:, :1], cotes + 1, 1),
                     -np.outer(profil[:, 1], np.sin(a))], -1)


def peindre_le_fut(s):
    fibres = .6 * s.bruit(.0008, .08, 2) + .4 * s.bruit(.0004, .02, 2)
    couleur = melange((.10, .050, .022), (.33, .20, .095), passage(.25, .75, fibres))
    relief = fibres * .00006
    # Les anneaux peints près des plumes : c'est la marque du chevalier.
    metal = np.zeros_like(fibres)
    for debut, fin, teinte in ((.158, .196, (.22, .013, .010)), (.200, .204, OR), (.208, .212, (.22, .013, .010)), (.150, .154, OR)):
        ici = passage(debut - .0004, debut, s.Y) * passage(fin + .0004, fin, s.Y)
        couleur = melange(couleur, np.broadcast_to(teinte, couleur.shape), ici * .95)
        metal = np.maximum(metal, ici * (teinte is OR))
    return user(s, couleur, metal, .45 + .15 * fibres - .1 * metal, relief, (.55, .40, .22), .7)


def peindre_le_fer(s):
    """La lame : de l'acier forgé, plus clair au fil."""
    bord = np.minimum(np.abs(s.U % .5), .5 - np.abs(s.U % .5)) * 4      # 0 au fil, 1 à l'arête
    c, metal, rug, relief, ombre = acier_et_or(s, s.bruit(.004, details=3) * .0002, np.zeros_like(s.U))
    c = melange(c * .75, np.broadcast_to(ACIER_CLAIR, c.shape), passage(.35, .15, bord) * .8)
    return c, metal, rug - .08 * passage(.35, .15, bord), relief, ombre


PLUMES = {"PlumeRouge": ((.10, .006, .005), (.33, .022, .017)), "PlumeClaire": ((.30, .26, .20), (.66, .61, .52))}


def peindre_les_plumes():
    """Une image à part, transparente entre les barbes."""
    l, h = 512, 128
    couleur, normale = np.ones((h * 2, l, 4)), np.zeros((h * 2, l, 3)) + (.5, .5, 1)
    for i, (sombre, clair) in enumerate(PLUMES.values()):
        s = Surface(.135, .024, l, h, 0, 50 + i)
        p = s.X - .9 * s.Y                                  # Les barbes partent en biais.
        barbes = .5 + .5 * np.sin(2 * math.pi * p / .0011)
        hasard = np.random.default_rng(7 + i)
        ton = .45 * barbes + .35 * np.interp(p.ravel(), np.linspace(-.03, .14, 90), hasard.random(90)).reshape(p.shape) + .2 * s.V
        c = melange(sombre, clair, np.clip(ton, 0, 1))
        if i == 1:                                          # Des barres sombres, comme une plume d'oie.
            c = melange(c, (.11, .085, .065), .85 * passage(.45, .75, np.sin(2 * math.pi * p / .021 + 1.)))
        fentes = np.zeros_like(p)
        for k in range(7):
            place = hasard.uniform(.0, .12)
            fentes = np.maximum(fentes, np.abs(p - place) < .00055 * np.clip((s.V - hasard.uniform(.2, .6)) * 2.5, 0, 1))
        frange = s.V > .95 + .05 * np.interp(p.ravel(), np.linspace(-.03, .14, 260), hasard.random(260)).reshape(p.shape)
        z = np.s_[i * h:(i + 1) * h]
        couleur[z][..., :3] = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
        couleur[z][..., 3] = 1. - np.maximum(fentes, frange)
        dy, dx = np.gradient(barbes * .00012, s.pas[1], s.pas[0])
        normale[z] = norme(np.dstack((-dx, -dy, np.ones_like(dx)))) * .5 + .5
    orm = np.zeros((h * 2, l, 3)) + (1, .82, 0)
    return faire_un_materiau("Plumes", couleur, orm, normale)


class ToileDesPlumes:
    def __init__(self):
        self.materiau = peindre_les_plumes()

    def uv(self, nom, u, v):
        i = list(PLUMES).index(nom)
        return np.stack([np.clip(u, .002, .998), (i + np.clip(v, .01, .99)) / 2], -1)


def une_plume(angle, peinture):
    """Une plume taillée en écu, un peu tournée pour faire tourner la flèche."""
    t = np.linspace(0, 1, 14)
    haut = .0225 * np.clip(t / .10, 0, 1) ** .6 * (1 - .80 * np.clip((t - .10) / .90, 0, 1) ** 1.5)
    y = .024 + t * .118
    r = np.linspace(0, 1, 5)
    rayon = .0036 + haut[:, None] * r[None]
    a = angle + .16 * t[:, None] + .20 * r[None] ** 2      # Elle se courbe vers le bord.
    points = np.stack([rayon * np.cos(a), np.repeat((y)[:, None], 5, 1) - .006 * r[None], rayon * np.sin(a)], -1)
    return Piece(points, peinture, t[:, None], haut[:, None] / .024 * r[None])


def pieces_de_la_fleche():
    """Répond les pièces de la flèche, et ses toiles."""
    toile = Toile("Fleche", 1024, 256)
    pieces = []
    L = LONGUEUR_FLECHE
    tour = np.linspace(0, 1, 11)[None]

    def ajouter(nom, points, matiere, taille, densite=1.):
        toile.demander(nom, *taille, matiere, densite)
        pieces.append(Piece(points, nom, np.linspace(0, 1, points.shape[1])[None], le_long(points)[0]))
    toile.demander("Fut", .029, .80, peindre_le_fut)
    y = np.array([.010, .15, .25, .45, .65, L])
    pieces.append(Piece(tourne([(a, .0046) for a in y]), "Fut", tour, (y / .80)[:, None]))
    # L'encoche de corne, où passe la corde.
    corne = lambda s: user(s, melange((.05, .035, .025), (.40, .30, .19), s.bruit(.003, .02, 3)), 0 * s.X,
                           .35 + 0 * s.X, 0 * s.X, (.5, .4, .28), .5)
    ajouter("Corne", tourne([(-.009, .0030), (-.009, .0055), (.004, .0062), (.013, .0056), (.015, .0045)]), corne, (.036, .026))
    # Les fils de soie qui tiennent les plumes et le fer.
    rouge = lambda s: fil_enroule(s, (.19, .010, .008), .0009)
    for i, (debut, fin) in enumerate(((.016, .026), (.139, .150), (L - .040, L - .010))):
        ajouter("Fil%d" % i, tourne([(debut, .0045), (debut + .001, .0054), (fin - .001, .0054), (fin, .0045)]), rouge, (.034, fin - debut))
    for i, peinture in enumerate(("PlumeRouge", "PlumeClaire", "PlumeClaire")):
        pieces.append(une_plume(math.pi / 2 + i * 2 * math.pi / 3, peinture))
    # La douille, avec sa bague d'or, puis la lame en feuille.
    dorure = lambda s: acier_et_or(s, cannelures(s.U * 10, .0003) * passage(.30, .35, s.V), passage(.34, .30, s.V))
    ajouter("Douille", tourne([(L - .012, .0045), (L - .012, .0068), (L - .009, .0076), (L - .004, .0076), (L - .002, .0064), (L + .012, .0058), (L + .026, .0044)], 12), dorure, (.045, .040), 1.2)
    t = np.array([0, .10, .24, .36, .55, .75, .90, 1.])
    large = np.array([.0040, .0085, .0135, .0142, .0118, .0072, .0032, .0002])
    epais = np.array([.0040, .0036, .0034, .0031, .0026, .0019, .0011, .0002])
    a = np.linspace(0, 2 * math.pi, 9)
    x = np.array([1, .5, 0, -.5, -1, -.5, 0, .5, 1])
    z = -np.array([0, .42, 1, .42, 0, -.42, -1, -.42, 0])
    lame = np.stack([np.outer(large, x), np.repeat((L + .014 + t * (LONGUEUR_FER - .014))[:, None], 9, 1), np.outer(epais, z)], -1)
    ajouter("Lame", lame, peindre_le_fer, (.056, .078), 1.0)
    toile.peindre()
    toiles = dict.fromkeys(toile.demandes, toile)
    plumes = ToileDesPlumes()
    toiles.update(dict.fromkeys(PLUMES, plumes))
    return pieces, toiles


# --- Le carquois -----------------------------------------------------------------------

P = PROFONDEUR_CARQUOIS


def flanc_du_carquois(z):
    """La demi-largeur et la demi-épaisseur du carquois à cette hauteur."""
    t = np.clip(-np.asarray(z, float) / P, 0, 1)
    return .0615 - .0200 * t ** .9, .0460 - .0140 * t ** .9


def coque(hauteurs, epaisseurs, cotes=40, bord=None):
    """Une surface ovale autour du carquois. La belle face (+Y) est à u = 0,5."""
    u = np.linspace(0, 1, cotes + 1)
    z = np.repeat(np.asarray(hauteurs, float)[:, None], cotes + 1, 1)
    if bord is not None:
        z = z + (z - z[0]) / (z[-1] - z[0]) * bord(u)[None]
    a, b = flanc_du_carquois(z)
    e = np.asarray(epaisseurs, float)[:, None]
    t = 2 * math.pi * u
    return np.stack([np.sign(np.sin(t)) * np.abs(np.sin(t)) ** .86 * (a + e),
                     -np.sign(np.cos(t)) * np.abs(np.cos(t)) ** .86 * (b + e), z], -1)


def pointe_du_bord(u):
    """La garniture d'acier du haut descend en pointe devant et derrière."""
    return -.050 * np.exp(-(jusqu_a_une_pointe(u) / .085) ** 1.5)


def pointe_du_fond(u):
    return .060 * np.exp(-(jusqu_a_une_pointe(u) / .095) ** 1.5)


def peindre_le_corps(s):
    """Le cuir rouge repoussé : un cadre, un soleil d'or, des losanges."""
    z = -P + s.Y
    x = (np.abs(s.U - .5) - 0) * s.large
    cadre = np.maximum(bosse(x - .046, .0011), bosse(x - .0495, .0006))
    centre = -.235
    m = soleil((s.U - .5) * s.large, z - centre, .100)
    # Sous le soleil, une tige gravée dans le cuir.
    tige = frise(s, (s.U - .5) * s.large, z, .050, .110) * passage(-.300, -.312, z) * passage(-.470, -.455, z)
    relief = cadre * .0009 + tige * .0009 + m * .0011
    # Les losanges piqués, sur les côtés.
    q1, q2 = (s.X / .021 + s.Y / .030), (s.X / .021 - s.Y / .030)
    piqure = np.minimum(np.abs(q1 % 1 - .5), np.abs(q2 % 1 - .5))
    cote = passage(.051, .054, x)
    relief = relief - bosse(piqure, .045) * .0007 * cote
    couleur, metal, rug, relief, ombre = cuir(s, relief)
    tons = s.bruit(.01, details=4)
    or_ = np.maximum(m, .9 * passage(.4, .7, cadre) * (x < .048)) * passage(.20, .36, tons)
    couleur = melange(couleur, melange(np.multiply(OR, .62), OR_CLAIR, tons), or_ * ombre)
    # L'ombre portée des garnitures.
    ombre = ombre * (1 - .5 * passage(-.075, -.045, z)) * (1 - .4 * passage(-.46, -.50, z))
    return couleur * (.6 + .4 * ombre[..., None]), or_, rug * (1 - or_) + .33 * or_, relief, ombre


def garniture(haut, pointe, cotes_cannelures):
    """Peint une pièce d'acier cannelé bordée d'or, dont un bord fait une pointe."""
    def peindre(s):
        longueur = haut + np.abs(pointe(s.U))
        a, b = s.V * longueur, (1 - s.V) * longueur
        dore = np.maximum(passage(.0125, .0117, a), passage(.0088, .0080, b))
        relief = cannelures(s.U * cotes_cannelures, .0013) * passage(.013, .022, a) * passage(.009, .020, b)
        grave = np.where(a < b, frise(s, a - .0062, s.X, .0108, .0200), frise(s, b - .0042, s.X, .0076, .0160))
        return acier_et_or(s, relief + dore * .0008 + dore * grave * .0005, dore)
    return peindre


def dome(centre, normale, rayon, peinture, cotes=10):
    """Un petit clou rond."""
    normale = norme(np.array(normale, float))
    cote = norme(np.cross(normale, (0, 0, 1.)))
    haut = np.cross(cote, normale)
    t = np.linspace(0, math.pi / 2, 4)
    a = np.linspace(0, 2 * math.pi, cotes + 1)
    r, h = rayon * np.sin(t), rayon * .65 * np.cos(t)
    points = (np.array(centre, float) + h[:, None, None] * normale
              + r[:, None, None] * (np.cos(a)[None, :, None] * cote + np.sin(a)[None, :, None] * haut))
    return Piece(points, peinture, .5 + .5 * np.outer(np.sin(t), np.cos(a)), .5 + .5 * np.outer(np.sin(t), np.sin(a)), envers=True)


def cadre_de_boucle(centre, large, haut, rayon):
    """La boucle d'une sangle : un rectangle rond, vu de face (+Y)."""
    a = np.linspace(0, 2 * math.pi, 29)
    x = np.sign(np.cos(a)) * np.abs(np.cos(a)) ** .5 * large
    z = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** .5 * haut
    c = np.stack([x, 0 * x, z], -1)
    dehors = norme(np.stack([x / large, 0 * x, z / haut], -1))
    t = np.linspace(0, 2 * math.pi, 9)
    return (np.array(centre) + c[:, None] + rayon * (np.cos(t)[None, :, None] * dehors[:, None]
            + np.sin(t)[None, :, None] * np.array([0, 1., 0])))


def faire_le_carquois():
    toile = Toile("Carquois", 1024, 1024)
    pieces = []

    def ajouter(nom, points, matiere, taille, densite=1., v=None, envers=True):
        toile.demander(nom, *taille, matiere, densite)
        pieces.append(Piece(points, nom, np.linspace(0, 1, points.shape[1])[None], le_long(points)[0] if v is None else v, envers=envers))
    # Le corps de cuir (on ne voit pas ce qui est sous les garnitures).
    z = np.linspace(-P + .01, -.02, 16)
    ajouter("Corps", coque(z, [0] * 16), peindre_le_corps, (.300, P), v=((z + P) / P)[:, None], envers=False)
    # La garniture du haut : un bourrelet d'or, l'acier cannelé, la pointe.
    haut = np.array([-.020, .000, .0045, .0050, .0020, -.006, -.010, -.014, -.022, -.032, -.042, -.050, -.0515, -.052])
    gros = np.array([-.006, -.0055, -.001, .0045, .0082, .0082, .0060, .0046, .0043, .0040, .0036, .0033, .0024, -.002])
    v = np.clip(np.concatenate([[0, 0, 0, .02], (.003 - haut[4:]) / .055]), 0, 1)[:, None]
    points = coque(haut[3:], gros[3:], 64, pointe_du_bord)
    ajouter("Bord", points, garniture(.055, pointe_du_bord, 28), (.330, .075), 1.05, v=v[3:])
    ajouter("Bord", coque(haut[:4], gros[:4], 64), None, (0, 0), v=np.array([.10, .06, .03, .0])[:, None])
    # Le fond de l'étui, noir, et la garniture du bas.
    ajouter("Dedans", coque([-.060, -.055, -.020], [-.050, -.007, -.006], 24), noir, (.02, .02), envers=True)
    bas = np.array([-P - .012, -P - .011, -P - .006, -P + .002, -P + .010, -P + .016, -P + .020, -P + .030, -P + .045, -P + .058, -P + .0595, -P + .060])
    gros = np.array([-.034, -.016, -.004, .0040, .0060, .0052, .0036, .0034, .0031, .0028, .0020, -.002])
    ajouter("Fond", coque(bas, gros, 64, pointe_du_fond), garniture(.072, pointe_du_fond, 20), (.230, .090), 1.05,
            v=np.clip((bas - bas[0]) / .072, 0, 1)[:, None], envers=False)
    # Les deux sangles, leurs boucles et leurs clous.
    brun = lambda s: cuir(s, .0010 * passage(.004, .006, np.minimum(s.Y, s.haut - s.Y))
                          - .0009 * bosse(np.minimum(s.Y, s.haut - s.Y) - .0035, .0007) * (np.sin(2 * math.pi * s.X / .006) > -.2),
                          (.105, .046, .020), (.30, .15, .07))
    toile.demander("Or", .024, .024, lambda s: acier_et_or(s, .0003 * s.bruit(.003, details=2), np.ones_like(s.U)), 1.2)
    for i, milieu in enumerate((-.125, -.395)):
        demi = .0125
        hauteurs = milieu + np.array([-demi, -demi, -demi + .002, demi - .002, demi, demi])
        ajouter("Sangle%d" % i, coque(hauteurs, [-.001, .0022, .0032, .0032, .0022, -.001]), brun, (.300, .030), envers=False)
        a, b = flanc_du_carquois(milieu)
        pieces.append(Piece(cadre_de_boucle((.022, b + .0050, milieu), .0125, .0165, .0024), "Or",
                            np.linspace(0, 1, 29)[:, None], np.linspace(0, 1, 9)[None], envers=False))
        ardillon = tuyau(np.array([[0, -.0125, 0], [0, 0, .0], [0, .0135, 0.]]), [.0018, .0018, .0010], 6)[..., [1, 2, 0]]
        pieces.append(Piece(ardillon + (.022, b + .0068, milieu), "Or", np.linspace(0, 1, 3)[:, None], np.linspace(0, 1, 7)[None], envers=False))
        for x in (-.030, -.016, .040):
            y = b * (1 - (abs(x) / a) ** 2.33) ** (1 / 2.33)
            pieces.append(dome((x, y + .0030, milieu), (x / a ** 2, y / b ** 2, 0), .0042, "Or"))
    # Les deux pattes de cuir qui montent à la ceinture, contre la hanche.
    for x in (-.030, .030):
        z = np.array([-.150, -.150, -.10, -.05, .0, .035, .048, .048])
        y = -np.array([.040, .047, .050, .052, .054, .055, .050, .046])
        demi = .0105
        o = np.array([[-1, .5], [-.8, 1], [.8, 1], [1, .5], [1, -.5], [.8, -1], [-.8, -1], [-1, -.5], [-1, .5]])
        gras = np.array([.2, 1, 1, 1, 1, 1, .8, .2])[:, None]
        patte = np.stack([x + o[None, :, 0] * demi * np.minimum(1, gras + .6), y[:, None] - o[None, :, 1] * .0024 * gras, np.repeat(z[:, None], 9, 1)], -1)
        ajouter("Patte", patte, brun, (.055, .200), .55, envers=False)
        pieces.append(dome((x, -.0555, -.02), (0, -1, 0), .0045, "Or"))
    toile.peindre()
    return assembler("Carquois", pieces, dict.fromkeys(toile.demandes, toile))


def remplir_le_carquois(pieces, toiles):
    """Neuf flèches qui dépassent, plumes en l'air. Un objet à part (`Fleches`) :
    le jeu le cache quand le carquois est vide."""
    gardees = [p for p in pieces if p.peinture not in ("Lame", "Douille", "Fil2")]
    places = [(0, 0), (.033, .004), (-.033, -.003), (.017, .023), (-.017, .022), (.017, -.021), (-.015, -.022), (.045, -.012), (-.046, .012)]
    toutes = []
    for i, (x, y) in enumerate(places):
        a, b, c = -math.pi / 2 + y * 1.5, -x * 1.2, i * 1.7
        couche = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
        penche = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
        roule = np.array([[math.cos(c), 0, math.sin(c)], [0, 1, 0], [-math.sin(c), 0, math.cos(c)]])
        m = np.eye(4)
        m[:3, :3] = penche @ couche @ roule
        m[:3, 3] = (x, y, .235 + .013 * ((i * 5) % 7 - 3))
        for piece in gardees:
            if piece.peinture == "Fut":       # Le bas est caché dans l'étui.
                bas = .29
                piece = Piece(piece.points[:3].copy(), "Fut", piece.u, np.array([[.010], [.15], [bas]]) / .80)
                piece.points[2, :, 1] = bas
            toutes.append(piece.deplacer(m))
    return assembler("Fleches", toutes, toiles)


# --- Le programme ------------------------------------------------------------------------

def exporter(objets, chemin):
    bpy.ops.object.select_all(action='DESELECT')
    for objet in objets:
        objet.select_set(True)
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True, export_yup=True,
                              export_animations=False, export_morph_normal=True, export_image_format='AUTO')


def fabriquer():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.view.use_translate_new_dataname = False
    arc = faire_l_arc()
    pieces, toiles = pieces_de_la_fleche()
    fleche = assembler("Fleche", pieces, toiles)
    carquois = faire_le_carquois()
    fleches = remplir_le_carquois(pieces, toiles)
    for objet in (arc, fleche, carquois, fleches):
        objet.data.calc_loop_triangles()
        print("TRIANGLES", objet.name, len(objet.data.loop_triangles))
    print("COURBURES", round(COURBURE_REPOS, 3), round(COURBURE_BANDEE, 3))
    return arc, fleche, carquois, fleches


if __name__ == "__main__":
    dossier = sys.argv[sys.argv.index("--") + 1]
    os.makedirs(dossier, exist_ok=True)
    arc, fleche, carquois, fleches = fabriquer()
    exporter([arc], os.path.join(dossier, "arc.glb"))
    exporter([fleche], os.path.join(dossier, "fleche.glb"))
    exporter([carquois, fleches], os.path.join(dossier, "carquois.glb"))
