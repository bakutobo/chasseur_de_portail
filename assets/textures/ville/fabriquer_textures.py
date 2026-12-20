# Fabrique les textures de la ville (pierre, enduit, bois, tuiles...), par le calcul.
#
# Rien n'est photographié ni téléchargé : chaque image est une grille de nombres
# que ce script calcule (du bruit filtré, des cellules, des traits), puis écrit
# dans un fichier .png. Tout appartient donc au projet.
#
# Pour tout refaire (il faut Blender, parce que son Python contient numpy) :
#   "C:/Program Files/Blender Foundation/Blender 4.5/blender.exe" -b --python assets/textures/ville/fabriquer_textures.py -- assets/textures/ville
# (depuis la racine du projet). Ajoute un deuxième dossier après le premier
# pour recevoir aussi des « planches de contrôle » (les images répétées 3×3
# et un rendu éclairé), pratiques pour voir si ça se raccorde bien.
#
# Pour chaque matière, trois images :
#   - <nom>_albedo.png   : la couleur (plutôt claire et neutre, le jeu la
#                          multiplie par la couleur de chaque matériau) ;
#   - <nom>_normal.png   : les petits reliefs (format OpenGL, vert = vers le haut,
#                          c'est ce que Godot attend) ;
#   - <nom>_rugosite.png : gris, 0 = brillant, 1 = mat.
# Plus eau_normal.png, les vaguelettes de l'eau.
#
# Et trois images avec transparence (RGBA), pour les arbres et les chevaux :
#   - ecorce_* : l'écorce des arbres (albédo, relief, rugosité, tuilables) ;
#   - feuilles.png : quatre rameaux feuillus (un par quart d'image), posés
#     sur les « cartes » de feuillage des arbres ;
#   - crins.png : des crins fins, pour la crinière et la queue des chevaux.
# Pour ne refaire que certaines images : ajouter « seulement=ecorce,feuilles »
# à la fin de la commande.
#
# Toutes les images sont « tuilables » : le bord droit se raccorde au bord
# gauche, le haut au bas. Le secret : on fabrique tout avec des choses
# périodiques (des ondes qui font un nombre entier de tours dans l'image, et
# des distances mesurées « sur un tore », comme dans Pac-Man : sortir à droite,
# c'est revenir à gauche).
#
# Le vocabulaire :
#   - « bruit » : des valeurs au hasard, mais lissées pour faire des taches ;
#   - « fréquence » : combien de taches tiennent dans l'image (petit = grosses
#     taches, grand = grain fin) ;
#   - « hauteur » : une image où blanc = bosse, noir = creux. On en tire la
#     carte de normales (la pente en chaque point).

import os
import struct
import sys
import zlib

import numpy as np

ARGS = sys.argv[sys.argv.index("--") + 1:]
SEULEMENT = [a[len("seulement="):].split(",") for a in ARGS if a.startswith("seulement=")]
ARGS = [a for a in ARGS if not a.startswith("seulement=")]
DOSSIER = ARGS[0]
CONTROLE = ARGS[1] if len(ARGS) > 1 else None
N = 1024                        # Taille des images, en pixels.
Y, X = np.mgrid[0:N, 0:N].astype(np.float64)


# --- Écrire un PNG -----------------------------------------------------------
# Un PNG, c'est un petit en-tête, puis les pixels compressés avec zlib.
# Avant de compresser, on remplace chaque pixel par « sa différence avec son
# voisin de gauche » (le filtre « Sub ») : ça se compresse bien mieux.

def ecrire_png(chemin, image):
    image = np.ascontiguousarray(image)
    hauteur, largeur = image.shape[:2]
    canaux = 1 if image.ndim == 2 else image.shape[2]
    lignes = image.reshape(hauteur, largeur * canaux)
    diff = lignes.copy()
    diff[:, canaux:] = lignes[:, canaux:] - lignes[:, :-canaux]   # uint8 : ça tourne modulo 256
    brut = np.hstack([np.ones((hauteur, 1), np.uint8), diff]).tobytes()

    def morceau(genre, donnees):
        return (struct.pack(">I", len(donnees)) + genre + donnees
                + struct.pack(">I", zlib.crc32(genre + donnees) & 0xFFFFFFFF))

    couleur = {1: 0, 3: 2, 4: 6}[canaux]          # gris, couleur, couleur + transparence
    entete = struct.pack(">IIBBBBB", largeur, hauteur, 8, couleur, 0, 0, 0)
    with open(chemin, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(morceau(b"IHDR", entete))
        f.write(morceau(b"IDAT", zlib.compress(brut, 9)))
        f.write(morceau(b"IEND", b""))


def en_octets(image):
    return (np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8)


# --- Les outils --------------------------------------------------------------

def hasard_pour(nom):
    """Une graine fixe par matière : on obtient toujours la même image."""
    return np.random.default_rng(zlib.crc32(nom.encode()))


def bruit(hasard, pente=1.0, fmin=1.0, fmax=None, ax=1.0, ay=1.0):
    """Du bruit tuilable : du hasard pur, filtré dans le monde des fréquences.

    On ne garde que des ondes qui font un nombre entier de tours dans l'image,
    donc le résultat se raccorde tout seul sur les bords.
    `pente` : plus elle est grande, plus les grosses taches dominent.
    `fmin`, `fmax` : les tailles de taches gardées (en « taches par image »).
    `ax`, `ay` : étirer. ay=10 fait des traits 10 fois plus longs en vertical
    (comme les fibres du bois).
    """
    spectre = np.fft.fft2(hasard.standard_normal((N, N)))
    fx = np.fft.fftfreq(N) * N
    fy = np.fft.fftfreq(N)[:, None] * N
    r = np.sqrt((fx * ax) ** 2 + (fy * ay) ** 2)
    r[0, 0] = 1.0
    garde = r ** (-pente) * (1 - np.exp(-(r / fmin) ** 4))
    if fmax:
        garde *= np.exp(-(r / fmax) ** 2)
    garde[0, 0] = 0.0
    b = np.real(np.fft.ifft2(spectre * garde))
    return b / (b.std() + 1e-12)


def flou(image, rayon):
    """Floute une image (en raccordant les bords) avec une cloche de `rayon` pixels."""
    fx = np.fft.fftfreq(N)
    fy = np.fft.fftfreq(N)[:, None]
    cloche = np.exp(-2 * (np.pi * rayon) ** 2 * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(image) * cloche))


def lisse(a, b, x):
    """0 avant a, 1 après b, et une transition douce entre les deux."""
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def echantillonner(image, x, y):
    """Lit l'image à des positions qui ne tombent pas pile sur un pixel
    (on mélange les 4 voisins). Sortir d'un côté fait revenir de l'autre."""
    x0 = np.floor(x)
    y0 = np.floor(y)
    fx = x - x0
    fy = y - y0
    x0 = x0.astype(np.int64) % N
    y0 = y0.astype(np.int64) % N
    x1 = (x0 + 1) % N
    y1 = (y0 + 1) % N
    if image.ndim == 3:
        fx = fx[..., None]
        fy = fy[..., None]
    haut = image[y0, x0] * (1 - fx) + image[y0, x1] * fx
    bas = image[y1, x0] * (1 - fx) + image[y1, x1] * fx
    return haut * (1 - fy) + bas * fy


def deformer(hasard, ampleur, fmax):
    """Un décalage doux (en pixels) pour tordre une image : on renvoie les
    nouvelles coordonnées où aller lire."""
    dx = bruit(hasard, 2.0, 1.0, fmax) * ampleur
    dy = bruit(hasard, 2.0, 1.0, fmax) * ampleur
    return X + dx, Y + dy


def cellules(hasard, k, x=None, y=None, desordre=0.9):
    """Des cellules de Voronoï tuilables : on pose un point au hasard dans
    chaque case d'une grille k×k, et pour chaque pixel on mesure la distance
    au point le plus proche (d1) et au deuxième (d2), en « cases ».
    d2 - d1 petit = on est sur une frontière (pratique pour les fissures)."""
    if x is None:
        x, y = X, Y
    px = hasard.random((k, k)) * desordre + (1 - desordre) / 2
    py = hasard.random((k, k)) * desordre + (1 - desordre) / 2
    u = x * k / N
    v = y * k / N
    ci = np.floor(u).astype(np.int64)
    cj = np.floor(v).astype(np.int64)
    d1 = np.full(u.shape, 9.0)
    d2 = np.full(u.shape, 9.0)
    num = np.zeros(u.shape, np.int64)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            cx = ci + di
            cy = cj + dj
            ix = cx % k
            iy = cy % k
            d = np.hypot(u - (cx + px[iy, ix]), v - (cy + py[iy, ix]))
            plus_pres = d < d1
            d2 = np.where(plus_pres, d1, np.minimum(d2, d))
            num = np.where(plus_pres, iy * k + ix, num)
            d1 = np.where(plus_pres, d, d1)
    return d1, d2, num


def melange(a, b, t):
    """Passe de la couleur a à la couleur b selon t (0 = a, 1 = b)."""
    a = np.asarray(a, np.float64)
    b = np.asarray(b, np.float64)
    t = np.asarray(t)[..., None]
    return a + (b - a) * t


def couleur(rvb):
    return np.ones((N, N, 1)) * np.asarray(rvb, np.float64)


def luminance(albedo):
    return albedo[..., 0] * 0.2126 + albedo[..., 1] * 0.7152 + albedo[..., 2] * 0.0722


def regler_luminance(albedo, cible):
    """Éclaircit ou assombrit toute l'image pour que sa moyenne tombe sur la cible."""
    for _ in range(6):
        albedo = np.clip(albedo * cible / luminance(albedo).mean(), 0, 1)
    return albedo


def normales(hauteur, pente_moyenne):
    """Calcule la pente en chaque point (en comparant avec les voisins, en
    raccordant les bords), puis la règle pour que la pente moyenne soit
    `pente_moyenne` (0,2 = doux, 0,6 = très bosselé)."""
    gx = (np.roll(hauteur, -1, 1) - np.roll(hauteur, 1, 1)) / 2
    gy = (np.roll(hauteur, -1, 0) - np.roll(hauteur, 1, 0)) / 2
    force = pente_moyenne / (np.sqrt((gx ** 2 + gy ** 2).mean()) + 1e-12)
    # Dans l'image, les lignes descendent ; dans Godot (OpenGL), le vert
    # monte. D'où le signe + pour gy.
    n = np.stack([-gx * force, gy * force, np.ones_like(hauteur)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def planche_de_controle(nom, albedo, n):
    """Pour vérifier à l'oeil : à gauche l'albédo répété 3×3 (on doit voir ni
    couture ni motif qui se répète), à droite un rendu éclairé par une lumière
    rasante, répété 2×2. Plus un gros plan au pixel près."""
    if not CONTROLE:
        return
    os.makedirs(CONTROLE, exist_ok=True)
    lumiere = np.array([-0.75, 0.45, 0.35])
    lumiere /= np.linalg.norm(lumiere)
    eclaire = albedo * (0.15 + 0.85 * np.clip(n @ lumiere, 0, 1) / lumiere[2])[..., None] * 0.8
    trois = np.tile(albedo, (3, 3, 1)).reshape(N, 3, N, 3, 3).mean((1, 3))
    deux = np.tile(eclaire, (2, 2, 1)).reshape(N, 2, N, 2, 3).mean((1, 3))
    ecrire_png(os.path.join(CONTROLE, nom + "_planche.png"), en_octets(np.hstack([trois, deux])))
    zoom = np.hstack([albedo[:512, :512], eclaire[:512, :512]])
    ecrire_png(os.path.join(CONTROLE, nom + "_zoom.png"), en_octets(zoom))


RESUME = []


def finir(nom, albedo, hauteur, rugosite, pente, cible=0.72):
    albedo = regler_luminance(albedo, cible)
    n = normales(hauteur, pente)
    ecrire_png(os.path.join(DOSSIER, nom + "_albedo.png"), en_octets(albedo))
    ecrire_png(os.path.join(DOSSIER, nom + "_normal.png"), en_octets(n * 0.5 + 0.5))
    ecrire_png(os.path.join(DOSSIER, nom + "_rugosite.png"), en_octets(rugosite))
    planche_de_controle(nom, albedo, n)
    lum = luminance(en_octets(albedo) / 255.0).mean()
    RESUME.append((nom, lum, float(rugosite.min()), float(rugosite.max())))
    print("  %-13s luminance %.3f  rugosite %.2f..%.2f" % RESUME[-1])


# --- Les matières ------------------------------------------------------------

def pierre():
    """Calcaire / grès chaud : grain fin, petites cavités, veines, un peu de lichen. 2 m."""
    h = hasard_pour("pierre")
    grosses = bruit(h, 1.6, 2)
    grain = bruit(h, 0.6, 60)
    # Petites cavités : les pointes d'un bruit fin, et quelques pores plus gros.
    pointes = lisse(2.0, 3.0, bruit(h, 0.3, 80, 300))
    # Des pores plus gros, de tailles et de formes variées (cellules tordues).
    px, py = deformer(h, 5, 40)
    d1, _, num = cellules(h, 48, px, py)
    garde = h.random(48 * 48)[num] < 0.07
    rayon = h.uniform(0.06, 0.22, 48 * 48)[num]
    pores = garde * lisse(rayon, rayon * 0.4, d1)
    cavites = np.clip(pointes + pores, 0, 1)
    # Veines : la ligne « zéro » d'un bruit tordu, seulement dans certaines zones.
    vx, vy = deformer(h, 30, 6)
    v = echantillonner(bruit(h, 1.8, 2, 30), vx, vy)
    veines = np.exp(-(v / 0.04) ** 2) * lisse(0.0, 1.2, bruit(h, 2.0, 1, 4))
    hauteur = 0.45 * grosses + 0.35 * grain - 1.3 * cavites - 0.25 * veines

    # Peu de contraste dans les grandes taches (sinon on voit la répétition),
    # plus de vie dans le grain fin.
    teinte = bruit(h, 2.0, 1, 6)
    taches = bruit(h, 1.2, 6, 80)
    alb = melange([0.95, 0.88, 0.76], [0.89, 0.86, 0.80], 0.35 * lisse(-1.2, 1.2, teinte))
    sable = bruit(h, 0.0, 150)                              # grain de sable, au pixel près
    mineraux = lisse(2.6, 3.4, bruit(h, 0.0, 200))          # petits points sombres
    alb *= (1 + 0.045 * taches + 0.035 * sable - 0.25 * mineraux)[..., None]
    alb = melange(alb, alb * [1.09, 1.07, 1.03], veines)
    alb *= (1 - 0.25 * cavites)[..., None]
    # Lichen gris-vert, très léger, de préférence dans les creux.
    creux = lisse(0.3, -1.2, flou(hauteur, 6))
    lichen = lisse(1.2, 2.1, bruit(h, 1.5, 4, 60)) * (0.4 + 0.6 * creux)
    alb = melange(alb, [0.70, 0.74, 0.58], 0.4 * lichen)
    # Quelques colonies de lichen clair, rondes.
    d1, _, num = cellules(h, 22)
    colonies = (h.random(22 * 22)[num] < 0.10) * lisse(0.22, 0.12, d1) * lisse(0.0, 1.0, taches + 1)
    alb = melange(alb, [0.90, 0.91, 0.84], 0.35 * colonies)

    rug = 0.87 + 0.03 * bruit(h, 1.0, 4) + 0.07 * cavites + 0.04 * lichen
    finir("pierre", alb, hauteur, np.clip(rug, 0.75, 0.97), 0.32)


def enduit():
    """Enduit à la chaux crème : traces de taloche, salissures, micro-fissures. 3 m."""
    h = hasard_pour("enduit")
    bosses = bruit(h, 2.0, 1.5)
    # Traces de taloche : des traits étirés, tordus en arcs par une forte déformation.
    traits = bruit(h, 1.3, 3, 120, ax=5.0)
    tx, ty = deformer(h, 40, 6)
    taloche = echantillonner(traits, tx, ty)
    lisses = lisse(0.2, 1.2, bruit(h, 2.0, 2, 8))       # zones plus lisses
    grain = bruit(h, 0.5, 80)
    # Micro-fissures : les frontières de cellules tordues (deux fois : une
    # grande déformation pour l'allure, une petite pour que le trait tremble).
    fx, fy = deformer(h, 14, 14)
    fx = fx + bruit(h, 1.5, 20, 90) * 2.5
    fy = fy + bruit(h, 1.5, 20, 90) * 2.5
    d1, d2, _ = cellules(h, 14, fx, fy)
    fissures = lisse(0.035, 0.0, d2 - d1) * lisse(0.9, 1.6, bruit(h, 1.8, 2, 20))
    d1, d2, _ = cellules(h, 40, fx, fy)
    fissures = np.maximum(fissures, 0.6 * lisse(0.03, 0.0, d2 - d1) * lisse(1.2, 1.9, bruit(h, 1.8, 2, 20)))
    hauteur = (0.6 * bosses + 0.35 * taloche * (1 - 0.6 * lisses)
               + 0.25 * grain * (1 - 0.7 * lisses) - 0.8 * fissures)

    alb = couleur([0.97, 0.93, 0.85])
    alb = melange(alb, [0.95, 0.92, 0.87], 0.5 * lisse(-1, 1, bruit(h, 2.0, 1, 5)))
    alb *= (1 + 0.035 * bruit(h, 1.4, 4, 60) + 0.025 * grain + 0.02 * taloche)[..., None]
    # Salissures : des coulures verticales et des plaques grises-brunes.
    coulures = lisse(0.6, 2.4, bruit(h, 1.6, 3, 60, ay=8))
    plaques = lisse(0.8, 2.2, bruit(h, 1.8, 3, 20))
    alb = melange(alb, [0.78, 0.74, 0.66], 0.2 * coulures + 0.2 * plaques)
    alb *= (1 - 0.3 * fissures)[..., None]

    rug = 0.91 - 0.10 * lisses + 0.02 * bruit(h, 1, 10) + 0.04 * fissures
    finir("enduit", alb, hauteur, np.clip(rug, 0.75, 0.97), 0.18)


def faire_bois(nom, taille_m):
    """Bois de charpente vieilli, fibres verticales, nœuds, fentes, grisé.
    Renvoie albédo, hauteur, rugosité (sans les écrire)."""
    h = hasard_pour(nom)
    echelle = taille_m / 1.5          # combien de « 1,5 m » dans l'image
    # Le fil du bois ondule doucement à gauche et à droite.
    ux = X + bruit(h, 2.2, 1, 5, ay=2.5) * 10
    # Les nœuds : le fil s'écarte autour.
    noeuds = []
    anneaux = []
    for _ in range(int(round(2 * echelle))):
        cx, cy = h.random(2) * N
        rayon = h.uniform(10, 24) / echelle
        dx = (X - cx + N / 2) % N - N / 2
        dy = (Y - cy + N / 2) % N - N / 2
        d = np.sqrt(dx ** 2 + (dy / 2.6) ** 2) / rayon
        ux = ux + np.sign(dx) * rayon * 1.6 * np.exp(-d ** 2 / 4)
        dn = np.sqrt(dx ** 2 + (dy / 1.3) ** 2) / rayon
        noeuds.append(lisse(1.0, 0.75, dn))
        # Les petits cernes du nœud lui-même, et un bord plus sombre.
        anneaux.append(lisse(1.25, 0.9, dn) * (0.5 + 0.5 * np.cos(dn * 18)))
    noeud = np.max(noeuds, axis=0) if noeuds else np.zeros((N, N))
    anneau = np.max(anneaux, axis=0) if anneaux else np.zeros((N, N))
    # Les cernes : des lignes dont l'écart varie (on « tord » la phase).
    nb = int(round(150 * echelle))
    phase = (ux * nb / N + bruit(h, 2.0, 1, 4, ay=1.5) * 2.5
             + bruit(h, 1.5, 4, 30, ay=3) * 0.7)
    p = phase % 1.0
    cernes = lisse(0.55, 0.9, p) * lisse(1.0, 0.92, p)
    # Les fibres : un bruit très étiré en hauteur, lu le long du fil.
    fibres = echantillonner(bruit(h, 0.8, 4, 400, ay=30), ux, Y)
    fibres_grosses = echantillonner(bruit(h, 1.2, 2, 60, ay=12), ux, Y)
    # Les fentes : quelques cernes qui s'ouvrent sur une longueur limitée.
    fente_ligne = np.exp(-((((phase / 7) % 1.0) - 0.5) / 0.05) ** 2)
    fentes = fente_ligne * lisse(0.8, 1.6, bruit(h, 1.6, 1, 30, ay=6))
    hauteur = (0.35 * fibres + 0.45 * fibres_grosses - 0.2 * cernes
               - 2.0 * fentes + 0.3 * bruit(h, 2.0, 1, 3) - 0.4 * noeud + 0.2 * anneau)

    gris = lisse(-1.0, 1.0, bruit(h, 1.8, 1, 6, ay=4) + 0.5)   # bois grisé par le temps
    alb = melange([0.90, 0.80, 0.66], [0.84, 0.82, 0.78], 0.4 + 0.3 * gris)
    alb *= (1 + 0.05 * fibres + 0.09 * fibres_grosses - 0.09 * cernes)[..., None]
    alb = melange(alb, [0.52, 0.42, 0.32], 0.4 * anneau + 0.6 * noeud)
    alb *= (1 - 0.75 * fentes)[..., None]
    rug = 0.86 + 0.03 * fibres_grosses + 0.04 * gris + 0.08 * fentes
    return alb, hauteur, np.clip(rug, 0.78, 0.97), h


def bois():
    """Le bois de charpente seul. 1,5 m."""
    alb, hauteur, rug, _ = faire_bois("bois", 1.5)
    finir("bois", alb, hauteur, rug, 0.2)


def bois_planche():
    """Des planches verticales d'environ 20 cm, avec leurs joints. 2 m."""
    alb, hauteur, rug, h = faire_bois("bois_planche", 2.0)
    largeur = N / 10                                    # 10 planches de 20 cm
    planche = np.floor(X[0] / largeur).astype(int) % 10
    a2, h2, r2 = alb.copy(), hauteur.copy(), rug.copy()
    for i in range(10):
        colonnes = planche == i
        dy, dx = h.integers(0, N, 2)
        teinte = 1 + h.uniform(-0.06, 0.06)
        a2[:, colonnes] = np.roll(alb, (dy, dx), (0, 1))[:, colonnes] * [teinte, teinte * h.uniform(0.98, 1.02), teinte]
        h2[:, colonnes] = np.roll(hauteur, (dy, dx), (0, 1))[:, colonnes] + h.uniform(-0.3, 0.3)
        r2[:, colonnes] = np.roll(rug, (dy, dx), (0, 1))[:, colonnes]
    # Distance au joint le plus proche (en pixels), un peu irrégulière.
    bord = X + bruit(h, 2.0, 1, 8, ay=3) * 0.8
    d = np.abs(((bord / largeur + 0.5) % 1.0) - 0.5) * largeur
    joint = lisse(3.5, 0.5, d)
    h2 = h2 - 3.0 * joint - 0.6 * lisse(7, 2, d)          # arêtes un peu arrondies
    a2 = a2 * (1 - 0.65 * joint)[..., None] * (1 - 0.08 * lisse(7, 2, d))[..., None]
    r2 = np.clip(r2 + 0.06 * joint, 0.78, 0.97)
    finir("bois_planche", a2, h2, r2, 0.2)


def tuile():
    """Surface de terre cuite : grain, petites taches sombres, mousse légère. 1 m."""
    h = hasard_pour("tuile")
    grain = bruit(h, 0.5, 60)
    ondule = bruit(h, 1.8, 1.5)
    pointes = lisse(2.2, 3.2, bruit(h, 0.2, 100, 350))
    hauteur = 0.5 * ondule + 0.35 * grain + 0.2 * bruit(h, 1.2, 8, 60) - 0.8 * pointes

    cuisson = bruit(h, 2.0, 1, 6)                       # la cuisson n'est jamais égale
    alb = melange([0.97, 0.89, 0.82], [0.94, 0.88, 0.84], 0.5 * lisse(-1, 1, cuisson))
    alb *= (1 + 0.05 * bruit(h, 1.2, 4, 60) + 0.035 * grain + 0.03 * bruit(h, 0.0, 150))[..., None]
    taches = lisse(1.8, 2.8, bruit(h, 0.6, 40, 200))   # petits points sombres (grains de fer)
    alb *= (1 - 0.35 * taches - 0.3 * pointes)[..., None]
    suie = lisse(1.0, 2.4, bruit(h, 1.8, 3, 20))
    alb = melange(alb, [0.66, 0.63, 0.60], 0.2 * suie)
    mousse = lisse(1.3, 2.2, bruit(h, 1.4, 4, 40)) * lisse(-0.5, 1.0, bruit(h, 0.5, 50))
    alb = melange(alb, [0.62, 0.68, 0.42], 0.55 * mousse)
    lichen = (h.random(30 * 30) < 0.07)[cellules(h, 30)[2]] * lisse(0.25, 0.12, cellules(h, 30)[0])
    alb = melange(alb, [0.95, 0.90, 0.62], 0.25 * lichen)

    rug = 0.86 + 0.03 * bruit(h, 1, 6) + 0.06 * mousse - 0.03 * suie
    hauteur = hauteur + 0.6 * mousse * bruit(h, 0.4, 80)
    finir("tuile", alb, hauteur, np.clip(rug, 0.75, 0.97), 0.22)


def ardoise():
    """Ardoise feuilletée : strates fines horizontales, éclats en marches. 1 m."""
    h = hasard_pour("ardoise")
    strates = bruit(h, 0.9, 6, 300, ax=25)             # traits très étirés en largeur
    # Les éclats : un bruit découpé en marches (chaque marche = un feuillet).
    q = (bruit(h, 1.7, 1.5, 20, ax=3) + 0.18 * bruit(h, 1.0, 8, 80, ax=3)) * 2.2
    marche = np.floor(q)
    reste = q - marche
    feuillets = marche + lisse(0.8, 1.0, reste)
    arete = np.exp(-((reste - 0.92) / 0.05) ** 2)         # bord frais d'un éclat
    hauteur = 0.5 * feuillets + 0.25 * strates + 0.12 * bruit(h, 0.5, 80)

    alb = melange([0.86, 0.88, 0.91], [0.85, 0.86, 0.86], 0.5 * lisse(-1, 1, bruit(h, 2.0, 1, 5)))
    alb *= (1 + 0.035 * strates + 0.03 * bruit(h, 1.3, 4, 50) + 0.03 * bruit(h, 0.0, 150)
            + 0.02 * np.sin(marche * 2.1))[..., None]
    alb *= (1 + 0.06 * arete)[..., None]
    rouille = lisse(1.5, 2.5, bruit(h, 1.6, 4, 40))
    alb = melange(alb, [0.86, 0.76, 0.62], 0.25 * rouille)
    rug = 0.62 + 0.05 * bruit(h, 1.5, 2, 20) + 0.1 * arete + 0.05 * rouille
    finir("ardoise", alb, hauteur, np.clip(rug, 0.55, 0.75), 0.2)


def pave():
    """Pierre de pavé usée et polie par les pas, un peu de terre dans les creux. 1 m."""
    h = hasard_pour("pave")
    forme = bruit(h, 2.2, 1.5)
    haut = lisse(-0.3, 1.2, forme)                       # les parties hautes, polies
    grain = bruit(h, 0.6, 60)
    pointes = lisse(2.2, 3.0, bruit(h, 0.3, 60, 250))
    hauteur = forme + 0.18 * grain * (1 - 0.7 * haut) - 0.5 * pointes + 0.1 * bruit(h, 1.3, 6, 40)

    alb = melange([0.90, 0.88, 0.84], [0.93, 0.89, 0.82], 0.5 * lisse(-1, 1, bruit(h, 2.0, 1, 5)))
    alb *= (1 + 0.045 * bruit(h, 1.3, 4, 60) + 0.035 * grain + 0.03 * bruit(h, 0.0, 150)
            + 0.04 * haut)[..., None]
    alb *= (1 - 0.3 * pointes)[..., None]
    # La terre se loge dans les petits creux (pas en grandes plaques, qui se
    # verraient se répéter).
    petits_creux = bruit(h, 1.4, 6, 60)
    terre = lisse(0.2, -2.0, petits_creux) * lisse(1.0, -1.0, forme)
    terre = terre * (0.5 + 0.5 * lisse(-1.5, 1.5, bruit(h, 0.5, 40)))   # bords pas nets
    terre = np.clip(terre + 0.8 * pointes, 0, 1)
    alb = melange(alb, [0.66, 0.57, 0.46], 0.45 * terre)
    hauteur = hauteur + 0.2 * petits_creux
    rug = 0.84 - 0.2 * haut + 0.08 * terre + 0.02 * bruit(h, 1, 8)
    finir("pave", alb, hauteur, np.clip(rug, 0.6, 0.93), 0.16)


def tracer_traits(nb, x0, y0, angle, longueur, largeur, courbure, z, pas=0.5):
    """Prépare des petits traits (brins, pailles) : renvoie, pour chaque point
    de chaque trait, sa position (en pixel, raccordée aux bords), son numéro
    de trait, sa position le long du trait (0 = pied, 1 = pointe) et sa hauteur."""
    etapes = int(np.ceil(longueur.max() / pas)) + 1
    t = np.linspace(0, 1, etapes)[None, :]
    a = angle[:, None] + courbure[:, None] * t
    px = x0[:, None] + longueur[:, None] * t * np.cos((angle[:, None] + a) / 2)
    py = y0[:, None] + longueur[:, None] * t * np.sin((angle[:, None] + a) / 2)
    tz = np.broadcast_to(t, px.shape)
    num = np.broadcast_to(np.arange(nb)[:, None], px.shape)
    # L'épaisseur : on décale chaque point de côté, d'une demi-largeur au plus.
    xs, ys, ns, ts = [], [], [], []
    for cote in (-0.5, 0.0, 0.5):
        ep = cote * largeur[:, None] * (1 - 0.6 * t)
        xs.append(px - np.sin(a) * ep)
        ys.append(py + np.cos(a) * ep)
        ns.append(num)
        ts.append(tz)
    xs = np.concatenate([v.ravel() for v in xs])
    ys = np.concatenate([v.ravel() for v in ys])
    ns = np.concatenate([v.ravel() for v in ns])
    ts = np.concatenate([v.ravel() for v in ts])
    ix = np.round(xs).astype(np.int64) % N
    iy = np.round(ys).astype(np.int64) % N
    hz = z[ns] * (0.55 + 0.45 * np.sin(np.pi * (0.2 + 0.65 * ts)))
    return iy * N + ix, ns, ts, hz


def poser(cle_tampon, index, ns, ts, hz):
    """Pose les points : en chaque pixel, c'est le point le plus haut qui gagne.
    On range tout dans un seul grand nombre « hauteur, position, numéro »,
    on trie, et la dernière écriture (la plus haute) reste."""
    cle = ((hz * 4000).astype(np.int64) << 28) | ((ts * 15).astype(np.int64) << 22) | ns
    ordre = np.argsort(cle, kind="stable")
    tampon = cle_tampon.ravel()
    garde = cle[ordre] > tampon[index[ordre]]
    tampon[index[ordre][garde]] = cle[ordre][garde]
    return tampon.reshape(N, N)


def lire_cle(cle):
    hz = (cle >> 28) / 4000.0
    ts = ((cle >> 22) & 15) / 15.0
    ns = cle & ((1 << 22) - 1)
    return hz, ts, ns


def terre():
    """Terre battue de rue : petits cailloux, traces, brins de paille. 4 m."""
    h = hasard_pour("terre")
    sol = 0.7 * bruit(h, 1.9, 1.5) + 0.3 * bruit(h, 1.0, 10, 200)
    # Traces : des sillons doux, étirés puis tordus.
    tx, ty = deformer(h, 60, 3)
    traces = echantillonner(bruit(h, 1.6, 3, 60, ax=4.0), tx, ty)
    hauteur = sol + 0.25 * traces + 0.2 * bruit(h, 0.4, 100)
    cailloux_hauteur = np.zeros((N, N))
    cailloux_teinte = np.zeros((N, N, 3))
    cailloux = np.zeros((N, N))
    for k, part, gros in ((70, 0.10, 1.0), (150, 0.18, 0.6), (300, 0.22, 0.35)):
        d1, _, num = cellules(h, k, desordre=0.8)
        garde = h.random(k * k) < part
        rayon = h.uniform(0.15, 0.38, k * k)
        r = d1 / rayon[num]
        dedans = garde[num] & (r < 1)
        bosse = np.where(dedans, np.sqrt(np.clip(1 - r ** 2, 0, 1)), 0) * gros
        teintes = melange([0.80, 0.76, 0.70], [0.95, 0.88, 0.74], h.random(k * k))[0] * h.uniform(0.75, 1.1, (k * k, 1))
        cailloux_teinte = np.where((bosse > cailloux_hauteur)[..., None], teintes[num], cailloux_teinte)
        cailloux_hauteur = np.maximum(cailloux_hauteur, bosse)
        cailloux = np.maximum(cailloux, dedans * 1.0)
    # Les cailloux sont à moitié enfoncés : on les mélange en douceur au sol.
    hauteur = hauteur + 2.2 * cailloux_hauteur

    alb = melange([0.93, 0.85, 0.72], [0.87, 0.81, 0.73], 0.5 * lisse(-1, 1, bruit(h, 2.0, 1, 6)))
    # Taches humides et poussière : nombreuses, petites, douces (pas une
    # grosse tache qu'on reconnaîtrait à chaque répétition).
    humide = 0.6 * lisse(0.9, 2.2, bruit(h, 1.6, 4, 30))
    poussiere = lisse(0.6, 1.9, bruit(h, 1.6, 4, 30))
    alb *= (1 + 0.05 * bruit(h, 1.2, 6, 80) + 0.04 * traces + 0.03 * bruit(h, 0.4, 100))[..., None]
    alb = melange(alb, alb * [0.75, 0.72, 0.70], humide)
    alb = melange(alb, [0.97, 0.93, 0.84], 0.4 * poussiere)
    ombre = lisse(0.0, 0.25, flou(cailloux_hauteur, 2.5) - cailloux_hauteur * 0.5)
    alb *= (1 - 0.15 * ombre * (1 - cailloux))[..., None]
    alb = np.where(cailloux[..., None] > 0, cailloux_teinte * (0.72 + 0.28 * np.sqrt(cailloux_hauteur[..., None])), alb)

    # Les brins de paille.
    nb = 700
    index, ns, ts, hz = tracer_traits(
        nb, h.random(nb) * N, h.random(nb) * N, h.random(nb) * 2 * np.pi,
        h.uniform(6, 22, nb), h.uniform(0.8, 1.6, nb), h.normal(0, 0.3, nb), h.uniform(0.5, 1.0, nb))
    cle = poser(np.zeros((N, N), np.int64), index, ns, ts, hz)
    paille = cle > 0
    pz, pt, pn = lire_cle(cle)
    teinte_paille = melange([0.98, 0.88, 0.58], [0.80, 0.70, 0.48], h.random(nb))
    alb = np.where(paille[..., None], teinte_paille[pn] * (0.85 + 0.15 * pz)[..., None], alb)
    hauteur = hauteur + 1.2 * paille * pz

    rug = 0.92 - 0.1 * cailloux - 0.06 * humide + 0.02 * bruit(h, 1, 8) - 0.08 * paille
    finir("terre", alb, hauteur, np.clip(rug, 0.75, 0.97), 0.3)


def herbe():
    """Prairie vue d'en haut : brins, trèfle, terre qui perce. 3 m."""
    h = hasard_pour("herbe")
    # Là où la terre perce, et là où pousse le trèfle : beaucoup de petites
    # zones éparpillées plutôt que quelques grosses (qu'on verrait se répéter).
    trous = lisse(1.5, 2.4, bruit(h, 1.5, 5, 40))
    trefle_zone = 0.7 * lisse(1.0, 2.0, bruit(h, 1.5, 4, 30)) + 0.04
    peigne = bruit(h, 2.0, 1, 4) * np.pi                 # l'herbe est « couchée » par zones
    nb = 110000
    x0 = h.random(nb) * N
    y0 = h.random(nb) * N
    ix0 = x0.astype(int) % N
    iy0 = y0.astype(int) % N
    vivant = h.random(nb) > trous[iy0, ix0] * 0.92
    x0, y0 = x0[vivant], y0[vivant]
    nb = len(x0)
    angle = peigne[y0.astype(int) % N, x0.astype(int) % N] + h.normal(0, 0.9, nb)
    index, ns, ts, hz = tracer_traits(
        nb, x0, y0, angle, h.uniform(7, 20, nb), h.uniform(1.2, 2.4, nb),
        h.normal(0, 0.6, nb), h.uniform(0.35, 1.0, nb))
    cle = poser(np.zeros((N, N), np.int64), index, ns, ts, hz)
    # Le trèfle : trois petites feuilles rondes, posées par-dessus.
    nt = 1800
    tx = h.random(nt * 3) * N
    ty = h.random(nt * 3) * N
    oui = h.random(nt * 3) < trefle_zone[ty.astype(int) % N, tx.astype(int) % N]
    tx, ty = tx[oui][:nt], ty[oui][:nt]
    nt = len(tx)
    rot = h.random(nt) * 2 * np.pi
    taille = h.uniform(3.0, 4.5, nt)
    ox, oy = np.mgrid[-6:7, -6:7]
    ox, oy = ox.ravel().astype(float), oy.ravel().astype(float)
    idx_t, ns_t, ts_t, hz_t = [], [], [], []
    for f in range(3):
        a = rot + f * 2 * np.pi / 3
        cx = tx + np.cos(a) * taille
        cy = ty + np.sin(a) * taille
        r = np.hypot(ox[None, :], oy[None, :]) / taille[:, None]
        dedans = r < 1
        px = (np.round(cx[:, None] + ox[None, :]).astype(np.int64) % N)
        py = (np.round(cy[:, None] + oy[None, :]).astype(np.int64) % N)
        idx_t.append((py * N + px)[dedans])
        ns_t.append(np.broadcast_to((nb + np.arange(nt))[:, None], r.shape)[dedans])
        ts_t.append(np.clip(r, 0, 1)[dedans])
        hz_t.append((0.9 + 0.1 * np.sqrt(np.clip(1 - r ** 2, 0, 1)))[dedans])
    cle = poser(cle, np.concatenate(idx_t), np.concatenate(ns_t), np.concatenate(ts_t) * 0.99,
                np.concatenate(hz_t))

    bz, bt, bn = lire_cle(cle)
    brin = cle > 0
    trefle = brin & (bn >= nb)
    # Le sol entre les brins : terre et herbe sèche.
    sol = melange([0.40, 0.32, 0.22], [0.52, 0.47, 0.32], lisse(-1, 1, bruit(h, 1.0, 10, 200)))
    sol *= (1 + 0.12 * bruit(h, 0.5, 60))[..., None]
    # Les couleurs des brins : plusieurs verts, et quelques brins secs.
    palette = np.array([[0.30, 0.50, 0.18], [0.40, 0.60, 0.22], [0.50, 0.62, 0.26],
                        [0.24, 0.42, 0.16], [0.34, 0.54, 0.24]])
    choix = h.integers(0, len(palette), nb)
    teintes = palette[choix] * h.uniform(0.85, 1.15, (nb, 1))
    sec = h.random(nb) < 0.07
    teintes[sec] = [0.68, 0.62, 0.38] * h.uniform(0.85, 1.1, (sec.sum(), 1))
    zone = lisse(-1.2, 1.2, bruit(h, 2.0, 1, 5))           # zones plus jaunes ou plus bleues
    teintes_trefle = melange([0.26, 0.48, 0.18], [0.34, 0.56, 0.22], h.random(nt)) * h.uniform(0.85, 1.1, (nt, 1))
    toutes = np.vstack([teintes, teintes_trefle])
    c = toutes[np.minimum(bn, len(toutes) - 1)]
    c = melange(c, c * [1.12, 1.02, 0.80], 0.5 * zone)
    pointe = c * (0.85 + 0.3 * bt)[..., None]                # pointe du brin plus claire
    lumiere_brin = (0.45 + 0.55 * bz)[..., None]             # le fond est dans l'ombre
    alb = np.where(brin[..., None], pointe * lumiere_brin, sol * 0.8)
    # La feuille de trèfle : plus claire au centre, bord plus sombre.
    feuille = c * (1.05 - 0.35 * bt ** 2)[..., None]
    alb = np.where(trefle[..., None], feuille, alb)
    # Un vert un peu moins vif (« doux ») : on le rapproche de son gris.
    alb = melange(alb, np.repeat(luminance(alb)[..., None], 3, -1), 0.18)
    hauteur = np.where(brin, bz, 0.05 * bruit(h, 1.0, 20))
    rug = np.where(brin, 0.74 + 0.06 * bt, 0.95)
    rug = np.where(trefle, 0.68, rug)
    finir("herbe", alb, flou(hauteur, 0.5), rug, 0.45, cible=0.5)


def tissu():
    """Toile de lin / laine, armure toile : un fil dessus, un fil dessous. 0,5 m."""
    h = hasard_pour("tissu")
    nf = 128                       # 128 fils dans chaque sens -> 8 pixels par fil
    pas = N / nf
    xw = X + bruit(h, 2.0, 1, 10) * 1.2
    yw = Y + bruit(h, 2.0, 1, 10) * 1.2
    i = np.floor(xw / pas).astype(int) % nf
    j = np.floor(yw / pas).astype(int) % nf
    a = (xw / pas) % 1.0
    b = (yw / pas) % 1.0
    # Chaque fil a son épaisseur, et des « bourres » (plus gros par endroits).
    bourre_chaine = bruit(h, 1.0, 2, 60, ay=4)         # varie lentement le long des fils verticaux
    bourre_trame = bruit(h, 1.0, 2, 60, ax=4)
    ep_chaine = np.clip(0.78 + h.uniform(-0.1, 0.1, nf)[i] + 0.07 * bourre_chaine, 0.5, 0.98)
    ep_trame = np.clip(0.78 + h.uniform(-0.1, 0.1, nf)[j] + 0.07 * bourre_trame, 0.5, 0.98)
    pc = np.sqrt(np.clip(1 - ((a - 0.5) / (ep_chaine / 2)) ** 2, 0, 1))
    pt = np.sqrt(np.clip(1 - ((b - 0.5) / (ep_trame / 2)) ** 2, 0, 1))
    dessus = (i + j) % 2 == 0                          # qui passe dessus ?
    # Un fil qui passe dessus fait une bosse ; il plonge aux croisements voisins.
    hc = pc * np.where(dessus, 0.7 + 0.3 * np.sin(np.pi * b), 0.45 - 0.2 * np.cos(np.pi * b) ** 2)
    ht = pt * np.where(~dessus, 0.7 + 0.3 * np.sin(np.pi * a), 0.45 - 0.2 * np.cos(np.pi * a) ** 2)
    poil_c = bruit(h, 0.4, 40, 500, ay=6)               # les fibres du fil vertical
    poil_t = bruit(h, 0.4, 40, 500, ax=6)
    hauteur = np.maximum(hc + 0.05 * poil_c, ht + 0.05 * poil_t)
    chaine_visible = hc >= ht

    t_chaine = 1 + h.normal(0, 0.035, nf)[i]
    t_trame = 1 + h.normal(0, 0.035, nf)[j]
    base = couleur([0.95, 0.92, 0.86])
    base = melange(base, [0.92, 0.90, 0.87], 0.4 * lisse(-1, 1, bruit(h, 2.0, 1, 4)))
    teinte = np.where(chaine_visible, t_chaine * (1 + 0.06 * poil_c), t_trame * (1 + 0.06 * poil_t) * 0.97)
    alb = base * teinte[..., None] * (0.55 + 0.45 * np.clip(hauteur, 0, 1))[..., None]
    alb *= (1 + 0.025 * bruit(h, 1.4, 3, 40))[..., None]
    rug = 0.93 + 0.04 * (1 - np.clip(hauteur, 0, 1))
    finir("tissu", alb, hauteur, np.clip(rug, 0.8, 0.98), 0.4)


def fer():
    """Fer forgé battu au marteau, un peu de rouille dans les creux. 1 m."""
    h = hasard_pour("fer")
    fx, fy = deformer(h, 6, 12)
    d_gros, _, _ = cellules(h, 16, fx, fy)
    d_fin, _, _ = cellules(h, 38, fx, fy)
    coups = 0.6 * d_gros ** 2 + 0.3 * d_fin ** 2       # chaque coup de marteau fait un creux rond
    grain = bruit(h, 0.6, 60)
    pointes = lisse(2.0, 3.0, bruit(h, 0.3, 60, 300))
    hauteur = coups * 4 + 0.08 * grain + 0.25 * bruit(h, 2.0, 1, 4) - 0.4 * pointes
    creux = lisse(0.0, -1.2, flou(hauteur - flou(hauteur, 20), 3) / (hauteur.std() + 1e-9) * 4)
    # La rouille : surtout dans les creux, en petites zones, jamais en aplat.
    zone = lisse(0.7, 2.0, bruit(h, 1.3, 4, 60))
    rouille = np.clip(zone * (0.3 + 0.7 * creux) * (0.6 + 0.4 * lisse(-1, 1, bruit(h, 0.3, 60)))
                      + 0.7 * pointes, 0, 1)

    alb = melange([0.80, 0.80, 0.82], [0.76, 0.75, 0.74], 0.5 * lisse(-1, 1, bruit(h, 1.8, 1, 6)))
    alb *= (1 + 0.06 * bruit(h, 1.0, 6, 80) + 0.035 * grain + 0.05 * (d_gros - 0.4))[..., None]
    teinte_rouille = melange([0.62, 0.42, 0.30], [0.80, 0.55, 0.36], lisse(-1.2, 1.2, bruit(h, 0.6, 30)))
    alb = melange(alb, teinte_rouille, 0.7 * rouille)
    rug = 0.5 + 0.08 * bruit(h, 1.2, 3, 40) + 0.3 * rouille + 0.05 * creux
    finir("fer", alb, hauteur + 0.3 * rouille * bruit(h, 0.4, 80), np.clip(rug, 0.45, 0.82), 0.22)


def eau():
    """Les vaguelettes de l'eau : plusieurs tailles de rides superposées."""
    h = hasard_pour("eau")
    # Des trains de petites vagues, chacun dans sa direction. Pour qu'ils se
    # raccordent sur les bords, chaque vague fait un nombre entier de tours
    # dans l'image, en largeur comme en hauteur.
    hauteur = np.zeros((N, N))
    tordu_x, tordu_y = deformer(h, 10, 5)                   # les vagues ne sont pas droites
    for _ in range(150):
        taille = h.uniform(7, 40)
        angle = h.uniform(0, 2 * np.pi)
        kx = int(round(taille * np.cos(angle)))
        ky = int(round(taille * np.sin(angle)))
        if kx == 0 and ky == 0:
            continue
        k = np.hypot(kx, ky)
        onde = np.sin(2 * np.pi * (kx * tordu_x + ky * tordu_y) / N + h.uniform(0, 2 * np.pi))
        # Les crêtes un peu plus pointues que les creux, comme de vraies vagues.
        hauteur += k ** -1.7 * h.uniform(0.5, 1.0) * (onde - 0.25 * onde ** 2)
    # On mélange ces vagues à une houle douce (du bruit aux grosses taches,
    # qui casse l'impression de motif régulier).
    houle = echantillonner(bruit(h, 3.0, 3, 50, ax=1.2), tordu_x, tordu_y)
    hauteur = 0.35 * hauteur / hauteur.std() + houle
    n = normales(flou(hauteur, 2.0), 0.1)
    ecrire_png(os.path.join(DOSSIER, "eau_normal.png"), en_octets(n * 0.5 + 0.5))
    if CONTROLE:
        planche_de_controle("eau", couleur([0.6, 0.7, 0.75]), n)


# --- Les arbres et les chevaux -------------------------------------------------

def cellules_etirees(hasard, kx, ky, x, y, desordre=0.9, etirement=1.0):
    """Comme cellules(), mais avec kx cases en largeur et ky en hauteur (des
    cellules allongées). Les distances sont rendues en pixels ; `etirement`
    compte les distances verticales pour moins (les cellules s'allongent encore)."""
    px = hasard.random((ky, kx)) * desordre + (1 - desordre) / 2
    py = hasard.random((ky, kx)) * desordre + (1 - desordre) / 2
    lx, ly = N / kx, N / ky                   # la taille d'une case, en pixels
    u, v = x / lx, y / ly
    ci = np.floor(u).astype(np.int64)
    cj = np.floor(v).astype(np.int64)
    d1 = np.full(u.shape, 1e9)
    d2 = np.full(u.shape, 1e9)
    num = np.zeros(u.shape, np.int64)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            cx, cy = ci + di, cj + dj
            ix, iy = cx % kx, cy % ky
            d = np.hypot((u - (cx + px[iy, ix])) * lx, (v - (cy + py[iy, ix])) * ly / etirement)
            plus_pres = d < d1
            d2 = np.where(plus_pres, d1, np.minimum(d2, d))
            num = np.where(plus_pres, iy * kx + ix, num)
            d1 = np.where(plus_pres, d, d1)
    return d1, d2, num


def ecorce():
    """L'écorce d'un vieil arbre feuillu : des plaques allongées de haut en
    bas, séparées par des crevasses profondes, un peu de lichen. 1 m."""
    h = hasard_pour("ecorce")
    tx, ty = deformer(h, 10, 6)
    d1, d2, num = cellules_etirees(h, 13, 4, tx, ty, etirement=3.5)
    bord = d2 - d1                                           # 0 sur une crevasse
    crevasse = lisse(7.0, 1.0, bord + 2.5 * bruit(h, 1.5, 4, 60, ay=4))
    plaque = lisse(0.0, 22.0, bord)                         # les plaques sont bombées
    hasard_plaque = h.random(13 * 4)[num]
    stries = bruit(h, 1.0, 6, 300, ay=10)                    # fines fibres verticales
    grain = bruit(h, 0.7, 40, 400)
    hauteur = (1.2 * plaque - 2.2 * crevasse + 0.35 * stries + 0.12 * grain
               + 0.25 * hasard_plaque + 0.2 * bruit(h, 2.0, 1, 5))
    lichen = lisse(1.2, 2.1, bruit(h, 1.4, 3, 50)) * plaque * lisse(0.0, 1.0, hasard_plaque + 0.3)
    alb = melange([0.36, 0.31, 0.26], [0.47, 0.43, 0.38], 0.5 + 0.5 * lisse(-1, 1, stries + hasard_plaque))
    alb *= (1 + 0.10 * plaque + 0.05 * grain)[..., None]
    alb = melange(alb, [0.12, 0.095, 0.075], 0.85 * crevasse)
    alb = melange(alb, [0.52, 0.55, 0.40], 0.55 * lichen)
    rug = 0.9 + 0.05 * crevasse - 0.04 * lichen
    finir("ecorce", alb, hauteur, np.clip(rug, 0.8, 0.98), 0.55, cible=0.30)


def remplir_le_vide(rvb, alpha, rayon=6.0):
    """Sous les pixels transparents, on étale la couleur des pixels voisins :
    sinon, de loin (quand l'image est réduite), un liseré sombre apparaît
    autour des feuilles et des crins."""
    poids = flou(alpha, rayon) + 1e-6
    autour = np.stack([flou(rvb[..., k] * alpha, rayon) for k in range(3)], -1) / poids[..., None]
    moyenne = (rvb * alpha[..., None]).sum((0, 1)) / (alpha.sum() + 1e-6)
    autour = np.where((poids > 0.02)[..., None], autour, moyenne)
    return np.where((alpha > 0.5)[..., None], rvb, autour)


def poser_feuille(rvb, alpha, base, angle, longueur, largeur, teinte, hasard):
    """Dessine une feuille (ovale, pointue, avec sa nervure) dans l'image."""
    ax, ay = np.cos(angle), np.sin(angle)
    r = int(longueur + 3)
    x0, y0 = int(base[0]) - r, int(base[1]) - r
    x1, y1 = x0 + 2 * r + 1, y0 + 2 * r + 1
    if x0 < 0 or y0 < 0 or x1 > N or y1 > N:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float64)
    dx, dy = xx - base[0], yy - base[1]
    s = (dx * ax + dy * ay) / longueur                         # 0 à la base, 1 à la pointe
    t = -dx * ay + dy * ax                                     # en travers, en pixels
    profil = largeur * 1.9 * np.sqrt(np.clip(s, 0, 1)) * np.clip(1 - s, 0, 1) ** 0.8
    bord = profil - np.abs(t)
    couvre = np.clip(bord + 0.5, 0, 1) * (s > 0) * (s < 1)
    # La lumière : une moitié de la feuille plus claire (elle est pliée sur
    # sa nervure), le bord plus sombre, la nervure et les veines plus claires.
    moitie = np.where(t > 0, 1.08, 0.88)
    veines = np.clip(1 - np.abs(((s * 7 + np.abs(t) / largeur * 2.5) % 1.0) - 0.5) * 8, 0, 1) * 0.06
    nervure = np.clip(1.2 - np.abs(t), 0, 1) * (s < 0.92)
    ombre_bord = np.clip(bord / (largeur * 0.5 + 1e-6), 0, 1)
    eclat = moitie * (0.78 + 0.22 * ombre_bord) * (1 + veines) * (0.92 + 0.16 * s)
    couleur = np.asarray(teinte)[None, None, :] * eclat[..., None]
    couleur = melange(couleur, np.asarray(teinte) * 1.35 + 0.05, 0.6 * nervure)
    zone_rvb = rvb[y0:y1, x0:x1]
    zone_a = alpha[y0:y1, x0:x1]
    zone_rvb[:] = zone_rvb * (1 - couvre[..., None]) + couleur * couvre[..., None]
    zone_a[:] = np.maximum(zone_a, couvre)


def poser_trait(rvb, alpha, a, b, epaisseur, teinte):
    """Un trait (une brindille) de a à b."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    x0, y0 = (np.minimum(a, b) - epaisseur - 2).astype(int)
    x1, y1 = (np.maximum(a, b) + epaisseur + 3).astype(int)
    x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, N), min(y1, N)
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float64)
    ab = b - a
    k = np.clip(((xx - a[0]) * ab[0] + (yy - a[1]) * ab[1]) / (ab @ ab + 1e-9), 0, 1)
    d = np.hypot(xx - a[0] - k * ab[0], yy - a[1] - k * ab[1])
    couvre = np.clip(epaisseur / 2 + 0.5 - d, 0, 1)
    zone_rvb = rvb[y0:y1, x0:x1]
    zone_a = alpha[y0:y1, x0:x1]
    zone_rvb[:] = zone_rvb * (1 - couvre[..., None]) + np.asarray(teinte) * couvre[..., None]
    zone_a[:] = np.maximum(zone_a, couvre)


def feuilles():
    """Quatre rameaux feuillus, un par quart de l'image (512 × 512 pixels,
    environ 70 cm). Le rameau part du milieu du bas de son quart."""
    h = hasard_pour("feuilles")
    rvb = np.zeros((N, N, 3))
    alpha = np.zeros((N, N))
    verts = np.array([[0.20, 0.34, 0.09], [0.25, 0.39, 0.10], [0.17, 0.29, 0.08],
                      [0.29, 0.40, 0.12], [0.22, 0.36, 0.13]])
    q = N // 2
    for quart in range(4):
        ox, oy = (quart % 2) * q, (quart // 2) * q
        # Une tige principale qui monte en se courbant, et quatre ou cinq rameaux.
        tiges = []
        depart = np.array([ox + q / 2 + h.uniform(-20, 20), oy + q - 6.0])
        courbe = h.uniform(-0.35, 0.35)
        points = [depart]
        for k in range(1, 9):
            angle = -np.pi / 2 + courbe * k / 8 + h.normal(0, 0.06)
            points.append(points[-1] + np.array([np.cos(angle), np.sin(angle)]) * 52)
        tiges.append((points, 5.0))
        for k in range(2, 8):
            racine = points[k]
            cote = 1 if k % 2 else -1
            longueur = h.uniform(0.6, 1.0) * (210 - 18 * k)
            angle = -np.pi / 2 + cote * h.uniform(0.6, 1.1)
            sous = [racine]
            for j in range(1, 5):
                angle += cote * 0.08 + h.normal(0, 0.05)
                sous.append(sous[-1] + np.array([np.cos(angle), np.sin(angle)]) * longueur / 4)
            tiges.append((sous, 2.6))
        for pts, epaisseur in tiges:
            for a, b in zip(pts, pts[1:]):
                poser_trait(rvb, alpha, a, b, epaisseur, [0.20, 0.15, 0.10])
        # Les feuilles, de part et d'autre de chaque tige, de la base au bout.
        for pts, epaisseur in tiges:
            for i in range(1, len(pts)):
                for cote in (1, -1):
                    for _ in range(2 if epaisseur > 3 else 1):
                        k = h.uniform(0.0, 1.0)
                        base = pts[i - 1] + (pts[i] - pts[i - 1]) * k
                        dirige = np.arctan2(*(pts[i] - pts[i - 1])[::-1])
                        angle = dirige + cote * h.uniform(0.5, 1.2)
                        longueur = h.uniform(38, 62)
                        teinte = verts[h.integers(0, len(verts))] * h.uniform(0.85, 1.15)
                        if h.random() < 0.06:
                            teinte = np.array([0.45, 0.42, 0.12]) * h.uniform(0.8, 1.1)
                        queue = base + np.array([np.cos(angle), np.sin(angle)]) * 7
                        poser_trait(rvb, alpha, base, queue, 1.6, [0.22, 0.25, 0.10])
                        poser_feuille(rvb, alpha, queue, angle, longueur, longueur * 0.27, teinte, h)
            # Une feuille au bout de la tige.
            fin = pts[-1]
            dirige = np.arctan2(*(pts[-1] - pts[-2])[::-1])
            poser_feuille(rvb, alpha, fin, dirige, 52, 14, verts[0] * 1.05, h)
    rvb = remplir_le_vide(rvb, alpha)
    image = np.concatenate([rvb, alpha[..., None]], -1)
    ecrire_png(os.path.join(DOSSIER, "feuilles.png"), en_octets(image))
    print("  feuilles      couverture %.2f" % alpha.mean())


def crins():
    """Des crins de cheval, du haut (la racine, v = 0) vers le bas (la pointe).
    Gris clair : le jeu les teinte de la couleur des crins de chaque cheval.
    Les crins s'arrêtent à des longueurs différentes : la mèche s'effile."""
    h = hasard_pour("crins")
    rvb = np.full((N, N, 3), 0.7)
    alpha = np.zeros((N, N))
    lignes = np.arange(N, dtype=np.float64)
    for _ in range(900):
        x0 = h.uniform(0, N)
        longueur = N * h.uniform(0.45, 1.0) ** 0.6
        largeur = h.uniform(1.6, 3.4)
        eclat = h.uniform(0.55, 1.0)
        onde = h.uniform(3, 14) * np.sin(2 * np.pi * (lignes / N * h.uniform(0.6, 1.8)) + h.uniform(0, 6.3))
        derive = h.normal(0, 18) * (lignes / N) ** 2
        xc = x0 + onde + derive
        v = lignes / longueur
        epais = largeur * np.clip(1.0 - v ** 3, 0, 1)        # le crin s'affine au bout
        for dx in range(-3, 4):
            colonne = np.floor(xc).astype(np.int64) + dx
            couvre = np.clip(epais / 2 + 0.5 - np.abs(colonne + 0.5 - xc), 0, 1) * (v < 1)
            colonne %= N                                     # l'image se raccorde à gauche et à droite
            ancien = alpha[lignes.astype(np.int64), colonne]
            alpha[lignes.astype(np.int64), colonne] = 1 - (1 - ancien) * (1 - couvre)
            vieux = rvb[lignes.astype(np.int64), colonne]
            rvb[lignes.astype(np.int64), colonne] = vieux * (1 - couvre[:, None]) + eclat * couvre[:, None]
    rvb = remplir_le_vide(rvb, alpha, 3.0)
    image = np.concatenate([rvb, alpha[..., None]], -1)
    ecrire_png(os.path.join(DOSSIER, "crins.png"), en_octets(image))
    print("  crins         couverture %.2f" % alpha.mean())


# --- On fabrique tout --------------------------------------------------------

os.makedirs(DOSSIER, exist_ok=True)
for fabrique in (pierre, enduit, bois, bois_planche, tuile, ardoise, pave, terre, herbe, tissu, fer, eau,
                 ecorce, feuilles, crins):
    if SEULEMENT and fabrique.__name__ not in SEULEMENT[0]:
        continue
    print("Fabrication :", fabrique.__name__)
    fabrique()
print("Fini.")
