# Les musiques

| Fichier | Où | D'où elle vient |
| --- | --- | --- |
| `cour.ogg` | la ville d'accueil | fabriquée par le calcul (`assets/sons/fabrication/fabriquer_sons.py`) |
| `donjon.ogg` | le château abandonné | fabriquée par le calcul |
| `combat.ogg` | le combat contre un boss qui n'a pas sa propre musique | fabriquée par le calcul |
| `boss_chevalier.mp3` | le combat contre le Chevalier du Néant | « Iron Resolve » (version 1), générée avec Suno sur le compte du Patron le 20 décembre 2026 |

Sans `boss_chevalier`, le boss jouerait `combat.ogg`. Le jeu choisit la musique
d'un boss dans `autoload/sons.gd` (`MUSIQUES_DE_BOSS`).

Attention : avec l'offre gratuite de Suno, une musique ne peut servir qu'à un usage non commercial.
Avant de vendre le jeu, il faudra la régénérer avec une offre payante, ou la remplacer.
