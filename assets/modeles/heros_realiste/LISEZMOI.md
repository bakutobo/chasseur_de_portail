# Le héros réaliste

`heros_realiste.glb` est le modèle du héros. Il a été fabriqué avec Tripo
(un outil qui crée un modèle 3D à partir d'une description), le 19 décembre
2026, puis Tripo lui a posé un squelette « Mixamo ».

- `carte_os_mixamo.tres` dit à Godot quel os du modèle correspond à quel os
  d'un squelette humain standard. Grâce à ça, le héros joue les gestes des
  packs Quaternius (voir `assets/animations/quaternius/LISEZMOI.md`).
- Dans l'onglet Import du `.glb` : `Root Scale` vaut 1,83 (le modèle arrive
  haut de 1 m, on lui donne une taille d'homme), et « Fix Silhouette » est
  coché pour que la pose de repos soit la même que celle des packs de gestes.

ATTENTION : Tripo livre son personnage tourné d'un quart de tour (il regarde
sur le côté). Godot croit alors que ses jambes sont l'une devant l'autre, et
tous les gestes sont tordus. Avant de le mettre dans le jeu, il faut donc le
tourner avec Blender :

    blender -b --python assets/modeles/scripts_blender/tourner_personnage_tripo.py -- entree.fbx sortie.glb

Pour changer de héros : fabriquer un autre personnage en pose en T, lui
poser un squelette Mixamo, l'exporter en FBX, le passer dans le script
ci-dessus, et garder les mêmes réglages d'import.
