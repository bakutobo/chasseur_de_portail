# Fabrique ronce_vivante.glb : tout le bois du Fruit de Ronce, par le calcul.
#
#     python3 ronce_vivante.py ../ronce_vivante.glb
#
# Les formes (une par nœud du fichier) :
#   Branche   : des branches tressées, le long de -Z, de 0 à 12 m ; la pointe
#               s'ouvre en plusieurs pieux (pouvoir R)
#   Etreinte_0, _1 : des racines qui s'enroulent autour d'un corps (touche A)
#   Pieux_0, _1    : des branches pointues qui sortent de terre et se croisent
#   Arbre_0, _1    : un arbre géant au tronc tordu, racines et feuillage (V)
#   Couronne  : des racines géantes qui jaillissent en cercles (V), rayon 8 m
#
# Elles POUSSENT dans le jeu (`bois_vivant.gdshader`). Pour ça, chaque point
# connaît le centre de la branche à son endroit, et son moment :
#   UV       : le fil de l'écorce, en mètres (x autour, y le long)
#   UV2.x    : son moment (0 = sort en premier, 1 = en dernier)
#   UV2.y    : le temps qu'il met à prendre toute sa grosseur
#   CUSTOM0  : le centre de la branche (xyz), et combien il remue (w)
#   COULEUR  : rouge = à l'abri, vert = la teinte, bleu = près d'une pointe
import json
import struct
import sys

import numpy as np

ATLAS = [(0, 0), (0, 1), (1, 0), (1, 1)]     # rameaux.png : quatre touffes
HAUT = np.array([0.0, 1.0, 0.0])


def norme(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


class Ondes:
    """Un hasard doux : une somme de vagues."""

    def __init__(self, hasard, nombre=4, frequence=1.0):
        self.f = frequence * hasard.uniform(0.5, 1.8, nombre) * 2 * np.pi
        self.p = hasard.uniform(0, 6.28, nombre)
        self.a = hasard.uniform(0.5, 1.0, nombre) / nombre ** 0.5

    def __call__(self, x):
        return (np.sin(np.multiply.outer(x, self.f) + self.p) * self.a).sum(-1)


class Forme:
    def __init__(self, graine):
        self.h = np.random.default_rng(graine)
        self.blocs = {"bois": [], "feuilles": [], "terre": []}

    def _ajouter(self, sorte, **bloc):
        self.blocs[sorte].append(bloc)

    def branche(self, points, rayons, t0, t1, cotes=9, prise=0.22, remue=0.0, abri=0.0, epines=0.0,
                taille_epine=0.16, teinte=None, sens_epines=1.0):
        """Un tube noueux qui suit `points` ; rayon 0 au bout = une pointe."""
        h = self.h
        P = np.asarray(points, float)
        n = len(P)
        r = np.asarray(rayons, float)
        T = norme(np.gradient(P, axis=0))
        # Le repère glisse le long du tube sans vriller.
        N = np.zeros((n, 3))
        x = np.cross(T[0], HAUT if abs(T[0][1]) < 0.9 else np.array([1.0, 0, 0]))
        for i in range(n):
            x = x - T[i] * x.dot(T[i])
            x = x / np.linalg.norm(x)
            N[i] = x
        B = np.cross(T, N)
        long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
        a = np.linspace(0, 2 * np.pi, cotes + 1)
        # Des côtes le long du bois et des nœuds : jamais un tuyau.
        cote1, cote2, noeud = h.uniform(0, 6.28, 3)
        vrille = long[:, None] / np.maximum(r.max(), 0.02) * 0.10
        bosse = (0.13 * np.sin(2 * a[None] + cote1 + vrille) + 0.09 * np.sin(3 * a[None] + cote2 - vrille * 1.7)
                 + 0.07 * np.sin(5 * a[None] + noeud + vrille * 0.6))
        enfle = 1 + 0.13 * Ondes(h, 4, 0.45 / max(r.max(), 0.03) ** 0.6)(long)
        R = (r * enfle)[:, None] * (1 + bosse)
        d = np.cos(a)[None, :, None] * N[:, None] + np.sin(a)[None, :, None] * B[:, None]
        V = P[:, None] + d * R[..., None]
        # La normale, tirée de la vraie surface.
        dl = np.gradient(V, axis=0)
        da = np.empty_like(V)
        da[:, 1:-1] = V[:, 2:] - V[:, :-2]
        da[:, 0] = da[:, -1] = V[:, 1] - V[:, -2]
        nor = np.cross(da, dl)
        plat = np.linalg.norm(nor, axis=-1) < 1e-10
        nor = norme(nor)
        nor[(nor * d).sum(-1) < 0] *= -1
        nor[plat] = d[plat]
        t = np.interp(long, [0, long[-1]], [t0, t1])
        g = h.random() if teinte is None else teinte
        faces = []
        for i in range(n - 1):
            k = np.arange(cotes) + i * (cotes + 1)
            faces.append(np.stack([k, k + 1, k + cotes + 1], 1))
            faces.append(np.stack([k + 1, k + cotes + 2, k + cotes + 1], 1))
        m = cotes + 1
        tour = max(1, round(2 * np.pi * r.max() / 0.9 * 2)) * 0.45   # l'image fait un nombre rond de demi-tours
        pointe = np.clip(1 - r / max(r.max(), 1e-6), 0, 1) ** 2
        self._ajouter("bois", v=V.reshape(-1, 3), n=nor.reshape(-1, 3),
                      tan=np.cross(np.repeat(T, m, 0), nor.reshape(-1, 3)), uv=np.stack([np.tile(a / (2 * np.pi) * tour, n), np.repeat(long, m)], 1),
                      uv2=np.stack([np.repeat(t, m), np.full(n * m, prise)], 1),
                      c0=np.concatenate([np.repeat(P, m, 0), np.repeat(remue * np.linspace(0.2, 1, n), m)[:, None]], 1),
                      col=np.stack([np.clip(abri + 0.5 * np.clip(-bosse / 0.2, 0, 1), 0, 1).reshape(-1),
                                    np.full(n * m, g), np.repeat(pointe, m)], 1),
                      f=np.concatenate(faces))
        if epines > 0:
            combien = h.poisson(epines * long[-1])
            for s in np.sort(h.uniform(0.04, 0.9, combien)) * long[-1]:
                i = min(int(np.searchsorted(long, s)), n - 1)
                an = h.uniform(0, 6.28)
                dehors = np.cos(an) * N[i] + np.sin(an) * B[i]
                self.epine(P[i] + dehors * r[i] * 0.8, norme(dehors + T[i] * sens_epines * h.uniform(0.3, 0.9)),
                           taille_epine * h.uniform(0.6, 1.3), T[i] * sens_epines, t[i] + 0.03, g, remue)
        return P, T, t

    def epine(self, pied, sens, longueur, courbe, t, teinte, remue):
        k = np.linspace(0, 1, 4)[:, None]
        P = pied + sens * longueur * k + courbe * longueur * 0.35 * k ** 2
        T = norme(np.gradient(P, axis=0))
        x = norme(np.cross(T[0], HAUT + 0.01))
        y = np.cross(T[0], x)
        a = np.linspace(0, 2 * np.pi, 6)
        r = longueur * 0.17 * (1 - k[:, 0]) ** 0.8
        d = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y
        V = P[:, None] + d[None] * r[:, None, None]
        f = []
        for i in range(3):
            q = np.arange(5) + i * 6
            f += [np.stack([q, q + 1, q + 6], 1), np.stack([q + 1, q + 7, q + 6], 1)]
        m = 24
        self._ajouter("bois", v=V.reshape(-1, 3), n=np.tile(d, (4, 1)), tan=np.cross(np.repeat(T, 6, 0), np.tile(d, (4, 1))),
                      uv=np.stack([np.tile(a * 0.05, 4), np.repeat(k[:, 0] * longueur, 6)], 1),
                      uv2=np.tile([t, 0.08], (m, 1)),
                      c0=np.tile(np.append(pied, remue * 0.6), (m, 1)),
                      col=np.stack([np.zeros(m), np.full(m, teinte), np.repeat(0.35 + 0.65 * k[:, 0], 6)], 1),
                      f=np.concatenate(f))

    def mottes(self, pied, rayon, nombre, t, taille=0.12):
        """La terre soulevée autour d'une racine qui sort."""
        h = self.h
        for _ in range(nombre):
            a, loin = h.uniform(0, 6.28), rayon * h.uniform(0.75, 1.9)
            g = taille * h.uniform(0.5, 1.5) * (1.25 - 0.4 * loin / (rayon * 1.9))
            c = np.array([pied[0] + np.cos(a) * loin, g * h.uniform(-0.15, 0.25), pied[2] + np.sin(a) * loin])
            lat = np.linspace(0, np.pi, 5)
            lon = np.linspace(0, 2 * np.pi, 7)
            d = np.stack([np.outer(np.sin(lat), np.cos(lon)), np.outer(np.cos(lat), np.ones(7)), np.outer(np.sin(lat), np.sin(lon))], -1)
            cx, cy = h.normal(size=(2, 3)) * 1.6
            bosse = 1 + 0.22 * np.sin(d @ cx * 1.7 + 1) + 0.16 * np.sin(d @ cy * 2.6)
            V = c + d * bosse[..., None] * g * np.array([1.15, 0.72, 1.0])
            dl, da = np.gradient(V, axis=0), np.gradient(V, axis=1)
            nor = np.cross(da, dl)
            nor[(nor * d).sum(-1) < 0] *= -1
            nor = np.where(np.linalg.norm(nor, axis=-1, keepdims=True) < 1e-8, d, nor)
            k = np.add.outer(np.arange(4) * 7, np.arange(6)).reshape(-1)
            m = 35
            tan = np.cross(np.tile(HAUT, (m, 1)), d.reshape(-1, 3)) + 1e-4
            self._ajouter("terre", v=V.reshape(-1, 3), n=norme(nor).reshape(-1, 3), tan=norme(tan),
                          uv=np.stack([np.tile(lon / 6.28 * g * 6, 5), np.repeat(lat * g, 7)], 1), uv2=np.tile([t, 0.06], (m, 1)),
                          c0=np.tile(np.append(c - HAUT * g * 0.8, 0.0), (m, 1)),
                          col=np.stack([np.clip(0.6 - 0.6 * d[..., 1].reshape(-1), 0, 1), np.full(m, h.random()), np.zeros(m)], 1),
                          f=np.concatenate([np.stack([k, k + 1, k + 7], 1), np.stack([k + 1, k + 8, k + 7], 1)]))

    def touffe(self, pied, sens, taille, t, coeur):
        """Deux cartes croisées de feuilles."""
        h = self.h
        sens = norme(sens)
        x = norme(np.cross(sens, h.normal(size=3)))
        z = np.cross(x, sens)
        u0, v0 = ATLAS[h.integers(4)]
        g = h.random()
        for cote in (x, z):
            coins = [(-0.5, 0), (0.5, 0), (0.5, 1), (-0.5, 1)]
            V = np.array([pied + cote * cx * taille + sens * cy * taille for cx, cy in coins])
            nor = norme(V + sens * 0.6 - coeur)         # la couronne s'éclaire comme une boule
            uv = np.array([(u0 * 0.5 + 0.25 + cx * 0.46, v0 * 0.5 + 0.5 - cy * 0.48) for cx, cy in coins])
            self._ajouter("feuilles", v=V, n=nor, tan=np.tile(cote, (4, 1)), uv=uv, uv2=np.tile([t, 0.10], (4, 1)),
                          c0=np.tile(np.append(pied, 0.0), (4, 1)),
                          col=np.array([[0.2 + 0.8 * cy, g, h.uniform(0.2, 0.9)] for _, cy in coins]),
                          f=np.array([[0, 1, 2], [0, 2, 3]]))


def courbe(points, n):
    """Une courbe douce (Catmull-Rom) qui passe par ces points."""
    p = np.asarray(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    u = np.linspace(0, len(p) - 3 - 1e-6, n)
    i = u.astype(int)
    f = (u - i)[:, None]
    a, b, c, d = p[i], p[i + 1], p[i + 2], p[i + 3]
    return 0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)


# --- Les formes ------------------------------------------------------------------

def branche_vorace():
    F = Forme(3)
    h = F.h
    L = 12.0
    s = np.linspace(0, 1, 74)
    ox, oy = Ondes(h, 3, 1.6), Ondes(h, 3, 1.3)
    ampleur = np.interp(s, [0, 0.12, 0.8, 1], [0.0, 0.28, 0.3, 0.12])
    coeur = np.stack([ox(s) * ampleur, np.interp(s, [0, 0.05, 0.12, 0.2, 1], [-0.7, 0.35, 0.95, 1.12, 1.15]) + oy(s) * ampleur * 0.45,
                      -s * L], 1)
    T = norme(np.gradient(coeur, axis=0))
    X = norme(np.cross(T, HAUT))
    Y = np.cross(X, T)
    gros = np.interp(s, [0, 0.1, 0.7, 1], [0.26, 0.23, 0.17, 0.10])
    for j in range(5):
        a = 2 * np.pi * j / 5 + s * L * 1.05 * (1 if j < 3 else -0.8) + h.uniform(-0.3, 0.3)
        ecart = gros * (0.85 if j < 3 else 1.35)
        P = coeur + X * (np.cos(a) * ecart)[:, None] + Y * (np.sin(a) * ecart)[:, None]
        fin = int(74 * h.uniform(0.86, 0.93))
        r = gros[:fin] * (0.78 if j < 3 else 0.42)
        r = r * np.interp(np.linspace(0, 1, fin), [0, 0.9, 1], [1, 0.8, 0.0])
        F.branche(P[:fin], r, 0.0, s[fin - 1], cotes=10 if j < 3 else 7, prise=0.10, remue=0.12,
                  abri=0.15, epines=2.6 if j < 3 else 1.5, taille_epine=0.24)
    F.mottes(np.array([0.0, 0, -0.45]), 0.42, 16, 0.0, 0.15)
    # La pointe s'ouvre : des pieux qui filent vers l'avant.
    for j in range(8):
        i = int(74 * h.uniform(0.80, 0.90))
        a = 2 * np.pi * j / 8 + h.uniform(-0.3, 0.3)
        cote = X[i] * np.cos(a) + Y[i] * np.sin(a)
        depart = coeur[i] + cote * 0.08
        portee = (0.99 - s[i]) * L + h.uniform(-0.3, 0.5)
        ouvre = h.uniform(0.25, 0.75) if j else 0.05
        P = courbe([depart, depart + T[i] * portee * 0.35 + cote * ouvre * 0.7, depart + T[i] * portee * 0.7 + cote * ouvre * 1.05,
                    depart + T[i] * portee + cote * ouvre * 0.95], 14)
        F.branche(P, np.linspace(0.105, 0.0, 14) ** 0.9, s[i], min(1.0, s[i] + portee / L), cotes=7, prise=0.05, remue=0.12, epines=1.2,
                  taille_epine=0.12)
    # Des branches folles, en chemin, et des racines qui replongent.
    for i in np.linspace(9, 58, 15).astype(int):
        a = h.uniform(0, 6.28)
        cote = X[i] * np.cos(a) + Y[i] * np.sin(a) * 0.8
        l = h.uniform(0.7, 1.35)
        d = coeur[i]
        P = courbe([d, d + cote * 0.4 * l + T[i] * 0.25 * l, d + cote * 0.62 * l + T[i] * 0.75 * l, d + cote * 0.6 * l + T[i] * 1.25 * l], 10)
        F.branche(P, np.linspace(0.075, 0, 10), s[i] + 0.01, s[i] + 0.10, cotes=6, prise=0.05, remue=0.1, epines=1.5, taille_epine=0.11)
    for i in (13, 24, 36, 47, 59):
        d = coeur[i]
        cote = X[i] * h.choice([-1, 1]) * h.uniform(0.35, 0.7)
        P = courbe([d, d + cote + HAUT * 0.12 + T[i] * 0.35, np.array([d[0], 0.45, d[2]]) + cote * 1.7 + T[i] * 0.75,
                    np.array([d[0], -0.35, d[2]]) + cote * 1.9 + T[i] * 0.95], 14)
        F.mottes((P[10] + P[11]) / 2, 0.13, 6, s[i] + 0.07, 0.08)
        F.branche(P, np.linspace(0.10, 0.06, 14), s[i], s[i] + 0.09, cotes=7, prise=0.06, remue=0.06, epines=1.2, taille_epine=0.13)
    return F


def etreinte(graine):
    F = Forme(graine)
    h = F.h
    n = 8
    for j in range(n):
        a0 = 2 * np.pi * j / n + h.uniform(-0.25, 0.25)
        sens = 1 if j % 3 else -1
        tours = h.uniform(0.75, 1.35) if j < 6 else h.uniform(0.35, 0.6)
        haut = [1.72, 1.5, 1.28, 1.05, 1.6, 0.85, 0.7, 0.55][j] * h.uniform(0.94, 1.06)
        u = np.linspace(0, 1, 30)
        a = a0 + sens * tours * 2 * np.pi * np.clip((u - 0.16) / 0.84, 0, 1) ** 1.05
        d = np.interp(u, [0, 0.10, 0.22, 0.34, 1], [1.45, 1.12, 0.62, 0.45, 0.35]) + 0.03 * Ondes(h, 3, 1.5)(u)
        y = np.interp(u, [0, 0.07, 0.15, 0.25, 0.92, 1], [-0.45, 0.16, 0.30, 0.33, 1.0 * haut, haut * 1.04]) + 0.03 * Ondes(h, 3, 2)(u)
        P = courbe(np.stack([np.cos(a) * d, y, np.sin(a) * d], 1)[::2], 40)
        r = np.interp(np.linspace(0, 1, 40), [0, 0.3, 0.85, 1], [0.105, 0.085, 0.045, 0.0]) * h.uniform(0.8, 1.2)
        F.mottes(P[1], 0.15, 6, 0.03 * (j % 4), 0.10)
        F.branche(P, r, 0.04 * (j % 4), h.uniform(0.85, 1.0), cotes=7, prise=0.18, remue=0.05, abri=0.1, epines=3.0, taille_epine=0.12)
    # Les bouts de racines qui crèvent le sol autour.
    for j in range(7):
        a0 = h.uniform(0, 6.28)
        l = h.uniform(0.5, 0.9)
        d = np.array([np.cos(a0), 0, np.sin(a0)])
        p = d * h.uniform(0.9, 1.3)
        q = np.array([-d[2], 0, d[0]]) * h.uniform(-0.5, 0.5)
        P = courbe([p - HAUT * 0.3, p + HAUT * 0.16 * l + q * 0.4, p + d * 0.35 * l + q + HAUT * 0.08, p + d * 0.6 * l + q * 1.4 - HAUT * 0.25], 12)
        F.mottes(P[2], 0.12, 4, 0.0, 0.08)
        F.branche(P, np.linspace(0.085, 0.05, 12), 0.0, 0.3, cotes=6, prise=0.12, epines=1.5, taille_epine=0.1)
    return F


def pieux(graine):
    """Une gerbe : serrée au pied, les pointes ouvertes vers le dehors."""
    F = Forme(graine)
    h = F.h
    n = 13
    F.mottes(np.zeros(3), 0.55, 26, 0.0, 0.15)
    for j in range(n):
        a0 = 2 * np.pi * j * 0.382 + h.uniform(-0.2, 0.2)
        d = np.array([np.cos(a0), 0, np.sin(a0)])
        q = np.array([-d[2], 0, d[0]])
        dressee = 1 - j / (n - 1)                # Les premières montent, les dernières s'ouvrent.
        loin = 0.15 + 0.38 * (1 - dressee) + h.uniform(0, 0.12)
        haut = (1.15 + 1.75 * dressee) * h.uniform(0.88, 1.12)
        ouvre = (1.35 - 0.95 * dressee) * h.uniform(0.85, 1.15)
        P = courbe([d * loin - HAUT * 0.5, d * loin * 1.05 + HAUT * 0.2, d * (loin + ouvre * 0.28) + q * h.uniform(-0.18, 0.18) + HAUT * haut * 0.5,
                    d * (loin + ouvre) + q * h.uniform(-0.25, 0.25) + HAUT * haut], 18)
        g = 0.105 + 0.10 * dressee * h.uniform(0.8, 1.2)
        F.branche(P, np.interp(np.linspace(0, 1, 18), [0, 0.45, 1], [g, g * 0.78, 0]), 0.03 * (j % 3), h.uniform(0.75, 1.0), cotes=8, prise=0.12,
                  remue=0.02, epines=2.8, taille_epine=0.22)
        if j % 2 == 0:
            i = h.integers(8, 12)
            c = norme(d * h.uniform(0.3, 1.2) + HAUT * 0.9 + h.normal(size=3) * 0.35)
            Q = courbe([P[i], P[i] + c * 0.3, P[i] + c * 0.62 + HAUT * 0.1], 8)
            F.branche(Q, np.linspace(g * 0.55, 0, 8), 0.55, 0.9, cotes=6, prise=0.1, epines=1.5, taille_epine=0.12)
    return F


def arbre(graine, haut=9.5):
    F = Forme(graine)
    h = F.h
    n = 9
    bx, bz = Ondes(h, 3, 0.55), Ondes(h, 3, 0.5)
    def axe(y):
        return np.stack([bx(y / haut) * 0.55 * y / haut, y, bz(y / haut) * 0.55 * y / haut], -1) - np.array([bx(0.0) * 0, 0, 0])
    sommets = []
    # Le tronc : des racines énormes qui montent en se tordant ensemble.
    for j in range(n):
        a0 = 2 * np.pi * j / n + h.uniform(-0.15, 0.15)
        monte = haut * h.uniform(0.62, 0.78)
        u = np.linspace(0, 1, 46)
        y = u * monte
        a = a0 + 1.9 * u + 0.25 * Ondes(h, 3, 0.8)(u)
        ecart = np.interp(u, [0, 0.10, 0.3, 0.75, 1], [1.15, 0.78, 0.56, 0.48, 0.72])
        tronc = axe(y) + np.stack([np.cos(a) * ecart, 0 * y, np.sin(a) * ecart], 1)
        # Son pied court au sol, fait une bosse, et replonge.
        d = np.array([np.cos(a0 - 0.15), 0, np.sin(a0 - 0.15)])
        q = np.array([-d[2], 0, d[0]]) * h.uniform(-0.9, 0.9)
        l = h.uniform(2.0, 3.6)
        pied = courbe([d * (1.5 + l) + q * 1.3 - HAUT * 0.45, d * (1.35 + l * 0.72) + q + HAUT * h.uniform(0.05, 0.4),
                       d * (1.3 + l * 0.38) + q * 0.45 + HAUT * h.uniform(0.1, 0.35), d * 1.42 + HAUT * 0.42, tronc[4]], 26)
        # Il pousse en deux morceaux : le tronc vers le haut, la racine vers le dehors.
        r0 = h.uniform(0.34, 0.46)
        F.mottes(pied[3], 0.3, 7, 0.38, 0.2)
        F.mottes(d * 1.7, 0.5, 5, 0.02, 0.24)
        F.branche(np.vstack([pied[-5:-1], tronc[4:]]), np.interp(np.linspace(0, 1, 46), [0, 0.1, 0.6, 1], [r0, r0 * 1.05, r0 * 0.72, r0 * 0.36]),
                  0.0, 0.62, cotes=11, prise=0.22, remue=0.10, abri=0.12, epines=0.7, taille_epine=0.32)
        F.branche(pied[::-1], np.interp(np.linspace(0, 1, 26), [0, 0.5, 1], [r0, r0 * 0.6, 0.06]), 0.02, 0.5, cotes=9, prise=0.18,
                  remue=0.05, epines=1.0, taille_epine=0.24)
        sommets.append((tronc[-1], norme(tronc[-1] - tronc[-5]), r0 * 0.36, a[-1]))
    coeur = axe(np.array(haut * 0.88))
    # Les branches maîtresses, puis les petites, puis les feuilles au bout.
    for (p, t, r, a) in sommets:
        d = np.array([np.cos(a), 0, np.sin(a)])
        for k in range(2):
            v = norme(d * h.uniform(0.6, 1.5) + HAUT * h.uniform(0.35, 1.3) + h.normal(size=3) * 0.35)
            l = h.uniform(1.9, 3.2)
            P = courbe([p - t * 0.25, p + t * 0.35 + v * l * 0.22, p + v * l * 0.6 + h.normal(size=3) * 0.22, p + v * l + HAUT * h.uniform(-0.3, 0.3)], 16)
            F.branche(P, np.linspace(r * (1.0 if k == 0 else 0.75), 0.02, 16), 0.60, 0.80, cotes=7, prise=0.12, remue=0.08, epines=1.2, taille_epine=0.2)
            for i in h.integers(5, 16, 5):
                w = norme(v * 0.5 + h.normal(size=3) * 0.8 + HAUT * 0.25)
                m = h.uniform(0.7, 1.4)
                t2 = 0.62 + 0.18 * i / 15
                Q = courbe([P[i], P[i] + w * m * 0.5 + h.normal(size=3) * 0.1, P[i] + w * m], 7)
                F.branche(Q, np.linspace(0.045, 0.008, 7), t2, t2 + 0.08, cotes=5, prise=0.08, epines=0)
                F.touffe(Q[-3], norme(w + HAUT * 0.3), h.uniform(1.0, 1.6), min(t2 + 0.1, 0.9), coeur)
                if h.random() < 0.6:
                    F.touffe(Q[3], norme(w + h.normal(size=3) * 0.7), h.uniform(0.8, 1.3), min(t2 + 0.1, 0.9), coeur)
    return F


def couronne():
    F = Forme(21)
    h = F.h
    for rayon, nombre, haut in ((2.6, 7, 1.1), (4.4, 10, 1.9), (6.2, 13, 2.6), (7.6, 15, 3.2)):
        for j in range(nombre):
            a0 = 2 * np.pi * (j + h.uniform(-0.3, 0.3)) / nombre
            d = np.array([np.cos(a0), 0, np.sin(a0)])
            q = np.array([-d[2], 0, d[0]]) * h.uniform(-0.8, 0.8)
            p = d * (rayon + h.uniform(-0.5, 0.4))
            H = haut * h.uniform(0.75, 1.2)
            t = 0.62 * rayon / 7.6
            g = 0.11 + 0.05 * H
            F.mottes(p, g * 1.3, 7, t, 0.09 + 0.03 * H)
            if j % 3 == 2:       # Une arche qui replonge plus loin.
                P = courbe([p - HAUT * 0.5, p + HAUT * H * 0.45 + q * 0.3, p + d * 0.7 + q + HAUT * H * 0.55, p + d * 1.5 + q * 1.8 + HAUT * 0.1,
                            p + d * 1.8 + q * 2.0 - HAUT * 0.5], 24)
                r = np.linspace(g, g * 0.6, 24)
                F.mottes(P[21], g, 5, t + 0.32, 0.12)
            else:                # Une griffe, dressée puis recourbée vers le dehors.
                P = courbe([p - HAUT * 0.5, p + HAUT * H * 0.35 - d * 0.1, p + HAUT * H * 0.8 + d * 0.25 + q * 0.4,
                            p + HAUT * H + d * 0.95 + q * 0.8, p + HAUT * H * 0.86 + d * 1.5 + q], 24)
                r = np.interp(np.linspace(0, 1, 24), [0, 0.6, 1], [g, g * 0.62, 0])
            F.branche(P, r, t, t + 0.36, cotes=8, prise=0.13, remue=0.12, epines=2.0, taille_epine=0.12 + 0.05 * H)
            if j % 2 == 0:       # Une fille, tressée autour.
                n = 20
                u = np.linspace(0, 0.8, n)
                C = courbe(P[::4], n)
                TT = norme(np.gradient(C, axis=0))
                X = norme(np.cross(TT, q + d * 0.3 + 0.01))
                Y = np.cross(X, TT)
                a = u * 9 + h.uniform(0, 6)
                C = C + (X * np.cos(a)[:, None] + Y * np.sin(a)[:, None]) * g * 1.05
                F.branche(C, np.linspace(g * 0.45, 0.0, n), t + 0.02, t + 0.37, cotes=6, prise=0.12, remue=0.12, epines=1.5, taille_epine=0.12)
    return F


# --- Le fichier -------------------------------------------------------------------

def ecrire(chemin, formes):
    doc = {"asset": {"version": "2.0", "generator": "ronce_vivante.py"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [],
           "materials": [{"name": "bois"}, {"name": "feuilles", "doubleSided": True}, {"name": "terre"}], "accessors": [], "bufferViews": []}
    donnees = bytearray()

    def acces(x, sorte, genre=5126, cible=34962):
        x = np.asarray(x, {5126: np.float32, 5123: np.uint16, 5121: np.uint8}[genre])
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(donnees), "byteLength": x.nbytes, "target": cible})
        acc = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": genre, "count": len(x), "type": sorte}
        if sorte == "VEC3" and genre == 5126:
            acc["min"], acc["max"] = x.min(0).tolist(), x.max(0).tolist()
        if genre == 5121:
            acc["normalized"] = True
        doc["accessors"].append(acc)
        donnees.extend(x.tobytes())
        donnees.extend(b"\0" * (-len(donnees) % 4))
        return len(doc["accessors"]) - 1

    for nom, F in formes:
        prims = []
        for k, sorte in enumerate(("bois", "feuilles", "terre")):
            blocs = F.blocs[sorte]
            if not blocs:
                continue
            un = {c: np.concatenate([b[c] for b in blocs]) for c in ("v", "n", "tan", "uv", "uv2", "c0", "col")}
            debut = np.cumsum([0] + [len(b["v"]) for b in blocs])
            f = np.concatenate([b["f"] + d for b, d in zip(blocs, debut)])
            if sorte != "feuilles":  # Toutes les faces regardent dehors.
                g = np.cross(un["v"][f[:, 1]] - un["v"][f[:, 0]], un["v"][f[:, 2]] - un["v"][f[:, 0]])
                tourne = (g * un["n"][f].sum(1)).sum(1) < 0
                f[tourne] = f[tourne][:, ::-1]
                f = f[np.linalg.norm(g, axis=1) > 1e-12]
            tan = un["tan"] - un["n"] * (un["tan"] * un["n"]).sum(1, keepdims=True)
            tan = norme(tan)
            m = len(un["v"])
            assert m < 65536
            prims.append({"material": k, "indices": acces(f.reshape(-1), "SCALAR", 5123, 34963), "attributes": {
                "POSITION": acces(un["v"], "VEC3"), "NORMAL": acces(norme(un["n"]), "VEC3"),
                "TANGENT": acces(np.hstack([tan, np.ones((m, 1))]), "VEC4"),
                "TEXCOORD_0": acces(un["uv"], "VEC2"), "TEXCOORD_1": acces(un["uv2"], "VEC2"),
                "TEXCOORD_2": acces(un["c0"][:, :2], "VEC2"), "TEXCOORD_3": acces(un["c0"][:, 2:], "VEC2"),
                "COLOR_0": acces(np.round(np.hstack([un["col"], np.ones((m, 1))]).clip(0, 1) * 255), "VEC4", 5121)}})
            print("%-11s %-8s %6d points %6d triangles" % (nom, sorte, m, len(f)))
        doc["meshes"].append({"name": nom, "primitives": prims})
        doc["nodes"].append({"name": nom, "mesh": len(doc["meshes"]) - 1})
        doc["scenes"][0]["nodes"].append(len(doc["nodes"]) - 1)
    doc["buffers"] = [{"byteLength": len(donnees)}]
    texte = json.dumps(doc, separators=(",", ":")).encode()
    texte += b" " * (-len(texte) % 4)
    donnees += b"\0" * (-len(donnees) % 4)
    with open(chemin, "wb") as fichier:
        fichier.write(struct.pack("<III", 0x46546C67, 2, 28 + len(texte) + len(donnees)))
        fichier.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte)
        fichier.write(struct.pack("<II", len(donnees), 0x004E4942) + donnees)


ecrire(sys.argv[1], [("Branche", branche_vorace()), ("Etreinte_0", etreinte(5)), ("Etreinte_1", etreinte(8)),
                     ("Pieux_0", pieux(13)), ("Pieux_1", pieux(17)), ("Arbre_0", arbre(31)), ("Arbre_1", arbre(44)),
                     ("Couronne", couronne())])
