# Plein Axe : plan complet

Jeu de football 3D original (clubs, joueurs, stades, maillots, musique et interface inventés), Godot 4.8, Windows.

## Ce que la recherche a donné

| Constat | Source | Statut | Conséquence |
|---|---|---|---|
| Les joueurs reprochent surtout la lourdeur : demi-tours lents, animations qui bloquent, premières passes lentes | [Notes de gameplay FC 26](https://www.ea.com/games/ea-sports-fc/fc-26/news/pitch-notes-fc26-gameplay-deep-dive) | Annoncé par l'éditeur | Élans courts, ordres mis en attente, geste annulable avant le contact |
| Tacles et arrêts qui rendent le ballon à l'adversaire : très mal vécu | même page | Annoncé par l'éditeur | Déviations dirigées vers l'extérieur, un coéquipier ou un espace |
| Deux façons de jouer : nerveuse ou réaliste | même page | Annoncé par l'éditeur | Réglage « vitesse de jeu » et aides réglables |
| Critiques du genre : gardiens irréguliers, IA des coéquipiers, menus lourds, carrière qui stagne | [Tom's Guide](https://www.tomsguide.com/gaming/ea-sports-fc-26-review), [PC Gamer](https://www.pcgamer.com/games/sports/ea-sports-fc-26-review), forums EA (résumés de recherche) | Hypothèse | Gardien testé par milliers de tirs, menus à deux clics d'un match |
| Physique de référence : pas de 10 ms, frottement de l'air quadratique 0,015, rebond 0,62, herbe avec frottement linéaire et quadratique, poteaux 0,8 | [ball.cpp, Google Research Football](https://raw.githubusercontent.com/google-research/football/master/third_party/gfootball_engine/src/onthepitch/ball.cpp) (Apache 2.0) | Lu dans le code | Ordres de grandeur de départ, code réécrit |
| La traînée chute vers 12 m/s ; l'effet Magnus d'un coup franc approche le poids du ballon ; 600 tr/min sur un coup franc enroulé | [Physics Today](https://physicstoday.aip.org/quick-study/power-and-spin-in-the-beautiful-game) | Prouvé (page lue) | Traînée variable et effet Magnus |
| L'IA d'équipe tient sur des bases simples : états d'équipe, point de soutien noté, test de passe sûre ; une IA parfaite paraît fausse | [Cours Middlesex, Soccer AI](https://cwa.mdx.ac.uk/cmt3325/lect8Approx/soccerAI.html) | Lu | IA à notes d'utilité, erreurs humaines |
| La difficulté agit sur le temps de réaction et la décision | [Google Research Football](https://ar5iv.arxiv.org/html/1907.11180) | Lu | Pas de triche sur la vitesse : réaction et précision |
| Dimensions, hors-jeu, distances, gardien 8 s (corner), compte de 5 s sur touches et six mètres | [IFAB](https://theifab.com/law-changes/latest/) | Prouvé | Arbitre à jour 2026/27 |
| Aucun pack d'animations de foot clairement CC0 | Recherche web | Inconnu | Gestes de foot fabriqués dans Blender, sur le squelette Quaternius (CC0) déjà présent |
| Godot 4.8 : IK à deux os, LookAtModifier3D, ombres de contact, MultiMesh | [Doc Godot](https://docs.godotengine.org/en/stable/classes/class_twoboneik3d.html) | Prouvé | Pied sur le ballon, tête vers le ballon, public en MultiMesh |

## Ce que contient le jeu

- **Match 11 contre 11** : passes (courte, profondeur, lobée, centre), tirs (normal, enroulé, ras de terre, piqué), têtes, volées, contrôles, dribbles, tacles debout et glissés, protection, appels, pressing, fatigue, remplacements, blessures.
- **Règles** : hors-jeu, fautes, avantage, cartons, coups francs, penalties, touches, corners, six mètres, temps additionnel, prolongation, tirs au but.
- **1 ou 2 joueurs** sur le même PC, manette et clavier, 5 niveaux de difficulté, aides réglables.
- **Modes** : match rapide, championnat, coupe, tournoi des nations, carrière d'entraîneur (transferts, budget, moral, jeunes, objectifs), entraînement, séance de tirs au but.
- **Équipes** : trois championnats inventés, sélections inventées, joueurs générés avec style propre, modification des équipes et des tactiques.
- **Présentation** : 5 stades, jour, coucher de soleil, nuit, pluie et neige, public animé, ralentis, célébrations, statistiques, notes, radar, commentaires écrits, sons et musiques fabriqués pour le jeu.

## Répartition

| Vague | Partie | Dossier | Modèle | Réflexion | Pourquoi |
|---|---|---|---|---|---|
| 0 | Plan, contrats, assemblage, enregistrement | `core/`, `docs/`, `match/` | Opus | élevée | Tout en dépend |
| 1 | Moteur : ballon, déplacements, frappes, duels | `sim/` | Opus | élevée | C'est la sensation du jeu |
| 1 | Joueurs 3D : corps, visage, tenue | `assets/players/`, `tools/blender_players/` | Opus | élevée | Très visible |
| 1 | Animations de foot (biomécanique, IK, contrôles automatiques) | `assets/players/anims/`, `tools/blender_anims/` | Opus | très élevée | Ce qui se voit le plus |
| 2 | Animations des gardiens, célébrations, chutes, arbitre | `assets/players/anims/` | Opus | élevée | Réutilise l'outil du premier animateur |
| 1 | Stades, pelouse, public, météo | `stadium/`, `assets/stadium/` | Sonnet | élevée | Beaucoup de travail, technique connue |
| 1 | Clubs, joueurs, notes | `data/` | Sonnet | moyenne | Génération encadrée |
| 1 | Sons, foule, musiques | `audio/` | Sonnet | moyenne | Synthèse, mesurable |
| 1 | Championnats, coupes, carrière, sauvegarde | `competitions/` | Sonnet | élevée | Beaucoup de cas, testable |
| 2 | IA des équipes et des gardiens | `ai/` | Opus | très élevée | Le problème le plus dur |
| 2 | Arbitre et coups de pied arrêtés | `rules/` | Opus | élevée | Beaucoup de cas limites |
| 2 | Affichage des joueurs et animations en match | `view/` | Opus | élevée | Raccord pied et ballon |
| 2 | Commandes, caméras, écran de match, ralentis | `controls/`, `hud/` | Sonnet | élevée | Bien délimité par les contrats |
| 2 | Menus et tous les écrans | `ui/` | Opus | moyenne | Goût visuel, logique simple |
| 3 | Équilibrage sur des centaines de matchs | `sim/`, `ai/`, `tests/` | Opus | très élevée | Mesurer puis régler |
| 3 | Essai de chaque écran et de chaque mode | `tests/` | Sonnet | élevée | Méthodique |
| 3 | Fluidité | partout | Sonnet | élevée | Mesurer puis réduire |
| 4 | Relecture finale et corrections | partout | Opus | élevée | Dernier filtre |

Les exigences et leurs preuves sont dans [CAHIER_DES_CHARGES.md](CAHIER_DES_CHARGES.md).

## Critères de réussite

1. Un match complet se joue de l'entrée au résultat, sans erreur dans la console.
2. 200 matchs IA contre IA : 2 à 3,5 buts par match, 18 à 32 tirs au total, 70 à 88 % de passes réussies, 15 à 30 fautes, 6 à 13 corners (cibles choisies d'après les ordres de grandeur du football professionnel, à vérifier si possible).
3. La meilleure équipe gagne plus souvent, mais pas toujours ; chaque niveau de difficulté bat le précédent.
4. Au moins 120 images par seconde en 1920×1080 sur le PC de Patron, qualité haute.
5. Une saison complète de carrière se termine et la suivante commence.
6. Tout se fait à la manette comme au clavier.
