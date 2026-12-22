# Les gestes du chevalier faits pour ce jeu

`gestes_chevalier.glb` : potion, roulade et pas d'esquive. Même squelette et mêmes
réglages d'import que le pack `quaternius/ual1_standard.glb`.

Le corps reste sur place dans ces gestes : c'est `animation_heros.gd` qui dit de
combien le héros avance à chaque instant (`AVANCE_DES_ESQUIVES`). Si on change un
geste, il faut changer aussi ses chiffres, sinon les pieds glissent.
