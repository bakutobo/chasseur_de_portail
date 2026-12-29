# Plein Axe : cahier des charges

## Le but

Un jeu de football 3D complet, à jouer seul ou à deux sur un PC Windows, avec une finition professionnelle. Il doit être agréable manette en main dès le premier match, et assez riche pour y revenir (championnats, coupes, carrière).

## Ce qui est imposé

- Jeu original : noms, clubs, joueurs, maillots, stades, visuels, musiques et interface inventés. Rien de repris d'un jeu ou d'un club réel.
- Tout en français, manette et clavier AZERTY.
- Aucune dépense ni service en ligne sans l'accord de Patron. Le jeu marche sans connexion.
- Le projet Chasseur de portail n'est jamais modifié.

## Ce que le jeu doit faire, et comment on le vérifie

| N° | Exigence | Preuve attendue |
|---|---|---|
| 1 | Match complet, du coup d'envoi au résultat | Essai automatique de 20 matchs entiers, zéro erreur dans la console |
| 2 | Le joueur répond tout de suite : ordre pris en compte au pas suivant, demi-tour à l'arrêt en moins de 0,35 s | Mesure dans le moteur |
| 3 | Ballon crédible : courbe, rebond, roulement, poteaux, filets | Mesures comparées aux valeurs publiées |
| 4 | Règles : hors-jeu, fautes, avantage, cartons, penalties, touches, corners, prolongation, tirs au but | Un scénario de test par règle |
| 5 | IA qui construit, presse, se replace et varie ; gardiens fiables | 200 matchs : 2 à 3,5 buts, 18 à 32 tirs, 70 à 88 % de passes réussies |
| 6 | Cinq niveaux de difficulté réellement différents | Chaque niveau bat le précédent sur 100 matchs |
| 7 | Animations sans pieds qui glissent, articulations à l'envers ni à-coups | Contrôle automatique de chaque animation, puis planches regardées |
| 8 | Joueurs, stades, pelouse et public beaux de près et vus de la caméra télé | Captures regardées et comparées |
| 9 | Écran de match : score, temps, radar, jauge, remplacements, pause, ralentis | Captures et parcours automatique |
| 10 | Menus rapides : un match lancé en deux validations depuis le menu | Parcours automatique clavier et manette |
| 11 | Championnat, coupe, tournoi des nations, carrière sur plusieurs saisons | 10 saisons simulées sans erreur, sauvegarde relue à l'identique |
| 12 | Entraînement et séance de tirs au but | Essai de chaque atelier |
| 13 | Son : foule qui réagit, frappes, sifflet, musiques, réglages de volume | Mesures, puis avis de Patron à l'écoute |
| 14 | Commentaires écrits variés, sans répétition proche | Test sur 20 matchs |
| 15 | Au moins 120 images par seconde en 1920×1080, qualité haute | Mesure écran allumé |
| 16 | Tous les tests relancés d'un seul coup | `tests/run_all` |

Seul Patron peut juger le plaisir manette en main, le son et le goût visuel : une version jouable lui est donc remise dès que le premier match complet tourne.

## Suite du travail

1. Finir les bases (moteur, modèle, animations, stades, compétitions, menus).
2. IA, arbitre, commandes, caméras, écran de match, joueurs animés.
3. **Première version jouable**, remise à Patron.
4. Commentaires, trophées, entrée des équipes et remise de la coupe, entraînement.
5. Équilibrage, essais de chaque mode, fluidité, relecture.
6. Version finale avec le bilan des tests.

Pas prévu : jeu en ligne, consoles, noms réels.
