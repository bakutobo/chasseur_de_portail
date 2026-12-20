# Les voix

Ce dossier reçoit les voix enregistrées ou fabriquées hors du jeu.

| Fichier attendu | Qui | Quand |
| --- | --- | --- |
| `boss_entree.mp3` (ou `.ogg`, `.wav`) | Le Chevalier du Néant | Pendant l'entrée du boss, au plan « la phrase » |

Le jeu le joue s'il existe (voir `scenes/zones/chateau/entree_du_boss.gd`, `CHEMIN_DE_LA_VOIX`).
Sans fichier, seul le sous-titre s'affiche.

La phrase : « Chaque flamme ici m'appartient. Même la tienne. »

Réglages conseillés (ElevenLabs ou équivalent) : une voix masculine très grave, lente, posée,
un peu métallique (comme sous un heaume). Durée visée : 2 à 2,5 secondes. Ajouter, si l'outil
le permet, un léger écho de grande salle.

Après avoir posé le fichier, ouvrir le projet dans Godot : il l'importe tout seul.
