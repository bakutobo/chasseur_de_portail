# Les sons du jeu

Tous les bruitages (`assets/sons/*.wav`) et toutes les musiques
(`assets/musique/*.ogg`) sont fabriqués par `fabriquer_sons.py` : rien n'est
téléchargé, tout appartient au projet.

Pour tout refaire, depuis le dossier du projet :

    blender -b --python assets/sons/fabrication/fabriquer_sons.py -- assets

Puis convertir les quatre boucles en .ogg (Godot sait les faire tourner en rond) :

    ffmpeg -y -i assets/musique/cour.wav -c:a libvorbis -q:a 5 assets/musique/cour.ogg
    (pareil pour combat, donjon, et assets/sons/portail_boucle)

et supprimer les .wav de ces quatre-là (plus les quatre boucles de la vie en
ville, voir plus bas).

Pour ne refaire que les sons de la ville d'accueil (vent, grondement,
fissure, aspiration), sans toucher aux autres :

    blender -b --python assets/sons/fabrication/fabriquer_sons.py -- assets --seulement-la-ville

Pour ne refaire que les sons qui font vivre la ville (la fontaine, la rumeur
des gens, les oiseaux, la forge, les bêtes, la cloche) :

    blender -b --python assets/sons/fabrication/fabriquer_sons.py -- assets --seulement-la-vie

Cela fabrique dans `assets/sons/` quatre boucles, `eau_fontaine_boucle` (10 s,
mono), `foule_boucle` (18 s, stéréo), `oiseaux_boucle` (18 s, stéréo) et
`forge_feu_boucle` (7 s, mono), et les bruitages `marteau_enclume_1` à `_3`,
`cheval_ebrouement_1` et `_2`, `cheval_sabot_1`, `cheval_hennissement_1`,
`poule_1` à `_3`, `pigeons_envol_1`, `pigeon_roucoule_1` et
`cloche_lointaine_1` (en .wav). Les quatre boucles sortent en .wav : les
convertir en .ogg puis supprimer les .wav, comme pour les autres boucles :

    ffmpeg -y -i assets/sons/eau_fontaine_boucle.wav -c:a libvorbis -q:a 5 assets/sons/eau_fontaine_boucle.ogg
    (pareil pour foule_boucle, oiseaux_boucle et forge_feu_boucle)

Pour changer un son : ouvrir `fabriquer_sons.py`, chaque son y a sa fonction
et ses réglages. Pour ajouter un son au jeu : poser `nom_1.wav` dans
`assets/sons/`, puis écrire `Sons.jouer("nom")` là où il doit partir.
