# Les sons du jeu

Tous les bruitages (`assets/sons/*.wav`) et toutes les musiques
(`assets/musique/*.ogg`) sont fabriqués par `fabriquer_sons.py` : rien n'est
téléchargé, tout appartient au projet.

Pour tout refaire, depuis le dossier du projet :

    blender -b --python assets/sons/fabrication/fabriquer_sons.py -- assets

Puis convertir les quatre boucles en .ogg (Godot sait les faire tourner en rond) :

    ffmpeg -y -i assets/musique/cour.wav -c:a libvorbis -q:a 5 assets/musique/cour.ogg
    (pareil pour combat, donjon, et assets/sons/portail_boucle)

et supprimer les .wav de ces quatre-là.

Pour ne refaire que les sons de la ville d'accueil (vent, grondement,
fissure, aspiration), sans toucher aux autres :

    blender -b --python assets/sons/fabrication/fabriquer_sons.py -- assets --seulement-la-ville

Pour changer un son : ouvrir `fabriquer_sons.py`, chaque son y a sa fonction
et ses réglages. Pour ajouter un son au jeu : poser `nom_1.wav` dans
`assets/sons/`, puis écrire `Sons.jouer("nom")` là où il doit partir.
