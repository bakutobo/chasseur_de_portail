# Les musiques

| Fichier | Où | D'où elle vient |
| --- | --- | --- |
| `cour.ogg` | la ville d'accueil | fabriquée par le calcul (`assets/sons/fabrication/fabriquer_sons.py`) |
| `donjon.ogg` | le château abandonné | fabriquée par le calcul |
| `combat.ogg` | le combat contre un boss qui n'a pas sa propre musique | fabriquée par le calcul |
| `boss_chevalier.mp3` | le combat contre le Chevalier du Néant | « Iron Resolve » (version 1), générée avec Suno sur le compte du Patron le 20 décembre 2026 |
| `brumefer_eteinte.ogg` | Brumefer, tant que la mine n'est pas libérée | générée avec Suno sur le compte du Patron le 22 décembre 2026 |
| `brumefer_rallumee.ogg` | Brumefer, une fois la mine libérée | ElevenLabs Music v2.5, 22 décembre 2026 |
| `mine_exploration.ogg` | la mine, hors combat | ElevenLabs Music v2.5, 22 décembre 2026 |
| `mine_combat.ogg` | la mine, quand les portes d'une salle tombent | ElevenLabs Music v2.5, 22 décembre 2026 |
| `boss_contremaitre.ogg` | le combat contre le Contremaître (prête, son combat n'existe pas encore) | ElevenLabs Music v2.5, 22 décembre 2026 |
| `vertombre_etouffee.ogg` | Vertombre, tant que la Roncière n'est pas libérée | ElevenLabs Music v2.5, 24 décembre 2026 |
| `vertombre_delivree.ogg` | Vertombre, une fois délivrée | ElevenLabs Music v2.5, 24 décembre 2026 |
| `ronciere_exploration.ogg` | la Roncière, hors du combat contre le boss | ElevenLabs Music v2.5, 25 décembre 2026 |
| `boss_jardinier.ogg` | le combat contre le Jardinier | ElevenLabs Music v2.5, 25 décembre 2026 |

Les musiques de Brumefer, de la mine, de Vertombre et de la Roncière ont une entrée qu'on n'entend
qu'une fois : arrivées au bout, elles reprennent plus loin que le début
(`loop_offset`, dans leur fichier `.import`). La fin du fichier est fondue
avec ce qui précède la reprise : ne pas changer l'un sans refaire l'autre.
Volume : -17,5 LUFS pour les villes et la mine (comme `cour` et `donjon`), -16 pour le
combat, -14,5 pour le boss (comme `boss_chevalier`).

Sans `boss_chevalier`, le boss jouerait `combat.ogg`. Le jeu choisit la musique
d'un boss dans `autoload/sons.gd` (`MUSIQUES_DE_BOSS`).

Attention : avec l'offre gratuite de Suno, une musique ne peut servir qu'à un usage non commercial.
Avant de vendre le jeu, il faudra la régénérer avec une offre payante, ou la remplacer.

## Les deux musiques du château à faire avec Suno

Le jeu les prend tout seul dès que les fichiers sont posés ici, avec ces noms
exacts (en .mp3) : `chateau_exploration.mp3` et `chateau_combat.mp3`.
Sans eux, il garde `donjon.ogg` et `combat.ogg`. Le passage de l'une à
l'autre se fait quand les herses d'une salle tombent, puis quand elles remontent
(`Sons.combat_de_salle`, dans `autoload/sons.gd`).

Dans Suno : mode « Custom », cocher « Instrumental », coller le style, et
mettre le titre. Garder une version qui finit proprement (elle tourne en boucle).

**chateau_exploration** (on avance dans le château, pas encore de combat)
- Titre : Ruines du Crépuscule
- Style : `dark medieval fantasy ambient, slow tempo 70 bpm, low cello drones, distant choir pads without words, sparse harp and bowed psaltery, soft frame drum, cold castle reverb, melancholic and tense, cinematic game soundtrack, instrumental, seamless loop`

**chateau_combat** (les herses sont tombées, les créatures arrivent)
- Titre : Herses de Fer
- Style : `dark medieval battle music, 130 bpm, driving taiko and war drums, staccato low strings, brass stabs, hurdy-gurdy riff, tense choir without words, gritty and urgent but not epic orchestral pop, cinematic action game soundtrack, instrumental, seamless loop`

Même remarque que pour le boss : avec l'offre gratuite de Suno, ces musiques
ne peuvent servir qu'à un usage non commercial.
