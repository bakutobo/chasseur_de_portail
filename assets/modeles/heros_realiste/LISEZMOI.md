# Le héros réaliste

`heros_realiste.fbx` est le modèle du héros. Il a été fabriqué avec Tripo
(un outil qui crée un modèle 3D à partir d'une description), le 19 décembre
2026, puis Tripo lui a posé un squelette « Mixamo ».

- `carte_os_mixamo.tres` dit à Godot quel os du modèle correspond à quel os
  d'un squelette humain standard. Grâce à ça, le héros joue les gestes des
  packs Quaternius (voir `assets/animations/quaternius/LISEZMOI.md`).
- Dans l'onglet Import du `.fbx` : `Root Scale` vaut 1,83 (le modèle arrive
  haut de 1 m, on lui donne une taille d'homme), et « Fix Silhouette » est
  coché pour que la pose de repos soit la même que celle des packs de gestes.

Pour changer de héros : fabriquer un autre personnage en pose en T, lui
poser un squelette Mixamo, l'exporter en FBX et garder ces mêmes réglages.
