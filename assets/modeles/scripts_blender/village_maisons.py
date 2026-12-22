# village_maisons.py : les maisons à colombages du village d'accueil.
#
# Une maison se construit comme une vraie : un rez-de-chaussée de moellons, un
# ou deux étages en pans de bois qui avancent sur la rue (l'« encorbellement »),
# un toit de tuiles ou d'ardoises posé pièce par pièce. Tout est en
# coordonnées GODOT (voir `village_outils.py`). Un mur se construit dans son
# repère : x le long du mur, y en haut, et il regarde vers +z.

import math
import random

from mathutils import Vector

import village_outils as o
from village_outils import kit

LUMIERES = ("A", "B", "B")     # Une fenêtre sur trois est éclairée de l'intérieur.


def bois(centre, taille, **options):
    """Une grosse pièce de charpente, équarrie à la hache."""
    kit.boite(centre, taille, "BoisSombre", biseau=0.022, jeu=0.012, petite=False, **options)


def pan_de_colombage(L, y0, y1, ouvertures=(), enduit="Enduit", motif="croix"):
    """Un mur en pans de bois. `motif` : ce qui remplit les cases du bas,
    « croix » (croix de Saint-André), « epi » (pièces penchées en miroir),
    « serre » (poteaux serrés) ou « simple »."""
    kit.pan_de_pierre(L, y0, y1, ouvertures, enduit, e=0.3, saillies=False)
    h = y1 - y0
    bois((0, y0 + 0.1, 0.02), (L + 0.12, 0.22, 0.17))
    bois((0, y1 - 0.09, 0.02), (L + 0.12, 0.2, 0.17))
    poteaux = {-L / 2 + 0.09, L / 2 - 0.09}
    for x, _, l, _ in ouvertures:
        poteaux |= {x - l / 2 - 0.13, x + l / 2 + 0.13}
    poteaux = sorted(p for p in poteaux if abs(p) <= L / 2)
    propres = [poteaux[0]]
    for p in poteaux[1:]:
        if p - propres[-1] > 0.24:
            propres.append(p)
    pas = 0.62 if motif == "serre" else 1.25
    tous = []
    for a, c in zip(propres, propres[1:]):
        tous.append(a)
        if any(a < x < c for x, _, _, _ in ouvertures):
            continue
        n = max(1, round((c - a) / pas))
        tous += [a + (c - a) * i / n for i in range(1, n)]
    tous.append(propres[-1])
    lisse = y0 + h * 0.4
    for i, x in enumerate(tous):
        gros = 0.2 if i in (0, len(tous) - 1) else random.uniform(0.13, 0.17)
        bois((x, (y0 + y1) / 2, 0.015), (gros, h - 0.3, 0.15), rz=random.uniform(-0.5, 0.5))
    for i, (a, c) in enumerate(zip(tous, tous[1:])):
        dedans = [f for f in ouvertures if a < f[0] < c]
        haut_case = dedans[0][1] - 0.2 if dedans else lisse
        if motif != "serre" or dedans:
            if not dedans:
                bois(((a + c) / 2, lisse, 0.01), (c - a - 0.1, 0.14, 0.13))
        elif not dedans:
            continue
        bas = y0 + 0.2
        if haut_case - bas < 0.35 or c - a < 0.35:
            continue
        g, d = a + 0.08, c - 0.08
        if motif == "croix" or (dedans and motif != "simple"):
            kit.poutre((g, bas, 0.0), (d, haut_case, 0.0), 0.11, 0.1, petite=False, haut=(0, 0, 1))
            kit.poutre((d, bas, -0.005), (g, haut_case, -0.005), 0.11, 0.1, petite=False, haut=(0, 0, 1))
        elif motif == "epi":
            s = i % 2
            kit.poutre((g if s else d, bas, 0.0), (d if s else g, haut_case, 0.0), 0.12, 0.1, petite=False, haut=(0, 0, 1))
        # Les grandes écharpes des coins, au-dessus de la lisse.
        if not dedans and i in (0, len(tous) - 2):
            vers = i == 0
            kit.poutre((g if vers else d, lisse + 0.07, 0.0), (d if vers else g, y1 - 0.2, 0.0), 0.13, 0.1, petite=False,
                       haut=(0, 0, 1))


def pignon(L, y0, H, enduit="Enduit", fenetre_haute=None, planches=False):
    """Le triangle sous le toit, vu de face (repère de mur)."""
    if planches:
        kit.pignon(L, y0, H, fenetre_haute)
        return
    demi = L / 2
    kit.piece([(-demi, y0, 0), (demi, y0, 0), (0, y0 + H, 0), (-demi, y0, -0.2), (demi, y0, -0.2), (0, y0 + H, -0.2)],
              [(0, 1, 2), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], enduit, (0, 1, 0), petite=False, teinte=0.5)
    bois((0, y0 + 0.1, 0.02), (L + 0.1, 0.22, 0.17))
    for y in (y0 + H * 0.4, y0 + H * 0.72):
        l = L * (1 - (y - y0) / H)
        if l > 0.6:
            bois((0, y, 0.015), (l, 0.15, 0.13))
    for s in (-1, 1):
        kit.poutre((s * (demi - 0.05), y0 + 0.1, 0.01), (0, y0 + H - 0.08, 0.01), 0.2, 0.13, petite=False, haut=(0, 0, 1))
        for k, incline in ((0.3, 0.06), (0.62, 0.05)):
            x = s * demi * k
            haut = y0 + H * (0.4 if k > 0.5 else 0.4)
            if (1 - k) * H > 0.5:
                bois((x, (y0 + 0.2 + min(haut, y0 + (1 - k) * H - 0.1)) / 2, 0.01),
                     (0.13, min(haut, y0 + (1 - k) * H - 0.1) - y0 - 0.2, 0.12))
        if H > 2.2:
            kit.poutre((s * demi * 0.32, y0 + H * 0.42, 0.0), (s * 0.1, y0 + H * 0.7, 0.0), 0.12, 0.1, petite=False,
                       haut=(0, 0, 1))
    if fenetre_haute and H > 1.9:
        with kit.cadre(0, 0, 0.27):
            kit.fenetre(0, y0 + H * 0.12, 0.7, min(0.85, H * 0.27), fenetre_haute, pierre=False)
    else:
        bois((0, y0 + H / 2, 0.01), (0.15, H - 0.3, 0.13))


def porte_cintree(x, l, h):
    """Une porte sous un arc de pierres taillées. L'ouverture du mur monte à
    h + l / 2."""
    n = max(4, round(l / 0.18))
    for i in range(n):
        dx = -l / 2 + l * (i + 0.5) / n
        haut = h + math.sqrt(max(0.0, (l / 2) ** 2 - dx * dx))
        kit.boite((x + dx, haut / 2, -0.2 + random.uniform(-0.006, 0.006)), (l / n - 0.007, haut, 0.07), "Bois", fil=(0, 1, 0),
                  abri=0.9, petite=False)
    for k in (0.2, 0.75):
        kit.boite((x, h * k, -0.155), (l * 0.96, 0.09, 0.02), "Fer", abri=1.0, petite=False)
        for i in range(6):
            kit.boite((x - l * 0.42 + l * 0.84 * i / 5, h * k, -0.14), (0.035, 0.035, 0.03), "Fer", abri=1.0)
    kit.cylindre((x + l * 0.34, h * 0.5, -0.14), (x + l * 0.34, h * 0.5, -0.1), 0.075, 0.075, "Fer", cotes=10, abri=1.0)
    arc(x, h, l / 2, 0.32, -0.36, 0.07)
    y = 0.0
    while y < h - 0.05:
        haut = min(random.uniform(0.3, 0.42), h - y)
        for s in (-1, 1):
            long = random.uniform(0.26, 0.4)
            kit.boite((x + s * (l / 2 + long / 2), y + haut / 2, -0.14), (long, haut - 0.012, 0.42), "PierreTaille", biseau=0.025,
                      jeu=0.008, petite=False)
        y += haut
    kit.boite((x, 0.06, 0.28), (l + 0.6, 0.16, 0.66), "PierreTaille", biseau=0.03, jeu=0.02, petite=False)


def arc(x, y, rayon, epais, z0, z1, matiere="PierreTaille", n=None, depart=0.0, fin=math.pi):
    """Un arc de claveaux (plan x-y), de la profondeur z0 à z1."""
    n = n or max(7, int((fin - depart) * (rayon + epais / 2) / 0.3) | 1)
    for i in range(n):
        a0, a1 = depart + (fin - depart) * i / n + 0.006 / rayon, depart + (fin - depart) * (i + 1) / n - 0.006 / rayon
        clef = i == n // 2
        r1 = rayon + epais * (1.22 if clef else random.uniform(0.94, 1.05))
        avance = z1 + (0.035 if clef else random.uniform(-0.012, 0.012))
        coins = [(rayon, a0), (r1, a0), (r1, a1), (rayon, a1)]
        kit.hexa([(x + r * math.cos(a), y + r * math.sin(a), z) for z in (z0, avance) for r, a in coins], matiere, (0, 1, 0),
                 petite=False)


def jardiniere(x, y, l):
    """Un bac de fleurs sous une fenêtre."""
    kit.boite((x, y - 0.17, 0.26), (l + 0.1, 0.2, 0.24), "Bois", petite=False, biseau=0.01)
    for s in (-1, 1):
        kit.poutre((x + s * l * 0.35, y - 0.42, 0.03), (x + s * l * 0.35, y - 0.26, 0.28), 0.04, 0.04, "Fer")
    o.massif(x, y - 0.1, 0.27, l, 0.2, h=0.3, fleurs=0.75, densite=60)


def lucarne(x, haut, H, P, pente, matiere, enduit, sorte, cz=0.0, l=1.15, sens=1):
    """Une fenêtre debout dans le toit, avec son petit toit à elle."""
    a = math.tan(math.radians(pente))
    d = P * 0.37
    base = haut + H - d * a
    h = 1.12
    with kit.cadre(x, 0, cz, ry=0 if sens > 0 else 180):
        with kit.cadre(0, base, d):
            kit.boite((0, h / 2 - 0.2, -0.75), (l, h + 0.4, 1.4), enduit, petite=False, teinte=0.5)
            for s in (-1, 1):
                bois((s * (l / 2 - 0.02), h / 2 - 0.1, 0.0), (0.16, h + 0.2, 0.16))
            bois((0, 0.0, 0.03), (l + 0.24, 0.16, 0.22))
            with kit.cadre(0, 0, 0.27):
                kit.fenetre(0, 0.14, l - 0.42, h - 0.42, sorte, pierre=False)
            petit = (l / 2) * math.tan(math.radians(50))
            kit.piece([(-l / 2, h, 0), (l / 2, h, 0), (0, h + petit, 0), (-l / 2, h, -0.1), (l / 2, h, -0.1), (0, h + petit, -0.1)],
                      [(0, 1, 2), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], "Bois", (0, 1, 0), petite=False)
            fond = min(d - 0.1, (h + petit) / a + 0.25)
            with kit.cadre(0, 0, -fond / 2 + 0.12, ry=90):
                o.toit(fond + 0.2, l + 0.1, h, 50, bout=0.08, debord=0.2, fleche=0.0, matiere=matiere, coyau=0.05)


def console(x, y, avance):
    """Une console sculptée sous un encorbellement."""
    kit.hexa([(x - 0.08, y - 0.62, -0.02), (x + 0.08, y - 0.62, -0.02), (x + 0.08, y - 0.55, 0.1), (x - 0.08, y - 0.55, 0.1),
              (x - 0.08, y - 0.02, -0.02), (x + 0.08, y - 0.02, -0.02), (x + 0.08, y - 0.02, avance + 0.04),
              (x - 0.08, y - 0.02, avance + 0.04)], "BoisSombre", (0, 1, 0), petite=False, abri=0.7)


def maison(x, z, rue, L=7.0, P=6.0, etages=1, y=0.0, faite="long", pente=50.0, toit="Tuile", enduit="Enduit",
           volets="VoletBleu", motif="croix", porte_x=None, cintre=False, avancee=0.35, H0=2.75, HE=2.55, lucarnes=1,
           cheminee=True, fleuri=0.4, lierre_sur=(), boutique=None, planches=False, fleche=0.14, solide_haut=None,
           cotes=(True, True)):
    """(x, z) : le milieu du pied de la façade ; `rue` : vers où elle regarde
    (0 sud, 90 est, 180 nord, -90 ouest). `boutique` : la couleur de l'auvent
    si le rez-de-chaussée est un étal ouvert. `lierre_sur` : les murs où le
    lierre grimpe (0 façade, 1 droite, 2 arrière, 3 gauche)."""
    with kit.cadre(x, y, z, ry=rue):
        if porte_x is None:
            porte_x = random.choice((-1, 1)) * (L / 2 - 1.35)
        sac = []

        def sorte():
            if not sac:
                sac.extend(LUMIERES)
                random.shuffle(sac)
            return sac.pop()

        def rangee(largeur, bas, h, eviter=(), serre=2.2):
            n = max(1, int((largeur - 0.9) / serre))
            trous = []
            for i in range(n):
                fx = -largeur / 2 + largeur * (i + 0.5) / n + random.uniform(-0.1, 0.1)
                if all(abs(fx - ex) > el for ex, el in eviter):
                    trous.append((fx, bas, random.choice((0.8, 0.9, 1.05)), h))
            return trous

        haut = H0 + etages * HE
        lp, hp = (1.25, 1.75) if cintre else (1.1, 2.1)
        av = avancee if etages else 0.0
        murs = ((0, L, 0, 0), (90, P, L / 2, -P / 2), (180, L, 0, -P), (-90, P, -L / 2, -P / 2))
        for cote, (angle, largeur, dx, dz) in enumerate(murs):
            with kit.cadre(dx, 0, dz, ry=angle), o.sans_dos():
                portes = []
                if cote == 0:
                    trous = [] if boutique else rangee(L, 1.0, 1.05, eviter=[(porte_x, 1.4)])
                    portes = [(porte_x, -0.3, lp, hp + 0.3 + (lp / 2 if cintre else 0.0))]
                    if boutique:
                        bx, bl = -porte_x * 0.42, L - 3.1
                        portes.append((bx, 0.95, bl, 1.35))
                    kit.pan_de_pierre(largeur, -0.3, H0, trous + portes)
                    (porte_cintree if cintre else kit.porte)(porte_x, lp, hp)
                    if boutique:
                        etal(bx, bl, boutique)
                else:
                    trous = rangee(largeur, 1.1, 0.95, serre=3.2) if (cote in (1, 3) and cotes[cote // 2]) else []
                    kit.pan_de_pierre(largeur, -0.3, H0, trous, saillies=cote != 2)
                for fx, fy, fl, fh in trous:
                    kit.fenetre(fx, fy, fl, fh, sorte(), volets=False)
                    if cote == 0:
                        volet(fx, fy, fl, fh, volets)
                        if random.random() < fleuri:
                            jardiniere(fx, fy, fl)
                if cote in (0, 2):
                    for sens in (-1, 1):
                        kit.chainage(sens * largeur / 2, 0.0, H0, sens)
                kit.boite((0, 0.1, 0.05), (largeur + 0.1, 0.46, 0.15), "PierreTaille", biseau=0.04, petite=False)
                if cote in lierre_sur:
                    o.lierre(-largeur / 2, largeur * random.uniform(0.0, 0.3), 0.1, H0 + (HE * 0.9 if etages else 0.6),
                             trous=trous + portes, z=0.1 + (0.0 if cote else av * 0.0))
        for e in range(etages):
            y0 = H0 + e * HE
            ae = av + 0.12 * e
            for cote, (angle, largeur, dx, dz) in enumerate(((0, L, 0, ae), (90, P + ae, L / 2, (ae - P) / 2), (180, L, 0, -P),
                                                            (-90, P + ae, -L / 2, (ae - P) / 2))):
                with kit.cadre(dx, 0, dz, ry=angle), o.sans_dos():
                    if cote == 0:
                        trous = rangee(largeur, y0 + 0.85, 1.15, serre=1.95)
                    else:
                        trous = rangee(largeur, y0 + 0.85, 1.05, serre=3.0) if (cote in (1, 3) and cotes[cote // 2]) else []
                    pan_de_colombage(largeur, y0, y0 + HE, trous, enduit, motif)
                    for fx, fy, fl, fh in trous:
                        with kit.cadre(0, 0, 0.09):
                            kit.fenetre(fx, fy, fl, fh, sorte(), pierre=False)
                            if cote == 0:
                                if random.random() < 0.8:
                                    volet(fx, fy, fl, fh, volets)
                                if random.random() < fleuri:
                                    jardiniere(fx, fy, fl)
            if av > 0:            # Les bouts de solives, et leurs consoles.
                n = max(3, int(L / 0.62))
                for i in range(n + 1):
                    sx = -L / 2 + 0.12 + (L - 0.24) * i / n
                    kit.boite((sx, y0 - 0.1, ae / 2 - 0.15), (0.15, 0.19, ae + 0.45), "BoisSombre", biseau=0.02, petite=False,
                              abri=1.0)
                if e == 0:
                    for sx in (-L / 2 + 0.12, L / 2 - 0.12):
                        console(sx, y0 - 0.18, av)
        av_haut = av + 0.12 * max(0, etages - 1) if etages else 0.0
        Pt = P + av_haut
        cz = (av_haut - P) / 2
        foyer_x = -math.copysign(L / 2 - 1.15, porte_x)
        if faite == "long":
            with kit.cadre(0, 0, cz):
                H = o.toit(L, Pt, haut, pente, matiere=toit, fleche=fleche)
            for angle, dx in ((90, L / 2), (-90, -L / 2)):
                with kit.cadre(dx, 0, cz, ry=angle):
                    pignon(Pt, haut, H, enduit, sorte(), planches)
            for i in range(lucarnes):
                lx = (-L / 2 + L * (i + 0.5) / lucarnes) if lucarnes > 1 else math.copysign(0.6, porte_x)
                lucarne(lx, haut, H, Pt, pente, toit, enduit, sorte(), cz)
        else:
            with kit.cadre(0, 0, cz, ry=90):
                H = o.toit(Pt, L, haut, pente, matiere=toit, fleche=fleche)
            for angle, dz in ((0, av_haut), (180, -P)):
                with kit.cadre(0, 0, dz, ry=angle):
                    pignon(L, haut, H, enduit, sorte() if angle == 0 else None, planches)
        if cheminee:
            kx, kz = foyer_x, cz - Pt * 0.13
            if faite != "long":
                kx, kz = math.copysign(L * 0.2, foyer_x), cz - Pt * 0.2
            kit.cheminee(kx, kz, H0 * 0.8, haut + H + 0.55, l=0.85, sorte=None)
            m = kit.REPERE @ Vector((kx, haut + H + 1.05, kz))
            cheminee_qui_fume(m)
        kit.solide((-L / 2, -1.0, -P), (L / 2, solide_haut or haut + 0.5, 0.05))
        coins = [kit.REPERE @ Vector(c) for c in ((-L / 2, 0, 0), (L / 2, 0, 0), (L / 2, 0, -P), (-L / 2, 0, -P))]
        kit.EMPRISES.append([(c.x, c.z) for c in coins])
    return haut + H


CHEMINEES = [0]


def cheminee_qui_fume(m):
    kit.REPERES.append(("Cheminee_%02d" % CHEMINEES[0], __import__("mathutils").Matrix.Translation(m)))
    CHEMINEES[0] += 1


def volet(x, y, l, h, matiere):
    """Deux volets de planches, ouverts contre le mur."""
    for s in (-1, 1):
        lv = l / 2 + 0.02
        with kit.cadre(x + s * (l / 2 + 0.05), y, 0.06, ry=-s * random.uniform(3, 14)):
            for i in range(3):
                kit.boite((s * lv * (i + 0.5) / 3, h / 2, 0), (lv / 3 - 0.008, h + random.uniform(-0.015, 0.02), 0.035), matiere,
                          fil=(0, 1, 0), petite=False)
            for k in (0.18, 0.82):
                kit.boite((s * lv / 2, h * k, 0.028), (lv * 0.94, 0.085, 0.028), matiere, petite=False)
                kit.boite((s * lv * 0.35, h * k, 0.045), (lv * 0.7, 0.03, 0.01), "Fer")


def auvent(x, y, l, avance, couleur, chute=0.55):
    """Un auvent de toile rayée, tenu par deux bras de fer (repère de mur)."""
    n = max(4, int(l / 0.4))
    for i in range(n):
        x0, x1 = x - l / 2 + l * i / n, x - l / 2 + l * (i + 1) / n + 0.004
        teinte = couleur if i % 2 == 0 else "TissuCreme"
        o.toile(((x0, -0.05, y), (x1, -0.05, y), (x1, -avance, y - chute), (x0, -avance, y - chute)), teinte,
                lambda u, v, p: 0.12 * v, colonnes=2, lignes=5)
        o.toile(((x0 + 0.008, -avance, y - chute), (x1 - 0.012, -avance, y - chute), (x1 - 0.012, -avance, y - chute - 0.24),
                 (x0 + 0.008, -avance, y - chute - 0.24)), teinte, lambda u, v, p: 0.12 + 0.5 * v, colonnes=2, lignes=2)
    for s in (-1, 1):
        kit.poutre((x + s * l / 2, y - 0.03, 0.04), (x + s * l / 2, y - chute - 0.03, avance), 0.035, 0.035, "Fer", petite=False)
        kit.poutre((x + s * l / 2, y - chute - 0.5, 0.04), (x + s * l / 2, y - chute * 0.8 - 0.05, avance * 0.72), 0.03, 0.03, "Fer",
                   petite=False)


def etal(x, l, couleur):
    """La devanture d'une boutique : un comptoir ouvert, son auvent, et du
    pain, des pots, des fioles sur l'étagère du fond (repère de mur)."""
    kit.boite((x, 1.55, -1.1), (l, 1.4, 0.06), "Bois", petite=False, abri=1.0)
    for k in (1.3, 1.75):
        kit.boite((x, k, -0.92), (l - 0.1, 0.05, 0.32), "BoisSombre", petite=False, abri=1.0)
        for i in range(int(l / 0.24)):
            px = x - l / 2 + 0.2 + i * 0.24
            r = random.uniform(0.05, 0.085)
            h = random.uniform(0.12, 0.26)
            kit.cylindre((px, k + 0.025, -0.92), (px, k + 0.025 + h, -0.92), r, r * 0.8, random.choice(("TerreCuite", "TerreCuite",
                         "BoisClair", "Laiton")), cotes=9, abri=1.0)
    kit.boite((x, 0.93, 0.22), (l + 0.2, 0.09, 0.86), "BoisClair", biseau=0.015, petite=False)
    for s in (-1, 1):
        kit.poutre((x + s * l * 0.42, 0.45, 0.05), (x + s * l * 0.42, 0.88, 0.55), 0.09, 0.09, petite=False)
    for i in range(int(l / 0.3)):
        px = x - l / 2 + 0.25 + i * 0.3
        with kit.cadre(px, 0.98, 0.25 + random.uniform(-0.12, 0.12), ry=random.uniform(0, 180)):
            kit.caillou((0, 0.07, 0), (0.15, 0.08, 0.1), "Pain", bosses=0.05, finesse=1, lisse=True)
    for s in (-1, 1):
        bois((x + s * (l / 2 + 0.08), 1.6, -0.05), (0.18, 1.5, 0.32))
    bois((x, 2.4, -0.02), (l + 0.5, 0.24, 0.36))
    auvent(x, 2.66, l + 0.5, 1.35, couleur)


def enseigne(x, y, motif, avance=1.15):
    """Une enseigne de bois pendue à une potence de fer forgé (repère de mur) ;
    elle regarde la rue de profil."""
    kit.boite((x, y, 0.03), (0.09, 0.5, 0.04), "Fer", petite=False)
    kit.boite((x, y + 0.18, avance / 2), (0.035, 0.035, avance), "Fer", petite=False)
    kit.poutre((x, y - 0.2, 0.05), (x, y + 0.15, avance * 0.6), 0.025, 0.025, "Fer", petite=False)
    for k in range(9):          # La volute au bout.
        a0, a1 = k * 0.6, (k + 1) * 0.6
        r0, r1 = 0.11 - k * 0.008, 0.11 - (k + 1) * 0.008
        kit.poutre((x, y + 0.29 + r0 * math.cos(a0 + 3.1), avance + r0 * math.sin(a0 + 3.1)),
                   (x, y + 0.29 + r1 * math.cos(a1 + 3.1), avance + r1 * math.sin(a1 + 3.1)), 0.022, 0.022, "Fer", petite=True)
    m = avance * 0.6
    for dz in (-0.24, 0.24):
        kit.cylindre((x, y + 0.17, m + dz), (x, y - 0.02, m + dz), 0.01, 0.01, "Fer", cotes=4)
    kit.boite((x, y - 0.34, m), (0.05, 0.62, 0.74), "Bois", biseau=0.015, petite=False)
    for k in (-1, 1):
        kit.boite((x, y - 0.34 + k * 0.31, m), (0.075, 0.05, 0.8), "BoisSombre", petite=False)
        kit.boite((x, y - 0.34, m + k * 0.38), (0.075, 0.66, 0.05), "BoisSombre", petite=False)
    for s in (-1, 1):
        xs = x + s * 0.034
        if motif == "chope":
            kit.boite((xs, y - 0.36, m - 0.04), (0.02, 0.3, 0.24), "Laiton", biseau=0.008)
            kit.boite((xs, y - 0.19, m - 0.04), (0.024, 0.07, 0.28), "TissuCreme", biseau=0.01)
            kit.boite((xs, y - 0.36, m + 0.14), (0.02, 0.2, 0.05), "Laiton", biseau=0.008)
        elif motif == "epee":
            kit.boite((xs, y - 0.38, m), (0.015, 0.42, 0.05), "AcierLame")
            kit.boite((xs, y - 0.17, m), (0.02, 0.04, 0.24), "Laiton")
            kit.boite((xs, y - 0.1, m), (0.02, 0.12, 0.035), "Cuir")
        elif motif == "pain":
            for dz in (-0.13, 0.0, 0.13):
                kit.boite((xs, y - 0.34, m + dz), (0.02, 0.34 - abs(dz), 0.09), "Pain", biseau=0.01, rx=dz * 90)
        elif motif == "clef":
            kit.cylindre((xs - 0.01, y - 0.2, m), (xs + 0.01, y - 0.2, m), 0.1, 0.1, "Laiton", cotes=14)
            kit.boite((xs, y - 0.4, m), (0.02, 0.34, 0.04), "Laiton")
            for dy in (-0.52, -0.44):
                kit.boite((xs, y + dy, m + 0.06), (0.02, 0.04, 0.1), "Laiton")


def tourelle(x, z, y=0.0, r=1.35, h=8.5, matiere="PierreMaison", toit_h=3.6):
    """Une tourelle d'escalier ronde, collée à une maison."""
    tambour(x, y, z, r, h, matiere, fente=True)
    o.toit_conique(x, y + h, z, r + 0.12, toit_h, evase=0.35, cotes=18, pointe=0.8)
    with kit.cadre(x, y, z):
        kit.solide((-r * 0.85, 0, -r * 0.85), (r * 0.85, h, r * 0.85))


def tambour(x, y, z, r, h, matiere="PierreMur", fente=False, base=0.18, cotes=28):
    """Le fût d'une tour ronde : un mur de moellons un peu bosselé, une base
    plus large, un bandeau en haut, des pierres qui dépassent."""
    graine = random.uniform(0, 100)
    nv = max(4, int(h / 0.7))

    def place(u, v):
        a = -u * math.tau
        hh = v * h
        rr = r + base * max(0.0, 1 - hh / 1.6) ** 1.5 + 0.035 * kit.bruit(math.cos(a) * 2 + graine, hh * 0.8, math.sin(a) * 2, 2)
        return (x + rr * math.cos(a), y - 0.2 + hh * (h + 0.2) / h, z + rr * math.sin(a))
    points = [Vector(place(i / cotes, j / nv)) for j in range(nv + 1) for i in range(cotes)]
    faces = []
    for j in range(nv):
        for i in range(cotes):
            k = (i + 1) % cotes
            faces.append((j * cotes + i, j * cotes + k, (j + 1) * cotes + k, (j + 1) * cotes + i))
    kit.piece(points, faces, matiere, (0, 1, 0), lisse=True, petite=False, teinte=0.5)
    for _ in range(int(r * h * 2.4)):
        a, hh = random.uniform(0, math.tau), random.uniform(0.3, h - 0.4)
        with kit.cadre(x, y, z, ry=math.degrees(a)), o.sans_dos():
            kit.boite((0, hh, r + 0.0), (random.uniform(0.3, 0.6), random.uniform(0.18, 0.32), 0.12), matiere, biseau=0.03,
                      jeu=0.02, petite=True, teinte=random.uniform(0.35, 0.65))
    n = max(12, int(math.tau * r / 0.55))
    for i in range(n):
        with kit.cadre(x, y, z, ry=360.0 * i / n):
            kit.boite((0, h - 0.12, r + 0.03), (math.tau * r / n * 1.03, 0.24, 0.3), "PierreTaille", biseau=0.03, jeu=0.01,
                      petite=False)
    if fente:
        for i in range(int(h / 2.1)):
            with kit.cadre(x, y, z, ry=i * 75 + 20):
                kit.boite((0, 1.9 + i * 1.9, r + 0.02), (0.2, 0.75, 0.1), "Noir", petite=False, abri=1.0)
                for s in (-1, 1):
                    kit.boite((s * 0.19, 1.9 + i * 1.9, r + 0.04), (0.17, 0.95, 0.16), "PierreTaille", biseau=0.02, petite=False)
                kit.boite((0, 2.38 + i * 1.9, r + 0.04), (0.6, 0.2, 0.18), "PierreTaille", biseau=0.02, petite=False)


def balcon(L, y, avance=1.25, matiere_sol="Bois"):
    """Une galerie de bois le long d'une façade (repère de mur), sur ses
    poteaux, avec sa balustrade."""
    n = max(3, round(L / 0.24))
    for i in range(n):
        kit.boite((-L / 2 + L * (i + 0.5) / n, y, avance / 2), (L / n - 0.01, 0.06, avance), matiere_sol, petite=False)
    for z in (0.12, avance - 0.08):
        bois((0, y - 0.13, z), (L + 0.1, 0.2, 0.16))
    k = max(2, round(L / 2.3))
    for i in range(k + 1):
        px = -L / 2 + 0.1 + (L - 0.2) * i / k
        bois((px, (y - 0.2) / 2, avance - 0.08), (0.18, y - 0.2, 0.18))
        kit.boite((px, 0.12, avance - 0.08), (0.36, 0.3, 0.36), "PierreTaille", biseau=0.03, petite=False)
        for s in (-1, 1):
            if -L / 2 < px + s * 0.6 < L / 2:
                kit.poutre((px, y - 0.85, avance - 0.08), (px + s * 0.6, y - 0.22, avance - 0.08), 0.1, 0.1, petite=False)
        bois((px, y + 0.53, avance - 0.08), (0.13, 1.0, 0.13))
        with kit.cadre(px, 0, avance - 0.08):
            kit.solide((-0.12, 0, -0.12), (0.12, y, 0.12))
    bois((0, y + 1.02, avance - 0.08), (L + 0.1, 0.09, 0.16))
    bois((0, y + 0.18, avance - 0.08), (L, 0.07, 0.08))
    m = round(L / 0.2)
    for i in range(m):
        kit.boite((-L / 2 + L * (i + 0.5) / m, y + 0.6, avance - 0.08), (0.055, 0.8, 0.045), "Bois", petite=False)
