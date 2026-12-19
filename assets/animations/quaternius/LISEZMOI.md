# Animations Quaternius

Les gestes du héros viennent de deux packs gratuits de Quaternius, en licence
CC0 (domaine public : on a le droit de les utiliser et de les partager).

- `ual1_standard.glb` : Universal Animation Library, version Standard.
- `ual2_standard.glb` : Universal Animation Library 2, version Standard.
- Téléchargés le 19 décembre 2026 sur opengameart.org (pages « Universal
  Animation Library » et « Universal Animation Library 2 »).

Les deux packs n'ont pas les mêmes noms d'os. Les fichiers `carte_os_ual1.tres`
et `carte_os_ual2.tres` disent à Godot quel os correspond à quel os d'un
squelette humain standard. Grâce à ça, les gestes des deux packs marchent sur
le même personnage. Ce réglage est dans l'onglet Import de chaque `.glb`
(Skeleton3D, « Retarget », « Bone Map »).

Chaque `.glb` contient aussi un mannequin orange : c'est le personnage d'essai
du héros, en attendant son vrai modèle.

Pour voir tous les gestes : https://quaternius.com/animviewer.html
