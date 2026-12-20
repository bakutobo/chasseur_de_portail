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


if "--seulement-la-ville" in sys.argv:
    fabriquer_les_sons_de_la_ville()
elif "--seulement-le-chateau" in sys.argv:
    fabriquer_les_sons_du_chateau()
else:
    fabriquer_les_bruitages()
    musique_de_la_cour()
    musique_de_combat()
    musique_du_donjon()
    fabriquer_les_sons_de_la_ville()
    fabriquer_les_sons_du_chateau()
print("SONS FAITS")
