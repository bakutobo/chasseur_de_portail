# Fabrique tous les sons et toutes les musiques du jeu, par le calcul.
#
# Rien n'est enregistré ni téléchargé : chaque son est une suite de nombres
# que ce script calcule (des ondes, du souffle filtré, des enveloppes), puis
# écrit dans un fichier .wav. Tout appartient donc au projet.
#
# Pour tout refaire (il faut Blender, parce que son Python contient numpy) :
#   blender -b --python assets/sons/fabrication/fabriquer_sons.py -- assets
# Les bruitages vont dans assets/sons/, les musiques dans assets/musique/.
# Les musiques et la boucle du portail sont ensuite converties en .ogg avec
# ffmpeg (voir LISEZMOI.md dans ce dossier).
#
# Le vocabulaire :
#   - « souffle » : du bruit, comme le vent ou un « chhh » ;
#   - « filtrer » : ne garder que les sons graves, ou que les aigus ;
#   - « enveloppe » : la façon dont le volume monte puis redescend.

import os
import sys
import wave

import numpy as np

DOSSIER = sys.argv[sys.argv.index("--") + 1]
F = 44100                      # Nombre de valeurs par seconde de son.
hasard = np.random.default_rng(12)


# --- Les outils -------------------------------------------------------------

def temps(duree):
    return np.arange(int(duree * F)) / F


def filtrer(son, grave, aigu):
    """Ne garde que ce qui est entre `grave` et `aigu` (en hertz)."""
    spectre = np.fft.rfft(son)
    frequences = np.fft.rfftfreq(len(son), 1 / F)
    garde = 1 / (1 + (grave / np.maximum(frequences, 1e-6)) ** 6) / (1 + (frequences / aigu) ** 6)
    return np.fft.irfft(spectre * garde, len(son))


def souffle(duree, grave, aigu):
    return filtrer(hasard.standard_normal(int(duree * F)), grave, aigu)


def chute(duree, vitesse, attaque=0.002):
    """Une enveloppe : monte très vite, puis s'éteint (plus `vitesse` est grand, plus vite)."""
    t = temps(duree)
    return np.minimum(1.0, t / attaque) * np.exp(-t * vitesse)


def bosse(duree, sommet, largeur):
    """Une enveloppe en cloche, dont le sommet est à `sommet` (entre 0 et 1)."""
    t = np.linspace(0, 1, int(duree * F))
    return np.exp(-((t - sommet) / largeur) ** 2)


def glisse(duree, depart, arrivee):
    """Une note qui glisse d'une hauteur à une autre."""
    t = temps(duree)
    frequence = depart * (arrivee / depart) ** (t / duree)
    return np.sin(2 * np.pi * np.cumsum(frequence) / F)


def metal(duree, note, vitesse=5.0):
    """Un son de métal frappé : plusieurs notes qui ne s'accordent pas tout à fait."""
    t = temps(duree)
    son = np.zeros(len(t))
    for rapport, force in ((1.0, 1.0), (2.76, 0.6), (5.4, 0.4), (8.93, 0.25), (13.3, 0.12)):
        son += force * np.sin(2 * np.pi * note * rapport * t + hasard.uniform(0, 6)) \
            * np.exp(-t * vitesse * (1 + rapport * 0.35))
    return son


def poser(piste, son, moment, volume=1.0):
    """Ajoute `son` dans `piste` à partir de `moment` (en secondes)."""
    debut = int(moment * F)
    fin = min(len(piste), debut + len(son))
    if fin > debut:
        piste[debut:fin] += son[: fin - debut] * volume


def ecrire(nom, son, volume=0.85, dossier="sons"):
    """Écrit le fichier .wav. Le son est mis au bon volume, sans jamais saturer."""
    son = np.asarray(son, dtype=np.float64)
    son = son / max(1e-9, np.max(np.abs(son))) * volume
    if son.ndim == 1:
        fondu = min(len(son) // 4, int(0.004 * F))     # Pas de « clic » au début ni à la fin.
        son[:fondu] *= np.linspace(0, 1, fondu)
        son[-fondu:] *= np.linspace(1, 0, fondu)
    chemin = os.path.join(DOSSIER, dossier, nom + ".wav")
    os.makedirs(os.path.dirname(chemin), exist_ok=True)
    with wave.open(chemin, "wb") as fichier:
        fichier.setnchannels(1 if son.ndim == 1 else 2)
        fichier.setsampwidth(2)
        fichier.setframerate(F)
        fichier.writeframes((son * 32767).astype("<i2").tobytes())


# --- Les bruitages ----------------------------------------------------------

def coup_dans_le_vent(duree, aigu):
    """Une lame ou un poing qui fend l'air : le souffle passe du grave à l'aigu."""
    son = souffle(duree, 300, 1200) * bosse(duree, 0.35, 0.22) * 0.8
    son += souffle(duree, 1200, aigu) * bosse(duree, 0.55, 0.16)
    son += souffle(duree, aigu, aigu * 2.2) * bosse(duree, 0.68, 0.10) * 0.5
    return son


def impact(force):
    """Un coup qui touche : un choc sourd, un claquement, et l'armure qui sonne."""
    duree = 0.35
    son = glisse(duree, 220 / force, 110 / force) * chute(duree, 45 / force) * 0.6
    son += souffle(duree, 200, 1400) * chute(duree, 38) * 0.9
    son += souffle(duree, 1800, 7000) * chute(duree, 90) * 0.7
    son += metal(duree, hasard.uniform(700, 1100), 14) * 0.18
    return son


def pas():
    """Un pas en armure sur la pierre."""
    duree = 0.22
    son = souffle(duree, 250, 2200) * chute(duree, 70)
    son += souffle(duree, 2500, 7000) * chute(duree, 140) * 0.35
    poser(son, metal(0.12, hasard.uniform(2400, 3600), 40), hasard.uniform(0.01, 0.04), 0.05)
    return son


def corps_qui_tombe():
    """Une créature s'écroule : un choc mat, puis ses pièces d'armure qui s'entrechoquent."""
    son = np.zeros(int(0.8 * F))
    poser(son, souffle(0.25, 200, 1800) * chute(0.25, 30), 0.0)
    for _ in range(5):
        poser(son, metal(0.2, hasard.uniform(1200, 3200), 22), hasard.uniform(0.05, 0.4), hasard.uniform(0.06, 0.16))
    poser(son, souffle(0.2, 250, 1500) * chute(0.2, 35), 0.3, 0.6)
    return son


def effort():
    """Une créature frappe : son arme fend l'air, plus lourdement qu'une épée."""
    return coup_dans_le_vent(0.4, hasard.uniform(2200, 3000))


def fabriquer_les_bruitages():
    for i in range(3):
        ecrire("epee_%d" % (i + 1), coup_dans_le_vent(hasard.uniform(0.24, 0.3), hasard.uniform(4200, 5600)), 0.6)
        ecrire("poing_%d" % (i + 1), coup_dans_le_vent(0.18, hasard.uniform(2200, 2800)), 0.4)
        ecrire("impact_%d" % (i + 1), impact(1.0))
    ecrire("impact_lourd_1", impact(1.6), 0.95)
    ecrire("impact_lourd_2", impact(1.8), 0.95)
    for i in range(4):
        ecrire("pas_%d" % (i + 1), pas(), 0.5)

    # Le bouclier qui arrête un coup : un grand choc de métal.
    son = metal(0.9, 420, 4.0) + souffle(0.9, 300, 3000) * chute(0.9, 40) * 0.8
    ecrire("bouclier_1", son)
    son = metal(0.9, 510, 4.5) + souffle(0.9, 300, 3000) * chute(0.9, 40) * 0.8
    ecrire("bouclier_2", son)

    # L'épée qui sort du fourreau : un frottement qui monte, puis la lame qui chante.
    son = np.zeros(int(0.9 * F))
    poser(son, souffle(0.3, 2500, 9000) * bosse(0.3, 0.8, 0.35), 0.0, 0.5)
    poser(son, metal(0.6, 2100, 6.0), 0.27, 0.35)
    ecrire("degainer_1", son, 0.5)
    # Et qui y rentre : le frottement, puis un petit choc.
    son = np.zeros(int(0.5 * F))
    poser(son, souffle(0.28, 2000, 7000) * bosse(0.28, 0.3, 0.4), 0.0, 0.4)
    poser(son, souffle(0.1, 150, 1200) * chute(0.1, 60), 0.27, 0.8)
    ecrire("rengainer_1", son, 0.45)

    # L'esquive : une roulade (du tissu et de l'armure qui frottent).
    son = souffle(0.5, 600, 4000) * bosse(0.5, 0.4, 0.3)
    for moment in (0.12, 0.25, 0.36):
        poser(son, metal(0.1, hasard.uniform(1800, 3000), 45), moment, 0.04)
    ecrire("esquive_1", son, 0.45)

    # Le héros est touché ; puis le héros jeté au sol (le choc et l'armure qui s'entrechoque).
    ecrire("heros_blesse_1", impact(1.2) + metal(0.35, 900, 10) * 0.25, 0.9)
    son = np.zeros(int(1.0 * F))
    poser(son, impact(2.0), 0.0)
    for _ in range(7):
        poser(son, metal(0.25, hasard.uniform(900, 2600), 18), hasard.uniform(0.25, 0.6), hasard.uniform(0.08, 0.2))
    poser(son, souffle(0.25, 250, 1500) * chute(0.25, 35), 0.42, 0.7)
    ecrire("heros_chute_1", son, 0.95)

    # Les créatures : leur arme qui fend l'air, et leur corps qui s'écroule.
    ecrire("creature_attaque_1", effort(), 0.55)
    ecrire("creature_attaque_2", effort(), 0.55)
    ecrire("creature_mort_1", corps_qui_tombe(), 0.7)
    ecrire("creature_mort_2", corps_qui_tombe(), 0.7)

    # La magie du néant : le tir de la boule, et son éclatement.
    t = temps(0.5)
    son = glisse(0.5, 900, 260) * (1 + 0.4 * np.sin(2 * np.pi * 28 * t)) * bosse(0.5, 0.15, 0.4)
    son += souffle(0.5, 1500, 6000) * bosse(0.5, 0.1, 0.25) * 0.4
    ecrire("magie_tir_1", son, 0.55)
    son = glisse(0.4, 700, 250) * chute(0.4, 16) * 0.5 + souffle(0.4, 1000, 7000) * chute(0.4, 25)
    ecrire("magie_impact_1", son, 0.7)

    # Entrer dans un portail : un souffle qui monte et une note qui s'envole.
    son = souffle(1.1, 300, 5000) * bosse(1.1, 0.6, 0.3) + glisse(1.1, 180, 950) * bosse(1.1, 0.55, 0.3) * 0.5
    ecrire("portail_entree_1", son, 0.6)
    # Un portail qui s'ouvre : l'inverse, une note qui tombe dans le grave.
    son = souffle(0.9, 200, 3000) * bosse(0.9, 0.3, 0.3) + glisse(0.9, 900, 300) * bosse(0.9, 0.35, 0.35) * 0.4
    ecrire("portail_ouverture_1", son, 0.65)

    # Cibler un ennemi : deux petites notes. Lâcher la cible : une seule, plus grave.
    son = np.zeros(int(0.2 * F))
    poser(son, np.sin(2 * np.pi * 880 * temps(0.09)) * chute(0.09, 40), 0.0)
    poser(son, np.sin(2 * np.pi * 1320 * temps(0.11)) * chute(0.11, 35), 0.07)
    ecrire("cibler_1", son, 0.3)
    ecrire("lacher_cible_1", np.sin(2 * np.pi * 660 * temps(0.12)) * chute(0.12, 35), 0.25)

    # Le bourdonnement d'un portail, en boucle. Toutes les vagues font un
    # nombre entier de tours en 4 secondes : la fin se recolle au début.
    t = temps(4.0)
    son = np.zeros(len(t))
    for note, force, vague in ((220.0, 0.5, 1), (330.0, 0.35, 2), (440.5, 0.25, 3)):
        son += force * np.sin(2 * np.pi * note * t) * (0.7 + 0.3 * np.sin(2 * np.pi * vague / 4.0 * t))
    son += souffle(4.0, 1500, 7000) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.75 * t)) * 2.0
    ecrire_boucle("portail_boucle", son, 0.5, "sons")


def ecrire_boucle(nom, son, volume, dossier):
    """Comme `ecrire`, mais sans fondu : le son doit se recoller à lui-même."""
    son = np.asarray(son, dtype=np.float64)
    son = son / max(1e-9, np.max(np.abs(son))) * volume
    chemin = os.path.join(DOSSIER, dossier, nom + ".wav")
    os.makedirs(os.path.dirname(chemin), exist_ok=True)
    with wave.open(chemin, "wb") as fichier:
        fichier.setnchannels(1 if son.ndim == 1 else 2)
        fichier.setsampwidth(2)
        fichier.setframerate(F)
        fichier.writeframes((son * 32767).astype("<i2").tobytes())


# --- Les musiques -----------------------------------------------------------
# Chaque musique est une boucle. On pose des notes sur une piste ; une note
# qui dépasse la fin continue au début (`poser_en_boucle`), et l'écho de la
# salle est calculé « en rond » lui aussi : on n'entend pas la couture.

def hauteur(demi_tons):
    """La fréquence d'une note, comptée en demi-tons à partir du ré grave (ré2)."""
    return 73.42 * 2 ** (demi_tons / 12)


def poser_en_boucle(piste, son, moment, volume=1.0):
    debut = int(moment * F) % len(piste)
    indices = (debut + np.arange(len(son))) % len(piste)
    np.add.at(piste, indices, son * volume)


def corde(note, duree, brillance=1.0):
    """Une corde pincée (harpe, luth) : les sons aigus s'éteignent les premiers."""
    t = temps(duree)
    son = np.zeros(len(t))
    for k in range(1, 9):
        son += np.sin(2 * np.pi * note * k * t) / k ** (1.6 / brillance) * np.exp(-t * (1.2 + k * 0.9))
    return son * np.minimum(1.0, t / 0.004)


def nappe(notes, duree):
    """Un accord tenu, qui arrive et repart doucement (comme des cordes au loin)."""
    t = temps(duree)
    son = np.zeros(len(t))
    for note in notes:
        for ecart in (-0.6, 0.0, 0.7):          # Trois voix à peine désaccordées : le son est plus large.
            frequence = note * 2 ** (ecart / 120)
            for k in (1, 2, 3, 4):
                son += np.sin(2 * np.pi * frequence * k * t + hasard.uniform(0, 6)) / k ** 2
    enveloppe = np.minimum(1.0, t / (duree * 0.3)) * np.minimum(1.0, (duree - t) / (duree * 0.3))
    return son * enveloppe


def tambour(force=1.0):
    """Un gros tambour de guerre."""
    duree = 0.7
    return (glisse(duree, 95, 42) * chute(duree, 7) + souffle(duree, 80, 900) * chute(duree, 45) * 0.5) * force


def cloche(note, duree=5.0):
    return metal(duree, note, 0.9)


def salle(piste, longueur_echo, part):
    """Ajoute l'écho d'une grande salle de pierre, calculé en rond."""
    t = temps(longueur_echo)
    echo = hasard.standard_normal(len(t)) * np.exp(-t * 6.0 / longueur_echo)
    echo = filtrer(echo, 150, 5000)
    reponse = np.zeros(len(piste))
    reponse[: len(echo)] = echo / np.sqrt(np.sum(echo ** 2))
    mouille = np.fft.irfft(np.fft.rfft(piste) * np.fft.rfft(reponse), len(piste))
    return piste * (1 - part) + mouille * part


def en_stereo(gauche, droite, nom, volume=0.7):
    son = np.stack([gauche, droite], axis=1)
    ecrire_boucle(nom, son, volume, "musique")


def musique_de_la_cour():
    """Calme et un peu triste : un luth seul dans une cour vide. 64 secondes."""
    duree = 64.0
    accords = [(0, 3, 7), (-2, 2, 5), (-4, 0, 3), (-2, 2, 5), (0, 3, 7), (5, 8, 12), (-4, 0, 3), (-5, -1, 2)]
    gauche = np.zeros(int(duree * F))
    droite = np.zeros(int(duree * F))
    for i, accord in enumerate(accords):
        debut = i * 8.0
        son = nappe([hauteur(n + 12) for n in accord], 10.0)
        poser_en_boucle(gauche, son, debut - 1.0, 0.05)
        poser_en_boucle(droite, son, debut - 1.0, 0.05)
        poser_en_boucle(gauche, corde(hauteur(accord[0]), 6.0, 0.8), debut, 0.5)
        poser_en_boucle(droite, corde(hauteur(accord[0]), 6.0, 0.8), debut, 0.5)
        # Une petite mélodie : des notes de l'accord, une octave au-dessus.
        moments = [1.0, 2.0, 3.0, 4.5, 5.0, 6.0, 7.0]
        for moment in moments:
            if hasard.random() < 0.25:
                continue
            note = accord[hasard.integers(0, 3)] + 24 + (12 if hasard.random() < 0.2 else 0)
            cote = hasard.uniform(0.3, 0.7)
            son = corde(hauteur(note), 4.0)
            poser_en_boucle(gauche, son, debut + moment, 0.35 * (1 - cote))
            poser_en_boucle(droite, son, debut + moment, 0.35 * cote)
    en_stereo(salle(gauche, 3.0, 0.35), salle(droite, 3.2, 0.35), "cour")


def musique_de_combat():
    """Tendue : des tambours, une basse qui insiste, des cordes sombres. 38,4 secondes."""
    temps_fort = 0.6                        # 100 battements par minute.
    mesures = 16
    duree = mesures * 4 * temps_fort
    accords = [(0, 3, 7), (0, 3, 7), (-4, 0, 3), (-4, 0, 3), (-7, -4, 0), (-7, -4, 0), (-5, -1, 2), (-5, -1, 2)]
    gauche = np.zeros(int(duree * F))
    droite = np.zeros(int(duree * F))
    for mesure in range(mesures):
        debut = mesure * 4 * temps_fort
        accord = accords[(mesure // 2) % len(accords)]
        # Les tambours : boum . . boum | boum . boum-boum
        for battement, force in ((0, 1.0), (1.5, 0.6), (2, 0.9), (3, 0.5), (3.5, 0.7)):
            if mesure % 2 == 0 and battement == 3.5:
                continue
            son = tambour(force)
            poser_en_boucle(gauche, son, debut + battement * temps_fort, 0.5)
            poser_en_boucle(droite, son, debut + battement * temps_fort, 0.5)
        # La basse : la même note répétée, huit fois par mesure.
        for croche in range(8):
            note = accord[0] - 12 if croche % 4 != 3 else accord[0]
            son = corde(hauteur(note), 0.5, 0.7)
            poser_en_boucle(gauche, son, debut + croche * temps_fort / 2, 0.45)
            poser_en_boucle(droite, son, debut + croche * temps_fort / 2, 0.45)
        # Les cordes sombres, tenues deux mesures.
        if mesure % 2 == 0:
            son = nappe([hauteur(n + 12) for n in accord], 2 * 4 * temps_fort + 0.6)
            poser_en_boucle(gauche, son, debut - 0.3, 0.07)
            poser_en_boucle(droite, son, debut - 0.3, 0.07)
        # Une réponse aiguë dans la deuxième moitié.
        if mesure >= 8 and mesure % 2 == 1:
            for i, pas_de_note in enumerate((2, 1, 0, 1)):
                son = corde(hauteur(accord[pas_de_note % 3] + 24), 1.2)
                poser_en_boucle(gauche, son, debut + (2 + i * 0.5) * temps_fort, 0.2)
                poser_en_boucle(droite, son, debut + (2 + i * 0.5) * temps_fort, 0.3)
    en_stereo(salle(gauche, 1.8, 0.22), salle(droite, 1.9, 0.22), "combat")


def musique_du_donjon():
    """Sombre et vide : un grondement, du vent, une cloche de loin en loin. 64 secondes."""
    duree = 64.0
    t = temps(duree)
    # Le grondement : deux notes graves très proches, qui « battent » lentement.
    fond = np.sin(2 * np.pi * 36.71 * t) + 0.8 * np.sin(2 * np.pi * 37.0 * t) \
        + 0.5 * np.sin(2 * np.pi * 55.0 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 16.0))
    vent = filtrer(hasard.standard_normal(len(t)), 250, 900) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 32.0)) ** 2
    gauche = fond * 0.25 + vent * 2.0
    droite = fond * 0.25 + np.roll(vent, int(0.4 * F)) * 2.0
    for i, accord in enumerate([(0, 1, 7), (-5, 0, 6), (0, 3, 6), (-2, 1, 7)]):
        son = nappe([hauteur(n + 12) for n in accord], 18.0)
        poser_en_boucle(gauche, son, i * 16.0, 0.03)
        poser_en_boucle(droite, son, i * 16.0 + 0.2, 0.03)
    for moment, note, cote in ((4.0, 12, 0.3), (19.0, 7, 0.7), (30.0, 13, 0.4), (41.0, 12, 0.6), (55.0, 6, 0.5)):
        son = cloche(hauteur(note + 12))
        poser_en_boucle(gauche, son, moment, 0.25 * (1 - cote))
        poser_en_boucle(droite, son, moment, 0.25 * cote)
    en_stereo(salle(gauche, 4.0, 0.4), salle(droite, 4.2, 0.4), "donjon")


def fabriquer_les_sons_de_la_ville():
    """Le portail qui surgit sur la place de la ville d'accueil."""
    # Le vent qui se lève : un souffle grave qui enfle par rafales, et un
    # sifflement plus aigu par-dessus.
    duree = 7.0
    t = temps(duree)
    monte = np.minimum(1.0, t / 3.0) ** 1.5
    rafales = 0.65 + 0.35 * np.sin(2 * np.pi * 0.37 * t) * np.sin(2 * np.pi * 0.11 * t + 1.0)
    son = souffle(duree, 90, 700) * monte * rafales
    son += souffle(duree, 900, 2600) * monte ** 2 * (0.5 + 0.5 * np.sin(2 * np.pi * 0.23 * t)) * 0.35
    ecrire("vent_1", son, 0.7)
    # La terre qui tremble : un grondement très grave, avec des chocs sourds.
    duree = 3.5
    son = souffle(duree, 22, 130) * bosse(duree, 0.45, 0.4) * 2.0
    for moment in (0.3, 0.9, 1.4, 1.8, 2.3):
        poser(son, filtrer(hasard.standard_normal(int(0.4 * F)), 30, 220) * chute(0.4, 9), moment,
              hasard.uniform(0.6, 1.0))
    ecrire("grondement_1", son, 0.9)
    # L'air qui se fêle : des craquements secs de plus en plus serrés, et
    # quelques tintements de verre.
    duree = 1.3
    son = np.zeros(int(duree * F))
    moment = 0.0
    while moment < duree - 0.05:
        craquement = filtrer(hasard.standard_normal(int(0.03 * F)), 1800, 9000) * chute(0.03, 160)
        poser(son, craquement, moment, hasard.uniform(0.4, 1.0) * (0.4 + moment / duree))
        moment += hasard.uniform(0.01, 0.09) * (1.2 - moment / duree)
    for moment in (0.35, 0.7, 0.95, 1.1):
        poser(son, metal(0.5, hasard.uniform(2400, 3600), 9.0) * 0.25, moment)
    ecrire("fissure_1", son, 0.6)
    # L'aspiration : un souffle qui monte vers l'aigu et un grondement qui grossit.
    duree = 3.6
    t = temps(duree)
    son = np.zeros(len(t))
    for i, (grave, aigu) in enumerate(((120, 500), (300, 1200), (700, 2600), (1500, 5000))):
        son += souffle(duree, grave, aigu) * bosse(duree, 0.25 + i * 0.2, 0.28)
    son += glisse(duree, 55, 160) * np.minimum(1.0, t / 2.5) * 0.5
    ecrire("aspiration_1", son, 0.8)


def fabriquer_les_sons_du_chateau():
    """Le château abandonné : les herses, et l'entrée du boss."""
    # La grande porte qui claque : un choc de bois énorme, l'écho de la salle,
    # les ferrures qui vibrent.
    duree = 2.6
    son = np.zeros(int(duree * F))
    poser(son, glisse(0.6, 90, 38) * chute(0.6, 7), 0.0, 1.0)
    poser(son, souffle(0.5, 60, 900) * chute(0.5, 12), 0.0, 1.2)
    poser(son, souffle(0.08, 900, 5000) * chute(0.08, 60), 0.0, 0.5)
    for k in range(4):
        poser(son, metal(0.9, hasard.uniform(180, 420), 4.0) * 0.12, 0.01 + k * 0.03)
    for k in range(1, 6):   # l'écho de la grande salle
        poser(son, souffle(0.5, 50, 500) * chute(0.5, 10), k * 0.32, 0.45 * 0.62 ** k)
    ecrire("porte_claque_1", son, 0.95)
    # Une torche qui s'éteint : un « pfff » court, la flamme étouffée.
    for i in range(2):
        duree = 0.55
        t = temps(duree)
        son = souffle(duree, 250, 2200) * bosse(duree, 0.25, 0.22)
        son += souffle(duree, 60, 300) * chute(duree, 9) * 0.6
        son *= 1.0 - 0.4 * np.exp(-t * 30)
        ecrire("torche_eteinte_%d" % (i + 1), son, 0.55)
    # L'onde du Néant : un coup sourd gigantesque, un souffle qui s'étale, un
    # tintement de cristal qui reste en l'air.
    duree = 3.2
    t = temps(duree)
    son = glisse(duree, 70, 24) * chute(duree, 1.6) * 1.2
    son += souffle(duree, 30, 260) * chute(duree, 2.2) * 1.4
    son += souffle(duree, 600, 4000) * bosse(duree, 0.12, 0.08) * 0.6
    for note in (523.25, 659.25, 783.99, 1046.5):
        son += np.sin(2 * np.pi * note * 0.5 * t) * np.exp(-t * 1.2) * np.minimum(1, t / 0.3) * 0.06
    ecrire("onde_neant_1", son, 0.95)
    # Un feu qui se rallume d'un coup (violet) : un « vouf » qui gonfle.
    for i in range(2):
        duree = 0.9
        son = souffle(duree, 80, 1200) * bosse(duree, 0.25, 0.18)
        son += souffle(duree, 1500, 5000) * bosse(duree, 0.3, 0.1) * 0.3
        son += glisse(duree, 120, 220) * bosse(duree, 0.3, 0.2) * 0.2
        ecrire("feu_violet_%d" % (i + 1), son, 0.6)
    # La herse qui tombe : des chaînes qui filent, un choc de fer contre la pierre.
    for i in range(2):
        duree = 1.2
        son = np.zeros(int(duree * F))
        moment = 0.0
        while moment < 0.35:
            poser(son, metal(0.15, hasard.uniform(1500, 3000), 25) * 0.15, moment)
            moment += hasard.uniform(0.015, 0.04)
        poser(son, souffle(0.4, 80, 1200) * chute(0.4, 12), 0.36, 1.0)
        for k in range(5):
            poser(son, metal(0.8, hasard.uniform(220, 700), 4.5) * 0.25, 0.36 + k * 0.004)
        ecrire("herse_%d" % (i + 1), son, 0.8)

# --- La vie en ville ----------------------------------------------------------
# Ce qui rend la ville vivante : la fontaine, la rumeur des gens, les oiseaux,
# la forge, les bêtes, la cloche au loin. Ces sons tirent leur hasard à part
# (`vie`) : ils sortent pareils, qu'on les fabrique seuls ou avec tout le reste.

vie = np.random.default_rng(1356)


def souffle_vivant(duree, grave, aigu):
    return filtrer(vie.standard_normal(max(1, int(duree * F))), grave, aigu)


def poser_rond(piste, son, moment, volume=1.0):
    """Comme `poser_en_boucle` (ce qui dépasse la fin repart au début), en plus rapide."""
    n = len(piste)
    debut = int(round(moment * F)) % n
    fait = 0
    while fait < len(son):
        morceau = min(len(son) - fait, n - debut)
        piste[debut:debut + morceau] += son[fait:fait + morceau] * volume
        fait += morceau
        debut = 0


def poser_rond_stereo(gauche, droite, son, moment, volume, cote, oreilles=0.0006):
    """Pose un son à `cote` (-1 : tout à gauche, +1 : tout à droite). L'oreille la
    plus loin l'entend un rien plus tard (moins d'une milliseconde) : c'est ce qui
    donne de l'espace. Pour les sons très aigus et purs (les oiseaux), ce retard
    brouille plus qu'il n'aide : `oreilles=0`."""
    cote = float(np.clip(cote, -1, 1))
    angle = (cote + 1) * np.pi / 4
    retard = abs(cote) * oreilles
    poser_rond(gauche, son, moment + (retard if cote > 0 else 0.0), volume * np.cos(angle))
    poser_rond(droite, son, moment + (retard if cote < 0 else 0.0), volume * np.sin(angle))


def lent_au_hasard(n, vitesse):
    """Une courbe qui ondule au hasard (rien au-dessus de `vitesse` hertz), entre -1
    et 1. Calculée en rond : sa fin rejoint son début."""
    courbe = filtrer(vie.standard_normal(n), 0.02, vitesse)
    return np.clip(courbe / (2.5 * np.std(courbe) + 1e-12), -1, 1)


def resonances(son, pics):
    """Fait résonner `son` dans des creux (une gorge, une bouche, un naseau, du bois) :
    `pics` est une liste de (fréquence, largeur, force)."""
    spectre = np.fft.rfft(son)
    frequences = np.fft.rfftfreq(len(son), 1 / F)
    gain = np.full(len(frequences), 0.015)
    for centre, largeur, force in pics:
        gain = gain + force / (1 + ((frequences - centre) / largeur) ** 2)
    return np.fft.irfft(spectre * gain, len(son))


def courbe(duree, valeurs):
    """Une hauteur qui passe par `valeurs`, régulièrement espacées dans le temps."""
    t = np.linspace(0, 1, max(2, int(duree * F)))
    return np.exp(np.interp(t, np.linspace(0, 1, len(valeurs)), np.log(valeurs)))


def air_libre(piste, longueur, part, aigu=6000):
    """L'écho d'une place entourée de maisons : quelques retours nets sur les murs,
    puis une queue qui s'éteint vite. Calculé en rond, comme `salle`."""
    longueur = min(longueur, len(piste) / F)
    t = temps(longueur)
    echo = filtrer(vie.standard_normal(len(t)) * np.exp(-t * 6.9 / longueur), 150, aigu)
    energie = np.sqrt(np.sum(echo ** 2))
    for _ in range(7):                          # Les murs les plus proches.
        i = int(vie.uniform(0.011, 0.085) * F)
        if i < len(echo):
            echo[i] += vie.choice((-1, 1)) * energie * vie.uniform(0.12, 0.3)
    echo = filtrer(echo, 100, aigu)
    echo *= np.minimum(1, (longueur - t) / (0.15 * longueur))     # Une queue qui s'éteint, sans coupure.
    reponse = np.zeros(len(piste))
    reponse[: len(echo)] = echo / np.sqrt(np.sum(echo ** 2))
    mouille = np.fft.irfft(np.fft.rfft(piste) * np.fft.rfft(reponse), len(piste))
    return piste * (1 - part) + mouille * part


def avec_de_la_place(son, longueur, part, aigu=6000):
    """Ajoute l'écho d'une place à un son court (on lui laisse la place pour la queue)."""
    return air_libre(np.concatenate([son, np.zeros(int(longueur * F))]), longueur, part, aigu)


def voix(hauteurs, souffle_part=0.12, brillance=1.1):
    """La vibration d'une gorge : `hauteurs` donne la note à chaque instant (en Hz).
    Riche en harmoniques, jamais tout à fait stable (la voix tremble un peu)."""
    n = len(hauteurs)
    hauteurs = hauteurs * (1 + 0.012 * lent_au_hasard(n, 25))
    phase = 2 * np.pi * np.cumsum(hauteurs) / F + vie.uniform(0, 6)
    son = np.zeros(n)
    for k in range(1, int(6000 / np.min(hauteurs)) + 1):
        son += np.sin(k * phase) / k ** brillance * (k * hauteurs < 6000)
    son *= 1 + 0.1 * lent_au_hasard(n, 35)
    return son + filtrer(vie.standard_normal(n), 400, 5000) * souffle_part * 2.0


# La bouche : les trois premières résonances de quelques voyelles (en Hz, largeur).
VOYELLES = (
    ((730, 80), (1100, 100), (2450, 140)),      # a
    ((530, 70), (1840, 100), (2480, 140)),      # è
    ((390, 60), (2000, 110), (2600, 150)),      # é
    ((300, 50), (2200, 120), (2950, 160)),      # i
    ((500, 70), (900, 90), (2400, 140)),        # o
    ((330, 50), (800, 90), (2300, 140)),        # ou
    ((420, 60), (1450, 100), (2350, 140)),      # eu
    ((620, 90), (1000, 110), (2500, 150)),      # an
)


def parler(duree, f0, timbre=1.0):
    """Quelqu'un qui parle, au loin : des syllabes qui s'enchaînent, une intonation qui
    monte et descend, aucun vrai mot."""
    n = int(duree * F)
    t = temps(duree)
    hauteurs = f0 * (1.1 - 0.18 * t / duree) * (1 + 0.08 * lent_au_hasard(n, 2.5))
    if vie.random() < 0.25:                                     # Une question.
        hauteurs = hauteurs * (1 + 0.25 * np.clip((t - duree + 0.35) / 0.35, 0, 1) ** 2)
    source = voix(hauteurs, 0.1)
    son = np.zeros(n)
    moment = vie.uniform(0.0, 0.04)
    while moment < duree - 0.1:
        longueur = vie.uniform(0.1, 0.24)
        debut, fin = int(moment * F), min(n, int((moment + longueur * 1.35) * F))
        if fin - debut < 400:
            break
        fenetre = np.sin(np.linspace(0, np.pi, fin - debut)) ** 1.5 * vie.uniform(0.45, 1.0)
        morceau = np.concatenate([source[debut:fin] * fenetre, np.zeros(int(0.02 * F))])
        voyelle = VOYELLES[vie.integers(len(VOYELLES))]
        pics = [(c * timbre, l * timbre, force) for (c, l), force in zip(voyelle, (1.0, 0.55, 0.25))]
        poser(son, resonances(morceau, pics), moment)
        tirage = vie.random()
        if tirage < 0.25:                                        # Un « ch », un « s ».
            poser(son, souffle_vivant(0.07, 2800, 7000) * bosse(0.07, 0.5, 0.35), max(0, moment - 0.05), 0.18)
        elif tirage < 0.55:                                      # Un « t », un « k ».
            poser(son, souffle_vivant(0.02, 1200, 5000) * chute(0.02, 220), moment, 0.3)
        moment += longueur
        if vie.random() < 0.15:                                  # Entre deux mots.
            moment += vie.uniform(0.08, 0.25)
    fondu = int(0.03 * F)
    son[:fondu] *= np.linspace(0, 1, fondu)
    son[-fondu:] *= np.linspace(1, 0, fondu)
    return son


def rire(f0, nombre):
    """Un éclat de rire : « ha-ha-ha-ha », de plus en plus bas et de plus en plus faible."""
    son = np.zeros(int((nombre * 0.22 + 0.4) * F))
    moment = 0.04
    for i in range(nombre):
        longueur = vie.uniform(0.09, 0.13)
        hauteurs = f0 * (1.3 - 0.06 * i) * np.linspace(1.0, 0.88, int(longueur * F))
        coup = np.concatenate([voix(hauteurs, 0.4) * bosse(longueur, 0.4, 0.35), np.zeros(int(0.02 * F))])
        coup = resonances(coup, [(760, 90, 1.0), (1150, 110, 0.55), (2500, 150, 0.25)])
        poser(son, coup, moment, 1 - 0.09 * i)
        poser(son, souffle_vivant(0.07, 500, 4000) * bosse(0.07, 0.4, 0.3), max(0, moment - 0.035), 0.12)
        moment += vie.uniform(0.16, 0.22)
    return son


def pas_sur_les_paves():
    """Un pas de cuir sur les pavés : le talon, puis la semelle."""
    son = souffle_vivant(0.09, 120, 1600) * chute(0.09, 60)
    son += souffle_vivant(0.09, 1500, 5000) * chute(0.09, 130) * 0.25
    poser(son, souffle_vivant(0.05, 300, 3500) * chute(0.05, 90) * 0.5, 0.035)
    return son


def sabot_sur_les_paves(clair):
    """Un sabot ferré qui claque sur un pavé : un choc creux, presque une note de bois."""
    son = resonances(souffle_vivant(0.12, 150, 7000) * chute(0.12, 70, 0.001),
                     [(520 * clair, 45, 1.0), (1150 * clair, 90, 0.5), (2300 * clair, 200, 0.3)])
    son += souffle_vivant(0.12, 2500, 8000) * chute(0.12, 300, 0.0005) * 0.4
    son += souffle_vivant(0.12, 60, 300) * chute(0.12, 40) * 0.5
    return son


def grincement(duree, note):
    """Du bois qui frotte sur du bois (un essieu) : une note rugueuse et hésitante."""
    n = int(duree * F)
    hauteurs = note * (1 + 0.15 * lent_au_hasard(n, 6) + 0.05 * lent_au_hasard(n, 60))
    son = voix(hauteurs, 0.3, 0.8) * (0.6 + 0.4 * lent_au_hasard(n, 40)) * bosse(duree, 0.5, 0.33)
    return resonances(son, [(900, 120, 1.0), (1700, 200, 0.6), (3100, 300, 0.25)])


def charrette(duree):
    """Une charrette en bois tirée par un cheval au pas, qui traverse au loin."""
    n = int(duree * F)
    son = souffle_vivant(duree, 40, 380) * (0.55 + 0.45 * lent_au_hasard(n, 8)) * 0.6
    moment = 0.0
    while moment < duree - 0.2:                 # Les roues sautent de pavé en pavé.
        choc = souffle_vivant(0.1, 70, 1100) * chute(0.1, vie.uniform(35, 60))
        poser(son, choc, moment, vie.uniform(0.2, 0.8))
        if vie.random() < 0.3:                  # Une planche qui claque.
            poser(son, resonances(souffle_vivant(0.05, 500, 5000) * chute(0.05, 140),
                                  [(vie.uniform(900, 1800), 80, 1.0)]), moment + 0.01, vie.uniform(0.15, 0.35))
        moment += vie.exponential(0.085)
    moment = vie.uniform(0.2, 0.8)
    while moment < duree - 0.5:                 # L'essieu qui grince à chaque tour de roue.
        poser(son, grincement(vie.uniform(0.25, 0.45), vie.uniform(330, 460)), moment, vie.uniform(0.15, 0.3))
        moment += vie.uniform(1.2, 1.5)
    moment = 0.1
    for i in range(int(duree / 0.31)):          # Le cheval au pas : quatre temps réguliers.
        poser(son, sabot_sur_les_paves(1.0 if i % 2 else 0.88), moment + vie.uniform(-0.015, 0.015),
              vie.uniform(0.55, 0.8))
        moment += 0.31
    return son * bosse(duree, 0.5, 0.33)


def aboiement(f0):
    """Un « wouf » de chien."""
    longueur = 0.17
    t = temps(longueur)
    hauteurs = np.interp(t, (0, 0.025, longueur), (f0 * 0.75, f0, f0 * 0.55))
    son = voix(hauteurs, 0.6, 0.9) * np.minimum(1, t / 0.006) * np.exp(-((t - 0.05) / 0.08) ** 2 * (t > 0.05))
    son = np.concatenate([son, np.zeros(int(0.03 * F))])
    return resonances(son, [(850, 140, 1.0), (1650, 200, 0.6), (2700, 300, 0.25)])


def la_foule(duree):
    """La rumeur d'une petite ville, de loin : des groupes qui bavardent, des rires,
    des pas, une charrette, un chien au loin. En stéréo, en rond."""
    n = int(duree * F)
    gauche, droite = np.zeros(n), np.zeros(n)
    # Des groupes de gens, chacun à sa place, qui se répondent.
    for _ in range(7):
        cote, loin = vie.uniform(-0.9, 0.9), vie.uniform(0.35, 1.0)
        gens = [(vie.uniform(100, 135), 1.0) if vie.random() < 0.5 else (vie.uniform(185, 235), 1.16)
                for _ in range(vie.integers(2, 4))]
        moment = vie.uniform(0, duree)
        fin = moment + duree
        while moment < fin:
            f0, timbre = gens[vie.integers(len(gens))]
            longueur = vie.uniform(0.8, 2.8)
            if vie.random() < 0.08:
                son, longueur = rire(f0, vie.integers(4, 7)), 1.2
            else:
                son = parler(longueur, f0, timbre)
            poser_rond_stereo(gauche, droite, son, moment, loin * vie.uniform(0.6, 1.0), cote + vie.uniform(-0.1, 0.1))
            moment += longueur + vie.uniform(0.05, 0.6)
    # Le fond : des gens plus loin encore, qu'on ne distingue plus.
    fond_g, fond_d = np.zeros(n), np.zeros(n)
    for _ in range(26):
        f0, timbre = (vie.uniform(95, 140), 1.0) if vie.random() < 0.5 else (vie.uniform(180, 240), 1.16)
        poser_rond_stereo(fond_g, fond_d, parler(vie.uniform(1.0, 3.0), f0, timbre), vie.uniform(0, duree),
                          vie.uniform(0.2, 0.45), vie.uniform(-1, 1))
    gauche += filtrer(fond_g, 120, 1400)
    droite += filtrer(fond_d, 120, 1400)
    # Deux éclats de rire d'un groupe, au loin.
    for moment, cote in ((vie.uniform(2, 6), -0.5), (vie.uniform(10, 14), 0.6)):
        poser_rond_stereo(gauche, droite, rire(vie.uniform(200, 240), 6), moment, 0.9, cote)
        poser_rond_stereo(gauche, droite, rire(vie.uniform(110, 130), 5), moment + 0.12, 0.8, cote + 0.15)
    # Des passants.
    for _ in range(4):
        moment, cote = vie.uniform(0, duree), vie.uniform(-0.9, 0.9)
        sens = vie.choice((-1, 1)) * 0.06
        for _ in range(vie.integers(8, 16)):
            poser_rond_stereo(gauche, droite, pas_sur_les_paves(), moment, vie.uniform(0.15, 0.28), cote)
            moment += vie.uniform(0.5, 0.6)
            cote += sens
    # La charrette : elle passe de gauche à droite.
    son = charrette(11.0)
    angle = (np.linspace(-0.8, 0.7, len(son)) + 1) * np.pi / 4
    moment = vie.uniform(0, duree)
    poser_rond(gauche, son * np.cos(angle), moment, 0.5)
    poser_rond(droite, son * np.sin(angle), moment, 0.5)
    # Un chien, très loin, une seule fois (avec l'écho des maisons).
    son = np.zeros(int(2.0 * F))
    for moment, hauteur_chien in ((0.0, 560), (0.33, 600), (1.15, 540)):
        poser(son, aboiement(hauteur_chien), moment)
    son = filtrer(son, 200, 1700)
    son = son + np.roll(son, int(0.31 * F)) * 0.3
    poser_rond_stereo(gauche, droite, son, vie.uniform(6, 9), 0.22, 0.75)
    # Le lointain : on perd les aigus, et la place renvoie l'écho.
    gauche = air_libre(filtrer(gauche, 90, 3200), 1.4, 0.45, 3500)
    droite = air_libre(filtrer(droite, 90, 3200), 1.5, 0.45, 3500)
    return gauche, droite


def bulle(frequence, force):
    """Une bulle qui naît dans l'eau : une petite note qui monte et s'éteint aussitôt."""
    amortie = 0.13 * frequence + 0.0072 * frequence ** 1.5
    duree = min(0.25, 7 / amortie)
    t = temps(duree)
    monte = vie.uniform(0.05, 0.25) * amortie
    son = np.sin(2 * np.pi * frequence * (t + monte * t * t / 2)) * np.exp(-amortie * t)
    return son * np.minimum(1, t / 0.0006) * force


def la_fontaine(duree):
    """Des filets d'eau qui tombent dans un bassin de pierre. En rond."""
    n = int(duree * F)
    debit = 0.75 + 0.25 * lent_au_hasard(n, 0.7)
    # Le ruissellement : un « chhh » d'eau, qui grésille au rythme des gouttes.
    son = souffle_vivant(duree, 250, 9000) * (0.55 + 0.45 * lent_au_hasard(n, 45)) * debit * 0.25
    son += souffle_vivant(duree, 90, 600) * (0.6 + 0.4 * lent_au_hasard(n, 12)) * 0.3
    # Les filets : des centaines de petites bulles chaque seconde.
    for _ in range(int(380 * duree)):
        frequence = np.exp(vie.uniform(np.log(600), np.log(5500)))
        force = vie.exponential(1.0) * (900 / frequence) ** 0.4
        poser_rond(son, bulle(frequence, force), vie.uniform(0, duree), 0.11)
    # Des gouttes plus grosses, plus rares : des « ploc » bien ronds.
    for _ in range(int(3 * duree)):
        poser_rond(son, bulle(vie.uniform(450, 1400), 1.0), vie.uniform(0, duree), vie.uniform(0.2, 0.45))
    for _ in range(int(9 * duree)):
        poser_rond(son, bulle(vie.uniform(1600, 3600), 1.0), vie.uniform(0, duree), vie.uniform(0.1, 0.25))
    return air_libre(son, 0.7, 0.18, 7000)


def note_d_oiseau(hauteurs, enveloppe, harmonique=0.12):
    """Une note d'oiseau : une voix presque pure, qui glisse, qui frémit."""
    phase = 2 * np.pi * np.cumsum(hauteurs * (1 + 0.004 * lent_au_hasard(len(hauteurs), 80))) / F
    son = np.sin(phase) + harmonique * np.sin(2 * phase + 0.7) + harmonique * 0.3 * np.sin(3 * phase + 1.3)
    return son * enveloppe * (1 + 0.15 * lent_au_hasard(len(hauteurs), 60))


def enveloppe_de_note(duree, attaque=0.15):
    t = np.linspace(0, 1, max(2, int(duree * F)))
    return np.minimum(1, t / attaque) ** 1.5 * np.minimum(1, (1 - t) / 0.35) ** 2


def pepiement():
    """Un « tchip » de moineau : court, un peu râpeux."""
    duree = vie.uniform(0.045, 0.085)
    debut = vie.uniform(3000, 3800)
    hauteurs = courbe(duree, (debut, debut * vie.uniform(1.3, 1.6), debut * vie.uniform(1.0, 1.25), debut * 0.9))
    son = note_d_oiseau(hauteurs, enveloppe_de_note(duree, 0.1), 0.35)
    return son * (1 + 0.35 * np.sin(2 * np.pi * vie.uniform(150, 260) * temps(duree)))


def phrase_de_merle():
    """Le merle : des notes flûtées, graves et rondes, puis un petit gazouillis aigu."""
    son = np.zeros(int(3.5 * F))
    moment = 0.0
    base = vie.uniform(1700, 2100)
    for _ in range(vie.integers(4, 7)):
        duree = vie.uniform(0.12, 0.38)
        forme = vie.integers(3)
        a, b = base * vie.uniform(0.85, 1.35), base * vie.uniform(0.85, 1.35)
        valeurs = ((a, b), (a, a * 1.2, b), (a * 1.15, a * 0.9, b * 1.05))[forme]
        hauteurs = courbe(duree, valeurs) * (1 + 0.006 * np.sin(2 * np.pi * 28 * temps(duree)))
        poser(son, note_d_oiseau(hauteurs, enveloppe_de_note(duree, 0.08), 0.08), moment, vie.uniform(0.6, 1.0))
        moment += duree + vie.uniform(0.04, 0.14)
    for _ in range(vie.integers(4, 9)):        # Le gazouillis de la fin.
        duree = vie.uniform(0.02, 0.045)
        hauteurs = courbe(duree, (vie.uniform(4500, 7500), vie.uniform(4500, 7500), vie.uniform(4500, 7500)))
        poser(son, note_d_oiseau(hauteurs, enveloppe_de_note(duree, 0.2), 0.05), moment, 0.35)
        moment += duree + vie.uniform(0.008, 0.03)
    return son[: int((moment + 0.1) * F)]


def trille():
    """Une trille : la même petite note qui descend, répétée très vite, qui accélère."""
    son = np.zeros(int(2.2 * F))
    moment, ecart = 0.0, 0.075
    nombre = vie.integers(12, 20)
    haut = vie.uniform(5500, 6800)
    for i in range(nombre):
        duree = 0.032
        hauteurs = courbe(duree, (haut, haut * 0.82, haut * 0.66))
        poser(son, note_d_oiseau(hauteurs, enveloppe_de_note(duree, 0.1), 0.06), moment, 0.4 + 0.6 * i / nombre)
        moment += ecart
        ecart = max(0.05, ecart * 0.975)
    for valeurs in ((3500, 4200, 3000), (3300, 2600)):   # La signature finale.
        hauteurs = courbe(0.09, valeurs)
        poser(son, note_d_oiseau(hauteurs, enveloppe_de_note(0.09, 0.1), 0.1), moment + 0.03, 0.9)
        moment += 0.12
    return son[: int((moment + 0.1) * F)]


def gazouillis():
    """Des hirondelles très haut : de petits cris vifs et variés."""
    son = np.zeros(int(1.6 * F))
    moment = 0.0
    for _ in range(vie.integers(6, 12)):
        duree = vie.uniform(0.03, 0.08)
        hauteurs = courbe(duree, tuple(vie.uniform(3200, 7000, vie.integers(2, 5))))
        poser(son, note_d_oiseau(hauteurs, enveloppe_de_note(duree, 0.15), 0.2), moment, vie.uniform(0.5, 1.0))
        moment += duree + vie.uniform(0.03, 0.12)
    return son[: int((moment + 0.1) * F)]


def les_oiseaux(duree):
    """Les oiseaux d'une journée calme : un merle sur un toit, des moineaux qui se
    chamaillent, une trille, des hirondelles au loin. Avec des silences. En rond."""
    n = int(duree * F)
    gauche, droite = np.zeros(n), np.zeros(n)
    for moment in (0.8, 6.9, 12.6):                            # Le merle, toujours au même endroit.
        poser_rond_stereo(gauche, droite, phrase_de_merle(), moment + vie.uniform(-0.3, 0.3), 0.55, -0.45, 0)
    for cote, loin in ((0.55, 0.5), (0.75, 0.35), (-0.15, 0.25)):   # Les moineaux.
        moment = vie.uniform(0, duree)
        for _ in range(vie.integers(3, 5)):
            for _ in range(vie.integers(3, 9)):
                poser_rond_stereo(gauche, droite, pepiement(), moment, loin * vie.uniform(0.5, 1.0), cote, 0)
                moment += vie.uniform(0.12, 0.4)
            moment += vie.uniform(1.0, 3.5)
    for moment, cote in ((4.2, 0.35), (14.8, -0.8)):          # Les trilles, plus loin.
        poser_rond_stereo(gauche, droite, filtrer(trille(), 800, 7000), moment, 0.22, cote, 0)
    for moment, cote in ((2.6, 0.1), (10.1, -0.3), (16.0, 0.4)):   # Les hirondelles, haut et loin.
        poser_rond_stereo(gauche, droite, filtrer(gazouillis(), 1500, 6000), moment, 0.12, cote, 0)
    # Un souffle d'air à peine audible : le silence d'un vrai dehors.
    gauche += souffle_vivant(duree, 150, 1500) * 0.004
    droite += souffle_vivant(duree, 150, 1500) * 0.004
    return air_libre(gauche, 1.1, 0.22, 8000), air_libre(droite, 1.2, 0.22, 8000)


def coup_d_enclume(note, force, rebonds, clarte=1.0):
    """Le marteau qui frappe l'enclume : un choc sec, puis l'acier qui chante.
    Le marteau rebondit une ou deux fois, plus doucement (« ting-ting »)."""
    duree = 2.2
    t = temps(duree)
    chant = np.zeros(len(t))
    for rapport, poids, vitesse in ((1.0, 1.0, 3.2), (1.52, 0.7, 4.0), (2.39, 0.6, 5.0), (2.83, 0.5, 6.5),
                                    (3.71, 0.35, 8.0), (4.62, 0.3, 10.0), (5.78, 0.2, 13.0), (7.1, 0.14, 17.0)):
        # Chaque note en double, l'une plus faible : elle « bat » doucement.
        for ecart, part in ((-vie.uniform(0.3, 1.2), 1.0), (vie.uniform(0.3, 1.2), 0.45)):
            frequence = note * rapport * vie.uniform(0.995, 1.005) + ecart
            chant += poids * part * np.sin(2 * np.pi * frequence * t + vie.uniform(0, 6)) \
                * np.exp(-t * vitesse / clarte)
    choc = souffle_vivant(duree, 1500, 14000) * chute(duree, 500, 0.0003) * 1.8
    choc += souffle_vivant(duree, 70, 700) * chute(duree, 55) * 1.2
    coup = (chant * 0.45 + choc) * np.minimum(1, t / 0.0004) * np.minimum(1, (duree - t) / 0.3)
    son = np.zeros(int(2.5 * F))
    moment = 0.01                               # (Une poussière de silence : le fondu d'`ecrire` ne mange pas le choc.)
    poser(son, coup, moment, force)
    for i in range(rebonds):
        moment += vie.uniform(0.07, 0.11) * (0.8 ** i)
        poser(son, coup, moment, force * 0.3 * (0.5 ** i))
    return avec_de_la_place(son, 0.6, 0.12, 9000)


def feu_de_forge(duree):
    """Le foyer de la forge : un grondement grave qui respire, et les braises qui crépitent. En rond."""
    n = int(duree * F)
    son = souffle_vivant(duree, 30, 320) * (0.7 + 0.3 * lent_au_hasard(n, 1.2)) * 1.6
    son += souffle_vivant(duree, 300, 1600) * (0.5 + 0.5 * lent_au_hasard(n, 5)) * 0.18
    son += souffle_vivant(duree, 2000, 7000) * 0.025
    for _ in range(int(16 * duree)):           # Les petits crépitements.
        clic = filtrer(vie.standard_normal(int(0.006 * F)) * chute(0.006, 1200, 0.0001), 1500, 11000)
        poser_rond(son, clic, vie.uniform(0, duree), vie.uniform(0.15, 0.6))
    for _ in range(int(1.6 * duree)):          # Une braise qui éclate, et ses éclats.
        moment = vie.uniform(0, duree)
        eclat = resonances(vie.standard_normal(int(0.03 * F)) * chute(0.03, 250, 0.0002),
                           [(vie.uniform(900, 3000), 250, 1.0)])
        poser_rond(son, eclat, moment, vie.uniform(0.5, 1.0))
        for _ in range(vie.integers(2, 7)):
            moment += vie.exponential(0.018)
            clic = filtrer(vie.standard_normal(int(0.006 * F)) * chute(0.006, 1200, 0.0001), 1500, 11000)
            poser_rond(son, clic, moment, vie.uniform(0.2, 0.6))
    return son


def ebrouement(duree, vitesse_levres, souffle_fort):
    """Le cheval s'ébroue : l'air chassé par les naseaux fait vibrer ses lèvres (« brrrr »)."""
    n = int(duree * F)
    t = temps(duree)
    battement = vitesse_levres * (1 + 0.12 * lent_au_hasard(n, 4) + 0.06 * lent_au_hasard(n, 30))
    phase = np.cumsum(battement) / F
    levres = (0.5 - 0.5 * np.cos(2 * np.pi * phase)) ** 3
    levres *= 1 + 0.4 * lent_au_hasard(n, 40)
    enveloppe = np.minimum(1, t / 0.05) * np.minimum(1, (duree - t) / (duree * 0.45)) ** 1.5
    air = resonances(vie.standard_normal(n), [(380, 120, 1.0), (1100, 250, 0.6), (2600, 500, 0.25)])
    son = air * (0.3 + 0.7 * levres) * enveloppe
    son += filtrer(levres - np.mean(levres), 25, 300) * enveloppe * 1.4       # Le battement grave des lèvres.
    son += souffle_vivant(duree, 1500, 6000) * bosse(duree, 0.08, 0.12) * souffle_fort   # Le « pff » du début.
    return avec_de_la_place(son, 0.5, 0.08)


def sabot_qui_gratte():
    """Un sabot qui gratte la terre et la paille, puis frappe le sol."""
    son = np.zeros(int(1.1 * F))
    gratte = souffle_vivant(0.4, 300, 3500) * bosse(0.4, 0.5, 0.3) * 0.35
    for _ in range(90):                        # Les brins de paille qui craquent.
        brin = filtrer(vie.standard_normal(int(0.004 * F)) * chute(0.004, 1500, 0.0001), 2000, 10000)
        poser(gratte, brin, vie.uniform(0.02, 0.38), vie.uniform(0.1, 0.5))
    poser(son, gratte, 0.02)
    poser(son, souffle_vivant(0.3, 40, 260) * chute(0.3, 22) * 2.2, 0.5)     # Le coup sourd sur la terre.
    poser(son, souffle_vivant(0.12, 250, 2000) * chute(0.12, 60) * 0.6, 0.5)
    for _ in range(40):                        # La paille qui retombe.
        brin = filtrer(vie.standard_normal(int(0.004 * F)) * chute(0.004, 1500, 0.0001), 2000, 10000)
        poser(son, brin, 0.52 + vie.exponential(0.08), vie.uniform(0.05, 0.25))
    return avec_de_la_place(son, 0.4, 0.08)


def hennissement():
    """Un hennissement court et doux : un appel qui tremble, puis un « hu-hu-hu » grave."""
    son = np.zeros(int(1.6 * F))
    duree = 0.6
    n = int(duree * F)
    t = temps(duree)
    hauteurs = courbe(duree, (430, 520, 500, 420, 330))
    hauteurs = hauteurs * (1 + 0.05 * np.sin(2 * np.pi * np.cumsum(11 + 3 * lent_au_hasard(n, 3)) / F))
    appel = voix(hauteurs, 0.35, 1.35) * (0.8 + 0.2 * np.sin(2 * np.pi * 11 * t))
    appel *= np.minimum(1, t / 0.06) * np.minimum(1, (duree - t) / 0.2)
    appel = resonances(appel, [(650, 150, 1.0), (1300, 200, 0.5), (2400, 300, 0.15)])
    poser(son, appel, 0.0, 0.8)
    moment, ecart = 0.52, 0.1
    for i in range(6):                         # Le « hu-hu-hu » : de petits coups de gorge.
        duree = 0.08
        coup = voix(np.linspace(150, 125, int(duree * F)) * (1 - 0.03 * i), 0.5, 1.2) * bosse(duree, 0.4, 0.3)
        coup = resonances(np.concatenate([coup, np.zeros(400)]), [(420, 90, 1.0), (950, 150, 0.5), (2200, 300, 0.15)])
        poser(son, coup, moment, 0.9 * (1 - 0.12 * i))
        moment += ecart
        ecart *= 1.1
    son = filtrer(son, 80, 4500)
    return avec_de_la_place(son, 0.5, 0.08)


def gloussement(hauteur_poule, longueur, ouverte=1.0):
    """Un « pok » de poule : bref, nasillard."""
    t = temps(longueur)
    hauteurs = hauteur_poule * np.interp(t, (0, longueur * 0.3, longueur), (1.0, 1.08, 0.82))
    coup = voix(hauteurs, 0.3, 0.9) * (1 + 0.5 * np.sin(2 * np.pi * hauteur_poule / 2 * t))   # Un peu éraillé.
    coup *= np.minimum(1, t / 0.004) * np.exp(-t / (longueur * 0.45))
    coup = np.concatenate([coup, np.zeros(600)])
    return resonances(coup, [(950 * ouverte, 120, 1.0), (1900 * ouverte, 200, 0.6), (3200, 300, 0.3)])


def poule(nombre, fin_en_cri):
    """Une poule qui glousse (« pok... pok pok »), et parfois finit sur un cri (« podAAAK »)."""
    son = np.zeros(int(2.2 * F))
    moment = 0.02
    base = vie.uniform(330, 420)
    for i in range(nombre):
        poser(son, gloussement(base * vie.uniform(0.93, 1.07), vie.uniform(0.05, 0.08)), moment, vie.uniform(0.6, 1.0))
        moment += vie.uniform(0.16, 0.32)
    if fin_en_cri:
        duree = 0.32
        t = temps(duree)
        hauteurs = courbe(duree, (base * 1.2, base * 1.7, base * 1.6, base * 1.25))
        cri = voix(hauteurs, 0.35, 0.85) * (1 + 0.4 * np.sin(2 * np.pi * base * 0.8 * t))
        cri *= np.minimum(1, t / 0.015) * np.minimum(1, (duree - t) / 0.12)
        cri = resonances(np.concatenate([cri, np.zeros(600)]), [(1100, 150, 1.0), (2100, 220, 0.6), (3300, 300, 0.3)])
        poser(son, cri, moment, 0.9)
        moment += duree
    son = son[: int((moment + 0.15) * F)]
    return avec_de_la_place(filtrer(son, 200, 6500), 0.4, 0.1)


def envol_de_pigeons():
    """Une dizaine de pigeons s'envolent d'un coup : leurs ailes claquent, puis ils s'éloignent."""
    son = np.zeros(int(2.0 * F))
    for _ in range(7):
        moment = 0.01 + vie.exponential(0.1)
        cadence = vie.uniform(8.0, 10.5)
        loin = 1.0
        for battement in range(30):
            if moment > 1.85:
                break
            aigu = 5000 * loin + 1500
            coup = souffle_vivant(0.06, 250, aigu) * bosse(0.06, 0.45, 0.25) * 0.45      # L'aile qui brasse l'air.
            coup += souffle_vivant(0.06, 120, 500) * bosse(0.06, 0.4, 0.25) * 0.3
            claque = 1.6 if battement < 5 else 0.5 * loin     # Au départ, les ailes claquent l'une contre l'autre.
            coup += resonances(souffle_vivant(0.06, 600, aigu * 1.3) * chute(0.06, 180, 0.0005),
                               [(vie.uniform(1200, 2200), 600, 1.0)]) * claque
            poser(son, coup, moment, loin * vie.uniform(0.6, 1.0))
            moment += 1 / cadence * vie.uniform(0.92, 1.08)
            cadence = max(5.5, cadence * 0.97)
            loin *= 0.9
    return avec_de_la_place(son, 0.6, 0.15)


def roucoulement():
    """Un pigeon roucoule : « rrou... rou-OU-ou », grave, doux, la gorge fermée."""
    son = np.zeros(int(2.0 * F))
    for moment, duree, valeurs, rugueux in ((0.0, 0.32, (300, 345, 330), 0.6),
                                             (0.45, 0.85, (310, 380, 395, 330, 290), 0.35),
                                             (1.36, 0.3, (300, 285, 270), 0.2)):
        n = int(duree * F)
        t = temps(duree)
        hauteurs = courbe(duree, valeurs)
        phase = 2 * np.pi * np.cumsum(hauteurs * (1 + 0.006 * lent_au_hasard(n, 20))) / F
        note = np.sin(phase) + 0.22 * np.sin(2 * phase + 0.4) + 0.07 * np.sin(3 * phase + 1.0)
        note *= 1 - rugueux * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) * np.exp(-t / (duree * 0.4))   # Le « rrr ».
        note *= np.minimum(1, t / 0.05) ** 2 * np.minimum(1, (duree - t) / 0.12)
        note += souffle_vivant(duree, 200, 1200) * bosse(duree, 0.5, 0.4) * 0.05
        poser(son, note, moment)
    son = son[: int(1.75 * F)]
    return avec_de_la_place(filtrer(son, 120, 1800), 0.4, 0.12)


def cloche_d_eglise(prime):
    """Une grosse cloche de bronze : ses notes propres (le bourdon, la tierce mineure,
    la quinte, l'octave...), chacune en double, si bien que le son ondule."""
    duree = 9.0
    t = temps(duree)
    son = np.zeros(len(t))
    for rapport, poids, tenue in ((0.5, 0.55, 9.0), (1.0, 0.6, 6.0), (1.2, 0.75, 5.0), (1.5, 0.3, 3.5),
                                  (2.0, 1.0, 3.2), (2.51, 0.35, 2.2), (2.66, 0.3, 2.0), (3.01, 0.25, 1.6),
                                  (4.16, 0.18, 1.1), (5.43, 0.1, 0.8)):
        for ecart in (-vie.uniform(0.2, 0.8), vie.uniform(0.2, 0.8)):
            son += poids * np.sin(2 * np.pi * (prime * rapport + ecart) * t + vie.uniform(0, 6)) \
                * np.exp(-t * 6.9 / tenue)
    son += souffle_vivant(duree, 400, 4000) * chute(duree, 60, 0.0005) * 0.6   # Le battant qui frappe.
    return son * np.minimum(1, t / 0.002)


def fabriquer_les_sons_de_la_vie_en_ville():
    """Les sons qui font vivre la ville : les ambiances en boucle, et les bruitages."""
    # Les boucles (à convertir en .ogg ensuite, voir LISEZMOI.md).
    ecrire_boucle("eau_fontaine_boucle", la_fontaine(10.0), 0.55, "sons")
    gauche, droite = la_foule(18.0)
    ecrire_boucle("foule_boucle", np.stack([gauche, droite], axis=1), 0.5, "sons")
    gauche, droite = les_oiseaux(18.0)
    ecrire_boucle("oiseaux_boucle", np.stack([gauche, droite], axis=1), 0.55, "sons")
    ecrire_boucle("forge_feu_boucle", feu_de_forge(7.0), 0.55, "sons")
    # La forge.
    ecrire("marteau_enclume_1", coup_d_enclume(1180, 1.0, 1), 0.85)
    ecrire("marteau_enclume_2", coup_d_enclume(1320, 0.9, 2), 0.8)
    ecrire("marteau_enclume_3", coup_d_enclume(1050, 1.0, 1, 0.7), 0.85)
    # Le cheval.
    ecrire("cheval_ebrouement_1", ebrouement(1.1, 28, 0.5), 0.75)
    ecrire("cheval_ebrouement_2", ebrouement(0.8, 20, 0.25), 0.7)
    ecrire("cheval_sabot_1", sabot_qui_gratte(), 0.75)
    ecrire("cheval_hennissement_1", hennissement(), 0.7)
    # La basse-cour.
    ecrire("poule_1", poule(4, False), 0.6)
    ecrire("poule_2", poule(5, True), 0.65)
    ecrire("poule_3", poule(3, False), 0.55)
    ecrire("pigeons_envol_1", envol_de_pigeons(), 0.75)
    ecrire("pigeon_roucoule_1", roucoulement(), 0.55)
    # La cloche de l'église, au loin : trois coups, et l'écho de la ville.
    son = np.zeros(int(14.0 * F))
    for coup in range(3):
        poser(son, cloche_d_eglise(208.0), 0.01 + coup * 2.3, 1.0 - 0.05 * coup)
    son = filtrer(son, 60, 2200)
    poser(son, son.copy(), 0.21, 0.25)                                   # Le retour sur une façade.
    son = avec_de_la_place(son, 3.0, 0.5, 2500)
    son *= np.minimum(1, (len(son) / F - temps(len(son) / F)) / 3.0)    # La fin s'éteint doucement.
    ecrire("cloche_lointaine_1", son, 0.7)


def fabriquer_les_sons_des_marchands():
    """La boutique de l'armurier : les pièces, la forge, les potions."""
    # Des pièces qui tintent dans la main du marchand.
    duree = 0.9
    son = np.zeros(int(duree * F))
    for k in range(7):
        poser(son, metal(0.35, hasard.uniform(2600, 4200), 16) * hasard.uniform(0.3, 0.6),
              0.02 + k * hasard.uniform(0.05, 0.09))
    ecrire("achat_1", son, 0.7)
    # L'épée qu'on reforge : trois coups de marteau clairs sur l'enclume.
    duree = 1.6
    son = np.zeros(int(duree * F))
    for k, force in enumerate((0.7, 0.8, 1.0)):
        poser(son, metal(0.9, hasard.uniform(820, 900), 3.5) * force, k * 0.32)
        poser(son, souffle(0.05, 1500, 6000) * chute(0.05, 80) * 0.4 * force, k * 0.32)
    poser(son, coup_dans_le_vent(0.4, 5000) * 0.3, 1.0)
    ecrire("forge_epee_1", son, 0.8)
    # Pas assez d'or : un petit bruit mat.
    duree = 0.3
    son = glisse(duree, 220, 150) * chute(duree, 18) * 0.7 + souffle(duree, 150, 900) * chute(duree, 30) * 0.4
    ecrire("refus_1", son, 0.5)
    # Une potion : on la débouche, on boit, et ça pétille.
    duree = 1.2
    son = np.zeros(int(duree * F))
    poser(son, souffle(0.06, 600, 3000) * chute(0.06, 60), 0.0, 0.8)          # le bouchon
    for k in range(3):                                                           # trois gorgées
        poser(son, glisse(0.12, 300, 180) * bosse(0.12, 0.5, 0.3) * 0.5, 0.18 + k * 0.17)
    for k in range(14):                                                          # ça pétille
        poser(son, metal(0.25, hasard.uniform(3000, 5200), 20) * 0.12, 0.6 + k * 0.035)
    ecrire("potion_1", son, 0.6)
    # Le marchand vous accueille : une petite cloche de comptoir.
    son = metal(1.0, 1320, 2.6) * 0.8 + metal(1.0, 1980, 3.0) * 0.3
    ecrire("bonjour_marchand_1", son, 0.45)


if "--seulement-la-ville" in sys.argv:
    fabriquer_les_sons_de_la_ville()
elif "--seulement-le-chateau" in sys.argv:
    fabriquer_les_sons_du_chateau()
elif "--seulement-les-marchands" in sys.argv:
    fabriquer_les_sons_des_marchands()
elif "--seulement-la-vie" in sys.argv:
    fabriquer_les_sons_de_la_vie_en_ville()
else:
    fabriquer_les_bruitages()
    musique_de_la_cour()
    musique_de_combat()
    musique_du_donjon()
    fabriquer_les_sons_de_la_ville()
    fabriquer_les_sons_du_chateau()
    fabriquer_les_sons_de_la_vie_en_ville()
    fabriquer_les_sons_des_marchands()
print("SONS FAITS")
